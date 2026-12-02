# Konteks proyek untuk Claude Code

Lanjutan dari percakapan di claude.ai (1–2 Des 2026). Bahasa komunikasi: **Bahasa Indonesia**.

## Pengguna
- Muhammad Zahran Razzaq, mahasiswa Teknik Elektro ITS.
- Masih **awam FPGA/Verilog**: jelaskan langkah demi langkah, dengan alasan, tanpa jargon berlebihan.
- Ingin **memahami dan bisa menjelaskan** kodenya sendiri (nilai individu dinilai dari penjelasan saat demo).
  Utamakan membimbing daripada sekadar menulis ulang semuanya.

## Tugas
Final Project kelompok EE234553 Perancangan Komponen Terprogram (Gasal 2026/2027):
**Filter Warna Citra pada FPGA DE10-Lite**.
- PC mengirim citra lewat UART (boleh juga SPI) → FPGA memfilter → tampil di monitor via VGA.
- Dua warna target: piksel cocok dipertahankan RGB-nya, sisanya jadi abu-abu.
- Laporan nomor 1–5:
  1. Alur data + resolusi, bit/kanal, aturan deteksi, rumus abu-abu, contoh hitungan.
  2. Tiga uji (tandai data simulasi vs board): warna dan batas keputusan; citra utuh
     (bandingkan HDL vs acuan PC per piksel); tampilan monitor (penanda 4 sudut + tepi 1 piksel, foto).
  3. Kecepatan: clock filter, Fmax dan slack terburuk, latensi (siklus dan ns), laju = N/C × f,
     waktu transfer PC dipisah.
  4. LE: total/kapasitas/persen + LE blok filter (per hierarki atau selisih kompilasi filter on/off).
  5. Tabel kontribusi anggota (nama, NRP, tanggung jawab, hasil, bukti).
- **Demo: Jumat 18 Des 2026, 13.00–16.00.** Tampilkan citra asli lalu hasil filter di monitor.
  Kumpulkan laporan + berkas proyek di myITS Classroom.

