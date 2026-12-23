from fastapi import APIRouter, HTTPException, BackgroundTasks, Query, Depends
from fastapi.responses import RedirectResponse, HTMLResponse
from app.models.user import (
    UserCreate,
    UserLogin,
    SendOTPRequest,
    SetPasswordRequest,
    SessionLoginRequest,
    ResetPasswordRequest,
)
from app.services.email_service import send_otp_email_sync
from app.core.security import (
    get_password_hash,
    verify_password,
    create_access_token,
    require_user_email,
    SECRET_KEY,
    ALGORITHM,
)
import jwt
from app.core.database import db
from app.core.config import settings
from datetime import datetime, timedelta
from urllib.parse import urlencode
import httpx
import random
import smtplib
from email.message import EmailMessage

router = APIRouter()

# --- CẤU HÌNH BẮN EMAIL (Lấy từ .env) ---

def send_email_sync(to_email: str, otp_code: str):
    send_otp_email_sync(to_email, otp_code, purpose="register")

@router.post("/send-otp")
async def send_otp(request: SendOTPRequest, background_tasks: BackgroundTasks):
    email = request.email
    existing_user = await db.db["users"].find_one({"email": email})
    if existing_user:
        raise HTTPException(status_code=400, detail="Email này đã được đăng ký.")

    otp_code = str(random.randint(100000, 999999))
    expires_at = datetime.utcnow() + timedelta(minutes=5)

    await db.db["otps"].update_one(
        {"email": email},
        {"$set": {"otp": otp_code, "expires_at": expires_at}},
        upsert=True
    )

    background_tasks.add_task(send_email_sync, email, otp_code)
    return {"message": "Đã tạo mã OTP thành công. Vui lòng kiểm tra email của bạn."}

@router.post("/register")
async def register(user_data: UserCreate):
    otp_record = await db.db["otps"].find_one({"email": user_data.email})

    if not otp_record:
        raise HTTPException(status_code=400, detail="Email chưa được yêu cầu OTP.")
    if otp_record["otp"] != user_data.otp_code:
        raise HTTPException(status_code=400, detail="Mã OTP không chính xác.")
    if otp_record["expires_at"] < datetime.utcnow():
        raise HTTPException(status_code=400, detail="Mã OTP đã hết hạn (5 phút).")

    await db.db["otps"].delete_one({"email": user_data.email})

    hashed_password = get_password_hash(user_data.password)
    new_user = {
        "email": user_data.email,
        "full_name": user_data.full_name,
        "hashed_password": hashed_password,
        "auth_provider": "local",
        "is_active": True,
        "created_at": datetime.utcnow()
    }

    result = await db.db["users"].insert_one(new_user)
    access_token = create_access_token(data={"sub": user_data.email})

    return {
        "access_token": access_token,
        "token_type": "bearer",
        "user_id": str(result.inserted_id),
        "email": user_data.email,
        "full_name": user_data.full_name,
        "message": "Đăng ký thành công"
    }

@router.post("/login")
async def login(credentials: UserLogin):
    user = await db.db["users"].find_one({"email": credentials.email})
    if not user:
        raise HTTPException(status_code=400, detail="Email hoặc Mật khẩu không đúng")

    if not user.get("hashed_password"):
        raise HTTPException(
            status_code=400,
            detail="Tài khoản này đăng ký bằng Google. Vui lòng bấm Đăng nhập với Google."
        )

    if not verify_password(credentials.password, user["hashed_password"]):
        raise HTTPException(status_code=400, detail="Email hoặc Mật khẩu không đúng")

    access_token = create_access_token(data={"sub": user["email"]})
    return {
        "access_token": access_token,
        "token_type": "bearer",
        "email": user["email"],
        "full_name": user.get("full_name", ""),
        "avatar_url": user.get("avatar_url", "")
    }

# --- GOOGLE OAUTH2 FLOW (Chạy chung cho Linux Desktop + iOS + Android) ---

