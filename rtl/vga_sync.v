// ============================================================
// vga_sync.v  —  Generator timing VGA 640x480 @ 60 Hz
// Clock sistem 50 MHz + clock-enable 25 MHz (pix_tick)
//
// Timing (DE10-Lite User Manual, Table 3-x):
//   Horizontal : display 640 | front porch 16 | sync 96 | back porch 48  = 800 clock
//   Vertical   : display 480 | front porch 10 | sync  2 | back porch 33  = 525 baris
//   Sync 640x480 = aktif LOW (polaritas negatif)
// ============================================================
module vga_sync (
    input  wire       clk,        // 50 MHz
    input  wire       rst_n,      // reset aktif low
    input  wire       pix_tick,   // pulsa 1 clock tiap 2 clock (=25 MHz)
    output reg  [9:0] h_count,    // 0..799
    output reg  [9:0] v_count,    // 0..524
    output wire       hsync,
    output wire       vsync,
    output wire       video_on    // 1 = sedang di area tampil 640x480
);
    // ---- Parameter horizontal ----
    localparam H_DISPLAY = 640;
    localparam H_FP      = 16;
    localparam H_SYNC    = 96;
    localparam H_BP      = 48;
    localparam H_TOTAL   = H_DISPLAY + H_FP + H_SYNC + H_BP; // 800

    // ---- Parameter vertikal ----
    localparam V_DISPLAY = 480;
    localparam V_FP      = 10;
    localparam V_SYNC    = 2;
    localparam V_BP      = 33;
    localparam V_TOTAL   = V_DISPLAY + V_FP + V_SYNC + V_BP; // 525

    // ---- Counter piksel & baris ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end else if (pix_tick) begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 10'd0;
                if (v_count == V_TOTAL - 1)
                    v_count <= 10'd0;
                else
                    v_count <= v_count + 10'd1;
            end else begin
                h_count <= h_count + 10'd1;
            end
        end
    end

    // ---- Sinyal sync (aktif LOW) ----
    assign hsync = ~((h_count >= H_DISPLAY + H_FP) &&
                     (h_count <  H_DISPLAY + H_FP + H_SYNC));
    assign vsync = ~((v_count >= V_DISPLAY + V_FP) &&
                     (v_count <  V_DISPLAY + V_FP + V_SYNC));

    // ---- Area tampil ----
    assign video_on = (h_count < H_DISPLAY) && (v_count < V_DISPLAY);

endmodule
