/*
 * ============================================================================
 *  NexHome SmartHome Firmware v4.0 — BO MẠCH CHÍNH THỨC LINHV3
 *  Vi điều khiển: ESP32-S3-DevKitC-1-N8R2 (8MB Flash / 2MB QSPI PSRAM)
 * ============================================================================
 *  Chức năng theo đúng sơ đồ nguyên lý LINHV3:
 *   1. Điều khiển 3 kênh Relay cách ly quang Active-LOW (GPIO 12, 8, 7)
 *      - Khởi động an toàn (xuất HIGH trước pinMode tránh giật relay lúc boot)
 *      - Nhận lệnh Dynamic GPIO (smarthome/esp/gpio/control) + AI fallback
 *   2. 3 nút nhấn cơ tại chỗ S2, S3, S4 (GPIO 15, 6, 4) chống dội non-blocking
 *   3. Đối chứng khép vòng trạng thái tải AC 220V thực (AC_SENSE_1..3: GPIO 11, 17, 5)
 *      - Chờ ổn định mạch lọc RC (450ms) sau khi đóng/ngắt rồi kiểm tra đối chiếu
 *      - Phát hiện lỗi kẹt relay / cháy cuộn / mất nguồn AC -> cảnh báo MQTT tức thì
 *   4. Đo điện năng tổng PZEM-004T-100A-V3 (UART1 GPIO 13/14 qua BSS138, 9600-8N1)
 *      - Gửi V, A, W, kWh, Hz, PF mỗi 2s lên smarthome/sensors/pzem/data
 *      - Bảo vệ quá công suất tổng (> 800W tự cắt 3 kênh & gửi cảnh báo)
 *   5. Cảm biến môi trường J6 (Auto-detect I2C AHT20 0x38 -> SHT31 0x44 -> DHT22 GPIO10)
 *      - Gửi nhiệt độ & độ ẩm lên smarthome/sensors/dht11/data
 *   6. Cảm biến chuyển động PIR J7 (GPIO 18) -> smarthome/sensors/pir/data
 *   7. WiFiManager Captive Portal + ArduinoOTA không dây
 *
 *  Lưu ý an toàn nạp code: Ngắt hoàn toàn 220VAC khỏi domino J1 trước khi cắm USB!
 *  Camera sơ cua: Chạy độc lập ở thư mục `firmware_esp32_cam` (AI-Thinker ESP32-CAM).
 * ============================================================================
 */

#include <Arduino.h>
#include <ArduinoJson.h>
#include <ArduinoOTA.h>
#include <PubSubClient.h>
#include <WiFi.h>
#include <WiFiManager.h>
#include <Wire.h>

#include "pins_config.h"

#if ENABLE_PZEM
#include <PZEM004Tv30.h>
PZEM004Tv30 *pzem = nullptr;
bool pzemPinsSwapped = false;
uint8_t pzemFailCount = 0;

void initPzemUart(bool swapped) {
  pzemPinsSwapped = swapped;
  int rxPin = swapped ? PIN_PZEM_TX : PIN_PZEM_RX;
  int txPin = swapped ? PIN_PZEM_RX : PIN_PZEM_TX;
  if (pzem != nullptr) {
    delete pzem;
    pzem = nullptr;
  }
  Serial1.end();
  delay(20);
  Serial1.begin(PZEM_BAUD, SERIAL_8N1, rxPin, txPin);
  pzem = new PZEM004Tv30(Serial1, rxPin, txPin);
  Serial.printf("🔌 PZEM UART1 init: RX=GPIO%d | TX=GPIO%d (%s)\n",
                rxPin, txPin, swapped ? "AUTO-SWAPPED" : "DEFAULT");
}
#endif

#if ENABLE_ENV_SENSOR
#include <Adafruit_AHTX0.h>
#include <Adafruit_SHT31.h>
#include <DHT.h>

enum class EnvSensorType : uint8_t { NONE = 0, AHT20, SHT31, DHT22_FALLBACK };
EnvSensorType activeEnvSensor = EnvSensorType::NONE;
Adafruit_AHTX0 aht20;
Adafruit_SHT31 sht31 = Adafruit_SHT31();
DHT dhtFallback(PIN_ENV_SDA, DHT22);
#endif

#if ENABLE_IR_BLASTER
#include <IRac.h>
#include <IRremoteESP8266.h>
#include <IRutils.h>
IRac ac(PIN_IR_LED);
#endif

// ==================== CẤU HÌNH MQTT TOPICS ====================
const char *mqtt_server = "broker.hivemq.com";
const int mqtt_port = 1883;

