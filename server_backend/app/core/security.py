from datetime import datetime, timedelta
from typing import Optional
from fastapi import Header, HTTPException
import jwt
import bcrypt
from app.core.config import settings

# JWT_SECRET_KEY nên là một chuỗi ngẫu nhiên dài, độc lập với AI API key
SECRET_KEY = settings.JWT_SECRET_KEY if settings.JWT_SECRET_KEY else "smarthome_jwt_fallback_key_change_in_production"
ALGORITHM = "HS256"

def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        return bcrypt.checkpw(plain_password.encode('utf-8'), hashed_password.encode('utf-8'))
    except Exception as e:
        print(f"Lỗi kiểm tra mật khẩu: {e}")
        return False

def get_password_hash(password: str) -> str:
    salt = bcrypt.gensalt()
    return bcrypt.hashpw(password.encode('utf-8'), salt).decode('utf-8')

def create_access_token(data: dict, expires_delta: timedelta | None = None):
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(days=7)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def decode_access_token(token: str) -> Optional[str]:
    if not token:
        return None
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        email = payload.get("sub")
        return str(email).strip().lower() if email else None
    except Exception:
        return None

async def get_optional_user_email(
    authorization: Optional[str] = Header(default=None),
) -> Optional[str]:
    if not authorization:
        return None
    parts = authorization.strip().split()
    if len(parts) == 2 and parts[0].lower() == "bearer":
        return decode_access_token(parts[1])
    return None

async def require_user_email(
    authorization: Optional[str] = Header(default=None),
) -> str:
    email = await get_optional_user_email(authorization)
    if not email:
        raise HTTPException(
            status_code=401,
            detail="Vui lòng đăng nhập để thực hiện thao tác này.",
        )
    return email
