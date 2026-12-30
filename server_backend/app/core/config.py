import os
from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    MONGODB_URL: str = "mongodb://localhost:27017"
    MONGODB_DB_NAME: str = "smarthome_db"
    MQTT_BROKER_URL: str = "broker.hivemq.com"
    MQTT_BROKER_PORT: int = 1883
    MQTT_USERNAME: str = ""
    MQTT_PASSWORD: str = ""
    GEMINI_API_KEY: str = ""
    GROQ_API_KEY: str = ""
    GROQ_MODEL: str = "qwen/qwen3.8-27b"
    OLLAMA_URL: str = "http://127.0.0.1:11434"
    OLLAMA_MODEL: str = ""
    JWT_SECRET_KEY: str = ""
    MQTT_CLIENT_ID_PREFIX: str = "nexhome_srv"

    # Vị trí mặc định cho thời tiết ngoài trời (tránh lệch sang Singapore khi deploy Cloud)
    DEFAULT_CITY: str = "Hà Nội"
    DEFAULT_LAT: float = 21.0285
    DEFAULT_LON: float = 105.8542
    AUTO_DETECT_LOCATION: bool = False

    # SMTP Config
    SMTP_SERVER: str = "smtp.gmail.com"
    SMTP_PORT: int = 465
    SMTP_USER: str = ""
    SMTP_PASS: str = ""

    # Google OAuth2 Config
    GOOGLE_CLIENT_ID: str = ""
    GOOGLE_CLIENT_SECRET: str = ""
    GOOGLE_REDIRECT_URI: str = "http://127.0.0.1:8000/api/auth/google/callback"

    # Bo mạch chính thức LINHV3 (ESP32-S3-DevKitC-1-N8R2)
    # Khớp 100% firmware_esp32/include/pins_config.h & doc/Bao_Cao_2/Bao_Cao_Thiet_Ke_Nguyen_Ly_Mach_LINHV3.docx
    ESP32_PIN_MAP: dict = {
        "GPIO 12 (Relay 1 - K1 / J5 - Nút S2)": 12,
        "GPIO 8 (Relay 2 - K2 / J8 - Nút S3)": 8,
        "GPIO 7 (Relay 3 - K3 / J9 - Nút S4)": 7,
        "GPIO 16 (Dự phòng / Mở rộng)": 16,
        "GPIO 11 - AC_SENSE_1 (U6 817C)": 11,
        "GPIO 17 - AC_SENSE_2 (U9 817C)": 17,
        "GPIO 5 - AC_SENSE_3 (U8 817C)": 5,
        "GPIO 15 - Nút nhấn S2 (Kênh 1)": 15,
        "GPIO 6 - Nút nhấn S3 (Kênh 2)": 6,
        "GPIO 4 - Nút nhấn S4 (Kênh 3)": 4,
        "GPIO 13 - PZEM_RX (UART1)": 13,
        "GPIO 14 - PZEM_TX (UART1)": 14,
        "GPIO 9 - ENV_SCL (I2C J6)": 9,
        "GPIO 10 - ENV_SDA / DHT22 (J6)": 10,
        "GPIO 18 - PIR_IN (J7)": 18,
    }

    # Các chân phần cứng cố định trên bo LINHV3 (không cho gán làm thiết bị đóng cắt)
    ESP32_HARDCODED_PINS: list[int] = [4, 5, 6, 9, 10, 11, 13, 14, 15, 17, 18]

    # Tài khoản Quản trị viên tối cao (toàn quyền cả nhà + quản lý thành viên)
    ADMIN_EMAILS: list[str] = ["haquangchuong28@gmail.com"]

    # Map 3 kênh Relay của bo LINHV3 (đồng bộ nút nhấn S2/S3/S4 & AC_SENSE_1..3)
    ESP32_RELAY_PIN_MAP: dict[str, int] = {
        "relay1": 12,
        "relay2": 8,
        "relay3": 7,
    }

    class Config:
        env_file = ".env"
        extra = "ignore"

settings = Settings()