const char *topic_gpio_control      = "smarthome/esp/gpio/control";
const char *topic_ir_control        = "smarthome/esp/ir/control";
const char *topic_relay_test        = "smarthome/esp/test";
const char *topic_device_status     = "smarthome/devices/" NODE_DEVICE_ID "/status";
const char *topic_env_data          = "smarthome/sensors/dht11/data"; // Giữ tương thích Backend/App
const char *topic_pir_data          = "smarthome/sensors/pir/data";
const char *topic_pzem_data         = "smarthome/sensors/pzem/data";
const char *topic_hw_alert          = "smarthome/alerts/hardware";

// Fallback topics cho AI Security (Kênh 1) & AI Auto Cooling (Kênh 2)
const char *topic_ai_security_light = "smarthome/devices/den_phong_khach/control";
const char *topic_ai_cooling_fan    = "smarthome/devices/fan_1/control";

// ==================== MẢNG QUẢN LÝ 3 KÊNH RELAY / BUTTON / AC_SENSE ====================
constexpr int NUM_CHANNELS = 3;
const int RELAY_PINS[NUM_CHANNELS]    = {PIN_RELAY_1, PIN_RELAY_2, PIN_RELAY_3};
const int BTN_PINS[NUM_CHANNELS]      = {PIN_BTN_1, PIN_BTN_2, PIN_BTN_3};
const int AC_SENSE_PINS[NUM_CHANNELS] = {PIN_AC_SENSE_1, PIN_AC_SENSE_2, PIN_AC_SENSE_3};

struct ChannelState {
  bool commandedOn = false;       // Trạng thái lệnh điều khiển (logic ON/OFF)
  bool acPresent = false;         // Trạng thái điện áp AC thực đọc từ 817C
  bool faultActive = false;       // Cờ lỗi đối chứng (lệnh != thực tế)
  bool pendingVerify = false;     // Đang chờ bộ lọc RC 450ms ổn định sau chuyển mạch
  unsigned long lastSwitchMs = 0; // Thời điểm đóng/ngắt gần nhất

  // Non-blocking debounce cho nút nhấn
  bool btnLastReading = HIGH;
  bool btnStableState = HIGH;
  unsigned long btnLastChangeMs = 0;
};

ChannelState channels[NUM_CHANNELS];

// ==================== TRẠNG THÁI CHUNG ====================
WiFiClient espClient;
PubSubClient client(espClient);

bool lastPirState = false;
unsigned long lastEnvTime = 0;
unsigned long lastPzemTime = 0;
unsigned long lastAcSensePoll = 0;
unsigned long lastMqttRetry = 0;
unsigned long lastWifiCheck = 0;
unsigned long lastOverloadAlert = 0;

// ==================== CHẾ ĐỘ TEST RELAY ẨN (ĐUỔI NHAU / NHÁY CHẬP / SÓNG) ====================
void publishChannelStatus();
void setRelayChannel(int idx, bool on, bool publishAck = true);

enum class RelayTestMode : uint8_t { OFF = 0, CHASE, STROBE, WAVE, RANDOM, COMBO };
RelayTestMode relayTestMode = RelayTestMode::OFF;
unsigned long testLastStepMs = 0;
unsigned long testEndMs = 0;
unsigned long testStepIntervalMs = 130;
uint16_t testStepIndex = 0;

void applyTestMask(uint8_t mask) {
  for (int i = 0; i < NUM_CHANNELS; i++) {
    bool on = ((mask >> i) & 0x01) != 0;
    channels[i].commandedOn = on;
    digitalWrite(RELAY_PINS[i], relayLogicLevel(on));
    channels[i].lastSwitchMs = millis();
    channels[i].pendingVerify = true;
  }
}

void stopRelayTestMode() {
  if (relayTestMode == RelayTestMode::OFF) return;
  relayTestMode = RelayTestMode::OFF;
  for (int i = 0; i < NUM_CHANNELS; i++) {
    setRelayChannel(i, false, false);
  }
  publishChannelStatus();
  Serial.println("🛑 Đã dừng chế độ Test Relay -> Tắt an toàn cả 3 kênh.");
}

void startRelayTestMode(const String &modeStr, unsigned long speedMs, unsigned long durationS) {
  String m = modeStr;
  m.toLowerCase();
  if (m == "stop" || m == "off") {
    stopRelayTestMode();
    return;
  }
  if (m == "chase") relayTestMode = RelayTestMode::CHASE;
  else if (m == "strobe") relayTestMode = RelayTestMode::STROBE;
  else if (m == "wave") relayTestMode = RelayTestMode::WAVE;
  else if (m == "random") relayTestMode = RelayTestMode::RANDOM;
  else relayTestMode = RelayTestMode::COMBO;

  testStepIntervalMs = constrain(speedMs, 70UL, 600UL);
  unsigned long durMs = constrain(durationS, 3UL, 60UL) * 1000UL;
  testEndMs = millis() + durMs;
  testLastStepMs = 0;
  testStepIndex = 0;
  Serial.printf("🎉 BẮT ĐẦU TEST RELAY: mode=%s | speed=%lums | duration=%lus\n",
                m.c_str(), testStepIntervalMs, durationS);
}