@router.get("/google/login")
async def google_login(session_id: str = Query(..., min_length=8)):
    if not settings.GOOGLE_CLIENT_ID or not settings.GOOGLE_CLIENT_SECRET:
        raise HTTPException(status_code=500, detail="Chưa cấu hình GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET trong .env")

    await db.db["oauth_sessions"].update_one(
        {"session_id": session_id},
        {
            "$set": {
                "session_id": session_id,
                "status": "pending",
                "created_at": datetime.utcnow(),
                "expires_at": datetime.utcnow() + timedelta(minutes=5),
            }
        },
        upsert=True,
    )

    params = urlencode({
        "client_id": settings.GOOGLE_CLIENT_ID,
        "redirect_uri": settings.GOOGLE_REDIRECT_URI,
        "response_type": "code",
        "scope": "openid email profile",
        "access_type": "offline",
        "prompt": "select_account",
        "state": session_id,
    })
    return RedirectResponse(f"https://accounts.google.com/o/oauth2/v2/auth?{params}")


def _oauth_result_html(
    title: str,
    subtitle: str,
    ok: bool = True,
    deep_link: str | None = None,
) -> HTMLResponse:
    accent = "#34D399" if ok else "#FB7185"
    icon = "✓" if ok else "✕"
    action_btn = (
        f'<a class="btn" href="{deep_link}">Quay lại ứng dụng AIoT SmartHome</a>'
        if deep_link
        else ""
    )
    auto_script = (
        f"""
      <script>
        setTimeout(function () {{
          window.location.href = "{deep_link}";
        }}, 450);
      </script>
        """
        if (ok and deep_link)
        else ""
    )
    return HTMLResponse(f"""
    <!DOCTYPE html>
    <html lang="vi">
    <head>
      <meta charset="UTF-8" />
      <meta name="viewport" content="width=device-width, initial-scale=1.0" />
      <title>{title}</title>
      <style>
        body {{
          margin: 0; height: 100vh; display: flex; align-items: center; justify-content: center;
          font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', sans-serif;
          background: radial-gradient(circle at 20% 20%, #1e3a8a, #090d16 65%),
                      radial-gradient(circle at 80% 80%, #4c1d95, #090d16 60%);
          color: #fff;
        }}
        .glass {{
          padding: 36px 32px; border-radius: 28px; text-align: center; max-width: 360px; margin: 0 20px;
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
        p {{ margin: 0; color: rgba(255,255,255,0.75); line-height: 1.5; font-size: 14px; }}
        .btn {{
          display: inline-block; margin-top: 20px; padding: 12px 20px; border-radius: 16px;
          color: #fff; text-decoration: none; font-weight: 700; font-size: 14px;
          background: rgba(56, 189, 248, 0.35); border: 1px solid rgba(255,255,255,0.35);
        }}
      </style>
    </head>
    <body>
      <div class="glass">
        <div class="badge">{icon}</div>
        <h2>{title}</h2>
        <p>{subtitle}</p>
        {action_btn}
      </div>
      {auto_script}
    </body>
    </html>
    """)


