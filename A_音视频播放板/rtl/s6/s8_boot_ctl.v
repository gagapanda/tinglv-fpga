`timescale 1ns/1ps

// 任务11-S8 S8-R (实施契约-修订2 §4): boot card state of the clip load, video_clk side (between the status
// synchroniser and s6_post).
//   cld   clip phase of the boot load: s6_post row 258 "正在读取声音 k/4", k = clip_cur (clips checked so far)
//   cbad  after the load, a clip with a format error (error code not 00 = usable, FF = absent): the boot card is held
//         HOLD clocks, "声音 m/4  CLIPn 格式错误 dd" (m = usable clips, n / dd = the first clip with a format error
//         and its code); loaded_g (pictures shown, programme playing) only after the hold
//   n_ready / e_stage / e_detail of s6_post: in cbad m / n / dd, in cld k, otherwise the S7 values.
// clip_phase / clip_cur (mem_clk) are slow (clip_cur only counts up by one): two-stage synchroniser, clip_cur Gray
// coded. clip_err and clip_ok are fixed once the load is done: copied while image_loaded (the two-stage synchronised
// load flag), used from the second clock after it. S8_R = 0: cld = cbad = 0, loaded_g = image_loaded, the s6_post
// values are the S7 ones.
module s8_boot_ctl #(
    parameter integer S8_R = 1,
    parameter integer HOLD = 100000000             // 4 s at 25 MHz
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        image_loaded,               // synchronised: pictures and clips loaded
    input  wire        clip_phase_mem,
    input  wire [1:0]  clip_cur_mem,
    input  wire [31:0] clip_err_mem,
    input  wire [3:0]  clip_ok_v,                  // video_clk copy (0 before image_loaded)
    input  wire [2:0]  n_s7,
    input  wire [2:0]  e_stage_s7,
    input  wire [7:0]  e_detail_s7,
    output wire        loaded_g,
    output wire        cld,
    output wire        cbad,
    output wire [2:0]  n_ready,
    output wire [2:0]  e_stage,
    output wire [7:0]  e_detail
);
    reg  [2:0]  clph_s1, clph_s2;
    reg  [31:0] clip_err_v = 32'd0;
    reg  [1:0]  ld_d;
    reg  [26:0] hold;
    reg         hold_done;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            clph_s1 <= 3'd0;
            clph_s2 <= 3'd0;
        end else begin
            clph_s1 <= {clip_phase_mem, clip_cur_mem[1], clip_cur_mem[1] ^ clip_cur_mem[0]};
            clph_s2 <= clph_s1;
        end
    end
    always @(posedge clk)
        if (image_loaded && S8_R != 0)
            clip_err_v <= clip_err_mem;
    wire [3:0] bad;
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_bad
            assign bad[g] = clip_err_v[g * 8 +: 8] != 8'h00 && clip_err_v[g * 8 +: 8] != 8'hFF;
        end
    endgenerate
    wire [1:0] first = bad[0] ? 2'd0 : bad[1] ? 2'd1 : bad[2] ? 2'd2 : 2'd3;
    wire [2:0] m = {2'b00, clip_ok_v[0]} + {2'b00, clip_ok_v[1]} + {2'b00, clip_ok_v[2]} + {2'b00, clip_ok_v[3]};
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ld_d <= 2'd0;
            hold <= 27'd0;
            hold_done <= 1'b0;
        end else if (!image_loaded) begin
            ld_d <= 2'd0;
            hold <= 27'd0;
            hold_done <= 1'b0;
        end else begin
            ld_d <= {ld_d[0], 1'b1};
            if (ld_d[1] && !hold_done) begin
                if (bad == 4'd0 || hold == HOLD - 1)
                    hold_done <= 1'b1;
                hold <= hold + 27'd1;
            end
        end
    end
    wire [1:0] ccur = {clph_s2[1], clph_s2[1] ^ clph_s2[0]};
    assign cld      = S8_R != 0 && clph_s2[2] && !image_loaded;
    assign cbad     = S8_R != 0 && image_loaded && ld_d[1] && !hold_done && bad != 4'd0;
    assign loaded_g = image_loaded && (S8_R == 0 || hold_done);
    assign n_ready  = cbad ? m : cld ? {1'b0, ccur} : n_s7;
    assign e_stage  = cbad ? {1'b0, first} + 3'd1 : e_stage_s7;
    assign e_detail = cbad ? clip_err_v[first * 8 +: 8] : e_detail_s7;
endmodule
