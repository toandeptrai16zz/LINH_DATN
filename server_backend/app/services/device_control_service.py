from datetime import datetime
from typing import Any, Optional
import json
from fastapi import HTTPException

from app.core.database import db
from app.core.config import settings
from app.services.mqtt_service import mqtt
from app.services.websocket_manager import ws_manager

FIRMWARE_DEVICE_IDS = ["led_1", "led_2", "fan_1", "ac_1", "den_ngu", "den_phong_khach"]

AC_MIN_TEMP = 16
AC_MAX_TEMP = 30
AC_DEFAULT_TEMP = 25

AC_MODES = ["cool", "dry", "fan", "heat", "auto"]
AC_FAN_SPEEDS = ["auto", "low", "medium", "high"]
IR_PROTOCOLS = [
    "DAIKIN",
    "PANASONIC",
    "LG",
    "SAMSUNG",
    "MITSUBISHI",
    "GREE",
    "CASPER",
    "COOLIX",
    "TOSHIBA",
    "SHARP",
    "NEC",
    "RAW",
]

VALID_SHARE_ROLES = {"view", "control", "admin"}


def clamp_ac_temp(value: Any) -> int:
    try:
        t = int(round(float(value)))
    except Exception:
        return AC_DEFAULT_TEMP
    return max(AC_MIN_TEMP, min(AC_MAX_TEMP, t))


def default_ir_config(device_type: str = "") -> dict[str, Any]:
    is_ac = device_type == "ac"
    return {
        "enabled": is_ac,
        "protocol": "DAIKIN",
        "ir_node_id": "esp_ir_1",
    }


def normalize_device_doc(
    doc: dict[str, Any],
    user_email: Optional[str] = None,
    share_role: Optional[str] = None,
) -> dict[str, Any]:
    d = dict(doc)
    d.pop("_id", None)
    dev_type = str(d.get("type", "unknown")).lower()
    d["has_firmware"] = (
        d.get("device_id") in FIRMWARE_DEVICE_IDS
        or d.get("gpio_pin") is not None
        or (isinstance(d.get("ir_config"), dict) and d["ir_config"].get("enabled") is True)
    )
    if d.get("gpio_pin") is not None:
        for label, pin in settings.ESP32_PIN_MAP.items():
            if pin == d["gpio_pin"]:
                d["pin_label"] = label
                break

    if dev_type == "ac":
        raw_temp = d.get("temperature")
        if raw_temp is None or (isinstance(raw_temp, (int, float)) and raw_temp < AC_MIN_TEMP):
            raw_val = d.get("value")
            if isinstance(raw_val, (int, float)) and AC_MIN_TEMP <= raw_val <= AC_MAX_TEMP:
                raw_temp = raw_val
            else:
                raw_temp = AC_DEFAULT_TEMP
        temp = clamp_ac_temp(raw_temp)
        d["temperature"] = temp
        d["value"] = float(temp)
        d["ac_mode"] = d.get("ac_mode") if d.get("ac_mode") in AC_MODES else "cool"
        d["fan_speed"] = d.get("fan_speed") if d.get("fan_speed") in AC_FAN_SPEEDS else "auto"
        d["swing"] = bool(d.get("swing", False))
        ir_cfg = d.get("ir_config")
        if not isinstance(ir_cfg, dict):
            d["ir_config"] = default_ir_config("ac")
        else:
            d["ir_config"] = {
                "enabled": bool(ir_cfg.get("enabled", True)),
                "protocol": str(ir_cfg.get("protocol", "DAIKIN")).upper(),
                "ir_node_id": str(ir_cfg.get("ir_node_id") or "esp_ir_1"),
            }

    owner_email = (d.get("owner_email") or "").strip().lower()
    me = (user_email or "").strip().lower()
    if share_role:
        d["access_role"] = share_role
        d["is_shared"] = True
    elif not me or not owner_email or owner_email == me:
        d["access_role"] = "owner"
        d["is_shared"] = False
    else:
        d["access_role"] = "view"
        d["is_shared"] = True

    return d