void handleRelayTestShow() {
  if (relayTestMode == RelayTestMode::OFF) return;
  unsigned long now = millis();
  if (now >= testEndMs) {
    stopRelayTestMode();
    return;
  }
  if (now - testLastStepMs < testStepIntervalMs) return;
  testLastStepMs = now;

  // Các chuỗi bit 3 kênh (bit0=K1, bit1=K2, bit2=K3)
  static const uint8_t CHASE_SEQ[]  = {0b001, 0b010, 0b100, 0b010};
  static const uint8_t STROBE_SEQ[] = {0b111, 0b000, 0b101, 0b010, 0b111, 0b000};
  static const uint8_t WAVE_SEQ[]   = {0b001, 0b011, 0b111, 0b110, 0b100, 0b000};

  RelayTestMode active = relayTestMode;
  if (relayTestMode == RelayTestMode::COMBO) {
    uint8_t phase = (testStepIndex / 12) % 4;
    if (phase == 0) active = RelayTestMode::CHASE;
    else if (phase == 1) active = RelayTestMode::WAVE;
    else if (phase == 2) active = RelayTestMode::STROBE;
    else active = RelayTestMode::RANDOM;
  }

  uint8_t mask = 0;
  switch (active) {
    case RelayTestMode::CHASE:
      mask = CHASE_SEQ[testStepIndex % sizeof(CHASE_SEQ)];
      break;
    case RelayTestMode::STROBE:
      mask = STROBE_SEQ[testStepIndex % sizeof(STROBE_SEQ)];
      break;
    case RelayTestMode::WAVE:
      mask = WAVE_SEQ[testStepIndex % sizeof(WAVE_SEQ)];
      break;
    case RelayTestMode::RANDOM:
      mask = (uint8_t)(random(1, 8));
      if (testStepIndex % 3 == 0) mask = (uint8_t)(random(0, 8));
      break;
    default:
      mask = 0;
      break;
  }

  applyTestMask(mask);
  testStepIndex++;
}

// ==================== HỖ TRỢ ĐỌC / XUẤT & PUBLISH ====================
int relayIndexByPin(int pin) {
  for (int i = 0; i < NUM_CHANNELS; i++) {
    if (RELAY_PINS[i] == pin) return i;
  }
  return -1;
}

bool readAcSense(int idx) {
  return digitalRead(AC_SENSE_PINS[idx]) == AC_PRESENT;
}

void publishHardwareAlert(const char *alertCode, int channelNum, const String &message) {
  if (!client.connected()) return;
  StaticJsonDocument<256> doc;
  doc["node_id"] = NODE_DEVICE_ID;
  doc["code"] = alertCode;
  doc["channel"] = channelNum;
  doc["message"] = message;
  doc["uptime_s"] = millis() / 1000;

  char buf[256];
  serializeJson(doc, buf);
  client.publish(topic_hw_alert, buf);
  Serial.printf("🚨 [HW ALERT] %s\n", buf);
}

void publishChannelStatus() {
  if (!client.connected()) return;
  StaticJsonDocument<320> doc;
  doc["board"] = "LINHV3-ESP32S3-N8R2";
  doc["relay1"] = channels[0].commandedOn;
  doc["relay2"] = channels[1].commandedOn;
  doc["relay3"] = channels[2].commandedOn;
  doc["ac_sense1"] = channels[0].acPresent;
  doc["ac_sense2"] = channels[1].acPresent;
  doc["ac_sense3"] = channels[2].acPresent;
  doc["fault1"] = channels[0].faultActive;
  doc["fault2"] = channels[1].faultActive;
  doc["fault3"] = channels[2].faultActive;

  char buf[320];
  serializeJson(doc, buf);
  client.publish(topic_device_status, buf);
}

void setRelayChannel(int idx, bool on, bool publishAck) {
  if (idx < 0 || idx >= NUM_CHANNELS) return;
  channels[idx].commandedOn = on;
  digitalWrite(RELAY_PINS[idx], relayLogicLevel(on));
  channels[idx].lastSwitchMs = millis();
  channels[idx].pendingVerify = true;
  if (publishAck) {
    publishChannelStatus();
  }
}

