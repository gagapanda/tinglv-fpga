`timescale 1ns/1ps

// Board A scene control for link V5 (任务08-S4, video_clk). From the S3 scene_ctl4 (style 0 behaviour kept
// clock for clock); adds the scan transition (style 1), the remote NEXT and the local picture change of a
// media page, all arbitrated here (任务08-S4设计/S4设计方案-20261022.md, review revision R3 / R5):
//   SCENE (cmd)    index 0..3, style 0 (direct, as S3) or 1 (scan), gen. 01 accepted, 06 committed,
//                  85 bad parameter, 87 pictures not playing, 88 cancelled by the watchdog (before a commit).
//   NEXT (nx_cmd)  direction 0 next / 1 previous (other: 85). Target = current picture +-1 (0 <-> 3 wraps),
//                  taken when the transition starts. With a media page shown (med): scan transition without a
//                  UI wait; otherwise a direct goto (the display clears the UI on the commit, lc_clear). 02 only
//                  when THIS transition's goto commits; 84 pictures not playing before the commit; 88 watchdog.
//   local (loc_req) A KEY2 / automatic timer of a media page (playback_control diverts them here): scan
//                  transition to the next picture, no status. Ignored while a transition is in progress.
// Priority on the same clock: SCENE > NEXT > local. While a transition is in progress (phase != 0) a SCENE is
// queued (one entry, newer replaces older, as S3) and a NEXT is queued in its own entry (cmd id + direction);
// any new command (cmd_any) drops a queued NEXT (the link master only reports the newest command); ui_clear
// drops both queues. Phase 0: the SCENE queue first, then the NEXT queue.
// Scan transitions (mask): phase 1 = closing (mk_mode 1); the display counts the closing frames on its own
// frame starts and reports mk_closed on the first frame it fully covers; only then the goto is requested, so
// the committed frame and the frame before it are fully covered. Commit -> 06 / 02; SCENE with gen != 0 ->
// phase 2 (mk_mode 2, covered) until the page of this gen is adopted / UI_WAIT / a foreign picture change /
// ui_clear, then phase 3 = opening (mk_mode 3) until the display reports mk_opened -> phase 0. Others go from
// the commit to phase 3. mk_on = a scan transition is in progress (audio gate, I4).
// Watchdog (WD cycles of phase 1 or 3): phase 1 without a commit -> goto_cancel (playback_control drops the
// request; no asynchronous picture change), status 88 for a command, phase 0 (the mask goes at the next
// frame); phase 3 -> phase 0 (the new picture stays). Phase 2 only has UI_WAIT. Style 0 phase 1 also has the
// watchdog (S3 had none; it only matters when frames stop). The watchdog never fires on the clock on which
// playback_control commits (commit_now): that commit is then reported next clock as a normal commit.
// b165 = A byte 165: {phase[1:0], 4'b0, current picture index}.
module scene_ctl5 #(
    parameter integer UI_WAIT = 10000000,         // 400 ms at 25 MHz
    parameter integer WD      = 7500000           // 300 ms
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        cmd,                // new SCENE command (link master, once per id)
    input  wire [7:0]  cmd_id,
    input  wire [7:0]  p_index,
    input  wire [7:0]  p_style,
    input  wire [7:0]  p_gen,
    input  wire        nx_cmd,             // new NEXT command (accepted by the link master: pictures playing)
    input  wire [7:0]  nx_dir,
    input  wire        cmd_any,            // any new command (drops a queued NEXT)
    input  wire        loc_req,            // local change request of a media page (playback_control)
    input  wire        med,                // a media page is shown (front page MEDIA flag, UI valid)
    input  wire        playing,            // images loaded, no colour bar, no reader error
    input  wire [1:0]  play_index,
    input  wire        commit,             // playback_control commit_pulse
    input  wire        commit_goto,        // ... of a goto
    input  wire        commit_now,         // playback_control commits on this clock (commit_pulse next clock)
    input  wire        mk_closed,          // display: this frame is fully covered (closing done)
    input  wire        mk_opened,          // display: this frame is not covered any more (opening done)
    input  wire        ui_adopt,           // display adopted a page (gen ui_adopt_gen)
    input  wire [7:0]  ui_adopt_gen,
    input  wire        ui_clear,           // link loss / new B session
    output reg         st_we,
    output reg  [7:0]  st_id,
    output reg  [7:0]  st_val,
    output reg         goto_req,
    output reg  [1:0]  goto_index,
    output reg         goto_cancel,
    output reg  [1:0]  phase,
    output reg  [1:0]  mk_mode,            // 0 none, 1 closing, 2 covered, 3 opening
    output wire        mk_on,
    output wire        sc_busy,            // a SCENE is in progress (the display's scene rules use only this)
    output reg         lc_clear,           // one clock: a NEXT without mask committed (display clears the UI)
    output reg  [7:0]  sc_gen,             // gen of the SCENE in progress
    output reg  [1:0]  sc_index,
    output reg         sc_start,           // one clock: a SCENE starts (sc_gen valid)
    output reg         sc_commit,          // one clock: its picture is committed
    output wire [7:0]  b165,
    output reg  [15:0] n_done,             // diagnostics
    output reg  [15:0] n_timeout,
    output reg  [15:0] n_wd
);
    localparam [7:0] ST_PEND = 8'h01, ST_NDONE = 8'h02, ST_DONE = 8'h06, ST_NCANCEL = 8'h84,
                     ST_BADPAR = 8'h85, ST_NOPIC = 8'h87, ST_WD = 8'h88;
    localparam [1:0] K_SCN = 2'd0, K_NEXT = 2'd1, K_LOC = 2'd2;
    localparam integer TW = (UI_WAIT <= 2) ? 1 : $clog2(UI_WAIT);
    localparam integer DW = (WD <= 2) ? 1 : $clog2(WD);

    reg [7:0]    cur_id;
    reg [1:0]    kind;
    reg          mask;                     // this transition is a scan transition
    reg          g_sent;                   // goto requested
    reg          abort;                    // ui_clear before the commit
    reg [TW-1:0] timer;
    reg [DW-1:0] wd;
    reg          q_v;
    reg [7:0]    q_id, q_gen, q_sty;
    reg [1:0]    q_idx;
    reg          qn_v;
    reg [7:0]    qn_id;
    reg          qn_dir;

    assign b165  = {phase, 4'd0, play_index};
    assign mk_on = mask && phase != 2'd0;
    assign sc_busy = kind == K_SCN && phase != 2'd0;

    wire par_ok = p_index <= 8'd3 && p_style <= 8'd1;

    task start_scene;
        input [7:0] id;
        input [1:0] idx;
        input [7:0] gen;
        input       sty;
        begin
            st_we <= 1'b1; st_id <= id;
            if (!playing) begin
                st_val <= ST_NOPIC;
            end else begin
                st_val     <= ST_PEND;
                cur_id     <= id;
                kind       <= K_SCN;
                mask       <= sty;
                sc_gen     <= gen;
                sc_index   <= idx;
                sc_start   <= 1'b1;
                goto_req   <= !sty;            // style 0: at once (as S3); style 1: when covered
                goto_index <= idx;
                g_sent     <= !sty;
                abort      <= 1'b0;
                phase      <= 2'd1;
                mk_mode    <= sty ? 2'd1 : 2'd0;
                wd         <= {DW{1'b0}};
            end
        end
    endtask
    task start_next;                         // remote NEXT (id != 0) or local (id = 0)
        input [7:0] id;
        input       prev;
        input       is_cmd;
        begin
            cur_id     <= id;
            kind       <= is_cmd ? K_NEXT : K_LOC;
            mask       <= med;
            goto_index <= prev ? play_index - 2'd1 : play_index + 2'd1;
            goto_req   <= !med;
            g_sent     <= !med;
            abort      <= 1'b0;
            phase      <= 2'd1;
            mk_mode    <= med ? 2'd1 : 2'd0;
            wd         <= {DW{1'b0}};
        end
    endtask
    task finish;                             // terminal status of the command of this transition
        input [7:0] v;
        begin
            if (kind != K_LOC) begin st_we <= 1'b1; st_id <= cur_id; st_val <= v; end
        end
    endtask

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st_we <= 1'b0; st_id <= 8'd0; st_val <= 8'd0;
            goto_req <= 1'b0; goto_index <= 2'd0; goto_cancel <= 1'b0; lc_clear <= 1'b0;
            phase <= 2'd0; mk_mode <= 2'd0; sc_gen <= 8'd0; sc_index <= 2'd0; sc_start <= 1'b0; sc_commit <= 1'b0;
            cur_id <= 8'd0; kind <= K_SCN; mask <= 1'b0; g_sent <= 1'b0; abort <= 1'b0;
            timer <= {TW{1'b0}}; wd <= {DW{1'b0}};
            q_v <= 1'b0; q_id <= 8'd0; q_gen <= 8'd0; q_sty <= 8'd0; q_idx <= 2'd0;
            qn_v <= 1'b0; qn_id <= 8'd0; qn_dir <= 1'b0;
            n_done <= 16'd0; n_timeout <= 16'd0; n_wd <= 16'd0;
        end else begin
            st_we       <= 1'b0;
            goto_req    <= 1'b0;
            goto_cancel <= 1'b0;
            lc_clear    <= 1'b0;
            sc_start    <= 1'b0;
            sc_commit   <= 1'b0;
            if (phase == 2'd1 || phase == 2'd3) begin
                if (wd != WD - 1) wd <= wd + 1'b1;
            end else
                wd <= {DW{1'b0}};

            case (phase)
                2'd1: begin
                    if (ui_clear) abort <= 1'b1;
                    if (commit && commit_goto && g_sent) begin
                        sc_commit <= kind == K_SCN;
                        lc_clear  <= kind == K_NEXT && !mask;
                        finish(kind == K_SCN ? ST_DONE : ST_NDONE);
                        timer <= {TW{1'b0}}; wd <= {DW{1'b0}};
                        if (kind == K_SCN && sc_gen != 8'd0 && !abort && !ui_clear) begin
                            phase <= 2'd2; mk_mode <= mask ? 2'd2 : 2'd0;
                        end else if (mask) begin
                            phase <= 2'd3; mk_mode <= 2'd3;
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
                    end else if (mask && !g_sent && mk_closed) begin
                        goto_req <= 1'b1; g_sent <= 1'b1;
                    end
                end
                2'd2: begin
                    timer <= timer + 1'b1;
                    if (ui_adopt && ui_adopt_gen == sc_gen) begin
                        phase <= mask ? 2'd3 : 2'd0; mk_mode <= mask ? 2'd3 : 2'd0; n_done <= n_done + 1'b1;
                    end else if (timer == UI_WAIT - 1) begin
                        phase <= mask ? 2'd3 : 2'd0; mk_mode <= mask ? 2'd3 : 2'd0; n_timeout <= n_timeout + 1'b1;
                    end else if ((commit && !commit_goto) || ui_clear) begin
                        phase <= mask ? 2'd3 : 2'd0; mk_mode <= mask ? 2'd3 : 2'd0;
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
            if (cmd) begin
                qn_v <= 1'b0;
                if (!par_ok) begin
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADPAR;
                end else if (phase != 2'd0) begin
                    q_v <= 1'b1; q_id <= cmd_id; q_idx <= p_index[1:0]; q_gen <= p_gen; q_sty <= p_style;
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_PEND;
                end else
                    start_scene(cmd_id, p_index[1:0], p_gen, p_style[0]);
            end else if (nx_cmd) begin
                if (nx_dir > 8'd1) begin
                    qn_v <= 1'b0;
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADPAR;
                end else if (phase != 2'd0 || q_v) begin
                    qn_v <= 1'b1; qn_id <= cmd_id; qn_dir <= nx_dir[0];
                end else begin
                    qn_v <= 1'b0;
                    start_next(cmd_id, nx_dir[0], 1'b1);
                end
            end else begin
                if (cmd_any) qn_v <= 1'b0;
                if (q_v && phase == 2'd0) begin
                    q_v <= 1'b0;
                    start_scene(q_id, q_idx, q_gen, q_sty[0]);
                end else if (qn_v && phase == 2'd0 && !cmd_any) begin
                    qn_v <= 1'b0;
                    if (!playing) begin st_we <= 1'b1; st_id <= qn_id; st_val <= ST_NCANCEL; end
                    else start_next(qn_id, qn_dir, 1'b1);
                end else if (loc_req && phase == 2'd0 && med && playing && !q_v && !qn_v)
                    start_next(8'd0, 1'b0, 1'b0);
            end
            if (ui_clear) begin q_v <= 1'b0; qn_v <= 1'b0; end
        end
    end
endmodule
