`timescale 1ns/1ps

// 任务09-S6 (S6-A) HDMI volume (video_clk), after the analysis tap (下一阶段方案修订 2 §3.2): the link still
// sends the synthesiser's 16-bit programme PCM (pcm_left[23:8] of hdmi_audio_synth, unchanged); only the
// samples handed to the HDMI core are scaled here.
// e22 (工具/edit_e22_vol.py): two tables by the sample's source (clip = smp_src[7], aligned with pcm_valid): the
//   synthesiser vol_gain (+15 .. -15 dB), recording clips vol_gain_c (+6 .. -24 dB, the S6 table). The source changes
//   only on the synthesiser's apply sample (level 0), so the new target ramps in from silence.
//   gain g (Q1.15, 32768 = 0 dB) from vol_gain(vol); out = sat24((pcm16 * g + 64) >>> 7), L = R. At g = 32768
//   out = {pcm16, 8'h00}: bit-identical to S4. Two clocks of latency (one 18 x 18 product).
//   Level change: at the next sample the ramp restarts from the current gain: g_fx (9 fraction bits) moves
//   by delta = target - g per sample for 512 samples (10.7 ms), i.e. linearly and exactly to the target;
//   a new target during a ramp restarts from the integer part of the current gain. |step| <= ceil(|delta| / 512).
module s6_volume (
    input  wire        clk,
    input  wire        rst,
    input  wire [3:0]  vol,
    input  wire        clip,                // e22: the sample at pcm_valid is a recording clip (smp_src[7])
    input  wire        pcm_valid,
    input  wire [23:0] pcm_in,              // {pcm16, 8'h00} of hdmi_audio_synth
    output reg         out_valid,
    output reg  [23:0] out_left,
    output wire [23:0] out_right,
    output wire [17:0] gain                 // current gain (verification)
);
`include "s6_tables.vh"
    reg  [17:0] g_tgt;
    reg  [26:0] g_fx;                       // gain << 9
    reg  signed [18:0] g_dlt;
    reg  [9:0]  g_cnt;                      // samples left in the ramp
    reg  [17:0] g_aim;                      // target of the running ramp
    reg  signed [33:0] prod;
    reg         v1;
    assign gain = g_fx[26:9];
    assign out_right = out_left;
    wire signed [15:0] x = pcm_in[23:8];
    wire signed [33:0] rnd = prod + 34'sd64;
    wire signed [26:0] q = rnd[33:7];
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            g_tgt <= 18'd32768; g_fx <= {18'd32768, 9'd0}; g_dlt <= 19'sd0; g_cnt <= 10'd0; g_aim <= 18'd32768;
            prod <= 34'sd0; v1 <= 1'b0; out_valid <= 1'b0; out_left <= 24'd0;
        end else begin
            g_tgt <= clip ? vol_gain_c(vol) : vol_gain(vol);   // e22
            v1 <= pcm_valid;
            out_valid <= v1;
            if (pcm_valid) begin
                prod <= x * $signed({1'b0, g_fx[26:9]});
                if (g_tgt != g_aim) begin
                    g_aim <= g_tgt;
                    g_fx  <= {g_fx[26:9], 9'd0};
                    g_dlt <= $signed({1'b0, g_tgt}) - $signed({1'b0, g_fx[26:9]});
                    g_cnt <= 10'd512;
                end else if (g_cnt != 10'd0) begin
                    g_fx  <= g_fx + {{8{g_dlt[18]}}, g_dlt};
                    g_cnt <= g_cnt - 1'b1;
                end
            end
            if (v1)
                out_left <= (q > 27'sd8388607) ? 24'h7FFFFF : (q < -27'sd8388608) ? 24'h800000 : q[23:0];
        end
    end
endmodule
