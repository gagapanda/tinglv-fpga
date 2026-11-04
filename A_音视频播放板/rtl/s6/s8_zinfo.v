`timescale 1ns/1ps

// 任务11-S8 d18（缩放信息，统一执行安排 §2.1；O1 与交付门槛复核“缩放信息数据跨域”）：图片原尺寸从 mem_clk 到 video_clk。
// 两类数据分开：
//   加载中（开机卡）：最近一次被接受的 BMP 文件头 = {图号, 尺寸}。mem 侧在解码器接受文件头时（hdr 由 0 变为非 0）
//     锁存快照，进入读录音阶段时清除；快照经 req / ack 握手整体送到 video 侧（发送期间保持不变），所以图号与尺寸
//     总是同一张图的，不会把旧尺寸套到新图上。下一张图的文件头被接受之前，显示的仍是上一张（带它自己的图号）。
//   加载后（展板页）：每张图写完时锁存的尺寸位（image_scale_2x / image_scale_half / image_complete），加载结束后不再
//     变化；video 侧两级同步，只在 loaded（全部加载完成之后）使用，此时这些位已稳定数秒。
// 尺寸码：0 无 / 未知，1 = 640x480 原尺寸，2 = 1280x960 均值缩小，3 = 320x240 双线性放大。
// 复位（上电 / KEY1 重载）两侧都清零：重载开始时开机卡不显示尺寸行。
module s8_zinfo (
    // mem_clk side
    input  wire       mclk,
    input  wire       mrst_n,
    input  wire [2:0] hdr,            // current file: {320, 1280, 640} one-hot while its header is accepted, else 0
    input  wire [1:0] cur,            // picture being read (0..3)
    input  wire       clip_phase,
    input  wire [3:0] img_2x,         // per picture, latched when it completes
    input  wire [3:0] img_half,
    input  wire [3:0] img_done,
    // video_clk side
    input  wire       vclk,
    input  wire       vrst,
    output reg        zb_v,           // boot card: a header snapshot is valid
    output reg  [1:0] zb_code,
    output reg  [1:0] zb_img,
    input  wire [1:0] pic,            // picture shown
    output wire [1:0] zm_code         // its size code (meaningful after the load)
);
    function [1:0] code_of;
        input [2:0] h;
        code_of = h[0] ? 2'd1 : h[1] ? 2'd2 : h[2] ? 2'd3 : 2'd0;
    endfunction

    // ---------------------------------------------------------------- mem side: snapshot and request
    reg  [2:0] hdr_d;
    reg  [4:0] snap;                  // {valid, img, code}
    reg  [4:0] hold;
    reg        req, busy;
    reg  [1:0] ack_s;
    reg        ack;                   // video side (declared here: used by the mem side's synchroniser)
    wire       hdr_new = hdr != 3'd0 && hdr_d == 3'd0;
    always @(posedge mclk or negedge mrst_n)
        if (!mrst_n) begin
            hdr_d <= 3'd0; snap <= 5'd0; hold <= 5'd0; req <= 1'b0; busy <= 1'b0; ack_s <= 2'b00;
        end else begin
            hdr_d <= hdr;
            ack_s <= {ack_s[0], ack};
            if (clip_phase)   snap <= 5'd0;
            else if (hdr_new) snap <= {1'b1, cur, code_of(hdr)};
            if (busy) begin
                if (ack_s[1] == req) busy <= 1'b0;
            end else if (hold != snap) begin
                hold <= snap; req <= ~req; busy <= 1'b1;
            end
        end

    // ---------------------------------------------------------------- video side: take the snapshot
    reg  [2:0] req_s;
    always @(posedge vclk or posedge vrst)
        if (vrst) begin
            req_s <= 3'b000; ack <= 1'b0; zb_v <= 1'b0; zb_code <= 2'd0; zb_img <= 2'd0;
        end else begin
            req_s <= {req_s[1:0], req};
            if (req_s[2] != req_s[1]) begin
                {zb_v, zb_img, zb_code} <= hold;          // stable: hold changes only after ack returns
                ack <= req_s[1];
            end
        end

    // ---------------------------------------------------------------- per-picture size bits (stable after the load)
    reg [11:0] pb_s1, pb_s2;
    always @(posedge vclk or posedge vrst)
        if (vrst) begin pb_s1 <= 12'd0; pb_s2 <= 12'd0; end
        else begin pb_s1 <= {img_done, img_half, img_2x}; pb_s2 <= pb_s1; end
    wire p_done = pb_s2[8 + pic];
    wire p_half = pb_s2[4 + pic];
    wire p_2x   = pb_s2[pic];
    assign zm_code = !p_done ? 2'd0 : p_2x ? 2'd2 : p_half ? 2'd3 : 2'd1;
endmodule
