from pydantic import BaseModel, Field
from typing import Optional, List
from datetime import datetime

class ScheduleCreate(BaseModel):
    device_id: str
    action: bool # True = Bật, False = Tắt
    time: str # Thời gian dạng "HH:MM", ví dụ "08:30"
    repeated_days: List[str] = Field(default_factory=list) # Ví dụ: ["T2", "T3"], nếu rỗng là chỉ chạy 1 lần
    is_active: bool = True
    temperature: Optional[int] = None # Tùy chọn nhiệt độ 16-30°C cho điều hòa
    ac_mode: Optional[str] = None # Tùy chọn chế độ cool/dry/fan/heat/auto

class ScheduleResponse(BaseModel):
    id: str
    device_id: str
    action: bool
    time: str
    repeated_days: List[str]
    is_active: bool
    temperature: Optional[int] = None
    ac_mode: Optional[str] = None
    created_at: datetime
