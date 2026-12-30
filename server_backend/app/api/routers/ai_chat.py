from fastapi import APIRouter, HTTPException, Depends
from fastapi.responses import Response
from pydantic import BaseModel
from typing import Optional
import asyncio
import json

from app.core.config import settings
from app.core.database import db
from app.core.security import get_optional_user_email
from app.services.local_ai_service import local_ai
from app.services.tts_service import synthesize_speech, prewarm_speech
from app.services.device_control_service import (
    FIRMWARE_DEVICE_IDS,
    get_accessible_devices_for_user,
    get_user_device_role,
    apply_device_control,
)

router = APIRouter()


class ChatRequest(BaseModel):
    message: str
    assistant_name: str = "Nova"
    session_id: str = "default"
    voice: str = "edge_female"


class TTSRequest(BaseModel):
    text: str
    voice: str = "edge_female"


class ResetChatRequest(BaseModel):
    session_id: str = "default"


@router.post("/ai/reset")
async def ai_reset(req: ResetChatRequest):
    await local_ai.clear_history(req.session_id or "default")
    return {"message": "Đã làm mới cuộc trò chuyện"}


@router.post("/ai/tts")
async def ai_tts(req: TTSRequest):
    result = await synthesize_speech(req.text, voice=req.voice)
    if not result:
        raise HTTPException(status_code=503, detail="Không thể tổng hợp giọng nói lúc này")
    audio_bytes, media_type = result
    return Response(content=audio_bytes, media_type=media_type)


@router.post("/ai/chat")
async def ai_chat(
    req: ChatRequest,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    all_devices, latest_sensor, latest_power = await asyncio.gather(
        get_accessible_devices_for_user(user_email),
        db.db["sensors"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)]),
        db.db["power_metrics"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)]),
    )

    # AI 3 tầng thống nhất: Fast-Path (<20ms) -> Groq Cloud (hoặc Ollama local) -> Local NLU
    data = await local_ai.chat(
        req.message,
        all_devices,
        sensor=latest_sensor,
        power=latest_power,
        assistant_name=(req.assistant_name or "Nova").strip(),
        session_id=(req.session_id or "default").strip(),
    )

    device_ids = data.get("device_id")
    if isinstance(device_ids, str) and device_ids != "none":
        device_ids = [device_ids]
    elif not isinstance(device_ids, list):
        device_ids = []

    action = data.get("action")
    target_temp = data.get("temperature")
    target_mode = data.get("ac_mode")
    target_fan = data.get("fan_speed")
    reply = data.get("reply", "OK")

    if device_ids and (action is not None or target_temp is not None or target_mode is not None or target_fan is not None):
        collection = db.db["devices"]
        denied_names = []
        for d_id in device_ids:
            if d_id == "none":
                continue
            device = await collection.find_one({"device_id": d_id})
            if not device:
                continue
            role = await get_user_device_role(device, user_email)
            if role not in {"owner", "admin", "control"}:
                denied_names.append(device.get("name", d_id))
                continue

            await apply_device_control(
                device,
                status=action,
                temperature=target_temp,
                ac_mode=target_mode,
                fan_speed=target_fan,
                source="ai_voice",
                actor_email=user_email,
            )
        if denied_names:
            reply = f"Tài khoản của bạn chỉ có quyền xem {', '.join(denied_names)}, không thể điều khiển được nha!"

    # Bắt đầu tổng hợp giọng Neural ngay lập tức ở nền để app gọi /ai/tts là có ngay
    prewarm_speech(reply, voice=req.voice)

    return {
        "reply": reply,
        "device_id": device_ids,
        "action": action,
        "temperature": target_temp,
        "ac_mode": target_mode,
        "fan_speed": target_fan,
        "engine": data.get("engine", "local_ai"),
    }
