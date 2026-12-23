# SƯỜN BÁO CÁO CHI TIẾT HỆ THỐNG, HẠ TẦNG DEPLOY DEMO & ĐẶC TẢ GÓI TIN
## HỆ THỐNG NHÀ THÔNG MINH AIoT — BO MẠCH ĐIỀU KHIỂN TRUNG TÂM LINHV3 (ESP32-S3 N8R2)

> **Tài liệu phần cứng đối chiếu:** `doc/Bao_Cao_2/Bao_Cao_Thiet_Ke_Nguyen_Ly_Mach_LINHV3.docx`  
> **Mã nguồn Firmware chính (LINHV3):** `firmware_esp32/include/pins_config.h`, `firmware_esp32/src/main.cpp`, `firmware_esp32/platformio.ini`  
> **Mã nguồn Camera sơ cua (ESP32-CAM):** `firmware_esp32_cam/src/main.cpp`  
> **Mã nguồn IR Blaster độc lập (tùy chọn mở rộng phòng khác):** `firmware_esp_ir/src/main.cpp`  
> **Backend Cloud:** `server_backend/` (FastAPI + Uvicorn + Motor + Paho-MQTT + Groq AI + Edge-TTS)  
> **Ứng dụng di động:** `client_app/` (Flutter Cross-Platform Android APK & iOS IPA)

---

## CHƯƠNG 1. TỔNG QUAN HỆ THỐNG, CÔNG NGHỆ SỬ DỤNG & HẠ TẦNG DEPLOY DEMO

### 1.1. Mục tiêu và phạm vi đồ án
- Thiết kế và chế tạo hoàn chỉnh **bo mạch điều khiển trung tâm 3 kênh chuẩn công nghiệp LINHV3** trên nền tảng vi điều khiển **ESP32-S3-DevKitC-1-N8R2**, tách biệt hoàn toàn vùng cao áp `220 VAC` và vùng điều khiển `5 V / 3.3 V` bằng cách ly quang hai chiều.
- Giải quyết triệt để bài toán **đồng bộ trạng thái tải thực (Closed-Loop Verification)** nhờ 3 kênh phản hồi điện áp xoay chiều `AC_SENSE_1..3` sau tiếp điểm Relay và **giám sát/bảo vệ điện năng thực** bằng module `PZEM-004T-100A-V3`.
- Duy trì **node ESP32-CAM sơ cua độc lập** phục vụ giám sát hình ảnh MJPEG thời gian thực và điều khiển đèn Flash từ xa qua MQTT.
- Triển khai toàn bộ Backend, Database và Trợ lý AI giọng nói tiếng Việt lên **hạ tầng Cloud miễn phí 0 đồng chạy 24/7 tại khu vực Singapore**, loại bỏ hoàn toàn việc phụ thuộc máy tính cá nhân và đường hầm `ngrok`.
- Đóng gói và phát hành ứng dụng di động thật cho cả **Android (`.apk`)** và **iOS (`.ipa`)** tự động thông qua **GitHub Actions CI/CD** và **GitHub Releases**.

### 1.2. Bảng tổng hợp Công nghệ, Thư viện & Dịch vụ Deploy Demo

