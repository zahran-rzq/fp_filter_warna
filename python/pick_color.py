#!/usr/bin/env python3
"""
pick_color.py — Pilih 2 warna target dengan color picker, kirim ambangnya ke FPGA.

Perlu:  pip install pyserial   (tkinter sudah bawaan Python)

Pemakaian:
    python pick_color.py COM23
    python pick_color.py COM23 --baud 2000000

Warna pilihan (8 bit/kanal) diubah ke 4 bit (>> 4, sama seperti citra),
lalu kotak ambang = nilai +- toleransi per kanal (dibatasi 0..15).
Paket = header 0xC0 + 6 byte {MIN,MAX}. Ambang langsung berlaku di monitor
tanpa mengirim ulang gambar. Tombol "Default" mengembalikan merah/biru.
"""
import argparse
import time
import tkinter as tk
from tkinter import colorchooser
from fp_common import TARGETS, HDR_THR, thr_bytes, open_port, send_packet


def box(rgb8, tol):
    """Warna 8 bit (r,g,b) + toleransi -> kotak ambang 4 bit {'R':(min,max),...}."""
    return {c: (max(0, (v >> 4) - tol), min(15, (v >> 4) + tol)) for c, v in zip("RGB", rgb8)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("port")
    ap.add_argument("--baud", type=int, default=2_000_000)
    a = ap.parse_args()

    ser = open_port(a.port, a.baud)
    time.sleep(1.0)                                   # bila ESP32 (jembatan) sempat reboot

    colors = [(255, 0, 0), (0, 0, 255)]               # awal: merah, biru
    root = tk.Tk()
    root.title("Filter warna FPGA")
    tol = tk.IntVar(value=2)
    status = tk.StringVar(value="Pilih warna, lalu Kirim")
    swatches, labels = [], []

    def refresh():
        for i, rgb in enumerate(colors):
            swatches[i].config(bg="#%02x%02x%02x" % rgb)
            b = box(rgb, tol.get())
            labels[i].config(text="  ".join(f"{c} {b[c][0]}..{b[c][1]}" for c in "RGB"))

    def pick(i):
        rgb, _ = colorchooser.askcolor(color="#%02x%02x%02x" % colors[i], title=f"Warna target {i + 1}")
        if rgb:
            colors[i] = tuple(int(v) for v in rgb)
            refresh()

    def send(targets):
        ok, msg, _ = send_packet(ser, HDR_THR, thr_bytes(targets))
        status.set(("Terkirim: " if ok else "GAGAL: ") + msg)
        if ok:
            print("Ambang aktif:", targets)

    for i in range(2):
        f = tk.Frame(root, padx=8, pady=4)
        f.pack(fill="x")
        swatches.append(tk.Label(f, width=4, relief="sunken"))
        swatches[i].pack(side="left")
        tk.Button(f, text=f"Warna {i + 1}...", command=lambda i=i: pick(i)).pack(side="left", padx=6)
        labels.append(tk.Label(f, font=("Consolas", 10)))
        labels[i].pack(side="left")

    tk.Scale(root, from_=0, to=7, orient="horizontal", label="Toleransi (+- per kanal, skala 0..15)",
             variable=tol, command=lambda _: refresh(), length=320).pack(padx=8)
    btns = tk.Frame(root, pady=6)
    btns.pack()
    tk.Button(btns, text="Kirim ke FPGA",
              command=lambda: send({f"warna{i + 1}": box(c, tol.get()) for i, c in enumerate(colors)})
              ).pack(side="left", padx=4)
    tk.Button(btns, text="Default (merah/biru)", command=lambda: send(TARGETS)).pack(side="left", padx=4)
    tk.Label(root, textvariable=status, wraplength=360, pady=6).pack()

    refresh()
    root.mainloop()
    ser.close()


if __name__ == "__main__":
    main()
