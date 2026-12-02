// esp32_bridge.ino — ESP32 sebagai jembatan USB <-> UART FPGA (pengganti USB-TTL)
// Board Arduino IDE: "ESP32 Dev Module"
// Kabel: GPIO17 (TX2) -> Arduino IO0 DE10-Lite (UART_RXD)
//        GPIO16 (RX2) <- Arduino IO1 DE10-Lite (UART_TXD)
//        GND          -- GND DE10-Lite
// Semua 3,3 V, aman untuk FPGA. Jangan sambungkan EN ke GND.
// Catatan: FPGA kini 2 Mbaud (BAUD di top_fp.v). Ganti kedua 115200 di bawah
// menjadi 2000000 bila chip USB ESP32 mendukung, atau kembalikan BAUD FPGA.
void setup() {
  Serial.setRxBufferSize(4096);               // tampung data gambar dari PC
  Serial.begin(115200);                       // USB ke PC
  Serial2.begin(115200, SERIAL_8N1, 16, 17);  // RX=16, TX=17 ke FPGA
}

void loop() {
  while (Serial.available())  Serial2.write(Serial.read());   // PC -> FPGA
  while (Serial2.available()) Serial.write(Serial2.read());   // FPGA -> PC
}