| Tầng hệ thống | Công nghệ / Dịch vụ sử dụng | Phiên bản / Cấu hình | Nơi triển khai / Vai trò thực tế |
|---|---|---|---|
| **Phần cứng chính** | `ESP32-S3-DevKitC-1-N8R2` + PCB `LINHV3` | Dual-core LX7 240 MHz, 8 MB Quad Flash (`qio`), 2 MB QSPI PSRAM (`qspi`), PCB 2 lớp FR-4 `157.5 × 106.5 mm` | Nút điều khiển trung tâm: 3 Relay cách ly quang, 3 `AC_SENSE`, 3 Nút nhấn cơ, `PZEM-004T-100A-V3`, `AHT20/SHT31/DHT22`, `PIR` |
| **Phần cứng sơ cua** | `AI-Thinker ESP32-CAM` | ESP32 + Camera OV2640 + Flash LED GPIO4 | Node Camera giám sát độc lập: phát MJPEG port `81`, tự báo IP qua MQTT |
| **Firmware & Build** | C++ / Arduino Framework trên **PlatformIO** | `espressif32`, `ArduinoJson ^6.21.5`, `PubSubClient ^2.8`, `WiFiManager ^2.0.17`, `PZEM-004T-v30 ^1.1.2`, `Adafruit AHTX0 ^2.0.5`, `Adafruit SHT31 ^2.2.2`, `DHT ^1.4.6`, `ArduinoOTA` | Biên dịch firmware nạp qua USB-UART / USB-Native hoặc cập nhật không dây OTA |
| **IoT Broker** | **HiveMQ Public MQTT Broker** | `broker.hivemq.com:1883` (TCP, QoS 0/1) | Trung chuyển gói tin hai chiều giữa LINHV3, ESP32-CAM, Node IR và Backend Cloud |
| **Backend Server** | **FastAPI + Uvicorn (Python 3.12 Docker)** | `fastapi`, `uvicorn[standard]`, `motor`, `pymongo[srv]`, `paho-mqtt`, `PyJWT`, `bcrypt`, `groq`, `httpx`, `edge-tts`, `gTTS` | **Deploy Demo trên Render (Free Tier — Region Singapore)** thông qua `render.yaml` & `server_backend/Dockerfile` (`https://nexhome-backend-d7eh.onrender.com`) |
| **Chống ngủ đông** | **UptimeRobot (Free Plan)** | Ping `HEAD /health` chu kỳ **5 phút/lần** | Giữ container Render Free thức 24/7 (750 giờ/tháng miễn phí), triệt tiêu độ trễ cold-start |
| **Cơ sở dữ liệu** | **MongoDB Atlas (Free Tier M0)** | 512 MB Storage, 500 Connections, **AWS Singapore (`ap-southeast-1`)** | Lưu trữ bền vững 9 collections (users, devices, logs, sensors, power_metrics, alerts, schedules, AI history, settings) |
| **Trí tuệ AI (LLM)** | **AI 3 tầng:** Fast-Path NLU (`<2ms`) + **Groq Cloud LPU** + Local NLU | Model hoạt động: **`qwen/qwen3.8-27b`** trên Groq Cloud Free API (`response_format: json_object`) | Điều khiển giọng nói tiếng Việt tự nhiên, tự sửa lỗi STT, nhớ ngữ cảnh 12 lượt, chống ảo giác thiết bị |
| **Tổng hợp giọng nói** | **Edge Neural TTS + gTTS** | `vi-VN-HoaiMyNeural`, `vi-VN-NamMinhNeural` (chạy song song fallback `gTTS` + pre-warm + LRU cache 128 câu) | Đọc phản hồi trợ lý AI tự nhiên trên điện thoại không cần API Key trả phí |
| **Dữ liệu bối cảnh** | **Open-Meteo API** | Miễn phí, không cần API Key, cache 15 phút, tọa độ cố định Việt Nam (`UTC+7`) | Cung cấp nhiệt độ/mưa nắng ngoài trời thực tế cho trợ lý AI |
| **Xác thực & Mail** | **JWT (HS256) + Google OAuth 2.0 + Gmail SMTP** | Access Token 7 ngày, OAuth Callback trên Render, gửi mã OTP 6 số qua SSL port 465 | Đăng nhập Email/Mật khẩu, Đăng nhập nhanh với Google, OTP Đăng ký & Quên mật khẩu |
| **Ứng dụng di động** | **Flutter (Dart 3.14 / Flutter 3.50)** | `http`, `web_socket_channel`, `speech_to_text ^7.5.0`, `audioplayers`, `flutter_tts`, `flutter_mjpeg`, `awesome_notifications`, `local_auth` | Ứng dụng Native cho cả **Android** và **iOS** (Face ID / Vân tay, Voice Wake-word *"Hey Nova"*, Dashboard Realtime, Camera Live) |
| **CI/CD & Phát hành** | **GitHub Actions + GitHub Releases** | `build-android.yml` (`ubuntu-latest`, JDK 21, Gradle 9.5, AGP 9.3.1) & `build-ios.yml` (`macos-15-intel`, Xcode) | Tự động đóng gói và xuất link tải công khai miễn phí: **`NexHome-Android.apk`** và **`SmartHome.ipa`** |

### 1.3. Kiến trúc triển khai Demo & luồng kết nối tổng thể

```mermaid
flowchart LR
    subgraph EDGE["Tầng 1: Phần cứng tại nhà (Edge Nodes)"]
        S3["Bo mạch LINHV3\nESP32-S3-DevKitC-1-N8R2\n3 Relay + 3 AC_SENSE + 3 Nút\nPZEM-004T + AHT20/SHT31 + PIR"]
        CAM["ESP32-CAM Sơ cua\nAI-Thinker OV2640\nMJPEG :81 + Flash LED"]
    end

    subgraph BROKER["Tầng 2: IoT Messaging"]
        MQTT["HiveMQ MQTT Broker\nbroker.hivemq.com:1883"]
    end

    subgraph CLOUD["Tầng 3: Hạ tầng Cloud Demo 0 đồng (Singapore)"]
        UPTIME["UptimeRobot\nHEAD /health mỗi 5 phút"]
        API["Render Cloud (Singapore)\nFastAPI + Docker Python 3.12\nREST + WSS + Scheduler UTC+7"]
        DB[("MongoDB Atlas M0\nAWS Singapore 512MB")]
        GROQ["Groq Cloud LPU\nqwen/qwen3.8-27b"]
        TTS["Edge Neural TTS / gTTS\n& Open-Meteo Weather"]
        OAUTH["Google OAuth2\n& Gmail SMTP OTP"]
    end

    subgraph DIST["Tầng 4: CI/CD & Client App"]
        GH["GitHub Actions + Releases\nNexHome-Android.apk\nSmartHome.ipa"]
        MOBILE["Điện thoại người dùng\nAndroid / iPhone"]
    end

    UPTIME -->|"Keep-Alive 24/7"| API
    S3 <-->|"MQTT JSON (TCP 1883)"| MQTT
    CAM <-->|"MQTT IP & Flash"| MQTT
    MQTT <-->|"paho-mqtt QoS 1"| API
    API <-->|"Motor Async TLS"| DB
    API <-->|"HTTPS JSON"| GROQ
    API <-->|"HTTPS"| TTS
    API <-->|"OAuth2 / SMTP 465"| OAUTH
    GH -.->|"Tải file cài trực tiếp"| MOBILE
    MOBILE <-->|"HTTPS REST + JWT\nWSS /ws Realtime"| API
    CAM -.->|"HTTP MJPEG :81/stream\n(Cùng Wi-Fi LAN)"| MOBILE
```

