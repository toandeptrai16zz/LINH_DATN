#pragma once
#include <Arduino.h>

/*
 * ============================================================================
 *  NexHome - CẤU HÌNH CHÂN DEMO CHO ESP32-S3 N8R2 (8MB Flash / 2MB QSPI PSRAM)
 * ============================================================================
 *  HƯỚNG DẪN CHỈNH CHÂN KHI HOÀN THIỆN PHẦN CỨNG:
 *  - Chỉ cần sửa các số GPIO ngay tại file này (pins_config.h)
 *  - Và đồng bộ lại ESP32_PIN_MAP / ESP32_RELAY_PIN_MAP trong:
 *      server_backend/app/core/config.py
 *
 *  ⚠️ CÁC CHÂN TUYỆT ĐỐI TRÁNH TRÊN ESP32-S3 N8R2:
 *  - GPIO 0, 3, 45, 46 : Strapping pins (ảnh hưởng boot)
 *  - GPIO 19, 20       : USB D- / D+ (USB-CDC native)
 *  - GPIO 26..37       : Flash / PSRAM (N8R2 dùng QSPI 26..32; né luôn 33..37
 *                        để tương thích cả bản N16R8 nếu nâng cấp sau)
 *  - GPIO 43, 44       : UART0 TX / RX (Serial debug)
 *  - GPIO 48           : LED RGB WS2812 onboard trên nhiều mạch DevKitC-1
 * ============================================================================
 */

// ==================== BẬT / TẮT TÍNH NĂNG TRÊN NODE CHÍNH ====================
#define ENABLE_DHT11       1   // 1 = Đọc cảm biến nhiệt độ / độ ẩm DHT11
#define ENABLE_PIR         1   // 1 = Đọc cảm biến chuyển động PIR
#define ENABLE_IR_BLASTER  1   // 1 = Tích hợp phát hồng ngoại điều hòa ngay trên ESP32-S3

// 0 = Relay kích mức CAO (HIGH = Bật, vd qua transistor 2N2222)
// 1 = Relay kích mức THẤP (LOW = Bật, phổ biến trên module Relay Opto 5V/3.3V)
#define RELAY_ACTIVE_LOW   0

// ==================== CHÂN CẢM BIẾN & NÚT BẤM (DEMO) ====================
#define DHT_PIN            4   // GPIO 4  - Chân DATA cảm biến DHT11
#define DHT_TYPE           DHT11

#define PIR_PIN            5   // GPIO 5  - Chân OUT cảm biến chuyển động PIR
#define BTN1_PIN           6   // GPIO 6  - Nút nhấn vật lý 1 (nối GND, INPUT_PULLUP)
#define BTN2_PIN           7   // GPIO 7  - Nút nhấn vật lý 2 (nối GND, INPUT_PULLUP)

// ==================== CHÂN PHÁT HỒNG NGOẠI IR (DEMO) ====================
#define IR_LED_PIN         14  // GPIO 14 - LED phát IR 940nm (qua transistor 2N2222 / module KY-005)
#define IR_NODE_ID_DEFAULT "esp_ir_1"

// ==================== CHÂN RELAY MẶC ĐỊNH (DEMO) ====================
#define RELAY1_PIN         15  // GPIO 15 - Relay 1 (đồng bộ Nút nhấn 1 + Đèn chính)
#define RELAY2_PIN         16  // GPIO 16 - Relay 2 (đồng bộ Nút nhấn 2 + Quạt/Đèn 2)

// ==================== ĐỊNH DANH NODE & MQTT ====================
#define NODE_DEVICE_ID     "esp32s3_node1"
#define WIFI_AP_NAME       "NexHome-S3-Config"
#define OTA_HOSTNAME       "NexHome-ESP32S3-N8R2"

// ==================== HÀM TIỆN ÍCH AN TOÀN GPIO ====================
inline uint8_t relayLogicLevel(bool logicalOn) {
#if RELAY_ACTIVE_LOW
  return logicalOn ? LOW : HIGH;
#else
  return logicalOn ? HIGH : LOW;
#endif
}

/**
 * Kiểm tra xem chân GPIO nhận từ MQTT Dynamic Control có an toàn để xuất OUTPUT
 * trên ESP32-S3 N8R2 hay không (chặn chân Flash/PSRAM, USB, Strapping, UART, cảm biến).
 */
inline bool isSafeDynamicOutputPin(int pin) {
  switch (pin) {
    case 8:
    case 9:
    case 10:
    case 11:
    case 12:
    case 13:
    case 15: // RELAY1_PIN (demo)
    case 16: // RELAY2_PIN (demo)
    case 17:
    case 18:
    case 21:
    case 38:
    case 39:
    case 40:
    case 41:
    case 42:
      // Không cho phép ghi đè nếu người dùng đổi sang trùng chân input/IR
      if (pin == DHT_PIN || pin == PIR_PIN || pin == BTN1_PIN || pin == BTN2_PIN) {
        return false;
      }
#if ENABLE_IR_BLASTER
      if (pin == IR_LED_PIN) {
        return false;
      }
#endif
      return true;
    default:
      return false;
  }
}
