/*
 * ============================================================================
 *  NexHome SmartHome Firmware v3.0 - ESP32-S3 N8R2 (8MB Flash / 2MB PSRAM)
 * ============================================================================
 *  Tính năng tích hợp trên 1 bo mạch ESP32-S3 N8R2:
 *   - Cảm biến nhiệt độ / độ ẩm DHT11 (smarthome/sensors/dht11/data)
 *   - Cảm biến chuyển động PIR (smarthome/sensors/pir/data)
 *   - Điều khiển chân GPIO động từ App/AI (smarthome/esp/gpio/control)
 *   - 2 Nút bấm vật lý đồng bộ 2 chiều (chống dội non-blocking)
 *   - Phát hồng ngoại IR điều khiển điều hòa (smarthome/esp/ir/control)
 *   - WiFiManager Captive Portal + nạp không dây ArduinoOTA
 *
 *  Camera sơ cua:
 *   - Giữ riêng ở thư mục `firmware_esp32_cam` (AI-Thinker ESP32-CAM)
 *     phát MJPEG Stream port 81 + Flash LED qua MQTT.
 *
 *  Chân GPIO hiện tại là PIN DEMO -> chỉnh tập trung tại `include/pins_config.h`
 * ============================================================================
 */

#include <Arduino.h>
#include <ArduinoJson.h>
#include <ArduinoOTA.h>
#include <PubSubClient.h>
#include <WiFi.h>
#include <WiFiManager.h>

#include "pins_config.h"

#if ENABLE_DHT11
#include <DHT.h>
DHT dht(DHT_PIN, DHT_TYPE);
#endif

#if ENABLE_IR_BLASTER
#include <IRac.h>
#include <IRremoteESP8266.h>
#include <IRutils.h>
IRac ac(IR_LED_PIN);
#endif

// ==================== CẤU HÌNH MQTT ====================
const char *mqtt_server = "broker.hivemq.com";
const int mqtt_port = 1883;

const char *topic_gpio_control = "smarthome/esp/gpio/control";
const char *topic_ir_control = "smarthome/esp/ir/control";
const char *topic_status = "smarthome/devices/" NODE_DEVICE_ID "/status";
const char *topic_dht_data = "smarthome/sensors/dht11/data";
const char *topic_pir_data = "smarthome/sensors/pir/data";

// Fallback topics cho AI Security & AI Auto Cooling
const char *topic_ai_security_light = "smarthome/devices/den_phong_khach/control";
const char *topic_ai_cooling_fan = "smarthome/devices/fan_1/control";

// ==================== TRẠNG THÁI HỆ THỐNG ====================
WiFiClient espClient;
PubSubClient client(espClient);

bool relay1State = false;
bool relay2State = false;
bool lastPirState = false;

// Chống dội nút bấm (non-blocking debounce)
constexpr unsigned long DEBOUNCE_MS = 50;
bool btn1LastReading = HIGH;
bool btn2LastReading = HIGH;
bool btn1StableState = HIGH;
bool btn2StableState = HIGH;
unsigned long btn1LastChange = 0;
unsigned long btn2LastChange = 0;

unsigned long lastSensorTime = 0;
unsigned long lastMqttRetry = 0;
unsigned long lastWifiCheck = 0;

// ==================== HỖ TRỢ RELAY & PUBLISH ====================
void publishRelayStatus() {
  if (!client.connected()) return;
  StaticJsonDocument<128> doc;
  doc["relay1"] = relay1State;
  doc["relay2"] = relay2State;
  doc["board"] = "esp32-s3-n8r2";

  char buffer[128];
  serializeJson(doc, buffer);
  client.publish(topic_status, buffer);
}

void setRelay1(bool on, bool publishAck = true) {
  relay1State = on;
  digitalWrite(RELAY1_PIN, relayLogicLevel(on));
  if (publishAck) publishRelayStatus();
}