> **Lưu ý quản lý bí mật (Secret Management) khi Deploy:** Toàn bộ thông tin nhạy cảm (`MONGODB_URL`, `GROQ_API_KEY`, `JWT_SECRET_KEY`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `SMTP_USER`, `SMTP_PASS`) **tuyệt đối không lưu trong mã nguồn GitHub**, mà được khai báo riêng trong mục **Environment Variables** được mã hóa của Render Cloud.

---

## CHƯƠNG 2. THIẾT KẾ PHẦN CỨNG BO MẠCH CHÍNH THỨC LINHV3

### 2.1. Thông số kỹ thuật & thiết kế an toàn điện 220 VAC
- **Vi điều khiển:** `ESP32-S3-DevKitC-1-N8R2` (Dual-core Xtensa LX7 240 MHz, 8 MB Quad Flash `qio`, 2 MB Quad PSRAM `qspi`).
- **Nguồn cấp & bảo vệ:** `220 VAC 50 Hz` → Cầu chì ống `F1 (4 A / 250 VAC)` + Varistor chống sét lan truyền `U2 (MOV-10D471K)` → Nguồn xung cách ly `PS2 (HLK-10M05, 5 V / 2 A)` lọc `C5 (470 µF)` + `C1 (100 nF)` → IC ổn áp tuyến tính `U10 (AMS1117-3.3, 3.3 V / 0.8 A)` lọc `C6 (47 µF)` + `C2 (100 nF)` + diode xả ngược `D7 (1N4007)`.
- **Tách nguồn LDO tránh xung đột:** Chân `3V3` trên kit ESP32-S3 để hở (`NC`), không nối chung với ngõ ra `+3.3 V` của `U10` trên mạch LINHV3.
- **Mạch in PCB:** 2 lớp FR-4 TG135 dày `1.6 mm`, đồng `1 oz`, kích thước `157.5 × 106.5 mm`, tổng **78 linh kiện (58 SMD, 20 THT)**, khoảng hở cách ly vùng AC–DC đạt `5.08–5.35 mm` (> 5 mm chuẩn an toàn), đường nguồn AC rộng `2.5 mm` chịu dòng liên tục `~4.65 A` (@ ΔT = 10°C).

### 2.2. Bảng phân bổ chân chính thức (Official Pinout LINHV3)

| GPIO | Tên tín hiệu (Net) | Hướng | Mức tích cực | Chức năng & Linh kiện liên kết |
|---:|---|---|---|---|
| `GPIO 12` | `IN1` | Output | **LOW = Đóng** | Relay Kênh 1 (`U7 PC817 → Q1 S8050 → K1 → J5`) |
| `GPIO 8` | `IN2` | Output | **LOW = Đóng** | Relay Kênh 2 (`U4 PC817 → Q2 S8050 → K2 → J8`) |
| `GPIO 7` | `IN3` | Output | **LOW = Đóng** | Relay Kênh 3 (`U5 PC817 → Q3 S8050 → K3 → J9`) |
| `GPIO 11` | `AC_SENSE_1` | Input | **LOW = Có 220V** | Phản hồi tải thực Kênh 1 (`L_OUT_1 → 2×68kΩ → U6 817C → RC 222ms`) |
| `GPIO 17` | `AC_SENSE_2` | Input | **LOW = Có 220V** | Phản hồi tải thực Kênh 2 (`L_OUT_2 → 2×68kΩ → U9 817C → RC 222ms`) |
| `GPIO 5` | `AC_SENSE_3` | Input | **LOW = Có 220V** | Phản hồi tải thực Kênh 3 (`L_OUT_3 → 2×68kΩ → U8 817C → RC 222ms`) |
| `GPIO 15` | `IO1` | Input | **LOW = Nhấn** | Nút nhấn cơ `S2` (Kênh 1, kéo lên ngoài `R45 = 10 kΩ`) |
| `GPIO 6` | `IO2` | Input | **LOW = Nhấn** | Nút nhấn cơ `S3` (Kênh 2, kéo lên ngoài `R46 = 10 kΩ`) |
| `GPIO 4` | `IO3` | Input | **LOW = Nhấn** | Nút nhấn cơ `S4` (Kênh 3, kéo lên ngoài `R47 = 10 kΩ`) |
| `GPIO 13` | `PZEM_RX_3V3` | Input (UART1) | 3.3 V TTL | Nhận dữ liệu từ `TX` PZEM-004T qua MOSFET `Q5 (BSS138)` |
| `GPIO 14` | `PZEM_TX_3V3` | Output (UART1) | 3.3 V TTL | Gửi lệnh Modbus tới `RX` PZEM-004T qua MOSFET `Q4 (BSS138)` |
| `GPIO 9` | `ENV_SCL` | Output (I2C) | 3.3 V I2C | Xung nhịp I2C tới giắc `J6` chân 4 (`AHT20` / `SHT31`) |
| `GPIO 10` | `ENV_SDA_DHT` | I/O (I2C/1-Wire) | 3.3 V | Dữ liệu I2C giắc `J6` chân 3 (hoặc `DATA` khi cắm `DHT22`) |
| `GPIO 18` | `PIR_IN` | Input | **HIGH = Có người** | Ngõ ra cảm biến chuyển động `PIR` giắc `J7` chân 2 |
| `GPIO 16` | `SPARE_1` | Dự phòng | 3.3 V | Ngõ mở rộng Dynamic GPIO hoặc LED phát hồng ngoại IR 940 nm |

> **Quy hoạch chân sạch:** Toàn bộ tín hiệu tập trung ở dải `GPIO 4..18`, né hoàn toàn chân Strapping (`0, 3, 45, 46`), USB Native (`19, 20`), Flash/PSRAM (`26..37`) và UART0 (`43, 44`). Khi nạp firmware qua cáp USB, bắt buộc **ngắt hoàn toàn nguồn 220 VAC khỏi domino `J1`**.

