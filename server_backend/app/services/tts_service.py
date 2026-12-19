"""
Natural & Neural Vietnamese TTS Service - KHÔNG cần API Key.
- Patch IPv4 cho aiohttp để Microsoft Edge Neural TTS (Hoài My / Nam Minh) kết nối nhanh & ổn định trên Linux.
- Cơ chế chống gọi trùng (_INFLIGHT) + pre-warm từ /ai/chat + LRU cache 128 câu.
- Fallback tự động: Edge Neural -> Google Tiếng Việt -> Piper Neural Offline.
"""
from __future__ import annotations

import asyncio
import io
import os
import re
import socket
from collections import OrderedDict
from pathlib import Path
from typing import Tuple

import aiohttp

# Ép aiohttp dùng IPv4 để tránh timeout IPv6 trên Ubuntu khi gọi Edge Neural TTS
_orig_tcp_init = aiohttp.TCPConnector.__init__


def _ipv4_tcp_init(self, *args, **kwargs):
    kwargs.setdefault("family", socket.AF_INET)
    return _orig_tcp_init(self, *args, **kwargs)


aiohttp.TCPConnector.__init__ = _ipv4_tcp_init

PIPER_BIN = Path.home() / ".local" / "piper" / "piper" / "piper"
PIPER_MODEL = Path.home() / ".local" / "piper" / "models" / "vi_VN-vais1000-medium.onnx"

_CACHE_MAX = 128
_AUDIO_CACHE: OrderedDict[tuple[str, str], Tuple[bytes, str]] = OrderedDict()
_INFLIGHT: dict[tuple[str, str], asyncio.Task] = {}


def _clean_text_for_speech(text: str) -> str:
    """Làm sạch ký tự markdown/emoji để giọng đọc Neural mượt và tự nhiên nhất."""
    cleaned = re.sub(r"[*_`#~|\[\]]", " ", text)
    cleaned = "".join(ch for ch in cleaned if ord(ch) <= 0x2FFF or ch in "°℃%")
    cleaned = cleaned.replace("°C", " độ C").replace("℃", " độ C").replace("%", " phần trăm")
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned[:420]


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
            "0.94",
            "--noise_scale",
            "0.55",
            stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env={**os.environ, "LD_LIBRARY_PATH": str(PIPER_BIN.parent)},
        )
        stdout, _ = await asyncio.wait_for(
            proc.communicate(input=(text + "\n").encode("utf-8")),
            timeout=10.0,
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
        data = await asyncio.wait_for(loop.run_in_executor(None, _run), timeout=8.0)
        if data:
            return data, "audio/mpeg"
    except Exception as e:
        print(f"⚠️ gTTS lỗi: {e}")
    return None


async def _synth_edge(text: str, voice_name: str) -> Tuple[bytes, str] | None:
    import edge_tts

    for attempt in range(2):
        try:
            async def _collect() -> bytes:
                comm = edge_tts.Communicate(text, voice_name, rate="+6%")
                chunks = bytearray()
                async for chunk in comm.stream():
                    if chunk["type"] == "audio":
                        chunks.extend(chunk["data"])
                return bytes(chunks)

            data = await asyncio.wait_for(_collect(), timeout=11.0)
            if data:
                return data, "audio/mpeg"
        except Exception as e:
            print(f"⚠️ Edge TTS ({voice_name}, lần {attempt + 1}) lỗi: {e}")
            if attempt == 0:
                await asyncio.sleep(0.25)
    return None


async def _do_synthesize(cleaned: str, voice_key: str) -> Tuple[bytes, str] | None:
    result: Tuple[bytes, str] | None = None

    if voice_key == "edge_male":
        result = (
            await _synth_edge(cleaned, "vi-VN-NamMinhNeural")
            or await _synth_gtts(cleaned)
            or await _synth_piper(cleaned)
        )
    elif voice_key == "piper_vi":
        result = await _synth_piper(cleaned) or await _synth_gtts(cleaned)
    elif voice_key == "google_vi":
        result = await _synth_gtts(cleaned) or await _synth_piper(cleaned)
    else:
        # Mặc định: edge_female (Hoài My Neural - giọng tiếng Việt tự nhiên & truyền cảm nhất)
        result = (
            await _synth_edge(cleaned, "vi-VN-HoaiMyNeural")
            or await _synth_gtts(cleaned)
            or await _synth_piper(cleaned)
        )

    if result:
        _cache_put((voice_key, cleaned), result)
    return result


async def synthesize_speech(text: str, voice: str = "edge_female") -> Tuple[bytes, str] | None:
    """
    Trả về (audio_bytes, mime_type).
    Tự dùng lại task đang chạy nếu /ai/chat đã pre-warm trước đó.
    """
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
    """Khởi chạy tổng hợp giọng đọc nền ngay khi AI vừa sinh xong reply để giảm độ trễ cảm nhận."""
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
