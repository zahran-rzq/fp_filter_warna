#!/usr/bin/env python3
"""
compare_frame.py — Pengujian 2 "citra utuh": bandingkan keluaran HDL dengan acuan PC.

Membaca ../sim/vga_capture.txt atau vga_capture_bypass.txt (hasil tb_system.v: satu frame VGA 640x480,
satu baris per piksel "R G B" dalam desimal), mengambil satu sampel tiap
blok 4x4 (karena citra diperbesar 4x), lalu membandingkan per piksel
dengan ../data/ref_output.hex (atau input.hex jika --bypass).

Juga memeriksa bahwa ke-16 piksel dalam setiap blok 4x4 identik
(memastikan penskalaan dan penjajaran pipeline benar).
"""
import os
import sys
from fp_common import IMG_W, IMG_H, read_hex, save_png

HERE = os.path.dirname(__file__)


def main():
    bypass = "--bypass" in sys.argv
    cap_path = os.path.join(HERE, "..", "sim",
                            "vga_capture_bypass.txt" if bypass else "vga_capture.txt")
    ref_path = os.path.join(HERE, "..", "data",
                            "input.hex" if bypass else "ref_output.hex")

    rows = [tuple(map(int, l.split())) for l in open(cap_path) if l.strip()]
    assert len(rows) == 640 * 480, f"capture berisi {len(rows)} piksel, harus 307200"

    hdl, block_err = [], 0
    for y in range(IMG_H):
        for x in range(IMG_W):
            p = rows[(y * 4) * 640 + x * 4]
            hdl.append(p)
            for dy in range(4):
                for dx in range(4):
                    if rows[(y * 4 + dy) * 640 + x * 4 + dx] != p:
                        block_err += 1

    ref = read_hex(ref_path)
    diffs = [(i, h, r) for i, (h, r) in enumerate(zip(hdl, ref)) if h != r]
    total = IMG_W * IMG_H

    save_png(hdl, os.path.join(HERE, "..", "data",
                               "hdl_output_bypass.png" if bypass else "hdl_output.png"))
    print(f"Mode               : {'bypass (citra asli)' if bypass else 'filter aktif'}")
    print(f"Acuan              : {os.path.basename(ref_path)}")
    print(f"Piksel berbeda     : {len(diffs)} dari {total} "
          f"({100 * len(diffs) / total:.3f}%)")
    print(f"Blok 4x4 tidak seragam: {block_err} sub-piksel")
    for i, h, r in diffs[:20]:
        print(f"  (x={i % IMG_W:3d}, y={i // IMG_W:3d})  HDL={h}  acuan={r}")
    if len(diffs) > 20:
        print(f"  ... dan {len(diffs) - 20} lainnya")
    sys.exit(0 if not diffs and not block_err else 1)


if __name__ == "__main__":
    main()