void setRelay2(bool on, bool publishAck = true) {
  relay2State = on;
  digitalWrite(RELAY2_PIN, relayLogicLevel(on));
  if (publishAck) publishRelayStatus();
}

#if ENABLE_IR_BLASTER
// ==================== XỬ LÝ IR BLASTER (ĐIỀU HÒA) ====================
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
  if (strlen(nodeId) > 0 && String(nodeId) != String(IR_NODE_ID_DEFAULT)) {
    return; // Lệnh dành cho node IR phòng khác
  }

  String protocol = doc["protocol"] | "DAIKIN";
  bool power = doc["power"] | false;
  int temp = doc["temp"] | 25;
  String mode = doc["mode"] | "cool";
  String fan = doc["fan"] | "auto";
  bool swing = doc["swing"] | false;

  ac.next.protocol = parseIrProtocol(protocol);
  ac.next.model = 1;
  ac.next.power = power;
  ac.next.degrees = constrain(temp, 16, 30);
  ac.next.celsius = true;
  ac.next.mode = parseIrMode(mode);
  ac.next.fanspeed = parseIrFan(fan);
  ac.next.swingv = swing ? stdAc::swingv_t::kAuto : stdAc::swingv_t::kOff;
  ac.next.swingh = stdAc::swingh_t::kOff;

  bool sent = ac.sendAc();
  Serial.printf(
      "📡 IR Blast [%s] Power=%s Temp=%dC Mode=%s Fan=%s Swing=%s -> %s\n",
      protocol.c_str(), power ? "ON" : "OFF", ac.next.degrees, mode.c_str(),
      fan.c_str(), swing ? "ON" : "OFF", sent ? "OK" : "UNSUPPORTED");
}
#endif

// ==================== WIFI MANAGER ====================
void setupWiFi() {
  Serial.println("\n--- WiFi Management (ESP32-S3 N8R2) ---");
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

  // 1) Điều khiển chân GPIO động từ Backend/App
  if (topicStr == topic_gpio_control) {
    StaticJsonDocument<256> doc;
    DeserializationError error = deserializeJson(doc, rawMsg);
    if (error) {
      Serial.printf("❌ JSON Parse failed: %s\n", error.c_str());
      return;
    }

    int pin = doc["pin"] | -1;
    String action = doc["action"] | "off";
    action.toLowerCase();
    bool state = (action == "on" || action == "1" || action == "true");

    if (!isSafeDynamicOutputPin(pin)) {
      Serial.printf("⚠️ Từ chối GPIO %d (chân không an toàn hoặc đã gán cảm biến trên ESP32-S3 N8R2)\n", pin);
      return;
    }

    pinMode(pin, OUTPUT);
    digitalWrite(pin, relayLogicLevel(state));

    // Đồng bộ lại trạng thái nội bộ cho nút bấm vật lý
    if (pin == RELAY1_PIN) relay1State = state;
    if (pin == RELAY2_PIN) relay2State = state;

    publishRelayStatus();
    Serial.printf("⚡ Dynamic GPIO %d -> %s (level=%s)\n",
                  pin, state ? "ON" : "OFF",
                  relayLogicLevel(state) == HIGH ? "HIGH" : "LOW");
    return;
  }

  // 2) Điều khiển điều hòa qua IR Blaster tích hợp
#if ENABLE_IR_BLASTER
  if (topicStr == topic_ir_control) {
    StaticJsonDocument<384> doc;
    DeserializationError error = deserializeJson(doc, rawMsg);
    if (error) {
      Serial.printf("❌ IR JSON Parse failed: %s\n", error.c_str());
      return;
    }
    handleIrCommand(doc);
    return;
  }
#endif

  // 3) Fallback topic cho AI Security (bật đèn) & AI Auto Cooling (bật quạt)
  if (topicStr == topic_ai_security_light) {
    bool on = (rawMsg.equalsIgnoreCase("ON") || rawMsg == "1");
    setRelay1(on);
    Serial.printf("🚨 AI Security -> Relay 1 (GPIO %d): %s\n", RELAY1_PIN, on ? "ON" : "OFF");
    return;
  }

  if (topicStr == topic_ai_cooling_fan) {
    bool on = (rawMsg.equalsIgnoreCase("ON") || rawMsg == "1");
    setRelay2(on);
    Serial.printf("🌀 AI Auto Cooling -> Relay 2 (GPIO %d): %s\n", RELAY2_PIN, on ? "ON" : "OFF");
    return;
  }
}

