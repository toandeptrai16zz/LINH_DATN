import asyncio
from datetime import datetime, timedelta, timezone
import json
from app.core.database import db
from app.services.mqtt_service import mqtt
from app.services.websocket_manager import ws_manager

VN_TZ = timezone(timedelta(hours=7))

async def run_scheduler_loop():
    while db.db is None:
        await asyncio.sleep(1)
        
    print("🕒 Bắt đầu tiến trình kiểm tra lịch trình (Scheduler)...")
    while True:
        now = datetime.now(VN_TZ)  # Luôn dùng giờ Việt Nam (UTC+7), kể cả khi chạy trên Cloud UTC
        current_time_str = now.strftime("%H:%M")
        weekdays = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
        today_str = weekdays[now.weekday()]
        
        try:
            collection = db.db["schedules"]
            query = {
                "is_active": True,
                "time": current_time_str,
                "$or": [
                    {"repeated_days": {"$size": 0}},
                    {"repeated_days": today_str}
                ]
            }
            schedules = await collection.find(query).to_list(100)
            
            if schedules:
                print(f"🔎 [Scheduler] Quét giờ: {current_time_str} ({today_str}) - Tìm thấy {len(schedules)} lịch trình cần chạy.")
            
            for sch in schedules:
                device_id = sch["device_id"]
                action = sch["action"]
                
                # 🔥 Đồng bộ logic với điều khiển tay (hỗ trợ cả GPIO và Điều hòa IR)
                device = await db.db["devices"].find_one({"device_id": device_id})
                if not device:
                    continue

                from app.services.device_control_service import apply_device_control

                print(f"⏰ Kích hoạt lịch trình: {device_id} -> {action}")
                await apply_device_control(
                    device,
                    status=bool(action),
                    temperature=sch.get("temperature"),
                    ac_mode=sch.get("ac_mode"),
                    source="scheduler",
                )
                print(f"✅ Đã broadcast kết quả Lịch trình cho Front-end: {device_id} = {action}")
                
                if len(sch.get("repeated_days", [])) == 0:
                    await collection.update_one({"_id": sch["_id"]}, {"$set": {"is_active": False}})
        except Exception as e:
            print(f"❌ Lỗi khi chạy scheduler: {e}")
            
        seconds_to_next_minute = 60 - datetime.now(VN_TZ).second
        await asyncio.sleep(seconds_to_next_minute)
