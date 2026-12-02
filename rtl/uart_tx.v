// ============================================================
// uart_tx.v — Pengirim UART 8N1 (pasangan uart_rx.v)
//
// Beri pulsa 'start' 1 clock bersama 'data' saat busy = 0.
// Bentuk di jalur TX: start bit (0) | D0..D7 (LSB dulu) | stop bit (1)
// Tiap bit ditahan CLKS_PER_BIT clock. Saat diam, tx = 1.
// ============================================================
module uart_tx #(
    parameter CLKS_PER_BIT = 434
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx,
    output wire       busy
);
    reg [9:0]  frame;      // {stop, data[7:0], start} digeser keluar dari bit 0
    reg [3:0]  bits_left;  // sisa bit yang harus dikirim (10 -> 0)
    reg [15:0] clk_cnt;

    assign busy = (bits_left != 0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx        <= 1'b1;
            frame     <= 10'h3FF;
            bits_left <= 0;
            clk_cnt   <= 0;
        end else if (!busy) begin
            if (start) begin
                frame     <= {1'b1, data, 1'b0};
                bits_left <= 4'd10;
                clk_cnt   <= 0;
                tx        <= 1'b0;          // start bit langsung keluar
            end
        end else if (clk_cnt == CLKS_PER_BIT - 1) begin
            clk_cnt   <= 0;
            frame     <= {1'b1, frame[9:1]};
            bits_left <= bits_left - 1'b1;
            tx        <= frame[1];          // bit berikutnya (stop=1 setelah habis)
        end else begin
            clk_cnt <= clk_cnt + 1'b1;
        end
    end
endmodule
