from fastapi import APIRouter, HTTPException, Depends
from typing import Optional
from datetime import datetime
from bson import ObjectId

from app.core.database import db
from app.core.security import get_optional_user_email
from app.models.schedule import ScheduleCreate
from app.services.device_control_service import (
    get_accessible_devices_for_user,
    assert_device_permission,
    clamp_ac_temp,
    AC_MODES,
)

router = APIRouter()


@router.get("/schedules")
async def get_schedules(
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    accessible = await get_accessible_devices_for_user(user_email)
    dev_ids = [d["device_id"] for d in accessible]
    collection = db.db["schedules"]
    query = {"device_id": {"$in": dev_ids}} if user_email else {}
    schedules = await collection.find(query).to_list(200)
    for sch in schedules:
        sch["id"] = str(sch.pop("_id"))
    return schedules


@router.post("/schedules")
async def create_schedule(
    schedule: ScheduleCreate,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    device = await db.db["devices"].find_one({"device_id": schedule.device_id})
    if not device:
        raise HTTPException(status_code=404, detail="Không tìm thấy thiết bị")
    await assert_device_permission(device, user_email, {"owner", "admin", "control"})

    doc = schedule.model_dump()
    if doc.get("temperature") is not None:
        doc["temperature"] = clamp_ac_temp(doc["temperature"])
    if doc.get("ac_mode") and doc["ac_mode"] not in AC_MODES:
        doc["ac_mode"] = "cool"
    doc["created_at"] = datetime.utcnow()
    if user_email:
        doc["created_by"] = user_email

    result = await db.db["schedules"].insert_one(doc)
    doc["id"] = str(result.inserted_id)
    doc.pop("_id", None)
    return doc


@router.delete("/schedules/{schedule_id}")
async def delete_schedule(
    schedule_id: str,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    try:
        oid = ObjectId(schedule_id)
    except Exception:
        raise HTTPException(status_code=400, detail="Mã lịch trình không hợp lệ")

    item = await db.db["schedules"].find_one({"_id": oid})
    if not item:
        raise HTTPException(status_code=404, detail="Không tìm thấy lịch trình")

    device = await db.db["devices"].find_one({"device_id": item["device_id"]})
    if device:
        await assert_device_permission(device, user_email, {"owner", "admin", "control"})

    await db.db["schedules"].delete_one({"_id": oid})
    return {"message": "OK"}


@router.put("/schedules/{schedule_id}/toggle")
async def toggle_schedule(
    schedule_id: str,
    user_email: Optional[str] = Depends(get_optional_user_email),
):
    """Bật/tắt trạng thái is_active của lịch trình (kiểm tra quyền điều khiển thiết bị)."""
    try:
        oid = ObjectId(schedule_id)
    except Exception:
        raise HTTPException(status_code=400, detail="Mã lịch trình không hợp lệ")

    collection = db.db["schedules"]
    item = await collection.find_one({"_id": oid})
    if not item:
        raise HTTPException(status_code=404, detail="Không tìm thấy lịch trình")

    device = await db.db["devices"].find_one({"device_id": item["device_id"]})
    if device:
        await assert_device_permission(device, user_email, {"owner", "admin", "control"})

    new_status = not item.get("is_active", True)
    await collection.update_one(
        {"_id": oid},
        {"$set": {"is_active": new_status}},
    )
    return {"message": "Đã đổi trạng thái", "is_active": new_status}
