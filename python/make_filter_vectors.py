#!/usr/bin/env python3
"""
make_filter_vectors.py — Vektor uji "warna dan batas keputusan" (pengujian 1).

Membuat:
  ../sim/filter_vectors.txt  -> dibaca testbench tb_color_filter.v
                                format per baris: <in_hex> <expected_hex> <keterangan>
  ../data/tabel_uji_batas.md -> tabel siap tempel ke laporan

Kasus uji mencakup: kedua warna target, warna lain, nilai TEPAT di batas
ambang, dan satu langkah di luar batas.
"""
import os
from fp_common import filter_pixel, match_target, gray4

HERE = os.path.dirname(__file__)

CASES = [
    # (R, G, B, keterangan)
    (15, 0, 0,   "merah murni"),
    (13, 3, 2,   "merah tipikal"),
    (0, 0, 15,   "biru murni"),
    (3, 4, 12,   "biru tipikal"),
    (0, 15, 0,   "hijau (bukan target)"),
    (15, 15, 0,  "kuning (bukan target)"),
    (15, 15, 15, "putih (bukan target)"),
    (0, 0, 0,    "hitam (bukan target)"),
    (8, 8, 8,    "abu-abu (bukan target)"),
    (15, 8, 2,   "oranye (bukan target)"),
    (9, 2, 12,   "ungu (bukan target)"),
    # --- batas merah: R>=10, G<=5, B<=5 ---
    (10, 5, 5,   "merah: tepat di batas R=10,G=5,B=5"),
    (9, 5, 5,    "merah: R=9 (1 di bawah batas)"),
    (10, 6, 5,   "merah: G=6 (1 di atas batas)"),
    (10, 5, 6,   "merah: B=6 (1 di atas batas)"),
    (15, 5, 5,   "merah: R maksimum, G,B di batas"),
    # --- batas biru: B>=10, R<=5, G<=5 ---
    (5, 5, 10,   "biru: tepat di batas B=10,R=5,G=5"),
    (5, 5, 9,    "biru: B=9 (1 di bawah batas)"),
    (6, 5, 10,   "biru: R=6 (1 di atas batas)"),
    (5, 6, 10,   "biru: G=6 (1 di atas batas)"),
    # --- uji pembulatan abu-abu ---
    (3, 12, 4,   "hijau, contoh hitungan laporan"),
    (1, 1, 1,    "pembulatan: 256>>8 = 1"),
    (15, 15, 14, "pembulatan: 3811>>8 = 14"),
]


def main():
    vec_path = os.path.join(HERE, "..", "sim", "filter_vectors.txt")
    md_path = os.path.join(HERE, "..", "data", "tabel_uji_batas.md")
    os.makedirs(os.path.dirname(vec_path), exist_ok=True)
    os.makedirs(os.path.dirname(md_path), exist_ok=True)

    with open(vec_path, "w") as fv, open(md_path, "w") as fm:
        fm.write("| No | Masukan (R,G,B) | Keterangan | Cocok target? | "
                 "Hitungan abu-abu | Diharapkan (R,G,B) |\n")
        fm.write("|---|---|---|---|---|---|\n")
        for i, (r, g, b, ket) in enumerate(CASES, 1):
            er, eg, eb = filter_pixel(r, g, b)
            t = match_target(r, g, b)
            s = 77 * r + 150 * g + 29 * b
            calc = "-" if t else f"({s}) >> 8 = {gray4(r, g, b)}"
            fv.write(f"{r:X}{g:X}{b:X} {er:X}{eg:X}{eb:X} {ket}\n")
            fm.write(f"| {i} | ({r},{g},{b}) | {ket} | {t or 'tidak'} | "
                     f"{calc} | ({er},{eg},{eb}) |\n")
    print(f"{len(CASES)} vektor -> {vec_path}")
    print(f"Tabel laporan -> {md_path}")


if __name__ == "__main__":
    main()
