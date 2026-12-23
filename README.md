# 🏠 Nhà Thông Minh AIoT SmartHome

## Thông tin đồ án

- **Sinh viên thực hiện:** Hà Quang Chương
- **Lớp:** D17DT&KTMT1 - Khóa D17
- **Ngành:** Công nghệ Kỹ thuật Điện tử Viễn thông
- **Trường:** Đại học Điện lực (EPU)
- **Thành phần dự án:** Hệ thống Nhà thông minh AIoT hoàn chỉnh (Mobile App + Backend Server + Firmware ESP32 + Trợ lý AI giọng nói)

---

##  Báo Cáo Tiến Độ & Cập Nhật Mới (AI 2.0)

**Cập nhật lần cuối: 03/04/2026**

Hệ thống đã chính thức nâng cấp lên phiên bản **AI 2.0** với các tính năng đột phá:
- ** Trợ lý AI Gen Z (Llama-3.3-70b)**: Phản hồi cực nhanh, hiểu tiếng lóng, sai ngữ pháp, và cá tính linh hoạt (Gen Z Mode).
- ** Hệ thống Hẹn giờ 2.0**: Tự động nhận diện chân Pin (GPIO) và logic Active Low cho từng thiết bị. Danh sách thiết bị trong Lịch trình luôn đồng bộ realtime với trang chủ.
- ** Điều khiển Room-Aware**: AI tự phân biệt "Đèn phòng ngủ" và "Đèn phòng khách" dựa trên vị trí thực tế trong DB.
- ** Anti-Hallucination AI**: Trợ lý AI có chế độ kỷ luật thép, chống bịa đặt thiết bị (không đòi bật quạt nếu nhà không có quạt).
- ** Đấu nối Cứng & Linh Hoạt**: Tương thích tốt các cảm biến thông dụng (PIR, DHT11) và Camera giám sát (ESP-CAM ESP32 stream MJPEG).
- ** WebSocket Real-time 2.0**: Đồng bộ hóa nhãn Pin (D1, D2...) và trạng thái ngay lập tức khi mở App.
- ** Nút bấm vật lý 2 chiều**: Nhấn nút cứng trên mạch → App cập nhật trạng thái realtime qua MQTT → WebSocket.
- ** AI An Ninh thông minh**: Cảm biến PIR chỉ cảnh báo khi thực sự phát hiện chuyển động (cooldown 120s), không spam thông báo.

---

## 🏗️ Kiến Trúc Hệ Thống

```
┌──────────────┐     WebSocket      ┌──────────────────┐       MQTT        ┌──────────────┐
│  Flutter App  │◄──────────────────►│  FastAPI Backend  │◄────────────────►│    ESP32      │
│  (Mobile UI)  │     HTTP REST      │  (Python Server)  │                  │  (Phần cứng)  │
└──────┬───────┘                    └────────┬─────────┘                  └──────┬───────┘
       │                                     │                                   │
       │  Speech-to-Text                     │  Groq AI (Llama-3)                │  DHT11 Sensor
       │  Text-to-Speech                     │  MongoDB                          │  PIR Sensor
       │  Locale vi_VN                       │  Scheduler                        │  Relay + Nút bấm
       └─────────────────────────────────────┴───────────────────────────────────┘
```

---

## ✅ Các Tính Năng Đã Hoàn Thiện

###  Trợ Lý AI Giọng Nói (Gen Z Edition)
- [x] **Nhận diện giọng nói tiếng Việt:** Tích hợp `speech_to_text` với quét locale tự động.
- [x] **Bộ não AI siêu tốc:** Sử dụng **Groq Cloud** (chip LPU) với model **Llama-3.3-70B-Versatile**.
- [x] **Thông minh đột xuất:** Hiểu tiếng Anh bồi, tiếng lóng, sai ngữ pháp (vd: 'light bed on' -> Bật đèn ngủ).
- [x] **Tính cách Gen Z:** Giao tiếp hài hước, mặn mòi kiểu Gen Z Việt Nam (vd: 'oke nha', 'mlem', 'đỉnh nóc').
- [x] **Fuzzy Matching:** Tự động ánh xạ tên thiết bị và phòng để ra lệnh chính xác 100%.

