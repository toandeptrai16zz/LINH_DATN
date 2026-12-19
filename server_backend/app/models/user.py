from pydantic import BaseModel, EmailStr
from typing import Optional
from datetime import datetime

class UserBase(BaseModel):
    email: EmailStr
    full_name: str

class UserCreate(UserBase):
    password: str
    otp_code: str

class UserLogin(BaseModel):
    email: EmailStr
    password: str

class UserResponse(UserBase):
    id: str
    is_active: bool
    created_at: datetime
    
    class Config:
        from_attributes = True

class SendOTPRequest(BaseModel):
    email: EmailStr

class OTPModel(BaseModel):
    email: EmailStr
    otp: str
    expires_at: datetime

class SetPasswordRequest(BaseModel):
    email: EmailStr
    new_password: str

class SessionLoginRequest(BaseModel):
    access_token: str

class ResetPasswordRequest(BaseModel):
    email: EmailStr
    otp_code: str
    new_password: str
