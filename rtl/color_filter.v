// ============================================================
// color_filter.v — Filter dua warna target (inti final project)
//
// Aturan (RGB444, tiap kanal 0..15):
//   Piksel "cocok target" jika masuk kotak ambang target 1 ATAU target 2:
//     T_MIN_R <= R <= T_MAX_R  dan  T_MIN_G <= G <= T_MAX_G
//     dan  T_MIN_B <= B <= T_MAX_B
//   Cocok  -> RGB dipertahankan
//   Tidak  -> diubah jadi abu-abu:
//     Y = (77*R + 150*G + 29*B) >> 8      (77+150+29 = 256)
//     keluaran = (Y, Y, Y)
//   Y dibulatkan ke BAWAH (bit pecahan dibuang). Model acuan Python
//   harus memakai rumus yang sama persis.
//
// Ambang tidak lagi tetap: masuk lewat port 'thr' (48 bit) dari register
// yang bisa diubah PC lewat paket filter UART (header 0xC0).
//   thr = { T1_R, T1_G, T1_B, T2_R, T2_G, T2_B }, tiap 8 bit = {MIN[3:0], MAX[3:0]}
// Nilai awal (reset) = merah/biru: 48'hAF0505_0505AF
//   target 1 merah: R 10..15, G 0..5, B 0..5
//   target 2 biru : R 0..5,   G 0..5, B 10..15
//
// Pipeline 2 tahap -> latensi 2 siklus 'ce', laju 1 piksel per siklus 'ce'.
//   ce = 1 terus      : 1 piksel / clock (dipakai di testbench laju)
//   ce = pix_tick     : 1 piksel / 2 clock = 25 Mpiksel/s (dipakai sistem VGA)
// bypass = 1 -> piksel diteruskan tanpa diubah (menampilkan citra asli),
//               latensi tetap sama.
// ============================================================
module color_filter (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ce,          // clock enable pipeline
    input  wire        bypass,      // 1 = tampilkan citra asli
    input  wire [47:0] thr,         // ambang 2 target (lihat atas)
    input  wire        in_valid,
    input  wire [11:0] in_rgb,      // {R[3:0], G[3:0], B[3:0]}
    output reg         out_valid,
    output reg  [11:0] out_rgb,
    output reg         out_match    // 1 = piksel ini warna target (untuk debug/uji)
);
    wire [3:0] r = in_rgb[11:8];
    wire [3:0] g = in_rgb[7:4];
    wire [3:0] b = in_rgb[3:0];

    // ---------- Tahap 1: deteksi warna + hitung luminansi ----------
    // in_box: nilai v ada di dalam {min,max} (8 bit = min di 4 bit atas)
    function in_box(input [3:0] v, input [7:0] mm);
        in_box = (v >= mm[7:4]) && (v <= mm[3:0]);
    endfunction

    wire hit1 = in_box(r, thr[47:40]) && in_box(g, thr[39:32]) && in_box(b, thr[31:24]);
    wire hit2 = in_box(r, thr[23:16]) && in_box(g, thr[15:8])  && in_box(b, thr[7:0]);

    // maksimum 256*15 = 3840 -> cukup 12 bit
    wire [11:0] lum_sum = 12'd77 * r + 12'd150 * g + 12'd29 * b;

    reg        s1_valid, s1_keep;
    reg [11:0] s1_rgb;
    reg [3:0]  s1_gray;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid <= 1'b0; s1_keep <= 1'b0;
            s1_rgb   <= 12'd0; s1_gray <= 4'd0;
        end else if (ce) begin
            s1_valid <= in_valid;
            s1_rgb   <= in_rgb;
            s1_keep  <= bypass | hit1 | hit2;
            s1_gray  <= lum_sum[11:8];       // = lum_sum >> 8
        end
    end

    // ---------- Tahap 2: pilih RGB asli atau abu-abu ----------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0; out_rgb <= 12'd0; out_match <= 1'b0;
        end else if (ce) begin
            out_valid <= s1_valid;
            out_match <= s1_keep;
            out_rgb   <= s1_keep ? s1_rgb : {s1_gray, s1_gray, s1_gray};
        end
    end
endmodule
