# Final Project: Filter Warna Citra pada FPGA (DE10-Lite)

Target warna: **merah** dan **biru**. Piksel lain diubah jadi abu-abu.
Citra 160×120 piksel, 4 bit per kanal (RGB444), ditampilkan di monitor
640×480 @ 60 Hz (setiap piksel citra menjadi blok 4×4 di monitor).

```
PC (Python) --UART 115200--> uart_rx -> image_loader -> frame_buffer (RAM M9K)
                                                            |
monitor <-- pin VGA <-- register output <-- color_filter <--+   (vga_sync mengatur alamat & sync)
```

## Isi folder

| Folder/berkas | Isi |
|---|---|
| `rtl/uart_rx.v` | Penerima UART 8N1, cuplik di tengah bit |
| `rtl/image_loader.v` | Baca paket (jeda > 1 ms + header): 0xA0 gambar → RAM, 0xC0 ambang filter |
| `rtl/frame_buffer.v` | RAM dual-port 19.200 × 12 bit |
| `rtl/color_filter.v` | **Inti tugas**: deteksi 2 warna + konversi abu-abu, pipeline 2 tahap |
| `rtl/vga_sync.v` | Timing VGA 640×480 |
| `rtl/top_fp.v` | Top-level DE10-Lite |
| `python/fp_common.py` | Model acuan filter (harus sama dengan HDL) |
| `python/make_test_images.py` | Pola uji monitor + citra contoh |
| `python/make_filter_vectors.py` | Vektor uji batas + tabel untuk laporan |
| `python/prepare_image.py` | Foto → `input.hex` + keluaran acuan `ref_output.hex` |
| `python/compare_frame.py` | Bandingkan keluaran HDL vs acuan per piksel |
| `python/send_image.py` | Kirim gambar ke board lewat UART |
| `sim/tb_color_filter.v` | Testbench filter: batas, latensi, laju |
| `sim/tb_system.v` | Testbench sistem: UART bit demi bit → rekam frame VGA |
| `quartus/create_project.tcl` | Buat proyek Quartus lengkap dengan pin |
| `run_sim.sh` / `run_sim.bat` | Jalankan semua simulasi sekaligus |

## Aturan filter (untuk laporan nomor 1)

Nilai kanal 0..15.

| Target | R | G | B |
|---|---|---|---|
| Merah | 10–15 | 0–5 | 0–5 |
| Biru | 0–5 | 0–5 | 10–15 |

- Cocok salah satu target → RGB dipertahankan.
- Tidak cocok → `Y = (77·R + 150·G + 29·B) >> 8`, keluaran `(Y, Y, Y)`.
  77/256, 150/256, 29/256 ≈ 0,299 / 0,587 / 0,114 (bobot luminansi standar).
  `>> 8` = dibagi 256 dan dibulatkan ke bawah.

Contoh: (3, 12, 4) → 77·3 + 150·12 + 29·4 = 2147 → 2147 >> 8 = 8 → (8, 8, 8).
Contoh: (14, 2, 3) → cocok merah → tetap (14, 2, 3).

Mengubah ambang: edit parameter di `rtl/color_filter.v` **dan** `TARGETS`
di `python/fp_common.py`, lalu jalankan ulang simulasi.

---

## A. Yang bisa dikerjakan SEKARANG tanpa board

### 1. Pasang alat (gratis)
- Python 3 + `pip install pillow pyserial`
- Icarus Verilog (Windows: installer dari bleyer.org/icarus, centang "add to PATH")
- GTKWave (biasanya ikut Icarus) untuk melihat waveform
- Quartus Prime Lite (sudah termasuk Questa/ModelSim jika lebih suka simulator itu)

### 2. Jalankan semua simulasi
```
run_sim.bat                 (Windows)
./run_sim.sh                (Linux/WSL)
run_sim.bat fotoku.jpg      (pakai foto sendiri)
```
Hasil yang diharapkan:
```
Hasil: 23 lulus, 0 gagal dari 23 kasus
Latensi = 2 siklus = 40.0 ns
ce=1      : N=1000 ... laju = 50.0 Mpiksel/s
ce=pix_tick: N=500 ... laju = 25.0 Mpiksel/s
Piksel berbeda     : 0 dari 19200 (0.000%)
```

### 2b. Alternatif: simulasi di Questa (bawaan Quartus)
1. Jalankan dulu `python make_test_images.py`, `python make_filter_vectors.py`,
   `python prepare_image.py ../data/sample_scene.hex` dari folder `python`.
