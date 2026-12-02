#!/usr/bin/env python3
"""
stream_video.py — Kirim video webcam (atau file video) ke DE10-Lite terus-menerus.

Perlu:  pip install pyserial opencv-python numpy

Pemakaian:
    python stream_video.py COM7                  (webcam 0)
    python stream_video.py COM7 --cam 1          (webcam lain)
    python stream_video.py COM7 --file video.mp4 (file video)
Berhenti: Ctrl+C.

Tiap frame: kecilkan ke 160x120 -> 4 bit/kanal -> protokol 2 byte/piksel
(sama dengan send_image.py), diawali header 0xA0 -> jeda > 1 ms
supaya FPGA siap menerima header paket berikutnya.
Laju maksimum = baud / (38400 byte x 10 bit) ~ 5 fps @ 2 Mbaud.
FPGA membalas "OK"+checksum tiap frame lengkap; jumlah "OK" dihitung
sebagai tanda frame diterima utuh.
"""
import argparse
import time
import numpy as np
from fp_common import IMG_W, IMG_H, HDR_IMG, open_port


def frame_to_bytes(rgb):
    """rgb: array (IMG_H, IMG_W, 3) uint8 -> bytes protokol [0000RRRR][GGGGBBBB]."""
    q = (rgb >> 4).reshape(-1, 3)
    out = np.empty((q.shape[0], 2), np.uint8)
    out[:, 0] = q[:, 0]
    out[:, 1] = (q[:, 1] << 4) | q[:, 2]
    return out.tobytes()


def main():
    import cv2   # diimpor di sini agar frame_to_bytes bisa diuji tanpa OpenCV

    ap = argparse.ArgumentParser()
    ap.add_argument("port")
    ap.add_argument("--baud", type=int, default=2_000_000)
    ap.add_argument("--cam", type=int, default=0)
    ap.add_argument("--file", help="file video sebagai ganti webcam")
    a = ap.parse_args()

    cap = cv2.VideoCapture(a.file if a.file else a.cam)
    if not cap.isOpened():
        raise SystemExit("Kamera/video tidak bisa dibuka")

    ser = open_port(a.port, a.baud)
    ser.timeout = 0                              # baca balasan tanpa menunggu

    n, ok, t0 = 0, 0, time.perf_counter()
    try:
        while True:
            good, bgr = cap.read()
            if not good:
                if a.file:                       # file habis -> ulang dari awal
                    cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
                    continue
                break
            small = cv2.resize(bgr, (IMG_W, IMG_H), interpolation=cv2.INTER_AREA)
            ser.write(bytes([HDR_IMG]) + frame_to_bytes(cv2.cvtColor(small, cv2.COLOR_BGR2RGB)))
            ser.flush()
            time.sleep(0.002)                    # jeda > 1 ms = siap header berikutnya
            ok += ser.read(ser.in_waiting).count(b"OK")
            n += 1
            if n % 10 == 0:
                fps = n / (time.perf_counter() - t0)
                print(f"\rframe {n}  {fps:4.1f} fps  OK dari FPGA: {ok}", end="")
    except KeyboardInterrupt:
        pass
    finally:
        print()
        cap.release()
        ser.close()


if __name__ == "__main__":
    main()
