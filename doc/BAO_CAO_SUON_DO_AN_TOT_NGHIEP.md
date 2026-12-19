# BÁO CÁO SƯỜN ĐỒ ÁN TỐT NGHIỆP

## ĐỀ TÀI: XÂY DỰNG HỆ THỐNG NHÀ THÔNG MINH AIoT TÍCH HỢP TRỢ LÝ AI CỤC BỘ, GIỌNG NÓI NEURAL, XÁC THỰC SINH TRẮC HỌC VÀ GIAO DIỆN LIQUID GLASS

> **Mục đích tài liệu:** Đây là bản báo cáo sườn kỹ thuật đầy đủ, bám sát 100% mã nguồn thực tế của hệ thống (`client_app`, `server_backend`, `firmware_esp32`, `firmware_esp32_cam`, `.github/workflows/build-ios.yml`), kèm ảnh chụp thực tế từ phiên bản ứng dụng mới nhất và hướng dẫn cài đặt – vận hành chi tiết để sinh viên chuyển thẳng sang bản Word/LaTeX nộp hội đồng.

---

## MỤC LỤC ĐỀ XUẤT

1. [Chương 1: Tổng quan đề tài và Bài toán đặt ra](#chương-1-tổng-quan-đề-tài-và-bài-toán-đặt-ra)
2. [Chương 2: Kiến trúc hệ thống và Công nghệ sử dụng](#chương-2-kiến-trúc-hệ-thống-và-công-nghệ-sử-dụng)
3. [Chương 3: Phân tích chi tiết các phân hệ và Thuật toán tích hợp](#chương-3-phân-tích-chi-tiết-các-phân-hệ-và-thuật-toán-tích-hợp)
4. [Chương 4: Kết quả giao diện ứng dụng thực tế (Phiên bản mới nhất)](#chương-4-kết-quả-giao-diện-ứng-dụng-thực-tế-phiên-bản-mới-nhất)
5. [Chương 5: Hướng dẫn Cài đặt, Cấu hình và Vận hành chi tiết (A–Z)](#chương-5-hướng-dẫn-cài-đặt-cấu-hình-và-vận-hành-chi-tiết-az)
6. [Chương 6: Kiểm thử, Đánh giá kết quả và Hướng phát triển](#chương-6-kiểm-thử-đánh-giá-kết-quả-và-hướng-phát-triển)

---

## CHƯƠNG 1: TỔNG QUAN ĐỀ TÀI VÀ BÀI TOÁN ĐẶT RA

### 1.1. Đặt vấn đề
Các hệ thống nhà thông minh (Smart Home) phổ biến hiện nay thường gặp 4 hạn chế lớn trong bối cảnh đồ án và triển khai thực tế:
1. **Phụ thuộc Cloud AI có phí / giới hạn quota:** Các trợ lý ảo dùng API bên thứ ba (OpenAI, Groq, Gemini) dễ gặp lỗi hết hạn mức, tốn chi phí duy trì và tiềm ẩn rủi ro riêng tư dữ liệu gia đình.
2. **Trải nghiệm giọng nói chưa tự nhiên:** Dùng TTS mặc định của thiết bị thường phát âm khô cứng như máy; người dùng phải giữ nút bấm thủ công mỗi lần ra lệnh.
3. **Độ trễ đồng bộ trạng thái:** Dùng cơ chế HTTP polling truyền thống gây tốn tài nguyên và chậm phản hồi khi điều khiển đồng thời từ ứng dụng, lịch trình và nút bấm vật lý.
4. **Hạn chế triển khai iOS không có Mac:** Quá trình biên dịch `.ipa` và đăng nhập Google OAuth trên iOS sideload thường gặp lỗi không khớp Bundle ID hoặc không tự quay lại ứng dụng sau xác thực.

### 1.2. Mục tiêu và Điểm mới nổi bật của đề tài
Hệ thống **AIoT SmartHome** giải quyết trọn vẹn các bài toán trên với các điểm nổi bật:
- **Trợ lý AI chạy 100% cục bộ (Local LLM + Hybrid NLU):** Vận hành mô hình `Qwen2.5-3B` trực tiếp trên GPU NVIDIA GTX 1650 (4GB VRAM) thông qua Ollama (CUDA 12) kết hợp XGrammar JSON Schema và bộ phân loại ý định Multinomial Naive Bayes dự phòng — **0 đồng chi phí API**, phản hồi trung bình **1–2.5 giây**, biết ngày giờ Việt Nam, thời tiết ngoài trời thực tế (Open-Meteo) và **nhớ ngữ cảnh 24 tin nhắn (12 lượt đối đáp) lưu trong MongoDB**.
- **Giọng nói Neural tiếng Việt & Gọi rảnh tay `"Hey <Tên>"`:** Tích hợp pipeline `/ai/tts` mặc định giọng **Hoài My Neural** (cùng Nam Minh Neural, Google Tiếng Việt và **Piper Neural VITS offline** chạy nội bộ), hỗ trợ đặt tên trợ lý tùy ý (`Nova`, `Mimi`, `Luna`, `Jarvis`...), gọi rảnh tay không cần chạm nút kèm debounce chống cắt câu và hội thoại liên tục đa lượt.
- **Xác thực hiện đại & Bảo mật:** Hỗ trợ đăng ký OTP qua Gmail, đăng nhập Google OAuth2 (tự động đóng `SFSafariViewController` quay lại ứng dụng trên iOS/Android), tự động **ghi nhớ tài khoản Gmail + đặt/lưu mật khẩu** và mở khóa nhanh bằng **Face ID / Sinh trắc học** (`local_auth` trên iOS/Android + chế độ mô phỏng Liquid Glass trên Linux Desktop).
- **Điều khiển IoT thời gian thực hai chiều:** Đồng bộ tức thì qua **WebSocket + MQTT (QoS 1)** giữa ứng dụng Flutter, máy chủ FastAPI, lịch trình tự động, nút bấm vật lý trên **NodeMCU v2 (ESP8266)** và luồng video trực tiếp từ **ESP32-CAM**.
- **Giao diện Liquid Glass đồng bộ & tối ưu:** Thiết kế kính mờ đa lớp trên nền Aurora động, tối ưu GPU bằng `RepaintBoundary` và giới hạn bán kính blur hợp lý cho trải nghiệm mượt mà trên cả iOS lẫn Linux Desktop.
- **Quy trình CI/CD build iOS IPA tự động:** Tự động đóng gói file `SmartHome.ipa` trên GitHub Actions (`macos-latest`) có sẵn cache Flutter SDK và đầy đủ quyền `Info.plist` (Face ID, Micro, Speech Recognition, HTTP, URL Scheme).

---

## CHƯƠNG 2: KIẾN TRÚC HỆ THỐNG VÀ CÔNG NGHỆ SỬ DỤNG

### 2.1. Sơ đồ kiến trúc tổng thể

```mermaid
flowchart TB
    subgraph Client["Tầng Ứng dụng (Flutter Đa nền tảng: iOS / Android / Linux)"]
        UI["Giao diện Liquid Glass UI/UX"]
        AuthC["AuthService + CredentialStorage + BiometricService (Face ID)"]
        VoiceC["VoiceService (Hey Nova Wake-word + AudioPlayers + STT)"]
        WSC["WebSocketService (Singleton + Ping 20s + Auto-Reconnect)"]
        APIC["ApiService (REST HTTP + MJPEG Camera)"]
    end

    subgraph Edge["Tầng Mạng / Tunnel"]
        Ngrok["Ngrok HTTPS Tunnel / Mạng LAN"]
    end

    subgraph Backend["Tầng Máy chủ (FastAPI - Python 3.14)"]
        AuthAPI["Auth Router (JWT, OTP, Google OAuth2, Set-Password, Session-Login)"]
        DevAPI["Devices & Camera & Sensors Router"]
        SchAPI["Schedules Router + Background Scheduler Loop"]
        AIAPI["AI Chat & TTS Router (/ai/chat, /ai/tts, /ai/reset)"]
        WSB["WebSocket ConnectionManager (Broadcast Realtime)"]
        MQTTB["MQTTService (paho-mqtt QoS 1)"]
    end

    subgraph AI["Tầng AI & Ngữ cảnh Cục bộ (0 API Key)"]
        Ollama["Ollama GPU (Qwen2.5-3B + CUDA 12 + XGrammar JSON Schema)"]
        NLU["SmartHomeIntentModel (Naive Bayes + Fuzzy Entity + Anti-Hallucination)"]
        Ctx["ContextService (Giờ VN UTC+7 + Open-Meteo Weather)"]
        TTS["TTSService (Hoài My/Nam Minh Neural + Pre-warm + Piper Offline)"]
    end

    subgraph Data["Lưu trữ & Broker"]
        Mongo[("MongoDB (smarthome_db)")]
        Broker["MQTT Broker (broker.hivemq.com:1883)"]
    end

    subgraph IoT["Tầng Phần cứng IoT"]
        ESP8266["NodeMCU v2 ESP8266 (DHT11, PIR, Relay, Nút cứng)"]
        ESPCAM["AI Thinker ESP32-CAM (MJPEG Stream :81 + Flash LED)"]
    end

    UI --> AuthC & VoiceC & WSC & APIC
    AuthC & VoiceC & WSC & APIC --> Ngrok
    Ngrok --> AuthAPI & DevAPI & SchAPI & AIAPI & WSB
    AIAPI --> Ollama & NLU & Ctx & TTS
    AuthAPI & DevAPI & SchAPI & AIAPI & MQTTB --> Mongo
    DevAPI & SchAPI & AIAPI --> MQTTB
    DevAPI & SchAPI & AIAPI & MQTTB --> WSB
    MQTTB <--> Broker
    Broker <--> ESP8266 & ESPCAM
    ESPCAM -. "MJPEG Live Stream" .-> APIC
```

### 2.2. Bảng tổng hợp công nghệ & thư viện

| Tầng hệ thống | Thành phần / Thư viện | Phiên bản / Cấu hình | Vai trò chính |
| :--- | :--- | :--- | :--- |
| **Client App** (`client_app`) | Flutter / Dart | SDK `>=3.0.0 <4.0.0` | Xây dựng ứng dụng đa nền tảng (iOS, Android, Linux) |
| | `http`, `web_socket_channel` | `^1.2.0`, `^2.4.0` | Giao tiếp REST API và WebSocket realtime |
| | `shared_preferences` | `^2.2.2` | Lưu cấu hình Backend URL động, danh sách tài khoản nhớ, tùy chọn AI |
| | `local_auth` | `^2.3.0` | Xác thực Face ID / Touch ID / Sinh trắc học phần cứng |
| | `url_launcher` | `^6.3.3` | Mở `SFSafariViewController` / Chrome Custom Tabs cho Google OAuth2 |
| | `speech_to_text`, `audioplayers`, `flutter_tts` | `6.5.0`, `^6.1.0`, `^4.0.2` | Nhận diện giọng nói (`vi-VN`), Wake-word `"Hey <Tên>"` và phát âm thanh Neural |
| | `flutter_mjpeg`, `awesome_notifications` | `^2.0.3`, `^0.11.0` | Xem camera ESP32-CAM trực tiếp và hiển thị cảnh báo an ninh AI |
| | `google_fonts`, `cupertino_icons` | `^6.1.0`, `^1.0.6` | Phông chữ `Outfit` và thành phần kiểu iOS (`CupertinoSwitch`, `CupertinoDatePicker`) |
| **Backend** (`server_backend`) | FastAPI + Uvicorn | `0.168.3` + `0.58.0` | Framework API bất đồng bộ hiệu năng cao + WebSocket |
| | MongoDB + Motor | Async `motor` / `pymongo` | Cơ sở dữ liệu NoSQL lưu người dùng, thiết bị, cảm biến, lịch trình, hội thoại AI |
| | `PyJWT`, `bcrypt`, `httpx` | — | Mã hóa mật khẩu, sinh/xác thực JWT 7 ngày, gọi Google OAuth2 & Ollama |
| | `paho-mqtt` | `2.2.0` | Giao tiếp hai chiều với thiết bị ESP8266/ESP32-CAM qua MQTT QoS 1 |
| **AI & Voice** | Ollama + `qwen2.5:3b` | v0.40.24 (CUDA 12) | Mô hình ngôn ngữ cục bộ chạy 100% trên GPU NVIDIA GTX 1650 (4GB VRAM) |
| | `edge-tts`, `gTTS`, `Piper VITS` | `vi_VN-vais1000-medium` | Tổng hợp giọng nói tiếng Việt tự nhiên (Hoài My/Nam Minh Neural + Offline VITS) |
| | Open-Meteo API | Free / No-key | Cập nhật nhiệt độ, cảm nhận, độ ẩm, gió và trạng thái mưa/nắng ngoài trời |
| **Firmware** | PlatformIO (Arduino) | ESP8266 & ESP32-CAM | `PubSubClient`, `ArduinoJson`, `DHT sensor`, `WiFiManager` |
| **CI/CD** | GitHub Actions (`build-ios.yml`) | `macos-latest` | Tự động dựng project iOS, chèn quyền `Info.plist`, build & đóng gói `SmartHome.ipa` |

### 2.3. Thiết kế cơ sở dữ liệu MongoDB (`smarthome_db`)

| Collection | Mục đích | Các trường chính |
| :--- | :--- | :--- |
| `users` | Tài khoản người dùng | `email`, `full_name`, `avatar_url`, `hashed_password`, `auth_provider` (`local`/`google`), `is_active`, `created_at` |
| `otps` | Mã xác thực đăng ký | `email`, `otp` (6 chữ số), `expires_at` (5 phút) |
| `oauth_sessions` | Phiên đăng nhập Google | `session_id`, `status` (`pending`/`completed`/`failed`), `access_token`, `email`, `full_name`, `avatar_url`, `needs_password`, `expires_at` |
| `devices` | Danh mục thiết bị động | `device_id` (unique), `name`, `type`, `room`, `gpio_pin`, `is_inverted`, `status`, `value`, `updated_at` |
| `device_logs` | Lịch sử bật/tắt | `device_id`, `status`, `source` (`app`/`physical_button`/`scheduler`/`ai`), `timestamp` |
| `sensors` | Dữ liệu cảm biến môi trường | `device_id` (`dht11`), `temperature`, `humidity`, `timestamp` |
| `schedules` | Lịch trình tự động hóa | `_id`, `device_id`, `action` (`true`/`false`), `time` (`HH:MM`), `repeated_days` (`["T2",...]`), `is_active` |
| `ai_conversations` | Trí nhớ hội thoại AI | `session_id` (email người dùng), `messages` (tối đa 24 tin nhắn gần nhất `role`/`content`) |
| `settings` | Cấu hình hệ thống | `type: "camera_config"`, `ip`, `updated_at` |

---

## CHƯƠNG 3: PHÂN TÍCH CHI TIẾT CÁC PHÂN HỆ VÀ THUẬT TOÁN TÍCH HỢP

### 3.1. Phân hệ Xác thực, Lưu nhớ tài khoản Google và Face ID

```mermaid
sequenceDiagram
    actor User as Người dùng (iPhone)
    participant App as Flutter App
    participant Safari as SFSafariViewController
    participant API as FastAPI Backend
    participant Google as Google OAuth2

    User->>App: Bấm "Tiếp tục với Google"
    App->>App: Sinh session_id ngẫu nhiên
    App->>Safari: launchUrl(inAppBrowserView)
    Safari->>API: GET /api/auth/google/login?session_id=...
    API-->>Safari: Redirect tới accounts.google.com
    User->>Google: Chọn Gmail & đồng ý
    Google->>API: GET /api/auth/google/callback?code=...&state=session_id
    API->>API: Tạo/Cập nhật user, sinh JWT, đặt needs_password
    API-->>Safari: Trả HTML thành công + Deep link aiotsmarthome://
    loop Polling mỗi 1 giây (app vẫn sống nền)
        App->>API: GET /api/auth/google/status/{session_id}
    end
    API-->>App: status=completed + JWT + profile + needs_password
    App->>App: Lưu CredentialStorageService (Gmail, token, Face ID)
    App->>Safari: closeInAppWebView() (tự đóng Safari)
    App->>User: Vào Dashboard + hiện hộp thoại Đặt mật khẩu & Face ID
```

**Các cơ chế chính đã cài đặt:**
- **Lưu nhớ tài khoản & mật khẩu ([credential_storage_service.dart](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/client_app/lib/services/credential_storage_service.dart)):** Lưu danh sách tài khoản đã đăng nhập (`email`, `fullName`, `avatarUrl`, `password`, `accessToken`, `authProvider`, `biometricEnabled`) vào bộ nhớ cục bộ; giữ lại sau khi `AuthService.logout()` để hiển thị thẻ **Đăng nhập nhanh 1 chạm / Face ID** ở lần sau.
- **Đặt mật khẩu cho tài khoản Google (`POST /api/auth/set-password`) & Đăng nhập phiên (`POST /api/auth/session-login`):** Sau khi đăng nhập Google lần đầu (`needs_password: true`), người dùng được gợi ý tạo mật khẩu ngay trên Dashboard. Khi đăng nhập nhanh bằng Face ID, hệ thống ưu tiên xác thực qua `/login` (nếu đã có mật khẩu) hoặc tự động gia hạn phiên JWT qua `/session-login`.
- **Xác thực sinh trắc học đa nền tảng ([biometric_service.dart](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/client_app/lib/services/biometric_service.dart)):**
  - Trên **iOS / Android**: Gọi `local_auth` phần cứng (đã cấu hình `NSFaceIDUsageDescription` trong `Info.plist`, `USE_BIOMETRIC` và `FlutterFragmentActivity` trên Android).
  - Trên **Linux Desktop**: Tự động chuyển sang hộp thoại mô phỏng quét Face ID dạng Liquid Glass để kiểm thử đầy đủ luồng UI/UX.

### 3.2. Phân hệ Điều khiển IoT, WebSocket Realtime và ESP32-CAM
- **WebSocket Singleton ([websocket_service.dart](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/client_app/lib/services/websocket_service.dart)):** Duy trì 1 kết nối `Broadcast Stream` dùng chung, gửi `ping` giữ kết nối mỗi 20 giây và tự động kết nối lại sau 3 giây khi rớt mạng.
- **Optimistic UI & Đồng bộ hai chiều:** Khi người dùng chạm thẻ thiết bị, giao diện đổi trạng thái tức thì rồi gửi `POST /device/update`. Backend ghi MongoDB, publish lệnh MQTT QoS 1 (`smarthome/esp/gpio/control` hoặc `smarthome/devices/{id}/control`), đồng thời broadcast sự kiện `device_update` về mọi thiết bị đang mở app. Khi nhấn nút bấm vật lý trên mạch ESP8266, `mqtt_service.py` nhận topic `smarthome/devices/+/status`, quy đổi relay ↔ GPIO pin và đẩy ngược lên ứng dụng theo thời gian thực.
- **ESP32-CAM:** Mạch camera gửi IP động qua MQTT topic `smarthome/camera/ip` → lưu vào MongoDB `settings` → ứng dụng gọi `GET /camera/status` để mở luồng `Mjpeg` live kèm nút bật/tắt đèn Flash (`POST /camera/flash`).

### 3.3. Phân hệ Tự động hóa & Lập lịch (Scheduler)
- Tiến trình nền `run_scheduler_loop()` ([scheduler_service.py](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/server_backend/app/services/scheduler_service.py)) quét từng phút theo giờ địa phương, đối khớp `time` (`HH:MM`) và `repeated_days` (`T2..CN` hoặc rỗng = chạy 1 lần).
- Tự động xử lý chân `gpio_pin` và logic đảo mức (`is_inverted`), gửi MQTT, ghi log và broadcast `device_update` tới app Flutter; lịch 1 lần sau khi kích hoạt tự động chuyển `is_active = False`.

### 3.4. Phân hệ Trợ lý AI Cục bộ, Giọng nói Neural và Gọi rảnh tay (`Hey <Tên>`)
1. **Kiến trúc Hybrid Local AI ([local_ai_service.py](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/server_backend/app/services/local_ai_service.py)):**
   - **Tầng 1 — Local LLM trên GPU:** `Ollama` chạy `qwen2.5:3b` (2.1GB VRAM, 100% GPU NVIDIA GTX 1650 dùng backend **CUDA 12**, cửa sổ ngữ cảnh `num_ctx = 4096`, `keep_alive = 60m`). Áp dụng **XGrammar JSON Schema** bắt buộc đầu ra luôn đúng cấu trúc `{"device_id": [...], "action": true/false/null, "reply": "..."}`.
   - **Tầng 2 — Ngữ cảnh thời gian thực ([context_service.py](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/server_backend/app/services/context_service.py)):** Bơm trực tiếp thời gian Việt Nam (`UTC+7`, thứ/ngày/buổi), thời tiết ngoài trời thực tế từ **Open-Meteo** (tự định vị thành phố, cache 15 phút), cảm biến trong nhà (DHT11) và danh sách thiết bị sống vào system prompt.
   - **Tầng 3 — Trí nhớ hội thoại dài:** Lưu tối đa **24 tin nhắn (12 lượt đối đáp)** theo `session_id` vào MongoDB `ai_conversations`, hỗ trợ làm mới phiên qua `POST /ai/reset`.
   - **Tầng 4 — Lưới an toàn NLU & Chống ảo giác thiết bị:** Mô hình `SmartHomeIntentModel` (Multinomial Naive Bayes + unigram/bigram tiếng Việt không dấu) đóng vai trò vừa làm bộ dự phòng offline (<10ms khi chưa bật Ollama), vừa kiểm tra tín hiệu điều khiển để **ngăn LLM bật/tắt nhầm thiết bị khi đang tán gẫu** (ví dụ: nhắc *"trà sữa đường đen"* sẽ không bị nhận nhầm chữ *"đen"* thành *"đèn"*).
2. **Pipeline Giọng nói Neural ([tts_service.py](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/server_backend/app/services/tts_service.py)):**
   - Mặc định giọng **Hoài My Neural** (`vi-VN-HoaiMyNeural`, `rate=+6%`) và hỗ trợ **Nam Minh Neural**, **Piper Neural Offline** (`vi_VN-vais1000-medium.onnx` chạy 100% nội bộ không cần internet), **Google Tiếng Việt**.
   - Patch ép `aiohttp` dùng IPv4 tránh nghẽn DNS IPv6 trên Ubuntu; tích hợp **pre-warm nền** (`prewarm_speech` gọi ngay trong `/ai/chat`), chống gọi trùng (`_INFLIGHT`) và LRU cache 128 câu.
3. **Cơ chế Gọi rảnh tay `"Hey <Tên>"` mượt trên iOS ([voice_service.dart](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/client_app/lib/services/voice_service.dart), [dashboard_screen.dart](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/client_app/lib/screens/home/dashboard_screen.dart)):**
   - Hỗ trợ đặt tên AI tự do (`Nova`, `Mimi`, `Luna`, `Jarvis`, `Nhà`...) và nhận diện nhiều biến thể phiên âm tiếng Việt (*hey nova, hây nô va, ê nova, nova ơi...*).
   - **Debounce 850ms:** Sau khi bắt từ đánh thức, tiếp tục thu trọn câu lệnh nối liền (không cắt ngang giữa chừng); nếu chỉ gọi tên thì rung `HapticFeedback` và mở mic tức thì.
   - **Fix xung đột `AVAudioSession` trên iOS:** Cấu hình `AudioPlayer` dùng `playAndRecord + defaultToSpeaker` để không khóa micro của `speech_to_text` và luôn phát âm thanh qua loa ngoài rõ ràng.
   - **Hội thoại liên tục:** Khi khung AI đang mở, sau khi AI đọc xong câu trả lời sẽ tự động mở mic nghe lượt tiếp theo để đối đáp tự nhiên nhiều câu liên tiếp.

### 3.5. Bảng tổng hợp các giao tiếp API, WebSocket và MQTT

| Giao thức | Endpoint / Topic | Chức năng |
| :--- | :--- | :--- |
| **REST Auth** | `POST /api/auth/send-otp`, `/register`, `/login` | Gửi OTP email, đăng ký, đăng nhập mật khẩu |
| **REST Auth** | `GET /api/auth/google/login`, `/google/callback`, `/google/status/{id}` | Luồng đăng nhập Google OAuth2 đa nền tảng |
| **REST Auth** | `POST /api/auth/set-password`, `/session-login` | Đặt/đổi mật khẩu cho tài khoản Google & đăng nhập nhanh qua phiên JWT |
| **REST IoT** | `GET/POST /devices`, `PUT/DELETE /devices/{id}`, `GET /devices/available-pins` | Quản lý danh mục thiết bị & chân GPIO động |
| **REST IoT** | `POST /device/update`, `GET /sensors/latest`, `GET /camera/status`, `POST /camera/flash` | Điều khiển bật/tắt, đọc cảm biến, lấy URL ESP32-CAM & điều khiển Flash |
| **REST Auto** | `GET/POST /schedules`, `PUT /schedules/{id}/toggle`, `DELETE /schedules/{id}` | Quản lý lịch trình tự động hóa |
| **REST AI** | `POST /ai/chat`, `POST /ai/tts`, `POST /ai/reset` | Trò chuyện & điều khiển AI, tổng hợp giọng Neural, xóa ngữ cảnh hội thoại |
| **WebSocket** | `WS /ws` (`init`, `sensor`, `device_update`, `device_added`, `device_deleted`, `ai_alert`) | Đẩy dữ liệu & cảnh báo an ninh thời gian thực xuống Flutter |
| **MQTT** | `smarthome/devices/{id}/control`, `smarthome/esp/gpio/control` | Gửi lệnh điều khiển từ Server → ESP8266 |
| **MQTT** | `smarthome/devices/+/status`, `smarthome/sensors/dht11/data`, `smarthome/sensors/pir/data`, `smarthome/camera/ip`, `smarthome/camera/flash` | Nhận trạng thái nút cứng, cảm biến DHT11/PIR, IP động & điều khiển Flash ESP32-CAM |

---

## CHƯƠNG 4: KẾT QUẢ GIAO DIỆN ỨNG DỤNG THỰC TẾ (PHIÊN BẢN MỚI NHẤT)

Toàn bộ ảnh dưới đây được chụp trực tiếp ở độ phân giải Retina (`780×1688`, tỷ lệ iPhone `390×844 @2x`) từ mã nguồn phiên bản ứng dụng Liquid Glass mới nhất.

### 4.1. Phân hệ Xác thực (Đăng nhập Face ID, Ghi nhớ Gmail & Đăng ký OTP)

| Hình 4.1: Màn hình Đăng nhập (Ghi nhớ Gmail + Mật khẩu + Face ID) | Hình 4.2: Màn hình Đăng ký tài khoản xác thực OTP |
| :---: | :---: |
| ![Màn hình đăng nhập Face ID](screenshots/01_login_faceid.png) | ![Màn hình đăng ký OTP](screenshots/03_register_otp.png) |

* **Mô tả Hình 4.1:** Giao diện Liquid Glass với thẻ tài khoản Google đã ghi nhớ (hiển thị badge `Google`, `Đã lưu mật khẩu`, `Face ID sẵn sàng`), nút **Mở khóa nhanh bằng Face ID**, tự điền sẵn email/mật khẩu, công tắc ghi nhớ tài khoản và nhấn giữ logo để đổi địa chỉ Backend Server động.
* **Mô tả Hình 4.2:** Form tạo tài khoản với cơ chế gửi mã OTP 6 chữ số về email trước khi hoàn tất đăng ký.

### 4.2. Phân hệ Trang chủ IoT và Trợ lý AI Nova

| Hình 4.3: Màn hình Trang chủ (Cảm biến Live, Hey Nova & Thiết bị theo phòng) | Hình 4.4: Bảng Trợ lý AI Nova (Hỗ trợ nói rảnh tay, chip gợi ý & trò chuyện) |
| :---: | :---: |
| ![Màn hình Trang chủ Dashboard](screenshots/04_dashboard_home.png) | ![Bảng Trợ lý AI Nova](screenshots/05_ai_assistant_nova.png) |

* **Mô tả Hình 4.3:** Hiển thị thông số cảm biến nhiệt độ (`26.4°C`) và độ ẩm (`64%`) cập nhật realtime qua WebSocket, thanh trạng thái gọi rảnh tay **`Gọi "Hey Nova" hoặc chạm để trò chuyện`**, nút mở **ESP32-CAM** và nút **`+`** thêm thiết bị, cùng lưới thẻ thiết bị phát sáng theo trạng thái gom nhóm theo phòng.
* **Mô tả Hình 4.4:** Bảng Trợ lý AI kính mờ mở lên khi gọi `"Hey Nova"` hoặc chạm 1 lần vào nút tròn ở giữa; tích hợp nút **Nói**, nút **Làm mới cuộc trò chuyện**, chip hỏi nhanh (*Mấy giờ rồi?*, *Thời tiết ngoài trời?*, *Bật đèn phòng khách*) và ô nhập văn bản.

### 4.3. Phân hệ Tự động hóa (Lịch trình) và Thống kê điện năng

| Hình 4.5: Tab Lịch trình tự động hóa (Automation) | Hình 4.6: Tab Thống kê điện năng tiêu thụ (Analytics) |
| :---: | :---: |
| ![Tab Lịch trình tự động hóa](screenshots/06_automation_schedule.png) | ![Tab Thống kê điện năng](screenshots/07_analytics.png) |

* **Mô tả Hình 4.5:** Quản lý danh sách lịch hẹn giờ bật/tắt thiết bị theo khung giờ 24h và ngày lặp trong tuần (`Hàng ngày`, `T2–T6`, `T7–CN`), bật/tắt nhanh từng lịch bằng `CupertinoSwitch`, vuốt sang trái để xóa và bấm nút `+` để tạo mới.
* **Mô tả Hình 4.6:** Tổng quan sản lượng điện năng tiêu thụ, biểu đồ cột kính mờ 7 ngày trong tuần và tỷ trọng tiêu thụ từng nhóm thiết bị.

### 4.4. Phân hệ Cài đặt (Face ID, Tên AI, Giọng Neural) và Chia sẻ thiết bị

| Hình 4.7: Tab Cài đặt (Face ID, Tài khoản nhớ, Tên AI, Hey Nova, Giọng nói) | Hình 4.8: Màn hình Chia sẻ quyền điều khiển thiết bị |
| :---: | :---: |
| ![Tab Cài đặt hệ thống](screenshots/08_settings_ai_faceid.png) | ![Màn hình Chia sẻ thiết bị](screenshots/09_share_device.png) |

* **Mô tả Hình 4.7:** Cho phép bật/tắt đăng nhập Face ID, đặt/đổi mật khẩu đã lưu, quản lý danh sách tài khoản ghi nhớ, đổi Backend URL động, **đặt tên Trợ lý AI**, bật/tắt **Gọi rảnh tay (`Hey Nova`)**, chọn & nghe thử **4 giọng nói Neural tiếng Việt**, chuyển ngôn ngữ VI/EN và giao diện Aurora.
* **Mô tả Hình 4.8:** Phân quyền thành viên theo 3 mức (`Chỉ xem`, `Điều khiển`, `Quản trị`) cho từng thiết bị trong nhà.

---

## CHƯƠNG 5: HƯỚNG DẪN CÀI ĐẶT, CẤU HÌNH VÀ VẬN HÀNH CHI TIẾT (A–Z)

### 5.1. Yêu cầu môi trường
- **Máy chủ chạy Backend + AI (Ubuntu/Linux khuyến nghị):**
  - CPU đa nhân (đã kiểm chứng: AMD Ryzen 5 5500U), RAM >= 8GB (khuyến nghị 16GB).
  - GPU NVIDIA >= 4GB VRAM (đã kiểm chứng: **NVIDIA GTX 1650 4GB VRAM**) để chạy `Qwen2.5-3B` ở tốc độ ~1–2.5 giây/câu; nếu không có GPU vẫn chạy được bằng Local NLU tích hợp sẵn.
  - Đã cài: Python 3.10+, MongoDB 6/7+, Flutter SDK 3.x, Ngrok (nếu muốn truy cập từ iPhone qua mạng Internet).
- **Thiết bị di động kiểm thử:** iPhone (cài `.ipa` qua `iloader`/AltStore/Sideloadly) hoặc điện thoại Android.
- **Phần cứng IoT:** NodeMCU v2 (ESP8266) + cảm biến DHT11 + cảm biến PIR + Relay 2 kênh + AI Thinker ESP32-CAM.

---

### 5.2. Bước 1 — Khởi chạy và khởi tạo cơ sở dữ liệu MongoDB

```bash
# 1. Khởi chạy dịch vụ MongoDB
sudo systemctl start mongod
sudo systemctl enable mongod

# 2. Chạy script khởi tạo collections, index và dữ liệu mẫu ban đầu
cd server_backend
source venv/bin/activate
python init_db.py
```

Kết quả sẽ tạo sẵn database `smarthome_db` gồm 2 thiết bị mẫu (`led_1` — Đèn Phòng Khách, `led_2` — Đèn Phòng Ngủ) và tài khoản quản trị mặc định (`admin@smarthome.com` / `admin123`).

---

### 5.3. Bước 2 — Cài đặt và cấu hình Backend FastAPI (`server_backend`)

```bash
cd server_backend
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

Tạo hoặc cập nhật file `server_backend/.env` theo mẫu sau:

```env
# --- Database & MQTT ---
MONGODB_URL=mongodb://localhost:27017
MONGODB_DB_NAME=smarthome_db
MQTT_BROKER_URL=broker.hivemq.com
MQTT_BROKER_PORT=1883

# --- Bảo mật JWT ---
JWT_SECRET_KEY=thay_bang_chuoi_bi_mat_dai_ngau_nhien

# --- Local AI (Ollama chạy GPU, 0 cần API key ngoài) ---
OLLAMA_URL=http://127.0.0.1:11434
OLLAMA_MODEL=qwen2.5:3b
# (Tùy chọn: để trống nếu dùng hoàn toàn Local AI)
GROQ_API_KEY=

# --- Gửi mã OTP qua Gmail (dùng App Password 16 ký tự) ---
SMTP_SERVER=smtp.gmail.com
SMTP_PORT=465
SMTP_USER=your_email@gmail.com
SMTP_PASS=your_gmail_app_password

# --- Google OAuth2 (Web Application Client trên Google Cloud Console) ---
GOOGLE_CLIENT_ID=your_google_client_id.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=your_google_client_secret
GOOGLE_REDIRECT_URI=https://<domain-ngrok-cua-ban>/api/auth/google/callback
```

Khởi chạy máy chủ Backend:

```bash
cd server_backend
source venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Kiểm tra nhanh máy chủ sống:
```bash
curl http://127.0.0.1:8000/
# Trả về: {"message":"IoT SmartHome Server - MongoDB + MQTT!"}
```

---

### 5.4. Bước 3 — Cài đặt Local AI (`Ollama + Qwen2.5-3B`) và `Piper Neural TTS`

#### A. Cài đặt Ollama không cần quyền `sudo` (tối ưu cho GTX 1650 Turing)
```bash
mkdir -p ~/.local/ollama
curl -fSL "https://ollama.com/download/ollama-linux-amd64.tar.zst" | tar --zstd -xf - -C ~/.local/ollama

# Lưu ý quan trọng cho card NVIDIA dòng Turing không có Tensor Core (GTX 1650):
# Tắt thư viện cuda_v13 để Ollama tự dùng cuda_v12 chạy 100% GPU mượt, không bị treo kernel
mv ~/.local/ollama/lib/ollama/cuda_v13 ~/.local/ollama/lib/ollama/cuda_v13.disabled

# Chạy Ollama daemon ở terminal riêng (hoặc chạy nền)
~/.local/ollama/bin/ollama serve
```

Tải mô hình `qwen2.5:3b` (dung lượng ~1.9GB, chiếm ~2.1GB VRAM khi hoạt động):
```bash
~/.local/ollama/bin/ollama pull qwen2.5:3b

# Kiểm tra model đang nạp 100% trên GPU
~/.local/ollama/bin/ollama ps
```

#### B. Cài đặt Piper Neural TTS (giọng tiếng Việt Offline dự phòng hoàn toàn cục bộ)
```bash
mkdir -p ~/.local/piper/models
curl -fSL "https://github.com/rhasspy/piper/releases/download/2023.11.14-2/piper_linux_x86_64.tar.gz" | tar -xz -C ~/.local/piper
curl -fSL -o ~/.local/piper/models/vi_VN-vais1000-medium.onnx \
  "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/vi/vi_VN/vais1000/medium/vi_VN-vais1000-medium.onnx"
curl -fSL -o ~/.local/piper/models/vi_VN-vais1000-medium.onnx.json \
  "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/vi/vi_VN/vais1000/medium/vi_VN-vais1000-medium.onnx.json"
```

---

### 5.5. Bước 4 — Đưa Backend lên Internet (Ngrok) và cấu hình Google OAuth2

```bash
# Chạy tunnel HTTPS trỏ về cổng 8000
ngrok http 8000
# (Khuyến nghị dùng Static Domain miễn phí tại dashboard.ngrok.com/domains để không đổi URL):
# ngrok http --domain=<your-static-domain>.ngrok-free.app 8000
```

**Cấu hình Google Cloud Console (chỉ làm 1 lần khi dùng Static Domain):**
1. Truy cập **Google Cloud Console → APIs & Services → Credentials**.
2. Tạo/mở **OAuth 2.0 Client ID** loại **Web application**.
3. Tại mục **Authorized redirect URIs**, bấm **+ ADD URI** và dán chính xác (không chứa khoảng trắng đầu/cuối):
   ```text
   https://<domain-ngrok-cua-ban>/api/auth/google/callback
   ```
4. Cập nhật đúng URL đó vào biến `GOOGLE_REDIRECT_URI` trong `server_backend/.env` rồi khởi động lại `uvicorn`.

---

### 5.6. Bước 5 — Chạy Ứng dụng Flutter (`client_app`) và Cài lên iPhone (`.ipa`)

#### A. Chạy thử nhanh trên máy tính Linux hoặc Android
```bash
cd client_app
flutter pub get

# Chạy trên Linux Desktop
flutter run -d linux

# Hoặc chạy trên điện thoại Android đã cắm cáp USB
flutter run -d android
```

#### B. Build file `SmartHome.ipa` tự động và cài lên iPhone (không cần máy Mac)
1. Push mã nguồn lên nhánh `main` trên GitHub.
2. Workflow [.github/workflows/build-ios.yml](file:///home/toan/Desktop/flutter-fastapi-smarthome-main/.github/workflows/build-ios.yml) tự động chạy trên runner `macos-latest`:
   - Tạo cấu trúc Xcode iOS, chèn đủ quyền `Info.plist` (`NSFaceIDUsageDescription`, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, `NSAppTransportSecurity`, `CFBundleURLTypes: aiotsmarthome`).
   - Tắt `BUILD_LIBRARY_FOR_DISTRIBUTION` để tránh lỗi bridging header khi build release không ký (`flutter build ios --release --no-codesign`).
   - Đóng gói `Payload/Runner.app` thành `SmartHome.ipa` và tải lên mục **Artifacts → SmartHome-IPA**.
3. Tải file `SmartHome-IPA.zip`, giải nén lấy `SmartHome.ipa` và nạp vào iPhone qua `iloader` / AltStore / Sideloadly (xem thêm tài liệu kèm theo tại `huong_dan_su_dung/`).
4. **Cấu hình trên iPhone lần đầu:**
   - Mở app → **nhấn giữ biểu tượng logo** ở màn hình Đăng nhập → nhập URL Ngrok (`https://<domain-ngrok>`) → **Lưu lại**.
   - Bấm **Tiếp tục với Google** → đăng nhập Gmail → app tự đóng Safari quay về Dashboard → đặt mật khẩu & bật **Face ID**.

---

### 5.7. Bước 6 — Nạp Firmware cho Phần cứng IoT (ESP8266 & ESP32-CAM)

1. Mở thư mục `firmware_esp32` (cho mạch chính **NodeMCU v2 ESP8266**) và `firmware_esp32_cam` (cho **AI Thinker ESP32-CAM**) bằng VS Code cài extension **PlatformIO IDE**.
2. Kiểm tra địa chỉ MQTT Broker (`broker.hivemq.com`, cổng `1883`) trong `src/main.cpp`.
3. Cắm mạch qua USB → bấm **PlatformIO: Upload** (tốc độ nạp `115200` cho ESP8266, `921600` cho ESP32-CAM).
4. Khi cấp nguồn lần đầu, mạch phát Wi-Fi cấu hình qua `WiFiManager` → kết nối điện thoại vào AP của mạch để nhập Wi-Fi gia đình → mạch tự kết nối MQTT và đồng bộ dữ liệu lên hệ thống.

---

## CHƯƠNG 6: KIỂM THỬ, ĐÁNH GIÁ KẾT QUẢ VÀ HƯỚNG PHÁT TRIỂN

### 6.1. Bảng kết quả kiểm thử thực tế

| STT | Kịch bản kiểm thử | Kết quả đạt được | Thời gian phản hồi đo được |
| :---: | :--- | :--- | :---: |
| 1 | Đăng nhập Google trên iPhone + tự quay lại app | `SFSafariViewController` tự trượt đóng ngay khi xác thực xong, vào thẳng Dashboard | ~1–2 giây sau khi chọn Gmail |
| 2 | Lưu nhớ Gmail + đặt mật khẩu + mở khóa Face ID | Tự lưu `SavedAccount`, mở khóa nhanh bằng Face ID thật trên iPhone và mô phỏng trên Linux | < 1 giây |
| 3 | Điều khiển bật/tắt đèn qua App & đồng bộ nút cứng | Cập nhật Optimistic UI, truyền MQTT QoS 1 và broadcast WebSocket đồng bộ đa thiết bị | ~120–250 ms |
| 4 | Gọi rảnh tay `"Hey Nova bật đèn phòng khách"` | Bắt câu trọn vẹn (debounce 850ms), bật đúng `led_1`, đọc phản hồi bằng Hoài My Neural | LLM ~1.5–2.4s |
| 5 | Hỏi ngày giờ, thời tiết ngoài trời & tán gẫu nhiều lượt | Trả lời đúng giờ VN (`UTC+7`), nhiệt độ Open-Meteo thực tế, nhớ tên/sở thích qua nhiều lượt, không bật nhầm thiết bị | LLM ~1.0–2.6s |
| 6 | Lập lịch tự động hóa theo khung giờ & thứ trong tuần | Scheduler kích hoạt đúng phút, cập nhật trạng thái thiết bị realtime lên app | Đúng phút `HH:MM` |
| 7 | Tải GPU & hiệu năng ứng dụng | `qwen2.5:3b` chạy 100% GPU GTX 1650 (~2.1/4GB VRAM), UI Liquid Glass cuộn mượt nhờ `RepaintBoundary` | Ổn định liên tục |

### 6.2. Hạn chế hiện tại và Hướng phát triển tương lai
- **Hạn chế:**
  - Chức năng chia sẻ thiết bị (`ShareDeviceScreen`) và biểu đồ thống kê điện năng (`_AnalyticsTab`) hiện đang dùng dữ liệu minh họa ở tầng giao diện, cần bổ sung bảng phân quyền thiết bị & cảm biến dòng điện PZEM-004T để đo công suất thực tế.
  - Các API điều khiển thiết bị/lịch trình nên gắn middleware kiểm tra JWT `Authorization: Bearer <token>` ở mọi endpoint để tăng cường bảo mật ở môi trường triển khai thương mại.
- **Hướng phát triển:**
  - Triển khai nhận diện khuôn mặt AI trên luồng video ESP32-CAM (phân biệt người nhà và người lạ).
  - Tích hợp mô hình nhận diện từ khóa đánh thức chạy trực tiếp trên thiết bị (on-device Porcupine / Sherpa-ONNX) để lắng nghe `"Hey Nova"` tiết kiệm pin hơn cả khi tắt màn hình.
  - Đóng gói Backend + MongoDB + Ollama bằng `Docker Compose` để triển khai chỉ với một câu lệnh.

---

### Phụ lục: Checklist nhanh khi Demo bảo vệ Đồ án trước Hội đồng
1. Kiểm tra 4 dịch vụ nền đã chạy trên máy tính: `mongod` (`27017`), `ollama serve` (`11434`, đã warm-up `qwen2.5:3b`), `uvicorn` (`8000`), `ngrok http 8000`.
2. Trên iPhone: Mở app → trình diễn **Face ID mở khóa nhanh** (và/hoặc luồng **Google Login tự quay về app**).
3. Trình diễn điều khiển chạm trên giao diện **Liquid Glass** (đồng bộ đèn thật & nút bấm vật lý ESP8266).
4. Trình diễn gọi rảnh tay **`"Hey Nova"`**:
   - Câu 1: *"Hey Nova hôm nay thứ mấy, thời tiết ngoài trời thế nào?"*
   - Câu 2 (hội thoại nối tiếp): *"Bật đèn phòng khách giúp mình đi"*
   - Câu 3 (tán gẫu): *"Hôm nay mình đi bảo vệ đồ án hơi hồi hộp"* → thể hiện khả năng đối đáp tự nhiên, giọng Hoài My Neural và nhớ ngữ cảnh.
5. Trình diễn tab **Lịch trình**, **Thống kê**, **ESP32-CAM Live** và **Cài đặt đổi tên AI / đổi giọng nói**.
