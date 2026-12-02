// ============================================================
// tb_color_filter.v — Testbench blok filter
//   Bagian 1: uji warna & batas keputusan (vektor dari make_filter_vectors.py)
//   Bagian 2: latensi (siklus & ns)
//   Bagian 3: laju pemrosesan N/C x f
// Jalankan dari folder sim/ :
//   iverilog -o tb_filter tb_color_filter.v ../rtl/color_filter.v && vvp tb_filter
// Waveform: tb_color_filter.vcd (buka dengan GTKWave)
// ============================================================
`timescale 1ns/1ps
module tb_color_filter;
    localparam real CLK_MHZ = 50.0;
    localparam real T_NS    = 1000.0 / CLK_MHZ;   // 20 ns

    reg clk = 0;
    always #(T_NS/2) clk = ~clk;

    reg         rst_n = 0, ce = 1, bypass = 0, in_valid = 0;
    reg  [11:0] in_rgb = 0;
    reg  [47:0] thr = 48'hAF0505_0505AF;   // ambang default merah/biru (= THR_DEFAULT)
    wire        out_valid, out_match;
    wire [11:0] out_rgb;

    color_filter dut (
        .clk(clk), .rst_n(rst_n), .ce(ce), .bypass(bypass), .thr(thr),
        .in_valid(in_valid), .in_rgb(in_rgb),
        .out_valid(out_valid), .out_rgb(out_rgb), .out_match(out_match)
    );

    // ---------------- baca vektor ----------------
    reg [11:0]  vin  [0:63];
    reg [11:0]  vexp [0:63];
    reg [8*48:1] vtxt [0:63];
    integer nvec, fd, rc, i, k, pass, fail;
    reg [8*64:1] line;

    // ---------------- bantu ----------------
    integer cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

    integer t_in, t_out, N, C, c0, kf, kc;

    task cek_kustom(input [11:0] rgb, input harap_cocok, input [8*48:1] ket);
        begin
            @(negedge clk); in_valid = 1; in_rgb = rgb;
            @(negedge clk); in_valid = 0;
            @(posedge clk); @(posedge clk); #1;
            $display(" %h -> %h  cocok=%0d  %s  %0s", rgb, out_rgb, out_match,
                     (out_match === harap_cocok) ? "LULUS" : "GAGAL", ket);
        end
    endtask

    initial begin
        $dumpfile("tb_color_filter.vcd");
        $dumpvars(0, tb_color_filter);

        fd = $fopen("filter_vectors.txt", "r");
        if (fd == 0) begin
            $display("ERROR: filter_vectors.txt tidak ada. Jalankan python/make_filter_vectors.py");
            $finish;
        end
        nvec = 0;
        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%h %h", vin[nvec], vexp[nvec]);
            if (rc == 2) begin
                rc = $fgets(line, fd);
                while (line[8:1] == 8'h0A || line[8:1] == 8'h0D) line = line >> 8;
                vtxt[nvec] = line;
                nvec = nvec + 1;
            end else rc = $fgets(line, fd);
        end
        $fclose(fd);

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // ======== Bagian 1: warna & batas ========
        $display("\n=== PENGUJIAN 1: warna dan batas keputusan (SIMULASI) ===");
        $display(" No | Masukan R G B | Diharapkan | Aktual  | Status | Keterangan");
        pass = 0; fail = 0;
        for (i = 0; i < nvec; i = i + 1) begin
            @(negedge clk); in_valid = 1; in_rgb = vin[i];
            @(negedge clk); in_valid = 0;
            // tunggu hasil (latensi 2 siklus)
            @(posedge clk); @(posedge clk); #1;
            if (out_rgb === vexp[i]) pass = pass + 1; else fail = fail + 1;
            $display(" %2d | %2d %2d %2d      | %2d %2d %2d   | %2d %2d %2d | %s  |%0s",
                i + 1, vin[i][11:8], vin[i][7:4], vin[i][3:0],
                vexp[i][11:8], vexp[i][7:4], vexp[i][3:0],
                out_rgb[11:8], out_rgb[7:4], out_rgb[3:0],
                (out_rgb === vexp[i]) ? "LULUS" : "GAGAL", vtxt[i]);
        end
        $display("Hasil: %0d lulus, %0d gagal dari %0d kasus", pass, fail, nvec);

        // ======== Bagian 1b: ambang kustom (paket 0xC0) ========
        // T1 = hijau (R 0..5, G 10..15, B 0..5), T2 = putih saja (15,15,15)
        thr = 48'h05AF05_FFFFFF;
        $display("\n=== Ambang kustom: hijau + putih (SIMULASI) ===");
        cek_kustom(12'h0F0, 1, "hijau murni -> dipertahankan");
        cek_kustom(12'hF00, 0, "merah murni -> abu-abu (bukan target lagi)");
        cek_kustom(12'hFFF, 1, "putih -> dipertahankan");
        cek_kustom(12'hEEE, 0, "putih 14 -> abu-abu (di luar kotak T2)");
        cek_kustom(12'h5A5, 1, "batas hijau R=5,G=10,B=5 -> dipertahankan");
        cek_kustom(12'h695, 0, "R=6,G=9 -> abu-abu");
        thr = 48'hAF0505_0505AF;

        // ======== Bagian 2: latensi ========
        $display("\n=== LATENSI (SIMULASI, ce=1, clock %0.0f MHz) ===", CLK_MHZ);
        repeat (4) @(posedge clk);
        @(negedge clk); in_valid = 1; in_rgb = 12'hF00;
        @(posedge clk); t_in = cyc;              // piksel diterima di tepi ini
        @(negedge clk); in_valid = 0;
        while (out_valid !== 1'b1) @(posedge clk);
        t_out = cyc;                             // hasil valid setelah tepi ini
        $display("Piksel masuk di siklus %0d, keluaran valid di siklus %0d", t_in, t_out);
        $display("Latensi = %0d siklus = %0.1f ns", t_out - t_in, (t_out - t_in) * T_NS);

        // ======== Bagian 3: laju (ce = 1, piksel tiap clock) ========
        $display("\n=== LAJU PEMROSESAN (SIMULASI) ===");
        repeat (4) @(posedge clk);
        @(negedge clk); in_valid = 1;
        fork
            begin : feed
                for (kf = 0; kf < 1200; kf = kf + 1) begin
                    in_rgb = kf[11:0];
                    @(negedge clk);
                end
                in_valid = 0;
            end
            begin : count
                repeat (10) @(posedge clk);       // tunggu pipeline penuh
                N = 0; C = 1000;
                for (kc = 0; kc < C; kc = kc + 1) begin
                    @(posedge clk); #1;
                    if (out_valid) N = N + 1;
                end
            end
        join
        $display("ce=1      : N=%0d piksel valid dalam C=%0d siklus -> laju = %0.1f Mpiksel/s",
                 N, C, (1.0 * N / C) * CLK_MHZ);

        // ======== Laju pada konfigurasi sistem (ce = pix_tick, 25 MHz) ========
        repeat (4) @(posedge clk);
        fork
            begin : feed2
                for (kf = 0; kf < 2400; kf = kf + 1) begin
                    @(negedge clk);
                    ce = kf[0]; in_valid = 1; in_rgb = kf[12:1];
                end
                ce = 1; in_valid = 0;
            end
            begin : count2
                repeat (20) @(posedge clk);
                N = 0; C = 1000;
                for (kc = 0; kc < C; kc = kc + 1) begin
                    @(posedge clk); #1;
                    if (out_valid && ce) N = N + 1;  // hitung saat data baru keluar
                end
            end
        join
        $display("ce=pix_tick: N=%0d piksel valid dalam C=%0d siklus -> laju = %0.1f Mpiksel/s",
                 N, C, (1.0 * N / C) * CLK_MHZ);
        $display("Kebutuhan tampilan: 800x525 piksel x 59,5 Hz = 25,0 Mpiksel/s (pixel clock 25 MHz)\n");
        $finish;
    end
endmodule
