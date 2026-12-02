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
// Default: target 1 = merah, target 2 = biru.
//
// Pipeline 2 tahap -> latensi 2 siklus 'ce', laju 1 piksel per siklus 'ce'.
//   ce = 1 terus      : 1 piksel / clock (dipakai di testbench laju)
//   ce = pix_tick     : 1 piksel / 2 clock = 25 Mpiksel/s (dipakai sistem VGA)
// bypass = 1 -> piksel diteruskan tanpa diubah (menampilkan citra asli),
//               latensi tetap sama.
// ============================================================
module color_filter #(
    // ---- Target 1: merah ----
    parameter [3:0] T1_MIN_R = 4'd10, T1_MAX_R = 4'd15,
    parameter [3:0] T1_MIN_G = 4'd0,  T1_MAX_G = 4'd5,
    parameter [3:0] T1_MIN_B = 4'd0,  T1_MAX_B = 4'd5,
    // ---- Target 2: biru ----
    parameter [3:0] T2_MIN_R = 4'd0,  T2_MAX_R = 4'd5,
    parameter [3:0] T2_MIN_G = 4'd0,  T2_MAX_G = 4'd5,
    parameter [3:0] T2_MIN_B = 4'd10, T2_MAX_B = 4'd15
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ce,          // clock enable pipeline
    input  wire        bypass,      // 1 = tampilkan citra asli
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
    wire hit1 = (r >= T1_MIN_R) && (r <= T1_MAX_R) &&
                (g >= T1_MIN_G) && (g <= T1_MAX_G) &&
                (b >= T1_MIN_B) && (b <= T1_MAX_B);

    wire hit2 = (r >= T2_MIN_R) && (r <= T2_MAX_R) &&
                (g >= T2_MIN_G) && (g <= T2_MAX_G) &&
                (b >= T2_MIN_B) && (b <= T2_MAX_B);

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