---

## CHƯƠNG 3. KIẾN TRÚC FIRMWARE LINHV3 v4.0 VÀ ESP32-CAM SƠ CUA

### 3.1. Quy trình khởi động an toàn chống giật Relay (Glitch-Free Boot)
1. Ngay đầu `setup()`, ghi trước `digitalWrite(pin, HIGH)` (`RELAY_OFF`) **trước khi** thiết lập `pinMode(pin, OUTPUT)` cho cả 3 chân `GPIO 12, 8, 7`, loại bỏ xung giật đóng relay lúc cấp nguồn.
2. Cấu hình `INPUT` (không bật pull-up nội) cho `AC_SENSE_1..3` (đã có `R13/R23/R33 = 47 kΩ`) và `BTN_1..3` (đã có `R45/R46/R47 = 10 kΩ`).
3. Tự động dò cảm biến tại cổng `J6`: thử `AHT20 (0x38)` → thử `SHT31 (0x44)` → nếu không thấy thiết bị I2C thì tự chuyển sang chế độ dự phòng `DHT22 (GPIO 10)`.
4. Khởi tạo `Serial1` (`9600-8N1`, RX=`13`, TX=`14`) cho `PZEM-004T-100A-V3`.
5. Kết nối Wi-Fi qua **WiFiManager** (`NexHome-LINHV3-Config`), bật **ArduinoOTA** (`NexHome-LINHV3-S3`) để nâng cấp firmware không dây khi mạch đã lắp vào tủ điện.

### 3.2. Vòng lặp thời gian thực Non-Blocking (5 mức ưu tiên)
1. **3 Nút nhấn cơ (`S2, S3, S4`):** Lọc chống dội `40 ms` không chặn (`millis()`), điều khiển tại chỗ tức thì **ngay cả khi mất Wi-Fi/Internet**, đồng bộ trạng thái ngay khi có MQTT.
2. **Đối chứng khép vòng `AC_SENSE_1..3`:** Do tầng lọc RC có hằng số thời gian `τ = 47.22 kΩ × 4.7 µF ≈ 222 ms` (thời gian nạp lên mức `HIGH` ~308 ms), firmware đợi `450 ms` sau mỗi lần chuyển mạch rồi so sánh `commandedOn` với `readAcSense(i)`. Nếu lệch → lập tức bật cờ lỗi `fault_i` và gửi cảnh báo `smarthome/alerts/hardware`.
3. **Cảm biến chuyển động PIR (`GPIO 18`):** Bắt sườn lên (`LOW → HIGH`) gửi tức thì lên `smarthome/sensors/pir/data` (Backend áp dụng cooldown `120 s` chống spam).
4. **Đo điện năng & bảo vệ quá tải `PZEM-004T`:** Đọc mỗi `2000 ms`; nếu công suất tổng `P ≥ 800 W` (dưới ngưỡng cầu chì 4 A ~880 W) thì tự gọi `emergencyCutoffAll()` ngắt cả 3 kênh relay và phát cảnh báo khẩn cấp.
5. **Cảm biến môi trường J6:** Đọc và gửi nhiệt độ/độ ẩm mỗi `5000 ms`.

---

## CHƯƠNG 4. ĐẶC TẢ CHI TIẾT TOÀN BỘ GÓI TIN VÀ LUỒNG TRUYỀN THÔNG

### 4.1. Sơ đồ tuần tự (Sequence Diagrams) các kịch bản gói tin chính

#### A. Luồng điều khiển từ App & Đối chứng trạng thái tải thực `AC_SENSE`
```mermaid
sequenceDiagram
    actor User as Người dùng (App)
    participant API as FastAPI Cloud (Render)
    participant DB as MongoDB Atlas
    participant MQTT as HiveMQ Broker
    participant S3 as LINHV3 (ESP32-S3)

    User->>API: POST /devices/led_1/control {"status": true} + JWT
    API->>DB: Cập nhật status=true & ghi device_logs
    API->>MQTT: Publish smarthome/esp/gpio/control {"pin":12,"action":"on"} (QoS 1)
    API-->>User: WebSocket device_update {device_id:"led_1", status:true}
    MQTT->>S3: Chuyển tiếp gói lệnh GPIO 12 = ON
    S3->>S3: Xuất GPIO12 = LOW -> PC817 -> S8050 -> Đóng Relay K1
    Note over S3: Chờ ổn định mạch lọc RC AC_SENSE (450 ms)
    S3->>S3: Đọc GPIO11 (AC_SENSE_1)
    alt AC_SENSE_1 == LOW (Có điện 220V thực)
        S3->>MQTT: Publish smarthome/devices/linhv3_node1/status {relay1:true, ac_sense1:true, fault1:false}
        MQTT->>API: Đồng bộ ac_present=true vào DB & WebSocket
    else AC_SENSE_1 == HIGH (Mất điện / Hỏng Relay / Đứt cầu chì)
        S3->>MQTT: Publish smarthome/alerts/hardware {code:"ac_sense_mismatch", channel:1, message:"..."}
        MQTT->>API: Lưu hardware_alerts & broadcast WebSocket ai_alert (hardware)
        API-->>User: Đẩy thông báo cảnh báo sự cố phần cứng lên App
    end
```

