// pll_vga_stub.v — PENGGANTI PLL KHUSUS SIMULASI (jangan dimasukkan ke Quartus).
// Meneruskan clock masukan apa adanya; 'locked' naik setelah 20 siklus,
// meniru PLL yang butuh waktu untuk stabil.
`timescale 1ns/1ps
module pll_vga (input wire inclk0, output wire c0, output reg locked = 1'b0);
    assign c0 = inclk0;
    integer n = 0;
    always @(posedge inclk0) begin
        n = n + 1;
        if (n == 20) locked <= 1'b1;
    end
endmodule
