#!/usr/bin/env python3
"""
send_image.py — Kirim citra dari PC ke DE10-Lite lewat UART.

Perlu:  pip install pyserial pillow
        Adaptor USB-TTL 3,3 V: TX adaptor -> Arduino IO0 (RXD) di DE10-Lite,
        GND adaptor -> GND DE10-Lite.

Pemakaian:
    python send_image.py COM5 foto.jpg              (Windows)
    python send_image.py /dev/ttyUSB0 foto.jpg      (Linux)
    python send_image.py COM5 ../data/input.hex --baud 2000000

        Atau ESP32 berisi sketch jembatan (esp32_bridge): GPIO17 -> IO0,
        GPIO16 <- IO1, GND bersama.
        Paket = header 0xA0 + 38400 byte piksel. FPGA membalas 'O' 'K' checksum.

Baud harus sama dengan BAUD di top_fp.v (default 2000000; CLKS_PER_BIT
dihitung otomatis dari clock).

Skrip mencetak waktu transfer PC (untuk laporan nomor 3, dipisahkan
dari waktu pemrosesan FPGA).
"""
import argparse
import time
from fp_common import (load_image_4bit, read_hex, to_uart_bytes, IMG_W, IMG_H,
                       HDR_IMG, open_port, send_packet)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("port")
    ap.add_argument("image", help="file .jpg/.png atau .hex")
    ap.add_argument("--baud", type=int, default=2_000_000)
    a = ap.parse_args()

    px = read_hex(a.image) if a.image.endswith(".hex") else load_image_4bit(a.image)
    assert len(px) == IMG_W * IMG_H, f"butuh {IMG_W*IMG_H} piksel, dapat {len(px)}"
    data = to_uart_bytes(px)

    with open_port(a.port, a.baud) as ser:
        time.sleep(1.0)           # cukup juga bila ESP32 (jembatan) sempat reboot
        ok, msg, dt = send_packet(ser, HDR_IMG, data)

    teori = (len(data) + 1) * 10 / a.baud   # +1 header; 10 bit per byte (start + 8 data + stop)
    print(f"Terkirim {len(data) + 1} byte (header + {len(px)} piksel) @ {a.baud} baud")
    print(f"Waktu transfer terukur : {dt:.3f} s")
    print(f"Waktu transfer teoretis: {teori:.3f} s")
    print(f"Balasan FPGA: {msg}")

if __name__ == "__main__":
    main()
