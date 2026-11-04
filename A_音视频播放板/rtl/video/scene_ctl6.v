`timescale 1ns/1ps

// 任务11-S8 e21 (实施契约-e21b13 §1): scene control from scene_ctl5. Style 0 (direct) and the SCENE / NEXT / local
// arbitration, queues, status codes and the watchdog of phase 1 / 3 are those of scene_ctl5. Changes for the scan
// transitions (mask = 1):
//   - Phase 1 (closing) ends at mk_closed: phase 2 (covered) is entered before the goto. Phase 2 issues the goto when
//     the target can be shown: a picture 0..3 at once; slot 5 (SCENE index 4, CAP_S5) only when s5_ready (slot 5 holds
//     the latest LOAD completely). The display sees phase 1 until the commit (phase_d), so its scene adoption rules
//     (adopt only after the commit) are unchanged.
//   - Reveal (phase 3) when the goto is committed, at least `hold` frames (frame_start) of phase 2 have passed and the
//     UI rule holds (a SCENE with gen != 0: its page adopted or UI_WAIT after the commit; others: none). hold = HOLD_L
//     for a chapter transition (SCENE style 2; the automatic carousel = loc_req with loc_timer), else HOLD_S.
//   - Slot 5 not ready after T_LOAD of phase 2 (or a newer SCENE queued, or ui_clear): goto the fallback picture instead
//     (fallback, b165 bit 3, cc_fb = the chapter card's "background not loaded" line for HOLD_FB more frames unless a
//     newer SCENE waits; FB = the content's row-table picture: songs PIC2, report PIC4). Phase 2 never lasts more than T_COVER: then the goto is cancelled if not committed and the
//     curtain opens (no endless cover).
//   - A SCENE queued during phase 2 (e.g. KEY1 long -> HOME) is taken inside the cover: the hold and the UI wait of
//     the current one end at once (after its commit or fallback), the queued SCENE becomes the current one in phase 2
//     without closing again (status 01 was sent when it was queued; its own goto / 06 follow).
//   - WD (phase 1 / 3) = 500 ms for the 18-frame curtain.
//   - LOAD (code 05, CAP_S5): content p_index 0..2 (0 茉莉花, 1 友谊地久天长, 2 结案), gen p_style; status 06 at once
//     (85 for a bad content); ld_req / ld_c / ld_g to the slot-5 loader. The chapter card of a SCENE to slot 5 is
//     4 + the content of the latest LOAD.
//   - Chapter card: cc_on (phase 2 of a chapter transition), cc_card 0..3 board 1..4, 4..6 slot-5 contents; cc_fb.
// b165 = {phase, 2'b00, fallback, slot 5 shown, picture index}.
module scene_ctl6 #(
    parameter integer UI_WAIT  = 10000000,        // 400 ms at 25 MHz
    parameter integer WD       = 12500000,        // 500 ms
    parameter integer T_LOAD   = 62500000,        // 2.5 s
    parameter integer T_COVER  = 75000000,        // 3.0 s
    parameter integer HOLD_L   = 54,              // frames
    parameter integer HOLD_S   = 6,
    parameter integer HOLD_FB  = 30,
    parameter integer CAP_S5   = 1
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        cmd,                // new SCENE / LOAD command (link master, once per id)
    input  wire [7:0]  cmd_code,           // 04 SCENE, 05 LOAD
    input  wire [7:0]  cmd_id,
    input  wire [7:0]  p_index,
    input  wire [7:0]  p_style,
    input  wire [7:0]  p_gen,
    input  wire        nx_cmd,
    input  wire [7:0]  nx_dir,
    input  wire        cmd_any,
    input  wire        loc_req,
    input  wire        loc_timer,          // e21: loc_req is the automatic carousel (chapter card)
    input  wire        med,
    input  wire        playing,
    input  wire [1:0]  play_index,
    input  wire        play_s5,            // e21: slot 5 is the committed picture
    input  wire        commit,
    input  wire        commit_goto,
    input  wire        commit_now,
    input  wire        frame_start,        // e21: hold frames
    input  wire        mk_closed,
    input  wire        mk_opened,
    input  wire        ui_adopt,
    input  wire [7:0]  ui_adopt_gen,
    input  wire        ui_clear,
    input  wire        s5_ready,           // e21: slot 5 holds the latest LOAD
    input  wire        s5_res,             // e21 P2c: the result of the latest LOAD has arrived (with !s5_ready: failed)
    output reg         st_we,
    output reg  [7:0]  st_id,
    output reg  [7:0]  st_val,
    output reg         goto_req,
    output reg  [1:0]  goto_index,
    output reg         goto_s5,            // e21: with goto_req: slot 5
    output reg         goto_cancel,
    output reg  [1:0]  phase,
    output wire [1:0]  phase_d,            // e21: phase for the display (1 until the commit)
    output reg  [1:0]  mk_mode,
    output wire        mk_on,
    output wire        sc_busy,
    output reg         lc_clear,
    output reg  [7:0]  sc_gen,
    output reg  [1:0]  sc_index,
    output reg         sc_start,
    output reg         sc_commit,
    output reg         ld_req,             // e21: one clock, LOAD to the slot-5 loader
    output reg  [1:0]  ld_c,
    output reg  [7:0]  ld_g,
    output wire        cc_on,              // e21: chapter card shown (with mk_mode 2)
    output reg  [2:0]  cc_card,
    output reg         cc_fb,
    output wire [7:0]  b165,
    output reg  [15:0] n_done,
    output reg  [15:0] n_timeout,
    output reg  [15:0] n_wd
);
    localparam [7:0] ST_PEND = 8'h01, ST_NDONE = 8'h02, ST_DONE = 8'h06, ST_NCANCEL = 8'h84,
                     ST_BADPAR = 8'h85, ST_NOPIC = 8'h87, ST_WD = 8'h88;
    localparam [1:0] K_SCN = 2'd0, K_NEXT = 2'd1, K_LOC = 2'd2;
    localparam integer TW = (UI_WAIT <= 2) ? 1 : $clog2(UI_WAIT);
    localparam integer DW = (WD <= 2) ? 1 : $clog2(WD);
    localparam integer CW = $clog2(T_COVER + 1);

    reg [7:0]    cur_id;
    reg [1:0]    kind;
    reg          mask;
    reg          g_sent;
    reg          cm;                       // e21: the goto of this transition is committed
    reg          tgt5;                     // e21: target slot 5
    reg          chap;                     // e21: chapter transition (long hold, card)
    reg          fb;                       // e21: fell back (b165)
    reg [6:0]    hold, hcnt;               // e21: frames to hold / held in phase 2
    reg [CW-1:0] ctim;                     // e21: clocks of phase 2
    reg          abort;
    reg [TW-1:0] timer;
    reg          ui_ok;                    // e21: the UI rule holds (latched)
    reg [DW-1:0] wd;
    reg          q_v;
    reg [7:0]    q_id, q_gen, q_sty;
    reg [2:0]    q_idx;
    reg          qn_v;
    reg [7:0]    qn_id;
    reg          qn_dir;
    reg [1:0]    s5c;                      // e21: content of the latest LOAD
    reg [1:0]    tgt;                      // e22: goto target of phase 2 (SCENE: = sc_index; NEXT / local: current +-1)

    assign b165    = {phase, 2'b00, fb, play_s5, play_index};
    assign mk_on   = mask && phase != 2'd0;
    assign sc_busy = kind == K_SCN && phase != 2'd0;
    assign phase_d = (phase == 2'd2 && mask && !cm) ? 2'd1 : phase;
    assign cc_on   = chap && phase == 2'd2;

    wire scn_code = cmd_code == 8'h04;
    wire par_ok   = (p_index <= 8'd3 || (CAP_S5 != 0 && p_index == 8'd4)) &&
                    (p_style <= 8'd1 || (CAP_S5 != 0 && p_style == 8'd2));
    wire ld_ok    = CAP_S5 != 0 && p_index <= 8'd2;
    wire hold_done = hcnt >= hold;
    // row-table picture (and fallback picture) of a slot-5 content: songs PIC2 (校律, the keypad table), report PIC4
    function [1:0] s5_pic; input [1:0] c; s5_pic = (c == 2'd2) ? 2'd3 : 2'd1; endfunction

    task start_scene;
        input [7:0] id;
        input [2:0] idx;
        input [7:0] gen;
        input [1:0] sty;
        begin
            st_we <= 1'b1; st_id <= id;
            if (!playing) begin
                st_val <= ST_NOPIC;
            end else begin
                st_val     <= ST_PEND;
                cur_id     <= id;
                kind       <= K_SCN;
                mask       <= sty != 2'd0;
                chap       <= sty == 2'd2;
                hold       <= (sty == 2'd2) ? HOLD_L[6:0] : HOLD_S[6:0];
                cc_card    <= idx[2] ? 3'd4 + {1'b0, s5c} : {1'b0, idx[1:0]};
                tgt5       <= idx[2];
                sc_gen     <= gen;
                sc_index   <= idx[2] ? s5_pic(s5c) : idx[1:0];
                tgt        <= idx[2] ? s5_pic(s5c) : idx[1:0];
                sc_start   <= 1'b1;
                goto_req   <= sty == 2'd0;        // style 0: at once (as S3; never slot 5: par_ok)
                goto_index <= idx[1:0];
                goto_s5    <= 1'b0;
                g_sent     <= sty == 2'd0;
                cm         <= 1'b0;
                fb         <= 1'b0;
                cc_fb      <= 1'b0;
                abort      <= 1'b0;
                phase      <= 2'd1;
                mk_mode    <= (sty != 2'd0) ? 2'd1 : 2'd0;
                wd         <= {DW{1'b0}};
            end
        end
    endtask
    task start_next;
        input [7:0] id;
        input       prev;
        input       is_cmd;
        input       is_tm;
        begin
            cur_id     <= id;
            kind       <= is_cmd ? K_NEXT : K_LOC;
            mask       <= med;
            chap       <= med && is_tm;
            hold       <= is_tm ? HOLD_L[6:0] : HOLD_S[6:0];
            cc_card    <= {1'b0, prev ? play_index - 2'd1 : play_index + 2'd1};
            tgt5       <= 1'b0;
            goto_index <= prev ? play_index - 2'd1 : play_index + 2'd1;
            tgt        <= prev ? play_index - 2'd1 : play_index + 2'd1;   // e22: phase 2 goes here (was sc_index)
            goto_s5    <= 1'b0;
            goto_req   <= !med;
            g_sent     <= !med;
            cm         <= 1'b0;
            fb         <= 1'b0;
            cc_fb      <= 1'b0;
            abort      <= 1'b0;
            phase      <= 2'd1;
            mk_mode    <= med ? 2'd1 : 2'd0;
            wd         <= {DW{1'b0}};
        end
    endtask
    task finish;
        input [7:0] v;
        begin
            if (kind != K_LOC) begin st_we <= 1'b1; st_id <= cur_id; st_val <= v; end
        end
    endtask
    task reveal;                             // phase 2 -> 3 (scan) or 0
        begin
            phase <= mask ? 2'd3 : 2'd0; mk_mode <= mask ? 2'd3 : 2'd0; wd <= {DW{1'b0}};
        end
    endtask

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st_we <= 1'b0; st_id <= 8'd0; st_val <= 8'd0;
            goto_req <= 1'b0; goto_index <= 2'd0; goto_s5 <= 1'b0; goto_cancel <= 1'b0; lc_clear <= 1'b0;
            phase <= 2'd0; mk_mode <= 2'd0; sc_gen <= 8'd0; sc_index <= 2'd0; sc_start <= 1'b0; sc_commit <= 1'b0;
            cur_id <= 8'd0; kind <= K_SCN; mask <= 1'b0; g_sent <= 1'b0; abort <= 1'b0;
            cm <= 1'b0; tgt5 <= 1'b0; chap <= 1'b0; fb <= 1'b0; hold <= 7'd0; hcnt <= 7'd0; ctim <= {CW{1'b0}};
            cc_card <= 3'd0; cc_fb <= 1'b0; ui_ok <= 1'b0;
            timer <= {TW{1'b0}}; wd <= {DW{1'b0}};
            q_v <= 1'b0; q_id <= 8'd0; q_gen <= 8'd0; q_sty <= 8'd0; q_idx <= 3'd0;
            qn_v <= 1'b0; qn_id <= 8'd0; qn_dir <= 1'b0;
            ld_req <= 1'b0; ld_c <= 2'd0; ld_g <= 8'd0; s5c <= 2'd0; tgt <= 2'd0;
            n_done <= 16'd0; n_timeout <= 16'd0; n_wd <= 16'd0;
        end else begin
            st_we       <= 1'b0;
            goto_req    <= 1'b0;
            goto_cancel <= 1'b0;
            lc_clear    <= 1'b0;
            sc_start    <= 1'b0;
            sc_commit   <= 1'b0;
            ld_req      <= 1'b0;
            if (phase == 2'd1 || phase == 2'd3) begin
                if (wd != WD - 1) wd <= wd + 1'b1;
            end else
                wd <= {DW{1'b0}};

            case (phase)
                2'd1: begin
                    if (ui_clear) abort <= 1'b1;
                    if (!mask) begin
                        // style 0 / NEXT without a media page: as scene_ctl5
                        if (commit && commit_goto && g_sent) begin
                            sc_commit <= kind == K_SCN;
                            lc_clear  <= kind == K_NEXT;
                            finish(kind == K_SCN ? ST_DONE : ST_NDONE);
                            timer <= {TW{1'b0}}; wd <= {DW{1'b0}};
                            if (kind == K_SCN && sc_gen != 8'd0 && !abort && !ui_clear) begin
                                phase <= 2'd2; mk_mode <= 2'd0; cm <= 1'b1; hold <= 7'd0; hcnt <= 7'd0;
                                ctim <= {CW{1'b0}}; ui_ok <= 1'b0;
                            end else begin
                                phase <= 2'd0; mk_mode <= 2'd0;
                            end
                        end else if (!playing) begin
                            finish(kind == K_SCN ? ST_NOPIC : ST_NCANCEL);
                            phase <= 2'd0; mk_mode <= 2'd0;
                        end else if (wd == WD - 1 && !commit_now) begin
                            goto_cancel <= 1'b1;
                            finish(ST_WD);
                            phase <= 2'd0; mk_mode <= 2'd0; n_wd <= n_wd + 1'b1;
                        end
                    end else if (!playing) begin
                        finish(kind == K_SCN ? ST_NOPIC : ST_NCANCEL);
                        phase <= 2'd0; mk_mode <= 2'd0;
                    end else if (wd == WD - 1) begin
                        finish(ST_WD);                 // the curtain never closed (frames stopped)
                        phase <= 2'd0; mk_mode <= 2'd0; n_wd <= n_wd + 1'b1;
                    end else if (mk_closed) begin
                        phase <= 2'd2; mk_mode <= 2'd2;
                        hcnt <= 7'd0; ctim <= {CW{1'b0}}; ui_ok <= 1'b0; timer <= {TW{1'b0}};
                    end
                end
                2'd2: begin
                    if (ctim != T_COVER) ctim <= ctim + 1'b1;
                    if (frame_start && hcnt != 7'h7F) hcnt <= hcnt + 1'b1;
                    if (cm && timer != UI_WAIT - 1) timer <= timer + 1'b1;
                    if (!mask) begin
                        // style 0 with gen: the UI wait of scene_ctl5
                        if (ui_adopt && ui_adopt_gen == sc_gen) begin
                            phase <= 2'd0; mk_mode <= 2'd0; n_done <= n_done + 1'b1;
                        end else if (timer == UI_WAIT - 1) begin
                            phase <= 2'd0; mk_mode <= 2'd0; n_timeout <= n_timeout + 1'b1;
                        end else if ((commit && !commit_goto) || ui_clear) begin
                            phase <= 2'd0; mk_mode <= 2'd0;
                        end
                    end else begin
                        // goto when the target can be shown; fallback for slot 5
                        if (!g_sent) begin
                            if (!tgt5 || s5_ready) begin
                                goto_req <= 1'b1; goto_index <= tgt; goto_s5 <= tgt5; g_sent <= 1'b1;
                            end else if (ctim >= T_LOAD || q_v || ui_clear || s5_res) begin   // e21 P2c: failed -> at once
                                goto_req <= 1'b1; goto_index <= tgt; goto_s5 <= 1'b0; g_sent <= 1'b1;   // fallback: the row-table picture
                                fb <= 1'b1; cc_fb <= 1'b1; hcnt <= 7'd0;
                                hold <= (q_v || ui_clear) ? 7'd0 : HOLD_FB[6:0];
                            end
                        end
                        if (commit && commit_goto && g_sent && !cm) begin
                            cm <= 1'b1; timer <= {TW{1'b0}};
                            sc_commit <= kind == K_SCN;
                            finish(kind == K_SCN ? ST_DONE : ST_NDONE);
                        end
                        if (ui_adopt && kind == K_SCN && ui_adopt_gen == sc_gen) begin ui_ok <= 1'b1; n_done <= n_done + 1'b1; end
                        if (cm && timer == UI_WAIT - 1 && !ui_ok) begin ui_ok <= 1'b1; n_timeout <= n_timeout + 1'b1; end
                        if (ui_clear) abort <= 1'b1;
                        if (ctim == T_COVER) begin
                            // hard limit: open in any case
                            if (!cm) begin goto_cancel <= 1'b1; finish(ST_WD); n_wd <= n_wd + 1'b1; end
                            reveal;
                        end else if (cm && q_v && q_sty != 8'd0 && playing) begin
                            // a newer scan SCENE waits: take it inside the cover
                            q_v <= 1'b0;
                            cur_id <= q_id; sc_gen <= q_gen; sc_index <= q_idx[2] ? s5_pic(s5c) : q_idx[1:0]; tgt5 <= q_idx[2];
                            tgt <= q_idx[2] ? s5_pic(s5c) : q_idx[1:0]; kind <= K_SCN;   // e22
                            chap <= q_sty == 8'd2; hold <= (q_sty == 8'd2) ? HOLD_L[6:0] : HOLD_S[6:0];
                            cc_card <= q_idx[2] ? 3'd4 + {1'b0, s5c} : {1'b0, q_idx[1:0]};
                            sc_start <= 1'b1; g_sent <= 1'b0; cm <= 1'b0; fb <= 1'b0; cc_fb <= 1'b0; abort <= 1'b0;
                            hcnt <= 7'd0; ctim <= {CW{1'b0}}; ui_ok <= 1'b0; timer <= {TW{1'b0}};
                        end else if (cm && (hold_done || q_v || abort) &&
                                     (q_v || abort || kind != K_SCN || sc_gen == 8'd0 || ui_ok)) begin
                            reveal;
                        end else if (cm && commit && !commit_goto) begin
                            reveal;                    // a foreign picture change
                        end
                    end
                end
                2'd3: begin
                    if (mk_opened) begin
                        phase <= 2'd0; mk_mode <= 2'd0;
                    end else if (wd == WD - 1) begin
                        phase <= 2'd0; mk_mode <= 2'd0; n_wd <= n_wd + 1'b1;
                    end
                end
                default: ;
            endcase

            // commands and local requests (phase 0: start; otherwise queue / ignore)
            if (cmd && !scn_code) begin
                // LOAD (e21)
                st_we <= 1'b1; st_id <= cmd_id;
                if (ld_ok) begin
                    st_val <= ST_DONE; ld_req <= 1'b1; ld_c <= p_index[1:0]; ld_g <= p_style; s5c <= p_index[1:0];
                end else
                    st_val <= ST_BADPAR;
            end else if (cmd) begin
                qn_v <= 1'b0;
                if (!par_ok) begin
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADPAR;
                end else if (phase != 2'd0) begin
                    q_v <= 1'b1; q_id <= cmd_id; q_idx <= p_index[2:0]; q_gen <= p_gen; q_sty <= p_style;
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_PEND;
                end else
                    start_scene(cmd_id, p_index[2:0], p_gen, p_style[1:0]);
            end else if (nx_cmd) begin
                if (nx_dir > 8'd1) begin
                    qn_v <= 1'b0;
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADPAR;
                end else if (phase != 2'd0 || q_v) begin
                    qn_v <= 1'b1; qn_id <= cmd_id; qn_dir <= nx_dir[0];
                end else begin
                    qn_v <= 1'b0;
                    start_next(cmd_id, nx_dir[0], 1'b1, 1'b0);
                end
            end else begin
                if (cmd_any) qn_v <= 1'b0;
                if (q_v && phase == 2'd0) begin
                    q_v <= 1'b0;
                    start_scene(q_id, q_idx, q_gen, q_sty[1:0]);
                end else if (qn_v && phase == 2'd0 && !cmd_any) begin
                    qn_v <= 1'b0;
                    if (!playing) begin st_we <= 1'b1; st_id <= qn_id; st_val <= ST_NCANCEL; end
                    else start_next(qn_id, qn_dir, 1'b1, 1'b0);
                end else if (loc_req && phase == 2'd0 && med && playing && !q_v && !qn_v)
                    start_next(8'd0, 1'b0, 1'b0, loc_timer);
            end
            if (ui_clear) begin q_v <= 1'b0; qn_v <= 1'b0; end
        end
    end
endmodule
