#pragma once
#include <Arduino.h>

/*
 * ============================================================================
 *  NexHome - CẤU HÌNH CHÂN CHÍNH THỨC BO MẠCH LINHV3 (ESP32-S3-DevKitC-1-N8R2)
 * ============================================================================
 *  Đối chiếu 100% tài liệu thiết kế phần cứng:
 *    doc/Bao_Cao_2/Bao_Cao_Thiet_Ke_Nguyen_Ly_Mach_LINHV3.docx
 *
 *  Kiến trúc phần cứng LINHV3:
 *   - MCU     : ESP32-S3-DevKitC-1-N8R2 (8MB Quad Flash / 2MB QSPI PSRAM)
 *   - Relay   : 3 kênh cách ly quang PC817 -> S8050 -> SRD-05VDC-SL-C (Active-LOW)
 *   - Sense   : 3 kênh dò tải AC 220V thực qua 817C + lọc RC 222ms (Active-LOW)
 *   - Buttons : 3 nút nhấn cơ S2, S3, S4 có trở kéo lên ngoài 10kΩ (Active-LOW)
 *   - Power   : PZEM-004T-100A-V3 (UART1 9600-8N1 qua mạch dịch mức BSS138 Q4/Q5)
 *   - Env J6  : I2C 3.3V AHT20 (0x38) / SHT31 (0x44) — dự phòng DHT22 trên GPIO10
 *   - PIR J7  : Cảm biến chuyển động hồng ngoại HC-SR501 (3.3V logic out)
 *   - Spare   : GPIO16 dự phòng (mở rộng Dynamic GPIO hoặc IR Blaster nếu gắn thêm)
 *   - Camera  : ESP32-CAM sơ cua chạy độc lập ở thư mục `firmware_esp32_cam`
 * ============================================================================
 */

// ==================== BẬT / TẮT KHỐI CHỨC NĂNG ====================
#define ENABLE_AC_SENSE          1   // 1 = Đối chứng trạng thái tải thực AC_SENSE_1..3
#define ENABLE_PZEM              1   // 1 = Đọc đo lường điện năng PZEM-004T-100A-V3 (UART1)
#define ENABLE_ENV_SENSOR        1   // 1 = Đọc nhiệt độ/độ ẩm J6 (Auto AHT20 -> SHT31 -> DHT22)
#define ENABLE_PIR               1   // 1 = Đọc cảm biến chuyển động PIR tại J7
#define ENABLE_OVERLOAD_CUTOFF   1   // 1 = Tự ngắt 3 relay khi công suất vượt ngưỡng bảo vệ
#define ENABLE_IR_BLASTER        0   // 0 = Tắt mặc định (bật = 1 nếu gắn LED phát IR vào chân dự phòng GPIO16)

// ==================== 3 KÊNH RELAY CÁCH LY QUANG (Active-HIGH theo mạch thực tế) ====================
#define PIN_RELAY_1       12   // IN1 -> U7(PC817) -> Q1(S8050) -> K1 -> J5
#define PIN_RELAY_2       8    // IN2 -> U4(PC817) -> Q2(S8050) -> K2 -> J8
#define PIN_RELAY_3       7    // IN3 -> U5(PC817) -> Q3(S8050) -> K3 -> J9
#define RELAY_ON          HIGH
#define RELAY_OFF         LOW

// ==================== 3 KÊNH PHẢN HỒI TẢI THỰC AC 220V (Active-LOW) ====================
#define PIN_AC_SENSE_1    11   // AC_SENSE_1 <- U6(817C) <- L_OUT_1
#define PIN_AC_SENSE_2    17   // AC_SENSE_2 <- U9(817C) <- L_OUT_2
#define PIN_AC_SENSE_3    5    // AC_SENSE_3 <- U8(817C) <- L_OUT_3
#define AC_PRESENT        LOW

// Thời gian chờ ổn định bộ lọc RC AC_SENSE (τ = 47.22kΩ * 4.7µF ≈ 222ms -> chờ 450ms để chắc chắn)
#define AC_SENSE_SETTLE_MS       450

// ==================== 3 NÚT NHẤN CƠ TẠI CHỖ (Pull-up ngoài 10kΩ, Active-LOW) ====================
#define PIN_BTN_1         15   // IO1 <- S2 (R45 10k) -> Kênh 1
#define PIN_BTN_2         6    // IO2 <- S3 (R46 10k) -> Kênh 2
#define PIN_BTN_3         4    // IO3 <- S4 (R47 10k) -> Kênh 3
#define BTN_PRESSED       LOW
#define BTN_DEBOUNCE_MS   40

// ==================== ĐO ĐIỆN NĂNG PZEM-004T-100A-V3 (UART1 qua BSS138) ====================
#define PIN_PZEM_RX       13   // ESP32 RX <- Q5(BSS138) <- PZEM TX (pin 3)
#define PIN_PZEM_TX       14   // ESP32 TX -> Q4(BSS138) -> PZEM RX (pin 2)
#define PZEM_BAUD         9600
#define PZEM_INTERVAL_MS  2000

// Ngưỡng bảo vệ quá công suất tổng (cầu chì F1 = 4A ~ 880W -> ngưỡng cắt mềm 800W)
#define OVERLOAD_POWER_W  800.0f

// ==================== CẢM BIẾN MÔI TRƯỜNG J6 (I2C AHT20/SHT31 hoặc DHT22) ====================
#define PIN_ENV_SCL       9    // J6 pin 4 (I2C Clock)
#define PIN_ENV_SDA       10   // J6 pin 3 (I2C Data hoặc DATA nếu cắm DHT22)
#define ENV_INTERVAL_MS   5000

// ==================== CẢM BIẾN CHUYỂN ĐỘNG PIR J7 ====================
#define PIN_PIR_IN        18   // J7 pin 2 (HIGH = Có người)

// ==================== CHÂN DỰ PHÒNG LINHV3 ====================
#define PIN_SPARE_1       16   // GPIO16 dự phòng trên bo LINHV3
#define PIN_IR_LED        PIN_SPARE_1
#define IR_NODE_ID_DEFAULT "esp_ir_1"

// ==================== ĐỊNH DANH NODE & MẠNG ====================
#define NODE_DEVICE_ID    "linhv3_node1"
#define WIFI_AP_NAME      "NexHome-LINHV3-Config"
#define OTA_HOSTNAME      "NexHome-LINHV3-S3"

// ==================== HÀM TIỆN ÍCH AN TOÀN GPIO ====================
inline uint8_t relayLogicLevel(bool logicalOn) {
  return logicalOn ? RELAY_ON : RELAY_OFF;
}

/**
 * Chỉ cho phép điều khiển Dynamic GPIO trên đúng 3 kênh Relay của mạch LINHV3
 * và chân dự phòng GPIO16 (nếu không bật IR), chặn tuyệt đối các chân cảm biến,
 * nút nhấn, UART PZEM, I2C, Strapping, USB và Flash/PSRAM.
 */
inline bool isSafeDynamicOutputPin(int pin) {
  if (pin == PIN_RELAY_1 || pin == PIN_RELAY_2 || pin == PIN_RELAY_3) {
    return true;
  }
#if !ENABLE_IR_BLASTER
  if (pin == PIN_SPARE_1) {
    return true;
  }
#endif
  return false;
}