#### B. Luồng Bảo vệ quá công suất `PZEM-004T` (> 800 W) & Trợ lý AI 3 tầng
```mermaid
sequenceDiagram
    participant PZEM as PZEM-004T-100A-V3
    participant S3 as LINHV3 (ESP32-S3)
    participant MQTT as HiveMQ
    participant API as FastAPI Cloud
    participant AI as Groq qwen/qwen3.8-27b
    actor User as Người dùng (App)

    loop Mỗi 2 giây
        S3->>PZEM: UART1 Modbus-RTU 8B (F8 04 00 00 00 0A 64 64)
        PZEM-->>S3: Phản hồi 25B (V, I, P, E, Hz, PF + CRC16)
        S3->>MQTT: Publish smarthome/sensors/pzem/data {voltage, current, power, ...}
        MQTT->>API: Lưu power_metrics & broadcast WebSocket type="power"
        opt Nếu P >= 800 W
            S3->>S3: Ngắt khẩn cấp cả 3 Relay (GPIO 12, 8, 7 = HIGH)
            S3->>MQTT: Publish smarthome/alerts/hardware {code:"overload_cutoff"}
            MQTT->>API: Broadcast WebSocket ai_alert khẩn cấp -> App
        end
    end

    User->>API: POST /ai/chat {"message": "hơi tối bật đèn phòng khách"}
    alt Lệnh ngắn khớp Fast-Path (< 2 ms)
        API->>API: fix_vietnamese_asr() + SmartHomeIntentModel -> led_1 ON
    else Câu phức tạp / Hội thoại tự nhiên
        API->>AI: HTTPS JSON + lịch sử 12 lượt + cảm biến + thời tiết VN
        AI-->>API: JSON {device_id:["led_1"], action:true, reply:"..."}
    end
    API->>API: prewarm_speech(reply) (Edge Neural TTS // gTTS)
    API->>MQTT: Publish smarthome/esp/gpio/control {"pin":12,"action":"on"}
    API-->>User: JSON {reply, device_id, action, engine}
    User->>API: POST /ai/tts {text: reply, voice: "edge_female"}
    API-->>User: audio/mpeg (đã pre-warm/cache sẵn)
```

---

### 4.2. Tầng 1 — Gói tin nội mạch phần cứng (Hardware-Level Frames)

#### A. Khung truyền Modbus-RTU cho PZEM-004T-100A-V3 (UART1 `9600-8N1`, qua BSS138 `Q4/Q5`)

**1. Gói yêu cầu đọc 10 thanh ghi đo lường (ESP32 `GPIO 14` → `Q4` → PZEM `RX`, 8 byte):**

| Byte | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| **Hex** | `0xF8` | `0x04` | `0x00` | `0x00` | `0x00` | `0x0A` | `0x64` | `0x64` |
| **Ý nghĩa** | Slave Addr | Function (`Read Input Registers`) | Start Addr Hi | Start Addr Lo | Reg Count Hi | Reg Count Lo (`10`) | CRC-16 Lo | CRC-16 Hi |

**2. Gói phản hồi từ PZEM-004T (PZEM `TX` → `Q5` → ESP32 `GPIO 13`, 25 byte):**

| Offset Byte | Thanh ghi | Đại lượng | Kiểu dữ liệu | Công thức quy đổi |
|---:|---|---|---|---|
| `0..2` | Header | Addr (`0xF8`), Func (`0x04`), Len (`0x14` = 20B) | `3 × uint8` | Kiểm tra đầu khung |
| `3..4` | `0x0000` | **Điện áp (Voltage)** | `uint16 BE` | `V = raw × 0.1` (V) |
| `5..8` | `0x0001..0x0002` | **Dòng điện (Current)** | `uint32 (Lo16 + Hi16)` | `I = ((reg2 << 16) \| reg1) × 0.001` (A) |
| `9..12` | `0x0003..0x0004` | **Công suất (Power)** | `uint32 (Lo16 + Hi16)` | `P = ((reg4 << 16) \| reg3) × 0.1` (W) |
| `13..16` | `0x0005..0x0006` | **Điện năng (Energy)** | `uint32 (Lo16 + Hi16)` | `E = ((reg6 << 16) \| reg5) × 0.001` (kWh) |
| `17..18` | `0x0007` | **Tần số (Frequency)** | `uint16 BE` | `f = raw × 0.1` (Hz) |
| `19..20` | `0x0008` | **Hệ số công suất (PF)** | `uint16 BE` | `PF = raw × 0.01` |
| `21..22` | `0x0009` | **Cờ cảnh báo nội bộ** | `uint16 BE` | `0xFFFF` = Alarm, `0x0000` = Normal |
| `23..24` | Trailer | **CRC-16 Modbus** | `uint16 LE` | Đa thức `0xA001` kiểm tra lỗi bit |

#### B. Khung truyền I2C cổng cảm biến môi trường J6 (`SCL = GPIO 9`, `SDA = GPIO 10`, `100 kHz`)
- **AHT20 (Địa chỉ `0x38`):** Gửi `[0x38+W] 0xAC 0x33 0x00` → chờ 80 ms → đọc 6 byte `[Status, H19..12, H11..4, H3..0|T19..16, T15..8, T7..0]` → `RH = (rawH / 2^20) × 100%`, `T = (rawT / 2^20) × 200 − 50°C`.
- **SHT31-D (Địa chỉ `0x44`):** Gửi `[0x44+W] 0x24 0x00` → đọc 6 byte `[T_MSB, T_LSB, CRC8, RH_MSB, RH_LSB, CRC8]` → `T = -45 + 175 × rawT / 65535`, `RH = 100 × rawRH / 65535`.
- **DHT22 dự phòng (`GPIO 10`):** Chuẩn 1-Wire 40 bit (`16b RH + 16b T + 8b Checksum`).

