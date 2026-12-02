# Batasan timing.
# USE_PLL = 1: seluruh rangkaian berjalan di clock keluaran PLL (25,175 MHz).
# USE_PLL = 0: seluruh rangkaian di 50 MHz dengan clock enable 25 MHz (pix_tick).
create_clock -name clk50 -period 20.000 [get_ports MAX10_CLK1_50]
# Clock keluaran PLL (25,175 MHz) dibuat otomatis dari pengaturan IP pll_vga
derive_pll_clocks
derive_clock_uncertainty

# Input/output asinkron atau lambat (tombol, switch, UART, LED, VGA)
set_false_path -from [get_ports {KEY[*] SW[*] UART_RXD}]
set_false_path -to   [get_ports {LEDR[*] UART_TXD VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS}]
