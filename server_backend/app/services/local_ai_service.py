"""
Local SmartHome AI Service - Chạy 100% nội bộ, KHÔNG cần API Key ngoài.
Kết hợp:
1. Mô hình phân loại ý định (Multinomial Naive Bayes + N-gram) được huấn luyện sẵn trên tập dữ liệu tiếng Việt/Anh SmartHome.
2. Bộ nhận diện thực thể thông minh (tên thiết bị, loại thiết bị, phòng, không dấu + fuzzy matching).
3. Hỗ trợ mở rộng Ollama (local LLM trên GPU nếu người dùng bật OLLAMA_MODEL) hoặc Groq (nếu có key).
"""
from __future__ import annotations

import difflib
import json
import math
import random
import re
import unicodedata
from collections import Counter, defaultdict
from typing import Any

import httpx
from app.core.config import settings
from app.core.database import db
from app.services.context_service import get_vietnam_time_context, get_outdoor_weather


def normalize_vi(text: str) -> str:
    """Chuẩn hóa tiếng Việt về chữ thường không dấu, giữ chữ và số."""
    if not text:
        return ""
    text = text.lower().replace("đ", "d")
    text = unicodedata.normalize("NFD", text)
    text = "".join(ch for ch in text if unicodedata.category(ch) != "Mn")
    text = re.sub(r"[^a-z0-9\s_]", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def _extract_features(norm_text: str) -> list[str]:
    tokens = norm_text.split()
    feats = list(tokens)
    for i in range(len(tokens) - 1):
        feats.append(f"{tokens[i]}_{tokens[i + 1]}")
    return feats


# Tập huấn luyện gọn, chất lượng cao cho trợ lý AI SmartHome tiếng Việt + tiếng Anh
TRAINING_SAMPLES: list[tuple[str, str]] = [
    # turn_on
    ("bat den phong khach", "turn_on"),
    ("mo den phong ngu len", "turn_on"),
    ("bat quat len di", "turn_on"),
    ("mo may lanh phong khach", "turn_on"),
    ("bat dieu hoa gium minh", "turn_on"),
    ("cho den sang len nha", "turn_on"),
    ("bat het den trong nha", "turn_on"),
    ("mo tat ca thiet bi", "turn_on"),
    ("turn on living room light", "turn_on"),
    ("turn on the fan", "turn_on"),
    ("switch on led 1", "turn_on"),
    ("bat led 1 va led 2", "turn_on"),
    ("mo cua phong khach", "turn_on"),
    ("kich hoat quat phong ngu", "turn_on"),
    ("bat den len ban oi", "turn_on"),
    ("len den di nha oi", "turn_on"),
    # turn_off
    ("tat den phong khach", "turn_off"),
    ("tat den phong ngu di", "turn_off"),
    ("ngat quat gium minh", "turn_off"),
    ("tat may lanh di", "turn_off"),
    ("tat dieu hoa nha", "turn_off"),
    ("tat het den di", "turn_off"),
    ("tat tat ca thiet bi", "turn_off"),
    ("dong cua lai", "turn_off"),
    ("turn off bedroom light", "turn_off"),
    ("turn off all lights", "turn_off"),
    ("switch off fan", "turn_off"),
    ("tat led 1 va led 2", "turn_off"),
    ("dung quat lai di", "turn_off"),
    ("khong dung den nua tat di", "turn_off"),
    ("tat dum cai den", "turn_off"),
    # comfort_hot
    ("nong qua troi oi", "comfort_hot"),
    ("trong nha nong qua", "comfort_hot"),
    ("oi buc qua di", "comfort_hot"),
    ("nuc qua lam mat di", "comfort_hot"),
    ("troi hom nay nong ghe", "comfort_hot"),
    ("so hot in here", "comfort_hot"),
    ("mat len ty di nong qua", "comfort_hot"),
    ("nong qua bat mat len nha", "comfort_hot"),
    # comfort_cold
    ("lanh qua troi oi", "comfort_cold"),
    ("ret qua di mat", "comfort_cold"),
    ("trong phong lanh qua", "comfort_cold"),
    ("so cold in here", "comfort_cold"),
    ("hoi lanh roi do", "comfort_cold"),
    ("lanh tay qua", "comfort_cold"),
    # comfort_dark
    ("toi qua khong thay duong", "comfort_dark"),
    ("trong phong toi om", "comfort_dark"),
    ("toi thui a", "comfort_dark"),
    ("it is too dark here", "comfort_dark"),
    ("thieu anh sang qua", "comfort_dark"),
    # scene_sleep
    ("di ngu thoi", "scene_sleep"),
    ("chuc ngu ngon nha", "scene_sleep"),
    ("minh di ngu day", "scene_sleep"),
    ("buon ngu qua di ngu", "scene_sleep"),
    ("good night", "scene_sleep"),
    ("che do di ngu", "scene_sleep"),
    # scene_leave
    ("minh ra ngoai day", "scene_leave"),
    ("di lam day nha o lai vui", "scene_leave"),
    ("ra khoi nha roi", "scene_leave"),
    ("leaving home now", "scene_leave"),
    ("che do ra ngoai", "scene_leave"),
    # scene_home
    ("minh ve nha roi ne", "scene_home"),
    ("ve toi nha roi", "scene_home"),
    ("i am home", "scene_home"),
    ("che do ve nha", "scene_home"),
    # query_sensor
    ("nhiet do bao nhieu roi", "query_sensor"),
    ("trong nha bao nhieu do", "query_sensor"),
    ("do am hien tai la bao nhieu", "query_sensor"),
    ("thoi tiet trong nha the nao", "query_sensor"),
    ("check temperature and humidity", "query_sensor"),
    ("xem cam bien nhiet do", "query_sensor"),
    ("phong hien tai nong hay mat", "query_sensor"),
    # query_status
    ("thiet bi nao dang bat", "query_status"),
    ("den nao dang sang vay", "query_status"),
    ("kiem tra trang thai thiet bi", "query_status"),
    ("nha co nhung thiet bi nao", "query_status"),
    ("danh sach thiet bi", "query_status"),
    ("list all devices", "query_status"),
    ("what devices are on", "query_status"),
    # greeting
    ("chao nha", "greeting"),
    ("xin chao", "greeting"),
    ("hello", "greeting"),
    ("hi ban", "greeting"),
    ("ban la ai", "greeting"),
    ("ban lam duoc gi", "greeting"),
    ("cam on nha nhieu nha", "greeting"),
    ("thank you", "greeting"),
    ("oke cam on", "greeting"),
]

TYPE_SYNONYMS: dict[str, set[str]] = {
    "light": {"den", "led", "bong", "light", "lamp", "anh sang"},
    "led": {"den", "led", "bong", "light", "lamp", "anh sang"},
    "fan": {"quat", "fan", "gio"},
    "ac": {"dieu hoa", "may lanh", "ac", "aircon"},
    "door": {"cua", "khoa", "cong", "door", "lock"},
}

ALL_QUANTIFIERS = {"tat ca", "het", "toan bo", "all", "moi", "ca nha", "het tron"}


class SmartHomeIntentModel:
    """Mô hình Multinomial Naive Bayes huấn luyện trực tiếp trong Python (<10ms)."""

    def __init__(self, samples: list[tuple[str, str]]):
        self.class_counts: Counter[str] = Counter()
        self.feature_counts: dict[str, Counter[str]] = defaultdict(Counter)
        self.class_total_feats: Counter[str] = Counter()
        self.vocab: set[str] = set()
        self.total_docs = 0
        self._train(samples)

    def _train(self, samples: list[tuple[str, str]]) -> None:
        for text, label in samples:
            norm = normalize_vi(text)
            feats = _extract_features(norm)
            self.class_counts[label] += 1
            self.total_docs += 1
            for f in feats:
                self.feature_counts[label][f] += 1
                self.class_total_feats[label] += 1
                self.vocab.add(f)

    def predict(self, text: str) -> tuple[str, float]:
        norm = normalize_vi(text)
        feats = _extract_features(norm)
        if not feats:
            return "greeting", 0.5

        vocab_size = max(len(self.vocab), 1)
        log_scores: dict[str, float] = {}

        for label, c_count in self.class_counts.items():
            score = math.log(c_count / self.total_docs)
            denom = self.class_total_feats[label] + vocab_size
            f_counter = self.feature_counts[label]
            for f in feats:
                score += math.log((f_counter[f] + 1.0) / denom)
            log_scores[label] = score

        max_score = max(log_scores.values())
        exp_scores = {k: math.exp(v - max_score) for k, v in log_scores.items()}
        total_exp = sum(exp_scores.values())
        best_label = max(exp_scores, key=exp_scores.get)
        confidence = exp_scores[best_label] / total_exp
        return best_label, confidence


class LocalSmartHomeAI:
    MAX_HISTORY_MESSAGES = 24  # Nhớ tới 12 lượt hội thoại hai chiều, lưu bền vững trong MongoDB

    def __init__(self):
        self.intent_model = SmartHomeIntentModel(TRAINING_SAMPLES)
        self._histories: dict[str, list[dict[str, str]]] = defaultdict(list)

    async def _load_history(self, session_id: str) -> list[dict[str, str]]:
        if session_id in self._histories and self._histories[session_id]:
            return self._histories[session_id][-self.MAX_HISTORY_MESSAGES :]
        if db.db is not None:
            try:
                doc = await db.db["ai_conversations"].find_one({"session_id": session_id})
                if doc and isinstance(doc.get("messages"), list):
                    msgs = [
                        {"role": m["role"], "content": m["content"]}
                        for m in doc["messages"][-self.MAX_HISTORY_MESSAGES :]
                        if isinstance(m, dict) and "role" in m and "content" in m
                    ]
                    self._histories[session_id] = msgs
                    return msgs
            except Exception:
                pass
        return []

    async def _push_history(self, session_id: str, user_msg: str, reply: str) -> None:
        hist = self._histories[session_id]
        hist.append({"role": "user", "content": user_msg})
        hist.append({"role": "assistant", "content": reply})
        if len(hist) > self.MAX_HISTORY_MESSAGES:
            self._histories[session_id] = hist[-self.MAX_HISTORY_MESSAGES :]
        if db.db is not None:
            try:
                await db.db["ai_conversations"].update_one(
                    {"session_id": session_id},
                    {"$set": {"messages": self._histories[session_id]}},
                    upsert=True,
                )
            except Exception:
                pass

    async def clear_history(self, session_id: str) -> None:
        self._histories.pop(session_id, None)
        if db.db is not None:
            try:
                await db.db["ai_conversations"].delete_one({"session_id": session_id})
            except Exception:
                pass

    def _override_intent_by_strong_signals(self, norm: str, predicted: str) -> str:
        """Đảm bảo độ chính xác gần như tuyệt đối với từ khóa hành động rõ ràng."""
        if any(
            k in norm
            for k in (
                "may gio",
                "gio roi",
                "hom nay ngay",
                "hom nay thu",
                "ngay may",
                "thu may",
                "what time",
                "what date",
            )
        ):
            return "query_time"
        if any(
            k in norm
            for k in (
                "ngoai troi",
                "thoi tiet",
                "co mua khong",
                "troi mua",
                "troi nang",
                "weather",
                "outside",
            )
        ):
            return "query_weather"
        if any(k in norm for k in ("nhiet do", "do am", "bao nhieu do", "temperature", "humidity")):
            return "query_sensor"
        if any(
            k in norm
            for k in (
                "dang bat",
                "dang sang",
                "trang thai",
                "thiet bi nao",
                "den nao",
                "danh sach thiet bi",
                "co nhung thiet bi",
                "what devices",
            )
        ):
            return "query_status"

        tokens = set(norm.split())
        has_on = bool(tokens & {"bat", "mo", "on", "sang", "kich"})
        has_off = bool(tokens & {"tat", "ngat", "off", "dong", "dung"})

        if has_on and not has_off:
            return "turn_on"
        if has_off and not has_on:
            return "turn_off"
        return predicted

    def _match_devices(
        self,
        norm_text: str,
        all_devices: list[dict[str, Any]],
        preferred_types: set[str] | None = None,
    ) -> list[dict[str, Any]]:
        if not all_devices:
            return []

        wants_all = any(q in norm_text for q in ALL_QUANTIFIERS)

        # Phát hiện loại thiết bị người dùng nhắc tới
        mentioned_types: set[str] = set()
        for dev_type, synonyms in TYPE_SYNONYMS.items():
            for syn in synonyms:
                if re.search(rf"\b{re.escape(syn)}\b", norm_text):
                    mentioned_types.add(dev_type)

        # Nếu là câu lệnh ngữ cảnh gián tiếp (nóng quá / tối quá...) và user không nêu loại cụ thể
        if not mentioned_types and preferred_types:
            mentioned_types = set(preferred_types)

        # Chấm điểm từng thiết bị dựa trên ID, tên, phòng và loại
        scored: list[tuple[float, dict[str, Any]]] = []
        exact_id_matches: list[dict[str, Any]] = []

        for d in all_devices:
            d_id = normalize_vi(str(d.get("device_id", "")))
            d_name = normalize_vi(str(d.get("name", "")))
            d_room = normalize_vi(str(d.get("room", "")))
            d_type = normalize_vi(str(d.get("type", "")))
            if d_type == "led":
                d_type_norm = "light"
            else:
                d_type_norm = d_type

            if d_id and (d_id in norm_text or d_id.replace("_", " ") in norm_text):
                exact_id_matches.append(d)
                continue

            score = 0.0
            type_ok = (not mentioned_types) or (d_type in mentioned_types) or (d_type_norm in mentioned_types)

            # Khớp trực tiếp tên đầy đủ
            if d_name and d_name in norm_text:
                score += 6.0

            # Khớp phòng (rất quan trọng: "phòng khách", "phòng ngủ"...)
            if d_room:
                if d_room in norm_text:
                    score += 4.5
                else:
                    room_words = [w for w in d_room.split() if w not in {"phong", "room"}]
                    for rw in room_words:
                        if rw and re.search(rf"\b{re.escape(rw)}\b", norm_text):
                            score += 3.2
                        elif rw:
                            # Fuzzy cho lỗi chính tả giọng nói
                            for uw in norm_text.split():
                                if len(uw) >= 3 and difflib.SequenceMatcher(None, rw, uw).ratio() >= 0.80:
                                    score += 2.2
                                    break

            # Khớp từ trong tên thiết bị (bỏ stop words chung)
            stop_words = {"den", "quat", "may", "cua", "phong", "device", "led", "the"}
            name_words = [w for w in d_name.split() if w not in stop_words and len(w) >= 2]
            for nw in name_words:
                if re.search(rf"\b{re.escape(nw)}\b", norm_text):
                    score += 2.0

            # Điểm thưởng khi đúng loại thiết bị
            if mentioned_types and type_ok:
                score += 1.5
            elif mentioned_types and not type_ok:
                score -= 3.0

            if score > 0:
                scored.append((score, d))

        if exact_id_matches:
            return exact_id_matches

        # Nếu user nói "tắt hết đèn" / "bật tất cả"
        if wants_all:
            if mentioned_types:
                filtered = [
                    d for d in all_devices
                    if normalize_vi(str(d.get("type", ""))) in mentioned_types
                    or (normalize_vi(str(d.get("type", ""))) == "led" and "light" in mentioned_types)
                ]
                return filtered if filtered else all_devices
            return all_devices

        if not scored:
            return []

        scored.sort(key=lambda item: item[0], reverse=True)
        top_score = scored[0][0]

        # Nếu có nhiều thiết bị cùng điểm cao (vd: "bật đèn phòng khách và phòng ngủ" hoặc "bật đèn")
        selected = [d for s, d in scored if s >= max(top_score - 0.8, 1.5)]
        return selected

    async def _try_ollama(
        self,
        message: str,
        all_devices: list[dict[str, Any]],
        sensor: dict[str, Any] | None,
        *,
        assistant_name: str = "Nova",
        session_id: str = "default",
        time_ctx: dict[str, Any] | None = None,
        weather_ctx: dict[str, Any] | None = None,
    ) -> dict[str, Any] | None:
        if not settings.OLLAMA_MODEL:
            return None
        try:
            dev_lines = [
                f"- Tên: {d.get('name')}, ID: {d.get('device_id')}, Phòng: {d.get('room', '')}, Loại: {d.get('type', '')}, Trạng thái: {'Đang bật' if d.get('status') else 'Đang tắt'}"
                for d in all_devices
            ]
            sensor_str = (
                f"Nhiệt độ trong nhà {sensor.get('temperature', '--')} độ C, độ ẩm {sensor.get('humidity', '--')} phần trăm"
                if sensor
                else "Chưa có dữ liệu cảm biến trong nhà"
            )
            time_str = time_ctx["summary"] if time_ctx else ""
            weather_str = (
                weather_ctx["summary"] if weather_ctx else "Chưa cập nhật thời tiết ngoài trời"
            )
            prompt = (
                f"Bạn là {assistant_name}, trợ lý nhà thông minh nói tiếng Việt tự nhiên, ấm áp và thông minh như một người bạn thân.\n"
                f"Hiện tại: {time_str}.\n"
                f"Ngoài trời: {weather_str}\n"
                f"Trong nhà: {sensor_str}.\n"
                "Thiết bị hiện có:\n"
                + ("\n".join(dev_lines) if dev_lines else "Chưa có thiết bị nào")
                + "\n\nNGUYÊN TẮC:\n"
                f"1. Nói tiếng Việt đời thường, tự nhiên, gần gũi (xưng 'mình' gọi 'bạn'), KHÔNG bao giờ tự gọi tên '{assistant_name}' như đang gọi người dùng, KHÔNG dịch thô kiểu máy, KHÔNG dùng emoji hay ký tự đặc biệt.\n"
                "2. Luôn nhớ mạch trò chuyện phía trước để đối đáp liền mạch, có cảm xúc khi bạn ấy tâm sự hay tán gẫu. Trả lời gọn gàng 1 đến 3 câu để đọc thành tiếng thật hay.\n"
                "3. CHỈ điền `device_id` và `action` (true/false) khi có yêu cầu bật/tắt thiết bị trong danh sách; nếu chỉ trò chuyện, hỏi giờ, hỏi thời tiết hoặc trạng thái thì để `device_id`: [] và `action`: null.\n"
                'Ví dụ: "tối quá bật đèn phòng khách đi" -> {"device_id":["led_1"],"action":true,"reply":"Mình bật đèn phòng khách lên cho sáng rồi nhé."}\n'
                'Ví dụ: "hôm nay mệt quá" -> {"device_id":[],"action":null,"reply":"Thương ghê, hôm nay có chuyện gì làm bạn mệt thế, kể mình nghe đi."}'
            )

            history = await self._load_history(session_id)
            messages = [{"role": "system", "content": prompt}]
            messages.extend(history)
            messages.append({"role": "user", "content": message})

            async with httpx.AsyncClient(timeout=20.0) as client:
                res = await client.post(
                    f"{settings.OLLAMA_URL.rstrip('/')}/api/chat",
                    json={
                        "model": settings.OLLAMA_MODEL,
                        "stream": False,
                        "format": {
                            "type": "object",
                            "properties": {
                                "device_id": {"type": "array", "items": {"type": "string"}},
                                "action": {"type": ["boolean", "null"]},
                                "reply": {"type": "string"},
                            },
                            "required": ["device_id", "action", "reply"],
                        },
                        "keep_alive": "60m",
                        "options": {
                            "temperature": 0.55,
                            "top_p": 0.9,
                            "repeat_penalty": 1.12,
                            "num_ctx": 4096,
                            "num_predict": 200,
                        },
                        "messages": messages,
                    },
                )
                if res.status_code == 200:
                    content = res.json().get("message", {}).get("content", "")
                    parsed = json.loads(content.replace("```json", "").replace("```", "").strip())
                    if isinstance(parsed, dict) and "reply" in parsed:
                        parsed["engine"] = f"ollama:{settings.OLLAMA_MODEL}"
                        return parsed
        except Exception as e:
            print(f"⚠️ Ollama local chưa sẵn sàng, chuyển sang Local NLU: {e}")
        return None

    async def chat(
        self,
        message: str,
        all_devices: list[dict[str, Any]],
        sensor: dict[str, Any] | None = None,
        *,
        assistant_name: str = "Nova",
        session_id: str = "default",
    ) -> dict[str, Any]:
        time_ctx = get_vietnam_time_context()
        weather_ctx = await get_outdoor_weather()

        # 1. Ưu tiên Local LLM (Ollama Qwen2.5-3B trên GPU) để trò chuyện tự nhiên + nhớ ngữ cảnh
        ollama_res = await self._try_ollama(
            message,
            all_devices,
            sensor,
            assistant_name=assistant_name,
            session_id=session_id,
            time_ctx=time_ctx,
            weather_ctx=weather_ctx,
        )
        if ollama_res and "reply" in ollama_res:
            valid_ids = {d.get("device_id") for d in all_devices}
            llm_ids = ollama_res.get("device_id") or []
            if isinstance(llm_ids, str):
                llm_ids = [llm_ids] if llm_ids != "none" else []
            llm_ids = [i for i in llm_ids if i in valid_ids]

            norm_check = normalize_vi(message)
            raw_i, _ = self.intent_model.predict(norm_check)
            det_i = self._override_intent_by_strong_signals(norm_check, raw_i)
            control_intents = {
                "turn_on",
                "turn_off",
                "comfort_hot",
                "comfort_cold",
                "comfort_dark",
                "scene_sleep",
                "scene_leave",
                "scene_home",
            }
            control_keywords = {
                "bat", "mo", "tat", "ngat", "on", "off", "dong",
                "nong", "lanh", "toi", "di ngu", "ra ngoai", "ve nha",
            }
            has_control_signal = (det_i in control_intents) or any(
                re.search(rf"\b{re.escape(k)}\b", norm_check) for k in control_keywords
            )

            # Chống ảo giác: nếu chỉ đang tán gẫu (vd: "trà sữa đường đen") thì KHÔNG tự ý bật/tắt thiết bị
            if not has_control_signal:
                ollama_res["device_id"] = []
                ollama_res["action"] = None
            else:
                ollama_res["device_id"] = llm_ids
                if not llm_ids or ollama_res.get("action") is None:
                    if det_i in ("turn_on", "turn_off", "scene_sleep", "scene_leave"):
                        fallback_action = det_i == "turn_on"
                        pref = {"light", "led"} if det_i == "scene_sleep" else None
                        matched = (
                            list(all_devices)
                            if det_i == "scene_leave"
                            else self._match_devices(norm_check, all_devices, preferred_types=pref)
                        )
                        if matched:
                            ollama_res["device_id"] = [d["device_id"] for d in matched]
                            ollama_res["action"] = fallback_action

            await self._push_history(session_id, message, str(ollama_res.get("reply", "")))
            return ollama_res

        # 2. Fallback: Local SmartHome NLU (khi chưa bật Ollama)
        norm = normalize_vi(message)
        raw_intent, conf = self.intent_model.predict(norm)
        intent = self._override_intent_by_strong_signals(norm, raw_intent)

        if intent == "query_time":
            reply = f"Bây giờ là {time_ctx['time']} {time_ctx['period']}, hôm nay là {time_ctx['weekday']} ngày {time_ctx['date']} nha."
            await self._push_history(session_id, message, reply)
            return {"device_id": [], "action": None, "reply": reply, "engine": "local_ai", "intent": intent}

        if intent == "query_weather":
            reply = (
                weather_ctx["summary"]
                if weather_ctx
                else "Mình tạm chưa kết nối được trạm thời tiết ngoài trời, bạn thử lại sau chút nhé."
            )
            await self._push_history(session_id, message, reply)
            return {"device_id": [], "action": None, "reply": reply, "engine": "local_ai", "intent": intent}

        # --- Hỏi cảm biến nhiệt độ / độ ẩm ---
        if intent == "query_sensor":
            if sensor:
                temp = sensor.get("temperature", "--")
                hum = sensor.get("humidity", "--")
                vibe = "hơi nóng đó nha, cần mình bật quạt không?" if isinstance(temp, (int, float)) and temp >= 30 else "khá dễ chịu luôn nè!"
                return {
                    "device_id": [],
                    "action": None,
                    "reply": f"Trong nhà hiện tại là {temp}°C và độ ẩm {hum}%, {vibe}",
                    "engine": "local_ai",
                    "intent": intent,
                    "confidence": round(conf, 2),
                }
            return {
                "device_id": [],
                "action": None,
                "reply": "Chưa nhận được dữ liệu mới từ cảm biến DHT11 bạn ơi!",
                "engine": "local_ai",
                "intent": intent,
            }

        # --- Hỏi trạng thái thiết bị ---
        if intent == "query_status":
            if not all_devices:
                return {
                    "device_id": [],
                    "action": None,
                    "reply": "Hiện chưa có thiết bị nào trong nhà hết á!",
                    "engine": "local_ai",
                    "intent": intent,
                }
            on_devs = [d.get("name", d.get("device_id")) for d in all_devices if d.get("status")]
            if on_devs:
                reply = f"Hiện đang bật {len(on_devs)}/{len(all_devices)} thiết bị: {', '.join(on_devs)} nha!"
            else:
                reply = f"Tất cả {len(all_devices)} thiết bị hiện đều đang tắt hết, siêu tiết kiệm điện luôn!"
            return {
                "device_id": [],
                "action": None,
                "reply": reply,
                "engine": "local_ai",
                "intent": intent,
            }

        # --- Chào hỏi / trò chuyện ---
        if intent == "greeting":
            if any(k in norm for k in ("cam on", "thank")):
                reply = "Không có chi nè, cần bật tắt gì cứ gọi 'Nhà' một tiếng nha!"
            elif any(k in norm for k in ("la ai", "lam duoc gi")):
                reply = "Mình là Nhà — trợ lý AI chạy local 100% không cần API! Bạn cứ bảo 'bật đèn phòng khách', 'tắt hết đèn', 'nóng quá' hay 'nhiệt độ bao nhiêu' là mình xử lý liền."
            else:
                reply = "Hế lô bạn yêu! Hôm nay muốn mình bật đèn, mở quạt hay kiểm tra nhiệt độ phòng nào nè?"
            return {
                "device_id": [],
                "action": None,
                "reply": reply,
                "engine": "local_ai",
                "intent": intent,
            }

        # --- Các ngữ cảnh & điều khiển thiết bị ---
        action: bool | None = None
        preferred_types: set[str] | None = None
        custom_prefix = ""

        if intent == "turn_on":
            action = True
        elif intent == "turn_off":
            action = False
        elif intent == "comfort_hot":
            action = True
            preferred_types = {"fan", "ac"}
            custom_prefix = "Trời nóng là phải giải nhiệt liền! "
        elif intent == "comfort_cold":
            action = False
            preferred_types = {"fan", "ac"}
            custom_prefix = "Lạnh rồi để mình giảm gió lại nha! "
        elif intent == "comfort_dark":
            action = True
            preferred_types = {"light", "led"}
            custom_prefix = "Tối quá để mình thắp sáng cho nè! "
        elif intent == "scene_sleep":
            action = False
            preferred_types = {"light", "led"}
            custom_prefix = "Chúc bạn ngủ thật ngon nha! "
        elif intent == "scene_leave":
            action = False
            matched = list(all_devices)
            ids = [d["device_id"] for d in matched]
            names = ", ".join(d.get("name", d["device_id"]) for d in matched)
            return {
                "device_id": ids,
                "action": False,
                "reply": f"Đi cẩn thận nha! Mình đã tắt toàn bộ thiết bị ({names}) cho bạn yên tâm rồi đó."
                if ids
                else "Đi cẩn thận nha! Hiện không có thiết bị nào đang bật.",
                "engine": "local_ai",
                "intent": intent,
            }
        elif intent == "scene_home":
            action = True
            preferred_types = {"light", "led"}
            custom_prefix = "Mừng bạn về nhà nha! "

        if action is not None:
            matched = self._match_devices(norm, all_devices, preferred_types=preferred_types)
            if not matched:
                available_names = ", ".join(d.get("name", d.get("device_id", "")) for d in all_devices[:5])
                return {
                    "device_id": [],
                    "action": None,
                    "reply": f"Ui mình chưa tìm thấy thiết bị phù hợp trong danh sách ({available_names or 'trống'}). Bạn nói rõ tên thiết bị hoặc phòng giúp mình nha!",
                    "engine": "local_ai",
                    "intent": intent,
                }

            ids = [d["device_id"] for d in matched]
            names = ", ".join(d.get("name", d["device_id"]) for d in matched)
            verb = "BẬT" if action else "TẮT"
            closings = [
                "xong xuôi luôn nè!",
                "oke la nha!",
                "đỉnh nóc kịch trần luôn!",
                "rồi nha bạn yêu!",
            ]
            return {
                "device_id": ids,
                "action": action,
                "reply": f"{custom_prefix}Mình đã {verb} {names} {random.choice(closings)}",
                "engine": "local_ai",
                "intent": intent,
                "confidence": round(conf, 2),
            }

        return {
            "device_id": [],
            "action": None,
            "reply": "Mình chưa hiểu rõ ý bạn lắm, thử nói 'bật đèn phòng khách' hoặc 'nhiệt độ bao nhiêu' xem sao nha!",
            "engine": "local_ai",
            "intent": intent,
        }

    def evaluate_security_alert(self, now_hour: int) -> dict[str, Any]:
        """Xử lý AI An Ninh cục bộ cho cảm biến PIR (không cần API key)."""
        is_night = now_hour >= 22 or now_hour <= 5
        if is_night:
            return {
                "is_threat": True,
                "action": "turn_on_lights",
                "message": f"🚨 CẢNH BÁO AN NINH ({now_hour}h): Phát hiện chuyển động lạ ban đêm! Đã tự động bật đèn & Flash camera.",
            }
        return {
            "is_threat": False,
            "action": "notify_only",
            "message": f"👀 Thông báo ({now_hour}h): Cảm biến PIR phát hiện có người di chuyển trong nhà.",
        }

    def evaluate_cooling_alert(self, temp: float, hum: float) -> dict[str, Any]:
        """Xử lý AI tự động làm mát cục bộ cho cảm biến DHT11."""
        return {
            "fan_action": True,
            "message": f"Nóng {temp}°C rồi! AI đã tự bật quạt làm mát cho bạn nha! 🌀",
        }


local_ai = LocalSmartHomeAI()
