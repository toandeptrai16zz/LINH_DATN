import smtplib
from email.message import EmailMessage
from app.core.config import settings


ROLE_LABELS_VI = {
    "view": "Chỉ xem trạng thái",
    "control": "Điều khiển thiết bị",
    "admin": "Quản trị viên (Điều khiển & Chia sẻ)",
    "owner": "Chủ sở hữu",
}


def _send_email_message(msg: EmailMessage) -> bool:
    if not settings.SMTP_USER or not settings.SMTP_PASS:
        print(f"⚠️ SMTP chưa cấu hình. Bỏ qua gửi mail tới {msg['To']} | Subject: {msg['Subject']}")
        return False
    try:
        with smtplib.SMTP_SSL(settings.SMTP_SERVER, settings.SMTP_PORT, timeout=15) as server:
            server.login(settings.SMTP_USER, settings.SMTP_PASS)
            server.send_message(msg)
        print(f"✅ Đã gửi email tới {msg['To']} | Subject: {msg['Subject']}")
        return True
    except Exception as e:
        print(f"⚠️ Không thể gửi email tới {msg['To']}: {e}")
        return False


def send_otp_email_sync(to_email: str, otp_code: str, purpose: str = "register") -> bool:
    msg = EmailMessage()
    if purpose == "reset":
        subject = "Mã xác thực đặt lại mật khẩu - AIoT SmartHome"
        heading = "Đặt lại mật khẩu tài khoản"
        desc = "Bạn vừa yêu cầu đặt lại mật khẩu cho tài khoản AIoT SmartHome."
    else:
        subject = "Mã xác thực đăng ký tài khoản - AIoT SmartHome"
        heading = "Chào mừng đến với AIoT SmartHome"
        desc = "Vui lòng dùng mã OTP bên dưới để hoàn tất đăng ký tài khoản."

    msg["Subject"] = subject
    msg["From"] = f"AIoT SmartHome <{settings.SMTP_USER}>"
    msg["To"] = to_email
    msg.set_content(
        f"{heading}\n\n"
        f"{desc}\n"
        f"Mã xác thực (OTP) của bạn là: {otp_code}\n"
        f"Mã có hiệu lực trong 5 phút. Tuyệt đối không chia sẻ mã này cho người khác."
    )
    msg.add_alternative(
        f"""
        <!DOCTYPE html>
        <html lang="vi">
        <body style="margin:0;padding:24px;background:#070B14;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;color:#FFFFFF;">
          <div style="max-width:480px;margin:0 auto;background:#111B2E;border:1px solid rgba(56,189,248,0.35);border-radius:20px;padding:28px;">
            <div style="font-size:13px;letter-spacing:1.2px;color:#7DD3FC;font-weight:700;text-transform:uppercase;">AIoT SmartHome</div>
            <h2 style="margin:10px 0 8px;font-size:22px;color:#FFFFFF;">{heading}</h2>
            <p style="margin:0 0 20px;color:#CBD5E1;font-size:14px;line-height:1.6;">{desc}</p>
            <div style="text-align:center;background:#0B1220;border:1px dashed #38BDF8;border-radius:16px;padding:18px;margin:20px 0;">
              <div style="font-size:12px;color:#94A3B8;margin-bottom:6px;">MÃ XÁC THỰC OTP</div>
              <div style="font-size:34px;font-weight:800;letter-spacing:8px;color:#38BDF8;">{otp_code}</div>
            </div>
            <p style="margin:0;color:#94A3B8;font-size:12.5px;line-height:1.5;">
              Mã có hiệu lực trong <strong>5 phút</strong>. Nếu bạn không thực hiện yêu cầu này, hãy bỏ qua email này.
            </p>
          </div>
        </body>
        </html>
        """,
        subtype="html",
    )
    ok = _send_email_message(msg)
    if not ok:
        print(f"📝 OTP ({purpose}) CHO {to_email} LÀ: {otp_code}")
    return ok


def send_device_share_invite_sync(
    to_email: str,
    owner_name: str,
    owner_email: str,
    device_name: str,
    room_name: str,
    role: str,
    accept_url: str,
) -> bool:
    role_vi = ROLE_LABELS_VI.get(role, "Chỉ xem trạng thái")
    msg = EmailMessage()
    msg["Subject"] = f"{owner_name} đã chia sẻ thiết bị \"{device_name}\" với bạn - AIoT SmartHome"
    msg["From"] = f"AIoT SmartHome <{settings.SMTP_USER}>"
    msg["To"] = to_email

    msg.set_content(
        f"Xin chào!\n\n"
        f"{owner_name} ({owner_email}) đã chia sẻ thiết bị thông minh với bạn trên AIoT SmartHome:\n"
        f"- Thiết bị: {device_name}\n"
        f"- Phòng: {room_name}\n"
        f"- Quyền hạn: {role_vi}\n\n"
        f"Bấm vào đường dẫn sau để chấp nhận lời mời:\n{accept_url}\n\n"
        f"Hoặc mở ứng dụng AIoT SmartHome và đăng nhập bằng Gmail {to_email} để chấp nhận trực tiếp trong ứng dụng."
    )

    msg.add_alternative(
        f"""
        <!DOCTYPE html>
        <html lang="vi">
        <body style="margin:0;padding:24px;background:#070B14;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;color:#FFFFFF;">
          <div style="max-width:520px;margin:0 auto;background:#111B2E;border:1px solid rgba(56,189,248,0.35);border-radius:22px;padding:30px;">
            <div style="font-size:12px;letter-spacing:1.4px;color:#7DD3FC;font-weight:700;text-transform:uppercase;">AIoT SmartHome • Chia sẻ thiết bị</div>
            <h2 style="margin:12px 0 8px;font-size:22px;color:#FFFFFF;">Bạn nhận được lời mời điều khiển thiết bị!</h2>
            <p style="margin:0 0 18px;color:#CBD5E1;font-size:14px;line-height:1.6;">
              <strong style="color:#FFFFFF;">{owner_name}</strong> ({owner_email}) vừa chia sẻ một thiết bị trong nhà thông minh với bạn.
            </p>
            <div style="background:#0B1220;border:1px solid rgba(255,255,255,0.12);border-radius:16px;padding:16px 18px;margin:18px 0;">
              <div style="margin-bottom:8px;font-size:14px;color:#94A3B8;">Thiết bị: <strong style="color:#FFFFFF;">{device_name}</strong></div>
              <div style="margin-bottom:8px;font-size:14px;color:#94A3B8;">Vị trí: <strong style="color:#FFFFFF;">{room_name}</strong></div>
              <div style="font-size:14px;color:#94A3B8;">Quyền hạn: <strong style="color:#34D399;">{role_vi}</strong></div>
            </div>
            <div style="text-align:center;margin:24px 0 18px;">
              <a href="{accept_url}"
                 style="display:inline-block;padding:13px 28px;border-radius:14px;background:#0284C7;color:#FFFFFF;text-decoration:none;font-weight:700;font-size:15px;">
                Chấp nhận chia sẻ ngay
              </a>
            </div>
            <p style="margin:0;color:#94A3B8;font-size:12.5px;line-height:1.5;">
              Bạn cũng có thể mở ứng dụng <strong>AIoT SmartHome</strong>, đăng nhập bằng Gmail <strong>{to_email}</strong> để xác nhận trực tiếp trên màn hình chính.
            </p>
          </div>
        </body>
        </html>
        """,
        subtype="html",
    )
    ok = _send_email_message(msg)
    if not ok:
        print(f"📝 LINK CHẤP NHẬN CHIA SẺ CHO {to_email}: {accept_url}")
    return ok
