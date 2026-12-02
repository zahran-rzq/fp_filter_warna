# ============================================================
# sim_system.do — Simulasi sistem lengkap (UART -> RAM -> filter -> VGA)
# Cara pakai di Questa (folder kerja = folder sim):
#   do sim_system.do            -> filter aktif, tulis vga_capture.txt
#   do sim_system.do bypass     -> citra asli, tulis vga_capture_bypass.txt
# Butuh ../data/input.hex (dibuat oleh python/prepare_image.py).
# Simulasi ini panjang (~7,5 juta clock): beberapa menit di Questa Starter.
# Setelah selesai, jalankan: python ../python/compare_frame.py [--bypass]
# ============================================================
transcript on
if {[file exists work]} { vdel -lib work -all }
vlib work
vmap work work

set defs ""
if {$argc >= 1 && $1 == "bypass"} { set defs "+define+BYPASS" }

vlog ../rtl/uart_rx.v ../rtl/uart_tx.v ../rtl/image_loader.v ../rtl/frame_buffer.v \
     ../rtl/color_filter.v ../rtl/vga_sync.v ../rtl/top_fp.v
eval vlog $defs tb_system.v

vsim -voptargs=+acc -onfinish stop work.tb_system

add wave -divider "UART"
add wave            sim:/tb_system/rxd
add wave            sim:/tb_system/dut/rx_valid
add wave -radix hex sim:/tb_system/dut/rx_data
add wave -divider "Tulis RAM"
add wave                 sim:/tb_system/dut/wr_en
add wave -radix unsigned sim:/tb_system/dut/wr_addr
add wave -radix hex      sim:/tb_system/dut/wr_data
add wave                 sim:/tb_system/dut/frame_done
add wave -divider "VGA"
add wave -radix unsigned sim:/tb_system/dut/h_count
add wave -radix unsigned sim:/tb_system/dut/v_count
add wave                 sim:/tb_system/HS
add wave                 sim:/tb_system/VS
add wave -radix unsigned sim:/tb_system/R
add wave -radix unsigned sim:/tb_system/G
add wave -radix unsigned sim:/tb_system/B

run -all
wave zoom full
