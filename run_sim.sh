#!/usr/bin/env bash
# Jalankan semua simulasi (Linux/macOS/WSL/Git Bash).
# Perlu: python3 + pillow, iverilog.   Pemakaian: ./run_sim.sh [foto.jpg]
set -e
cd "$(dirname "$0")/python"
python3 make_test_images.py
python3 make_filter_vectors.py
python3 prepare_image.py "${1:-../data/sample_scene.hex}"

cd ../sim
echo; echo "===== Blok filter: batas, latensi, laju ====="
iverilog -g2012 -o tb_filter tb_color_filter.v ../rtl/color_filter.v
vvp -n tb_filter | tee log_filter.txt

echo; echo "===== Sistem lengkap, filter aktif (+/- 30 detik) ====="
iverilog -g2012 -o tb_sys tb_system.v ../rtl/*.v
vvp -n tb_sys
echo; echo "===== Sistem lengkap, bypass / citra asli ====="
iverilog -g2012 -DBYPASS -o tb_sys_bp tb_system.v ../rtl/*.v
vvp -n tb_sys_bp

cd ../python
echo; echo "===== Pengujian citra utuh ====="
python3 compare_frame.py | tee ../sim/log_citra_utuh.txt
python3 compare_frame.py --bypass | tee -a ../sim/log_citra_utuh.txt