2. Buka Questa → File → Change Directory → pilih folder `sim`.
3. Di jendela Transcript ketik:
   - `do sim_filter.do` → tabel uji batas, latensi, laju + waveform filter
   - `do sim_system.do` lalu `do sim_system.do bypass` → sistem lengkap
     (beberapa menit), kemudian `python compare_frame.py` dan
     `python compare_frame.py --bypass` dari folder `python`.

### 3. Kompilasi Quartus (untuk laporan nomor 3 & 4, tidak butuh board)
```
cd quartus
quartus_sh -t create_project.tcl
```
Buka `fp_filter_warna.qpf`, klik **Compile Design**, lalu ambil:
- **Fmax & slack**: Timing Analyzer → Slow 1200mV 85C Model → *Fmax Summary*
  dan *Setup Summary* (slack terburuk untuk clock `clk50`, target 50 MHz).
- **LE total**: Fitter → Summary → *Total logic elements* (kapasitas 10M50 = 49.760 LE).
- **LE filter**: Fitter → Resource Section → *Resource Utilization by Entity*,
  baris `color_filter:g_filter.u_filter`.
  Cara kedua: ubah `set_parameter -name USE_FILTER 0` (Assignments → Settings →
  Default Parameters), compile ulang, selisih LE = estimasi LE filter.

## B0. Membuat PLL (wajib sebelum compile, karena USE_PLL = 1)

1. Buka proyek di Quartus → Tools → IP Catalog → cari **ALTPLL**
   (Basic Functions → Clocks; PLLs and Resets → PLL → ALTPLL).
2. Nama file: `pll_vga` (di folder `quartus`), bahasa **Verilog**.
3. Halaman *Parameter Settings*: frekuensi inclk0 = **50 MHz**.
   Matikan `areset`, biarkan `locked` tercentang.
4. Halaman *Output Clocks*, clk c0: centang *Use this clock*, isi
   *Enter output clock frequency* = **25.175 MHz**. Catat frekuensi aktual yang
   ditampilkan Quartus (untuk laporan nomor 3).
5. Finish. Jika ditanya, setujui menambahkan `pll_vga.qip` ke proyek.

Tanpa PLL: ubah `set_parameter -name USE_PLL 1` menjadi 0 di file `.qsf`.
Simulasi (`run_sim`) selalu memakai mode tanpa PLL; `sim/pll_vga_stub.v`
dipakai hanya untuk menguji jalur PLL di Icarus (`-DTB_USE_PLL`).

## B. Saat board sudah ada

1. Program FPGA (Tools → Programmer, file `output_files/fp_filter_warna.sof`).
   Monitor langsung menampilkan **pola uji** (isi awal RAM): garis tepi putih 1 piksel,
   sudut kiri-atas merah, kanan-atas hijau, kiri-bawah biru, kanan-bawah kuning.
   Kalau warna sudut tertukar → urutan kanal RGB salah. Kalau terpotong/bergeser → timing salah.
2. Sambungkan adaptor USB-TTL **3,3 V**: TX adaptor → pin **Arduino IO0 (RXD)**,
   GND adaptor → GND board. RX adaptor tidak perlu disambung.
3. Kirim gambar:
   ```
   python send_image.py COM5 fotoku.jpg
   ```
   LEDR0 berkedip selama data masuk, LEDR1 menyala setelah satu gambar penuh diterima.
4. **SW0** = 1 filter aktif, 0 citra asli (untuk pembanding saat demo). **KEY0** = reset.

## Pemetaan ke pertanyaan laporan

| No | Sumber data |
|---|---|
| 1 | Bagian "Aturan filter" di atas + diagram alur |
| 2 – warna & batas | `sim/log_filter.txt` (simulasi), `data/tabel_uji_batas.md` |
| 2 – citra utuh | `compare_frame.py`: 0 dari 19.200 piksel berbeda (simulasi) |
| 2 – tampilan monitor | Foto monitor pola uji + `data/test_pattern.png` (board) |
| 3 – frekuensi | Laporan Timing Analyzer Quartus |
| 3 – latensi | `log_filter.txt` + waveform `tb_color_filter.vcd` (in_valid → out_valid) |
| 3 – laju | `log_filter.txt`: N, C, laju. Waktu transfer PC dari `send_image.py` |
| 4 – LE | Laporan Fitter Quartus |

Catatan laju (nomor 3): filter memproses 1 piksel per siklus `ce`. Di sistem, `ce` =
25 MHz, sama dengan pixel clock VGA (800 × 525 × 59,5 Hz ≈ 25 Mpiksel/s), jadi laju
filter tepat mencukupi tampilan. Pada `ce = 1` (50 MHz) kapasitasnya 50 Mpiksel/s.
Waktu transfer PC: 38.400 byte × 10 bit / 115.200 baud ≈ 3,3 detik.
