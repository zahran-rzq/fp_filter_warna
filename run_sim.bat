@echo off
REM Jalankan semua simulasi (Windows). Perlu: Python + pillow, Icarus Verilog di PATH.
REM Pemakaian: run_sim.bat [foto.jpg]
setlocal
cd /d "%~dp0python"
python make_test_images.py || goto :err
python make_filter_vectors.py || goto :err
if "%~1"=="" (python prepare_image.py ..\data\sample_scene.hex) else (python prepare_image.py "%~1")
if errorlevel 1 goto :err

cd ..\sim
echo.
echo ===== Blok filter: batas, latensi, laju =====
iverilog -g2012 -o tb_filter tb_color_filter.v ..\rtl\color_filter.v || goto :err
vvp -n tb_filter > log_filter.txt
type log_filter.txt

echo.
echo ===== Sistem lengkap, filter aktif (+/- 30 detik) =====
iverilog -g2012 -o tb_sys tb_system.v ..\rtl\uart_rx.v ..\rtl\uart_tx.v ..\rtl\image_loader.v ..\rtl\frame_buffer.v ..\rtl\color_filter.v ..\rtl\vga_sync.v ..\rtl\top_fp.v || goto :err
vvp -n tb_sys
echo ===== Sistem lengkap, bypass =====
iverilog -g2012 -DBYPASS -o tb_sys_bp tb_system.v ..\rtl\uart_rx.v ..\rtl\uart_tx.v ..\rtl\image_loader.v ..\rtl\frame_buffer.v ..\rtl\color_filter.v ..\rtl\vga_sync.v ..\rtl\top_fp.v || goto :err
vvp -n tb_sys_bp

cd ..\python
echo.
echo ===== Pengujian citra utuh =====
python compare_frame.py
python compare_frame.py --bypass
goto :eof
:err
echo Terjadi kesalahan.
exit /b 1