@router.get("/google/callback")
async def google_callback(
    code: str | None = None,
    state: str | None = None,
    error: str | None = None,
):
    if error or not code or not state:
        if state:
            await db.db["oauth_sessions"].update_one(
                {"session_id": state},
                {"$set": {"status": "failed", "error": error or "Người dùng đã hủy đăng nhập"}},
            )
        return _oauth_result_html("Đăng nhập bị hủy", "Bạn có thể đóng tab này và thử lại trong ứng dụng.", ok=False)

    async with httpx.AsyncClient(timeout=15.0) as client:
        token_res = await client.post(
            "https://oauth2.googleapis.com/token",
            data={
                "code": code,
                "client_id": settings.GOOGLE_CLIENT_ID,
                "client_secret": settings.GOOGLE_CLIENT_SECRET,
                "redirect_uri": settings.GOOGLE_REDIRECT_URI,
                "grant_type": "authorization_code",
            },
        )
        if token_res.status_code != 200:
            await db.db["oauth_sessions"].update_one(
                {"session_id": state},
                {"$set": {"status": "failed", "error": f"Lỗi đổi token Google: {token_res.text}"}},
            )
            return _oauth_result_html("Xác thực thất bại", "Không thể lấy token từ Google. Kiểm tra lại Client Secret / Redirect URI.", ok=False)

        google_access_token = token_res.json().get("access_token")
        user_res = await client.get(
            "https://www.googleapis.com/oauth2/v2/userinfo",
            headers={"Authorization": f"Bearer {google_access_token}"},
        )
        if user_res.status_code != 200:
            await db.db["oauth_sessions"].update_one(
                {"session_id": state},
                {"$set": {"status": "failed", "error": "Không lấy được thông tin tài khoản Google"}},
            )
            return _oauth_result_html("Lỗi thông tin", "Không đọc được profile Google của bạn.", ok=False)

        profile = user_res.json()

    email = profile.get("email")
    full_name = profile.get("name") or (email.split("@")[0] if email else "SmartHome User")
    avatar_url = profile.get("picture", "")

    if not email:
        return _oauth_result_html("Thiếu email", "Tài khoản Google không cung cấp địa chỉ email.", ok=False)

    existing_user = await db.db["users"].find_one({"email": email})
    needs_password = True
    if not existing_user:
        await db.db["users"].insert_one({
            "email": email,
            "full_name": full_name,
            "avatar_url": avatar_url,
            "hashed_password": None,
            "auth_provider": "google",
            "is_active": True,
            "created_at": datetime.utcnow(),
        })
    else:
        needs_password = not bool(existing_user.get("hashed_password"))
        await db.db["users"].update_one(
            {"email": email},
            {"$set": {"avatar_url": avatar_url, "full_name": existing_user.get("full_name") or full_name}},
        )

    access_token = create_access_token(data={"sub": email})

    await db.db["oauth_sessions"].update_one(
        {"session_id": state},
        {
            "$set": {
                "status": "completed",
                "access_token": access_token,
                "token_type": "bearer",
                "email": email,
                "full_name": full_name,
                "avatar_url": avatar_url,
                "needs_password": needs_password,
            }
        },
        upsert=True,
    )

    return _oauth_result_html(
        "Đăng nhập thành công!",
        f"Xin chào {full_name}. Đang tự động quay lại ứng dụng AIoT SmartHome...",
        ok=True,
        deep_link=f"aiotsmarthome://auth-callback?session_id={state}&status=ok",
    )


@router.get("/google/status/{session_id}")
async def google_status(session_id: str):
    session = await db.db["oauth_sessions"].find_one({"session_id": session_id})
    if not session:
        return {"status": "not_found"}

    if session.get("expires_at") and session["expires_at"] < datetime.utcnow():
        await db.db["oauth_sessions"].delete_one({"session_id": session_id})
        return {"status": "expired"}

    status = session.get("status", "pending")
    if status == "completed":
        await db.db["oauth_sessions"].delete_one({"session_id": session_id})
        return {
            "status": "completed",
            "access_token": session["access_token"],
            "token_type": "bearer",
            "email": session["email"],
            "full_name": session.get("full_name", ""),
            "avatar_url": session.get("avatar_url", ""),
            "needs_password": session.get("needs_password", True),
        }

    if status == "failed":
        await db.db["oauth_sessions"].delete_one({"session_id": session_id})
        return {"status": "failed", "detail": session.get("error", "Đăng nhập Google thất bại")}

    return {"status": "pending"}


