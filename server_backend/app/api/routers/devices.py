from fastapi import APIRouter, HTTPException, Body, Depends, BackgroundTasks, Request, Query
from fastapi.responses import HTMLResponse
from typing import Optional
from datetime import datetime, timedelta
from urllib.parse import urlparse
from bson import ObjectId
import json
import secrets

from app.core.database import db
from app.core.config import settings
from app.core.security import get_optional_user_email, require_user_email
from app.services.mqtt_service import mqtt
from app.services.websocket_manager import ws_manager
from app.services.email_service import send_device_share_invite_sync, ROLE_LABELS_VI
from app.services.device_control_service import (
    FIRMWARE_DEVICE_IDS,
    AC_DEFAULT_TEMP,
    AC_MODES,
    AC_FAN_SPEEDS,
    IR_PROTOCOLS,
    VALID_SHARE_ROLES,
    clamp_ac_temp,
    default_ir_config,
    normalize_device_doc,
    get_accessible_devices_for_user,
    get_device_authorized_emails,
    get_user_device_role,
    get_user_home_role,
    get_primary_admin_email,
    is_super_admin,
    assert_device_permission,
    apply_device_control,
)

router = APIRouter()


def _resolve_public_base_url(request: Request) -> str:
    """Ưu tiên domain công khai (ngrok / x-forwarded-host) để link trong Gmail mở được từ điện thoại."""
    forwarded_host = request.headers.get("x-forwarded-host") or request.headers.get("host")
    forwarded_proto = request.headers.get("x-forwarded-proto") or request.url.scheme
    if forwarded_host and not forwarded_host.startswith(("127.0.0.1", "localhost")):
        return f"{forwarded_proto}://{forwarded_host}".rstrip("/")
    if settings.GOOGLE_REDIRECT_URI:
        parsed = urlparse(settings.GOOGLE_REDIRECT_URI)
        if parsed.scheme and parsed.netloc and "localhost" not in parsed.netloc and "127.0.0.1" not in parsed.netloc:
            return f"{parsed.scheme}://{parsed.netloc}".rstrip("/")
    return str(request.base_url).rstrip("/")


def _share_result_html(title: str, subtitle: str, ok: bool = True) -> HTMLResponse:
    accent = "#34D399" if ok else "#FB7185"
    icon = "✓" if ok else "✕"
    return HTMLResponse(f"""
    <!DOCTYPE html>
    <html lang="vi">
    <head>
      <meta charset="UTF-8" />
      <meta name="viewport" content="width=device-width, initial-scale=1.0" />
      <title>{title}</title>
      <style>
        body {{
          margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
          font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Segoe UI', sans-serif;
          background: radial-gradient(circle at 20% 20%, #1e3a8a, #090d16 65%),
                      radial-gradient(circle at 80% 80%, #4c1d95, #090d16 60%);
          color: #fff;
        }}
        .glass {{
          padding: 36px 30px; border-radius: 28px; text-align: center; max-width: 380px; margin: 0 20px;
          background: linear-gradient(135deg, rgba(255,255,255,0.18), rgba(255,255,255,0.05));
          backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px);
          border: 1px solid rgba(255,255,255,0.28);
          box-shadow: 0 24px 60px rgba(0,0,0,0.45);
        }}
        .badge {{
          width: 64px; height: 64px; margin: 0 auto 18px; border-radius: 50%;
          display: flex; align-items: center; justify-content: center;
          font-size: 30px; font-weight: 700; color: {accent};
          background: rgba(255,255,255,0.1); border: 1px solid {accent};
        }}
        h2 {{ margin: 0 0 10px; font-size: 22px; }}
        p {{ margin: 0; color: rgba(255,255,255,0.78); line-height: 1.55; font-size: 14px; }}
      </style>
    </head>
    <body>
      <div class="glass">
        <div class="badge">{icon}</div>
        <h2>{title}</h2>
        <p>{subtitle}</p>
      </div>
    </body>
    </html>
    """)


# ============================================================
# 1. DEVICE REGISTRY & PIN / IR METADATA
# ============================================================

