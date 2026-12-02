#!/usr/bin/env python3
"""
make_test_images.py — Membuat citra uji tanpa perlu foto.

Menghasilkan (di folder ../data):
  test_pattern.png / init_pattern.hex
      Pola uji tampilan monitor (pengujian 3): garis tepi 1 piksel di
      sekeliling area gambar + penanda warna berbeda di 4 sudut:
        kiri-atas = MERAH, kanan-atas = HIJAU,
        kiri-bawah = BIRU, kanan-bawah = KUNING
      Jika di monitor posisi/warnanya tertukar, berarti ada kesalahan
      urutan alamat atau urutan kanal RGB.
      init_pattern.hex juga dipakai sebagai isi awal RAM, jadi pola ini
      langsung tampil begitu FPGA diprogram (sebelum UART dipakai).

  sample_scene.png / sample_scene.hex
      Citra sintetis berisi merah, biru, dan warna lain (hijau, kuning,
      oranye, ungu, cyan, kulit) + deret gradasi melintasi batas ambang.
"""
import os
from PIL import Image, ImageDraw
from fp_common import IMG_W, IMG_H, write_hex, save_png, _pixels

OUT = os.path.join(os.path.dirname(__file__), "..", "data")
os.makedirs(OUT, exist_ok=True)


def test_pattern():
    px = [[(2, 2, 3) for _ in range(IMG_W)] for _ in range(IMG_H)]
    # garis tepi 1 piksel, putih
    for x in range(IMG_W):
        px[0][x] = px[IMG_H - 1][x] = (15, 15, 15)
    for y in range(IMG_H):
        px[y][0] = px[y][IMG_W - 1] = (15, 15, 15)
    # penanda sudut 8x8, berjarak 2 piksel dari tepi
    marks = {
        (2, 2): (15, 0, 0),                          # kiri-atas merah
        (IMG_W - 10, 2): (0, 15, 0),                 # kanan-atas hijau
        (2, IMG_H - 10): (0, 0, 15),                 # kiri-bawah biru
        (IMG_W - 10, IMG_H - 10): (15, 15, 0),       # kanan-bawah kuning
    }
    for (x0, y0), c in marks.items():
        for y in range(y0, y0 + 8):
            for x in range(x0, x0 + 8):
                px[y][x] = c
    # garis silang tengah 1 piksel (cek skala & simetri)
    for x in range(IMG_W):
        px[IMG_H // 2][x] = (8, 8, 8)
    for y in range(IMG_H):
        px[y][IMG_W // 2] = (8, 8, 8)
    flat = [p for row in px for p in row]
    write_hex(flat, os.path.join(OUT, "init_pattern.hex"))
    save_png(flat, os.path.join(OUT, "test_pattern.png"), scale=4)


def sample_scene():
    img = Image.new("RGB", (IMG_W, IMG_H), (60, 60, 64))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 90, IMG_W, IMG_H), fill=(40, 90, 40))        # rumput hijau gelap
    d.ellipse((8, 10, 48, 50), fill=(230, 30, 30))               # bola merah
    d.rectangle((60, 12, 100, 50), fill=(30, 50, 220))           # kotak biru
    d.polygon([(130, 10), (155, 50), (105, 50)], fill=(240, 220, 40))  # segitiga kuning
    d.rectangle((10, 58, 40, 85), fill=(240, 140, 30))           # oranye
    d.rectangle((48, 58, 78, 85), fill=(150, 50, 180))           # ungu
    d.rectangle((86, 58, 116, 85), fill=(40, 200, 210))          # cyan
    d.rectangle((124, 58, 154, 85), fill=(220, 170, 140))        # warna kulit
    img.save(os.path.join(OUT, "sample_scene_src.png"))

    px = [tuple(c >> 4 for c in p) for p in _pixels(img)]
    # deret uji batas di baris bawah: R naik 7..15, G=B=5 (batas merah di R=10)
    for i, r in enumerate(range(7, 16)):
        for y in range(100, 110):
            for x in range(4 + i * 8, 10 + i * 8):
                px[y * IMG_W + x] = (r, 5, 5)
    # B naik 7..15, R=G=5 (batas biru di B=10)
    for i, b in enumerate(range(7, 16)):
        for y in range(100, 110):
            for x in range(84 + i * 8, 90 + i * 8):
                px[y * IMG_W + x] = (5, 5, b)
    write_hex(px, os.path.join(OUT, "sample_scene.hex"))
    save_png(px, os.path.join(OUT, "sample_scene.png"), scale=4)


if __name__ == "__main__":
    test_pattern()
    sample_scene()
    print("Selesai: data/init_pattern.hex, data/test_pattern.png,")
    print("         data/sample_scene.hex, data/sample_scene.png")