async def get_user_device_role(
    device: dict[str, Any],
    user_email: Optional[str],
) -> Optional[str]:
    """Trả về 'owner' | 'admin' | 'control' | 'view' hoặc None nếu không có quyền."""
    if not user_email:
        return "owner"  # Backward-compatible cho script/curl nội bộ không kèm JWT

    me = user_email.strip().lower()
    owner_email = (device.get("owner_email") or "").strip().lower()

    if not owner_email or owner_email == me:
        return "owner"

    share = await db.db["device_shares"].find_one({
        "device_id": device["device_id"],
        "shared_with_email": me,
        "status": "accepted",
    })
    if share:
        return share.get("role", "view")
    return None


async def assert_device_permission(
    device: dict[str, Any],
    user_email: Optional[str],
    allowed_roles: set[str],
) -> str:
    role = await get_user_device_role(device, user_email)
    if role is None:
        raise HTTPException(
            status_code=403,
            detail="Bạn không có quyền truy cập thiết bị này.",
        )
    if role not in allowed_roles:
        if role == "view":
            raise HTTPException(
                status_code=403,
                detail="Tài khoản của bạn chỉ có quyền XEM thiết bị này, không thể điều khiển.",
            )
        raise HTTPException(
            status_code=403,
            detail="Bạn không đủ quyền hạn để thực hiện thao tác này.",
        )
    return role


async def get_device_authorized_emails(
    device: dict[str, Any],
) -> Optional[set[str]]:
    """Trả về tập email được phép nhận sự kiện WebSocket cho thiết bị, hoặc None nếu thiết bị legacy (chung)."""
    owner = (device.get("owner_email") or "").strip().lower()
    if not owner:
        return None
    emails = {owner}
    shares = await db.db["device_shares"].find(
        {"device_id": device["device_id"], "status": "accepted"},
        {"shared_with_email": 1, "_id": 0},
    ).to_list(100)
    for s in shares:
        e = (s.get("shared_with_email") or "").strip().lower()
        if e:
            emails.add(e)
    return emails


async def get_accessible_devices_for_user(user_email: Optional[str]) -> list[dict[str, Any]]:
    collection = db.db["devices"]
    all_docs = await collection.find({}, {"_id": 0}).to_list(200)

    if not user_email:
        return [normalize_device_doc(d) for d in all_docs]

    me = user_email.strip().lower()
    accepted_shares = await db.db["device_shares"].find(
        {"shared_with_email": me, "status": "accepted"},
        {"_id": 0},
    ).to_list(200)
    share_map = {s["device_id"]: s.get("role", "view") for s in accepted_shares}

    visible: list[dict[str, Any]] = []
    for doc in all_docs:
        owner = (doc.get("owner_email") or "").strip().lower()
        dev_id = doc.get("device_id")
        if not owner or owner == me:
            visible.append(normalize_device_doc(doc, user_email=me))
        elif dev_id in share_map:
            visible.append(normalize_device_doc(doc, user_email=me, share_role=share_map[dev_id]))
    return visible


