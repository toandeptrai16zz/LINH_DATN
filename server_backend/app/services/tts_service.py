"""
Local & Neural Vietnamese TTS Service - KHÔNG cần API Key.
Hỗ trợ 3 engine với fallback tự động:
1. piper_vi (Mặc định): Piper Neural VITS (vi_VN-vais1000-medium) chạy 100% offline trên máy, ~0.15s.
2. google_vi: Giọng Google Tiếng Việt (gTTS), tự nhiên, ổn định.
3. edge_female / edge_male: Microsoft Edge Neural (Hoài My / Nam Minh), fallback về piper_vi -> google_vi nếu bị rate-limit.
"""
from __future__ import annotations

import asyncio
import io
import os
import re
from collections import OrderedDict
from pathlib import Path
from typing import Tuple

PIPER_BIN = Path.home() / ".local" / "piper" / "piper" / "piper"
PIPER_MODEL = Path.home() / ".local" / "piper" / "models" / "vi_VN-vais1000-medium.onnx"

_CACHE_MAX = 64
_AUDIO_CACHE: OrderedDict[tuple[str, str], Tuple[bytes, str]] = OrderedDict()


def _clean_text_for_speech(text: str) -> str:
    """Loại bỏ emoji và ký tự markdown để giọng đọc tự nhiên, không đọc ký hiệu lạ."""
    cleaned = re.sub(r"[*_`#~|]", " ", text)
    # Bỏ emoji / ký tự ngoài BMP
    cleaned = "".join(ch for ch in cleaned if ord(ch) <= 0x2FFF or ch in "°℃%")
    cleaned = cleaned.replace("°C", " độ C").replace("℃", " độ C").replace("%", " phần trăm")
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned[:400]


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
            "0.95",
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
    try:
        import edge_tts

        async def _collect() -> bytes:
            comm = edge_tts.Communicate(text, voice_name, rate="+4%")
            chunks = bytearray()
            async for chunk in comm.stream():
                if chunk["type"] == "audio":
                    chunks.extend(chunk["data"])
            return bytes(chunks)

        data = await asyncio.wait_for(_collect(), timeout=6.0)
        if data:
            return data, "audio/mpeg"
    except Exception as e:
        print(f"⚠️ Edge TTS ({voice_name}) lỗi: {e}")
    return None


async def synthesize_speech(text: str, voice: str = "google_vi") -> Tuple[bytes, str] | None:
    """
    Trả về (audio_bytes, mime_type).
    Luôn có fallback tự động để đảm bảo app luôn phát được giọng tự nhiên.
    """
    cleaned = _clean_text_for_speech(text)
    if not cleaned:
        return None

    voice_key = (voice or "google_vi").strip().lower()
    cached = _cache_get((voice_key, cleaned))
    if cached:
        return cached

    result: Tuple[bytes, str] | None = None

    if voice_key == "piper_vi":
        result = await _synth_piper(cleaned) or await _synth_gtts(cleaned)
    elif voice_key == "edge_female":
        result = (
            await _synth_edge(cleaned, "vi-VN-HoaiMyNeural")
            or await _synth_gtts(cleaned)
            or await _synth_piper(cleaned)
        )
    elif voice_key == "edge_male":
        result = (
            await _synth_edge(cleaned, "vi-VN-NamMinhNeural")
            or await _synth_gtts(cleaned)
            or await _synth_piper(cleaned)
        )
    else:
        # google_vi (tự nhiên, rõ ràng, ổn định) -> fallback piper_vi offline
        result = await _synth_gtts(cleaned) or await _synth_piper(cleaned)

    if result:
        _cache_put((voice_key, cleaned), result)
    return result
