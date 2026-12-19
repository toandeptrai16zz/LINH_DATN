# Firmware ESP IR Blaster Node (Điều khiển Điều hòa qua Hồng ngoại)

Node này lắng nghe topic MQTT `smarthome/esp/ir/control` từ Backend FastAPI và phát tín hiệu hồng ngoại (IR 940nm) tới điều hòa thông qua thư viện `IRremoteESP8266`.

## Định dạng JSON MQTT từ Backend
```json
{
  "device_id": "id_3",
  "node_id": "esp_ir_1",
  "protocol": "DAIKIN",
  "power": true,
  "temp": 24,
  "mode": "cool",
  "fan": "auto",
  "swing": false
}
```

## Đấu nối phần cứng (ESP8266 NodeMCU / ESP32)
- `IR_LED_PIN` = `GPIO4` (`D2` trên NodeMCU) → qua điện trở `220Ω` vào chân Base transistor `2N2222` (hoặc chân `DAT`/`S` của module phát hồng ngoại KY-005 / HW-477).
- Hỗ trợ sẵn các hãng: `DAIKIN`, `PANASONIC`, `LG`, `SAMSUNG`, `MITSUBISHI`, `GREE`, `CASPER`/`COOLIX`, `TOSHIBA`, `SHARP`, `NEC`.