void emergencyCutoffAll(const char *reason) {
  for (int i = 0; i < NUM_CHANNELS; i++) {
    setRelayChannel(i, false, false);
  }
  publishChannelStatus();
  publishHardwareAlert("overload_cutoff", 0, reason);
}

#if ENABLE_IR_BLASTER
// ==================== TÙY CHỌN IR BLASTER (CHÂN DỰ PHÒNG GPIO16) ====================
decode_type_t parseIrProtocol(const String &proto) {
  String p = proto;
  p.toUpperCase();
  if (p == "DAIKIN") return decode_type_t::DAIKIN;
  if (p == "PANASONIC") return decode_type_t::PANASONIC_AC;
  if (p == "LG") return decode_type_t::LG;
  if (p == "SAMSUNG") return decode_type_t::SAMSUNG_AC;
  if (p == "MITSUBISHI") return decode_type_t::MITSUBISHI_AC;
  if (p == "GREE") return decode_type_t::GREE;
  if (p == "CASPER" || p == "COOLIX") return decode_type_t::COOLIX;
  if (p == "TOSHIBA") return decode_type_t::TOSHIBA_AC;
  if (p == "SHARP") return decode_type_t::SHARP_AC;
  if (p == "NEC") return decode_type_t::NEC;
  return decode_type_t::DAIKIN;
}

stdAc::opmode_t parseIrMode(const String &mode) {
  if (mode == "dry") return stdAc::opmode_t::kDry;
  if (mode == "fan") return stdAc::opmode_t::kFan;
  if (mode == "heat") return stdAc::opmode_t::kHeat;
  if (mode == "auto") return stdAc::opmode_t::kAuto;
  return stdAc::opmode_t::kCool;
}

stdAc::fanspeed_t parseIrFan(const String &fan) {
  if (fan == "low") return stdAc::fanspeed_t::kLow;
  if (fan == "medium") return stdAc::fanspeed_t::kMedium;
  if (fan == "high") return stdAc::fanspeed_t::kHigh;
  return stdAc::fanspeed_t::kAuto;
}

void handleIrCommand(const JsonDocument &doc) {
  const char *nodeId = doc["node_id"] | "";
  if (strlen(nodeId) > 0 && String(nodeId) != String(IR_NODE_ID_DEFAULT)) return;

  String protocol = doc["protocol"] | "DAIKIN";
  ac.next.protocol = parseIrProtocol(protocol);
  ac.next.model = 1;
  ac.next.power = doc["power"] | false;
  ac.next.degrees = constrain((int)(doc["temp"] | 25), 16, 30);
  ac.next.celsius = true;
  ac.next.mode = parseIrMode(String(doc["mode"] | "cool"));
  ac.next.fanspeed = parseIrFan(String(doc["fan"] | "auto"));
  ac.next.swingv = (doc["swing"] | false) ? stdAc::swingv_t::kAuto : stdAc::swingv_t::kOff;
  ac.next.swingh = stdAc::swingh_t::kOff;
  ac.sendAc();
}
#endif

// ==================== WIFI MANAGER ====================
void setupWiFi() {
  Serial.println("\n--- WiFi Management (LINHV3 ESP32-S3 N8R2) ---");
  WiFi.mode(WIFI_STA);

  WiFiManager wifiManager;
  wifiManager.setConfigPortalTimeout(180);

  if (!wifiManager.autoConnect(WIFI_AP_NAME)) {
    Serial.println("❌ Không kết nối được WiFi! Khởi động lại...");
    delay(3000);
    ESP.restart();
  }

  WiFi.setSleep(false);
  Serial.println("✅ WiFi connected! IP: " + WiFi.localIP().toString());
}

