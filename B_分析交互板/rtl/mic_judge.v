`timescale 1ns/1ps

// 任务11-S8 S8-M (实施契约-修订2 §2.2 / §2.4): mic_ok of one analyser frame and the "+-3 Hz for 1 s" run, B 50 MHz.
// A frame is judged when the analyser reports it (fr_done) with fr_src = 1 (microphone) while act = 1 (the
// microphone page measures). mic_ok = all of
//   1  fr_valid && fr_stat (no AGC step or other hard cause in the window, contiguous samples)
//   2  fr_sess = sess and fr_epoch = epoch (the current microphone session / epoch; a later epoch = stale)
//   3  !hold and fr_first >= barrier (hold: an audition is playing or A's silence report is awaited; bar_set
//      latches barrier = n_cnt + BAR_N at A's silence report)
//   4  raw level of the frame window >= -60 dBFS (mic_front win_ms_ok)  5  no clipping / saturation (win_clip = 0)
//   6  peak significant (mic_pitch_core p_sig)  7  estimate 200..1000 Hz (p_inr)
// Items 4 / 5 come from the window query of this frame's own sample range (win_go with fr_first / fr_last), items
// 6 / 7 from mic_pitch_core of this frame's bins (p_fresh: p_done after the frame's bin 0; the bins precede
// fr_done, the next frame's bins are 32 ms later).
// Result j_done / j_ok / j_why (0 ok, 1 window / identity / barrier, 2 level, 3 clip, 4 peak, 5 range).
// near = est_v and that estimate within +-30 tenths of tgt_t (registered with it). Run: est_v / est_t = the shown estimate (the last mic_ok frame; a not-ok frame clears est_v, "未检测到稳定音高");
// run_n = consecutive mic_ok frames within +-30 tenths of tgt_t (a not-ok or outside frame clears it); succ =
// run_n >= RUN_N. Immediate invalidation (§2.2 修订 2): inval (page enter / exit, target change, audition start,
// source switch - from the page logic) or an epoch / session change of mic_front (AGC step, fault edge or
// recovery, page entry) clears est_v / run_n and drops a pending evaluation on the same clock.
module mic_judge #(
    parameter integer BAR_N = 9600,                   // 200 ms room decay
    parameter integer RUN_N = 31                      // 1 s of frames (32 ms each)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        act,
    input  wire        inval,
    input  wire        hold,
    input  wire        bar_set,
    input  wire [31:0] n_cnt,
    input  wire [7:0]  sess,
    input  wire [7:0]  epoch,
    input  wire [15:0] tgt_t,                         // target, tenths of Hz
    // analyser frame
    input  wire        fr_done,
    input  wire        fr_src,
    input  wire        fr_valid,
    input  wire        fr_stat,
    input  wire [7:0]  fr_sess,
    input  wire [7:0]  fr_epoch,
    input  wire [31:0] fr_first,
    // window statistics (mic_front; its win_first / win_last are this frame's fr_first / fr_last, stable for 32 ms)
    output reg         win_go,
    input  wire        win_done,
    input  wire        win_ms_ok,
    input  wire        win_clip,
    // pitch (mic_pitch_core)
    input  wire        bin_v,
    input  wire [7:0]  bin_k,
    input  wire        p_done,
    input  wire [15:0] p_t,
    input  wire        p_sig,
    input  wire        p_inr,
    // result
    output reg         j_done,
    output reg         j_ok,
    output reg  [2:0]  j_why,
    output reg  [15:0] j_t,
    output reg         est_v,
    output reg  [15:0] est_t,
    output reg  [5:0]  run_n,
    output wire        succ,
    output wire        near                           // est_v and the estimate within +-3 Hz of the target
);
    reg  [31:0] barrier;
    reg  [7:0]  sess_d, epoch_d;
    reg         p_fresh, w_have, w_ms, w_cl, pend;
    reg  [15:0] q_t;
    reg         q_sig, q_inr;
    wire        kill = inval || sess != sess_d || epoch != epoch_d;
    wire        fr_id = fr_valid && fr_stat && fr_sess == sess && fr_epoch == epoch && !hold && fr_first >= barrier;
    assign succ = run_n >= RUN_N;
    reg         near_r;                           // the shown estimate is within +-3 Hz (set with it, every frame)
    assign near = est_v && near_r;

    // the verdict of the pending frame once both the window query and the pitch result are in
    wire        both = pend && w_have && (p_fresh || p_done);
    wire        p_s  = p_done ? p_sig : q_sig;
    wire        p_r  = p_done ? p_inr : q_inr;
    wire [15:0] p_v  = p_done ? p_t : q_t;
    wire [16:0] dv   = (p_v >= tgt_t) ? {1'b0, p_v - tgt_t} : {1'b0, tgt_t - p_v};
    wire [2:0]  why  = !w_ms ? 3'd2 : w_cl ? 3'd3 : !p_s ? 3'd4 : !p_r ? 3'd5 : 3'd0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            barrier <= 32'd0; sess_d <= 8'd0; epoch_d <= 8'd0; p_fresh <= 1'b0; w_have <= 1'b0; w_ms <= 1'b0;
            w_cl <= 1'b0; pend <= 1'b0; q_t <= 16'd0; q_sig <= 1'b0; q_inr <= 1'b0;
            win_go <= 1'b0; near_r <= 1'b0;
            j_done <= 1'b0; j_ok <= 1'b0; j_why <= 3'd0; j_t <= 16'd0; est_v <= 1'b0; est_t <= 16'd0; run_n <= 6'd0;
        end else begin
            win_go <= 1'b0;
            j_done <= 1'b0;
            sess_d <= sess; epoch_d <= epoch;
            if (bar_set) barrier <= n_cnt + BAR_N;
            // pitch result of the latest frame's bins
            if (bin_v && bin_k == 8'd0) p_fresh <= 1'b0;
            else if (p_done) begin p_fresh <= 1'b1; q_t <= p_t; q_sig <= p_sig; q_inr <= p_inr; end
            if (win_done) begin w_have <= 1'b1; w_ms <= win_ms_ok; w_cl <= win_clip; end

            if (kill || !act) begin
                pend <= 1'b0; est_v <= 1'b0; run_n <= 6'd0;
            end else if (fr_done && fr_src) begin
                if (fr_id) begin
                    pend <= 1'b1; w_have <= 1'b0;
                    win_go <= 1'b1;
                end else begin
                    pend <= 1'b0;
                    j_done <= 1'b1; j_ok <= 1'b0; j_why <= 3'd1; j_t <= 16'd0;
                    est_v <= 1'b0; run_n <= 6'd0;
                end
            end else if (both) begin
                pend <= 1'b0;
                j_done <= 1'b1; j_ok <= why == 3'd0; j_why <= why; j_t <= p_v;
                if (why == 3'd0) begin
                    est_v <= 1'b1; est_t <= p_v; near_r <= dv <= 17'd30;
                    run_n <= (dv <= 17'd30) ? (succ ? run_n : run_n + 6'd1) : 6'd0;
                end else begin
                    est_v <= 1'b0; run_n <= 6'd0;
                end
            end
        end
    end
endmodule