---

### 4.3. Tầng 2 — Đặc tả toàn bộ 10 gói tin MQTT (`broker.hivemq.com:1883`)

| STT | Topic MQTT | Chiều | QoS | Chu kỳ / Kích hoạt | Chức năng |
|---:|---|---|---:|---|---|
| 1 | `smarthome/esp/gpio/control` | Cloud → LINHV3 | 1 | Theo lệnh | Đóng/ngắt động chân Relay (`12, 8, 7, 16`) |
| 2 | `smarthome/devices/linhv3_node1/status` | LINHV3 → Cloud | 0 | Tức thì khi thay đổi | Đồng bộ `relay1..3`, `ac_sense1..3`, `fault1..3` |
| 3 | `smarthome/sensors/dht11/data` | LINHV3 → Cloud | 0 | Mỗi 5 giây | Gửi nhiệt độ, độ ẩm (`aht20`/`sht31`/`dht22`) |
| 4 | `smarthome/sensors/pir/data` | LINHV3 → Cloud | 0 | Tức thì (cạnh lên) | Cảnh báo chuyển động an ninh PIR (J7) |
| 5 | `smarthome/sensors/pzem/data` | LINHV3 → Cloud | 0 | Mỗi 2 giây | Dữ liệu điện năng V, A, W, kWh, Hz, PF |
| 6 | `smarthome/alerts/hardware` | LINHV3 → Cloud | 0 | Tức thì khi sự cố | Lỗi lệch `AC_SENSE` hoặc tự cắt quá tải `≥ 800 W` |
| 7 | `smarthome/esp/ir/control` | Cloud → IR Node | 1 | Theo lệnh | Gói điều khiển điều hòa hồng ngoại 940 nm |
| 8 | `smarthome/camera/ip` | ESP32-CAM → Cloud | 0 | Khi boot & mỗi 5 phút | Tự khai báo IP LAN & port `81` |
| 9 | `smarthome/camera/flash` | Cloud → ESP32-CAM | 1 | Theo lệnh | Bật/tắt đèn Flash LED (`"ON"` / `"OFF"`) |
| 10 | `smarthome/devices/{device_id}/control` | Cloud → LINHV3 | 1 | AI Auto / Fallback | Lệnh điều khiển trực tiếp (`den_phong_khach`, `fan_1`) |

#### Payload JSON mẫu chi tiết cho từng Topic MQTT

```json
// 1. smarthome/esp/gpio/control (Cloud -> LINHV3)
{"pin": 12, "action": "on"}

// 2. smarthome/devices/linhv3_node1/status (LINHV3 -> Cloud)
{
  "board": "LINHV3-ESP32S3-N8R2",
  "relay1": true,  "relay2": false, "relay3": true,
  "ac_sense1": true, "ac_sense2": false, "ac_sense3": true,
  "fault1": false, "fault2": false, "fault3": false
}

// 3. smarthome/sensors/dht11/data (LINHV3 -> Cloud)
{"temperature": 27.4, "humidity": 68.2, "motion": false, "sensor_type": "aht20"}

// 4. smarthome/sensors/pir/data (LINHV3 -> Cloud)
{"motion": true}

// 5. smarthome/sensors/pzem/data (LINHV3 -> Cloud)
{
  "node_id": "linhv3_node1",
  "voltage": 223.4, "current": 0.842, "power": 182.6,
  "energy": 14.528, "frequency": 50.0, "pf": 0.97
}

// 6. smarthome/alerts/hardware (LINHV3 -> Cloud)
{
  "node_id": "linhv3_node1",
  "code": "ac_sense_mismatch",
  "channel": 1,
  "message": "Cảnh báo phần cứng Kênh 1: Lệnh là BẬT nhưng AC_SENSE đo thực tế là KHÔNG CÓ ĐIỆN!",
  "uptime_s": 3612
}

// 7. smarthome/esp/ir/control (Cloud -> Node IR)
{
  "device_id": "ac_1", "node_id": "esp_ir_1", "protocol": "DAIKIN",
  "power": true, "temp": 24, "mode": "cool", "fan": "auto", "swing": false
}

// 8. smarthome/camera/ip (ESP32-CAM -> Cloud) & 9. smarthome/camera/flash (Cloud -> ESP32-CAM)
{"ip": "192.168.1.45", "stream_port": 81}
// Flash payload (plain text): "ON" hoặc "OFF"
```

---

### 4.4. Tầng 3 — Gói tin HTTPS REST API, WebSocket (`wss://.../ws`) & Camera MJPEG

- **Endpoint Cloud Demo:** `https://nexhome-backend-d7eh.onrender.com`
- **WebSocket Endpoint:** `wss://nexhome-backend-d7eh.onrender.com/ws?token=<JWT>`
- **Header xác thực:** `Authorization: Bearer <JWT_HS256>`

#### A. Bảng gói tin REST API cốt lõi

