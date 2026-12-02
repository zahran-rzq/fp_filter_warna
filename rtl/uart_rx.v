// ============================================================
// uart_rx.v — Penerima UART 8N1 (8 data bit, tanpa parity, 1 stop bit)
//
// Cara kerja:
//   Saat diam, jalur RX bernilai 1. Satu byte dikirim sebagai:
//   start bit (0) | D0 D1 ... D7 (LSB dulu) | stop bit (1)
//   Setiap bit lamanya CLKS_PER_BIT clock. Penerima menunggu start bit,
//   lalu mencuplik tiap bit tepat di TENGAH-nya agar tahan terhadap
//   sedikit selisih baud rate.
//
//   CLKS_PER_BIT = f_clk / baud
//     50 MHz / 115200 = 434      50 MHz / 921600 = 54
// ============================================================
module uart_rx #(
    parameter CLKS_PER_BIT = 434
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,          // pin RX dari adaptor USB-TTL
    output reg  [7:0] data,        // byte yang diterima
    output reg        valid        // pulsa 1 clock saat byte baru siap
);
    // Sinkronisasi 2 flip-flop: rx berasal dari luar (asinkron)
    reg rx_s1 = 1'b1, rx_s2 = 1'b1;
    always @(posedge clk) begin
        rx_s1 <= rx;
        rx_s2 <= rx_s1;
    end

    localparam S_IDLE  = 2'd0,
               S_START = 2'd1,
               S_DATA  = 2'd2,
               S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= S_IDLE;
            clk_cnt <= 0;
            bit_idx <= 0;
            shift   <= 0;
            data    <= 0;
            valid   <= 1'b0;
        end else begin
            valid <= 1'b0;
            case (state)
                S_IDLE: begin
                    clk_cnt <= 0;
                    bit_idx <= 0;
                    if (rx_s2 == 1'b0)          // tepi turun = calon start bit
                        state <= S_START;
                end

                S_START: begin                   // tunggu ke tengah start bit
                    if (clk_cnt == (CLKS_PER_BIT/2) - 1) begin
                        clk_cnt <= 0;
                        if (rx_s2 == 1'b0) state <= S_DATA;  // start bit sah
                        else               state <= S_IDLE;  // cuma glitch
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end

                S_DATA: begin                    // cuplik di tengah tiap bit data
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt        <= 0;
                        shift[bit_idx] <= rx_s2;  // LSB diterima pertama
                        if (bit_idx == 3'd7) state <= S_STOP;
                        bit_idx <= bit_idx + 1'b1;
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end

                S_STOP: begin                    // tengah stop bit
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        state   <= S_IDLE;
                        if (rx_s2 == 1'b1) begin // stop bit sah -> byte diterima
                            data  <= shift;
                            valid <= 1'b1;
                        end
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end
            endcase
        end
    end
endmodule
