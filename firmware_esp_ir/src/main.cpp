#include <Arduino.h>
#include <ArduinoJson.h>
#include <IRac.h>
#include <IRremoteESP8266.h>
#include <IRutils.h>
#include <PubSubClient.h>
#include <WiFiManager.h>

#ifdef ESP8266
  #include <ESP8266WiFi.h>
  #define IR_LED_PIN D2  // GPIO4 (qua transistor NPN 2N2222 / module phát IR 940nm)
#elif defined(CONFIG_IDF_TARGET_ESP32S3)
  #include <WiFi.h>
  #define IR_LED_PIN 14  // GPIO14 (Demo pin trên ESP32-S3 N8R2, đồng bộ pins_config.h)
#else
  #include <WiFi.h>
  #define IR_LED_PIN 4   // GPIO4 trên ESP32 thường
#endif

// Định danh Node IR này (khớp với trường ir_node_id trong App)
const char *IR_NODE_ID = "esp_ir_1";

// --- MQTT ---
const char *mqtt_server = "broker.hivemq.com";
const int mqtt_port = 1883;
const char *topic_ir_control = "smarthome/esp/ir/control";

WiFiClient espClient;
PubSubClient client(espClient);
IRac ac(IR_LED_PIN);

decode_type_t parseProtocol(const String &proto) {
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

stdAc::opmode_t parseMode(const String &mode) {
  if (mode == "dry") return stdAc::opmode_t::kDry;
  if (mode == "fan") return stdAc::opmode_t::kFan;
  if (mode == "heat") return stdAc::opmode_t::kHeat;
  if (mode == "auto") return stdAc::opmode_t::kAuto;
  return stdAc::opmode_t::kCool;
}

stdAc::fanspeed_t parseFan(const String &fan) {
  if (fan == "low") return stdAc::fanspeed_t::kLow;
  if (fan == "medium") return stdAc::fanspeed_t::kMedium;
  if (fan == "high") return stdAc::fanspeed_t::kHigh;
  return stdAc::fanspeed_t::kAuto;
}

void callback(char *topic, byte *payload, unsigned int length) {
  if (String(topic) != topic_ir_control) return;

  StaticJsonDocument<384> doc;
  DeserializationError err = deserializeJson(doc, payload, length);
  if (err) {
    Serial.print("❌ JSON parse error: ");
    Serial.println(err.c_str());
    return;
  }

  // Lọc đúng Node IR nếu có nhiều phòng
  const char *nodeId = doc["node_id"] | "";
  if (strlen(nodeId) > 0 && String(nodeId) != String(IR_NODE_ID)) {
    return;
  }

  String protocol = doc["protocol"] | "DAIKIN";
  bool power = doc["power"] | false;
  int temp = doc["temp"] | 25;
  String mode = doc["mode"] | "cool";
  String fan = doc["fan"] | "auto";
  bool swing = doc["swing"] | false;

  ac.next.protocol = parseProtocol(protocol);
  ac.next.model = 1;
  ac.next.power = power;
  ac.next.degrees = constrain(temp, 16, 30);
  ac.next.celsius = true;
  ac.next.mode = parseMode(mode);
  ac.next.fanspeed = parseFan(fan);
  ac.next.swingv = swing ? stdAc::swingv_t::kAuto : stdAc::swingv_t::kOff;
  ac.next.swingh = stdAc::swingh_t::kOff;

  bool sent = ac.sendAc();
  Serial.printf(
      "📡 IR Blast [%s] Power=%s Temp=%dC Mode=%s Fan=%s Swing=%s -> %s\n",
      protocol.c_str(), power ? "ON" : "OFF", ac.next.degrees, mode.c_str(),
      fan.c_str(), swing ? "ON" : "OFF", sent ? "OK" : "UNSUPPORTED");
}

void setup_wifi() {
  WiFiManager wm;
  if (!wm.autoConnect("SmartHome-IR-Node")) {
    delay(3000);
    ESP.restart();
  }
  Serial.println("✅ WiFi Connected: " + WiFi.localIP().toString());
}

void reconnect() {
  while (!client.connected()) {
    String clientId = "SmartHome-IR-" + String(random(0xffff), HEX);
    if (client.connect(clientId.c_str())) {
      client.subscribe(topic_ir_control);
      Serial.println("✅ MQTT Connected & Subscribed: " + String(topic_ir_control));
    } else {
      delay(4000);
    }
  }
}

void setup() {
  Serial.begin(115200);
  randomSeed(micros());
  setup_wifi();
  client.setServer(mqtt_server, mqtt_port);
  client.setCallback(callback);
  Serial.println("🚀 SmartHome IR Blaster Node Ready!");
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) setup_wifi();
  if (!client.connected()) reconnect();
  client.loop();
}