### 🔐 Xác Thực & Quản Lý Người Dùng
- [x] **Hệ thống đăng ký & đăng nhập:** Xác thực JWT Token qua API Backend.
- [x] **Màn hình Đăng nhập:** Giao diện hiện đại, hỗ trợ chế độ Dark/Light.
- [x] **Quên mật khẩu:** Thiết kế theo phong cách Glassmorphism (kính mờ).
- [x] **Đăng nhập mạng xã hội:** Tích hợp giao diện đăng nhập với Google.

### 📱 Bảng Điều Khiển Chính (Dashboard)
- [x] **Dữ liệu cảm biến thời gian thực:** Nhiệt độ & Độ ẩm từ DHT11 cập nhật liên tục qua WebSocket.
- [x] **Lưới thiết bị:** Trạng thái Bật/Tắt đồng bộ thời gian thực giữa App ↔ Server ↔ Phần cứng.
- [x] **Dynamic GPIO Mapping:** Gán chân Pin tùy ý trên App mà không cần nạp lại Firmware ESP32.
- [x] **Nhãn Pin thông minh:** Hiển thị nhãn D1, D2... ngay trên card thiết bị để dễ đối chiếu phần cứng.
- [x] **Nút bấm vật lý đồng bộ 2 chiều:** Nhấn nút trên mạch ESP → App cập nhật trạng thái realtime qua MQTT + WebSocket.

### 🎨 Thiết kế Giao diện (UI Design)
- [x] **Trọn bộ Design System:** Đã hoàn thiện thiết kế cho toàn bộ các màn hình chính trong thư mục `Design_App_IoT`.
- [x] **Phân loại màn hình:** Bao gồm Đăng nhập, Trang chủ, Điều khiển thiết bị, Quản lý lịch trình, Chia sẻ thiết bị và Cài đặt.

###  Tự Động Hóa & Lịch Trình (Smart Scheduling)
- [x] **Hẹn giờ thông minh:** Tự động áp dụng chân Pin và logic Active Low (gạt lên tắt/xuống bật) cho từng lịch trình.
- [x] **Đồng bộ UI realtime:** Khi lịch trình kích hoạt, App tự động cập nhật trạng thái qua WebSocket.
- [x] **Hiển thị chân Pin:** Màn hình lịch trình hiện rõ thiết bị nào đang được hẹn giờ ở chân Pin nào.
- [x] **Đồng bộ thiết bị mới nhất:** Danh sách thiết bị trong form tạo lịch trình luôn lấy từ DB mới nhất, đồng bộ khớp với trang chủ.

###  AI An Ninh & Cảm Biến Chuyển Động (PIR)
- [x] **Phát hiện chuyển động:** Cảm biến PIR gửi cảnh báo realtime qua MQTT topic riêng (`smarthome/sensors/pir/data`).
- [x] **AI An Ninh tự động:** Khi phát hiện chuyển động, AI đánh giá mức độ nguy hiểm theo giờ (ban đêm = báo động, ban ngày = thông báo nhẹ).
- [x] **Chống spam thông báo:** Cooldown 120 giây, không spam liên tục khi PIR liên tục trigger.
- [x] **Push Notification:** Đẩy thông báo khẩn cấp lên điện thoại qua Awesome Notifications.

###  Backend Server (FastAPI + Python)
- [x] **RESTful API:** Endpoints đầy đủ cho devices, sensors, schedules, AI chat.
- [x] **WebSocket Server:** Kết nối realtime 2 chiều (ping/pong keep-alive).
- [x] **Scheduler Engine:** Vòng lặp kiểm tra lịch trình mỗi phút, hỗ trợ JSON control cho ESP32.
- [x] **AI Auto Cooling:** Khi nhiệt độ ≥ 31°C, AI tự động bật quạt và thông báo (cooldown 10 phút).
- [x] **Đồng bộ nút bấm vật lý:** Backend map `relay1 → GPIO 13 (D7)`, `relay2 → GPIO 12 (D6)` để tìm thiết bị trong DB và broadcast `device_update` qua WebSocket.

