// e24b V-PROG24 (任务11-S8-候选e21/工具/make_tb_prog24.py): V-PROG21 r3 with the e24b board-3 contract - no pure-tone
// item; item 0 = sustained silence, enabled only without clips; legality mon_b3; coverage of the direct clip wrap;
// phase D (no clips: silence, no loop, exit, re-entry, late clip load; manual and automatic). -DSMOKE24: phase D only.
`timescale 1ns/1ps

// 任务11-S8 e21 V-PROG21 (任务11-S8-候选e21/工具/make_tb_prog21.py): the V-R3 r2c bench (below) with the e21 programme
// (expected table from the 方案 §5.1 text: board 2 single then dual, board 3 item 0 = pure 393 Hz 1.0 s), the segment
// index seq_seg (follows the executed element; r2: change reference = the s7 ack, prog21/prog21_r1_复核.md), the programme row, the visit / execution delays; scenario phases A (new,
// all clips, manual, every board), B (as V-R3 r2c), C (new, automatic).
// 任务11-S8 V-R3 (S8-R 录音片段在节目中): the closed loop of the A board programme as exhibit_top wires it
// (playback_control <- s7_program.hold, sonar_source_ctl S8_R = 1 / s7_program with clip_ok, hdmi_audio_synth with
// clip_play) and the real clip_fetch on mem_clk (50 MHz, asynchronous to the 25 MHz video clock) reading the clip
// slots from a behavioural SDRAM (in-order reads, RL clocks, the grant low 30 of every 550 clocks as refresh would
// take it). Element times / SEQ_DIV (10, tb_prog7_tab.vh), clip lengths real (48 kHz output = 2N samples), clip_play
// NEAR = 0.5 s real, AUTO_PERIOD 12.5 M (0.5 s), frame_start every 41667 clocks.
// Clips: N = 6000 / 15000 / 20001 (odd) / 2000. Phase A: clip_ok = 1111, automatic, ivl 0 (0.2 s): rounds of the
// four boards until every board-3 item has been visited (the rotation pointer moves one item per visit). Phase B
// (reset): clip_ok = 0101, manual on board 3: item ends -> next enabled item (0, clip 0, clip 2, 0, ...), leave
// and come back (the visit continues the rotation).
// Checks, split:
//   legality  - every LOCAL request is hard; on board 3 it is an element of item 0 (req_clip = 0) or a clip
//               element (req_clip = 1, req_cn = n with clip_ok[n], single / sine / 393 Hz); elsewhere req_clip = 0;
//   behaviour - request sequence of each board-3 visit = the model (rotation over the enabled items, automatic
//               repeat, manual next enabled item); a clip element ends at its clip_done (the next request <= 4
//               clocks later) and lasts 2N samples from its clip_start (+ the waiting ticks); clip output: every
//               tick of a playing clip latches the next 2x-interpolated slot sample (s[k/2], odd: rounded mean, the
//               last odd one with itself), 0 while waiting / after the end; every clip-source pcm sample =
//               ((4 c) G + 2^19) >>> 20, G = (131071 L + 2^14) >> 15 (L = ramp level of that sample); smp_src =
//               0x80 | (n + 1) exactly on the samples of clip n; ev_exec of a clip request on its clip_start
//               sample; no underrun, <= 1 waiting tick, no clip_fetch overflow; automatic change on a clip item:
//               <= 0.5 s left at the due moment -> waits for the clip end, else at once;
//   coverage  - from the scenario: clips 0 / 1 / 3 to their end in phase A (clip 2, 0.83 s, is cut there: > 0.5 s
//               left at the due moment), clips 0 / 2 to their end in phase B; the wait case and the cut case on clip items; a clip repeated by the automatic item end; manual item ends skipping
//               disabled items (phase B); the visit after coming back continues the rotation.
// r2b (工具/make_tb_clip_pc8b.py): phase B only; clip_ok 0000 during reset, 0101 from 1000 clocks after it (as
// clip_ok_v after the boot load); phase A coverage checks dropped, clip pcm threshold 40000.
// r2c (工具/make_tb_clip_pc8c.py): the manual item advance of the model at the element end (endnow), cancelled by a
// visit (r2b: advanced on accepting the last element).
module tb_prog24;
`include "tb_prog24_tab.vh"
    localparam integer AP = 12500000, FR = 41667, RL = 12, SLOT0 = 1228800, SLOT = 131072, NEARS = 24000;
    reg clk = 1'b0, mclk = 1'b0, rst = 1'b1, mrst_n = 1'b0;
    always #20 clk = ~clk;
    initial begin #3; forever #10 mclk = ~mclk; end
    reg sw_auto = 1'b1, next_press = 1'b0, frame_start = 1'b0;
    reg [2:0] ivl = 3'd0;
    reg [3:0] clip_ok = 4'b1111;
    reg [71:0] nsamp;
    initial nsamp = {18'd2000, 18'd20001, 18'd15000, 18'd6000};

    // ---- playback, controller, synth (exhibit_top wiring)
    wire loc_req, cnow, auto_mode, bar_mode, pending, commit_p, commit_g, seq_hold, tick;
    wire [1:0] idx;
    wire [3:0] seq_prog;
    wire [2:0] seq_seg;                             // e21
    playback_control #(.AUTO_PERIOD_CYCLES(AP), .SW_DEBOUNCE_CYCLES(8)) u_play (
        .clk(clk), .rst(rst), .sw_auto_raw(sw_auto), .sw_bar_raw(1'b0), .next_press(next_press), .images_ready(1'b1),
        .bar_hold(1'b0), .frame_start(frame_start), .goto_req(1'b0), .goto_index(2'd0), .goto_s5(1'b0), .auto_hold(1'b0),
        .divert(1'b0), .auto_ovr(1'b0), .goto_cancel(1'b0), .ivl(ivl), .seq_hold(seq_hold),
        .loc_req(loc_req), .commit_now(cnow), .active_index(idx), .auto_mode(auto_mode), .bar_mode(bar_mode),
        .request_pending(pending), .commit_pulse(commit_p), .commit_goto(commit_g), .active_s5(), .loc_timer());
    wire        st_we, rq_valid, rq_ready, rq_hard, rq_clip, ev_exec, ev_stable, s_remote, s_off, s_open, xp;
    wire [7:0]  st_id, st_val, rq_id, ev_id, ev_sid, x_cmd, s_cmd, smp_src, smp_epoch;
    wire [1:0]  rq_mode, rq_model, rq_cn, act_mode, act_model, ramp_state, act_cn;
    wire [10:0] rq_fa, rq_fb, act_fa, act_fb;
    wire [4:0]  act_terms;
    wire [5:0]  smp_cause;
    wire [23:0] pcm_l, pcm_r;
    wire [19:0] acr_cts, acr_n;
    wire        audio_on, audible, act_aud, aligned, pcm_valid, acr_valid;
    wire        c_start, c_done, c_near, c_under, act_clip, c_ctog, c_ack, c_mbtog;
    wire [1:0]  c_cclip, c_csess, c_mbsess;
    wire [15:0] c_mbdata;
    hdmi_audio_synth #(.CLOCK_HZ(25000000), .SW_DEBOUNCE_CYCLES(16)) u_syn (
        .clk(clk), .rst(rst), .sw_audio_raw(1'b1), .image_frame(1'b1),
        .req_valid(rq_valid), .req_ready(rq_ready), .req_id(rq_id), .req_mode(rq_mode), .req_model(rq_model),
        .req_fa(rq_fa), .req_fb(rq_fb), .req_hard(rq_hard), .req_clip(rq_clip), .req_cn(rq_cn),
        .clip_samples(nsamp), .clip_cmd_tog(c_ctog), .clip_cmd_clip(c_cclip), .clip_cmd_sess(c_csess),
        .clip_mb_tog(c_mbtog), .clip_mb_sess(c_mbsess), .clip_mb_data(c_mbdata), .clip_ack_tog(c_ack),
        .clip_start(c_start), .clip_done(c_done), .clip_near(c_near), .clip_under(c_under), .act_clip(act_clip),
        .act_cn(act_cn), .smp_src(smp_src),
        .audio_on(audio_on), .sample_tick(tick), .audible(audible), .smp_epoch(smp_epoch), .smp_cause(smp_cause),
        .ev_exec(ev_exec), .ev_stable(ev_stable), .ev_id(ev_id), .ev_stable_id(ev_sid),
        .act_mode(act_mode), .act_model(act_model), .act_fa(act_fa), .act_fb(act_fb), .act_terms(act_terms),
        .act_aud(act_aud), .aligned(aligned), .ramp_state(ramp_state),
        .pcm_valid(pcm_valid), .pcm_left(pcm_l), .pcm_right(pcm_r), .acr_valid(acr_valid), .acr_cts(acr_cts), .acr_n(acr_n));
    sonar_source_ctl #(.OFFLINE_HOLD(20000), .SEQ_DIV(SEQ_DIV), .S8_R(1)) u_ctl (
        .clk(clk), .rst(rst), .play_index(idx), .tick(tick), .auto(auto_mode), .seq_hold(seq_hold), .seq_seg(seq_seg), .seq_prog(seq_prog),
        .link_up(1'b0), .peer_new(1'b0),
        .cmd_new(1'b0), .cmd_id(8'd0), .cmd_code(8'd0), .cmd_mode(2'd0), .cmd_model(2'd0),
        .cmd_fa(11'd0), .cmd_fb(11'd0), .st_we(st_we), .st_id(st_id), .st_val(st_val),
        .req_valid(rq_valid), .req_ready(rq_ready), .req_id(rq_id), .req_mode(rq_mode), .req_model(rq_model),
        .req_fa(rq_fa), .req_fb(rq_fb), .req_hard(rq_hard), .req_clip(rq_clip), .req_cn(rq_cn),
        .clip_ok(clip_ok), .clip_start(c_start), .clip_done(c_done), .clip_near(c_near),
        .ev_exec(ev_exec), .ev_id(ev_id), .ev_stable(ev_stable), .ev_stable_id(ev_sid),
        .remote(s_remote), .offmute(s_off), .req_open(s_open), .exec_cmd(x_cmd), .stable_cmd(s_cmd), .exec_pulse(xp));

    // ---- clip_fetch on mem_clk and the SDRAM model
    reg  [31:0] mem [0:SLOT0 + 4 * SLOT - 1];
    wire        m_req, m_owner, m_rd_en, m_ovf;
    wire [20:0] m_rd_addr;
    reg  [RL-1:0] vpipe = 0;
    reg  [31:0] dpipe [0:RL-1];
    reg         rd_valid = 1'b0;
    reg  [31:0] rd_data = 32'd0;
    integer gc = 0, i;
    reg grant = 1'b1;
    always @(posedge mclk) begin
        gc <= (gc == 549) ? 0 : gc + 1;
        grant <= gc >= 30;
        vpipe <= {vpipe[RL-2:0], m_rd_en};
        dpipe[0] <= m_rd_en ? mem[m_rd_addr] : 32'hxxxxxxxx;
        for (i = 1; i < RL; i = i + 1) dpipe[i] <= dpipe[i - 1];
        rd_valid <= vpipe[RL-1];
        rd_data <= dpipe[RL-1];
    end
    clip_fetch #(.ADDR_WIDTH(21)) u_fetch (
        .clk(mclk), .rst_n(mrst_n), .clip_samples(nsamp), .cmd_tog(c_ctog), .cmd_clip(c_cclip), .cmd_sess(c_csess),
        .controller_init_done(1'b1), .burst_grant(grant), .other_busy(1'b0),
        .req(m_req), .owner(m_owner), .app_rd_en(m_rd_en), .app_rd_addr(m_rd_addr),
        .sdram_rd_valid(rd_valid), .sdram_rd_data(rd_data),
        .mb_tog(c_mbtog), .mb_sess(c_mbsess), .mb_data(c_mbdata), .ack_tog(c_ack), .overflow_seen(m_ovf));

    // expected 48 kHz output sample k of clip n (2x interpolation of the slot samples)
    function [15:0] smp_of;
        input integer n, j;
        reg [31:0] w;
        begin
            w = mem[SLOT0 + n * SLOT + j / 2];
            smp_of = j[0] ? w[31:16] : w[15:0];
        end
    endfunction
    function [15:0] exp_out;
        input integer n, k;
        integer ii, nn;
        reg signed [16:0] a, b, s;
        begin
            nn = nsamp[n * 18 +: 18];
            ii = k / 2;
            if (k % 2 == 0) exp_out = smp_of(n, ii);
            else begin
                a = $signed(smp_of(n, ii));
                b = (ii + 1 < nn) ? $signed(smp_of(n, ii + 1)) : a;
                s = a + b + 17'sd1;
                exp_out = s[16:1];
            end
        end
    endfunction
    // board 3 (index 2) enabled items and the next enabled item
    function en_it; input integer it; en_it = (it == 0) ? (clip_ok == 4'd0) : clip_ok[it - 1]; endfunction   // e24b
    function integer nx_en; input integer it; integer d, r; begin
        r = 0;
        for (d = 5; d >= 1; d = d - 1) if (en_it((it + d) % 5)) r = (it + d) % 5;
        nx_en = r;
    end endfunction
    function integer m_ni; input integer b; m_ni = exp_ni(b); endfunction
    function integer m_next; input integer b, it; m_next = (b == 2) ? nx_en(it) : (it + 1) % exp_ni(b); endfunction
    function integer m_nel; input integer b, it; m_nel = (b == 2 && it != 0) ? 1 : exp_n(b, it); endfunction

    // ---------------------------------------------------------------- frames, counters
    integer clk_n = 0, ticks = 0, fr_c = 0;
    always @(posedge clk) begin
        clk_n = clk_n + 1;
        if (!rst && tick) ticks = ticks + 1;
        fr_c = (fr_c == FR - 1) ? 0 : fr_c + 1;
        frame_start <= (fr_c == 0);
    end
    integer checks = 0, fails = 0;
    task check; input c; input [8*120-1:0] m; begin
        checks = checks + 1;
        if (c) $display("  PASS  %0s", m); else begin fails = fails + 1; $display("  FAIL  %0s", m); end
    end endtask

    // ---------------------------------------------------------------- e21: segment index, delays (declarations)
    reg        seg_due = 1'b0, seg_ackd = 1'b0;   // r2: seg_ackd = s7 ack one clock ago
    reg  [2:0] seg_exp = 3'd0, seg_d = 3'd0;
    integer    bad_segval = 0, bad_segchg = 0, n_segchg = 0;   // r2
    integer    bad_seg = 0, n_segchk = 0, bad_prog = 0, vis_wait = 0, t_vis = 0, n_vis = 0, max_vdly = 0, n_stale = 0, max_stale = 0, stale_run = 0;
    integer    x_wait = 0, x_clk = 0, x_clip = 0, max_xdly = 0, max_xdly_c = 0, n_x = 0, n_b2dual = 0, n_b3pure = 0, si;
    reg  [7:0] x_id = 8'd0;
    integer    n_segv [0:39];
    initial for (si = 0; si < 40; si = si + 1) n_segv[si] = 0;

    // ---------------------------------------------------------------- request model (legality / behaviour)
    reg     tb_auto = 1'b1;
    integer tb_ptr [0:3];
    integer d_b = 0, d_it = 0, d_j = 0, n_req = 0, monp = 0, bad_seq = 0, bad_dur = 0, k0;
    integer lg_tick [0:4095];
    integer lg_clk [0:4095];
    integer lg_dur [0:4095];
    integer lg_b [0:4095];
    integer lg_clip [0:4095];
    reg [41:0] e;
    integer pass_id = 0;
    initial for (k0 = 0; k0 < 4; k0 = k0 + 1) tb_ptr[k0] = 0;
    integer n_cl_req = 0, n_iend_m_skip = 0, c_done_clk = -100, bad_end = 0, n_dreq = 0;
    reg     adv_pend = 1'b0;                     // r2c: manual item end due (last element accepted, not ended yet)
    integer mon_b3 = 0, n_wrap = 0, b3_prev = -1, n_b3sil_abc = 0, n_b3sil_d = 0, d_on = 0;   // e24b (d_on: phase D)
    integer dd_first = 0, dd_quiet = 0, dd_exit = 0, dd_reent = 0, dd_late = 0, dd_auto = 0, dd_alate = 0, dd_t = 0, dd_n = 0, dd_v = 0;
    reg [7:0] clip_req_id [0:3];
    reg       clip_req_wait [0:3];
    always @(posedge clk) if (!rst) begin
        if (c_done) c_done_clk = clk_n;
        if (u_ctl.u_prog.visit) begin
            adv_pend = 1'b0;                     // r2c: left before the item ended
            d_b = u_ctl.u_prog.board; d_it = tb_ptr[d_b];
            if (d_b == 2 && !en_it(d_it)) d_it = nx_en(d_it);
            d_j = 0; tb_ptr[d_b] = m_next(d_b, d_it); n_dreq = 0; b3_prev = -1;   // e24b: wrap only within a visit
            vis_wait = 1; t_vis = clk_n; n_vis = n_vis + 1;                // e21: visit -> first executed element
        end
        if (rq_valid && rq_ready && u_ctl.state == 2'd0) begin
            // legality
            if (!rq_hard || (u_ctl.u_prog.cb != 2'd2 && rq_clip) ||
                (rq_clip && (!clip_ok[rq_cn] || rq_mode != 2'd1 || rq_model != 2'd0 || rq_fa != 11'd393 || rq_fb != 11'd0))) begin
                monp = monp + 1;
                if (monp < 6) $display("  MONP request clip %0d cn %0d %0d %0d %0d %0d hard %0d on board %0d @%0d", rq_clip, rq_cn,
                                       rq_mode, rq_model, rq_fa, rq_fb, rq_hard, u_ctl.u_prog.cb, clk_n);
            end
            // e24b legality: on board 3 a non-clip request is the silence, only while no clip is enabled
            if (u_ctl.u_prog.cb == 2'd2 && !rq_clip && (rq_mode != 2'd0 || rq_fa != 11'd0 || rq_fb != 11'd0 || clip_ok != 4'd0)) begin
                mon_b3 = mon_b3 + 1;
                if (mon_b3 < 6) $display("  MON-B3 board 3 non-clip request mode %0d fa %0d fb %0d with clip_ok %b @%0d", rq_mode, rq_fa, rq_fb, clip_ok, clk_n);
            end
            if (u_ctl.u_prog.cb == 2'd2 && rq_clip && rq_cn == 2'd0 && b3_prev == 3) n_wrap = n_wrap + 1;
            b3_prev = (u_ctl.u_prog.cb == 2'd2 && rq_clip) ? rq_cn : -1;
            if (d_b == 2 && d_it == 0) begin if (d_on) n_b3sil_d = n_b3sil_d + 1; else n_b3sil_abc = n_b3sil_abc + 1; end
            // behaviour
            if (d_b == 2 && d_it != 0) e = {2'd1, 2'd0, 11'd393, 11'd0, 16'd0};
            else e = exp_el(d_b, d_it, d_j);
            if (rq_mode != e[41:40] || rq_model != e[39:38] || rq_fa != e[37:27] || rq_fb != e[26:16] ||
                u_ctl.u_prog.cb != d_b || rq_clip != (d_b == 2 && d_it != 0) || (rq_clip && rq_cn != d_it - 1)) begin
                bad_seq = bad_seq + 1;
                if (bad_seq < 6) $display("    request %0d: board %0d clip %0d cn %0d mode %0d model %0d fa %0d fb %0d, expected board %0d it %0d j %0d @%0d",
                                          n_req, u_ctl.u_prog.cb, rq_clip, rq_cn, rq_mode, rq_model, rq_fa, rq_fb, d_b, d_it, d_j, clk_n);
            end
            // the previous element of this visit ended: a timed element after its duration (+-1 sample), a clip
            // element at its clip_done (this request <= 4 clocks later)
            if (n_dreq > 0 && lg_clip[n_req - 1] < 0 && lg_dur[n_req - 1] != 0 &&
                (ticks - lg_tick[n_req - 1] < lg_dur[n_req - 1] - 1 || ticks - lg_tick[n_req - 1] > lg_dur[n_req - 1] + 1)) begin
                bad_dur = bad_dur + 1;
                if (bad_dur < 6) $display("    request %0d: previous element lasted %0d samples, expected %0d", n_req,
                                          ticks - lg_tick[n_req - 1], lg_dur[n_req - 1]);
            end
            if (n_dreq > 0 && lg_clip[n_req - 1] >= 0 && clk_n - c_done_clk > 4) begin
                bad_end = bad_end + 1;
                if (bad_end < 6) $display("    request %0d: the clip element before it ended %0d clocks after its clip_done", n_req,
                                          clk_n - c_done_clk);
            end
            // e21: the segment index one clock later, the programme row now, the delays
            seg_due <= 1'b1; seg_exp <= d_j[2:0];
            if (seq_prog !== exp_prog(d_b, d_it)) begin
                bad_prog = bad_prog + 1;
                if (bad_prog < 6) $display("    request %0d: programme row %0d, expected %0d (board %0d item %0d)", n_req, seq_prog, exp_prog(d_b, d_it), d_b, d_it);
            end
            if (vis_wait) begin vis_wait = 0; if (clk_n - t_vis > max_vdly) max_vdly = clk_n - t_vis; end
            x_id = rq_id; x_clk = clk_n; x_wait = 1; x_clip = rq_clip;
            n_segv[d_b * 8 + d_j] = n_segv[d_b * 8 + d_j] + 1;
            if (d_b == 1 && d_j == 3) n_b2dual = n_b2dual + 1;
            if (d_b == 2 && d_it == 0) n_b3pure = n_b3pure + 1;
            lg_tick[n_req] = ticks; lg_clk[n_req] = clk_n; lg_dur[n_req] = e[15:0]; lg_b[n_req] = d_b;
            lg_clip[n_req] = rq_clip ? rq_cn : -1;
            if (rq_clip) begin n_cl_req = n_cl_req + 1; clip_req_id[rq_cn] = rq_id; clip_req_wait[rq_cn] = 1'b1; end
            $display("  info REQ %0d: board %0d item %0d el %0d clip %0d cn %0d mode %0d fa %0d auto %0d @%0d (sample %0d)",
                     n_req, u_ctl.u_prog.cb, d_it, d_j, rq_clip, rq_cn, rq_mode, rq_fa, auto_mode, clk_n, ticks);
            n_req = n_req + 1; n_dreq = n_dreq + 1;
            if (d_j + 1 < m_nel(d_b, d_it)) d_j = d_j + 1;
            else begin
                d_j = 0;
                if (!tb_auto || (d_b == 2 && d_it == 0)) adv_pend = 1'b1;     // r2c; e24b: the silent item always moves on
            end
        end
    end

    // r2c: manual item end -> the next enabled item, the pointer follows (s7_program endnow; a visit takes priority)
    always @(posedge clk) if (!rst && adv_pend && !u_ctl.u_prog.visit && u_ctl.u_prog.endnow) begin
        adv_pend = 1'b0;
        if (d_b == 2 && m_next(d_b, d_it) != (d_it + 1) % 5) n_iend_m_skip = n_iend_m_skip + 1;
        d_it = m_next(d_b, d_it); tb_ptr[d_b] = m_next(d_b, d_it);
    end

    // ---------------------------------------------------------------- e21: segment index, delays
    always @(posedge clk) if (rst) seg_d = 3'd0; else begin               // s7_program resets seg to 0
        // r2: value checked one clock after each request handshake; a change allowed only one clock after an s7 ack
        seg_ackd <= u_ctl.seq_ack;
        if (seg_due) begin
            n_segchk = n_segchk + 1;
            if (seq_seg !== seg_exp) begin bad_seg = bad_seg + 1; bad_segval = bad_segval + 1; if (bad_segval < 6) $display("    seq_seg %0d after the element, expected %0d @%0d", seq_seg, seg_exp, clk_n); end
            seg_due <= 1'b0;
        end
        if (seq_seg !== seg_d) begin
            if (seg_ackd) n_segchg = n_segchg + 1;
            else begin bad_seg = bad_seg + 1; bad_segchg = bad_segchg + 1; if (bad_segchg < 6) $display("    seq_seg changed %0d -> %0d not one clock after an s7 ack @%0d", seg_d, seq_seg, clk_n); end
        end
        seg_d = seq_seg;
        // stale segment on a segmented row (0 / 1) between a visit and its first executed element
        if (vis_wait && (seq_prog == 4'd0 || seq_prog == 4'd1) && seq_seg != 3'd0) begin stale_run = stale_run + 1; n_stale = n_stale + 1; end
        else stale_run = 0;
        if (stale_run > max_stale) max_stale = stale_run;
        if (x_wait && ev_exec && ev_id == x_id) begin
            x_wait = 0; n_x = n_x + 1;
            if (x_clip) begin if (clk_n - x_clk > max_xdly_c) max_xdly_c = clk_n - x_clk; end
            else if (clk_n - x_clk > max_xdly) max_xdly = clk_n - x_clk;
        end
    end

    // ---------------------------------------------------------------- clip playback (output, end, source identity)
    integer ccur = -1, kk = 0, waits = 0, max_wait = 0, bad_q = 0, n_q = 0, primed = 0, st_tick = 0;
    integer n_done_a = 0, n_done_b = 0, bad_len = 0, phase = 0;
    integer done_cl [0:3];
    integer done_clb [0:3];
    reg signed [15:0] cq_exp = 0, cq_pipe = 0;
    reg               cq_valid = 0, cq_vpipe = 0;
    reg [7:0]         src_exp = 0, src_pipe = 0;
    integer           L_cap = 0, bad_pcm = 0, n_pcm_clip = 0, bad_src = 0, n_exec_clip = 0, n_cstart = 0;
    initial for (k0 = 0; k0 < 4; k0 = k0 + 1) begin done_cl[k0] = 0; done_clb[k0] = 0; end
    reg signed [63:0] prod, gq;
    always @(posedge clk) if (!rst) begin
        // the value this tick latches into the synth (clip_q) and its source
        if (tick) begin
            if (c_start) begin
                // the start sample: clip_play has not started yet (the old value, gain 0 after the ramp down)
                ccur = u_syn.u_synth.clip_start_cn; kk = 0; waits = 0; primed = 0; st_tick = ticks; n_cstart = n_cstart + 1;
                cq_exp = u_syn.u_clip.sample;
            end else if (u_syn.u_synth.clip_adv) begin
                if (u_syn.u_clip.have && u_syn.u_clip.rem != 0) begin
                    primed = 1; cq_exp = exp_out(ccur, kk); kk = kk + 1; n_q = n_q + 1;
                end else begin
                    cq_exp = 0;
                    if (u_syn.u_clip.rem != 0 && !primed) begin waits = waits + 1; if (waits > max_wait) max_wait = waits; end
                end
            end
            cq_valid = u_syn.u_synth.clip_s;
            src_exp = cq_valid ? (8'h80 | (ccur + 1)) : 8'h00;
        end
        if (c_done) begin
            if (kk != 2 * nsamp[ccur * 18 +: 18] || ticks - st_tick > 2 * nsamp[ccur * 18 +: 18] + 2) begin
                bad_len = bad_len + 1;
                $display("    clip %0d done after %0d samples (%0d ticks from its start), expected %0d", ccur, kk, ticks - st_tick,
                         2 * nsamp[ccur * 18 +: 18]);
            end
            if (phase == 0) done_cl[ccur] = done_cl[ccur] + 1; else if (phase == 1) done_clb[ccur] = done_clb[ccur] + 1;   // r2: phase B only
        end
        if (u_syn.u_synth.st2) L_cap = u_syn.u_synth.lvl;
    end
    // compare the latched value and the source one clock after the tick (the synth registers them on the tick)
    reg tick_d = 1'b0;
    always @(posedge clk) begin
        if (!rst && tick_d) begin
            if (u_syn.u_synth.smp_src !== src_exp) begin
                bad_src = bad_src + 1;
                if (bad_src < 6) $display("    smp_src %h, expected %h @%0d", u_syn.u_synth.smp_src, src_exp, clk_n);
            end
            if (cq_valid && u_syn.u_synth.clip_q !== cq_exp) begin
                bad_q = bad_q + 1;
                if (bad_q < 6) $display("    clip %0d sample %0d: clip_q %h, expected %h @%0d", ccur, kk - 1, u_syn.u_synth.clip_q, cq_exp, clk_n);
            end
            cq_pipe = cq_exp; cq_vpipe = cq_valid; src_pipe = src_exp;
        end
        tick_d <= tick && !rst;
    end
    // every clip-source pcm sample (bit exact) and the execution event of a clip request
    always @(posedge clk) if (!rst && pcm_valid) begin
        if (cq_vpipe) begin
            n_pcm_clip = n_pcm_clip + 1;
            gq = (64'sd131071 * L_cap + 64'sd16384) >>> 15;
            prod = (64'sd4 * cq_pipe) * gq + 64'sd524288;
            prod = prod >>> 20;
            if (pcm_l[23:8] !== prod[15:0]) begin
                bad_pcm = bad_pcm + 1;
                if (bad_pcm < 6) $display("    clip pcm %h, expected %h (c %0d, L %0d) @%0d", pcm_l[23:8], prod[15:0], cq_pipe, L_cap, clk_n);
            end
        end
        if (ev_exec && src_pipe[7] && clip_req_wait[src_pipe[1:0] - 2'd1] && ev_id == clip_req_id[src_pipe[1:0] - 2'd1]) begin
            n_exec_clip = n_exec_clip + 1; clip_req_wait[src_pipe[1:0] - 2'd1] = 1'b0;
        end
    end

    // ---------------------------------------------------------------- automatic change on a clip item
    reg     due_armed = 1'b1, chk_armed = 1'b0;
    integer t_due = 0, e_due = -1, rem_due = 0, n_wait_cl = 0, n_cut_cl = 0, bad_chg = 0, t_rq = 0, k_due = 0;
    reg     pend_d = 1'b0;
    always @(posedge clk) if (!rst) begin
        if (due_armed && auto_mode && u_play.tm_end && !pending) begin
            due_armed = 1'b0; chk_armed = 1'b1; t_due = clk_n; e_due = n_req - 1;
            rem_due = u_syn.u_clip.rem; k_due = u_ctl.u_prog.cl_run;
        end
        if (pending && !pend_d) t_rq = clk_n;
        pend_d = pending;
        if (cnow) begin
            if (chk_armed && tb_auto && e_due >= 0 && lg_clip[e_due] >= 0 && k_due) begin
                if (rem_due <= NEARS) begin
                    // wait: the change request comes at the clip end (the repeat request of the clip, <= 4 clocks)
                    if (t_rq - c_done_clk >= -1 && t_rq - c_done_clk <= 4 && t_rq >= t_due) n_wait_cl = n_wait_cl + 1;
                    else begin
                        bad_chg = bad_chg + 1;
                        $display("    change on clip %0d (wait): %0d samples left, request %0d clocks after the due moment, clip end %0d",
                                 lg_clip[e_due], rem_due, t_rq - t_due, c_done_clk - t_due);
                    end
                end else begin
                    if (t_rq - t_due <= 2) n_cut_cl = n_cut_cl + 1;
                    else begin
                        bad_chg = bad_chg + 1;
                        $display("    change on clip %0d (cut): %0d samples left, request %0d clocks after the due moment",
                                 lg_clip[e_due], rem_due, t_rq - t_due);
                    end
                end
                $display("  info CHG on clip %0d: %0d samples left at the due moment, request +%0d clocks", lg_clip[e_due], rem_due, t_rq - t_due);
            end
            chk_armed = 1'b0; due_armed = 1'b1;
        end
    end
    // a clip repeated by the automatic item end
    integer n_rep = 0;
    always @(posedge clk) if (!rst && rq_valid && rq_ready && rq_clip && tb_auto && n_req > 0 &&
                                 lg_clip[n_req - 1] == rq_cn && clk_n - c_done_clk <= 4) n_rep = n_rep + 1;

    // ---------------------------------------------------------------- scenario
    task clocks; input integer n; begin repeat (n) @(posedge clk); #1; end endtask
    task press; begin
        @(posedge clk); #1; next_press = 1'b1; @(posedge clk); #1; next_press = 1'b0;
        while (!commit_p) @(posedge clk); #1;
    end endtask
    task wait_req; input integer n; input integer tmo; integer n0, t0; begin
        n0 = n_req; t0 = clk_n;
        while (n_req < n0 + n && clk_n - t0 < tmo) @(posedge clk); #1;
    end endtask
    task reset_all; begin
        while (seg_due) begin @(posedge clk); #1; end   // r3: no reset with a segment check pending (prog21_r2_复核.md)
        rst = 1'b1; mrst_n = 1'b0; clocks(10); rst = 1'b0; mrst_n = 1'b1;
        for (k0 = 0; k0 < 4; k0 = k0 + 1) tb_ptr[k0] = 0;
        d_b = 0; d_it = 0; d_j = 0;
    end endtask
    integer k, it_before, b3v, t0, b3x = -1;
    integer vis_b3 [0:4];
    initial for (k0 = 0; k0 < 5; k0 = k0 + 1) vis_b3[k0] = 0;
    always @(posedge clk) if (!rst && u_ctl.u_prog.visit && u_ctl.u_prog.board == 2'd2) vis_b3[u_ctl.u_prog.vit] = vis_b3[u_ctl.u_prog.vit] + 1;
    initial begin
        $display("tb_clip_pc8c: V-R3 r2c phase B only, model advance at the item end, clips in the closed loop (SEQ_DIV %0d, AP %0d, RL %0d, N %0d / %0d / %0d / %0d)", SEQ_DIV, AP, RL,
                 nsamp[17:0], nsamp[35:18], nsamp[53:36], nsamp[71:54]);
        for (k = 0; k < SLOT0 + 4 * SLOT; k = k + 1) mem[k] = 32'hxxxxxxxx;
        for (k = 0; k < 4 * SLOT; k = k + 1) mem[SLOT0 + k] = {k[15:0] * 16'd40503 + 16'd17, k[15:0] * 16'd29 ^ 16'h8001};
        for (k = 0; k < 4; k = k + 1) clip_req_wait[k] = 1'b0;
`ifdef SMOKE24
        // ---- e24b phase D: no clip (clip_ok 0000)
        phase = 3; d_on = 1; clip_ok = 4'b0000; sw_auto = 1'b0; tb_auto = 1'b0;
        reset_all;
        while (auto_mode) @(posedge clk); #1;
        dd_n = n_req; press; press;                          // board 3 (index 2)
        wait_req(1, 10000000);
        dd_first = u_ctl.u_prog.cb == 2'd2 && lg_clip[n_req - 1] < 0 && u_ctl.u_prog.el_mode == 2'd0 && seq_prog == 4'd2;
        $display("  info D: board 1/2 then board 3: requests %0d, last board %0d clip %0d mode %0d row %0d", n_req - dd_n,
                 u_ctl.u_prog.cb, lg_clip[n_req - 1], u_ctl.u_prog.el_mode, seq_prog);
        dd_n = n_req; clocks(2500000);                       // 0.1 s: nothing more, nothing playing
        dd_quiet = n_req == dd_n && !act_clip && u_ctl.u_prog.cb == 2'd2 && u_ctl.u_prog.item == 3'd0 && !seq_hold;
        press; wait_req(1, 10000000);                        // leave: board 4
        dd_exit = n_req > dd_n && u_ctl.u_prog.cb == 2'd3 && idx == 2'd3;
        dd_v = vis_b3[0];
        press; press; press; wait_req(1, 10000000);          // boards 1, 2, 3 (each visit issues its first element)
        while (u_ctl.u_prog.cb != 2'd2) wait_req(1, 10000000);
        clocks(1000);
        dd_reent = vis_b3[0] == dd_v + 1 && u_ctl.u_prog.item == 3'd0 && lg_clip[n_req - 1] < 0 && seq_prog == 4'd2;
        dd_n = n_req; dd_t = clk_n; clip_ok = 4'b0001;       // the clip load arrives late
        wait_req(1, 10000000);
        dd_late = n_req == dd_n + 1 && lg_clip[n_req - 1] == 0 && clk_n - dd_t <= 416667 && seq_prog == 4'd3;
        $display("  info D: late clip_ok 0001 on the silence -> request clip %0d after %0d clocks, row %0d", lg_clip[n_req - 1], clk_n - dd_t, seq_prog);
        wait_req(1, 100000000);                              // clip 0 again (the only enabled one)
        // automatic, no clip: the carousel passes board 3 (silence, no hold)
        clip_ok = 4'b0000; sw_auto = 1'b1; tb_auto = 1'b1;
        reset_all;
        dd_v = vis_b3[0]; dd_t = clk_n;
        k = 0; while (k < 6 && clk_n - dd_t < 200000000) begin @(posedge clk); if (commit_p) k = k + 1; end
        dd_auto = k == 6 && vis_b3[0] > dd_v;
        $display("  info D auto: %0d picture changes in %0d clocks, board-3 silent visits %0d", k, clk_n - dd_t, vis_b3[0] - dd_v);
        dd_t = clk_n; while (!(u_ctl.u_prog.cb == 2'd2 && u_ctl.u_prog.item == 3'd0 && !u_ctl.u_prog.ld && !u_ctl.u_prog.visit) && clk_n - dd_t < 100000000) begin @(posedge clk); #1; end
        clocks(100);
        dd_n = n_req; dd_t = clk_n; clip_ok = 4'b0010;
        wait_req(1, 10000000);
        dd_alate = n_req == dd_n + 1 && lg_clip[n_req - 1] == 1 && clk_n - dd_t <= 416667 && seq_prog == 4'd4;
        $display("  info D auto: late clip_ok 0010 on the silence -> request clip %0d after %0d clocks, row %0d", lg_clip[n_req - 1], clk_n - dd_t, seq_prog);
        clocks(2000);
        $display("SMOKE24 D: requests %0d, mon_b3 %0d, monp %0d, bad_seq %0d, bad_prog %0d, first %0d quiet %0d exit %0d reent %0d late %0d auto %0d alate %0d",
                 n_req, mon_b3, monp, bad_seq, bad_prog, dd_first, dd_quiet, dd_exit, dd_reent, dd_late, dd_auto, dd_alate);
        $finish;
`endif
`ifndef SMOKE24B
        // ---- e21 phase A: clip_ok 1111, manual, every board (boards 1..4 = index 0..3)
        phase = 0; clip_ok = 4'b1111; sw_auto = 1'b0; tb_auto = 1'b0;
        reset_all;
        while (auto_mode) @(posedge clk); #1;
        wait_req(12, 400000000);                             // board 1: the item twice (6 elements)
        press; wait_req(8, 400000000);                       // board 2: twice (262, 266, rest, 262+266)
        press; wait_req(6, 400000000);                       // board 3: clips 0..3, clip 0 (direct wrap), clip 1 (e24b)
        press; wait_req(16, 400000000);                      // board 4: scales 0 and 1
        press; wait_req(3, 400000000);                       // back to board 1
        $display("  info phase A: requests %0d, visits %0d, clip ends %0d %0d %0d %0d", n_req, n_vis, done_cl[0], done_cl[1], done_cl[2], done_cl[3]);
        check(n_b2dual >= 2 && n_b3sil_abc == 0 && n_wrap > 0 && done_cl[0] > 0 && done_cl[1] > 0 && done_cl[2] > 0 && done_cl[3] > 0,
              "e24b coverage A: board 2 single-then-dual twice, board 3 no item-0 request, clip 3 -> clip 0 directly, every clip ends");
`endif
        // ---- phase B: clip_ok 0101, manual on board 3
        phase = 1;
        clip_ok = 4'b0000; sw_auto = 1'b0; tb_auto = 1'b0;
        reset_all;
        clocks(1000); clip_ok = 4'b0101;                   // known only after the boot load (clip_ok_v)
        while (auto_mode) @(posedge clk); #1;
        press; press;                                         // board 3 (index 2)
        wait_req(4, 200000000);                               // e24b: clip 0, clip 2, clip 0, clip 2 (no item 0)
        it_before = u_ctl.u_prog.item; b3x = m_next(2, it_before);   // r2: expected next item under phase B's clip_ok
        press; clocks(20000); press; clocks(20000); press; clocks(20000); press;    // around and back to board 3
        wait_req(1, 10000000);
        b3v = u_ctl.u_prog.item;
        wait_req(2, 200000000);
        clocks(2000);
`ifdef SMOKE24B
        $display("SMOKE24B phase B: clip ends %0d %0d %0d %0d, manual skips %0d, item before leaving %0d, after coming back %0d (expected %0d), mon_b3 %0d, monp %0d, bad_seq %0d",
                 done_clb[0], done_clb[1], done_clb[2], done_clb[3], n_iend_m_skip, it_before, b3v, b3x, mon_b3, monp, bad_seq);
        $finish;
`endif
        // ---- e21 phase C: automatic (AP 0.5 s), six picture changes
        phase = 2; clip_ok = 4'b1111; sw_auto = 1'b1; tb_auto = 1'b1;
        reset_all;
        k = 0; while (k < 6) begin @(posedge clk); if (commit_p) k = k + 1; end
        wait_req(2, 400000000);
        $display("  info phase C: requests %0d, visits %0d", n_req, n_vis);
        // ---- e24b phase D: no clip (clip_ok 0000)
        phase = 3; d_on = 1; clip_ok = 4'b0000; sw_auto = 1'b0; tb_auto = 1'b0;
        reset_all;
        while (auto_mode) @(posedge clk); #1;
        dd_n = n_req; press; press;                          // board 3 (index 2)
        wait_req(1, 10000000);
        dd_first = u_ctl.u_prog.cb == 2'd2 && lg_clip[n_req - 1] < 0 && u_ctl.u_prog.el_mode == 2'd0 && seq_prog == 4'd2;
        $display("  info D: board 1/2 then board 3: requests %0d, last board %0d clip %0d mode %0d row %0d", n_req - dd_n,
                 u_ctl.u_prog.cb, lg_clip[n_req - 1], u_ctl.u_prog.el_mode, seq_prog);
        dd_n = n_req; clocks(2500000);                       // 0.1 s: nothing more, nothing playing
        dd_quiet = n_req == dd_n && !act_clip && u_ctl.u_prog.cb == 2'd2 && u_ctl.u_prog.item == 3'd0 && !seq_hold;
        press; wait_req(1, 10000000);                        // leave: board 4
        dd_exit = n_req > dd_n && u_ctl.u_prog.cb == 2'd3 && idx == 2'd3;
        dd_v = vis_b3[0];
        press; press; press; wait_req(1, 10000000);          // boards 1, 2, 3 (each visit issues its first element)
        while (u_ctl.u_prog.cb != 2'd2) wait_req(1, 10000000);
        clocks(1000);
        dd_reent = vis_b3[0] == dd_v + 1 && u_ctl.u_prog.item == 3'd0 && lg_clip[n_req - 1] < 0 && seq_prog == 4'd2;
        dd_n = n_req; dd_t = clk_n; clip_ok = 4'b0001;       // the clip load arrives late
        wait_req(1, 10000000);
        dd_late = n_req == dd_n + 1 && lg_clip[n_req - 1] == 0 && clk_n - dd_t <= 416667 && seq_prog == 4'd3;
        $display("  info D: late clip_ok 0001 on the silence -> request clip %0d after %0d clocks, row %0d", lg_clip[n_req - 1], clk_n - dd_t, seq_prog);
        wait_req(1, 100000000);                              // clip 0 again (the only enabled one)
        // automatic, no clip: the carousel passes board 3 (silence, no hold)
        clip_ok = 4'b0000; sw_auto = 1'b1; tb_auto = 1'b1;
        reset_all;
        dd_v = vis_b3[0]; dd_t = clk_n;
        k = 0; while (k < 6 && clk_n - dd_t < 200000000) begin @(posedge clk); if (commit_p) k = k + 1; end
        dd_auto = k == 6 && vis_b3[0] > dd_v;
        $display("  info D auto: %0d picture changes in %0d clocks, board-3 silent visits %0d", k, clk_n - dd_t, vis_b3[0] - dd_v);
        dd_t = clk_n; while (!(u_ctl.u_prog.cb == 2'd2 && u_ctl.u_prog.item == 3'd0 && !u_ctl.u_prog.ld && !u_ctl.u_prog.visit) && clk_n - dd_t < 100000000) begin @(posedge clk); #1; end
        clocks(100);
        dd_n = n_req; dd_t = clk_n; clip_ok = 4'b0010;
        wait_req(1, 10000000);
        dd_alate = n_req == dd_n + 1 && lg_clip[n_req - 1] == 1 && clk_n - dd_t <= 416667 && seq_prog == 4'd4;
        $display("  info D auto: late clip_ok 0010 on the silence -> request clip %0d after %0d clocks, row %0d", lg_clip[n_req - 1], clk_n - dd_t, seq_prog);
        clocks(2000);
        $display("  info phase B: clip ends %0d %0d %0d %0d, manual skips %0d, item before leaving %0d, after coming back %0d",
                 done_clb[0], done_clb[1], done_clb[2], done_clb[3], n_iend_m_skip, it_before, b3v);
        $display("  info: requests %0d (clips %0d), clip samples %0d, max wait %0d ticks, clip pcm samples %0d, clip exec events %0d",
                 n_req, n_cl_req, n_q, max_wait, n_pcm_clip, n_exec_clip);
        // e24b
        check(mon_b3 == 0, "e24b legality: board 3 never a pure tone; a non-clip request there = silence, only while no clip");
        check(dd_first && n_b3sil_d > 0, "e24b D: no clips -> board 3 plays the silence (mode 0) on row 2");
        check(dd_quiet, "e24b D: the silence holds: no new request for 0.1 s, no clip playing, no hold");
        check(dd_exit, "e24b D: a key press leaves the silent board 3 (board 4 next)");
        check(dd_reent, "e24b D: coming back to board 3 without clips -> the silence again");
        check(dd_late, "e24b D: a clip enabled late during the silence -> its request within one video frame (row 3)");
        check(dd_auto, "e24b D: automatic without clips: 6 picture changes, board 3 visited (no wait on the silence)");
        check(dd_alate, "e24b D: automatic, a clip enabled late during the silence -> its request within one video frame (row 4)");
        // legality
        check(monp == 0, "V-R3 legality: LOCAL requests hard; clip requests only on board 3, for clip_ok clips, single / sine / 393 Hz");
        // behaviour
        check(bad_seq == 0, "V-R3 behaviour: board-3 rotation / repeat / next item over the enabled items = model (both phases)");
        check(bad_dur == 0, "V-R3 behaviour: timed elements +-1 sample");
        check(bad_len == 0, "V-R3 behaviour: a clip ends (done) after its 2N samples, <= 2 ticks after 2N from its start");
        check(bad_q == 0 && bad_src == 0, "V-R3 behaviour: every clip tick latches the 2x-interpolated slot sample; smp_src = 80 | n+1 exactly");
        check(bad_pcm == 0 && n_pcm_clip > 40000, "V-R3 behaviour: clip pcm = ((4c) G + 2^19) >>> 20 with the ramp level (bit exact)");
        check(n_exec_clip == n_cstart && n_cstart > 0, "V-R3 behaviour: every started clip request reports its execution on its start sample (source 80 | n+1)");
        check(bad_end == 0, "V-R3 behaviour: a clip element ends at its clip_done (the next request <= 4 clocks later)");
        check(!c_under && max_wait <= 1 && !m_ovf, "V-R3 behaviour: no underrun, <= 1 waiting tick, no clip_fetch overflow");
        check(bad_chg == 0, "V-R3 behaviour: automatic change on a clip: <= 0.5 s left -> at the clip end, else at once");
        // coverage
        check(done_clb[0] > 0 && done_clb[2] > 0 && done_clb[1] == 0 && done_clb[3] == 0, "V-R3 coverage: phase B the enabled clips to their end, disabled ones never");
        check(n_iend_m_skip > 0 && b3v == b3x, "V-R3 coverage: manual item ends skip disabled items; the visit after coming back continues");
        // e21
        $display("  info e21 r2: segment value checks %0d (bad %0d), segment changes %0d one clock after an s7 ack, %0d otherwise", n_segchk, bad_segval, n_segchg, bad_segchg);
        $display("  info e21: segment checks %0d, board 1 seg 0..5 %0d %0d %0d %0d %0d %0d, board 2 seg 0..3 %0d %0d %0d %0d; visit -> first element max %0d clocks; element -> ev_exec max %0d clocks (clip %0d), %0d events; stale segment clocks %0d (longest %0d)",
                 n_segchk, n_segv[0], n_segv[1], n_segv[2], n_segv[3], n_segv[4], n_segv[5], n_segv[8], n_segv[9], n_segv[10], n_segv[11],
                 max_vdly, max_xdly, max_xdly_c, n_x, n_stale, max_stale);
        check(bad_seg == 0 && n_segchk == n_req, "V-PROG21 seq_seg = position of the executed element (after each request), changes only 1 clock after an s7 ack");
        check(n_segv[0] > 0 && n_segv[1] > 0 && n_segv[2] > 0 && n_segv[3] > 0 && n_segv[4] > 0 && n_segv[5] > 0 &&
              n_segv[8] > 0 && n_segv[9] > 0 && n_segv[10] > 0 && n_segv[11] > 0, "V-PROG21 coverage: board 1 segments 0..5, board 2 segments 0..3");
        check(bad_prog == 0, "V-PROG21 programme row = the current item (1: 0, 2: 1, 3: 2 + item, 4: 7 + item)");
        check(max_vdly <= 416667, "V-PROG21 a visit's first element executes within one video frame (16.7 ms)");
        check(max_stale <= 416667, "V-PROG21 the previous item's segment shows at most one video frame on a segmented row");
        check(max_xdly <= 416667 && n_x > 0, "V-PROG21 an executed element reaches the synth (ev_exec) within one video frame");
        if (fails == 0) $display("RESULT: PASS (%0d checks)", checks);
        else $display("RESULT: FAIL (%0d of %0d checks)", fails, checks);
        $finish;
    end
endmodule
