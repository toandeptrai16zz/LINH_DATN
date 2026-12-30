"""
Natural & Fast Vietnamese TTS Service - KHÔNG cần API Key.
- Chế độ mặc định `smart_vi` (Nhanh & Tự nhiên): chạy song song Edge Neural (Hoài My) và Google Tiếng Việt;
  nếu Hoài My Neural trả về kịp trong 3.0s thì dùng giọng Neural đỉnh nhất, ngược lại trả ngay giọng Google (~1.2s) -> KHÔNG bao giờ phải chờ 10 giây!
- Hỗ trợ pre-warm ngay khi /ai/chat sinh xong câu trả lời + chống gọi trùng (_INFLIGHT) + LRU cache 128 câu.
"""
from __future__ import annotations

import asyncio
import io
import os
import re
import socket
import time
from collections import OrderedDict
from pathlib import Path
from typing import Tuple

import aiohttp

# Ép aiohttp dùng IPv4 để tránh treo DNS IPv6 trên Ubuntu
_orig_tcp_init = aiohttp.TCPConnector.__init__


def _ipv4_tcp_init(self, *args, **kwargs):
    kwargs.setdefault("family", socket.AF_INET)
    return _orig_tcp_init(self, *args, **kwargs)


aiohttp.TCPConnector.__init__ = _ipv4_tcp_init

PIPER_BIN = Path.home() / ".local" / "piper" / "piper" / "piper"
PIPER_MODEL = Path.home() / ".local" / "piper" / "models" / "vi_VN-vais1000-medium.onnx"

_CACHE_MAX = 256
_AUDIO_CACHE: OrderedDict[tuple[str, str], Tuple[bytes, str]] = OrderedDict()
_INFLIGHT: dict[tuple[str, str], asyncio.Task] = {}

# Circuit-breaker cho Microsoft Edge TTS:
# Nếu IP datacenter (vd: Render) bị Microsoft chặn/timeout 2 lần liên tiếp -> bỏ qua Edge trong 15 phút
# để trả gTTS trong ~0.3s thay vì đứng chờ timeout 1.6s mỗi câu.
_EDGE_FAIL_COUNT = 0
_EDGE_DISABLED_UNTIL = 0.0
_EDGE_COOLDOWN_SEC = 900.0


def _clean_text_for_speech(text: str) -> str:
    cleaned = re.sub(r"[*_`#~|\[\]]", " ", text)
    cleaned = "".join(ch for ch in cleaned if ord(ch) <= 0x2FFF or ch in "°℃%")
    # Đọc giờ & đơn vị đo lường tự nhiên như người nói
    cleaned = re.sub(r"\b(\d{1,2}):(\d{2})\b", r"\1 giờ \2", cleaned)
    cleaned = re.sub(r"(?i)(\d+(?:[.,]\d+)?)\s*kwh\b", r"\1 ki lô oát giờ", cleaned)
    cleaned = re.sub(r"(?i)(\d+(?:[.,]\d+)?)\s*w\b", r"\1 oát", cleaned)
    cleaned = re.sub(r"(?i)(\d+(?:[.,]\d+)?)\s*v\b", r"\1 vôn", cleaned)
    cleaned = re.sub(r"(?i)(\d+(?:[.,]\d+)?)\s*a\b", r"\1 am pe", cleaned)
    cleaned = re.sub(r"(?i)(\d+(?:[.,]\d+)?)\s*km/h\b", r"\1 ki lô mét giờ", cleaned)
    cleaned = cleaned.replace("°C", " độ").replace("℃", " độ").replace("%", " phần trăm")
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned[:380]


def _cache_get(key: tuple[str, str]) -> Tuple[bytes, str] | None:
    if key in _AUDIO_CACHE:
        _AUDIO_CACHE.move_to_end(key)
        return _AUDIO_CACHE[key]
    return None


def _cache_put(key: tuple[str, str], val: Tuple[bytes, str]) -> None:
    _AUDIO_CACHE[key] = val
    _AUDIO_CACHE.move_to_end(key)
    while len(_AUDIO_CACHE) > _CACHE_MAX:
        _AUDIO_CACHE.popitem(last=False)


async def _synth_piper(text: str) -> Tuple[bytes, str] | None:
    if not (PIPER_BIN.exists() and PIPER_MODEL.exists()):
        return None
    try:
        proc = await asyncio.create_subprocess_exec(
            str(PIPER_BIN),
            "--model",
            str(PIPER_MODEL),
            "--output_file",
            "-",
            "--length_scale",
            "0.93",
            "--noise_scale",
            "0.55",
            stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env={**os.environ, "LD_LIBRARY_PATH": str(PIPER_BIN.parent)},
        )
        stdout, _ = await asyncio.wait_for(
            proc.communicate(input=(text + "\n").encode("utf-8")),
            timeout=6.0,
        )
        if proc.returncode == 0 and len(stdout) > 44:
            return stdout, "audio/wav"
    except Exception as e:
        print(f"⚠️ Piper TTS lỗi: {e}")
    return None