| Endpoint | Method | Request Payload | Response Payload |
|---|---|---|---|
| `/health` | `GET`, `HEAD` | — | `{"status":"ok","db_connected":true,"mqtt_connected":true,"ai_mode":"fast_path+groq:qwen/qwen3.8-27b"}` |
| `/api/auth/login` | `POST` | `{"email":"<user_email>","password":"<password>"}` | `{"access_token":"eyJ...","token_type":"bearer","email":"...","full_name":"..."}` |
| `/api/auth/google/login` | `GET` | Query `?session_id=<uuid>` | `HTTP 307` chuyển hướng Google OAuth2 → callback deep-link `aiotsmarthome://auth` |
| `/devices/available-pins` | `GET` | — | `[{"label":"GPIO 12 (Relay 1 - K1 / J5 - Nút S2)","pin":12,"is_used":true}, ...]` |
| `/devices/{id}/control` | `POST` | `{"status":true}` *(AC thêm `temperature`, `ac_mode`, `fan_speed`, `swing`)* | `{"message":"...","device":{...}}` |
| `/sensors/latest` | `GET` | — | `{"device_id":"dht11","temperature":27.4,"humidity":68.2,"timestamp":"..."}` |
| `/sensors/power/latest` | `GET` | — | `{"node_id":"linhv3_node1","voltage":223.4,"current":0.84,"power":182.6,"energy":14.528,"frequency":50.0,"pf":0.97}` |
| `/ai/chat` | `POST` | `{"message":"...","assistant_name":"Nova","session_id":"...","voice":"edge_female"}` | `{"reply":"...","device_id":["led_1"],"action":true,"temperature":null,"engine":"fast_nlu"}` |
| `/ai/tts` | `POST` | `{"text":"...","voice":"edge_female"}` | Binary `audio/mpeg` (Edge Neural Hoài My / fallback gTTS) |
| `/camera/status` | `GET` | — | `{"success":true,"ip":"192.168.1.45","url":"http://192.168.1.45:81/stream"}` |

#### B. 6 loại gói tin sự kiện WebSocket 2 chiều (`wss://.../ws`)
```json
// 1. init (Server -> App ngay khi mở WebSocket)
{"type": "init", "devices": [...], "sensor": {"temperature": 27.4, "humidity": 68.2}}

// 2. device_update (đồng bộ 2 chiều App <-> Nút cơ S2-S4 <-> AC_SENSE)
{"event": "device_update", "data": {"device_id": "led_1", "status": true, "ac_present": true, "hw_fault": false}}

// 3. sensor (nhiệt độ, độ ẩm)
{"type": "sensor", "temperature": 27.4, "humidity": 68.2}

// 4. power (điện năng PZEM-004T)
{"type": "power", "voltage": 223.4, "current": 0.842, "power": 182.6, "energy": 14.528, "frequency": 50.0, "pf": 0.97}

// 5. ai_alert (alert_type: "security" | "info" | "hardware")
{"type": "ai_alert", "alert_type": "hardware", "code": "overload_cutoff", "channel": 0, "message": "..."}

// 6. Keep-Alive: App gửi "ping" -> Server trả {"type": "pong"}
```

#### C. Luồng video Camera sơ cua MJPEG (Port 81)
- HTTP Response Header: `Content-Type: multipart/x-mixed-replace; boundary=frame`, mỗi khung ảnh gửi nối tiếp dạng `--frame\r\nContent-Type: image/jpeg\r\nContent-Length: <len>\r\n\r\n<JPEG binary>\r\n`.

---

### 4.5. Tầng 4 — Cấu trúc Database MongoDB Atlas (`smarthome_db`)

| Collection | Vai trò | Trường dữ liệu chính |
|---|---|---|
| `users` | Tài khoản & phân quyền | `email`, `full_name`, `hashed_password` (bcrypt), `auth_provider`, `avatar_url`, `is_active` |
| `devices` | Danh bạ thiết bị & ánh xạ GPIO | `device_id` (unique), `name`, `type`, `room`, `gpio_pin`, `is_inverted`, `status`, `ac_present`, `hw_fault`, `ir_config`, `owner_email` |
| `device_logs` | Nhật ký điều khiển | `device_id`, `status`, `ac_present`, `source` (`app`/`physical_button`/`ai_voice`/`scheduler`/`scene`), `actor_email`, `timestamp` |
| `sensors` | Lịch sử môi trường | `device_id`, `temperature`, `humidity`, `timestamp` |
| `power_metrics` | Lịch sử điện năng PZEM | `node_id`, `voltage`, `current`, `power`, `energy`, `frequency`, `pf`, `timestamp` |
| `hardware_alerts` | Nhật ký sự cố mạch LINHV3 | `node_id`, `code`, `channel`, `message`, `uptime_s`, `timestamp` |
| `schedules` | Lịch trình hẹn giờ (`UTC+7`) | `device_id`, `time` (`HH:MM`), `repeated_days`, `action`, `is_active` |
| `ai_conversations` | Trí nhớ hội thoại AI (12 lượt) | `session_id`, `messages: [{"role","content"}]` |
| `settings` | Cấu hình động (IP ESP32-CAM) | `type: "camera_config"`, `ip`, `updated_at` |

---

## CHƯƠNG 5. KỊCH BẢN KIỂM THỬ & KẾT QUẢ ĐO KIỂM THỰC TẾ

### 5.1. Ma trận kiểm thử tích hợp (Test Cases)

