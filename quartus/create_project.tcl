# ============================================================
# create_project.tcl — Membuat proyek Quartus untuk Final Project
#
# Cara pakai (dari folder quartus/):
#   quartus_sh -t create_project.tcl
# lalu buka fp_filter_warna.qpf di Quartus dan klik Compile.
# (Atau di GUI Quartus: Tools > Tcl Scripts... jalankan file ini.)
# ============================================================
package require ::quartus::project

set proj fp_filter_warna
project_new $proj -overwrite

# ---- Device ----
set_global_assignment -name FAMILY "MAX 10"
set_global_assignment -name DEVICE 10M50DAF484C7G
set_global_assignment -name TOP_LEVEL_ENTITY top_fp

# ---- Berkas sumber ----
foreach f {uart_rx uart_tx image_loader frame_buffer color_filter vga_sync top_fp} {
    set_global_assignment -name VERILOG_FILE ../rtl/$f.v
}
set_global_assignment -name VERILOG_FILE pll_vga.v   ;# PLL hanya untuk Quartus (simulasi pakai sim/pll_vga_stub.v)
set_global_assignment -name SDC_FILE fp_filter_warna.sdc

# Pola tes sebagai isi awal RAM (langsung tampil setelah FPGA diprogram)
file copy -force ../data/init_pattern.hex init_pattern.hex
# MAX 10: isi awal RAM (M9K) hanya didukung pada mode konfigurasi ini
set_global_assignment -name INTERNAL_FLASH_UPDATE_MODE "SINGLE IMAGE WITH ERAM"

# ---- Pin: clock, tombol, switch ----
set_location_assignment PIN_P11 -to MAX10_CLK1_50
set_location_assignment PIN_B8  -to KEY[0]
set_location_assignment PIN_A7  -to KEY[1]
set sw_pins {PIN_C10 PIN_C11 PIN_D12 PIN_C12 PIN_A12 PIN_B12 PIN_A13 PIN_A14 PIN_B14 PIN_F15}
for {set i 0} {$i < 10} {incr i} {
    set_location_assignment [lindex $sw_pins $i] -to SW[$i]
}

# ---- Pin: LED ----
set led_pins {PIN_A8 PIN_A9 PIN_A10 PIN_B10 PIN_D13 PIN_C13 PIN_E14 PIN_D14 PIN_A11 PIN_B11}
for {set i 0} {$i < 10} {incr i} {
    set_location_assignment [lindex $led_pins $i] -to LEDR[$i]
}

# ---- Pin: UART RX = Arduino IO0 (RXD) ----
set_location_assignment PIN_AB5 -to UART_RXD
set_instance_assignment -name WEAK_PULL_UP_RESISTOR ON -to UART_RXD
# ---- Pin: UART TX = Arduino IO1 (TXD), balasan "OK" + checksum ----
set_location_assignment PIN_AB6 -to UART_TXD

# ---- Pin: VGA ----
set_location_assignment PIN_AA1 -to VGA_R[0]
set_location_assignment PIN_V1  -to VGA_R[1]
set_location_assignment PIN_Y2  -to VGA_R[2]
set_location_assignment PIN_Y1  -to VGA_R[3]
set_location_assignment PIN_W1  -to VGA_G[0]
set_location_assignment PIN_T2  -to VGA_G[1]
set_location_assignment PIN_R2  -to VGA_G[2]
set_location_assignment PIN_R1  -to VGA_G[3]
set_location_assignment PIN_P1  -to VGA_B[0]
set_location_assignment PIN_T1  -to VGA_B[1]
set_location_assignment PIN_P4  -to VGA_B[2]
set_location_assignment PIN_N2  -to VGA_B[3]
set_location_assignment PIN_N3  -to VGA_HS
set_location_assignment PIN_N1  -to VGA_VS

# ---- I/O standard ----
set_instance_assignment -name IO_STANDARD "3.3 V SCHMITT TRIGGER" -to KEY[*]
foreach p {MAX10_CLK1_50 SW[*] LEDR[*] UART_RXD UART_TXD VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS} {
    set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to $p
}

# ---- Untuk laporan nomor 4 (estimasi LE filter) ----
# Kompilasi kedua: ubah 1 -> 0, compile ulang, bandingkan jumlah LE.
set_parameter -name USE_FILTER 1

# Clock: 1 = pakai PLL (buat dulu IP 'pll_vga' lewat IP Catalog, lihat README)
#        0 = tanpa PLL, 50 MHz + pix_tick
set_parameter -name USE_PLL 0

project_close
puts "Proyek $proj dibuat. Buka $proj.qpf lalu Compile."
