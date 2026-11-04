`timescale 1ns/1ps

// 任务11-S8 S8-M (实施契约-修订2 §2.1 / §2.2): microphone words (mic_i2s_rx) -> gain stage (AGC) -> 64-sample
// blocks for the analyser queue, B 50 MHz.
// Gain: x16 = sat16(raw24 >>> (8 - g)), g = 0..GMAX (6.02 dB per step; g = 0 takes the top 16 bits). sat = x16
// saturated. AGC per block (raw peak |raw| of the block, pk): pk >= 2^(22 - g) (the block would reach -6 dBFS
// after the gain) -> g - 1 from the next block; else if pk < 2^(19 - g) (below -24 dBFS after the gain) for UP_N
// consecutive blocks -> g + 1. A gain change, entering the microphone page (sess_new: session + 1), a fault edge,
// warm samples and reset increment the epoch; the first block of a new epoch, and every block with a warm sample or
// while fault, carries cause 0x81 (hard: the analyser clears its run counters).
// Blocks: slot = block count mod 4 of a 4 x 64 ring (16-bit, read port for the analyser), header {slot, sess,
// first, epoch, cause}; first = B's microphone sample count of the block's sample 0 (0, 64, 128, ...).
// Window statistics (§2.2: level and clipping of the frame window): per block, a ring of 64 entries holds
// {first, sum (raw >>> 8)^2, clip (|raw| >= CLIP_RAW), sat (any saturated sample)}. win_go with [win_first,
// win_last] (the frame's sample range, microphone source): win_ms_ok = the mean of (raw >>> 8)^2 over the blocks
// that lie inside the range >= THR_MS (and at least 40 such blocks); win_clip = some block overlapping the range
// clipped or saturated. Block granularity: the level uses >= 3072 of the 3197 window samples (blocks fully
// inside), the clip check covers the whole window (blocks overlapping it). win_done about 67 clocks after win_go.
// Area (任务11-S8 b3 -> r3, same results): n_cnt and idx count together from reset, so a block's first sample is
// {n_cnt[31:6], 6'd0} and its last {first[31:6], 6'd63} (no adders); the statistics ring is written one clock after
// the block's last sample from the block registers (no st_wd copy); entry valid = written once (st_full or i <
// st_w, entries are written in order and never cleared); win_first / win_last are read directly during the query
// (they are the analyser's frame bounds, which change only at a frame end, thousands of clocks apart).
module mic_front #(
    parameter integer GMAX     = 8,
    parameter integer UP_N     = 375,                 // 0.5 s of blocks below -24 dBFS before + 6 dB
    parameter integer THR_MS   = 1074,                // (8389 / 256)^2: raw RMS -60 dBFS
    parameter integer CLIP_RAW = 8220835              // 0.98 FS
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        smp_valid,
    input  wire [23:0] smp,
    input  wire        smp_warm,
    input  wire        fault,
    input  wire        sess_new,                      // entering the microphone page
    input  wire        agc_hold,                      // keep the gain (no change)
    output reg  [3:0]  gain,
    output reg  [7:0]  sess,
    output reg  [7:0]  epoch,
    output reg  [31:0] n_cnt,                         // microphone samples so far
    // blocks
    output reg         blk_valid,
    output reg  [1:0]  blk_slot,
    output reg  [31:0] blk_first,
    output reg  [7:0]  blk_epoch,
    output reg  [7:0]  blk_cause,
    input  wire [7:0]  rd_addr,                       // {slot, index}, registered read
    output wire [15:0] rd_data,
    // window statistics
    input  wire        win_go,
    input  wire [31:0] win_first,
    input  wire [31:0] win_last,
    output reg         win_done,
    output reg         win_ms_ok,
    output reg         win_clip,
    output reg  [6:0]  win_nblk
);
    // ---------------------------------------------------------------- gain stage
    wire signed [23:0] raw = smp;
    wire signed [23:0] shf = raw >>> (4'd8 - gain);
    wire               s_hi = shf > 24'sd32767;
    wire               s_lo = shf < -24'sd32768;
    wire signed [15:0] x16 = s_hi ? 16'sd32767 : s_lo ? -16'sd32768 : shf[15:0];
    wire        [23:0] mag = raw[23] ? (~raw + 24'd1) : raw;
    wire signed [15:0] r8 = raw[23:8];
    wire        [31:0] r8sq = r8 * r8;

    // ---------------------------------------------------------------- block ring (4 x 64 x 16)
    reg  [5:0]  idx;
    reg  [1:0]  slot;
    reg         we;
    reg  [7:0]  waddr;
    reg  [15:0] wdata;
    link_ram256x16 u_ram (.clk(clk), .we(we), .waddr(waddr), .wdata(wdata), .raddr(rd_addr), .rdata(rd_data));

    // per-block accumulation
    reg  [23:0] b_pk;
    reg  [37:0] b_sum;
    reg         b_clip, b_sat, b_hard, ep_new;
    reg  [8:0]  up_cnt;
    reg         fault_d;
    // statistics ring: 64 x {first, sum, clip, sat} in block RAM (written once per block, read by the query)
    reg  [71:0] st_mem [0:63];
    reg         st_we;
    reg  [5:0]  st_wa;
    wire [71:0] st_wd = {blk_first, b_sum, b_clip, b_sat};   // the block just ended (registers of its last sample)
    reg         st_full;
    reg  [5:0]  st_w;
    reg  [5:0]  st_ra;
    reg  [71:0] st_q;
    always @(posedge clk) begin
        if (st_we) st_mem[st_wa] <= st_wd;
        st_q <= st_mem[st_ra];
    end
    wire [31:0] first_now = {n_cnt[31:6], 6'd0};            // = n_cnt - 63 at idx = 63

    wire [23:0] pk_now = (mag > b_pk) ? mag : b_pk;
    wire        dn = pk_now >= (24'd1 << (5'd22 - gain)) && gain != 4'd0;
    wire        up = pk_now < (24'd1 << (5'd19 - gain)) && gain != GMAX;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            gain <= 4'd0; sess <= 8'd0; epoch <= 8'd0; n_cnt <= 32'd0; idx <= 6'd0; slot <= 2'd0;
            we <= 1'b0; waddr <= 8'd0; wdata <= 16'd0;
            blk_valid <= 1'b0; blk_slot <= 2'd0; blk_first <= 32'd0; blk_epoch <= 8'd0; blk_cause <= 8'd0;
            b_pk <= 24'd0; b_sum <= 38'd0; b_clip <= 1'b0; b_sat <= 1'b0; b_hard <= 1'b0; ep_new <= 1'b1;
            up_cnt <= 9'd0; fault_d <= 1'b0; st_full <= 1'b0; st_w <= 6'd0; st_we <= 1'b0; st_wa <= 6'd0;
        end else begin
            we <= 1'b0;
            st_we <= 1'b0;
            blk_valid <= 1'b0;
            fault_d <= fault;
            if (sess_new) begin
                sess <= sess + 8'd1; epoch <= epoch + 8'd1; ep_new <= 1'b1; up_cnt <= 9'd0;
            end else if (fault != fault_d) begin
                epoch <= epoch + 8'd1; ep_new <= 1'b1;
            end
            if (smp_valid) begin
                we <= 1'b1; waddr <= {slot, idx}; wdata <= x16;
                n_cnt <= n_cnt + 32'd1;
                b_pk  <= (idx == 6'd0) ? mag : pk_now;
                b_sum <= ((idx == 6'd0) ? 38'd0 : b_sum) + {6'd0, r8sq};
                b_clip <= ((idx == 6'd0) ? 1'b0 : b_clip) | (mag >= CLIP_RAW);
                b_sat  <= ((idx == 6'd0) ? 1'b0 : b_sat) | s_hi | s_lo;
                b_hard <= ((idx == 6'd0) ? 1'b0 : b_hard) | smp_warm | fault;
                idx <= idx + 6'd1;
                if (idx == 6'd63) begin
                    slot <= slot + 2'd1;
                    blk_valid <= 1'b1;
                    blk_slot <= slot;
                    blk_first <= first_now;
                    blk_epoch <= epoch;
                    blk_cause <= (ep_new || b_hard || smp_warm || fault) ? 8'h81 : 8'h00;
                    if (!sess_new && fault == fault_d) ep_new <= 1'b0;
                    // statistics of this block: written at the next clock from blk_first / b_sum / b_clip / b_sat
                    st_we <= 1'b1; st_wa <= st_w;
                    if (st_w == 6'd63) st_full <= 1'b1;
                    st_w <= st_w + 6'd1;
                    // AGC (from the next block; a change is a new epoch)
                    if (!agc_hold && !sess_new && dn) begin
                        gain <= gain - 4'd1; epoch <= epoch + 8'd1; ep_new <= 1'b1; up_cnt <= 9'd0;
                    end else if (!agc_hold && !sess_new && up) begin
                        if (up_cnt == UP_N - 1) begin
                            gain <= gain + 4'd1; epoch <= epoch + 8'd1; ep_new <= 1'b1; up_cnt <= 9'd0;
                        end else
                            up_cnt <= up_cnt + 9'd1;
                    end else
                        up_cnt <= 9'd0;
                end
            end
        end
    end

    // ---------------------------------------------------------------- window query (64 entries, one per clock)
    // entry i: st_ra <= i (edge 0), st_q <= st_mem[i] (edge 1), used at edge 2 (w_dv2, w_d2 = its index)
    reg        w_run, w_dv, w_dv2;
    reg  [6:0] w_i;
    reg  [5:0] w_d, w_d2;
    reg  [43:0] w_sum;
    reg  [6:0] w_n;
    reg        w_c;
    wire [31:0] e_first = st_q[71:40];
    wire [31:0] e_last  = {st_q[71:46], 6'd63};             // = e_first + 63 (e_first[5:0] = 0)
    wire        e_v     = st_full || w_d2 < st_w;
    wire        inside  = e_v && e_first >= win_first && e_last <= win_last;
    wire        overlap = e_v && e_first <= win_last && e_last >= win_first;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            w_run <= 1'b0; w_dv <= 1'b0; w_dv2 <= 1'b0; w_d2 <= 6'd0; w_i <= 7'd0; w_d <= 6'd0; w_sum <= 44'd0;
            w_n <= 7'd0; w_c <= 1'b0; st_ra <= 6'd0;
            win_done <= 1'b0; win_ms_ok <= 1'b0; win_clip <= 1'b0; win_nblk <= 7'd0;
        end else begin
            win_done <= 1'b0;
            w_dv <= 1'b0;
            w_dv2 <= w_dv; w_d2 <= w_d;
            if (win_go) begin
                w_run <= 1'b1; w_i <= 7'd0; w_sum <= 44'd0; w_n <= 7'd0; w_c <= 1'b0;
            end else if (w_run) begin
                if (w_i != 7'd64) begin
                    st_ra <= w_i[5:0]; w_d <= w_i[5:0]; w_dv <= 1'b1;
                    w_i <= w_i + 7'd1;
                end else if (!w_dv && !w_dv2) begin
                    w_run <= 1'b0;
                    win_done <= 1'b1;
                    win_nblk <= w_n;
                    win_clip <= w_c;
                    // mean >= THR_MS  <=>  sum >= THR_MS * 64 * n
                    win_ms_ok <= w_n >= 7'd40 && w_sum >= THR_MS * 64 * w_n;
                end
            end
            // data of the previous read (st_q is st_mem[st_ra] of the clock before)
            if (w_dv2 && !win_go) begin
                if (inside) begin w_sum <= w_sum + {6'd0, st_q[39:2]}; w_n <= w_n + 7'd1; end
                if (overlap && st_q[1:0] != 2'b00) w_c <= 1'b1;
            end
        end
    end
endmodule
