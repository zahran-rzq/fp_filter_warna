// ============================================================
// frame_buffer.v — RAM dual-port sederhana untuk menyimpan citra
//   Port tulis : dari image_loader (UART)
//   Port baca  : untuk VGA, dibaca saat rd_ce = 1 (tiap piksel 25 MHz)
//
// Pembacaan sinkron (hasil keluar 1 siklus rd_ce kemudian) supaya
// Quartus menempatkannya di blok memori M9K, bukan di logic element.
//   160 x 120 x 12 bit = 230.400 bit (MAX 10 10M50: 1.638 Kbit M9K)
//
// Catatan MAX 10: isi awal RAM hanya bisa dipakai jika mode konfigurasi
// "Single Image with ERAM" (INTERNAL_FLASH_UPDATE_MODE, di create_project.tcl).
// ============================================================
module frame_buffer #(
    parameter DEPTH  = 160 * 120,
    parameter ADDR_W = 15,
    parameter INIT_FILE = ""          // opsional: isi awal (mis. untuk simulasi)
)(
    input  wire              clk,
    // tulis
    input  wire              wr_en,
    input  wire [ADDR_W-1:0] wr_addr,
    input  wire [11:0]       wr_data,
    // baca
    input  wire              rd_ce,
    input  wire [ADDR_W-1:0] rd_addr,
    output reg  [11:0]       rd_data
);
    (* ramstyle = "M9K" *) reg [11:0] mem [0:DEPTH-1];

    // Isi awal dari file (Quartus mendukung $readmemh untuk inisialisasi M9K).
    // Tanpa file, isi M9K saat power-up = 0 (hitam).
    initial begin
        if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
    end

    always @(posedge clk) begin
        if (wr_en) mem[wr_addr] <= wr_data;
    end

    always @(posedge clk) begin
        if (rd_ce) rd_data <= mem[rd_addr];
    end
endmodule