// ==================== MQTT CALLBACK ====================
void mqttCallback(char *topic, byte *payload, unsigned int length) {
  String topicStr(topic);
  String rawMsg;
  rawMsg.reserve(length + 1);
  for (unsigned int i = 0; i < length; i++) {
    rawMsg += static_cast<char>(payload[i]);
  }
  Serial.printf("📩 MQTT [%s]: %s\n", topic, rawMsg.c_str());

  // 0) Lệnh Test Relay ẩn từ App: {"mode": "combo"|"chase"|"strobe"|"wave"|"random"|"stop", "speed_ms": 130, "duration_s": 15}
  if (topicStr == topic_relay_test) {
    StaticJsonDocument<256> doc;
    if (deserializeJson(doc, rawMsg)) {
      startRelayTestMode(rawMsg, 130, 15);
      return;
    }
    String mode = doc["mode"] | "combo";
    unsigned long speedMs = doc["speed_ms"] | 130;
    unsigned long durationS = doc["duration_s"] | 15;
    startRelayTestMode(mode, speedMs, durationS);
    return;
  }

  // 1) Lệnh Dynamic GPIO từ Backend/App: {"pin": 12, "action": "on"|"off"}
  if (topicStr == topic_gpio_control) {
    if (relayTestMode != RelayTestMode::OFF) {
      stopRelayTestMode();
    }
    StaticJsonDocument<256> doc;
    if (deserializeJson(doc, rawMsg)) {
      Serial.println("❌ JSON Parse failed!");
      return;
    }

    int pin = doc["pin"] | -1;
    String action = doc["action"] | "off";
    action.toLowerCase();
    bool state = (action == "on" || action == "1" || action == "true");

    if (!isSafeDynamicOutputPin(pin)) {
      Serial.printf("⚠️ Từ chối GPIO %d (chân cảm biến/nút/UART/không an toàn trên LINHV3)\n", pin);
      return;
    }

    int chIdx = relayIndexByPin(pin);
    if (chIdx >= 0) {
      setRelayChannel(chIdx, state, true);
      Serial.printf("⚡ LINHV3 Kênh %d (GPIO %d) -> %s (mức điện=%s)\n",
                    chIdx + 1, pin, state ? "ON" : "OFF",
                    relayLogicLevel(state) == LOW ? "LOW" : "HIGH");
    } else {
      // Chân dự phòng GPIO16 (Active-HIGH mặc định cho ngõ mở rộng)
      pinMode(pin, OUTPUT);
      digitalWrite(pin, state ? HIGH : LOW);
      Serial.printf("⚡ Spare GPIO %d -> %s\n", pin, state ? "HIGH" : "LOW");
    }
    return;
  }

#if ENABLE_IR_BLASTER
  if (topicStr == topic_ir_control) {
    StaticJsonDocument<384> doc;
    if (!deserializeJson(doc, rawMsg)) handleIrCommand(doc);
    return;
  }
#endif

  // 2) Fallback topics cho AI Security (Kênh 1) & AI Auto Cooling (Kênh 2)
  if (topicStr == topic_ai_security_light) {
    bool on = (rawMsg.equalsIgnoreCase("ON") || rawMsg == "1");
    setRelayChannel(0, on, true);
    Serial.printf("🚨 AI Security -> Kênh 1 (GPIO %d): %s\n", PIN_RELAY_1, on ? "ON" : "OFF");
    return;
  }

  if (topicStr == topic_ai_cooling_fan) {
    bool on = (rawMsg.equalsIgnoreCase("ON") || rawMsg == "1");
    setRelayChannel(1, on, true);
    Serial.printf("🌀 AI Auto Cooling -> Kênh 2 (GPIO %d): %s\n", PIN_RELAY_2, on ? "ON" : "OFF");
    return;
  }
}

// ==================== MQTT RECONNECT (NON-BLOCKING) ====================
void attemptMqttReconnect() {
  if (client.connected() || WiFi.status() != WL_CONNECTED) return;

  unsigned long now = millis();
  if (now - lastMqttRetry < 5000) return;
  lastMqttRetry = now;

  String clientId = "NexHome-LINHV3-" + String((uint32_t)ESP.getEfuseMac(), HEX);
  Serial.print("🔌 Connecting MQTT (" + clientId + ")... ");

  if (client.connect(clientId.c_str())) {
    Serial.println("CONNECTED!");
    client.subscribe(topic_gpio_control);
    client.subscribe(topic_relay_test);
    client.subscribe(topic_ai_security_light);
    client.subscribe(topic_ai_cooling_fan);
#if ENABLE_IR_BLASTER
    client.subscribe(topic_ir_control);
#endif
    publishChannelStatus();
  } else {
    Serial.printf("failed (rc=%d), retry in 5s\n", client.state());
  }
}

// ==================== 1. ĐỌC 3 NÚT NHẤN CƠ S2, S3, S4 (NON-BLOCKING) ====================
void handlePhysicalButtons() {
  unsigned long now = millis();
  for (int i = 0; i < NUM_CHANNELS; i++) {
    bool reading = digitalRead(BTN_PINS[i]);
    if (reading != channels[i].btnLastReading) {
      channels[i].btnLastChangeMs = now;
      channels[i].btnLastReading = reading;
    }
    if ((now - channels[i].btnLastChangeMs) > BTN_DEBOUNCE_MS &&
        reading != channels[i].btnStableState) {
      channels[i].btnStableState = reading;
      if (channels[i].btnStableState == BTN_PRESSED) {
        if (relayTestMode != RelayTestMode::OFF) {
          stopRelayTestMode();
          continue;
        }
        bool nextState = !channels[i].commandedOn;
        setRelayChannel(i, nextState, true);
        Serial.printf("🔘 Nút S%d (GPIO %d) -> Kênh %d (GPIO %d): %s\n",
                      i + 2, BTN_PINS[i], i + 1, RELAY_PINS[i],
                      nextState ? "ON" : "OFF");
      }
    }
  }
}

