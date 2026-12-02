# ============================================================
# sim_filter.do — Simulasi blok filter di Questa / ModelSim
# Cara pakai di Questa:
#   File > Change Directory... pilih folder sim
#   lalu di jendela Transcript ketik:  do sim_filter.do
# ============================================================
transcript on
if {[file exists work]} { vdel -lib work -all }
vlib work
vmap work work

vlog ../rtl/color_filter.v tb_color_filter.v

# -onfinish stop : jangan tutup simulasi saat $finish, agar waveform tetap bisa dilihat
vsim -voptargs=+acc -onfinish stop work.tb_color_filter

add wave -divider "Masukan"
add wave            sim:/tb_color_filter/clk
add wave            sim:/tb_color_filter/ce
add wave            sim:/tb_color_filter/bypass
add wave            sim:/tb_color_filter/in_valid
add wave -radix hex sim:/tb_color_filter/in_rgb
add wave -divider "Tahap 1 (deteksi + luminansi)"
add wave                 sim:/tb_color_filter/dut/hit1
add wave                 sim:/tb_color_filter/dut/hit2
add wave -radix unsigned sim:/tb_color_filter/dut/lum_sum
add wave                 sim:/tb_color_filter/dut/s1_valid
add wave                 sim:/tb_color_filter/dut/s1_keep
add wave -radix unsigned sim:/tb_color_filter/dut/s1_gray
add wave -divider "Keluaran"
add wave            sim:/tb_color_filter/out_valid
add wave            sim:/tb_color_filter/out_match
add wave -radix hex sim:/tb_color_filter/out_rgb

run -all
wave zoom full
