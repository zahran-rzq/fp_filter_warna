// ============================================================
// tb_system.v — Simulasi sistem lengkap (pengujian 2 "citra utuh")
//
//   1. Kirim ../data/input.hex bit demi bit lewat pin UART_RXD
//      (persis seperti adaptor USB-TTL, tapi baud dipercepat agar simulasi cepat)
//   2. Tunggu satu gambar penuh diterima
//   3. Rekam satu frame dari pin VGA seperti cara monitor membaca:
//      baris aktif dihitung dari tepi naik VSYNC + back porch 33 baris,
//      piksel aktif dihitung dari tepi naik HSYNC + back porch 48 piksel.
//   4. Tulis vga_capture.txt (atau vga_capture_bypass.txt) -> dibandingkan
//      dengan acuan oleh python/compare_frame.py
//
// Jalankan dari folder sim/ :
//   iverilog -g2012 -o tb_sys tb_system.v ../rtl/*.v && vvp tb_sys
//   iverilog -g2012 -DBYPASS -o tb_sys_bp tb_system.v ../rtl/*.v && vvp tb_sys_bp
// ============================================================
`timescale 1ns/1ps
// Default simulasi tanpa PLL (IP PLL Altera tidak tersedia di Icarus).
// -DTB_USE_PLL dipakai bersama sim/pll_vga_stub.v untuk menguji jalur PLL.
`ifdef TB_USE_PLL
  `define PLL_MODE 1
`else
  `define PLL_MODE 0
`endif
module tb_system;
    localparam CPB = 16;                 // clock per bit UART (dipercepat untuk simulasi)
    localparam NPIX = 160 * 120;

    reg clk = 0;
    always #10 clk = ~clk;               // 50 MHz

    reg  [1:0] KEY = 2'b00;
    reg  [9:0] SW  = 10'd0;
    reg        rxd = 1'b1;
    wire [9:0] LEDR;
    wire [3:0] R, G, B;
    wire       HS, VS;
    wire       txd;

    top_fp #(.USE_PLL(`PLL_MODE), .CLKS_PER_BIT(CPB), .TIMEOUT(2000), .INIT_FILE("")) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .UART_RXD(rxd), .UART_TXD(txd),
        .LEDR(LEDR), .VGA_R(R), .VGA_G(G), .VGA_B(B), .VGA_HS(HS), .VGA_VS(VS)
    );

    // ---------------- penerima balasan FPGA (seperti PC) ----------------
    // Tiap paket harus dibalas 'O' 'K' checksum, checksum = jumlah byte isi paket mod 256
    wire [7:0] reply;
    wire       reply_v;
    uart_rx #(.CLKS_PER_BIT(CPB)) u_pc_rx (
        .clk(clk), .rst_n(KEY[0]), .rx(txd), .data(reply), .valid(reply_v)
    );
    reg [7:0] csum_pc = 0;
    integer   n_reply = 0;
    always @(posedge clk) if (reply_v) begin
        case (n_reply % 3)
            0: $display("Balasan FPGA byte 1: %s (harus O) %s", reply, reply == "O" ? "LULUS" : "GAGAL");
            1: $display("Balasan FPGA byte 2: %s (harus K) %s", reply, reply == "K" ? "LULUS" : "GAGAL");
            2: $display("Balasan FPGA checksum: FPGA=%02h PC=%02h %s", reply, csum_pc,
                        reply == csum_pc ? "LULUS" : "GAGAL");
        endcase
        n_reply = n_reply + 1;
    end

    // ---------------- pengirim UART (seperti PC) ----------------
    task send_byte(input [7:0] b);
        integer j;
        begin
            rxd = 1'b0; repeat (CPB) @(posedge clk);          // start bit
            for (j = 0; j < 8; j = j + 1) begin
                rxd = b[j]; repeat (CPB) @(posedge clk);      // data, LSB dulu
            end
            rxd = 1'b1; repeat (CPB) @(posedge clk);          // stop bit
        end
    endtask

    // paket ambang: header 0xC0 + 6 byte, lalu tunggu balasan selesai + jeda (> TIMEOUT)
    task send_thr(input [47:0] t);
        integer k, n0;
        begin
            n0 = n_reply; csum_pc = 0;
            send_byte(8'hC0);
            for (k = 5; k >= 0; k = k - 1) begin
                send_byte(t[k*8 +: 8]);
                csum_pc = csum_pc + t[k*8 +: 8];
            end
            wait (n_reply == n0 + 3);
            repeat (3000) @(posedge clk);
            $display("Ambang di FPGA = %h (dikirim %h) %s", dut.thr, t, dut.thr === t ? "LULUS" : "GAGAL");
        end
    endtask

    reg [11:0] img [0:NPIX-1];
    integer p;

    // ---------------- perekam frame (seperti monitor) ----------------
    integer fd, x, y, nsamp, hs_rises, since_hs;
    reg hs_d = 1, vs_d = 1, armed = 0, capturing = 0;

    initial begin
`ifdef BYPASS
        SW[0] = 1'b0;   fd = $fopen("vga_capture_bypass.txt", "w");
`else
        SW[0] = 1'b1;   fd = $fopen("vga_capture.txt", "w");
`endif
        $readmemh("../data/input.hex", img);
        repeat (5) @(posedge clk);
        KEY = 2'b11;
        repeat (10) @(posedge clk);

        // ---- paket filter: ambang kustom, lalu kembali ke default (acuan = default) ----
        $display("Paket filter 0xC0: ambang kustom hijau/putih ...");
        send_thr(48'h05AF05_FFFFFF);
        $display("Paket filter 0xC0: kembali ke merah/biru ...");
        send_thr(48'hAF0505_0505AF);

        // ---- header tak dikenal harus diabaikan (tanpa balasan, RAM tidak ditulis) ----
        p = n_reply;
        send_byte(8'h55); send_byte(8'h01); send_byte(8'h23);
        repeat (3000) @(posedge clk);
        $display("Header 0x55 diabaikan: %s", (n_reply == p && dut.u_loader.state == 0) ? "LULUS" : "GAGAL");

        $display("Mengirim header 0xA0 + %0d piksel lewat UART ...", NPIX);
        csum_pc = 0;
        send_byte(8'hA0);
        for (p = 0; p < NPIX; p = p + 1) begin
            send_byte({4'b0000, img[p][11:8]});
            send_byte(img[p][7:0]);
            csum_pc = csum_pc + img[p][11:8] + img[p][7:0];
            if (p % 4800 == 4799) $display("  %0d%%", (p + 1) * 100 / NPIX);
        end
        wait (LEDR[1] == 1'b1);
        $display("Gambar diterima (LEDR1 = frame_done). Merekam satu frame VGA ...");
        armed = 1;
    end

    // sampel pin VGA sekali per piksel, setengah clock setelah pin diperbarui:
    //   tanpa PLL : di tepi turun saat pix_tick = 0 (pin berubah tiap 2 clock)
    //   dengan PLL: di setiap tepi turun (pin berubah tiap clock)
    always @(negedge clk) if (`PLL_MODE || !dut.pix_tick) begin
        // VSYNC naik -> mulai hitung baris
        if (armed && !capturing && VS && !vs_d) begin
            capturing = 1; hs_rises = 0; nsamp = 0;
        end
        if (capturing) begin
            if (HS && !hs_d) begin hs_rises = hs_rises + 1; since_hs = 0; end
            else since_hs = since_hs + 1;
            y = hs_rises - 33;          // back porch vertikal 33 baris
            x = since_hs - 48;          // back porch horizontal 48 piksel
            if (y >= 0 && y < 480 && x >= 0 && x < 640) begin
                $fwrite(fd, "%0d %0d %0d\n", R, G, B);
                nsamp = nsamp + 1;
                if (nsamp == 640 * 480) begin
                    $fclose(fd);
                    $display("Selesai: %0d piksel direkam.", nsamp);
                    $finish;
                end
            end
        end
        hs_d = HS; vs_d = VS;
    end

    // pengaman agar simulasi tidak berjalan selamanya
    initial begin
        #400_000_000;
        $display("TIMEOUT simulasi");
        $finish;
    end
endmodule