// ==================== 2. ĐỐI CHỨNG KHÉP VÒNG AC_SENSE_1..3 ====================
void handleAcSenseVerification() {
#if ENABLE_AC_SENSE
  if (relayTestMode != RelayTestMode::OFF) return; // Tạm bỏ qua đối chứng khi đang chạy chế độ Test nháy nhanh
  unsigned long now = millis();
  if (now - lastAcSensePoll < 200) return;
  lastAcSensePoll = now;

  bool stateChanged = false;
  for (int i = 0; i < NUM_CHANNELS; i++) {
    // Chờ đủ 450ms sau khi đóng/ngắt để mạch lọc RC (τ=222ms) ổn định hoàn toàn
    if (channels[i].pendingVerify && (now - channels[i].lastSwitchMs < AC_SENSE_SETTLE_MS)) {
      continue;
    }
    channels[i].pendingVerify = false;

    bool actualAc = readAcSense(i);
    bool mismatch = (actualAc != channels[i].commandedOn);

    if (actualAc != channels[i].acPresent || mismatch != channels[i].faultActive) {
      channels[i].acPresent = actualAc;
      bool prevFault = channels[i].faultActive;
      channels[i].faultActive = mismatch;
      stateChanged = true;

      if (mismatch && !prevFault) {
        String msg = "Cảnh báo phần cứng Kênh " + String(i + 1) + ": Lệnh là " +
                     String(channels[i].commandedOn ? "BẬT" : "TẮT") +
                     " nhưng AC_SENSE đo thực tế là " +
                     String(actualAc ? "CÓ ĐIỆN 220V" : "KHÔNG CÓ ĐIỆN") +
                     " (kiểm tra tiếp điểm Relay/cầu chì F1)!";
        publishHardwareAlert("ac_sense_mismatch", i + 1, msg);
      }
    }
  }

  if (stateChanged) {
    publishChannelStatus();
  }
#endif
}

// ==================== 3. ĐỌC ĐIỆN NĂNG PZEM-004T-100A-V3 ====================
void handlePzemSensor() {
#if ENABLE_PZEM
  if (pzem == nullptr) return;
  unsigned long now = millis();
  if (now - lastPzemTime < PZEM_INTERVAL_MS) return;
  lastPzemTime = now;

  float voltage = pzem->voltage();
  if (isnan(voltage)) {
    pzemFailCount++;
    // Nếu đọc NaN 2 lần liên tiếp -> tự động đảo chân RX/TX (13/14 <-> 14/13) qua mạch dịch mức 2 chiều BSS138
    if (pzemFailCount >= 2) {
      pzemFailCount = 0;
      initPzemUart(!pzemPinsSwapped);
    }
    return;
  }
  pzemFailCount = 0;

  float current = pzem->current();
  float power   = pzem->power();
  float energy  = pzem->energy();
  float freq    = pzem->frequency();
  float pf      = pzem->pf();

  if (isnan(current)) current = 0.0f;
  if (isnan(power))   power = 0.0f;
  if (isnan(energy))  energy = 0.0f;
  if (isnan(freq))    freq = 50.0f;
  if (isnan(pf))      pf = 0.0f;

  // Bảo vệ quá công suất tổng (cầu chì F1 = 4A ~ 880W -> cắt mềm ở 800W)
#if ENABLE_OVERLOAD_CUTOFF
  if (power >= OVERLOAD_POWER_W && (now - lastOverloadAlert > 30000)) {
    lastOverloadAlert = now;
    String msg = "NGẮT KHẨN CẤP QUÁ TẢI! Công suất đo được " + String(power, 1) +
                 "W vượt ngưỡng an toàn " + String(OVERLOAD_POWER_W, 0) +
                 "W — Đã tự động ngắt cả 3 kênh Relay!";
    emergencyCutoffAll(msg.c_str());
  }
#endif

  if (client.connected()) {
    StaticJsonDocument<256> doc;
    doc["node_id"]   = NODE_DEVICE_ID;
    doc["voltage"]   = roundf(voltage * 10.0f) / 10.0f;
    doc["current"]   = roundf(current * 1000.0f) / 1000.0f;
    doc["power"]     = roundf(power * 10.0f) / 10.0f;
    doc["energy"]    = roundf(energy * 1000.0f) / 1000.0f;
    doc["frequency"] = roundf(freq * 10.0f) / 10.0f;
    doc["pf"]        = roundf(pf * 100.0f) / 100.0f;

    char buf[256];
    serializeJson(doc, buf);
    client.publish(topic_pzem_data, buf);
    Serial.printf("⚡ PZEM: %.1fV | %.2fA | %.1fW | %.3fkWh | %.1fHz | PF=%.2f\n",
                  voltage, current, power, energy, freq, pf);
  }
#endif
}

