"""
fp_common.py — Fungsi bersama: konversi citra, model acuan filter, baca/tulis hex.

PENTING: nilai ambang dan rumus di sini HARUS sama persis dengan
rtl/color_filter.v. Kalau ambang diubah di Verilog, ubah juga di sini.
"""
from PIL import Image

IMG_W, IMG_H = 160, 120


def _pixels(img):
    """Daftar piksel (kompatibel Pillow lama & baru)."""
    f = getattr(img, "get_flattened_data", None)
    return list(f() if f else img.getdata())

# Kotak ambang (min, max) per kanal, nilai 4-bit 0..15
TARGETS = {
    "merah": {"R": (10, 15), "G": (0, 5), "B": (0, 5)},
    "biru":  {"R": (0, 5),   "G": (0, 5), "B": (10, 15)},
}


# ---------------------------------------------------------------- filter
def match_target(r, g, b, targets=None):
    """Kembalikan nama target yang cocok, atau None."""
    for name, t in (targets or TARGETS).items():
        if (t["R"][0] <= r <= t["R"][1] and
                t["G"][0] <= g <= t["G"][1] and
                t["B"][0] <= b <= t["B"][1]):
            return name
    return None


def gray4(r, g, b):
    """Luminansi 4-bit, sama dengan HDL: (77R + 150G + 29B) >> 8 (bulat ke bawah)."""
    return (77 * r + 150 * g + 29 * b) >> 8


def filter_pixel(r, g, b, bypass=False, targets=None):
    if bypass or match_target(r, g, b, targets):
        return (r, g, b)
    y = gray4(r, g, b)
    return (y, y, y)


def filter_image(pixels, bypass=False, targets=None):
    return [filter_pixel(*p, bypass=bypass, targets=targets) for p in pixels]


# ---------------------------------------------------------------- citra
def load_image_4bit(path, w=IMG_W, h=IMG_H, dither=False):
    """Buka gambar, ubah ukuran ke w x h, kuantisasi ke 4 bit per kanal."""
    img = Image.open(path).convert("RGB").resize((w, h), Image.LANCZOS)
    if not dither:
        return [tuple(c >> 4 for c in px) for px in _pixels(img)]
    # Floyd-Steinberg (opsional)
    buf = [list(px) for px in _pixels(img)]
    out = []
    for i in range(w * h):
        old = buf[i]
        q = [min(15, max(0, int(round(c / 17)))) for c in old]
        out.append(tuple(q))
        err = [c - v * 17 for c, v in zip(old, q)]
        x, y = i % w, i // w
        for dx, dy, f in ((1, 0, 7 / 16), (-1, 1, 3 / 16), (0, 1, 5 / 16), (1, 1, 1 / 16)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and ny < h:
                j = ny * w + nx
                buf[j] = [c + e * f for c, e in zip(buf[j], err)]
    return out


def save_png(pixels, path, w=IMG_W, h=IMG_H, scale=4):
    img = Image.new("RGB", (w, h))
    img.putdata([(r * 17, g * 17, b * 17) for r, g, b in pixels])
    if scale != 1:
        img = img.resize((w * scale, h * scale), Image.NEAREST)
    img.save(path)


# ---------------------------------------------------------------- hex
def write_hex(pixels, path):
    """Satu piksel per baris: 3 digit hex RGB (format $readmemh)."""
    with open(path, "w") as f:
        for r, g, b in pixels:
            f.write(f"{r:X}{g:X}{b:X}\n")


def read_hex(path):
    px = []
    with open(path) as f:
        for line in f:
            s = line.strip()
            if s and not s.startswith("//"):
                v = int(s, 16)
                px.append(((v >> 8) & 15, (v >> 4) & 15, v & 15))
    return px


def to_uart_bytes(pixels):
    """Protokol: [0000 RRRR] [GGGG BBBB] per piksel."""
    out = bytearray()
    for r, g, b in pixels:
        out.append(r & 0x0F)
        out.append(((g & 0x0F) << 4) | (b & 0x0F))
    return bytes(out)


# ---------------------------------------------------------------- paket UART
# Tiap paket: jeda > 1 ms, header 1 byte, lalu isi. FPGA membalas
# "OK" + checksum (jumlah byte isi mod 256) setelah paket lengkap.
HDR_IMG = 0xA0      # isi: 19200 piksel x 2 byte (to_uart_bytes)
HDR_THR = 0xC0      # isi: 6 byte ambang (thr_bytes)


def thr_bytes(targets=None):
    """2 target -> 6 byte {MIN,MAX} urut T1_R T1_G T1_B T2_R T2_G T2_B (sama dgn color_filter.v)."""
    t = list((targets or TARGETS).values())
    assert len(t) == 2, "FPGA punya tepat 2 target"
    return bytes((x[c][0] << 4) | x[c][1] for x in t for c in "RGB")


def open_port(port, baud):
    """Buka port tanpa memicu auto-reset (DTR/RTS mati, penting untuk jembatan ESP32)."""
    import serial
    ser = serial.Serial(baudrate=baud, bytesize=8, parity="N", stopbits=1, timeout=2.0)
    ser.port = port
    ser.dtr = False
    ser.rts = False
    ser.open()
    return ser


def send_packet(ser, header, payload):
    """Kirim satu paket lalu tunggu balasan. Kembalikan (berhasil, pesan, detik_transfer)."""
    import time
    time.sleep(0.01)              # jeda > 1 ms -> FPGA menunggu header baru
    ser.reset_input_buffer()      # buang sisa data lama (mis. pesan boot ESP32)
    t0 = time.perf_counter()
    ser.write(bytes([header]) + payload)
    ser.flush()
    dt = time.perf_counter() - t0
    reply = ser.read(3)
    csum = sum(payload) & 0xFF
    if len(reply) == 3 and reply[:2] == b"OK":
        if reply[2] == csum:
            return True, f"OK, checksum 0x{csum:02X} COCOK, data utuh", dt
        return False, f"OK tapi checksum FPGA=0x{reply[2]:02X} PC=0x{csum:02X}: ada byte rusak", dt
    return False, (f"Tidak ada balasan 'OK' (diterima: {reply!r}). "
                   "Cek kabel IO1 -> RX adaptor dan baud."), dt
