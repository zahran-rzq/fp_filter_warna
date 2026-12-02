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
        FPGA membalas 'O' 'K' checksum setelah gambar lengkap diterima.

Baud harus sama dengan BAUD di top_fp.v (default 2000000; CLKS_PER_BIT
dihitung otomatis dari clock).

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
    ap.add_argument("--baud", type=int, default=2_000_000)
    a = ap.parse_args()

    px = read_hex(a.image) if a.image.endswith(".hex") else load_image_4bit(a.image)
    assert len(px) == IMG_W * IMG_H, f"butuh {IMG_W*IMG_H} piksel, dapat {len(px)}"
    data = to_uart_bytes(px)

    ser = serial.Serial(baudrate=a.baud, bytesize=8, parity="N", stopbits=1, timeout=2.0)
    ser.port = a.port
    ser.dtr = False               # jangan picu auto-reset ESP32 (jembatan) saat port dibuka
    ser.rts = False
    ser.open()
    with ser:
        time.sleep(1.0)           # jeda > 1 ms -> FPGA reset alamat ke awal frame;
                                  # 1 s juga cukup bila ESP32 sempat reboot
        ser.reset_input_buffer()  # buang pesan boot ESP32 bila ada
        t0 = time.perf_counter()
        ser.write(data)
        ser.flush()               # tunggu sampai semua byte keluar dari PC
        t1 = time.perf_counter()
        reply = ser.read(3)       # FPGA membalas 'O' 'K' checksum

    teori = len(data) * 10 / a.baud   # 10 bit per byte (start + 8 data + stop)
    print(f"Terkirim {len(data)} byte ({len(px)} piksel) @ {a.baud} baud")
    print(f"Waktu transfer terukur : {t1 - t0:.3f} s")
    print(f"Waktu transfer teoretis: {teori:.3f} s")

    csum = sum(data) & 0xFF       # sama dengan yang dihitung FPGA
    if len(reply) == 3 and reply[:2] == b"OK":
        status = "COCOK, data utuh" if reply[2] == csum else "TIDAK COCOK, ada byte rusak/hilang"
        print(f"Balasan FPGA: OK, checksum FPGA=0x{reply[2]:02X}, PC=0x{csum:02X} -> {status}")
    else:
        print(f"Tidak ada balasan 'OK' dari FPGA (diterima: {reply!r}). "
              "Cek kabel IO1 -> RX adaptor, atau gambar belum lengkap diterima.")


if __name__ == "__main__":
    main()