async def apply_device_control(
    device: dict[str, Any],
    *,
    status: Optional[bool] = None,
    temperature: Optional[int | float] = None,
    ac_mode: Optional[str] = None,
    fan_speed: Optional[str] = None,
    swing: Optional[bool] = None,
    ir_config: Optional[dict[str, Any]] = None,
    source: str = "app",
    actor_email: Optional[str] = None,
) -> dict[str, Any]:
    """Cập nhật trạng thái thiết bị (GPIO hoặc AC/IR), lưu log, publish MQTT & broadcast WebSocket."""
    now = datetime.utcnow()
    device_id = device["device_id"]
    dev_type = str(device.get("type", "unknown")).lower()
    normalized = normalize_device_doc(device)

    new_status = bool(status) if status is not None else bool(normalized.get("status", False))
    update_fields: dict[str, Any] = {
        "status": new_status,
        "updated_at": now,
    }

    is_ac = dev_type == "ac"
    effective_ir_cfg = normalized.get("ir_config") if isinstance(normalized.get("ir_config"), dict) else default_ir_config(dev_type)
    if isinstance(ir_config, dict):
        effective_ir_cfg = {
            "enabled": bool(ir_config.get("enabled", effective_ir_cfg.get("enabled", is_ac))),
            "protocol": str(ir_config.get("protocol", effective_ir_cfg.get("protocol", "DAIKIN"))).upper(),
            "ir_node_id": str(ir_config.get("ir_node_id") or effective_ir_cfg.get("ir_node_id") or "esp_ir_1"),
        }
        update_fields["ir_config"] = effective_ir_cfg

    if is_ac:
        new_temp = clamp_ac_temp(temperature if temperature is not None else normalized.get("temperature", AC_DEFAULT_TEMP))
        new_mode = ac_mode.lower() if (ac_mode and ac_mode.lower() in AC_MODES) else normalized.get("ac_mode", "cool")
        new_fan = fan_speed.lower() if (fan_speed and fan_speed.lower() in AC_FAN_SPEEDS) else normalized.get("fan_speed", "auto")
        new_swing = bool(swing) if swing is not None else bool(normalized.get("swing", False))

        update_fields.update({
            "temperature": new_temp,
            "value": float(new_temp),
            "ac_mode": new_mode,
            "fan_speed": new_fan,
            "swing": new_swing,
            "ir_config": effective_ir_cfg,
        })

    await db.db["devices"].update_one({"device_id": device_id}, {"$set": update_fields})

    log_doc: dict[str, Any] = {
        "device_id": device_id,
        "status": new_status,
        "source": source,
        "timestamp": now,
    }
    if actor_email:
        log_doc["actor_email"] = actor_email
    if is_ac:
        log_doc["temperature"] = update_fields["temperature"]
        log_doc["ac_mode"] = update_fields["ac_mode"]
        log_doc["fan_speed"] = update_fields["fan_speed"]
    await db.db["device_logs"].insert_one(log_doc)

    # --- MQTT DISPATCH ---
    gpio_pin = device.get("gpio_pin")
    is_inverted = bool(device.get("is_inverted", False))
    actual_status = (not new_status) if is_inverted else new_status

    mqtt_payload_out: Any = None
    if is_ac or (isinstance(effective_ir_cfg, dict) and effective_ir_cfg.get("enabled")):
        ir_payload = {
            "device_id": device_id,
            "node_id": effective_ir_cfg.get("ir_node_id", "esp_ir_1"),
            "protocol": effective_ir_cfg.get("protocol", "DAIKIN"),
            "power": new_status,
            "temp": update_fields.get("temperature", AC_DEFAULT_TEMP),
            "mode": update_fields.get("ac_mode", "cool"),
            "fan": update_fields.get("fan_speed", "auto"),
            "swing": update_fields.get("swing", False),
        }
        mqtt_payload_out = ir_payload
        payload_str = json.dumps(ir_payload, ensure_ascii=False)
        await mqtt.publish("smarthome/esp/ir/control", payload_str)
        await mqtt.publish(f"smarthome/devices/{device_id}/control", payload_str)
    elif gpio_pin is not None:
        payload_str = json.dumps({"pin": gpio_pin, "action": "on" if actual_status else "off"})
        mqtt_payload_out = payload_str
        await mqtt.publish("smarthome/esp/gpio/control", payload_str)
    else:
        payload_str = "ON" if actual_status else "OFF"
        mqtt_payload_out = payload_str
        await mqtt.publish(f"smarthome/devices/{device_id}/control", payload_str)

    # --- WEBSOCKET BROADCAST ---
    ws_data: dict[str, Any] = {
        "device_id": device_id,
        "status": new_status,
    }
    if is_ac:
        ws_data.update({
            "temperature": update_fields["temperature"],
            "value": update_fields["value"],
            "ac_mode": update_fields["ac_mode"],
            "fan_speed": update_fields["fan_speed"],
            "swing": update_fields["swing"],
            "ir_config": update_fields["ir_config"],
        })
    allowed_emails = await get_device_authorized_emails(device)
    await ws_manager.broadcast_to_users(
        {"event": "device_update", "data": ws_data},
        allowed_emails=allowed_emails,
    )

    updated_doc = await db.db["devices"].find_one({"device_id": device_id}, {"_id": 0})
    return {
        "device": normalize_device_doc(updated_doc or {**device, **update_fields}, user_email=actor_email),
        "mqtt_payload": mqtt_payload_out,
    }