// ==================== 4. KHỞI TẠO & ĐỌC CẢM BIẾN MÔI TRƯỜNG J6 ====================
void initEnvSensor() {
#if ENABLE_ENV_SENSOR
  Wire.begin(PIN_ENV_SDA, PIN_ENV_SCL);
  Wire.setClock(100000);

  if (aht20.begin(&Wire)) {
    activeEnvSensor = EnvSensorType::AHT20;
    Serial.println("✅ Phát hiện cảm biến I2C AHT20 (0x38) tại J6!");
    return;
  }

  if (sht31.begin(0x44)) {
    activeEnvSensor = EnvSensorType::SHT31;
    Serial.println("✅ Phát hiện cảm biến I2C SHT31 (0x44) tại J6!");
    return;
  }

  // Fallback nếu cắm cảm biến 1-wire DHT22 vào chân GPIO10 (J6 pin 3)
  Wire.end();
  dhtFallback.begin();
  activeEnvSensor = EnvSensorType::DHT22_FALLBACK;
  Serial.println("ℹ️ Không thấy AHT20/SHT31 trên I2C -> chuyển chế độ dự phòng DHT22 (GPIO10)");
#endif
}

void handleEnvSensor() {
#if ENABLE_ENV_SENSOR
  unsigned long now = millis();
  if (now - lastEnvTime < ENV_INTERVAL_MS) return;
  lastEnvTime = now;

  float t = NAN;
  float h = NAN;
  const char *sensorLabel = "none";

  if (activeEnvSensor == EnvSensorType::AHT20) {
    sensors_event_t humidity, temp;
    if (aht20.getEvent(&humidity, &temp)) {
      t = temp.temperature;
      h = humidity.relative_humidity;
      sensorLabel = "aht20";
    }
  } else if (activeEnvSensor == EnvSensorType::SHT31) {
    t = sht31.readTemperature();
    h = sht31.readHumidity();
    sensorLabel = "sht31";
  } else if (activeEnvSensor == EnvSensorType::DHT22_FALLBACK) {
    t = dhtFallback.readTemperature();
    h = dhtFallback.readHumidity();
    sensorLabel = "dht22";
  }

  if (!isnan(t) && !isnan(h) && client.connected()) {
    StaticJsonDocument<192> doc;
    doc["temperature"] = roundf(t * 10.0f) / 10.0f;
    doc["humidity"] = roundf(h * 10.0f) / 10.0f;
    doc["motion"] = lastPirState;
    doc["sensor_type"] = sensorLabel;

    char buf[192];
    serializeJson(doc, buf);
    client.publish(topic_env_data, buf);
    Serial.printf("🌡️ Env [%s]: %.1f°C | %.1f%%\n", sensorLabel, t, h);
  }
#endif
}

// ==================== 5. ĐỌC CẢM BIẾN CHUYỂN ĐỘNG PIR J7 ====================
void handlePirSensor() {
#if ENABLE_PIR
  bool pirState = (digitalRead(PIN_PIR_IN) == HIGH);
  if (pirState != lastPirState) {
    lastPirState = pirState;
    if (pirState && client.connected()) {
      Serial.println("🏃 Phát hiện chuyển động (PIR J7 / GPIO18)!");
      client.publish(topic_pir_data, "{\"motion\": true}");
    }
  }
#endif
}

