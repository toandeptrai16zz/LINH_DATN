from fastapi import FastAPI, HTTPException, Body, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from contextlib import asynccontextmanager
from typing import List
from datetime import datetime
import sys
import asyncio
from bson import ObjectId
from pydantic import BaseModel
from app.models.schedule import ScheduleCreate
from app.core.config import settings
import json
from groq import AsyncGroq
from app.services.websocket_manager import ws_manager
from app.api import auth

class ChatRequest(BaseModel):
    message: str


from app.core.database import connect_to_mongo, close_mongo_connection, db
from app.services.mqtt_service import mqtt


from app.services.scheduler_service import run_scheduler_loop

scheduler_task = None
FIRMWARE_DEVICE_IDS = ["led_1", "fan_1", "ac_1", "led_2", "led_3", "led_4"] # Danh sách các ID thiết bị có firmware thực tế

@asynccontextmanager
async def lifespan(app: FastAPI):
    await connect_to_mongo()
    # Đồng bộ chủ sở hữu các thiết bị mẫu legacy (admin@smarthome.com / chưa có owner) sang Quản trị viên chính
    if db.db is not None and settings.ADMIN_EMAILS:
        primary_admin = settings.ADMIN_EMAILS[0].strip().lower()
        try:
            res = await db.db["devices"].update_many(
                {"$or": [{"owner_email": {"$exists": False}}, {"owner_email": None}, {"owner_email": ""}, {"owner_email": "admin@smarthome.com"}]},
                {"$set": {"owner_email": primary_admin}},
            )
            if res.modified_count:
                print(f"👑 Đã chuyển {res.modified_count} thiết bị mặc định sang Quản trị viên: {primary_admin}")
        except Exception as e:
            print(f"⚠️ Không thể đồng bộ owner mặc định: {e}")
    await mqtt.start()
    global scheduler_task
    scheduler_task = asyncio.create_task(run_scheduler_loop())
    yield
    if scheduler_task:
        scheduler_task.cancel()
    if mqtt.task:
        mqtt.task.cancel()
    await close_mongo_connection()


app = FastAPI(lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

from app.api.routers import devices, schedules, ai_chat

app.include_router(auth.router, prefix="/api/auth", tags=["auth"])
app.include_router(devices.router, tags=["devices"])
app.include_router(schedules.router, tags=["schedules"])
app.include_router(ai_chat.router, tags=["ai"])



@app.api_route("/", methods=["GET", "HEAD"])
def read_root():
    return {"message": "IoT SmartHome Server - MongoDB + MQTT!"}


@app.api_route("/health", methods=["GET", "HEAD"])
def health_check():
    """Endpoint siêu nhẹ (hỗ trợ cả GET & HEAD cho UptimeRobot) để giữ server luôn tỉnh."""
    return {
        "status": "ok",
        "db_connected": db.db is not None,
        "mqtt_connected": mqtt.connected,
        "ai_mode": f"fast_path+groq:{settings.GROQ_MODEL}" if settings.GROQ_API_KEY else "fast_path+local",
    }


# ═════════════════════════════════
# WEBSOCKET ENDPOINT
# ═════════════════════════════════
@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    from app.core.security import decode_access_token
    from app.services.device_control_service import get_accessible_devices_for_user

    token = websocket.query_params.get("token", "")
    user_email = decode_access_token(token) if token else None
    print(f"📡 New WS connection request from {websocket.client} ({user_email or 'guest'})")
    await ws_manager.connect(websocket, user_email=user_email)
    try:
        if db.db is not None:
            devices = await get_accessible_devices_for_user(user_email)

            sensor = await db.db["sensors"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)])
            power_snap = mqtt.latest_power_snapshot or await db.db["power_metrics"].find_one(
                {}, {"_id": 0}, sort=[("timestamp", -1)]
            )
            await websocket.send_text(json.dumps({
                "type": "init",
                "devices": devices,
                "sensor": {
                    "temperature": sensor.get("temperature", 0.0) if sensor else 0.0,
                    "humidity": sensor.get("humidity", 0.0) if sensor else 0.0
                },
                "power": power_snap or {},
            }, ensure_ascii=False, default=str))

        while True:
            await websocket.receive_text()
            await websocket.send_text(json.dumps({"type": "pong"}))

    except WebSocketDisconnect:
        ws_manager.disconnect(websocket)
    except Exception as e:
        ws_manager.disconnect(websocket)