// ==================== MQTT RECONNECT (NON-BLOCKING) ====================
void attemptMqttReconnect() {
  if (client.connected() || WiFi.status() != WL_CONNECTED) return;

  unsigned long now = millis();
  if (now - lastMqttRetry < 5000) return;
  lastMqttRetry = now;

  String clientId = "NexHome-S3N8R2-" + String((uint32_t)ESP.getEfuseMac(), HEX);
  Serial.print("🔌 Connecting MQTT (" + clientId + ")... ");

  if (client.connect(clientId.c_str())) {
    Serial.println("CONNECTED!");
    client.subscribe(topic_gpio_control);
    client.subscribe(topic_ai_security_light);
    client.subscribe(topic_ai_cooling_fan);
#if ENABLE_IR_BLASTER
    client.subscribe(topic_ir_control);
#endif
    Serial.println("📡 Subscribed: GPIO, AI fallback"
#if ENABLE_IR_BLASTER
                   ", IR"
#endif
    );
    publishRelayStatus();
  } else {
    Serial.printf("failed (rc=%d), retry in 5s\n", client.state());
  }
}

// ==================== ĐỌC NÚT BẤM VẬT LÝ (NON-BLOCKING) ====================
void handlePhysicalButtons() {
  unsigned long now = millis();

  bool r1 = digitalRead(BTN1_PIN);
  if (r1 != btn1LastReading) {
    btn1LastChange = now;
    btn1LastReading = r1;
  }
  if ((now - btn1LastChange) > DEBOUNCE_MS && r1 != btn1StableState) {
    btn1StableState = r1;
    if (btn1StableState == LOW) {
      setRelay1(!relay1State);
      Serial.printf("🔘 Nút 1 (GPIO %d) -> Relay 1 (GPIO %d): %s\n",
                    BTN1_PIN, RELAY1_PIN, relay1State ? "ON" : "OFF");
    }
  }

  bool r2 = digitalRead(BTN2_PIN);
  if (r2 != btn2LastReading) {
    btn2LastChange = now;
    btn2LastReading = r2;
  }
  if ((now - btn2LastChange) > DEBOUNCE_MS && r2 != btn2StableState) {
    btn2StableState = r2;
    if (btn2StableState == LOW) {
      setRelay2(!relay2State);
      Serial.printf("🔘 Nút 2 (GPIO %d) -> Relay 2 (GPIO %d): %s\n",
                    BTN2_PIN, RELAY2_PIN, relay2State ? "ON" : "OFF");
    }
  }
}

// ==================== THÔNG TIN PHẦN CỨNG N8R2 ====================
void printBoardInfo() {
  Serial.println("================================================");
  Serial.printf("  Chip Model : %s (Rev %d)\n", ESP.getChipModel(), ESP.getChipRevision());
  Serial.printf("  CPU Cores  : %d @ %u MHz\n", ESP.getChipCores(), ESP.getCpuFreqMHz());
  Serial.printf("  Flash Size : %u MB\n", ESP.getFlashChipSize() / (1024 * 1024));
  if (psramFound()) {
    Serial.printf("  PSRAM Size : %u KB (Free: %u KB)\n",
                  ESP.getPsramSize() / 1024, ESP.getFreePsram() / 1024);
  } else {
    Serial.println("  PSRAM      : Không phát hiện (kiểm tra board_build.arduino.memory_type=qio_qspi)");
  }
  Serial.println("  --- DEMO PINOUT (pins_config.h) ---");
  Serial.printf("  DHT11=GPIO%d | PIR=GPIO%d | IR=GPIO%d\n", DHT_PIN, PIR_PIN, IR_LED_PIN);
  Serial.printf("  BTN1=GPIO%d  | BTN2=GPIO%d | RELAY1=GPIO%d | RELAY2=GPIO%d\n",
                BTN1_PIN, BTN2_PIN, RELAY1_PIN, RELAY2_PIN);
  Serial.println("================================================");
}

