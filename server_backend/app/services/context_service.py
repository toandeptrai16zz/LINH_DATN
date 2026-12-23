"""
Cung cấp ngữ cảnh thời gian thực cho Trợ lý AI:
- Ngày giờ hiện tại theo múi giờ Việt Nam (UTC+7)
- Thời tiết ngoài trời thực tế (nhiệt độ, cảm nhận, độ ẩm, gió, tình trạng mưa/nắng) qua Open-Meteo (miễn phí, không cần API key, cache 15 phút)
"""
from __future__ import annotations

import time
from datetime import datetime, timedelta, timezone
from typing import Any

import httpx
from app.core.config import settings

VN_TZ = timezone(timedelta(hours=7))

_WEEKDAYS_VI = [
    "Thứ Hai",
    "Thứ Ba",
    "Thứ Tư",
    "Thứ Năm",
    "Thứ Sáu",
    "Thứ Bảy",
    "Chủ Nhật",
]

_WMO_VI: dict[int, str] = {
    0: "trời quang đãng, nắng đẹp",
    1: "trời ít mây",
    2: "có mây rải rác",
    3: "trời nhiều mây, âm u",
    45: "có sương mù",
    48: "có sương mù dày",
    51: "mưa phùn nhẹ",
    53: "mưa phùn vừa",
    55: "mưa phùn dày",
    61: "mưa nhỏ",
    63: "mưa vừa",
    65: "mưa to",
    71: "tuyết nhẹ",
    80: "mưa rào nhẹ",
    81: "mưa rào vừa",
    82: "mưa rào lớn",
    95: "có giông sét",
    96: "giông kèm mưa đá nhẹ",
    99: "giông kèm mưa đá lớn",
}

# Cache vị trí & thời tiết để không làm chậm phản hồi AI
_LOCATION_CACHE: dict[str, Any] = {
    "city": "Hà Nội",
    "lat": 21.0285,
    "lon": 105.8542,
    "fetched_at": 0.0,
}

_WEATHER_CACHE: dict[str, Any] = {
    "data": None,
    "fetched_at": 0.0,
}


def get_vietnam_time_context() -> dict[str, Any]:
    now = datetime.now(VN_TZ)
    hour = now.hour
    if 5 <= hour < 11:
        period = "buổi sáng"
    elif 11 <= hour < 13:
        period = "buổi trưa"
    elif 13 <= hour < 18:
        period = "buổi chiều"
    elif 18 <= hour < 22:
        period = "buổi tối"
    else:
        period = "đêm khuya"

    weekday = _WEEKDAYS_VI[now.weekday()]
    time_str = now.strftime("%H:%M")
    date_str = now.strftime("%d/%m/%Y")
    return {
        "weekday": weekday,
        "time": time_str,
        "date": date_str,
        "period": period,
        "summary": f"{time_str} ({period}), {weekday} ngày {date_str}",
    }


async def _ensure_location() -> dict[str, Any]:
    now_ts = time.time()
    # Mặc định dùng tọa độ Việt Nam cấu hình trong config/env (không gọi ip-api tránh nhận nhầm IP server Singapore)
    if not settings.AUTO_DETECT_LOCATION:
        _LOCATION_CACHE.update(
            {
                "city": settings.DEFAULT_CITY,
                "lat": float(settings.DEFAULT_LAT),
                "lon": float(settings.DEFAULT_LON),
                "fetched_at": now_ts,
            }
        )
        return _LOCATION_CACHE

    if now_ts - _LOCATION_CACHE["fetched_at"] < 6 * 3600 and _LOCATION_CACHE["fetched_at"] > 0:
        return _LOCATION_CACHE
    try:
        async with httpx.AsyncClient(timeout=4.0) as client:
            res = await client.get("http://ip-api.com/json/?fields=status,city,lat,lon")
            if res.status_code == 200:
                info = res.json()
                if info.get("status") == "success" and info.get("lat") and info.get("lon"):
                    _LOCATION_CACHE.update(
                        {
                            "city": info.get("city") or settings.DEFAULT_CITY,
                            "lat": float(info["lat"]),
                            "lon": float(info["lon"]),
                            "fetched_at": now_ts,
                        }
                    )
                    return _LOCATION_CACHE
    except Exception:
        pass
    _LOCATION_CACHE["fetched_at"] = now_ts
    return _LOCATION_CACHE


async def get_outdoor_weather() -> dict[str, Any] | None:
    """Lấy thời tiết ngoài trời hiện tại qua Open-Meteo (cache 15 phút)."""
    now_ts = time.time()
    if _WEATHER_CACHE["data"] is not None and (now_ts - _WEATHER_CACHE["fetched_at"] < 900):
        return _WEATHER_CACHE["data"]

    loc = await _ensure_location()
    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            res = await client.get(
                "https://api.open-meteo.com/v1/forecast",
                params={
                    "latitude": loc["lat"],
                    "longitude": loc["lon"],
                    "current": "temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m",
                    "timezone": "Asia/Bangkok",
                },
            )
            if res.status_code == 200:
                cur = res.json().get("current", {})
                code = int(cur.get("weather_code", 0))
                desc = _WMO_VI.get(code, "trời ổn định")
                temp = cur.get("temperature_2m")
                feels = cur.get("apparent_temperature")
                hum = cur.get("relative_humidity_2m")
                wind = cur.get("wind_speed_10m")

                weather = {
                    "city": loc["city"],
                    "temperature": temp,
                    "feels_like": feels,
                    "humidity": hum,
                    "wind_speed": wind,
                    "condition": desc,
                    "summary": (
                        f"Ngoài trời tại {loc['city']} hiện khoảng {temp} độ C "
                        f"(cảm giác như {feels} độ C), độ ẩm {hum} phần trăm, gió {wind} km/h, {desc}."
                    ),
                }
                _WEATHER_CACHE["data"] = weather
                _WEATHER_CACHE["fetched_at"] = now_ts
                return weather
    except Exception as e:
        print(f"⚠️ Không lấy được thời tiết ngoài trời: {e}")

    return _WEATHER_CACHE["data"]
