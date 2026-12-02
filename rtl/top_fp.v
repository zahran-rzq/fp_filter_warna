// ============================================================
// top_fp.v — Top-level Final Project: Filter Warna Citra pada FPGA
// Board: Terasic DE10-Lite (MAX 10 10M50DAF484C7G)
//
// Alur: PC --UART--> uart_rx -> image_loader -> frame_buffer (RAM)
//       -> color_filter -> register output -> VGA 640x480 @ 60 Hz
//
// Kendali:
//   KEY0   : reset (isi RAM tidak terhapus)
//   SW0    : 1 = filter aktif, 0 = citra asli (bypass)
//   LEDR0  : berkedip (~5 Hz) selama byte UART masuk, padam saat diam
//   LEDR1  : 1 = satu gambar penuh sudah diterima
//   LEDR2  : 1 = filter aktif
//
// UART RX: pin Arduino IO0 (RXD) <- TX adaptor USB-TTL 3,3 V. GND bersama!
// UART TX: pin Arduino IO1 (TXD) -> RX adaptor. Setelah gambar lengkap,
//          FPGA membalas 3 byte: 'O' 'K' checksum.
//
// Citra 160x120 RGB444 diperbesar 4x (tiap piksel citra = blok 4x4 di monitor).
//
// Penjajaran pipeline (semua bergerak tiap pix_tick, 25 MHz):
//   tick n   : counter VGA = (h,v), alamat RAM dihitung
//   tick n+1 : RAM keluarkan piksel (h,v)
//   tick n+2 : filter tahap 1
//   tick n+3 : filter tahap 2
//   tick n+4 : register pin VGA
// Sinyal HSYNC/VSYNC/video_on ditunda 3 tick lewat shift register
// agar tetap sejajar dengan data piksel.
// ============================================================
module top_fp #(
    parameter USE_PLL      = 1,        // 1 = clock dari PLL 25,175 MHz (IP pll_vga)
                                       // 0 = clock 50 MHz + pix_tick (tanpa PLL)
    parameter BAUD         = 2_000_000, // 50 MHz / 2 Mbaud = 25 clock per bit, tepat (USE_PLL = 0)
    parameter CLKS_PER_BIT = 0,        // 0 = hitung otomatis dari clock & BAUD
    parameter TIMEOUT      = 0,        // 0 = otomatis 1 ms (jeda = awal frame baru)
    parameter USE_FILTER   = 1,        // 0 = filter dibuang (untuk banding LE)
    parameter INIT_FILE    = "init_pattern.hex"  // isi awal RAM (pola tes)
)(
    input  wire       MAX10_CLK1_50,
    input  wire [1:0] KEY,
    input  wire [9:0] SW,
    input  wire       UART_RXD,
    output wire       UART_TXD,        // balasan ke PC: "OK" + checksum
    output wire [9:0] LEDR,
    output reg  [3:0] VGA_R,
    output reg  [3:0] VGA_G,
    output reg  [3:0] VGA_B,
    output reg        VGA_HS,
    output reg        VGA_VS
);
    localparam IMG_W  = 160;
    localparam IMG_H  = 120;
    localparam ADDR_W = 15;            // 2^15 = 32768 >= 19200

    // ---------------- Clock ----------------
    // USE_PLL = 1 : PLL membuat 25,175 MHz (pixel clock VGA standar) dari 50 MHz.
    //               Seluruh rangkaian berjalan di clock ini, pix_tick selalu 1.
    // USE_PLL = 0 : seluruh rangkaian di 50 MHz, pix_tick aktif tiap 2 clock (25 MHz).
    localparam CLK_HZ = USE_PLL ? 25_175_000 : 50_000_000;
    localparam CPB    = (CLKS_PER_BIT != 0) ? CLKS_PER_BIT : CLK_HZ / BAUD; // 2 Mbaud: 25 (50 MHz)
    localparam TOUT   = (TIMEOUT != 0)      ? TIMEOUT      : CLK_HZ / 1000;

    wire clk;
    wire pll_locked;
    wire pix_tick;

    generate
        if (USE_PLL) begin : g_pll
            // IP ALTPLL dibuat lewat IP Catalog, nama modul: pll_vga
            //   inclk0 = 50 MHz, c0 = 25,175 MHz, dengan keluaran 'locked'
            pll_vga u_pll (
                .inclk0 (MAX10_CLK1_50),
                .c0     (clk),
                .locked (pll_locked)
            );
            assign pix_tick = 1'b1;
        end else begin : g_nopll
            assign clk        = MAX10_CLK1_50;
            assign pll_locked = 1'b1;
            reg tick;
            always @(posedge clk or negedge KEY[0])
                if (!KEY[0]) tick <= 1'b0;
                else         tick <= ~tick;
            assign pix_tick = tick;
        end
    endgenerate

    // Reset aktif selama KEY0 ditekan ATAU PLL belum stabil (locked = 0)
    wire rst_n = KEY[0] & pll_locked;

    // ---------------- UART -> RAM ----------------
    wire [7:0] rx_data;
    wire       rx_valid;

    uart_rx #(.CLKS_PER_BIT(CPB)) u_rx (
        .clk(clk), .rst_n(rst_n), .rx(UART_RXD),
        .data(rx_data), .valid(rx_valid)
    );

    wire              wr_en;
    wire [ADDR_W-1:0] wr_addr;
    wire [11:0]       wr_data;
    wire              frame_done;

    image_loader #(.IMG_W(IMG_W), .IMG_H(IMG_H), .ADDR_W(ADDR_W),
                   .TIMEOUT(TOUT)) u_loader (
        .clk(clk), .rst_n(rst_n),
        .rx_data(rx_data), .rx_valid(rx_valid),
        .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data),
        .frame_done(frame_done)
    );

    // ---------------- Balasan UART: "O" "K" checksum ----------------
    // checksum = jumlah semua byte piksel yang ditulis ke RAM (mod 256),
    // dihitung ulang dari nol setiap piksel alamat 0 ditulis (frame baru).
    // PC menghitung hal yang sama -> jika cocok, semua data sampai utuh.
    reg  [7:0] csum;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)       csum <= 8'd0;
        else if (wr_en)   csum <= (wr_addr == 0 ? 8'd0 : csum)
                                  + {4'd0, wr_data[11:8]} + wr_data[7:0];

    reg        done_d;     // untuk mendeteksi tepi naik frame_done
    reg  [1:0] tx_idx;     // 0 = diam, 1..3 = byte ke-berapa yang dikirim
    reg        tx_start;
    reg  [7:0] tx_byte;
    wire       tx_busy;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done_d <= 1'b0; tx_idx <= 2'd0; tx_start <= 1'b0; tx_byte <= 8'd0;
        end else begin
            done_d   <= frame_done;
            tx_start <= 1'b0;
            if (frame_done & ~done_d)
                tx_idx <= 2'd1;                      // gambar lengkap -> mulai balas
            else if (tx_idx != 0 && !tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_byte  <= (tx_idx == 1) ? "O" : (tx_idx == 2) ? "K" : csum;
                tx_idx   <= (tx_idx == 3) ? 2'd0 : tx_idx + 1'b1;
            end
        end
    end

    uart_tx #(.CLKS_PER_BIT(CPB)) u_tx (
        .clk(clk), .rst_n(rst_n), .start(tx_start), .data(tx_byte),
        .tx(UART_TXD), .busy(tx_busy)
    );

    // ---------------- Timing VGA ----------------
    wire [9:0] h_count, v_count;
    wire       hsync, vsync, video_on;

    vga_sync u_sync (
        .clk(clk), .rst_n(rst_n), .pix_tick(pix_tick),
        .h_count(h_count), .v_count(v_count),
        .hsync(hsync), .vsync(vsync), .video_on(video_on)
    );

    // alamat citra: (v/4)*160 + (h/4)
    wire [7:0]        img_x   = h_count[9:2];
    wire [6:0]        img_y   = v_count[8:2];
    wire [ADDR_W-1:0] rd_addr = video_on ? (img_y * IMG_W + img_x) : {ADDR_W{1'b0}};

    // ---------------- Frame buffer ----------------
    wire [11:0] ram_rgb;

    frame_buffer #(.DEPTH(IMG_W*IMG_H), .ADDR_W(ADDR_W),
                   .INIT_FILE(INIT_FILE)) u_fb (
        .clk(clk),
        .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data),
        .rd_ce(pix_tick), .rd_addr(rd_addr), .rd_data(ram_rgb)
    );

    // ---------------- Penunda sinyal kendali (3 tick) ----------------
    reg [2:0] d1, d2, d3;   // {hsync, vsync, video_on}
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            d1 <= 3'b110; d2 <= 3'b110; d3 <= 3'b110;
        end else if (pix_tick) begin
            d1 <= {hsync, vsync, video_on};
            d2 <= d1;
            d3 <= d2;
        end
    end

    // ---------------- Filter warna ----------------
    wire [11:0] flt_rgb;
    wire        flt_valid, flt_match;
    wire        filter_on = SW[0];

    generate
        if (USE_FILTER) begin : g_filter
            color_filter u_filter (
                .clk(clk), .rst_n(rst_n), .ce(pix_tick),
                .bypass(~filter_on),
                .in_valid(d1[0]), .in_rgb(ram_rgb),
                .out_valid(flt_valid), .out_rgb(flt_rgb), .out_match(flt_match)
            );
        end else begin : g_nofilter
            // Hanya penunda 2 tahap, tanpa logika filter (untuk estimasi LE)
            reg [11:0] p1, p2;
            always @(posedge clk) if (pix_tick) begin p1 <= ram_rgb; p2 <= p1; end
            assign flt_rgb   = p2;
            assign flt_valid = d3[0];
            assign flt_match = 1'b1;
        end
    endgenerate

    // ---------------- Register pin VGA ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            {VGA_R, VGA_G, VGA_B} <= 12'h000;
            VGA_HS <= 1'b1;
            VGA_VS <= 1'b1;
        end else if (pix_tick) begin
            VGA_HS <= d3[2];
            VGA_VS <= d3[1];
            {VGA_R, VGA_G, VGA_B} <= d3[0] ? flt_rgb : 12'h000;  // blanking = hitam
        end
    end

    // ---------------- LED status ----------------
    reg [21:0] rx_led_cnt;   // perpanjang pulsa agar kedipnya terlihat
    always @(posedge clk or negedge rst_n)
        if (!rst_n)            rx_led_cnt <= 0;
        else if (rx_valid)     rx_led_cnt <= {22{1'b1}};
        else if (rx_led_cnt)   rx_led_cnt <= rx_led_cnt - 1'b1;

    // byte datang tiap ~87 us, jadi pulsa per byte menyatu jadi nyala terus;
    // rx_cnt[10] berganti tiap 1024 byte (~89 ms @115200) -> kedip ~5-6 Hz saat menerima
    reg [10:0] rx_cnt;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)        rx_cnt <= 0;
        else if (rx_valid) rx_cnt <= rx_cnt + 1'b1;

    assign LEDR[0]   = (|rx_led_cnt) & ~rx_cnt[10];  // langsung nyala di byte pertama
    assign LEDR[1]   = frame_done;
    assign LEDR[2]   = filter_on;
    assign LEDR[9:3] = 7'd0;

endmodule
