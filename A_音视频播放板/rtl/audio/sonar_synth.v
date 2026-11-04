`timescale 1ns/1ps

// 任务11-S8 S8-R (实施契约-修订2 §4): recording clips. A request with req_clip = 1 plays clip req_cn (clip_play /
// clip_fetch) instead of the harmonic sum; the request's mode / model / fa are the reported status (single, sine,
// the nominal pitch of the clip table). A clip request never counts as "same" or "glide": it always ramps down,
// applies with epoch + 1 (cause bit2) and starts the clip on that sample (clip_start, from k = 0), so a repeated
// clip plays again. Re-applies without a new request (gate) do not restart it; it advances on every tick while it
// is the active source (clip_adv), audible or not. clip_fade (the last FADE samples) removes the audibility of the
// target, so the level ramps to 0 by the clip end through the existing ramp. Clip output (bit exact):
//   S = clip16 * 4 (18 bits), G = (131071 * L + 2^14) >> 15, pcm = (S * G + 2^19) >>> 20   (full level: about
//   clip16 / 2, |pcm| <= 2^14 as before). smp_src (with smp_epoch / smp_cause) = 0x80 | (n + 1) for clip n while it
//   is the active source, else 0 (A->B byte 22, latched per block by link5_master_a).
// With req_clip = 0 the synth is the S7 one (cycle-identical outputs; smp_src = 0).
// Task-07 sound source for board A (video_clk 25 MHz, one sample per 48 kHz tick).
// From the task-07 preparation prototype (任务07准备/rtl/sonar_synth.v); integration changes:
// GLIDE cause bit5, automatic one-time phase alignment of equal-frequency dual tones (no
// align request input), execution / stable event pulses aligned with pcm_valid.
// Replaces pcm_sine_source + sonar_epoch_tag: one time-shared harmonic engine computes
//   single voice: sine / band-limited triangle / square / saw on one fundamental f
//   dual:         two sines fa, fb (case-1 comparison), 0.05 FS RMS each
//   cue:          one sine (prompt tone, marked non-stationary, played instead of the
//                 experiment sound, never mixed with it)
// and tags every output sample with its source epoch and non-stationary cause bits.
//
// Arithmetic (independent float definition in 参考模型/synth_ref.py, tables in
// sonar_synth_roms.v from 工具/gen_synth_tables.py):
//   phase   24-bit per voice, inc = floor(f * 89478 / 256)  (f_act = inc * 48000 / 2^24)
//   term n  phase n*phi (mod 2^24) by repeated addition of phi (or 2*phi for odd series),
//           sine table s[] 512 x 18 (2^17-1 scale), linear interpolation:
//           v = s[i] + ((s[i+1]-s[i]) * frac10 + 512) >>> 10,  i = ph[23:15], frac = ph[14:5]
//   sum     acc = sum v * c_n  (c_n Q1.16 from ROM), exact, 36 bits
//   output  S = (acc + 2^17) >>> 18 (acc starts at 2^17);  G = (gq * L + 2^14) >> 15;  pcm = (S*G + 2^19) >>> 20
//           (|S| <= 110800 and G <= 103805 by the tables, so |pcm| < 2^14: the 16-bit
//           result cannot overflow and no saturation stage is needed)
//           gq from ROM per (model, term count), L = ramp level 0..32768
//   harmonics n are kept while n*f <= F_BAND (3200 Hz, B's trusted passband) and n <= 16 terms.
//
// Parameter changes (request interface, valid/ready) are applied at a sample boundary:
//   same    nothing audible changes (a resent identical request included): acknowledged on
//           the next sample, no new epoch, no ramp, no re-alignment
//   glide   only the frequencies change, same mode/model/term count, sound on, and no phase
//           alignment needed: applied on the next sample, phases continue (epoch + 1, cause
//           bit5 GLIDE on that sample)
//   ramp    anything else (mode, model, term count, gate, a request marked req_hard such as a
//           local picture-tone change, or a dual target with fa == fb whose
//           two phases are not known equal): the level ramps down (RAMP_STEP per sample), the
//           new state is applied on the sample where the gain is 0 with both phases reset to 0,
//           then ramps up (epoch + 1 at the apply sample). "Aligned" means the two dual phases
//           are equal; it holds after such an apply with fa == fb and across glides that keep
//           fa == fb, so an equal-frequency comparison is aligned exactly once.
// While a harmonic request is still counting its terms (req_ready = 0, <= 17 clocks) a tick
// takes no decision; the request then executes one sample later. The PCM stream is not
// affected (one sample per tick).
// Cause bits per sample: bit0 level ramp, bit1 phase alignment (apply sample), bit2 hard
// tone/model/mode change (apply sample), bit3 cue tone, bit4 audibility change (apply
// sample), bit5 GLIDE (phase-continuous frequency change, apply sample).
// Status: st_exec_* / st_stable_id and the pulses ev_exec / ev_stable change at the pcm_valid
// of the sample concerned (executed = first sample computed with the request, stable = first
// sample from then on with cause 0; both on one sample when the executing sample has cause 0).
// Latency tick -> pcm_valid = terms + 6 clocks (<= 22).
module sonar_synth #(
    parameter integer RAMP_STEP = 43,       // 32768 / 43 -> 763 samples = 15.9 ms per ramp
    parameter integer F_MIN     = 100,
    parameter integer F_MAX     = 1600,
    parameter integer F_BAND    = 3200
) (
    input  wire               clk,
    input  wire               rst,
    input  wire               tick,
    input  wire               gate,           // sound allowed (SW3, image frame, ...)
    // request
    input  wire               req_valid,
    output wire               req_ready,
    input  wire        [7:0]  req_id,
    input  wire        [1:0]  req_mode,       // 0 off, 1 single, 2 dual, 3 cue
    input  wire        [1:0]  req_model,      // single: 0 sine, 1 triangle, 2 square, 3 saw
    input  wire        [10:0] req_fa,         // Hz
    input  wire        [10:0] req_fb,         // Hz (dual)
    input  wire               req_hard,       // never glide: apply through a ramp (local picture tone)
    input  wire               req_clip,       // S8-R: play clip req_cn (status: req_mode / req_model / req_fa)
    input  wire        [1:0]  req_cn,
    // S8-R clip player (clip_play)
    input  wire signed [15:0] clip_sample,
    input  wire               clip_fade,
    output wire               clip_start,     // tick of the apply sample of a new clip request (k = 0 from here)
    output wire        [1:0]  clip_start_cn,
    output wire               clip_adv,       // a tick of the active clip (same edge as the clip_sample latch)
    output reg                act_clip,
    output reg         [1:0]  act_cn,
    output reg         [7:0]  smp_src,        // with smp_epoch: source of the sample (00 synth, 80 | n clip n)
    // samples
    output reg                pcm_valid,
    output reg  signed [15:0] pcm,
    output reg         [7:0]  smp_epoch,      // valid at pcm_valid, held until the next tick
    output reg         [5:0]  smp_cause,
    // status
    output reg         [7:0]  st_exec_id,
    output reg         [7:0]  st_exec_epoch,
    output reg         [7:0]  st_stable_id,
    output reg                ev_exec,        // with pcm_valid: this sample executes ev_id
    output reg                ev_stable,      // with pcm_valid: request ev_stable_id is stable
    output reg         [7:0]  ev_id,
    output reg         [7:0]  ev_stable_id,
    output reg         [7:0]  st_rej_id,
    output reg         [1:0]  st_rej_code,    // 1 frequency out of range
    output reg         [1:0]  act_mode,
    output reg         [1:0]  act_model,
    output reg         [10:0] act_fa,
    output reg         [10:0] act_fb,
    output reg         [4:0]  act_terms,
    output reg                act_aud,
    output reg                aligned,        // dual phases equal (set by an aligning apply)
    output reg         [1:0]  ramp_state      // 0 steady, 1 down, 2 up
);
    localparam [1:0] M_OFF = 2'd0, M_SINGLE = 2'd1, M_DUAL = 2'd2, M_CUE = 2'd3;
    localparam [1:0] SINE = 2'd0, TRI = 2'd1, SQR = 2'd2, SAW = 2'd3;
    localparam [1:0] R_STEADY = 2'd0, R_DOWN = 2'd1, R_UP = 2'd2;
    localparam [15:0] L_FULL = 16'd32768;
    localparam [16:0] INC_K = 17'd89478;

    // ------------------------------------------------------------ request -> target
    reg        busy;
    reg [12:0] hf;                  // frequency of the next candidate harmonic
    reg [7:0]  tgt_id;
    reg [1:0]  tgt_mode, tgt_model;
    reg [10:0] tgt_fa, tgt_fb;
    reg [4:0]  tgt_terms;
    reg        tgt_hard;
    reg        tgt_new;
    reg        tgt_clip;
    reg [1:0]  tgt_cn;
    reg signed [15:0] clip_q;

    wire fa_ok   = (req_fa >= F_MIN) && (req_fa <= F_MAX);
    wire fb_ok   = (req_fb >= F_MIN) && (req_fb <= F_MAX);
    wire req_bad = (req_mode == M_DUAL) ? !(fa_ok && fb_ok) : (req_mode != M_OFF) && !fa_ok;
    wire req_harm = (req_mode == M_SINGLE) && (req_model != SINE);
    assign req_ready = !busy;

    // ------------------------------------------------------------ tick decision
    reg [15:0] lvl;
    reg [7:0]  epoch;
    reg        exec_evt;
    reg [7:0]  exec_id_r;
    reg        pend_stable;
    reg [23:0] ph_a, ph_b;

    wire want_aud = gate && (tgt_mode != M_OFF) && !(tgt_clip && act_clip && clip_fade);
    wire chg_aud  = want_aud != act_aud;
    wire chg_par  = (tgt_mode != act_mode) || (tgt_model != act_model) ||
                    (tgt_fa != act_fa) || (tgt_fb != act_fb) ||
                    (tgt_clip != act_clip) || (tgt_clip && (tgt_cn != act_cn || tgt_new));
    wire tgt_eq   = (tgt_mode == M_DUAL) && (tgt_fa == tgt_fb);
    wire need_al  = tgt_eq && !aligned;
    wire todo     = !busy && (tgt_new || chg_aud);
    wire c_same   = !chg_par && !chg_aud;
    wire c_glide  = act_aud && want_aud && chg_par && !need_al && !tgt_hard && !tgt_clip && !act_clip &&
                    (tgt_mode == act_mode) &&
                    (tgt_model == act_model) && (tgt_terms == act_terms);
    wire ack      = todo && c_same;
    wire ap_glide = todo && !c_same && c_glide;
    wire ap_ramp  = todo && !c_same && !c_glide && (lvl == 16'd0);
    wire go_down  = todo && !c_same && !c_glide && (lvl != 16'd0);
    wire [1:0] state_s = ap_ramp ? (want_aud ? R_UP : R_STEADY) :
                         go_down ? R_DOWN :
                         ((ramp_state == R_DOWN) && !busy) ? R_UP : ramp_state;
    wire [1:0] mode_s  = ap_ramp ? tgt_mode : act_mode;
    wire       aud_s   = ap_ramp ? want_aud : act_aud;
    wire       clip_s  = ap_ramp ? tgt_clip : act_clip;
    wire [1:0] cn_s    = ap_ramp ? tgt_cn : act_cn;
    assign clip_start    = tick && ap_ramp && tgt_clip && tgt_new;
    assign clip_start_cn = tgt_cn;
    assign clip_adv      = tick && clip_s && !clip_start;

    // ------------------------------------------------------------ engine signals
    reg        st1, st2;            // clocks 1, 2 after the tick
    reg        issuing;
    reg [3:0]  j;
    reg [23:0] ph_j;
    reg [9:0]  frac_d;
    reg [3:0]  j_d;
    reg        v_go, a_go, l1, l2, l3, l4;
    reg signed [17:0] v_r;
    reg signed [35:0] acc;
    reg signed [17:0] s_r;
    reg        [16:0] g_r;

    wire [17:0] sin_a, sin_b, cg_q;
    wire [1:0]  series = (act_mode == M_SINGLE) ? act_model : SINE;
    wire [2:0]  gsel   = (act_mode == M_SINGLE) ? {1'b0, act_model} : {2'b10, act_mode == M_CUE};
    wire [7:0]  cg_addr = st1 ? {1'b1, gsel, act_terms[3:0] - 4'd1} : {2'b00, series, j_d};
    wire [8:0]  sin_addr = ph_j[23:15];

    sonar_synth_sine_rom u_sine (
        .clk    (clk),
        .addr_a (sin_addr),
        .addr_b (sin_addr + 9'd1),
        .data_a (sin_a),
        .data_b (sin_b)
    );
    sonar_synth_cg_rom u_cg (
        .clk  (clk),
        .addr (cg_addr),
        .data (cg_q)
    );

    // phase step between terms: phi (saw) or 2 phi (odd series); ph_a is unchanged while
    // the terms are issued (phases advance after the last issue)
    wire        [23:0] step    = ((act_mode == M_SINGLE) && (act_model == TRI || act_model == SQR)) ?
                                 {ph_a[22:0], 1'b0} : ph_a;
    wire        [10:0] f_mul   = l1 ? act_fa : act_fb;
    wire        [27:0] inc_mul = f_mul * INC_K;
    // neighbouring entries differ by at most 1608 (= 131071 * 2pi/512): a 13-bit difference
    // taken modulo 2^13 is exact
    wire signed [12:0] dif     = sin_b[12:0] - sin_a[12:0];
    wire signed [23:0] p1      = dif * $signed({1'b0, frac_d});
    wire signed [23:0] p1r     = p1 + 24'sd512;
    wire signed [17:0] v_next  = $signed(sin_a) + {{4{p1r[23]}}, p1r[23:10]};
    wire signed [35:0] p2      = v_r * $signed(cg_q);
    wire        [16:0] g_q     = act_clip ? 17'h1FFFF : cg_q[16:0];
    wire        [32:0] g_mul   = g_q * lvl;
    wire        [32:0] g_mulr  = g_mul + 33'd16384;
    wire signed [35:0] o_mul   = s_r * $signed({1'b0, g_r});
    wire signed [35:0] o_mulr  = o_mul + 36'sd524288;
    wire last_term = (j == act_terms[3:0] - 4'd1);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy <= 1'b0; hf <= 13'd0;
            tgt_id <= 8'd0; tgt_mode <= M_OFF; tgt_model <= SINE; tgt_fa <= 11'd0; tgt_fb <= 11'd0;
            tgt_terms <= 5'd1; tgt_new <= 1'b0; aligned <= 1'b0; tgt_hard <= 1'b0;
            tgt_clip <= 1'b0; tgt_cn <= 2'd0; act_clip <= 1'b0; act_cn <= 2'd0; clip_q <= 16'sd0;
            smp_src <= 8'h00;
            st_rej_id <= 8'd0; st_rej_code <= 2'd0;
            act_mode <= M_OFF; act_model <= SINE; act_fa <= 11'd0; act_fb <= 11'd0;
            act_terms <= 5'd1; act_aud <= 1'b0; ramp_state <= R_STEADY;
            lvl <= 16'd0; epoch <= 8'd0; smp_epoch <= 8'd0; smp_cause <= 6'd0;
            ev_exec <= 1'b0; ev_stable <= 1'b0; ev_id <= 8'd0; ev_stable_id <= 8'd0;
            exec_evt <= 1'b0; exec_id_r <= 8'd0; pend_stable <= 1'b0;
            st_exec_id <= 8'd0; st_exec_epoch <= 8'd0; st_stable_id <= 8'd0;
            ph_a <= 24'd0; ph_b <= 24'd0;
            st1 <= 1'b0; st2 <= 1'b0; issuing <= 1'b0; j <= 4'd0;
            ph_j <= 24'd0; frac_d <= 10'd0; j_d <= 4'd0;
            v_go <= 1'b0; a_go <= 1'b0; l1 <= 1'b0; l2 <= 1'b0; l3 <= 1'b0; l4 <= 1'b0;
            v_r <= 18'sd0; acc <= 36'sd0; s_r <= 18'sd0; g_r <= 17'd0;
            pcm_valid <= 1'b0; pcm <= 16'sd0;
        end else begin
            // ---- request commit; harmonic models count their terms (<= 17 clocks)
            if (req_valid && !busy) begin
                if (req_bad) begin
                    st_rej_id   <= req_id;
                    st_rej_code <= 2'd1;
                end else begin
                    tgt_id    <= req_id;
                    tgt_mode  <= req_mode;
                    tgt_model <= (req_mode == M_SINGLE) ? req_model : SINE;
                    tgt_fa    <= (req_mode == M_OFF) ? 11'd0 : req_fa;
                    tgt_fb    <= (req_mode == M_DUAL) ? req_fb : 11'd0;
                    tgt_hard  <= req_hard;
                    tgt_clip  <= req_clip;
                    tgt_cn    <= req_cn;
                    tgt_terms <= req_harm ? 5'd0 : (req_mode == M_DUAL) ? 5'd2 : 5'd1;
                    hf        <= {2'b00, req_fa};
                    busy      <= req_harm;
                    if (!req_harm)
                        tgt_new <= 1'b1;
                end
            end else if (busy) begin
                if (hf <= F_BAND && tgt_terms != 5'd16) begin
                    tgt_terms <= tgt_terms + 5'd1;
                    hf        <= hf + ((tgt_model == SAW) ? {2'b00, tgt_fa} : {1'b0, tgt_fa, 1'b0});
                end else begin
                    busy    <= 1'b0;
                    tgt_new <= 1'b1;
                end
            end

            // ---- sample boundary: apply, ramp state, epoch and cause of this sample
            st1 <= tick;
            st2 <= st1;
            if (tick) begin
                clip_q        <= clip_sample;          // the clip value of this tick (clip_play advances on this edge)
                smp_src       <= clip_s ? {1'b1, 4'b0000, {1'b0, cn_s} + 3'd1} : 8'h00;
                ramp_state <= state_s;
                exec_evt   <= tgt_new && (ack || ap_glide || ap_ramp);
                exec_id_r  <= tgt_id;
                if ((ack || ap_glide || ap_ramp) && !(req_valid && !busy && !req_bad && !req_harm))
                    tgt_new <= 1'b0;
                if (ap_glide) begin
                    act_fa  <= tgt_fa;
                    act_fb  <= tgt_fb;
                    aligned <= aligned && tgt_eq;
                end
                if (ap_ramp) begin
                    act_mode  <= tgt_mode;
                    act_model <= tgt_model;
                    act_fa    <= tgt_fa;
                    act_fb    <= tgt_fb;
                    act_terms <= tgt_terms;
                    act_aud   <= want_aud;
                    act_clip  <= tgt_clip;
                    act_cn    <= tgt_cn;
                    aligned   <= tgt_eq;
                    ph_a      <= 24'd0;
                    ph_b      <= 24'd0;
                end
                if (ap_glide || ap_ramp) begin
                    epoch     <= epoch + 8'd1;
                    smp_epoch <= epoch + 8'd1;
                end else
                    smp_epoch <= epoch;
                smp_cause <= {ap_glide,
                              ap_ramp && chg_aud,
                              (mode_s == M_CUE) && aud_s,
                              ap_ramp && chg_par,
                              ap_ramp && need_al,
                              state_s != R_STEADY};
            end

            // ---- clock 1: gain address, first phase
            if (st1) begin
                ph_j    <= ph_a;
                j       <= 4'd0;
                issuing <= 1'b1;
            end
            // ---- clock 2: gain x level, level ramp
            if (st2) begin
                g_r   <= g_mulr[31:15];
                case (ramp_state)
                    R_DOWN: lvl <= (lvl > RAMP_STEP) ? lvl - RAMP_STEP : 16'd0;
                    R_UP: begin
                        if (lvl >= L_FULL - RAMP_STEP) begin
                            lvl        <= L_FULL;
                            ramp_state <= R_STEADY;
                        end else
                            lvl <= lvl + RAMP_STEP;
                    end
                    default: ;
                endcase
            end

            // ---- term issue (one per clock from clock 2)
            if (issuing) begin
                j      <= j + 4'd1;
                ph_j   <= (act_mode == M_DUAL) ? ph_b : ph_j + step;
                frac_d <= ph_j[14:5];
                j_d    <= j;
                if (last_term)
                    issuing <= 1'b0;
            end
            v_go <= issuing;
            l1   <= issuing && last_term;
            // ---- phases advance once all terms are issued: voice a, then voice b
            if (l1)
                ph_a <= ph_a + {4'd0, inc_mul[27:8]};
            if (l2)
                ph_b <= ph_b + {4'd0, inc_mul[27:8]};
            // ---- interpolation (ROM data of the term issued one clock earlier)
            if (v_go)
                v_r <= v_next;
            a_go <= v_go;
            l2   <= l1;
            // ---- coefficient product, accumulate
            if (tick)
                acc <= 36'sd131072;            // rounding constant 2^17 preloaded
            else if (a_go)
                acc <= acc + p2;
            l3 <= l2;
            if (l3)
                s_r <= act_clip ? {clip_q, 2'b00} : acc[35:18];
            l4 <= l3;
            // ---- gain, rounding, saturation; status of this sample
            pcm_valid <= l4;
            ev_exec   <= l4 && exec_evt;
            ev_stable <= l4 && (exec_evt ? (smp_cause == 6'd0) : (pend_stable && smp_cause == 6'd0));
            if (l4) begin
                if (exec_evt)
                    ev_id <= exec_id_r;
                if (exec_evt ? (smp_cause == 6'd0) : (pend_stable && smp_cause == 6'd0))
                    ev_stable_id <= exec_evt ? exec_id_r : st_exec_id;
                pcm <= o_mulr[35:20];          // |S*G| < 2^34: always fits, no saturation needed
                if (exec_evt) begin
                    st_exec_id    <= exec_id_r;
                    st_exec_epoch <= smp_epoch;
                end
                if (exec_evt ? (smp_cause == 6'd0) : (pend_stable && smp_cause == 6'd0)) begin
                    st_stable_id <= exec_evt ? exec_id_r : st_exec_id;
                    pend_stable  <= 1'b0;
                end else if (exec_evt)
                    pend_stable <= 1'b1;
            end
        end
    end
endmodule