@router.post("/set-password")
async def set_password(
    payload: SetPasswordRequest,
    current_user_email: str = Depends(require_user_email),
):
    target_email = payload.email.strip().lower()
    if current_user_email != target_email:
        raise HTTPException(
            status_code=403,
            detail="Bạn chỉ được phép đặt hoặc đổi mật khẩu cho chính tài khoản đang đăng nhập.",
        )

    if len(payload.new_password.strip()) < 6:
        raise HTTPException(status_code=400, detail="Mật khẩu phải có ít nhất 6 ký tự.")

    user = await db.db["users"].find_one({"email": target_email})
    if not user:
        raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản.")

    hashed_password = get_password_hash(payload.new_password.strip())
    await db.db["users"].update_one(
        {"email": target_email},
        {"$set": {"hashed_password": hashed_password}},
    )
    return {
        "message": "Đã lưu mật khẩu thành công! Lần sau bạn có thể đăng nhập nhanh bằng email & mật khẩu hoặc Face ID."
    }


@router.post("/session-login")
async def session_login(payload: SessionLoginRequest):
    try:
        decoded = jwt.decode(payload.access_token, SECRET_KEY, algorithms=[ALGORITHM])
        email = decoded.get("sub")
        if not email:
            raise HTTPException(status_code=401, detail="Token không hợp lệ.")
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=401, detail="Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.")
    except Exception:
        raise HTTPException(status_code=401, detail="Token không hợp lệ.")

    user = await db.db["users"].find_one({"email": email})
    if not user or not user.get("is_active", True):
        raise HTTPException(status_code=401, detail="Tài khoản không tồn tại hoặc đã bị khóa.")

    fresh_token = create_access_token(data={"sub": email})
    return {
        "access_token": fresh_token,
        "token_type": "bearer",
        "email": user["email"],
        "full_name": user.get("full_name", ""),
        "avatar_url": user.get("avatar_url", ""),
        "needs_password": not bool(user.get("hashed_password")),
    }


# --- QUÊN MẬT KHẨU QUA GMAIL OTP ---

@router.post("/forgot-password/send-otp")
async def forgot_password_send_otp(
    request: SendOTPRequest,
    background_tasks: BackgroundTasks,
):
    email = request.email.strip().lower()
    user = await db.db["users"].find_one({"email": email})
    if not user:
        raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản với email này.")

    otp_code = str(random.randint(100000, 999999))
    expires_at = datetime.utcnow() + timedelta(minutes=5)

    await db.db["password_reset_otps"].update_one(
        {"email": email},
        {"$set": {"otp": otp_code, "expires_at": expires_at, "updated_at": datetime.utcnow()}},
        upsert=True,
    )

    background_tasks.add_task(send_otp_email_sync, email, otp_code, "reset")
    return {"message": f"Đã gửi mã OTP đặt lại mật khẩu tới {email}."}


@router.post("/forgot-password/reset")
async def forgot_password_reset(payload: ResetPasswordRequest):
    email = payload.email.strip().lower()
    if len(payload.new_password.strip()) < 6:
        raise HTTPException(status_code=400, detail="Mật khẩu mới phải có ít nhất 6 ký tự.")

    otp_record = await db.db["password_reset_otps"].find_one({"email": email})
    if not otp_record:
        raise HTTPException(status_code=400, detail="Email chưa yêu cầu mã xác nhận đặt lại mật khẩu.")
    if otp_record.get("otp") != payload.otp_code.strip():
        raise HTTPException(status_code=400, detail="Mã OTP không chính xác.")
    if otp_record.get("expires_at") and otp_record["expires_at"] < datetime.utcnow():
        raise HTTPException(status_code=400, detail="Mã OTP đã hết hạn (5 phút). Vui lòng gửi lại.")

    user = await db.db["users"].find_one({"email": email})
    if not user:
        raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản.")

    await db.db["users"].update_one(
        {"email": email},
        {"$set": {"hashed_password": get_password_hash(payload.new_password.strip())}},
    )
    await db.db["password_reset_otps"].delete_one({"email": email})
    return {"message": "Đặt lại mật khẩu thành công! Bạn có thể đăng nhập ngay bây giờ."}