| Mã TC | Hạng mục kiểm thử | Kịch bản thực hiện | Kết quả kỳ vọng & thực tế |
|---|---|---|---|
| `TC-01` | Khởi động an toàn mạch LINHV3 | Cấp nguồn 220 VAC vào `J1` khi ESP32-S3 đang boot | Cả 3 Relay `K1–K3` giữ trạng thái mở (`HIGH`), không giật nháy tải — **Đạt** |
| `TC-02` | Điều khiển từ xa qua 4G (Cloud) | Bấm bật `led_1` (GPIO 12) trên iPhone/Android qua 4G | Backend Render Singapore nhận lệnh → MQTT → LINHV3 đóng `K1` trong `~0.2–0.3s` — **Đạt** |
| `TC-03` | Nút nhấn cơ & đồng bộ 2 chiều | Nhấn nút cơ `S2` (GPIO 15) trên mạch | Đảo trạng thái `K1` tức thì (<50 ms) và cập nhật icon trên App qua WebSocket — **Đạt** |
| `TC-04` | Đối chứng tải thực `AC_SENSE` | Cắt nguồn tải nhánh `L_OUT_1` rồi ra lệnh BẬT Kênh 1 | Sau `450 ms`, `GPIO 11` vẫn `HIGH` → gửi `ac_sense_mismatch` lên App — **Đạt** |
| `TC-05` | Bảo vệ quá công suất `PZEM-004T` | Tải vượt ngưỡng `OVERLOAD_POWER_W` (800 W) | ESP32-S3 tự cắt đồng thời 3 kênh Relay và đẩy cảnh báo `overload_cutoff` — **Đạt** |
| `TC-06` | Trợ lý AI giọng nói tiếng Việt | Nói *"bắt đen phòng khách"* (lỗi STT) & *"bật máy giặt"* (không tồn tại) | Câu 1: Fast-Path sửa thành *"bật đèn phòng khách"* (<2 ms nội bộ, 309 ms cả vòng); Câu 2: Groq `qwen/qwen3.8-27b` từ chối lịch sự, không ảo giác — **Đạt** |
| `TC-07` | Camera sơ cua ESP32-CAM | Mở Live Camera & bấm nút Flash trên App | Luồng MJPEG `:81/stream` hiển thị mượt, nút Flash bật/tắt `GPIO 4` qua MQTT — **Đạt** |
| `TC-08` | Vận hành Cloud 24/7 | Ping `HEAD /health` mỗi 5 phút qua UptimeRobot | Trả `HTTP 200 OK` (`~160 ms`), không bị ngủ đông container — **Đạt** |

### 5.2. Bảng số liệu đo kiểm hiệu năng thực tế (Benchmark)

| Thông số đo kiểm | Giá trị thực tế | Ghi chú |
|---|---|---|
| `GET /health` & `HEAD /health` (Render Singapore) | **160 ms** (`HTTP 200`) | Đã xác thực `db_connected: true`, `mqtt_connected: true` |
| `GET /devices` (Render ↔ MongoDB Atlas Singapore) | **92 ms** | Đồng bộ danh sách thiết bị tức thì |
| `GET /devices/available-pins` (Pin Pool LINHV3) | **81 ms** | Trả đầy đủ 15 chân quy hoạch bo LINHV3 |
| Lệnh AI Fast-Path (trọn vòng App ↔ Cloud ↔ DB ↔ MQTT) | **309 ms** (xử lý NLU **< 2 ms**) | Không cần chờ LLM ngoài |
| Hội thoại AI phức tạp (`Groq qwen/qwen3.8-27b`) | **726 – 1360 ms** | Nhớ ngữ cảnh 12 lượt, có thời tiết VN |
| Tài nguyên Firmware LINHV3 (`ESP32-S3-N8R2`) | **RAM 16.1%** (`52.9 KB / 327 KB`), **Flash 39.5%** (`1.32 MB / 3.34 MB`) + **2 MB PSRAM** | Biên dịch PlatformIO **SUCCESS** |
| Dung lượng gói phát hành App (GitHub Releases) | **Android APK:** `53.79 MB` / **iOS IPA:** `8.85 MB` | Đóng gói tự động CI/CD qua GitHub Actions |

---

## PHỤ LỤC: GỢI Ý CẤU TRÚC VIẾT BÁO CÁO ĐỒ ÁN HOÀN CHỈNH (50–60 TRANG)
1. **Lời mở đầu** — Tính cấp thiết, mục tiêu, đối tượng và phạm vi nghiên cứu (2 trang)
2. **Chương 1: Cơ sở lý thuyết** — ESP32-S3, cách ly quang AC/DC, Modbus-RTU, I2C, MQTT, FastAPI, WebSocket, MongoDB, Flutter, LLM/TTS (10 trang)
3. **Chương 2: Thiết kế và chế tạo phần cứng bo mạch LINHV3** — Ghép trực tiếp toàn bộ nội dung, sơ đồ nguyên lý Hình 1–11 và bảng BOM từ `Bao_Cao_Thiet_Ke_Nguyen_Ly_Mach_LINHV3.docx` (16 trang)
4. **Chương 3: Thiết kế Firmware, Backend Cloud, Trợ lý AI và Đặc tả gói tin** — Sử dụng trực tiếp Chương 1, 3, 4 và 2 sơ đồ Sequence Diagram trong tài liệu này (18 trang)
5. **Chương 4: Triển khai hệ thống Demo, Thực nghiệm & Đánh giá kết quả** — Ảnh bo mạch LINHV3 thực tế, ảnh giao diện App trên iPhone/Android, ảnh màn hình Render/MongoDB Atlas/UptimeRobot/GitHub Releases, bảng Test Cases mục 5.1 & Benchmark mục 5.2 (10 trang)
6. **Kết luận & Hướng phát triển** — Thêm biểu đồ điện năng PZEM theo ngày/tháng trên App, nâng cấp MQTT sang MQTTS (TLS port 8883), đẩy ứng dụng lên CH Play / App Store (2 trang)