// ==================== SETUP ====================
void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n🚀 NexHome SmartHome Firmware v3.0 (ESP32-S3 N8R2) Starting...");
  printBoardInfo();

  // Khởi tạo chân GPIO (Demo Pinout)
  pinMode(PIR_PIN, INPUT);
  pinMode(BTN1_PIN, INPUT_PULLUP);
  pinMode(BTN2_PIN, INPUT_PULLUP);
  pinMode(RELAY1_PIN, OUTPUT);
  pinMode(RELAY2_PIN, OUTPUT);
  digitalWrite(RELAY1_PIN, relayLogicLevel(false));
  digitalWrite(RELAY2_PIN, relayLogicLevel(false));

#if ENABLE_DHT11
  dht.begin();
#endif

  // Kết nối WiFi & cấu hình MQTT
  setupWiFi();

  client.setServer(mqtt_server, mqtt_port);
  client.setBufferSize(512);
  client.setCallback(mqttCallback);

  // Nạp không dây OTA
  ArduinoOTA.setHostname(OTA_HOSTNAME);
  ArduinoOTA.begin();

  attemptMqttReconnect();
  Serial.println("✅ ESP32-S3 N8R2 Ready! (ESP32-CAM backup chạy riêng ở firmware_esp32_cam)");
}

// ==================== LOOP ====================
void loop() {
  ArduinoOTA.handle();

  // Kiểm tra kết nối WiFi định kỳ (không block nút bấm)
  unsigned long now = millis();
  if (WiFi.status() != WL_CONNECTED && (now - lastWifiCheck > 15000)) {
    lastWifiCheck = now;
    Serial.println("⚠️ Mất WiFi, đang thử kết nối lại...");
    WiFi.reconnect();
  }

  // Duy trì MQTT
  if (!client.connected()) {
    attemptMqttReconnect();
  } else {
    client.loop();
  }

  // 1) Đọc nút bấm vật lý (ưu tiên phản hồi tức thì)
  handlePhysicalButtons();

  // 2) Đọc cảm biến chuyển động PIR
#if ENABLE_PIR
  bool pirState = (digitalRead(PIR_PIN) == HIGH);
  if (pirState != lastPirState) {
    lastPirState = pirState;
    if (pirState && client.connected()) {
      Serial.println("🏃 Phát hiện chuyển động (PIR Triggered)!");
      client.publish(topic_pir_data, "{\"motion\": true}");
    }
  }
#else
  bool pirState = false;
#endif

  // 3) Đọc cảm biến DHT11 mỗi 10 giây
#if ENABLE_DHT11
  if (now - lastSensorTime > 10000) {
    lastSensorTime = now;
    float h = dht.readHumidity();
    float t = dht.readTemperature();

    if (!isnan(h) && !isnan(t) && client.connected()) {
      StaticJsonDocument<160> doc;
      doc["temperature"] = roundf(t * 10.0f) / 10.0f;
      doc["humidity"] = roundf(h * 10.0f) / 10.0f;
      doc["motion"] = pirState;

      char buffer[160];
      serializeJson(doc, buffer);
      client.publish(topic_dht_data, buffer);
      Serial.println("📤 Published Sensor Data: " + String(buffer));
    }
  }
#endif
}
