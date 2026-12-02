// ============================================================
// image_loader.v — Merakit byte UART menjadi piksel lalu menulis ke RAM
//
// Protokol (2 byte per piksel, RGB444):
//   byte ke-1 : 0000 RRRR
//   byte ke-2 : GGGG BBBB
// Piksel dikirim berurutan dari kiri-atas, baris demi baris
// (alamat = y*IMG_W + x).
//
// Sinkronisasi frame: jika jalur RX diam lebih dari TIMEOUT clock
// (default 50.000 = 1 ms @ 50 MHz), alamat tulis kembali ke 0.
// Jadi PC cukup diam sebentar sebelum mengirim gambar baru.
// ============================================================
module image_loader #(
    parameter IMG_W   = 160,
    parameter IMG_H   = 120,
    parameter ADDR_W  = 15,
    parameter TIMEOUT = 50_000
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire [7:0]        rx_data,
    input  wire              rx_valid,
    output reg               wr_en,
    output reg  [ADDR_W-1:0] wr_addr,
    output reg  [11:0]       wr_data,
    output reg               frame_done   // 1 setelah satu gambar penuh diterima
);
    localparam N_PIX = IMG_W * IMG_H;

    reg              phase;        // 0 = menunggu byte R, 1 = menunggu byte GB
    reg [3:0]        r_hold;
    reg [ADDR_W-1:0] ptr;          // alamat piksel berikutnya
    reg [19:0]       idle_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase      <= 1'b0;
            r_hold     <= 4'd0;
            ptr        <= 0;
            idle_cnt   <= 0;
            wr_en      <= 1'b0;
            wr_addr    <= 0;
            wr_data    <= 12'd0;
            frame_done <= 1'b0;
        end else begin
            wr_en <= 1'b0;

            if (rx_valid) begin
                idle_cnt <= 0;
                if (phase == 1'b0) begin
                    r_hold <= rx_data[3:0];
                    phase  <= 1'b1;
                end else begin
                    phase <= 1'b0;
                    if (ptr < N_PIX) begin
                        wr_en   <= 1'b1;
                        wr_addr <= ptr;
                        wr_data <= {r_hold, rx_data[7:4], rx_data[3:0]};
                        ptr     <= ptr + 1'b1;
                        if (ptr == N_PIX - 1) frame_done <= 1'b1;
                        else if (ptr == 0)    frame_done <= 1'b0; // gambar baru dimulai
                    end
                end
            end else if (idle_cnt < TIMEOUT) begin
                idle_cnt <= idle_cnt + 1'b1;
            end else begin
                // jalur diam cukup lama -> siap menerima frame baru
                phase <= 1'b0;
                ptr   <= 0;
            end
        end
    end
endmodule
