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

    # ESP32-S3 N8R2 Pin Pool - DEMO PINOUT (Mapping Label -> GPIO Number)
    # Khi hoàn thiện phần cứng, chỉ cần sửa lại các số GPIO tại đây và trong firmware_esp32/include/pins_config.h
    ESP32_PIN_MAP: dict = {
        "GPIO 4 - Cảm biến DHT11": 4,
        "GPIO 5 - Cảm biến PIR": 5,
        "GPIO 6 - Nút cứng 1": 6,
        "GPIO 7 - Nút cứng 2": 7,
        "GPIO 14 - Phát hồng ngoại IR": 14,
        "GPIO 15 (Relay 1 - Nút 1)": 15,
        "GPIO 16 (Relay 2 - Nút 2)": 16,
        "GPIO 17 (Relay 3 / Mở rộng)": 17,
        "GPIO 18 (Relay 4 / Mở rộng)": 18,
        "GPIO 8 (Mở rộng)": 8,
        "GPIO 9 (Mở rộng)": 9,
        "GPIO 10 (Mở rộng)": 10,
        "GPIO 11 (Mở rộng)": 11,
        "GPIO 12 (Mở rộng)": 12,
        "GPIO 13 (Mở rộng)": 13,
        "GPIO 21 (Mở rộng)": 21,
    }

    # Các chân cứng đã gán cho cảm biến / nút nhấn / IR trên ESP32-S3 N8R2
    ESP32_HARDCODED_PINS: list[int] = [4, 5, 6, 7, 14]

    # Map nút bấm vật lý trên ESP32-S3 N8R2 -> chân GPIO Relay tương ứng
    ESP32_RELAY_PIN_MAP: dict[str, int] = {
        "relay1": 15,
        "relay2": 16,
    }

    class Config:
        env_file = ".env"
        extra = "ignore"

settings = Settings()