###  Cấu Hình Đấu Nối Cứng Chính Thức Bo Mạch LINHV3 (ESP32-S3-DevKitC-1-N8R2)

> ⚠️ **An toàn phần cứng LINHV3:** Ngắt hoàn toàn điện lưới 220 VAC khỏi domino `J1` trước khi cắm cáp USB nạp firmware. Toàn bộ pinout khớp 100% tài liệu `doc/Bao_Cao_2/Bao_Cao_Thiet_Ke_Nguyen_Ly_Mach_LINHV3.docx`.

| GPIO | Tín hiệu | Mức tích cực | Chức năng trên bo LINHV3 |
|------|----------|--------------|--------------------------|
| `GPIO 12` | `IN1` | **LOW = Bật** | **Relay 1** (`U7 PC817 → Q1 → K1 / J5`) |
| `GPIO 8` | `IN2` | **LOW = Bật** | **Relay 2** (`U4 PC817 → Q2 → K2 / J8`) |
| `GPIO 7` | `IN3` | **LOW = Bật** | **Relay 3** (`U5 PC817 → Q3 → K3 / J9`) |
| `GPIO 11 / 17 / 5` | `AC_SENSE_1..3` | **LOW = Có 220V** | Phản hồi tải thực sau tiếp điểm Relay (`U6, U9, U8 817C` + lọc RC 222ms) |
| `GPIO 15 / 6 / 4` | `IO1 / IO2 / IO3` | **LOW = Nhấn** | 3 Nút nhấn cơ tại chỗ `S2, S3, S4` (pull-up ngoài 10kΩ) |
| `GPIO 13 / 14` | `PZEM_RX / TX` | UART1 9600-8N1 | Đo điện năng **PZEM-004T-100A-V3** qua mạch dịch mức BSS138 (`Q4/Q5`) |
| `GPIO 9 / 10` | `ENV_SCL / SDA` | I2C 3.3V | Cổng `J6`: tự dò **AHT20 (`0x38`)** / **SHT31 (`0x44`)** / dự phòng **DHT22** (`GPIO 10`) |
| `GPIO 18` | `PIR_IN` | **HIGH = Có người** | Cảm biến chuyển động **PIR** cổng `J7` |
| `GPIO 16` | `SPARE_1` | 3.3V | Chân dự phòng (Dynamic GPIO mở rộng / IR Blaster tùy chọn) |

> 📸 **Camera sơ cua:** Tính năng Camera MJPEG + Flash LED vẫn giữ nguyên ở node riêng `firmware_esp32_cam` (AI-Thinker ESP32-CAM) chạy song song qua MQTT.

### 🎛 Firmware ESP32-S3 N8R2 (C++ / PlatformIO)
- [x] **ESP32-S3 N8R2 Config:** Cấu hình chuẩn `8MB Flash + 2MB QSPI PSRAM` (`qio_qspi`, `default_8MB.csv`).
- [x] **WiFiManager:** Cấu hình WiFi qua Captive Portal (`NexHome-S3-Config`).
- [x] **MQTT Subscribe:** Nhận lệnh Dynamic GPIO JSON `{ "pin": ..., "action": ... }` có kiểm tra an toàn chân + tích hợp luôn **IR Blaster** điều khiển điều hòa (`smarthome/esp/ir/control`).
- [x] **DHT11 Sensor & PIR:** Đọc nhiệt độ/độ ẩm mỗi 10s và phát hiện chuyển động realtime lên HiveMQ.
- [x] **Camera MJPEG ESP32-CAM (Sơ cua):** Giữ nguyên node `firmware_esp32_cam` phát MJPEG Stream port 81 + Flash LED.
- [x] **Nút bấm vật lý (Non-blocking):** 2 nút (`GPIO 6, 7`) điều khiển Relay 1 (`GPIO 15`) và Relay 2 (`GPIO 16`), chống dội non-blocking và đồng bộ App 2 chiều.
- [x] **ArduinoOTA:** Hỗ trợ nạp firmware không dây qua WiFi.