// ==================== IN THÔNG TIN BO MẠCH LINHV3 ====================
void printBoardInfo() {
  Serial.println("============================================================");
  Serial.println("  NexHome Firmware v4.0 — BO MẠCH CHÍNH THỨC LINHV3");
  Serial.printf("  MCU   : %s (Rev %d) | %d Cores @ %u MHz\n",
                ESP.getChipModel(), ESP.getChipRevision(),
                ESP.getChipCores(), ESP.getCpuFreqMHz());
  Serial.printf("  Flash : %u MB | PSRAM: %u KB\n",
                ESP.getFlashChipSize() / (1024 * 1024),
                psramFound() ? (ESP.getPsramSize() / 1024) : 0);
  Serial.printf("  Relay (Active-LOW): K1=GPIO%d | K2=GPIO%d | K3=GPIO%d\n",
                PIN_RELAY_1, PIN_RELAY_2, PIN_RELAY_3);
  Serial.printf("  AC_SENSE (LOW=AC) : S1=GPIO%d | S2=GPIO%d | S3=GPIO%d\n",
                PIN_AC_SENSE_1, PIN_AC_SENSE_2, PIN_AC_SENSE_3);
  Serial.printf("  Buttons (LOW=Nhấn): S2=GPIO%d | S3=GPIO%d | S4=GPIO%d\n",
                PIN_BTN_1, PIN_BTN_2, PIN_BTN_3);
  Serial.printf("  PZEM UART1 (9600) : RX=GPIO%d | TX=GPIO%d\n",
                PIN_PZEM_RX, PIN_PZEM_TX);
  Serial.printf("  Env J6 (I2C/DHT)  : SCL=GPIO%d | SDA=GPIO%d | PIR J7=GPIO%d\n",
                PIN_ENV_SCL, PIN_ENV_SDA, PIN_PIR_IN);
  Serial.println("============================================================");
}

// ==================== SETUP ====================
void setup() {
  // 1) KHỞI TẠO 3 CHÂN RELAY MỨC CAO (TẮT AN TOÀN) NGAY ĐẦU TIÊN TRÁNH GIẬT RELAY LÚC BOOT
  for (int i = 0; i < NUM_CHANNELS; i++) {
    digitalWrite(RELAY_PINS[i], RELAY_OFF);
    pinMode(RELAY_PINS[i], OUTPUT);
    digitalWrite(RELAY_PINS[i], RELAY_OFF); // Khẳng định lại sau pinMode cho Arduino-ESP32 v3.x
    channels[i].commandedOn = false;
    pinMode(AC_SENSE_PINS[i], INPUT);  // Đã có trở kéo lên ngoài R13/R23/R33 47kΩ -> 3.3V
    pinMode(BTN_PINS[i], INPUT);       // Đã có trở kéo lên ngoài R45/R46/R47 10kΩ -> 3.3V
    channels[i].acPresent = readAcSense(i);
  }
  pinMode(PIN_PIR_IN, INPUT_PULLDOWN);

  Serial.begin(115200);
  delay(250);
  printBoardInfo();

  // 2) Khởi tạo cảm biến môi trường J6 (AHT20 / SHT31 / DHT22)
  initEnvSensor();

  // 3) Khởi tạo UART1 cho PZEM-004T-100A-V3 (9600-8N1, hỗ trợ auto-swap RX/TX)
#if ENABLE_PZEM
  initPzemUart(false);
#endif

  // 4) Kết nối WiFi & MQTT
  setupWiFi();

  client.setServer(mqtt_server, mqtt_port);
  client.setBufferSize(512);
  client.setCallback(mqttCallback);

  // 5) Hỗ trợ nạp OTA không dây (không cần tháo mạch khỏi hộp 220V!)
  ArduinoOTA.setHostname(OTA_HOSTNAME);
  ArduinoOTA.begin();

  attemptMqttReconnect();
  Serial.println("🚀 LINHV3 Ready! (ESP32-CAM backup chạy độc lập ở firmware_esp32_cam)");
}

// ==================== LOOP ====================
void loop() {
  ArduinoOTA.handle();

  unsigned long now = millis();
  if (WiFi.status() != WL_CONNECTED && (now - lastWifiCheck > 15000)) {
    lastWifiCheck = now;
    Serial.println("⚠️ Mất WiFi, đang kết nối lại...");
    WiFi.reconnect();
  }

  if (!client.connected()) {
    attemptMqttReconnect();
  } else {
    client.loop();
  }

  // Ưu tiên 1: Nút nhấn cơ tại chỗ (phản hồi tức thì kể cả khi mất WiFi/MQTT)
  handlePhysicalButtons();

  // Chế độ Test Relay ẩn (nháy chập / đuổi nhau)
  handleRelayTestShow();

  // Ưu tiên 2: Đối chứng khép vòng tải AC thực (AC_SENSE_1..3)
  handleAcSenseVerification();

  // Ưu tiên 3: Cảm biến chuyển động PIR J7
  handlePirSensor();

  // Ưu tiên 4: Đo điện năng PZEM-004T + bảo vệ quá tải (mỗi 2s)
  handlePzemSensor();

  // Ưu tiên 5: Đọc nhiệt độ/độ ẩm J6 (mỗi 5s)
  handleEnvSensor();
}
