#!/usr/bin/env python3
"""
prepare_image.py — Siapkan citra masukan dan keluaran ACUAN (model PC).

Pemakaian:
    python prepare_image.py foto.jpg            # dari foto sendiri
    python prepare_image.py ../data/sample_scene.hex   # dari file .hex

Menghasilkan (di ../data):
    input.hex       citra 160x120 RGB444 (untuk simulasi & dikirim ke FPGA)
    ref_output.hex  hasil filter versi Python (acuan untuk dibandingkan)
    input.png, ref_output.png   pratinjau (diperbesar 4x)
    + ringkasan: berapa piksel cocok merah, biru, dan diubah jadi abu-abu
"""
import os
import sys
from fp_common import (load_image_4bit, read_hex, write_hex, save_png,
                       filter_image, match_target)

OUT = os.path.join(os.path.dirname(__file__), "..", "data")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    src = sys.argv[1]
    dither = "--dither" in sys.argv
    px = read_hex(src) if src.endswith(".hex") else load_image_4bit(src, dither=dither)

    ref = filter_image(px)
    os.makedirs(OUT, exist_ok=True)
    write_hex(px, os.path.join(OUT, "input.hex"))
    write_hex(ref, os.path.join(OUT, "ref_output.hex"))
    save_png(px, os.path.join(OUT, "input.png"))
    save_png(ref, os.path.join(OUT, "ref_output.png"))

    counts = {}
    for p in px:
        k = match_target(*p) or "abu-abu"
        counts[k] = counts.get(k, 0) + 1
    print(f"Total piksel: {len(px)}")
    for k, v in counts.items():
        print(f"  {k:8s}: {v:6d} ({100 * v / len(px):.1f}%)")
    print("Tulis data/input.hex, data/ref_output.hex, input.png, ref_output.png")


if __name__ == "__main__":
    main()