---

## 🛠 Công Nghệ Sử Dụng

| Thành phần | Công nghệ | Phiên bản / Ghi chú |
|------------|-----------|---------------------|
| **Mobile App** | Flutter (Dart) | Cross-platform Android/iOS |
| **Backend** | FastAPI (Python) | Async/Await, Uvicorn |
| **AI Engine** | Groq Cloud (LPU) | Model: Llama-3.3-70B-Versatile |
| **Database** | MongoDB | NoSQL, Motor (Async Driver) |
| **Realtime** | WebSocket | 2-way, ping/pong keep-alive |
| **IoT Protocol** | MQTT | Broker: HiveMQ (Public) |
| **Firmware** | C++ / PlatformIO | ESP8266 NodeMCU + DHT11 + PIR + ArduinoOTA |
| **Camera** | ESP32-CAM | MJPEG Stream + Flash LED control |
| **Notification** | Awesome Notifications | Push notification trên Android |

---

## 📂 Cấu Trúc Dự Án

```
IoT_SmartHome_Project/
├── client_app/                          #  Ứng dụng Flutter
├── server_backend/                      #  Backend FastAPI
├── firmware_esp32/                      #  Firmware ESP8266 NodeMCU (Cảm biến + Relay)
├── firmware_esp32_cam/                  #  Firmware ESP32-CAM (Camera giám sát)
├── Design_App_IoT/                      #  Thiết kế giao diện UI/UX (Screenshots/Designs)
├── doc/                                 #  Tài liệu dự án
└── README.md                            #  File này
```

---

##  Hướng Dẫn Chạy Dự Án

### 1. Backend Server
```bash
cd server_backend
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

### 2. Mobile App (Flutter)
```bash
cd client_app
flutter run
```

### 3. Firmware ESP32-S3 N8R2 (PlatformIO)
```bash
cd firmware_esp32
pio run --target upload
# Nếu cắm cổng USB Native thay vì cổng UART/COM:
# pio run -e esp32-s3-n8r2-usb --target upload
```

### 4. Firmware ESP32-CAM Sơ Cua (PlatformIO)
```bash
cd firmware_esp32_cam
pio run --target upload
```

---

##  Các Bug Đã Sửa (Changelog)

### 03/04/2026
- **Fix PIR spam thông báo:** Tách topic PIR (`smarthome/sensors/pir/data`) khỏi topic DHT. Chỉ kích AI Security khi nhận event PIR riêng, cooldown 120s thay vì 15s.
- **Fix nút bấm vật lý không đồng bộ App:** Sửa relay_map trong backend từ label sai (D1-D4) sang GPIO number đúng (relay1→GPIO13, relay2→GPIO12).
- **Fix schedule không hiện thiết bị mới:** Dropdown lịch trình giờ luôn tải fresh danh sách thiết bị từ DB mỗi khi mở dialog.
- **Fix AI Auto Cooling spam:** Cooldown chuyển từ 10s (test mode) sang 600s (production).

### 02/04/2026
- **Fix Bootstrap Pin:** Dời Relay từ D3/D4 sang D5/D6 (sau đó D7/D6) để tránh treo boot.
- **Fix GPIO 0 bug:** Sửa lỗi Python `if gpio_pin` đánh giá sai khi `gpio_pin=0`.
- **Fix PIR stuck HIGH:** Sửa lỗi cấu hình sai mode OUTPUT cho chân cảm biến PIR.

---

## 📝 Kế Hoạch Phát Triển Tiếp Theo
- **Tích hợp cảm biến mở cửa (Door Sensor):** Báo động tự động khi cửa bị mở.
- **Micro-animations & GenZ UI:** Nâng cấp thêm các hiệu ứng vuốt/chạm xịn xò cho App.
- **Web Dashboard:** Triển khai thêm một giao diện Web Admin bằng React/Vue để quản lý thiết bị trên PC.

---

> 💡 **"Dự án đang được phát triển liên tục. Vui lòng đọc tài liệu chi tiết trong thư mục `doc/`."**
