#!/usr/bin/env python3
"""
send_image.py — Kirim citra dari PC ke DE10-Lite lewat UART.

Perlu:  pip install pyserial pillow
        Adaptor USB-TTL 3,3 V: TX adaptor -> Arduino IO0 (RXD) di DE10-Lite,
        GND adaptor -> GND DE10-Lite.

Pemakaian:
    python send_image.py COM5 foto.jpg              (Windows)
    python send_image.py /dev/ttyUSB0 foto.jpg      (Linux)
    python send_image.py COM5 ../data/input.hex --baud 115200

Baud harus sama dengan parameter CLKS_PER_BIT di top_fp.v:
    115200 -> CLKS_PER_BIT = 434      921600 -> CLKS_PER_BIT = 54

Skrip mencetak waktu transfer PC (untuk laporan nomor 3, dipisahkan
dari waktu pemrosesan FPGA).
"""
import argparse
import time
import serial
from fp_common import load_image_4bit, read_hex, to_uart_bytes, IMG_W, IMG_H


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("port")
    ap.add_argument("image", help="file .jpg/.png atau .hex")
    ap.add_argument("--baud", type=int, default=115200)
    a = ap.parse_args()

    px = read_hex(a.image) if a.image.endswith(".hex") else load_image_4bit(a.image)
    assert len(px) == IMG_W * IMG_H, f"butuh {IMG_W*IMG_H} piksel, dapat {len(px)}"
    data = to_uart_bytes(px)

    with serial.Serial(a.port, a.baud, bytesize=8, parity="N", stopbits=1) as ser:
        time.sleep(0.05)          # jeda > 1 ms -> FPGA reset alamat ke awal frame
        t0 = time.perf_counter()
        ser.write(data)
        ser.flush()               # tunggu sampai semua byte keluar dari PC
        t1 = time.perf_counter()

    teori = len(data) * 10 / a.baud   # 10 bit per byte (start + 8 data + stop)
    print(f"Terkirim {len(data)} byte ({len(px)} piksel) @ {a.baud} baud")
    print(f"Waktu transfer terukur : {t1 - t0:.3f} s")
    print(f"Waktu transfer teoretis: {teori:.3f} s")


if __name__ == "__main__":
    main()