## Keputusan desain (sudah diimplementasi)
- Board: DE10-Lite, MAX 10 **10M50DAF484C7G**, Quartus Prime Lite.
- Citra **160×120, RGB444** (4 bit/kanal, sesuai DAC VGA board), diperbesar 4× ke **640×480 @ 60 Hz**.
- Target **merah**: R 10–15, G 0–5, B 0–5. **Biru**: R 0–5, G 0–5, B 10–15 (kotak ambang RGB).
- Abu-abu: `Y = (77R + 150G + 29B) >> 8` (bulat ke bawah), keluaran (Y,Y,Y).
- Ambang default (`THR_DEFAULT` di `rtl/image_loader.v`, 48'hAF0505_0505AF) **harus sama** dengan
  `TARGETS` di `python/fp_common.py`. Ambang bisa diubah saat berjalan lewat paket filter (0xC0).
- Filter pipeline 2 tahap, ditempatkan antara RAM dan VGA (diproses saat dibaca).
  SW0 = 1 filter aktif, 0 bypass (citra asli).
- UART 8N1 **2 Mbaud** (50 MHz / 25). RX di **Arduino IO0 = PIN_AB5**, TX di **IO1 = PIN_AB6**.
  Paket: jeda RX > 1 ms, lalu header 1 byte:
  - `0xA0` gambar: 19200 piksel × 2 byte `[0000 RRRR] [GGGG BBBB]`, alamat = y*160+x.
  - `0xC0` filter: 6 byte `{MIN,MAX}` = T1_R T1_G T1_B T2_R T2_G T2_B.
  - header lain diabaikan sampai jeda berikutnya.
  FPGA membalas `'O' 'K' checksum` (jumlah byte isi mod 256) setiap paket lengkap.
- RAM dual-port 19200×12 di M9K, isi awal `init_pattern.hex` (pola uji langsung tampil).
- Clock: parameter `USE_PLL` di `top_fp.v`.
  - `1`: IP ALTPLL **`pll_vga`** (file `quartus/pll_vga.v`) (inclk0 50 MHz → c0 25,175 MHz, port `locked`),
    seluruh rangkaian satu domain clock, `pix_tick` = 1.
  - `0` (dipakai sekarang, demi 2 Mbaud tepat): 50 MHz + clock enable `pix_tick` (aktif tiap 2 clock).
  - Reset = `KEY[0] & pll_locked`. CLKS_PER_BIT/TIMEOUT dihitung otomatis dari clock.
- MAX 10: RAM berisi awal butuh `INTERNAL_FLASH_UPDATE_MODE "SINGLE IMAGE WITH ERAM"`.
- LED: LEDR0 berkedip saat RX aktif, LEDR1 frame diterima, LEDR2 filter aktif.

## Struktur
```
rtl/      uart_rx, image_loader, frame_buffer, color_filter, vga_sync, top_fp
sim/      tb_color_filter.v (batas, latensi, laju), tb_system.v (UART bit demi bit → rekam VGA
          seperti monitor), pll_vga_stub.v (pengganti PLL khusus sim), sim_filter.do / sim_system.do (Questa)
python/   fp_common (model acuan), make_test_images, make_filter_vectors, prepare_image,
          compare_frame, send_image (pyserial)
quartus/  create_project.tcl (pin + setting), fp_filter_warna.sdc
data/     citra uji, hex, tabel_uji_batas.md
run_sim.sh / run_sim.bat   semua simulasi Icarus sekaligus
```

## Status terverifikasi (simulasi Icarus)
- Uji batas: 23/23 lulus.
- Latensi filter 2 siklus (40 ns @50 MHz). Laju: 50 Mpx/s (ce=1), 25 Mpx/s (ce=pix_tick).
- Citra utuh UART→VGA: **0 / 19200 piksel berbeda**, mode filter dan bypass, tanpa PLL dan dengan PLL (stub).

## Belum terverifikasi / risiko
- **Belum pernah dikompilasi di Quartus** (tidak tersedia di lingkungan sebelumnya):
  `create_project.tcl`, inisialisasi RAM via `$readmemh`, inferensi M9K, skrip `.do` Questa.
- Semua 38 pin di create_project.tcl sudah dicocokkan dengan Terasic DE10_LITE_Golden_Top.qsf (System CD v2.2.0): cocok semua. Salinan Golden Top ada di quartus/terasic/.
- Belum ada uji di board.

## Kondisi pengguna saat ini (2 Des 2026)
- **Sudah punya board DE10-Lite.** **Belum punya monitor VGA dan adaptor USB-TTL 3,3 V.**
  Punya ESP32 (3,3 V) yang bisa jadi jembatan USB-UART sementara. Jangan pakai Arduino Uno 5 V langsung.
- Ingin memakai **Quartus** dan **PLL**.

## Langkah berikutnya
1. Pasang driver USB-Blaster, buat proyek (`quartus_sh -t create_project.tcl`).
2. Buat IP `pll_vga` lewat IP Catalog → ALTPLL (langkah di README bagian B0).
3. Uji board dengan `pll_test` (LED: LEDR0 dari 50 MHz, LEDR1 dari PLL, LEDR9 = locked);
   set top-level ke `pll_test` sementara.
4. Compile `top_fp`: ambil Fmax/slack (domain clock PLL) dan LE (total + `u_filter`), lalu
   kompilasi kedua dengan `USE_FILTER=0`. Bantu perbaiki error compile pertama bila ada.
5. Opsional: SignalTap untuk data "dari board" tanpa monitor.
6. Setelah monitor/TTL ada: foto pola uji, `send_image.py`, demo.
7. Laporan nomor 1–5 dan tabel kontribusi. Ide pembagian: filter + acuan Python; VGA + memori; UART + loader; integrasi + timing/LE.

## Catatan untuk asisten
- Jangan memakai clock hasil bagi sebagai clock; pakai enable atau PLL.
- Setiap perubahan ambang/rumus harus diubah di HDL dan Python, lalu jalankan `run_sim`.
- Referensi GitHub yang pernah dibahas: Gowtham1729/Image-Processing (Basys3, filter + VGA),
  imuguruza/image_displayer (UART→RAM→VGA), nandland UART. Ingatkan pengguna mencantumkan
  sumber bila memakai kode orang lain.
