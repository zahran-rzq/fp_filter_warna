// ============================================================
// image_loader.v — Membaca paket UART: gambar (ke RAM) atau ambang filter
//
// Setiap paket diawali jeda > TIMEOUT clock (jalur RX diam), lalu 1 byte header:
//   0xA0 = paket GAMBAR : 19200 piksel x 2 byte
//            byte ke-1 : 0000 RRRR
//            byte ke-2 : GGGG BBBB
//          piksel berurutan dari kiri-atas, baris demi baris (alamat = y*IMG_W + x)
//   0xC0 = paket FILTER : 6 byte ambang  T1_R T1_G T1_B T2_R T2_G T2_B
//          tiap byte = {MIN[3:0], MAX[3:0]}  (lihat color_filter.v)
//   lain = diabaikan sampai jeda berikutnya (byte nyasar tidak merusak gambar)
//
// Setelah paket lengkap: pkt_done = 1 selama 1 clock, csum = jumlah semua
// byte isi paket (tanpa header) mod 256 -> dikirim balik ke PC bersama "OK".
// ============================================================
module image_loader #(
    parameter IMG_W   = 160,
    parameter IMG_H   = 120,
    parameter ADDR_W  = 15,
    parameter TIMEOUT = 50_000,
    parameter [47:0] THR_DEFAULT = 48'hAF0505_0505AF   // merah / biru
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire [7:0]        rx_data,
    input  wire              rx_valid,
    output reg               wr_en,
    output reg  [ADDR_W-1:0] wr_addr,
    output reg  [11:0]       wr_data,
    output reg               frame_done,  // 1 setelah satu gambar penuh diterima
    output reg  [47:0]       thr,         // ambang filter yang sedang berlaku
    output reg               pkt_done,    // pulsa 1 clock: paket lengkap diterima
    output reg  [7:0]        csum         // checksum isi paket terakhir
);
    localparam N_PIX   = IMG_W * IMG_H;
    localparam HDR_IMG = 8'hA0,
               HDR_THR = 8'hC0;

    localparam S_HDR  = 2'd0,   // menunggu header
               S_IMG  = 2'd1,   // menerima piksel
               S_THR  = 2'd2,   // menerima 6 byte ambang
               S_SKIP = 2'd3;   // abaikan sampai jeda berikutnya

    reg [1:0]        state;
    reg              phase;        // 0 = menunggu byte R, 1 = menunggu byte GB
    reg [3:0]        r_hold;
    reg [ADDR_W-1:0] ptr;          // alamat piksel berikutnya
    reg [2:0]        tcnt;         // jumlah byte ambang yang sudah masuk
    reg [47:0]       thr_buf;      // ambang ditampung dulu, dipakai setelah lengkap
    reg [19:0]       idle_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_HDR;
            phase      <= 1'b0;
            r_hold     <= 4'd0;
            ptr        <= 0;
            tcnt       <= 3'd0;
            thr_buf    <= 48'd0;
            thr        <= THR_DEFAULT;
            idle_cnt   <= 0;
            wr_en      <= 1'b0;
            wr_addr    <= 0;
            wr_data    <= 12'd0;
            frame_done <= 1'b0;
            pkt_done   <= 1'b0;
            csum       <= 8'd0;
        end else begin
            wr_en    <= 1'b0;
            pkt_done <= 1'b0;

            if (rx_valid) begin
                idle_cnt <= 0;
                case (state)
                    S_HDR: begin
                        phase <= 1'b0;
                        ptr   <= 0;
                        tcnt  <= 3'd0;
                        csum  <= 8'd0;
                        state <= (rx_data == HDR_IMG) ? S_IMG :
                                 (rx_data == HDR_THR) ? S_THR : S_SKIP;
                    end

                    S_IMG: begin
                        csum <= csum + rx_data;
                        if (phase == 1'b0) begin
                            r_hold <= rx_data[3:0];
                            phase  <= 1'b1;
                        end else begin
                            phase   <= 1'b0;
                            wr_en   <= 1'b1;
                            wr_addr <= ptr;
                            wr_data <= {r_hold, rx_data[7:4], rx_data[3:0]};
                            ptr     <= ptr + 1'b1;
                            if (ptr == 0) frame_done <= 1'b0;      // gambar baru dimulai
                            if (ptr == N_PIX - 1) begin
                                frame_done <= 1'b1;
                                pkt_done   <= 1'b1;
                                state      <= S_SKIP;
                            end
                        end
                    end

                    S_THR: begin
                        csum    <= csum + rx_data;
                        thr_buf <= {thr_buf[39:0], rx_data};      // byte pertama ke bit teratas
                        tcnt    <= tcnt + 1'b1;
                        if (tcnt == 3'd5) begin
                            thr      <= {thr_buf[39:0], rx_data};
                            pkt_done <= 1'b1;
                            state    <= S_SKIP;
                        end
                    end

                    default: ;                                     // S_SKIP
                endcase
            end else if (idle_cnt < TIMEOUT) begin
                idle_cnt <= idle_cnt + 1'b1;
            end else begin
                state <= S_HDR;                                    // jalur diam -> siap paket baru
            end
        end
    end
endmodule