@router.get("/devices")
async def get_all_devices(
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    return await get_accessible_devices_for_user(user_email)


@router.get("/devices/available-pins")
async def get_available_pins(
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    accessible_devices = await get_accessible_devices_for_user(user_email)
    used_pins = {
        d.get("gpio_pin")
        for d in accessible_devices
        if d.get("gpio_pin") is not None
    }

    # Các chân cứng (Hardware Pins) đã gắn cảm biến/nút/IR trên ESP32-S3 N8R2
    hardcoded_pins = settings.ESP32_HARDCODED_PINS

    available = []
    for label, pin in settings.ESP32_PIN_MAP.items():
        is_used_by_db = pin in used_pins
        is_hardcoded = pin in hardcoded_pins
        available.append({
            "label": label,
            "pin": pin,
            "is_used": is_used_by_db or is_hardcoded,
        })
    return available


@router.post("/devices/relay-test")
async def trigger_relay_test_mode(
    data: dict = Body(...),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    """Chế độ Test Relay ẩn cho bo LINHV3: đuổi nhau, nháy chập, sóng dồn, ngẫu nhiên, combo, stop."""
    mode = str(data.get("mode", "combo")).strip().lower()
    if mode not in {"combo", "chase", "strobe", "wave", "random", "stop", "off"}:
        raise HTTPException(status_code=400, detail="Chế độ test không hợp lệ.")

    try:
        speed_ms = max(70, min(600, int(data.get("speed_ms", 130))))
    except Exception:
        speed_ms = 130
    try:
        duration_s = max(3, min(60, int(data.get("duration_s", 15))))
    except Exception:
        duration_s = 15

    payload = json.dumps({
        "mode": mode,
        "speed_ms": speed_ms,
        "duration_s": duration_s,
    })
    ok = await mqtt.publish("smarthome/esp/test", payload)
    if not ok:
        raise HTTPException(status_code=503, detail="MQTT Broker chưa sẵn sàng.")
    return {
        "success": True,
        "message": "Đã dừng chế độ Test Relay!" if mode in {"stop", "off"} else f"Đang chạy hiệu ứng {mode.upper()} ({speed_ms}ms)!",
        "mode": mode,
        "speed_ms": speed_ms,
        "duration_s": duration_s,
    }


@router.get("/devices/ir/protocols")
async def get_ir_protocols():
    return {
        "protocols": IR_PROTOCOLS,
        "modes": AC_MODES,
        "fan_speeds": AC_FAN_SPEEDS,
        "min_temp": 16,
        "max_temp": 30,
        "mqtt_topic": "smarthome/esp/ir/control",
    }


@router.post("/devices")
async def create_device(
    data: dict = Body(...),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    device_id = str(data.get("device_id", "")).strip()
    if not device_id:
        raise HTTPException(status_code=400, detail="Thiếu device_id")

    collection = db.db["devices"]
    existing = await collection.find_one({"device_id": device_id})
    if existing:
        raise HTTPException(status_code=409, detail="Device ID đã tồn tại")

    now = datetime.utcnow()
    dev_type = str(data.get("type", "unknown")).strip().lower()
    is_ac = dev_type == "ac"

    new_device = {
        "device_id": device_id,
        "name": data.get("name", f"Device {device_id}"),
        "type": dev_type,
        "room": data.get("room", ""),
        "icon": data.get("icon", "devices"),
        "gpio_pin": data.get("gpio_pin"),
        "is_inverted": bool(data.get("is_inverted", False)),
        "status": False,
        "value": float(clamp_ac_temp(data.get("temperature", AC_DEFAULT_TEMP))) if is_ac else 0.0,
        "created_at": now,
        "updated_at": now,
    }
    if user_email:
        new_device["owner_email"] = user_email

    if is_ac:
        temp = clamp_ac_temp(data.get("temperature", AC_DEFAULT_TEMP))
        ir_cfg = data.get("ir_config") if isinstance(data.get("ir_config"), dict) else default_ir_config("ac")
        if data.get("ir_protocol"):
            ir_cfg["protocol"] = str(data["ir_protocol"]).upper()
        if data.get("ir_node_id"):
            ir_cfg["ir_node_id"] = str(data["ir_node_id"]).strip()
        new_device.update({
            "temperature": temp,
            "value": float(temp),
            "ac_mode": data.get("ac_mode") if data.get("ac_mode") in AC_MODES else "cool",
            "fan_speed": data.get("fan_speed") if data.get("fan_speed") in AC_FAN_SPEEDS else "auto",
            "swing": bool(data.get("swing", False)),
            "ir_config": ir_cfg,
        })

    await collection.insert_one(new_device.copy())
    normalized = normalize_device_doc(new_device, user_email=user_email)

    allowed_emails = await get_device_authorized_emails(new_device)
    await ws_manager.broadcast_to_users(
        {
            "event": "device_added",
            "data": {**normalized, "created_at": str(now), "updated_at": str(now)},
        },
        allowed_emails=allowed_emails,
    )
    return {"message": "Thêm thành công", "data": normalized}


@router.put("/devices/{device_id}")
async def update_device_info(
    device_id: str,
    data: dict = Body(...),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    collection = db.db["devices"]
    device = await collection.find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    await assert_device_permission(device, user_email, {"owner", "admin"})

    update_fields = {}
    for field in ["name", "room", "type", "icon", "is_inverted", "gpio_pin", "ir_config"]:
        if field in data:
            update_fields[field] = data[field]

    if "ir_protocol" in data or "ir_node_id" in data:
        existing_ir = device.get("ir_config") if isinstance(device.get("ir_config"), dict) else default_ir_config(device.get("type", ""))
        existing_ir = dict(existing_ir)
        if "ir_protocol" in data:
            existing_ir["protocol"] = str(data["ir_protocol"]).upper()
        if "ir_node_id" in data:
            existing_ir["ir_node_id"] = str(data["ir_node_id"]).strip() or "esp_ir_1"
        existing_ir["enabled"] = bool(data.get("ir_enabled", existing_ir.get("enabled", True)))
        update_fields["ir_config"] = existing_ir

    update_fields["updated_at"] = datetime.utcnow()
    await collection.update_one({"device_id": device_id}, {"$set": update_fields})
    updated = await collection.find_one({"device_id": device_id}, {"_id": 0})
    normalized = normalize_device_doc(updated, user_email=user_email)

    allowed_emails = await get_device_authorized_emails(updated or device)
    await ws_manager.broadcast_to_users(
        {
            "event": "device_updated",
            "data": {**normalized, "updated_at": str(update_fields["updated_at"])},
        },
        allowed_emails=allowed_emails,
    )
    return {"message": "Cập nhật thành công", "data": normalized}


@router.delete("/devices/{device_id}")
async def delete_device(
    device_id: str,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    collection = db.db["devices"]
    device = await collection.find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    await assert_device_permission(device, user_email, {"owner", "admin"})

    allowed_emails = await get_device_authorized_emails(device)
    await collection.delete_one({"device_id": device_id})
    await db.db["schedules"].delete_many({"device_id": device_id})
    await db.db["device_logs"].delete_many({"device_id": device_id})
    await db.db["device_shares"].delete_many({"device_id": device_id})
    await ws_manager.broadcast_to_users(
        {"event": "device_deleted", "data": {"device_id": device_id}},
        allowed_emails=allowed_emails,
    )
    return {"message": "Đã xóa"}


# ============================================================
# 2. DEVICE CONTROL (ON/OFF + AC TEMPERATURE / MODE / IR)
# ============================================================

@router.post("/device/update")
async def update_device_status(
    data: dict = Body(...),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    device_id = data.get("device_id")
    if not device_id:
        raise HTTPException(status_code=400, detail="Thiếu device_id")

    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    await assert_device_permission(device, user_email, {"owner", "admin", "control"})

    result = await apply_device_control(
        device,
        status=data.get("status"),
        temperature=data.get("temperature", data.get("value")),
        ac_mode=data.get("ac_mode"),
        fan_speed=data.get("fan_speed"),
        swing=data.get("swing"),
        ir_config=data.get("ir_config"),
        source="app",
        actor_email=user_email,
    )
    return {"message": "OK", "data": result["device"], "mqtt_payload": result["mqtt_payload"]}


@router.post("/devices/{device_id}/ac")
async def control_ac_device(
    device_id: str,
    data: dict = Body(...),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    """Điều khiển chi tiết điều hòa (nhiệt độ 16-30°C, chế độ, quạt, đảo gió & IR Node)."""
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị điều hòa")

    await assert_device_permission(device, user_email, {"owner", "admin", "control"})

    ir_cfg = data.get("ir_config")
    if not isinstance(ir_cfg, dict) and any(k in data for k in ("ir_protocol", "ir_node_id", "ir_enabled")):
        base_ir = device.get("ir_config") if isinstance(device.get("ir_config"), dict) else default_ir_config("ac")
        ir_cfg = {
            "enabled": bool(data.get("ir_enabled", base_ir.get("enabled", True))),
            "protocol": str(data.get("ir_protocol", base_ir.get("protocol", "DAIKIN"))).upper(),
            "ir_node_id": str(data.get("ir_node_id", base_ir.get("ir_node_id", "esp_ir_1"))).strip() or "esp_ir_1",
        }

    result = await apply_device_control(
        device,
        status=data.get("status"),
        temperature=data.get("temperature"),
        ac_mode=data.get("ac_mode"),
        fan_speed=data.get("fan_speed"),
        swing=data.get("swing"),
        ir_config=ir_cfg,
        source="ac_panel",
        actor_email=user_email,
    )
    return {
        "message": "Đã gửi lệnh điều hòa thành công",
        "data": result["device"],
        "mqtt_payload": result["mqtt_payload"],
    }


# ============================================================
# 3. CHIA SẺ THIẾT BỊ QUA GMAIL (REAL SMTP + MONGODB + RBAC)
# ============================================================

@router.get("/devices/shares/accept")
async def accept_share_via_email_link(token: str = Query(..., min_length=12)):
    """Đường dẫn bấm trực tiếp từ email Gmail để chấp nhận lời mời chia sẻ thiết bị."""
    share = await db.db["device_shares"].find_one({"invite_token": token})
    if not share:
        return _share_result_html(
            "Lời mời không hợp lệ",
            "Liên kết chia sẻ này đã hết hạn hoặc đã bị chủ thiết bị thu hồi.",
            ok=False,
        )

    now = datetime.utcnow()
    await db.db["device_shares"].update_one(
        {"_id": share["_id"]},
        {"$set": {"status": "accepted", "accepted_at": now, "updated_at": now}},
    )
    await ws_manager.broadcast({
        "event": "share_updated",
        "data": {
            "device_id": share["device_id"],
            "shared_with_email": share["shared_with_email"],
            "role": share.get("role", "view"),
            "status": "accepted",
        },
    })
    role_vi = ROLE_LABELS_VI.get(share.get("role", "view"), "Chỉ xem")
    return _share_result_html(
        "Đã chấp nhận chia sẻ!",
        f"Bạn đã được cấp quyền <strong>{role_vi}</strong> cho thiết bị "
        f"<strong>{share.get('device_name', share['device_id'])}</strong>. "
        f"Hãy mở ứng dụng AIoT SmartHome bằng Gmail <strong>{share['shared_with_email']}</strong> để sử dụng ngay!",
        ok=True,
    )


@router.get("/devices/shares/pending")
async def get_pending_invites_for_me(
    user_email: str = Depends(require_user_email),
):
    """Danh sách lời mời chia sẻ đang chờ người dùng hiện tại xác nhận ngay trong app."""
    invites = await db.db["device_shares"].find(
        {"shared_with_email": user_email, "status": "pending"}
    ).sort("created_at", -1).to_list(50)

    out = []
    for inv in invites:
        out.append({
            "id": str(inv["_id"]),
            "device_id": inv["device_id"],
            "device_name": inv.get("device_name", inv["device_id"]),
            "room": inv.get("room", ""),
            "owner_email": inv.get("owner_email", ""),
            "owner_name": inv.get("owner_name", inv.get("owner_email", "")),
            "role": inv.get("role", "view"),
            "status": inv.get("status", "pending"),
            "created_at": str(inv.get("created_at", "")),
        })
    return out


@router.post("/devices/shares/{share_id}/respond")
async def respond_to_share_invite(
    share_id: str,
    data: dict = Body(...),
    user_email: str = Depends(require_user_email),
):
    try:
        oid = ObjectId(share_id)
    except Exception:
        raise HTTPException(status_code=400, detail="Mã lời mời không hợp lệ")

    share = await db.db["device_shares"].find_one({"_id": oid, "shared_with_email": user_email})
    if not share:
        raise HTTPException(status_code=404, detail="Không tìm thấy lời mời chia sẻ")

    accept = bool(data.get("accept", True))
    now = datetime.utcnow()
    if accept:
        await db.db["device_shares"].update_one(
            {"_id": oid},
            {"$set": {"status": "accepted", "accepted_at": now, "updated_at": now}},
        )
        await ws_manager.broadcast({
            "event": "share_updated",
            "data": {
                "device_id": share["device_id"],
                "shared_with_email": user_email,
                "role": share.get("role", "view"),
                "status": "accepted",
            },
        })
        return {"message": f"Đã chấp nhận quyền truy cập {share.get('device_name', '')}!", "status": "accepted"}
    else:
        await db.db["device_shares"].delete_one({"_id": oid})
        await ws_manager.broadcast({
            "event": "share_revoked",
            "data": {"device_id": share["device_id"], "shared_with_email": user_email},
        })
        return {"message": "Đã từ chối lời mời chia sẻ.", "status": "declined"}


@router.get("/devices/{device_id}/shares")
async def list_device_shares(
    device_id: str,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    caller_role = await assert_device_permission(device, user_email, {"owner", "admin", "control", "view"})

    owner_email = (device.get("owner_email") or user_email or "admin@smarthome.com").strip().lower()
    owner_user = await db.db["users"].find_one({"email": owner_email})
    owner_name = (owner_user.get("full_name") if owner_user else None) or owner_email.split("@")[0]

    members = [
        {
            "email": owner_email,
            "name": owner_name,
            "role": "owner",
            "status": "accepted",
            "is_owner": True,
            "is_me": bool(user_email and owner_email == user_email),
        }
    ]

    shares = await db.db["device_shares"].find(
        {"device_id": device_id}
    ).sort("created_at", 1).to_list(100)

    for s in shares:
        target_email = s["shared_with_email"]
        u = await db.db["users"].find_one({"email": target_email})
        display_name = (u.get("full_name") if u else None) or target_email.split("@")[0]
        members.append({
            "id": str(s["_id"]),
            "email": target_email,
            "name": display_name,
            "role": s.get("role", "view"),
            "status": s.get("status", "pending"),
            "is_owner": False,
            "is_me": bool(user_email and target_email == user_email),
            "created_at": str(s.get("created_at", "")),
        })

    return {
        "device_id": device_id,
        "device_name": device.get("name", device_id),
        "room": device.get("room", ""),
        "can_manage": caller_role in {"owner", "admin"},
        "caller_role": caller_role,
        "members": members,
    }


@router.post("/devices/{device_id}/shares")
async def invite_member_via_gmail(
    device_id: str,
    request: Request,
    background_tasks: BackgroundTasks,
    data: dict = Body(...),
    user_email: str = Depends(require_user_email),
):
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    # Thiết bị cũ chưa có owner_email -> gán cho người đầu tiên chia sẻ
    if not device.get("owner_email"):
        await db.db["devices"].update_one(
            {"device_id": device_id},
            {"$set": {"owner_email": user_email}},
        )
        device["owner_email"] = user_email

    await assert_device_permission(device, user_email, {"owner", "admin"})

    target_email = str(data.get("email", "")).strip().lower()
    role = str(data.get("role", "view")).strip().lower()
    if not target_email or "@" not in target_email or "." not in target_email.split("@")[-1]:
        raise HTTPException(status_code=400, detail="Địa chỉ Gmail không hợp lệ.")
    if role not in VALID_SHARE_ROLES:
        raise HTTPException(status_code=400, detail="Quyền hạn chỉ hỗ trợ: view, control, admin.")

    owner_email = (device.get("owner_email") or user_email).strip().lower()
    if target_email == owner_email or target_email == user_email:
        raise HTTPException(status_code=400, detail="Không thể tự chia sẻ thiết bị cho chính chủ sở hữu.")

    inviter = await db.db["users"].find_one({"email": user_email})
    inviter_name = (inviter.get("full_name") if inviter else None) or user_email.split("@")[0]

    invite_token = secrets.token_urlsafe(24)
    now = datetime.utcnow()

    existing = await db.db["device_shares"].find_one({
        "device_id": device_id,
        "shared_with_email": target_email,
    })
    new_status = existing.get("status", "pending") if existing and existing.get("status") == "accepted" else "pending"

    await db.db["device_shares"].update_one(
        {"device_id": device_id, "shared_with_email": target_email},
        {
            "$set": {
                "device_id": device_id,
                "device_name": device.get("name", device_id),
                "room": device.get("room", "Phòng Khách"),
                "owner_email": owner_email,
                "owner_name": inviter_name,
                "shared_with_email": target_email,
                "role": role,
                "status": new_status,
                "invite_token": invite_token,
                "updated_at": now,
            },
            "$setOnInsert": {"created_at": now},
        },
        upsert=True,
    )

    public_base = _resolve_public_base_url(request)
    accept_url = f"{public_base}/devices/shares/accept?token={invite_token}"
    background_tasks.add_task(
        send_device_share_invite_sync,
        target_email,
        inviter_name,
        user_email,
        device.get("name", device_id),
        device.get("room", "Phòng Khách"),
        role,
        accept_url,
    )

    await ws_manager.broadcast_to_users(
        {
            "event": "share_invite",
            "data": {
                "device_id": device_id,
                "device_name": device.get("name", device_id),
                "shared_with_email": target_email,
                "owner_name": inviter_name,
                "role": role,
                "status": new_status,
            },
        },
        allowed_emails={owner_email, user_email, target_email},
    )

    return {
        "message": f"Đã gửi email mời chia sẻ thiết bị tới {target_email}!",
        "email": target_email,
        "role": role,
        "status": new_status,
    }


@router.put("/devices/{device_id}/shares/{member_email}")
async def update_member_share_role(
    device_id: str,
    member_email: str,
    data: dict = Body(...),
    user_email: str = Depends(require_user_email),
):
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")
    await assert_device_permission(device, user_email, {"owner", "admin"})

    new_role = str(data.get("role", "")).strip().lower()
    if new_role not in VALID_SHARE_ROLES:
        raise HTTPException(status_code=400, detail="Quyền hạn không hợp lệ.")

    target = member_email.strip().lower()
    res = await db.db["device_shares"].update_one(
        {"device_id": device_id, "shared_with_email": target},
        {"$set": {"role": new_role, "updated_at": datetime.utcnow()}},
    )
    if res.matched_count == 0:
        raise HTTPException(status_code=404, detail="Thành viên không tồn tại trong danh sách chia sẻ")

    await ws_manager.broadcast({
        "event": "share_updated",
        "data": {"device_id": device_id, "shared_with_email": target, "role": new_role},
    })
    return {"message": f"Đã cập nhật quyền của {target} thành {ROLE_LABELS_VI.get(new_role, new_role)}."}


@router.post("/devices/{device_id}/shares/{member_email}/resend")
async def resend_share_invite(
    device_id: str,
    member_email: str,
    request: Request,
    background_tasks: BackgroundTasks,
    user_email: str = Depends(require_user_email),
):
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")
    await assert_device_permission(device, user_email, {"owner", "admin"})

    target = member_email.strip().lower()
    share = await db.db["device_shares"].find_one({"device_id": device_id, "shared_with_email": target})
    if not share:
        raise HTTPException(status_code=404, detail="Không tìm thấy thành viên")

    invite_token = secrets.token_urlsafe(24)
    await db.db["device_shares"].update_one(
        {"_id": share["_id"]},
        {"$set": {"invite_token": invite_token, "updated_at": datetime.utcnow()}},
    )

    inviter = await db.db["users"].find_one({"email": user_email})
    inviter_name = (inviter.get("full_name") if inviter else None) or user_email.split("@")[0]
    public_base = _resolve_public_base_url(request)
    accept_url = f"{public_base}/devices/shares/accept?token={invite_token}"

    background_tasks.add_task(
        send_device_share_invite_sync,
        target,
        inviter_name,
        user_email,
        device.get("name", device_id),
        device.get("room", "Phòng Khách"),
        share.get("role", "view"),
        accept_url,
    )
    return {"message": f"Đã gửi lại email mời tới {target}!"}


@router.delete("/devices/{device_id}/shares/{member_email}")
async def revoke_device_share(
    device_id: str,
    member_email: str,
    user_email: str = Depends(require_user_email),
):
    device = await db.db["devices"].find_one({"device_id": device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")

    target = member_email.strip().lower()
    # Chủ sở hữu/admin có thể thu hồi bất kỳ ai; thành viên có thể tự rời khỏi thiết bị
    if target != user_email:
        await assert_device_permission(device, user_email, {"owner", "admin"})

    res = await db.db["device_shares"].delete_one({
        "device_id": device_id,
        "shared_with_email": target,
    })
    if res.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Không tìm thấy thành viên trong danh sách chia sẻ")

    await ws_manager.broadcast({
        "event": "share_revoked",
        "data": {"device_id": device_id, "shared_with_email": target},
    })
    return {"message": f"Đã thu hồi quyền truy cập của {target}"}


# ============================================================
# 3B. QUẢN LÝ THÀNH VIÊN CẢ NHÀ (HOME MEMBERS - TOÀN BỘ THIẾT BỊ)
# ============================================================

async def _resolve_home_owner_and_caller(user_email: Optional[str]) -> tuple[str, str, bool]:
    """
    Trả về (home_owner_email, caller_role, can_manage):
    - Quản trị viên tối cao (haquangchuong28@gmail.com): owner, toàn quyền.
    - Thành viên được cấp quyền admin cả nhà: admin, được phép thêm/sửa/xóa thành viên.
    - Thành viên control/view: xem danh sách thành viên, có thể tự rời khỏi nhà.
    - Người dùng mới chưa thuộc nhà nào: quản lý nhà riêng của chính họ.
    """
    primary_admin = get_primary_admin_email()
    if not user_email:
        return primary_admin, "owner", True

    me = user_email.strip().lower()
    if is_super_admin(me):
        return primary_admin, "owner", True

    membership = await db.db["home_members"].find_one(
        {"member_email": me, "status": "accepted"},
        {"_id": 0},
    )
    if membership:
        m_owner = (membership.get("owner_email") or primary_admin).strip().lower()
        m_role = membership.get("role", "view")
        return m_owner, m_role, m_role in {"owner", "admin"}

    return me, "owner", True


@router.get("/home/members")
async def list_home_members(
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    home_owner, caller_role, can_manage = await _resolve_home_owner_and_caller(user_email)
    me = (user_email or "").strip().lower()

    owner_user = await db.db["users"].find_one({"email": home_owner})
    owner_name = (owner_user.get("full_name") if owner_user else None) or home_owner.split("@")[0]

    members = [
        {
            "email": home_owner,
            "name": owner_name,
            "role": "owner",
            "status": "accepted",
            "is_owner": True,
            "is_me": bool(me and home_owner == me),
        }
    ]

    docs = await db.db["home_members"].find(
        {"owner_email": home_owner}
    ).sort("created_at", 1).to_list(100)

    for m in docs:
        target_email = (m.get("member_email") or "").strip().lower()
        if not target_email or target_email == home_owner:
            continue
        u = await db.db["users"].find_one({"email": target_email})
        display_name = (u.get("full_name") if u else None) or target_email.split("@")[0]
        members.append({
            "id": str(m["_id"]),
            "email": target_email,
            "name": display_name,
            "role": m.get("role", "control"),
            "status": m.get("status", "accepted"),
            "is_owner": False,
            "is_me": bool(me and target_email == me),
            "created_at": str(m.get("created_at", "")),
        })

    device_count = await db.db["devices"].count_documents(
        {} if is_super_admin(home_owner) else {"owner_email": home_owner}
    )

    return {
        "home_owner": home_owner,
        "home_name": "Ngôi nhà thông minh NexHome",
        "device_count": device_count,
        "caller_role": caller_role,
        "can_manage": can_manage,
        "members": members,
    }


@router.get("/home/members/accept")
async def accept_home_invite_via_email(token: str = Query(..., min_length=12)):
    rec = await db.db["home_members"].find_one({"invite_token": token})
    if not rec:
        return _share_result_html(
            "Lời mời không hợp lệ",
            "Liên kết mời vào nhà đã hết hạn hoặc đã bị quản trị viên thu hồi.",
            ok=False,
        )

    now = datetime.utcnow()
    await db.db["home_members"].update_one(
        {"_id": rec["_id"]},
        {"$set": {"status": "accepted", "accepted_at": now, "updated_at": now}},
    )
    await ws_manager.broadcast({
        "event": "share_updated",
        "data": {
            "scope": "home",
            "member_email": rec["member_email"],
            "role": rec.get("role", "control"),
            "status": "accepted",
        },
    })
    role_vi = ROLE_LABELS_VI.get(rec.get("role", "control"), "Điều khiển")
    return _share_result_html(
        "Chào mừng vào Nhà Thông Minh!",
        f"Bạn đã được cấp quyền <strong>{role_vi}</strong> cho <strong>toàn bộ thiết bị trong nhà</strong>. "
        f"Hãy mở ứng dụng NexHome bằng Gmail <strong>{rec['member_email']}</strong> để điều khiển ngay!",
        ok=True,
    )


@router.post("/home/members")
async def add_home_member(
    request: Request,
    background_tasks: BackgroundTasks,
    data: dict = Body(...),
    user_email: str = Depends(require_user_email),
):
    home_owner, caller_role, can_manage = await _resolve_home_owner_and_caller(user_email)
    if not can_manage:
        raise HTTPException(
            status_code=403,
            detail="Chỉ Quản trị viên mới có quyền thêm thành viên cho cả nhà.",
        )

    target_email = str(data.get("email", "")).strip().lower()
    role = str(data.get("role", "control")).strip().lower()
    instant = bool(data.get("instant", True))  # Mặc định kích hoạt ngay để thành viên dùng luôn

    if not target_email or "@" not in target_email or "." not in target_email.split("@")[-1]:
        raise HTTPException(status_code=400, detail="Địa chỉ Gmail không hợp lệ.")
    if role not in VALID_SHARE_ROLES:
        raise HTTPException(status_code=400, detail="Quyền hạn chỉ hỗ trợ: view, control, admin.")
    if target_email == home_owner or target_email == user_email.strip().lower():
        raise HTTPException(status_code=400, detail="Tài khoản này đã là Quản trị viên của nhà rồi.")

    inviter = await db.db["users"].find_one({"email": user_email})
    inviter_name = (inviter.get("full_name") if inviter else None) or user_email.split("@")[0]

    invite_token = secrets.token_urlsafe(24)
    now = datetime.utcnow()
    new_status = "accepted" if instant else "pending"

    await db.db["home_members"].update_one(
        {"owner_email": home_owner, "member_email": target_email},
        {
            "$set": {
                "owner_email": home_owner,
                "invited_by": user_email,
                "member_email": target_email,
                "role": role,
                "status": new_status,
                "invite_token": invite_token,
                "updated_at": now,
                **({"accepted_at": now} if instant else {}),
            },
            "$setOnInsert": {"created_at": now},
        },
        upsert=True,
    )

    public_base = _resolve_public_base_url(request)
    accept_url = f"{public_base}/home/members/accept?token={invite_token}"
    background_tasks.add_task(
        send_device_share_invite_sync,
        target_email,
        inviter_name,
        user_email,
        "Toàn bộ ngôi nhà (Tất cả thiết bị)",
        "Cả nhà NexHome",
        role,
        accept_url,
    )

    await ws_manager.broadcast_to_users(
        {
            "event": "share_updated",
            "data": {
                "scope": "home",
                "member_email": target_email,
                "role": role,
                "status": new_status,
            },
        },
        allowed_emails={home_owner, user_email.strip().lower(), target_email},
    )

    role_vi = ROLE_LABELS_VI.get(role, role)
    msg = (
        f"Đã thêm {target_email} ({role_vi} cả nhà) — có thể đăng nhập điều khiển ngay!"
        if instant
        else f"Đã gửi lời mời tham gia cả nhà tới {target_email}!"
    )
    return {
        "message": msg,
        "email": target_email,
        "role": role,
        "status": new_status,
    }


@router.put("/home/members/{member_email}")
async def update_home_member_role(
    member_email: str,
    data: dict = Body(...),
    user_email: str = Depends(require_user_email),
):
    home_owner, _, can_manage = await _resolve_home_owner_and_caller(user_email)
    if not can_manage:
        raise HTTPException(status_code=403, detail="Chỉ Quản trị viên mới được đổi quyền thành viên.")

    new_role = str(data.get("role", "")).strip().lower()
    if new_role not in VALID_SHARE_ROLES:
        raise HTTPException(status_code=400, detail="Quyền hạn không hợp lệ.")

    target = member_email.strip().lower()
    if target == home_owner:
        raise HTTPException(status_code=400, detail="Không thể đổi quyền của Quản trị viên chính.")

    res = await db.db["home_members"].update_one(
        {"owner_email": home_owner, "member_email": target},
        {"$set": {"role": new_role, "status": "accepted", "updated_at": datetime.utcnow()}},
    )
    if res.matched_count == 0:
        raise HTTPException(status_code=404, detail="Không tìm thấy thành viên trong nhà.")

    await ws_manager.broadcast_to_users(
        {
            "event": "share_updated",
            "data": {"scope": "home", "member_email": target, "role": new_role},
        },
        allowed_emails={home_owner, user_email.strip().lower(), target},
    )
    return {"message": f"Đã đổi quyền của {target} thành {ROLE_LABELS_VI.get(new_role, new_role)} cả nhà."}


@router.delete("/home/members/{member_email}")
async def remove_home_member(
    member_email: str,
    user_email: str = Depends(require_user_email),
):
    home_owner, _, can_manage = await _resolve_home_owner_and_caller(user_email)
    target = member_email.strip().lower()
    me = user_email.strip().lower()

    if target == home_owner:
        raise HTTPException(status_code=400, detail="Không thể xóa Quản trị viên chính của nhà.")
    if target != me and not can_manage:
        raise HTTPException(status_code=403, detail="Chỉ Quản trị viên mới được xóa thành viên khác.")

    res = await db.db["home_members"].delete_one(
        {"owner_email": home_owner, "member_email": target}
    )
    if res.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Không tìm thấy thành viên trong nhà.")

    await ws_manager.broadcast_to_users(
        {
            "event": "share_revoked",
            "data": {"scope": "home", "member_email": target},
        },
        allowed_emails={home_owner, me, target},
    )
    return {"message": f"Đã xóa {target} khỏi danh sách thành viên cả nhà."}


# ============================================================
# 4. REAL ANALYTICS (TÍNH TỪ DEVICE_LOGS + DEVICES TRONG DB)
# ============================================================

POWER_WATTS_BY_TYPE = {
    "ac": 1200.0,
    "fan": 55.0,
    "light": 12.0,
    "led": 12.0,
    "door": 8.0,
    "unknown": 25.0,
}

DAY_LABELS_VI = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]


@router.get("/analytics/summary")
async def get_analytics_summary(
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    devices = await get_accessible_devices_for_user(user_email)
    dev_map = {d["device_id"]: d for d in devices}
    dev_ids = list(dev_map.keys())

    now = datetime.utcnow()
    seven_days_ago = now - timedelta(days=7)

    logs = []
    if dev_ids:
        logs = await db.db["device_logs"].find(
            {"device_id": {"$in": dev_ids}, "timestamp": {"$gte": seven_days_ago}}
        ).sort("timestamp", 1).to_list(2000)

    # Khởi tạo 7 ngày gần nhất
    day_buckets: list[dict] = []
    day_index_by_date: dict[str, int] = {}
    for offset in range(6, -1, -1):
        dt = (now - timedelta(days=offset)).date()
        key = dt.isoformat()
        day_index_by_date[key] = len(day_buckets)
        day_buckets.append({
            "date": key,
            "label": DAY_LABELS_VI[dt.weekday()],
            "kwh": 0.0,
            "events": 0,
        })

    # Tính thời lượng bật từng thiết bị theo cặp ON -> OFF (hoặc đến hiện tại nếu đang ON)
    logs_by_dev: dict[str, list[dict]] = {did: [] for did in dev_ids}
    for lg in logs:
        did = lg.get("device_id")
        if did in logs_by_dev:
            logs_by_dev[did].append(lg)

    device_stats = []
    total_kwh = 0.0
    total_events = len(logs)

    live_snap = mqtt.latest_power_snapshot or {}
    live_per_dev = live_snap.get("per_device") if isinstance(live_snap, dict) else {}

    for did, dev in dev_map.items():
        measured_w = dev.get("measured_watts")
        watts = (
            float(measured_w)
            if isinstance(measured_w, (int, float)) and measured_w > 0
            else POWER_WATTS_BY_TYPE.get(str(dev.get("type", "unknown")).lower(), 25.0)
        )
        dev_logs = logs_by_dev.get(did, [])
        dev_kwh = 0.0
        on_start: Optional[datetime] = None

        for lg in dev_logs:
            ts = lg.get("timestamp")
            if not isinstance(ts, datetime):
                continue
            dkey = ts.date().isoformat()
            if dkey in day_index_by_date:
                day_buckets[day_index_by_date[dkey]]["events"] += 1

            is_on = bool(lg.get("status", False))
            if is_on and on_start is None:
                on_start = ts
            elif not is_on and on_start is not None:
                hours = max(0.05, min(24.0, (ts - on_start).total_seconds() / 3600.0))
                kwh = (watts * hours) / 1000.0
                dev_kwh += kwh
                if dkey in day_index_by_date:
                    day_buckets[day_index_by_date[dkey]]["kwh"] += kwh
                on_start = None

        if on_start is not None and dev.get("status"):
            hours = max(0.05, min(24.0, (now - on_start).total_seconds() / 3600.0))
            kwh = (watts * hours) / 1000.0
            dev_kwh += kwh
            today_key = now.date().isoformat()
            if today_key in day_index_by_date:
                day_buckets[day_index_by_date[today_key]]["kwh"] += kwh
        elif dev.get("status") and not dev_logs:
            # Đang bật nhưng chưa có log bật trong 7 ngày -> ước tính 0.5h
            kwh = (watts * 0.5) / 1000.0
            dev_kwh += kwh
            today_key = now.date().isoformat()
            if today_key in day_index_by_date:
                day_buckets[day_index_by_date[today_key]]["kwh"] += kwh

        total_kwh += dev_kwh
        live_ch = live_per_dev.get(did, {}) if isinstance(live_per_dev, dict) else {}
        device_stats.append({
            "device_id": did,
            "name": dev.get("name", did),
            "type": dev.get("type", "unknown"),
            "room": dev.get("room", ""),
            "gpio_pin": dev.get("gpio_pin"),
            "pin_label": dev.get("pin_label"),
            "status": bool(dev.get("status", False)),
            "ac_present": bool(live_ch.get("ac_present", dev.get("ac_present", dev.get("status", False)))),
            "hw_fault": bool(live_ch.get("hw_fault", dev.get("hw_fault", False))),
            "live_voltage": float(live_ch.get("voltage", 0.0)),
            "live_power": float(live_ch.get("power", 0.0)),
            "live_current": float(live_ch.get("current", 0.0)),
            "kwh": round(dev_kwh, 3),
            "events": len(dev_logs),
            "watts": round(watts, 1),
        })

    device_stats.sort(key=lambda x: (x["kwh"], x["events"]), reverse=True)
    max_dev_kwh = max((d["kwh"] for d in device_stats), default=1.0) or 1.0
    for d in device_stats:
        d["ratio"] = round(min(1.0, d["kwh"] / max_dev_kwh) if d["kwh"] > 0 else (0.08 if d["events"] > 0 else 0.0), 2)

    max_day_kwh = max((b["kwh"] for b in day_buckets), default=1.0) or 1.0
    for b in day_buckets:
        b["kwh"] = round(b["kwh"], 2)
        b["ratio"] = round(min(1.0, b["kwh"] / max_day_kwh) if b["kwh"] > 0 else 0.06, 2)

    latest_power_db = await db.db["power_metrics"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)])
    pzem_live = live_snap if live_snap else (latest_power_db or {
        "node_id": "linhv3_node1",
        "voltage": 0.0,
        "current": 0.0,
        "power": 0.0,
        "energy": 0.0,
        "frequency": 50.0,
        "pf": 0.0,
        "idle_power": round(mqtt.idle_power_w, 1),
        "per_device": {},
    })

    return {
        "total_kwh": round(total_kwh, 2),
        "total_events": total_events,
        "active_devices": sum(1 for d in devices if d.get("status")),
        "total_devices": len(devices),
        "weekly": day_buckets,
        "devices": device_stats,
        "pzem": pzem_live,
    }


# ============================================================
# 4B. NHẬT KÝ HOẠT ĐỘNG (ACTIVITY LOG) & NGỮ CẢNH 1 CHẠM (SCENES)
# ============================================================

SOURCE_LABELS_VI = {
    "app": "Ứng dụng",
    "ac_panel": "Bảng điều hòa",
    "ai_voice": "Trợ lý AI",
    "scheduler": "Lịch trình tự động",
    "physical_button": "Nút bấm vật lý",
    "scene": "Ngữ cảnh 1 chạm",
}


@router.get("/devices/logs")
async def get_device_activity_logs(
    device_id: Optional[str] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    accessible = await get_accessible_devices_for_user(user_email)
    dev_map = {d["device_id"]: d for d in accessible}
    if not dev_map:
        return []

    query: dict = {"device_id": {"$in": list(dev_map.keys())}}
    if device_id:
        if device_id not in dev_map:
            raise HTTPException(status_code=403, detail="Bạn không có quyền xem nhật ký thiết bị này.")
        query["device_id"] = device_id

    logs = await db.db["device_logs"].find(query).sort("timestamp", -1).to_list(limit)

    actor_emails = {lg.get("actor_email") for lg in logs if lg.get("actor_email")}
    user_name_map: dict[str, str] = {}
    if actor_emails:
        users = await db.db["users"].find(
            {"email": {"$in": list(actor_emails)}},
            {"email": 1, "full_name": 1, "_id": 0},
        ).to_list(100)
        user_name_map = {u["email"]: u.get("full_name") or u["email"].split("@")[0] for u in users}

    items = []
    for lg in logs:
        did = lg.get("device_id", "")
        dev = dev_map.get(did, {})
        src = str(lg.get("source") or "app")
        actor = lg.get("actor_email") or ""
        ts = lg.get("timestamp")
        items.append({
            "id": str(lg.get("_id", "")),
            "device_id": did,
            "device_name": dev.get("name", did),
            "device_type": dev.get("type", "unknown"),
            "room": dev.get("room", ""),
            "status": bool(lg.get("status", False)),
            "temperature": lg.get("temperature"),
            "ac_mode": lg.get("ac_mode"),
            "fan_speed": lg.get("fan_speed"),
            "source": src,
            "source_label": SOURCE_LABELS_VI.get(src, src),
            "actor_email": actor,
            "actor_name": user_name_map.get(actor, actor.split("@")[0] if actor else ""),
            "timestamp": ts.isoformat() + "Z" if isinstance(ts, datetime) else str(ts or ""),
        })
    return items


@router.post("/scenes/{scene_id}/run")
async def run_quick_scene(
    scene_id: str,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    """Chạy ngữ cảnh 1 chạm: 'home' (Về nhà), 'sleep' (Đi ngủ), 'away' (Ra ngoài), 'relax' (Thư giãn)."""
    scene = scene_id.strip().lower()
    if scene not in {"home", "sleep", "away", "relax"}:
        raise HTTPException(status_code=400, detail="Ngữ cảnh không hợp lệ (home, sleep, away, relax).")

    accessible = await get_accessible_devices_for_user(user_email)
    affected = []

    for dev_summary in accessible:
        raw_dev = await db.db["devices"].find_one({"device_id": dev_summary["device_id"]})
        if not raw_dev:
            continue
        role = await get_user_device_role(raw_dev, user_email)
        if role not in {"owner", "admin", "control"}:
            continue

        dev_type = str(raw_dev.get("type", "unknown")).lower()
        is_light = dev_type in {"light", "led"}
        is_ac = dev_type == "ac"
        is_fan = dev_type == "fan"

        if scene == "away":
            await apply_device_control(raw_dev, status=False, source="scene", actor_email=user_email)
            affected.append(raw_dev.get("name", raw_dev["device_id"]))
        elif scene == "home":
            if is_light:
                await apply_device_control(raw_dev, status=True, source="scene", actor_email=user_email)
                affected.append(raw_dev.get("name", raw_dev["device_id"]))
            elif is_ac:
                await apply_device_control(
                    raw_dev, status=True, temperature=25, ac_mode="cool", fan_speed="auto",
                    source="scene", actor_email=user_email,
                )
                affected.append(raw_dev.get("name", raw_dev["device_id"]))
        elif scene == "sleep":
            if is_light:
                await apply_device_control(raw_dev, status=False, source="scene", actor_email=user_email)
                affected.append(raw_dev.get("name", raw_dev["device_id"]))
            elif is_ac:
                await apply_device_control(
                    raw_dev, status=True, temperature=27, ac_mode="cool", fan_speed="low",
                    source="scene", actor_email=user_email,
                )
                affected.append(raw_dev.get("name", raw_dev["device_id"]))
        elif scene == "relax":
            if is_ac:
                await apply_device_control(
                    raw_dev, status=True, temperature=24, ac_mode="cool", fan_speed="medium",
                    source="scene", actor_email=user_email,
                )
                affected.append(raw_dev.get("name", raw_dev["device_id"]))
            elif is_fan:
                await apply_device_control(raw_dev, status=True, source="scene", actor_email=user_email)
                affected.append(raw_dev.get("name", raw_dev["device_id"]))

    labels = {
        "home": "Về nhà",
        "sleep": "Đi ngủ",
        "away": "Ra ngoài",
        "relax": "Thư giãn",
    }
    return {
        "message": f"Đã kích hoạt ngữ cảnh \"{labels[scene]}\" ({len(affected)} thiết bị)",
        "scene": scene,
        "affected_count": len(affected),
        "affected": affected,
    }


# ============================================================
# 5. CAMERA & SENSORS
# ============================================================

@router.get("/camera/status")
async def get_camera_status():
    cam_config = await db.db["settings"].find_one({"type": "camera_config"}, {"_id": 0})
    if cam_config and cam_config.get("ip"):
        return {"success": True, "ip": cam_config["ip"], "url": f"http://{cam_config['ip']}:81/stream"}
    return {"success": False, "message": "Chưa có dữ liệu IP Camera"}


@router.post("/camera/flash")
async def control_camera_flash(data: dict = Body(...)):
    action = data.get("action", "off")  # "on" hoặc "off"
    await mqtt.publish("smarthome/camera/flash", action.upper())
    return {"message": f"Flash {action}", "success": True}


@router.get("/sensors/latest")
async def get_latest_sensors():
    latest_sensor = await db.db["sensors"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)])
    if latest_sensor:
        return latest_sensor
    return {"device_id": "none", "temperature": 0.0, "humidity": 0.0, "timestamp": datetime.utcnow()}


@router.get("/sensors/power/latest")
async def get_latest_power():
    if mqtt.latest_power_snapshot:
        return mqtt.latest_power_snapshot
    latest = await db.db["power_metrics"].find_one({}, {"_id": 0}, sort=[("timestamp", -1)])
    if latest:
        return {**latest, "idle_power": round(mqtt.idle_power_w, 1), "per_device": {}}
    return {
        "node_id": "linhv3_node1",
        "voltage": 0.0,
        "current": 0.0,
        "power": 0.0,
        "energy": 0.0,
        "frequency": 50.0,
        "pf": 0.0,
        "idle_power": round(mqtt.idle_power_w, 1),
        "per_device": {},
        "timestamp": datetime.utcnow(),
    }
