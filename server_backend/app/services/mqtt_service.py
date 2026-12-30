import paho.mqtt.client as paho
import asyncio
import uuid
from datetime import datetime, timedelta, timezone
from app.core.config import settings

VN_TZ = timezone(timedelta(hours=7))


class MQTTService:
    def __init__(self):
        self.client = None
        self.task = None
        self.connected = False
        self.loop = None  # Giữ luồng chính
        self.last_ai_alert_time = 0.0 # Lưu thời điểm cảnh báo AI cuối cùng
        self.idle_power_w = 1.3  # Công suất nền của bản thân bo mạch LINHV3 khi tắt cả 3 relay
        self.latest_power_snapshot = None  # Snapshot PZEM + phân bổ từng relay mới nhất

    async def start(self):
        print(f"Connecting to MQTT Broker at {settings.MQTT_BROKER_URL}:{settings.MQTT_BROKER_PORT}...")
        self.loop = asyncio.get_event_loop()
        await self.loop.run_in_executor(None, self._connect_sync)

    def _connect_sync(self):
        try:
            client_id = f"{settings.MQTT_CLIENT_ID_PREFIX}_{uuid.uuid4().hex[:8]}"
            self.client = paho.Client(client_id=client_id, clean_session=True)
            self.client.on_connect = self._on_connect
            self.client.on_message = self._on_message

            if settings.MQTT_USERNAME:
                self.client.username_pw_set(settings.MQTT_USERNAME, settings.MQTT_PASSWORD)

            self.client.connect(settings.MQTT_BROKER_URL, settings.MQTT_BROKER_PORT, keepalive=60)
            self.client.loop_start()
        except Exception as e:
            print(f"[WARNING] Không kết nối được MQTT Broker: {e}")
            self.connected = False

    def _on_connect(self, client, userdata, flags, rc):
        if rc == 0:
            self.connected = True
            print("✅ Connected to MQTT Broker!")
            # Subscribe các loại topic
            client.subscribe("smarthome/devices/+/status")
            client.subscribe("smarthome/sensors/+/data")
            client.subscribe("smarthome/alerts/hardware")  # Cảnh báo phần cứng LINHV3 (AC_SENSE / quá tải)
            client.subscribe("smarthome/camera/ip")  # Hứng IP động của ESP32-CAM
        else:
            print(f"MQTT connect failed, rc={rc}")
            self.connected = False

    def _on_message(self, client, userdata, msg):
        topic = msg.topic
        payload = msg.payload.decode()
        print(f"📥 Received: {topic} = {payload}")

        # === XỬ LÝ CẢM BIẾN PIR (An ninh) ===
        if topic == "smarthome/sensors/pir/data":
            import json
            import time
            try:
                data = json.loads(payload)
                motion = data.get("motion", False)
                current_time = time.time()

                # Chỉ kích hoạt AI Security khi PIR phát hiện chuyển động + cooldown 120s
                if motion and (current_time - self.last_ai_alert_time > 120):
                    self.last_ai_alert_time = current_time

                    async def process_security_ai():
                        from app.services.websocket_manager import ws_manager
                        from app.services.local_ai_service import local_ai
                        try:
                            now_hour = datetime.now(VN_TZ).hour
                            ai_result = None
                            if settings.GROQ_API_KEY:
                                try:
                                    from groq import AsyncGroq
                                    groq_client = AsyncGroq(api_key=settings.GROQ_API_KEY)
                                    prompt = f'''Bạn là AI An Ninh. Hiện tại là {now_hour} giờ. Cảm biến hồng ngoại phát hiện có chuyển động lạ trong nhà!
Nếu là ban đêm (22h - 5h sáng), hãy bật báo động còi và báo tin khẩn cấp. Nếu là ban ngày, chỉ báo tin bình thường.
Trả về JSON duy nhất: {{"is_threat": true/false, "action": "turn_on_lights", "message": "Thông báo Push Notification bằng giọng văn cảnh sát hoặc quản gia bảo vệ"}}'''
                                    response = await groq_client.chat.completions.create(
                                        model=settings.GROQ_MODEL,
                                        messages=[{"role": "user", "content": prompt}],
                                        temperature=0.2
                                    )
                                    result_text = response.choices[0].message.content.replace("```json", "").replace("```", "").strip()
                                    ai_result = json.loads(result_text)
                                except Exception:
                                    ai_result = None

                            if ai_result is None:
                                ai_result = local_ai.evaluate_security_alert(now_hour)

                            print(f"🚨 AI Security Alert: {ai_result.get('message')}")
                            if ai_result.get("is_threat"):
                                await self.publish("smarthome/devices/den_phong_khach/control", "ON")
                                await self.publish("smarthome/camera/flash", "ON")

                            await ws_manager.broadcast({
                                "type": "ai_alert",
                                "message": ai_result.get("message", "Phát hiện đột nhập!"),
                                "alert_type": "security"
                            })
                        except Exception as ai_e:
                            print(f"❌ Lỗi AI Security: {ai_e}")

                    if self.loop is not None and self.loop.is_running():
                        asyncio.run_coroutine_threadsafe(process_security_ai(), self.loop)
            except Exception as e:
                print(f"❌ Lỗi xử lý PIR: {e}")

        # === XỬ LÝ CẢM BIẾN NHIỆT ĐỘ/ĐỘ ẨM (DHT) ===
        elif topic == "smarthome/sensors/dht11/data":
            import json
            import time
            from app.core.database import db
            try:
                data = json.loads(payload)
                sensor_id = topic.split("/")[2]
                temp = data.get("temperature", 0.0)
                hum = data.get("humidity", 0.0)
                current_time = time.time()

                # --- AI INTERVENTION: TỰ ĐỘNG LÀM MÁT khi nhiệt độ >= 31°C ---
                if temp >= 31.0 and (current_time - self.last_ai_alert_time > 600):
                    self.last_ai_alert_time = current_time

                    async def process_ai():
                        from app.services.websocket_manager import ws_manager
                        from app.services.local_ai_service import local_ai
                        try:
                            ai_result = None
                            if settings.GROQ_API_KEY:
                                try:
                                    from groq import AsyncGroq
                                    groq_client = AsyncGroq(api_key=settings.GROQ_API_KEY)
                                    prompt = f"""Nhiệt độ trong nhà hiện tại là {temp}°C, độ ẩm {hum}%.
Bạn là trợ lý AI quản gia nhà thông minh. Thời tiết đang nóng (trên 31 độ), hãy quyết định BẬT quạt.
Tạo câu thông báo ngắn gọn bằng tiếng Việt vui vẻ thân thiện (dưới 15 chữ).
Trả về ĐÚNG 1 JSON, KHÔNG markdown: {{"fan_action": true, "message": "Câu thông báo"}}"""
                                    response = await groq_client.chat.completions.create(
                                        model=settings.GROQ_MODEL,
                                        messages=[{"role": "user", "content": prompt}],
                                        temperature=0.3
                                    )
                                    result_text = response.choices[0].message.content.replace("```json", "").replace("```", "").strip()
                                    ai_result = json.loads(result_text)
                                except Exception:
                                    ai_result = None

                            if ai_result is None:
                                ai_result = local_ai.evaluate_cooling_alert(temp, hum)

                            if ai_result.get("fan_action"):
                                print(f"🤖 AI tự động bật quạt: {ai_result.get('message')}")
                                await self.publish("smarthome/devices/fan_1/control", "ON")
                                await ws_manager.broadcast({
                                    "type": "ai_alert",
                                    "message": ai_result.get("message", "Nóng quá! AI bật Quạt cho bạn nha! 🌀"),
                                    "device_id": "fan_1",
                                    "status": True,
                                    "alert_type": "info"
                                })
                        except Exception as ai_e:
                            print(f"❌ Lỗi AI tự động làm mát: {ai_e}")

                    if self.loop is not None and self.loop.is_running():
                        asyncio.run_coroutine_threadsafe(process_ai(), self.loop)

                # --- LƯU DB + BROADCAST SENSOR ---
                async def save_and_broadcast_sensor():
                    if db.db is not None:
                        await db.db["sensors"].insert_one({
                            "device_id": sensor_id,
                            "temperature": temp,
                            "humidity": hum,
                            "timestamp": datetime.utcnow()
                        })
                        print(f"✅ Lưu DB thành công cảm biến {sensor_id}: {data}")
                    from app.services.websocket_manager import ws_manager
                    await ws_manager.broadcast({
                        "type": "sensor",
                        "temperature": temp,
                        "humidity": hum
                    })
                    print(f"📡 Đã phát broadcast cảm biến {sensor_id} tới WebSocket")

                if self.loop is not None and self.loop.is_running():
                    asyncio.run_coroutine_threadsafe(save_and_broadcast_sensor(), self.loop)
                else:
                    print("⚠️ Event loop chưa sẵn sàng, bỏ qua lưu DB")
            except Exception as e:
                print(f"❌ Lỗi xử lý data cảm biến: {e}")

        # === XỬ LÝ CẢM BIẾN ĐIỆN NĂNG PZEM-004T-100A-V3 (LINHV3) ===
        elif topic == "smarthome/sensors/pzem/data":
            import json
            from app.core.database import db
            try:
                data = json.loads(payload)
                power_doc = {
                    "node_id": data.get("node_id", "linhv3_node1"),
                    "voltage": round(float(data.get("voltage", 0.0)), 1),
                    "current": round(float(data.get("current", 0.0)), 3),
                    "power": round(float(data.get("power", 0.0)), 1),
                    "energy": round(float(data.get("energy", 0.0)), 3),
                    "frequency": round(float(data.get("frequency", 50.0)), 1),
                    "pf": round(float(data.get("pf", 0.0)), 2),
                    "timestamp": datetime.utcnow(),
                }

                async def save_and_broadcast_power():
                    per_device = {}
                    relay_pins = set(settings.ESP32_RELAY_PIN_MAP.values())
                    default_watts = {
                        "ac": 900.0,
                        "fan": 50.0,
                        "light": 15.0,
                        "led": 15.0,
                        "door": 8.0,
                        "unknown": 20.0,
                    }

                    if db.db is not None:
                        await db.db["power_metrics"].insert_one(power_doc)

                        # Tính điện áp & công suất cho từng kênh Relay từ PZEM tổng + AC_SENSE
                        all_devs = await db.db["devices"].find({}, {"_id": 0}).to_list(200)
                        relay_devs = [d for d in all_devs if d.get("gpio_pin") in relay_pins]

                        # Gom theo chân GPIO (mỗi chân chỉ tính 1 tải vật lý)
                        active_by_pin = {}
                        for d in relay_devs:
                            pin = d.get("gpio_pin")
                            is_active = bool(d.get("status", False)) or bool(d.get("ac_present", False))
                            if is_active:
                                active_by_pin[pin] = d

                        total_p = power_doc["power"]
                        v_line = power_doc["voltage"]
                        pf_val = power_doc["pf"] if power_doc["pf"] >= 0.3 else 1.0

                        # Học công suất nền (idle) khi tất cả 3 relay đều tắt
                        if len(active_by_pin) == 0:
                            if 0.0 <= total_p <= 12.0:
                                self.idle_power_w = round(0.7 * self.idle_power_w + 0.3 * total_p, 2)
                            net_p = 0.0
                        else:
                            net_p = max(0.0, total_p - self.idle_power_w)

                        # Nếu chỉ có đúng 1 kênh đang bật -> đo trực tiếp công suất thực (Delta PZEM) & lưu vào DB
                        if len(active_by_pin) == 1:
                            only_pin, only_dev = next(iter(active_by_pin.items()))
                            measured_w = round(net_p, 1)
                            await db.db["devices"].update_many(
                                {"gpio_pin": only_pin},
                                {"$set": {"measured_watts": measured_w}},
                            )
                            pin_power_map = {only_pin: measured_w}
                        elif len(active_by_pin) > 1:
                            # Nhiều kênh cùng bật -> phân bổ công suất thực theo tỉ lệ measured_watts đã học
                            weights = {}
                            for pin, dev in active_by_pin.items():
                                mw = dev.get("measured_watts")
                                if isinstance(mw, (int, float)) and mw > 0.2:
                                    weights[pin] = float(mw)
                                else:
                                    weights[pin] = default_watts.get(str(dev.get("type", "unknown")).lower(), 20.0)
                            w_sum = sum(weights.values()) or 1.0
                            pin_power_map = {
                                pin: round(net_p * (w / w_sum), 1)
                                for pin, w in weights.items()
                            }
                        else:
                            pin_power_map = {}

                        for d in all_devs:
                            did = d.get("device_id")
                            pin = d.get("gpio_pin")
                            is_on = bool(d.get("status", False))
                            ac_ok = d.get("ac_present")
                            hw_fault = bool(d.get("hw_fault", False))
                            if pin in relay_pins:
                                ch_on = is_on or bool(ac_ok)
                                ch_v = v_line if ch_on else 0.0
                                ch_w = pin_power_map.get(pin, 0.0) if ch_on else 0.0
                                ch_i = round(ch_w / max(ch_v * pf_val, 1.0), 3) if (ch_on and ch_v > 10.0) else 0.0
                                per_device[did] = {
                                    "gpio_pin": pin,
                                    "voltage": ch_v,
                                    "power": ch_w,
                                    "current": ch_i,
                                    "ac_present": bool(ac_ok) if ac_ok is not None else is_on,
                                    "hw_fault": hw_fault,
                                    "measured_watts": d.get("measured_watts"),
                                }

                    snapshot = {
                        "type": "power",
                        "node_id": power_doc["node_id"],
                        "voltage": power_doc["voltage"],
                        "current": power_doc["current"],
                        "power": power_doc["power"],
                        "energy": power_doc["energy"],
                        "frequency": power_doc["frequency"],
                        "pf": power_doc["pf"],
                        "idle_power": round(self.idle_power_w, 1),
                        "per_device": per_device,
                        "timestamp": power_doc["timestamp"].isoformat() + "Z",
                    }
                    self.latest_power_snapshot = snapshot

                    from app.services.websocket_manager import ws_manager
                    await ws_manager.broadcast(snapshot)

                if self.loop is not None and self.loop.is_running():
                    asyncio.run_coroutine_threadsafe(save_and_broadcast_power(), self.loop)
            except Exception as e:
                print(f"❌ Lỗi xử lý dữ liệu PZEM-004T: {e}")

        # === XỬ LÝ CẢNH BÁO PHẦN CỨNG LINHV3 (AC_SENSE MISMATCH / QUÁ TẢI) ===
        elif topic == "smarthome/alerts/hardware":
            import json
            from app.core.database import db
            try:
                alert = json.loads(payload)
                msg_text = alert.get("message", "Cảnh báo phần cứng bo mạch LINHV3!")

                async def save_and_broadcast_hw_alert():
                    if db.db is not None:
                        await db.db["hardware_alerts"].insert_one({
                            **alert,
                            "timestamp": datetime.utcnow(),
                        })
                    from app.services.websocket_manager import ws_manager
                    await ws_manager.broadcast({
                        "type": "ai_alert",
                        "alert_type": "hardware",
                        "code": alert.get("code", "hardware_fault"),
                        "channel": alert.get("channel", 0),
                        "message": msg_text,
                    })

                if self.loop is not None and self.loop.is_running():
                    asyncio.run_coroutine_threadsafe(save_and_broadcast_hw_alert(), self.loop)
            except Exception as e:
                print(f"❌ Lỗi xử lý cảnh báo phần cứng: {e}")

        # === XỬ LÝ TRẠNG THÁI THIẾT BỊ TỪ NÚT BẤM VẬT LÝ TRÊN ESP32 ===
        elif topic.startswith("smarthome/devices/") and topic.endswith("/status"):
            try:
                import json
                from app.services.websocket_manager import ws_manager
                device_data = json.loads(payload)

                async def broadcast_device_status():
                    from app.core.database import db
                    if db.db is not None:
                        collection = db.db["devices"]
                        all_devices = await collection.find({}).to_list(100)

                        # Map relay → GPIO pin (đồng bộ theo config.py / ESP32-S3 N8R2 pins_config.h)
                        relay_gpio_map = settings.ESP32_RELAY_PIN_MAP

                        for relay_key, gpio_pin in relay_gpio_map.items():
                            physical_state = device_data.get(relay_key)
                            if physical_state is None:
                                continue

                            # Đọc thêm phản hồi tải thực AC_SENSE & cờ lỗi nếu có (LINHV3)
                            ch_suffix = relay_key.replace("relay", "")
                            ac_present = device_data.get(f"ac_sense{ch_suffix}")
                            hw_fault = device_data.get(f"fault{ch_suffix}")

                            from app.services.device_control_service import get_device_authorized_emails
                            for device in all_devices:
                                if device.get("gpio_pin") == gpio_pin:
                                    logical_status = not physical_state if device.get("is_inverted") else physical_state
                                    set_fields = {
                                        "status": logical_status,
                                        "updated_at": datetime.utcnow(),
                                    }
                                    if ac_present is not None:
                                        set_fields["ac_present"] = bool(ac_present)
                                    if hw_fault is not None:
                                        set_fields["hw_fault"] = bool(hw_fault)

                                    await collection.update_one(
                                        {"device_id": device["device_id"]},
                                        {"$set": set_fields}
                                    )
                                    await db.db["device_logs"].insert_one({
                                        "device_id": device["device_id"],
                                        "status": logical_status,
                                        "ac_present": ac_present,
                                        "source": "physical_button",
                                        "timestamp": datetime.utcnow()
                                    })
                                    ws_payload = {
                                        "device_id": device["device_id"],
                                        "status": logical_status,
                                    }
                                    if ac_present is not None:
                                        ws_payload["ac_present"] = bool(ac_present)
                                    if hw_fault is not None:
                                        ws_payload["hw_fault"] = bool(hw_fault)
                                    allowed_emails = await get_device_authorized_emails(device)
                                    await ws_manager.broadcast_to_users(
                                        {
                                            "event": "device_update",
                                            "data": ws_payload
                                        },
                                        allowed_emails=allowed_emails,
                                    )
                                    print(f"🔘 Nút bấm / LINHV3: {device['device_id']} → {logical_status} (AC={ac_present})")

                if self.loop is not None and self.loop.is_running():
                    asyncio.run_coroutine_threadsafe(broadcast_device_status(), self.loop)
            except Exception as e:
                print(f"❌ Lỗi broadcast device status: {e}")

        # === LƯU IP ĐỘNG CỦA ESP32-CAM ===
        elif topic == "smarthome/camera/ip":
            print(f"📸 NHẬN ĐƯỢC IP CAMERA TỪ MQTT: {payload}")
            try:
                import json
                from app.core.database import db
                cam_data = json.loads(payload)
                ip_address = cam_data.get("ip")
                if ip_address and db.db is not None:
                    async def save_cam_ip():
                        # ✅ FIX: datetime đã được import ở đầu file, không còn lỗi NameError
                        await db.db["settings"].update_one(
                            {"type": "camera_config"},
                            {"$set": {"ip": ip_address, "updated_at": datetime.utcnow()}},
                            upsert=True
                        )
                        print(f"📸 Cập nhật IP ESP32-CAM thành công: {ip_address}")

                    if self.loop is not None and self.loop.is_running():
                        asyncio.run_coroutine_threadsafe(save_cam_ip(), self.loop)
            except Exception as e:
                print(f"❌ Lỗi lưu IP Camera: {e}")

    async def publish(self, topic: str, payload: str):
        if not self.client or not self.connected:
            print(f"⚠️ MQTT chưa kết nối, thử kết nối lại trước khi publish: {topic}")
            await self.start()  # Thử reconnect nhanh

        if self.client and self.connected:
            try:
                info = self.client.publish(topic, payload, qos=1)  # QoS 1: đảm bảo gửi ít nhất 1 lần
                info.wait_for_publish(timeout=2)
                print(f"📤 Published to {topic}: {payload}")
                return True
            except Exception as e:
                print(f"❌ Lỗi khi publish MQTT: {e}")

        print(f"❌ Không thể gửi lệnh tới {topic}")
        return False


mqtt = MQTTService()