async def _synth_gtts(text: str) -> Tuple[bytes, str] | None:
    def _run() -> bytes:
        from gtts import gTTS

        buf = io.BytesIO()
        gTTS(text=text, lang="vi", slow=False).write_to_fp(buf)
        return buf.getvalue()

    try:
        loop = asyncio.get_running_loop()
        data = await asyncio.wait_for(loop.run_in_executor(None, _run), timeout=5.0)
        if data:
            return data, "audio/mpeg"
    except Exception as e:
        print(f"⚠️ gTTS lỗi: {e}")
    return None


async def _synth_edge(text: str, voice_name: str, timeout: float = 1.6) -> Tuple[bytes, str] | None:
    try:
        import edge_tts

        async def _collect() -> bytes:
            comm = edge_tts.Communicate(text, voice_name, rate="+4%")
            chunks = bytearray()
            async for chunk in comm.stream():
                if chunk["type"] == "audio":
                    chunks.extend(chunk["data"])
            return bytes(chunks)

        data = await asyncio.wait_for(_collect(), timeout=timeout)
        if data:
            return data, "audio/mpeg"
    except Exception:
        pass
    return None


async def _synth_fast_neural(text: str, edge_voice: str) -> Tuple[bytes, str] | None:
    """
    Chạy thông minh Edge Neural + gTTS kèm Circuit-Breaker:
    - Khi Edge TTS hoạt động tốt (vd: local ~0.75s): ưu tiên giọng Neural cực tự nhiên như người thật.
    - Nếu IP Cloud (vd: Render) bị Microsoft chặn/timeout 2 lần liên tiếp -> tự động chuyển thẳng gTTS (~0.3s)
      trong 15 phút để KHÔNG bao giờ phải chờ oan, sau đó tự dò lại Edge.
    """
    global _EDGE_FAIL_COUNT, _EDGE_DISABLED_UNTIL

    now = time.monotonic()
    if now < _EDGE_DISABLED_UNTIL:
        gtts_res = await _synth_gtts(text)
        if gtts_res:
            return gtts_res
        return await _synth_piper(text)

    edge_task = asyncio.create_task(_synth_edge(text, edge_voice, timeout=1.6))
    gtts_task = asyncio.create_task(_synth_gtts(text))

    edge_res = await edge_task
    if edge_res:
        _EDGE_FAIL_COUNT = 0
        gtts_task.cancel()
        return edge_res

    _EDGE_FAIL_COUNT += 1
    if _EDGE_FAIL_COUNT >= 2:
        _EDGE_DISABLED_UNTIL = now + _EDGE_COOLDOWN_SEC
        print("⚠️ Edge TTS timeout/bị chặn 2 lần liên tiếp -> bật fast-mode gTTS (~0.3s) trong 15 phút.")

    gtts_res = await gtts_task
    if gtts_res:
        return gtts_res

    return await _synth_piper(text)


async def _do_synthesize(cleaned: str, voice_key: str) -> Tuple[bytes, str] | None:
    result: Tuple[bytes, str] | None = None

    if voice_key == "edge_male":
        result = await _synth_fast_neural(cleaned, "vi-VN-NamMinhNeural")
    elif voice_key == "piper_vi":
        result = await _synth_piper(cleaned) or await _synth_gtts(cleaned)
    elif voice_key == "google_vi":
        result = await _synth_gtts(cleaned) or await _synth_piper(cleaned)
    else:
        # edge_female / smart_vi: ưu tiên Hoài My Neural (<=3s), tự chuyển gTTS (~1.2s) nếu chậm
        result = await _synth_fast_neural(cleaned, "vi-VN-HoaiMyNeural")

    if result:
        _cache_put((voice_key, cleaned), result)
    return result


async def synthesize_speech(text: str, voice: str = "edge_female") -> Tuple[bytes, str] | None:
    cleaned = _clean_text_for_speech(text)
    if not cleaned:
        return None

    voice_key = (voice or "edge_female").strip().lower()
    key = (voice_key, cleaned)

    cached = _cache_get(key)
    if cached:
        return cached

    task = _INFLIGHT.get(key)
    if task is None:
        task = asyncio.create_task(_do_synthesize(cleaned, voice_key))
        _INFLIGHT[key] = task

    try:
        return await task
    finally:
        if _INFLIGHT.get(key) is task and task.done():
            _INFLIGHT.pop(key, None)


def prewarm_speech(text: str, voice: str = "edge_female") -> None:
    cleaned = _clean_text_for_speech(text)
    if not cleaned:
        return
    voice_key = (voice or "edge_female").strip().lower()
    key = (voice_key, cleaned)
    if _cache_get(key) or key in _INFLIGHT:
        return
    try:
        task = asyncio.create_task(_do_synthesize(cleaned, voice_key))
        _INFLIGHT[key] = task

        def _cleanup(_t: asyncio.Task) -> None:
            if _INFLIGHT.get(key) is _t:
                _INFLIGHT.pop(key, None)

        task.add_done_callback(_cleanup)
    except Exception:
        pass
