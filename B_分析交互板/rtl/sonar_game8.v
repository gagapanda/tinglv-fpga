`timescale 1ns/1ps

// 任务11-S8 b13 KD (工具/edit_b13_kd.py): the extended tunes of s13_tunes.py (TRIAL): 7-bit table index, per-tune
// ticks per half beat (kd_t4), bar progress k_bar on row 1 (KD1DB / KD1FB '{RCNT}/{CD}节').
// 任务11-S8 b13 S5 (工具/edit_b13_s5.py; 实施契约-e21b13 section 1.3 / 1.4): with A_CAP bit6 (A has picture slot 5 and
// LOAD, e21) the keypad page uses slot 5 (the tune's background) and the report uses slot 5 (the report picture).
// LOAD (05: p0 content 0 / 1 tune, 2 report; p1 LOAD gen) is sent in the transition before its SCENE: entering the
// keypad page, S16 (a chapter transition with bit6), entering case 2 (preload; case 2 stays on PIC3), entering the
// report. Not sent again while A accepted the same content (ld_v); ld_v is cleared on abort and when a slot-5
// transition ends with A's fallback (165 bit3) or without slot 5 shown (bit2). A LOAD result other than 06: no
// slot 5 for this transition, not a failed operation. SCENE p0 = 4 for slot 5; style 2 (chapter) for the keypad
// entry and S16; page wait N_PAGE_WAIT_LONG for slot-5 / chapter transitions. Without bit6 every output is b12's.
// 任务11-S8 b9 demo / score follow (工具/edit_s9kd.py; 评估-示范跟谱与仿真提速-20261030.md section 3): on the keypad page,
// with A_CAP bit4 (A has the glyphs): S14 demo start / stop, S15 follow start / stop, S16 next tune (only when neither
// runs). Demo: the table of kd_tunes.vh, 3 ticks per half beat, the last tick of each entry silent, rests silent,
// note keys silent, S13 still changes the temperament (contrast: both temperaments), no stepping while paused.
// Follow: keys only (not the microphone; the microphone page's judgement is separate): the press of one note key is
// right (advance, rests skipped) or wrong (count + 1, saturating at 255); two keys / kp_many are not judged; the
// pressed keys sound as in free play. Rows / fields see s9kd_copy.py. Without bit4 every output is the b8 one.
// 任务11-S8 keypad page (工具/edit_s8kp.py; 诊断/S8按键矩阵-20261030/说明.md section 6): G_KEY (10). HOME: a note key
// (A_CAP bit3, A has the page's glyphs) -> transition to picture 1 (row table of the pitch case, narrow range, no
// target bar). Keys (sonar_kp_scan): S1..S12 = 5. 6. 1 2 3 5 6 1' 2' 3' 5' 6' (gong 262 Hz), S13 = temperament
// (Pythagorean / equal / contrast, cyclic). Sound = the held keys, length = hold time: one note single (mode 1), two
// notes dual (mode 2), contrast = the same note in both temperaments (dual; one note only: a second key is ignored,
// the first held note is kept while it is held). Three or more keys (kp_many: ghost keys) keep the last valid
// result. After the entry all keys must be released first (the entry press does not sound). KEY1 long or N_IDLE
// ticks without a key -> HOME. Rows: 0 temperament (contrast: difference = beats per second), 2 A's executed sound,
// 3 the observed peak, 4 "at most two keys" while kp_many, 5 keys, 7 energy. Leaving, link loss and the pause use
// the existing mute / BOOT rules. Without A_CAP bit3 (or with no keypad: lines pulled up, no key) every state is S8.
// 任务11-S8 结案回顾 (工具/edit_s8rv.py): report row 6 = R7V ("回顾:" + the line of the target name), teal, only
// with a_cap bit2 (A's glyph set has the review glyphs); without it the report page is that of S8 b7.
// 任务11-S8 S8-M (工具/edit_s8m_game.py; 实施契约-修订2 §2.2-2.5): microphone page G_MIC (9). HOME KEY4 (only with
// a_cap bit0, row 5 H4M) -> transition to picture 1 (the case-1 picture and row table, narrow range, target bar).
// KEY1 short = start / stop the measurement (20 s without success = "再试一次"), KEY2 / KEY3 = target +/- (the
// 7 律名; the page header is sent again for the target bar), KEY4 = audition (A plays the target 2 s; again =
// stop), KEY1 long = HOME. Sound: the target while auditioning, else silence (mode 0). Barrier: m_bar is set on
// entry and at every audition start; A's 03 / 04 for the silence (snd_sync, mode 0) gives mic_bar_set (the top's
// mic_judge takes the microphone sample count + 9600); mic_hold = m_bar or auditioning. mic_inval: measurement
// start, target change, audition start. Success = mic_succ two clocks after the start or later. Every other
// state behaves as in S7.
// 任务11-S8 S8-R (工具/edit_s8r_bgame.py): blk_src = byte 22 of the latest PCM block; on the media page a recording
// (0x81..0x84) shows row 3 MP11R '最强峰 {PEAK} Hz(估计)' once a frame starts after the block where byte 22 changed
// (bs_wait / bs_bar), P11d before; no reference and no judgement use it. blk_src = 00: as before.
// 任务10-S7 (S7-B; 工具/edit_b_s7.py; 实施契约-修订2 §1 / §5): a_s7 = A byte 23 bit0 (S7 glyph set). With a_s7
// the S7 templates replace their S4 ones (s7_copy.REPLACES: H2N H3AN H3BN M0N M2S P9N P10N P2N P12N T1N T14N R1N;
// fields LNAME = target name of ti, AFB = A's second executed frequency); on the media page A's executed mode
// selects row 2 / row 3: dual (mode 2) M2D + P11c with the bin centre (a mix peak), rest (mode 0) M2Z + P11d
// (a programme rest, not "muted"). Without a_s7 (S6 A) the S6 templates. HOME without a key for N_HOME_IDLE
// ticks (and SW1 explanation off) enters the media page (exhibit tour) on its own.
// 任务09-S6 (S6-B; from the S4 sonar_game7.v by 任务09-S6/工具/edit_b_s6.py): the frame's sub-bin peak
// frequency fr_peak_t (sonar_analyzer4) is latched with o_k at fr_done (same frame). The value shown by
// P11 / P11b (case 1, your sound / target), the media P11 and the case-1 pass snapshot labelled SL0 / SL1 is
// the sub-bin estimate; the comparison mix (P11c, snapshot SL2) keeps the bin centre obs_p (a mix peak may be
// two tones). Which template is shown, and every validity rule (GLIDE, invalid, stale, mute, below the floor,
// identity) are unchanged: without a usable frame no frequency is shown, as in S4. S4 description:

// 任务08-S4 (link V5, layout L3; from the S3 sonar_game6.v by 任务08-S4/工具/edit_game7.py; design
// 任务08-S4设计/S4设计方案-20261022.md with its review revision R2 / R4 / R8). Changes:
//   - gst is 4 bits; G_MEDIA (8) = media page. HOME: KEY2 / KEY3 toggle the choice (sel, 0 = case, the
//     default after every return to HOME), KEY1 short starts the chosen mode (case 1 as before, or media).
//   - Every SCENE uses style 1 (scan transition). Entering media: SOURCE mode 0 -> SCENE(0, style 1, gen) ->
//     media page (header flags MEDIA | AUTO, table of picture 1, not bound to the picture) -> RELEASE_LOCAL
//     (03) until A reports 05 (m_rel 0 due / 1 open / 2 released; a failure counts as a failed operation).
//     In media B sends no SOURCE; keys only with no command open, A not in a transition (152 bit6 = 0) and
//     the sound released: KEY2 / KEY3 = NEXT next / previous (01, byte 152 = direction; a result other than
//     02 is not retried), KEY4 = automatic on / off, KEY1 short = spectrum overlay on / off (both: a new
//     page gen, TR_PGN only), KEY1 2 s = back to HOME (mode 0 first: A returns to remote ownership).
//     Media page lost (A UI timeout / not shown): the page again (TR_PGN, never a SCENE, no RELEASE again).
//   - Media observation (R2): media_obs_ok = last frame valid, stationary, recent, epoch = A's executed
//     epoch, wide range on both the frame and the analyser, A not opening a request (152 bit2) nor ramping
//     (bit3) nor in a transition (bit6), link up. Row 3: P11e when A is not audible outside transitions,
//     P11f below the display floor, P11 the estimate, else P11d (no stale value). Row 2: M2 with A's actual
//     executed frequency (AFA), M2M not audible, M2W while the sound is not released, M2R during the
//     task-07 remote debugging (rdbg_on, R4); overlay off: rows 0 / 4 / 5 only, layers 0.
//   - Diagnostics in media (R4): SW3 pauses only B's media keys (no SOURCE, A keeps playing locally); the
//     command slot is free for the remote debugging (game_quiet) once the sound is released, no command is
//     open and no transition runs; leaving: as before (rdbg_idle, keys released), then the media resumes
//     at once (no sound to re-send). A transition paused in media restarts with the page (TR_PGN).
//   - Idle (D-S4-9): N_IDLE 1200 (120 s) then C_IDLE_CD 15; with SW1 explanation on no idle return (the
//     idle timer is held at 0). Prompt rows name the key (copy 工具/s4_copy.py); case 2 row 4 T15 once the
//     alternation has completed one round (target -> candidate -> target) while no try failed.
//   - Observation identity (V-I finding; A gate re-applies give sample epoch + 1 without an execution, V-E1):
//     obs_ok / m_obs_ok take a frame only if its epoch = the latest PCM block's epoch (blk_ep), its session =
//     A's session, its window starts at / after A's latest execution sample (xq_wait, a_src_xn) and after the
//     last block received while A was not sounding steadily (aq_wait barrier: not audible, transition, open,
//     ramp, link down, session change), none of these now (game: no own SOURCE open either). The reference
//     rule is unchanged.
//   - Page wait N_PAGE_WAIT 9 (900 ms: 400 ms UI_WAIT + the 12-frame opening); a SCENE result other than
//     06 (87 / 88 / ...) is a failed operation as before.
// S3 description:
//
// 任务08-S3 (generated by 任务08-S3/工具/patch_game6.py from the S2 sonar_game5.v): Chinese texts
// (text6_ids.vh, template names from 工具/s3_copy.py) and the S3 row selection: case-1 banner P0A,
// case-2 explain row T14, case-2 row 3 (candidate) teal with the candidate card number on
// row3_card (attribute bit7:5, 1..4); row 4 G7A while the target sounds and the capture has not
// started, G7 with the analyser's real frame count {RCNT} while it runs, G8 as soon as the
// reference is frozen and checked; A not audible (152 bit4 = 0, outside transitions): row 0 G12
// and row 3 P11e (no frequency estimate); a valid stationary frame below the display floor
// (code > 120): P11f; no usable frame: P11d; row 7 E2 (yellow) while A executes the mix audibly,
// else E1 (grey). RCNT belongs to the current capture: 0 until the analyser reports wait /
// collect after this start, ref_cnt while collecting, 16 when frozen; a retry starts from 0.
// Capture validity, freeze checks, timeouts, retries and the degraded path are those of S2.
// The case-1 pass snapshot is valid only when audible and above the floor (else "未测到").
//
// Board B game (任务08-S2): the two cases of 声波侦探 on link V4, after 任务08准备/01 R1 and the
// review of 2026-10-17 (D1-D4, I1-I4). B owns the game state, timing, judging and texts; A
// executes sound, pictures and UI pages and reports what it actually did - the game advances
// only on A's reports (command results, bytes 152-166), never on "sent".
// States: BOOT -> HOME (PIC1) -> case 1 pitch (PIC2) -> case 2 timbre (PIC3) -> REPORT (PIC4).
// Inside a case: TGT (target sound, wait for its 03/04) -> REF (reference capture bound to the
// actual target output, 3 s countdown, 4 s timeout, 3rd failure = degraded) -> PLAY (listen /
// adjust / confirm) -> FAIL (330 Hz cue, hint step) or WIN (cues 1046 + 1318, banner 2 s).
// Every page change is a transition (01 section 5): SOURCE mode 0 (03/04) -> SCENE (06) -> page
// (header + rows, gen) -> A reports 166 = gen, 165 phase 0, 152 bit7 and the picture -> the new
// state's sound. Page wait PAGE_WAIT: the page again (same gen), then SCENE again with a new gen,
// then E_LINK. A layer change inside a page (degraded marker) and a lost page (A KEY2, A UI gone)
// are sent again the same way, keeping the sound. Three failed operations in a row = E_LINK:
// back to HOME (or BOOT when the HOME transition itself fails).
// Faults: link down / A session change -> BOOT at once (UI stopped, reference cleared, gen 0).
// SW3 diagnostics = pause (01 section 3.7): business timers frozen, cue / alternation stopped,
// an open command only ends (its result does not advance the game), then SOURCE mode 0; a
// running capture is dropped (not counted). game_quiet = paused, silenced and no game command
// open: the top may run the task-07 remote debugging (D4). Leaving: all keys released and the
// remote debugging released (rdbg_idle), then TGT/REF -> TGT (retries kept), FAIL -> PLAY,
// WIN -> its transition (no cue replay), a transition restarts, otherwise the state's sound is
// sent again and its 03/04 awaited before the timers run again.
// Timers count TICK_CYCLES ticks (0.1 s); N_* are tick counts, C_* countdown seconds.
module sonar_game8 #(
    parameter integer TICK_CYCLES = 5000000,    // 0.1 s
    parameter integer CUE_CYCLES  = 7500000,    // 150 ms
    parameter integer FR_AGE      = 3200000,    // observation valid 64 ms after a frame
    parameter integer N_BOOT      = 10,         // 1 s in BOOT before the HOME transition
    parameter integer N_PAGE_WAIT = 9,          // 900 ms (S4)
    parameter integer N_PAGE_WAIT_LONG = 41,    // b13 S5: 4.1 s (slot-5 / chapter transitions; 契约 section 1.3)
    parameter integer N_REF_TO    = 40,         // 4 s
    parameter integer C_REF_CD    = 3,          // 3 s countdown
    parameter integer N_MSG       = 20,         // 2 s message
    parameter integer N_BANNER    = 20,         // 2 s banner
    parameter integer N_ALT       = 10,         // 1.0 s alternation
    parameter integer N_IDLE      = 1200,       // 120 s without a key (S4)
    parameter integer C_IDLE_CD   = 15,         // then 15 s countdown (S4)
    parameter integer N_ASSIST    = 900,        // 90 s in a case
    parameter integer C_REPORT    = 20,         // 20 s on the report
    parameter integer N_HOME_IDLE = 900,        // S7: 90 s on HOME without a key -> media page
    parameter integer N_AUD       = 20,         // S8: 2 s audition
    parameter integer N_MIC_TO    = 200         // S8: 20 s measurement
) (
    input  wire        clk,
    input  wire        rst,
    // environment
    input  wire        link_up,
    input  wire [7:0]  a_session,
    input  wire [7:0]  a_state,                 // A byte 12 of the last block
    input  wire        sw_diag,
    input  wire        sw_explain,
    input  wire [7:0]  a_src_flags,
    input  wire [7:0]  a_src_mode,
    input  wire [10:0] a_src_fa,
    input  wire [10:0] a_src_fb,                // S7: A's second executed frequency (dual)
    input  wire [7:0]  a_cap,                   // S7: A byte 23 (bit0 S7 glyph set)
    input  wire [7:0]  a_src_exec,
    input  wire [7:0]  a_src_xep,
    input  wire [31:0] a_src_xn,                // S4: A's latest execution sample index (observation rule)
    input  wire [7:0]  blk_ep,                  // S4: epoch of the latest accepted PCM block
    input  wire [31:0] blk_first,               // S4: first sample index of the latest accepted PCM block
    input  wire [7:0]  blk_src,                 // S8: byte 22 of the latest accepted PCM block (00 synth, 0x80 | n clip n)
    input  wire [7:0]  a_scene,
    input  wire [7:0]  a_ui_gen,
    // S8-M microphone page (top: mic_front / mic_judge)
    input  wire        mic_est_v,
    input  wire [15:0] mic_est_t,
    input  wire        mic_succ,
    input  wire [3:0]  mic_gain,
    input  wire        mic_fault,
    output wire        mic_page,
    output reg         mic_inval,
    output wire        mic_hold,
    output reg         mic_bar_set,
    output wire [15:0] mic_tgt_t,
    // S8 keypad (sonar_kp_scan)
    input  wire        kp_ready,
    input  wire [1:0]  kp_n,
    input  wire [3:0]  kp_a,
    input  wire [3:0]  kp_b,
    input  wire        kp_many,
    input  wire        kp_fault,
    // command slot (link4_slave_b)
    input  wire        cmd_pending,
    input  wire [7:0]  cmd_id,
    input  wire [7:0]  cmd_result,
    output reg         g_req,
    output reg  [7:0]  g_code,
    output reg  [7:0]  g_p0,
    output reg  [7:0]  g_p1,
    output reg  [15:0] g_pfa,
    output reg  [15:0] g_pfb,
    output wire        game_quiet,
    input  wire        rdbg_idle,
    input  wire        rdbg_on,                 // S4: task-07 remote debugging active
    // analyser
    input  wire        fr_done,
    input  wire        fr_valid,
    input  wire        fr_stat,
    input  wire [7:0]  fr_epoch,
    input  wire [1:0]  fr_cfg,
    input  wire [7:0]  fr_peak_k,
    input  wire [7:0]  fr_peak_code,            // S3: 0..120 = 0..-60 dB, above = below the floor
    input  wire [15:0] fr_peak_t,               // S6: sub-bin peak frequency (tenths of Hz)
    input  wire [7:0]  fr_sess,                 // S4: A session of the frame's samples
    input  wire [31:0] fr_first,                // S4: first sample index of the frame window
    input  wire [1:0]  cfg,
    input  wire [2:0]  ref_state,
    input  wire        ref_frozen,
    input  wire [7:0]  ref_sess,
    input  wire [7:0]  ref_epoch,
    input  wire [1:0]  ref_cfg,
    input  wire [4:0]  ref_cnt,                 // S3: frames collected (analyser)
    output reg         ctl_narrow,
    output reg         ctl_wide,
    output reg         ctl_rstart,
    output reg         ctl_rclear,
    // keys (sonar_keys5)
    input  wire        ev_k1s,
    input  wire        ev_k1l,
    input  wire        ev_k2,
    input  wire        ev_k2r,
    input  wire        ev_k3,
    input  wire        ev_k3r,
    input  wire        ev_k4,
    input  wire        k1_show,
    input  wire        k1_1s,
    input  wire        all_rel,
    output wire        gate,
    output wire        rep_en,
    // UI (sonar_ui5)
    output reg         ui_stop,
    output reg         ui_pg_req,
    output reg  [7:0]  ui_gen,
    output wire [1:0]  ui_pic,
    output wire [5:0]  ui_layers,
    output wire [5:0]  ui_marker,
    output wire [3:0]  ui_nticks,
    output wire [47:0] ui_ticks,
    output reg         ui_live,
    output reg  [55:0] row_tid,
    output reg  [39:0] row_attr,
    output wire [10:0] f_user,
    output wire [10:0] f_tgt,
    output wire [11:0] f_diff,
    output wire [15:0] f_time,
    output wire        f_time_over,
    output wire [15:0] f_t1,
    output wire        f_t1_over,
    output wire [15:0] f_t2,
    output wire        f_t2_over,
    output wire [7:0]  f_try1,
    output wire [7:0]  f_try2,
    output reg  [6:0]  f_cd,
    output wire [15:0] f_peak,
    output wire [15:0] f_speak,
    output wire [11:0] f_sdiff,
    output wire [2:0]  f_candn,
    output wire [1:0]  f_cname,
    output wire [1:0]  f_tname,
    output wire [2:0]  f_opt,
    output wire [1:0]  f_slab,
    output wire [4:0]  f_rcnt,                  // S3: {RCNT}
    output wire [2:0]  row3_card,               // S3: candidate card 1..4 (sonar_ui6 uses it on picture 2 row 3 only)
    output wire [10:0] f_afa,                   // S4: A's actual executed frequency
    output wire [10:0] f_afb,                   // S7: A's second executed frequency
    output wire [2:0]  f_lname,                 // S7: target name (case-1 draw index)
    output wire        f_song,                  // b9: tune of the keypad page (SONG)
    output wire [3:0]  f_kname,                 // b9: the note to press (KNAME, key 0..11)
    output wire [1:0]  ui_flags,                // S4: page flags {AUTO, MEDIA}
    // status (diagnostics / tests)
    output reg  [3:0]  gst,
    output reg         lv,
    output reg         tr,
    output reg  [1:0]  ts,
    output reg         paused,
    output reg  [7:0]  last_scn,
    output reg  [7:0]  n_elink,
    output reg  [7:0]  n_pages
);
`include "text7_ids.vh"
    localparam [3:0] G_BOOT = 4'd0, G_HOME = 4'd1, G_TGT = 4'd2, G_REF = 4'd3, G_PLAY = 4'd4,
                     G_FAIL = 4'd5, G_WIN = 4'd6, G_REPORT = 4'd7, G_MEDIA = 4'd8, G_MIC = 4'd9,
                     G_KEY = 4'd10;
    localparam [1:0] TR_MUTE = 2'd0, TR_SCN = 2'd1, TR_PGN = 2'd2, TR_PAGE = 2'd3;
    localparam [2:0] TAG_NONE = 3'd0, TAG_YOURS = 3'd1, TAG_TARGET = 3'd2, TAG_MIX = 3'd3,
                     TAG_ALT_T = 3'd4, TAG_ALT_C = 3'd5, TAG_CUE = 3'd6, TAG_MUTE = 3'd7;
    localparam [1:0] L_YOURS = 2'd0, L_TARGET = 2'd1, L_MIX = 2'd2;   // C2: L_MIX = alternation
    localparam [7:0] C_NEXT = 8'h01, C_SOURCE = 8'h02, C_RELEASE = 8'h03, C_SCENE = 8'h04;
    localparam [7:0] C_LOAD = 8'h05;                       // b13 S5
    localparam [4:0] A_WHITE = 5'h00, A_TEAL = 5'h01, A_ORANGE = 5'h02, A_YELLOW = 5'h03,
                     A_BLINK = 5'h04, A_GREY = 5'h10;

    // ------------------------------------------------------------ free counters (draws)
    reg [2:0] r7;  reg [6:0] r91;  reg [1:0] r4;  reg [4:0] r29;
    always @(posedge clk or posedge rst)
        if (rst) begin r7 <= 3'd0; r91 <= 7'd0; r4 <= 2'd0; r29 <= 5'd0; end
        else begin
            r7  <= (r7 == 3'd6) ? 3'd0 : r7 + 1'b1;
            r91 <= (r91 == 7'd90) ? 7'd0 : r91 + 1'b1;
            r29 <= (r29 == 5'd28) ? 5'd0 : r29 + 1'b1;
            if (r29 == 5'd28) r4 <= r4 + 1'b1;          // mod 4 at a different rate
        end
    wire draw_sign = r29[0] ^ r7[0];

    // ------------------------------------------------------------ tick
    localparam integer TW = (TICK_CYCLES <= 2) ? 1 : $clog2(TICK_CYCLES);
    reg [TW-1:0] tk_cnt;
    reg          tick;
    always @(posedge clk or posedge rst)
        if (rst) begin tk_cnt <= {TW{1'b0}}; tick <= 1'b0; end
        else begin
            tick <= tk_cnt == TICK_CYCLES - 1;
            tk_cnt <= (tk_cnt == TICK_CYCLES - 1) ? {TW{1'b0}} : tk_cnt + 1'b1;
        end

    // ------------------------------------------------------------ game data
    reg  [2:0]  ti;                               // case-1 target index
    reg  [10:0] user;
    reg  [1:0]  tmodel, cand;
    reg  [1:0]  listen;
    reg         alt_ph;                           // 0 target, 1 candidate
    reg  [1:0]  hint1, hint2;
    reg  [7:0]  try1, try2;
    reg         assist1, assist2, deg1, deg2, expl_used;
    reg         fail_hi;                          // last case-1 failure was too high
    reg  [1:0]  ref_fail;
    reg  [1:0]  cue_step;
    reg  [11:0] sdiff;                            // snapshot d at the case-1 pass
    reg         obs1_v;
    reg  [15:0] obs1_p;
    reg  [1:0]  obs1_l;
    reg  [10:0] t_freq;                           // target frequency (registered at the draw)
    wire [10:0] t_freq_tab;
    wire [5:0]  t_nbar, t_wbar;
    wire [3:0]  t_nticks;
    wire [47:0] t_ticks;
    sonar_game5_tab u_tab (.idx(ti), .freq(t_freq_tab), .nbar(t_nbar), .wbar(t_wbar), .nticks(t_nticks), .ticks(t_ticks));
    // draw (01 section 3.3): target = TARGETS[counter mod 7]; user = target +- d, d = 60..150,
    // reversed when it would leave 200..1000 ("counter sampled when the game starts")
    wire [10:0] dr_f;
    sonar_game5_tab u_draw (.idx(r7), .freq(dr_f), .nbar(), .wbar(), .nticks(), .ticks());
    wire [10:0] dr_d   = 11'd60 + {4'd0, r91};
    wire [10:0] dr_up  = dr_f + dr_d;
    wire [10:0] dr_dn  = dr_f - dr_d;
    wire [10:0] dr_user = (draw_sign && dr_f >= dr_d + 11'd200) ? dr_dn : (dr_up <= 11'd1000) ? dr_up : dr_dn;
    wire signed [11:0] dsig = $signed({1'b0, user}) - $signed({1'b0, t_freq});
    wire [11:0] dabs = dsig[11] ? -dsig : dsig;
    wire        in_case = gst == G_TGT || gst == G_REF || gst == G_PLAY || gst == G_FAIL || gst == G_WIN;
    wire [1:0]  pic_of  = (gst == G_HOME || gst == G_BOOT) ? 2'd0 : (gst == G_REPORT) ? 2'd3 : lv ? 2'd2 : 2'd1;
    wire [1:0]  range_c = (in_case && !lv) ? 2'd1 : 2'd2;      // analyser cfg of the page

    // level time: 16-bit saturating ticks + BCD m:ss
    reg [15:0] lt;
    reg [3:0]  lt_ds, lt_s1, lt_m1, lt_m10;
    reg [2:0]  lt_s10;
    reg        lt_over;
    reg [15:0] t1, t2;
    reg [15:0] t1_bcd, t2_bcd;
    reg        t1_over, t2_over;

    // ------------------------------------------------------------ state
    reg        tr_rep;                            // transition keeps the sound (repair / layers)
    reg [1:0]  tr_pic;
    reg        tr_s5, tr_ch;                      // b13 S5: SCENE to slot 5 / chapter style 2
    reg        ld_due, ld_v;                      // b13 S5: LOAD to send in this transition / A accepted ld_c
    reg [1:0]  ld_want, ld_c;
    reg [7:0]  ld_gn;                             // b13 S5: gen of the next LOAD (1..255)
    reg [7:0]  gen;
    reg [7:0]  g_sess;
    reg [1:0]  pw_try, sc_try;
    reg [1:0]  fail_cnt;
    reg [9:0]  tmr;                               // per-state tick timer (saturating)
    reg [7:0]  pw_t;                              // page wait / page lost (saturating)
    reg [10:0] idle_t;                            // ticks without a key (saturating)
    reg [7:0]  msg_t;                             // message age (saturating)
    reg [3:0]  msg;                               // 0 none, 1 G8, 2 G9, 3 G10
    reg [6:0]  cd_s;  reg [3:0] cd_sub;           // countdown (REF 3 s / idle 10 s / report 20 s)
    reg        ref_go, ref_seen, ref_ok;
    reg [22:0] cue_c;
    reg        cue_run;
    reg        rel_ok;
    reg [1:0]  rs;                                // resume: 0 none 1 wait keys / debug 2 wait sound
    reg        pz_q;                              // paused and silenced: remote debugging may run
    reg        elink_req;
    reg         sel;                              // S4: HOME choice (0 case, 1 media)
    reg  [1:0]  m_rel;                            // S4: media sound 0 release due, 1 open, 2 released
    reg         m_auto, m_spec;                   // S4: media automatic mode / spectrum overlay
    reg         alt_seen;                         // S4: case-2 alternation completed one round
    reg         m_run, m_aud, m_bar;              // S8: measuring, auditioning, barrier due
    reg  [1:0]  m_res;                            // S8: 0 none, 1 success, 2 try again
    reg  [7:0]  m_t;                              // S8: measurement ticks
    reg  [4:0]  m_at;                             // S8: audition ticks (A playing it)
    reg  [1:0]  m_gd;                             // S8: clocks since the start (old run count cleared)

    // ------------------------------------------------------------ command slot
    reg        g_open, g_seen;
    reg [1:0]  g_wt;
    reg [7:0]  g_code_o;
    wire       g_done = g_open && g_seen && !cmd_pending;
    wire       g_rej  = g_open && !g_seen && g_wt == 2'd2 && !cmd_pending;   // refused (link down)
    wire       g_end  = g_done || g_rej;
    wire [7:0] g_res  = cmd_result;

    // ------------------------------------------------------------ sound
    reg        s_valid, s_open, s_okf, s_force;
    reg [1:0]  s_mode, s_model;
    reg [10:0] s_fa, s_fb;
    reg [2:0]  s_tag;
    reg [7:0]  tgt_id;                            // command id of the target SOURCE
    reg [7:0]  h_id  [0:3];
    reg [2:0]  h_tag [0:3];
    reg [1:0]  h_wr;
    reg [2:0]  x_tag, show_tag;
    reg        d_none;
    reg [1:0]  d_mode, d_model;
    reg [10:0] d_fa, d_fb;
    reg [2:0]  d_tag;
    wire       mute_pz = paused && rs != 2'd2;
    // S8 keypad page
    wire        a_kp     = a_cap[3];                       // A has the keypad page glyphs
    function [10:0] kp_hz;                                 // s8kp_copy.KP_PYTH / KP_ET (gong 262 Hz)
        input [3:0] n;
        input       et;
        case (n)
            4'd0:  kp_hz = et ? 11'd196 : 11'd197;
            4'd1:  kp_hz = et ? 11'd220 : 11'd221;
            4'd2:  kp_hz = 11'd262;
            4'd3:  kp_hz = et ? 11'd294 : 11'd295;
            4'd4:  kp_hz = et ? 11'd330 : 11'd332;
            4'd5:  kp_hz = 11'd393;
            4'd6:  kp_hz = et ? 11'd441 : 11'd442;
            4'd7:  kp_hz = 11'd524;
            4'd8:  kp_hz = et ? 11'd588 : 11'd590;
            4'd9:  kp_hz = et ? 11'd660 : 11'd663;
            4'd10: kp_hz = et ? 11'd785 : 11'd786;
            default: kp_hz = et ? 11'd881 : 11'd884;
        endcase
    endfunction
    reg  [1:0]  kmode;                                     // 0 Pythagorean, 1 equal, 2 contrast
    // b9 demo / follow
`include "kd_tunes.vh"
    wire        a_kd     = a_cap[4];                       // A has the demo / follow glyphs
    wire        a_s5     = a_cap[6];                       // b13 S5: A has picture slot 5 and LOAD (e21)
    reg  [1:0]  k_act;                                     // 0 free play, 1 demo, 2 follow
    reg         k_song;
    reg  [6:0]  k_pos, k_nno;                              // table entry, note number (1-based); b13 KD: 7 bits
    reg  [4:0]  k_bar;                                     // b13 KD: bar of the entry (1-based)
    reg  [5:0]  k_tm;                                      // demo: ticks left in the entry
    reg  [7:0]  k_err;
    reg  [1:0]  k_res;                                     // 0 none, 1 right, 2 wrong, 3 follow done
    reg  [3:0]  kf_d;
    wire [9:0]  k_ent  = kd_ent(k_song, k_pos);            // b13 KD: bit9 bar start
    wire [9:0]  k_entn = kd_ent(k_song, k_pos + 7'd1);
    wire [6:0]  k_len  = kd_len(k_song);
    wire [9:0]  k_ent0 = kd_ent(k_song, 7'd0);
    wire        k_t4   = kd_t4(k_song);                    // b13 KD: 4 ticks per half beat (else 3)
    function [5:0] k_ticks; input t4; input [3:0] hb; k_ticks = t4 ? {hb, 2'b00} : {1'b0, hb, 1'b0} + {2'd0, hb}; endfunction
    reg         k_arm;                                     // all keys released since the entry
    reg  [3:0]  kc;
    reg         k13_d, k_any_d;
    wire        kq_ok   = kp_ready && !kp_fault;
    wire        ka_note = kq_ok && kp_n != 2'd0 && kp_a < 4'd12;
    wire        kb_note = kq_ok && kp_n == 2'd2 && kp_b < 4'd12;          // kp_a < kp_b: then kp_a is a note too
    wire [1:0]  k_nn    = {1'b0, ka_note} + {1'b0, kb_note};             // held note keys 0..2
    wire        k_s13   = kq_ok && ((kp_n != 2'd0 && kp_a == 4'd12) || (kp_n == 2'd2 && kp_b == 4'd12));
    wire        k_press = k_nn != 2'd0 && !k_any_d && !kp_many;          // a note key on HOME (entry)
    wire [3:0]  kc_now  = (k_nn == 2'd2 && (kc == kp_a || kc == kp_b)) ? kc : kp_a;   // contrast: the first held note
    wire [10:0] kc_p = kp_hz(kc_now, 1'b0), kc_e = kp_hz(kc_now, 1'b1);
    // b9: a single function key S14..S16 (code 13..15) and its press, the press of one note key (follow)
    wire [3:0]  kf_now = (kq_ok && kp_n == 2'd1 && !kp_many && kp_a >= 4'd13) ? kp_a : 4'd0;
    wire        kf14 = a_kd && k_arm && kf_now == 4'd13 && kf_d != 4'd13;
    wire        kf15 = a_kd && k_arm && kf_now == 4'd14 && kf_d != 4'd14;
    wire        kf16 = a_kd && k_arm && kf_now == 4'd15 && kf_d != 4'd15;
    wire        k_one = a_kd && k_arm && k_press && k_nn == 2'd1;     // follow: one note key pressed (kp_a)
    wire        kd_on = gst == G_KEY && k_act == 2'd1 && k_ent[8] && k_tm > 6'd1;   // demo sounds
    wire [10:0] kd_p = kp_hz(k_ent[7:4], 1'b0), kd_e = kp_hz(k_ent[7:4], 1'b1);
    always @(posedge clk or posedge rst)
        if (rst) begin kc <= 4'd0; k13_d <= 1'b0; k_any_d <= 1'b0; kf_d <= 4'd0; end
        else begin kc <= kc_now; k13_d <= k_s13; k_any_d <= k_nn != 2'd0; kf_d <= kf_now; end
    // registered keypad sound (one clock after the keys, as y_* for PLAY): keeps the table lookup off the sound
    // sender / snd_sync path (b8 build r1: kp -> kp_hz -> d_fa -> snd_sync -> gst was the worst path, 0.113 ns)
    reg  [1:0]  kd_mode;
    reg  [10:0] kd_fa, kd_fb;
    reg  [2:0]  k_dhz;                                     // contrast difference 0..3 Hz of the last note (0 before one)
    always @(posedge clk or posedge rst)
        if (rst) begin kd_mode <= 2'd0; kd_fa <= 11'd0; kd_fb <= 11'd0; k_dhz <= 3'd0; end
        else begin
            kd_mode <= 2'd0; kd_fa <= 11'd0; kd_fb <= 11'd0;
            if (a_kd && k_act == 2'd1) begin                   // b9 demo: the table, note keys silent
                if (kd_on) begin
                    k_dhz <= kd_p[2:0] - kd_e[2:0];
                    if (kmode == 2'd2) begin kd_mode <= 2'd2; kd_fa <= kd_p; kd_fb <= kd_e; end
                    else begin kd_mode <= 2'd1; kd_fa <= kmode[0] ? kd_e : kd_p; end
                end
            end else begin
            if (k_nn != 2'd0) k_dhz <= kc_p[2:0] - kc_e[2:0];  // no key: keep the last note's (not S1's)
            if (k_arm && k_nn != 2'd0) begin
                if (kmode == 2'd2) begin kd_mode <= 2'd2; kd_fa <= kc_p; kd_fb <= kc_e; end
                else if (k_nn == 2'd2) begin kd_mode <= 2'd2; kd_fa <= kp_hz(kp_a, kmode[0]); kd_fb <= kp_hz(kp_b, kmode[0]); end
                else begin kd_mode <= 2'd1; kd_fa <= kp_hz(kp_a, kmode[0]); end
            end
            end
        end
    // listening source of PLAY / WIN (registered: one clock after a key; the mute of transitions,
    // pause and the cues stays combinational, so the lag can only delay a send)
    reg  [1:0]  y_mode, y_model;
    reg  [10:0] y_fa, y_fb;
    reg  [2:0]  y_tag;
    always @(posedge clk or posedge rst)
        if (rst) begin y_mode <= 2'd1; y_model <= 2'd0; y_fa <= 11'd440; y_fb <= 11'd0; y_tag <= TAG_YOURS; end
        else begin
            y_fb <= 11'd0; y_model <= 2'd0; y_mode <= 2'd1; y_fa <= user; y_tag <= TAG_YOURS;
            if (gst == G_WIN) begin
                y_model <= lv ? cand : 2'd0; y_fa <= lv ? t_freq : user;
            end else if (!lv) case (listen)
                L_TARGET: begin y_fa <= t_freq; y_tag <= TAG_TARGET; end
                L_MIX:    begin y_mode <= 2'd2; y_fa <= t_freq; y_fb <= user; y_tag <= TAG_MIX; end
                default: ;
            endcase else case (listen)
                L_TARGET: begin y_model <= tmodel; y_fa <= t_freq; y_tag <= TAG_TARGET; end
                L_MIX:    begin y_model <= alt_ph ? cand : tmodel; y_fa <= t_freq; y_tag <= alt_ph ? TAG_ALT_C : TAG_ALT_T; end
                default:  begin y_model <= cand; y_fa <= t_freq; end
            endcase
        end
    always @* begin
        d_none = 1'b0; d_mode = 2'd0; d_model = 2'd0; d_fa = 11'd0; d_fb = 11'd0; d_tag = TAG_MUTE;
        if (gst == G_BOOT || (gst == G_MEDIA && !(tr && !tr_rep))) d_none = 1'b1;   // S4: no SOURCE in media
        else if (!((tr && !tr_rep) || mute_pz)) case (gst)
            G_TGT, G_REF: begin
                d_mode = 2'd1; d_model = lv ? tmodel : 2'd0; d_fa = t_freq; d_tag = TAG_TARGET;
            end
            G_PLAY, G_FAIL, G_WIN: begin
                if ((gst == G_FAIL && cue_step == 2'd0) || (gst == G_WIN && cue_step != 2'd2)) begin
                    d_mode = 2'd3; d_tag = TAG_CUE;
                    d_fa = (gst == G_FAIL) ? 11'd330 : (cue_step == 2'd0) ? 11'd1046 : 11'd1318;
                end else begin
                    d_mode = y_mode; d_model = y_model; d_fa = y_fa; d_fb = y_fb; d_tag = y_tag;
                end
            end
            G_KEY: if (kd_mode != 2'd0) begin              // S8 keypad: the held keys (registered)
                d_mode = kd_mode; d_fa = kd_fa; d_fb = kd_fb; d_tag = (kd_mode == 2'd2) ? TAG_MIX : TAG_YOURS;
            end
            G_MIC: if (m_aud) begin                       // S8: audition of the target
                d_mode = 2'd1; d_fa = t_freq; d_tag = TAG_TARGET;
            end
            default: ;                                    // HOME / REPORT / microphone page: silence
        endcase
    end
    wire d_eq     = s_valid && d_mode == s_mode && d_model == s_model && d_fa == s_fa && d_fb == s_fb;
    wire snd_sync = !d_none && d_eq && !s_open && s_okf && !s_force;
    assign game_quiet = paused && pz_q && rs != 2'd2 && !g_open;

    // ------------------------------------------------------------ A reports
    wire img_ok   = a_state[2] && a_state[3] && !a_state[4] && !a_state[6];
    wire abort    = gst != G_BOOT && (!link_up || a_session != g_sess);
    wire page_ok  = a_ui_gen == gen && gen != 8'd0 && a_scene[7:6] == 2'd0 && a_src_flags[7] &&
                    (a_scene[1:0] == tr_pic || gst == G_MEDIA);          // S4: a media page is on any picture
    wire shown_ok = a_ui_gen == gen && gen != 8'd0 && a_scene[7:6] == 2'd0 && a_src_flags[7] &&
                    (a_scene[1:0] == pic_of || gst == G_MEDIA);
    wire [7:0] gen_next = (gen == 8'hFF || gen == 8'h00) ? 8'h01 : gen + 1'b1;
    // b13 S5: the state is shown on slot 5 (A accepted its content)
    wire       s5_of = a_s5 && ld_v && ((gst == G_KEY && ld_c == {1'b0, k_song}) || (gst == G_REPORT && ld_c == 2'd2));
    wire ref_cond = a_src_exec == tgt_id && tgt_id != 8'd0 && a_src_mode[1:0] == 2'd1 &&
                    a_src_mode[3:2] == (lv ? tmodel : 2'd0) && a_src_fa == t_freq &&
                    a_src_flags[0] && !a_src_flags[1] && !a_src_flags[2] && !a_src_flags[3] &&
                    a_src_flags[4] && img_ok && link_up && cfg == range_c;

    // observation (case 1 row 3): last frame valid, stationary, recent, of the executed source
    localparam integer OW = $clog2(FR_AGE + 1);
    reg [OW-1:0] o_age;
    reg          o_v, o_s;
    reg [7:0]    o_ep, o_k, o_pc;
    reg [15:0]   o_t;                             // S6
    reg [1:0]    o_cfg;
    reg [7:0]    o_sess;                          // S4
    reg [31:0]   xn_d;
    reg          xq_wait, aq_wait, sq_rel;
    reg [31:0]   q_bar;
    reg [7:0]    sess_d;
    wire [31:0]  fr_xd = fr_first - a_src_xn;      // >= 0: the window starts at / after the execution
    wire [31:0]  fr_bd = fr_first - q_bar;         // > 0: the window starts after the barrier
    wire         xn_chg = a_src_xn != xn_d;
    wire         a_bad  = !a_src_flags[4] || a_src_flags[6] || a_src_flags[2] || a_src_flags[3] || !link_up;
    always @(posedge clk or posedge rst)
        if (rst) begin
            xn_d <= 32'd0; xq_wait <= 1'b1; o_sess <= 8'd0; aq_wait <= 1'b1; sq_rel <= 1'b1; q_bar <= 32'd0; sess_d <= 8'd0;
        end else begin
            xn_d <= a_src_xn; sess_d <= a_session; sq_rel <= a_session != sess_d;
            if (fr_done) o_sess <= fr_sess;
            if (xn_chg) xq_wait <= 1'b1;
            else if (fr_done && !fr_xd[31]) xq_wait <= 1'b0;
            if (a_bad || a_session != sess_d || sq_rel) begin aq_wait <= 1'b1; q_bar <= blk_first + 32'd63; end
            else if (fr_done && fr_sess == a_session && !fr_bd[31] && fr_bd != 32'd0) aq_wait <= 1'b0;
        end
    always @(posedge clk or posedge rst)
        if (rst) begin o_age <= FR_AGE[OW-1:0]; o_v <= 1'b0; o_s <= 1'b0; o_ep <= 8'd0; o_k <= 8'd0; o_pc <= 8'd255; o_cfg <= 2'd0; o_t <= 16'd0; end
        else if (fr_done) begin o_age <= {OW{1'b0}}; o_v <= fr_valid; o_s <= fr_stat; o_ep <= fr_epoch; o_k <= fr_peak_k; o_pc <= fr_peak_code; o_cfg <= fr_cfg; o_t <= fr_peak_t; end
        else if (o_age != FR_AGE[OW-1:0]) o_age <= o_age + 1'b1;
    wire obs_cur = o_v && o_s && o_age != FR_AGE[OW-1:0] && o_ep == blk_ep && o_sess == a_session &&
                   !xq_wait && !xn_chg && !aq_wait && !a_bad;                // S4: current A sample identity
    wire obs_ok = obs_cur && !s_open && o_cfg == 2'd1 &&
                  x_tag == show_tag && (show_tag == TAG_YOURS || show_tag == TAG_TARGET || show_tag == TAG_MIX) &&
                  !tr && in_case && !lv;
    // S3: audible = A byte 152 bit4; outside transitions, and not while B's own SOURCE is still being
    // executed (case start, listening switch), a silent A is reported as such
    wire        audible  = a_src_flags[4];
    wire        mute_shw = !audible && !tr && !s_open;
    wire        obs_low  = o_pc > 8'd120;                  // below the display floor (-60 dB)
    wire        obs_hi   = obs_ok && !obs_low && audible;  // a frequency estimate may be shown
    // S4 (R2): media observation (wide range, A's current sample identity, no transition)
    wire        m_obs_ok = obs_cur && o_cfg == 2'd2 && cfg == 2'd2 && !a_src_flags[6];
    wire        k_obs_ok = obs_cur && o_cfg == 2'd1 && cfg == 2'd1 && !s_open && !tr;       // S8 keypad (narrow)
    wire        m_quiet  = !audible && !a_src_flags[6];
    wire        a_s7     = a_cap[0];                       // S7
    wire        a_rv     = a_cap[2];                       // S8 结案回顾
    wire        a_l4     = a_cap[5];                       // b12: A is layout L4 + 24 px glyphs (e20)
    wire        k_xdual  = a_src_mode[1:0] == 2'd2;            // S8 keypad: A executes a dual tone
    wire        k_rest   = a_src_mode[1:0] == 2'd0 || !audible;
    wire        m_dual   = a_src_mode[1:0] == 2'd2;        // S7: A executes a dual tone (programme)
    wire        m_rest   = a_s7 && a_src_mode[1:0] == 2'd0;  // S7: A executes a programme rest
    wire [17:0] o_k625 = {10'd0, o_k} * 18'd625 + 18'd2;
    wire [15:0] obs_p  = o_k625[17:2];            // bin * 15.625 Hz in tenths, rounded
    wire [15:0] obs_ps = o_t;                     // S6: sub-bin estimate of the same frame
    // S8-R: recording source (byte 22) and its barrier
    reg  [7:0]  bs_d;
    reg         bs_wait;
    reg  [31:0] bs_bar;
    wire [31:0] fr_sd  = fr_first - bs_bar;       // > 0: the window starts after the block where byte 22 changed
    always @(posedge clk or posedge rst)
        if (rst) begin bs_d <= 8'd0; bs_wait <= 1'b0; bs_bar <= 32'd0; end
        else begin
            bs_d <= blk_src;
            if (blk_src != bs_d) begin bs_wait <= 1'b1; bs_bar <= blk_first + 32'd63; end
            else if (fr_done && !fr_sd[31] && fr_sd != 32'd0) bs_wait <= 1'b0;
        end
    // r2: from the registered source (same clock as bs_wait); a source changing on this clock counts as waiting
    // (row_tid is a register, so no MP11R on the clock after the source has changed)
    wire        m_clip  = bs_d[7] && bs_d[6:0] >= 7'd1 && bs_d[6:0] <= 7'd4;
    wire        bs_hold = bs_wait || blk_src != bs_d;

    // ------------------------------------------------------------ keys
    wire busy = tr || paused || sw_diag || rs != 2'd0 || gst == G_BOOT || gst == G_FAIL || gst == G_WIN ||
                (gst == G_MEDIA && (a_scene[7:6] != 2'd0 || g_open || g_req || cmd_pending || m_rel != 2'd2));
    assign gate   = !busy && rel_ok;
    assign rep_en = gst == G_PLAY && !lv;
    wire any_ev   = ev_k1s || ev_k1l || ev_k2 || ev_k2r || ev_k3 || ev_k3r || ev_k4;
    wire idle_on  = gst == G_PLAY && idle_t >= N_IDLE && !sw_explain;
    wire signed [12:0] step = (ev_k2 ? 13'sd1 : 13'sd0) + (ev_k2r ? 13'sd5 : 13'sd0) -
                              (ev_k3 ? 13'sd1 : 13'sd0) - (ev_k3r ? 13'sd5 : 13'sd0);
    wire signed [12:0] u_new = $signed({2'b00, user}) + step;
    wire [10:0] u_clamp = (u_new < 13'sd200) ? 11'd200 : (u_new > 13'sd1000) ? 11'd1000 : u_new[10:0];

    // ------------------------------------------------------------ tasks
    task lt_clear;
        begin lt <= 16'd0; lt_ds <= 4'd0; lt_s1 <= 4'd0; lt_s10 <= 3'd0; lt_m1 <= 4'd0; lt_m10 <= 4'd0; lt_over <= 1'b0; end
    endtask
    task cd_load; input [6:0] s; begin cd_s <= s; cd_sub <= 4'd9; end endtask
    // start a transition to the (already set) state; rep: keep the sound, no SCENE when pg_only
    task trans;
        input rep;
        input pg_only;
        begin
            tr <= 1'b1; tr_rep <= rep; ts <= pg_only ? TR_PGN : rep ? TR_SCN : TR_MUTE;
            pw_try <= 2'd0; sc_try <= 2'd0; pw_t <= 8'd0;
            tr_s5 <= 1'b0; tr_ch <= 1'b0; ld_due <= 1'b0;                    // b13 S5: set_s5 after trans
            if (!rep) begin ui_live <= 1'b0; ctl_rclear <= 1'b1; s_force <= 1'b1; end   // step 1: mode 0 (again)
        end
    endtask
    // b13 S5: this transition loads content c (unless A accepted it already) and goes to slot 5 when to5 (bit6 only)
    task set_s5;
        input [1:0] c;
        input to5;
        input ch;
        begin
            ld_want <= c; ld_due <= a_s5 && !(ld_v && ld_c == c); tr_s5 <= a_s5 && to5; tr_ch <= a_s5 && ch;
        end
    endtask
    task go_home;
        begin gst <= G_HOME; trans(1'b0, 1'b0); ctl_wide <= 1'b1; tr_pic <= 2'd0; sel <= 1'b0; end
    endtask
    task enter_media;                             // S4: media page (scan transition to picture 0)
        begin
            gst <= G_MEDIA; tr_pic <= 2'd0; ctl_wide <= 1'b1; trans(1'b0, 1'b0);
            m_rel <= 2'd0; m_auto <= 1'b1; sel <= 1'b0;
            m_spec <= !a_kd;                      // b10 T1: with A_CAP bit4 the 展板讲解 page starts without the spectrum
        end
    endtask
    task enter_mic;                               // S8: microphone page (transition to picture 1)
        begin
            gst <= G_MIC; lv <= 1'b0; tr_pic <= 2'd1; ctl_narrow <= 1'b1; trans(1'b0, 1'b0);
            t_freq <= t_freq_tab; sel <= 1'b0;
            m_run <= 1'b0; m_aud <= 1'b0; m_bar <= 1'b1; m_res <= 2'd0; m_t <= 8'd0; m_at <= 5'd0; m_gd <= 2'd0;
        end
    endtask
    task enter_kp;                                // S8 keypad page (transition to picture 1, narrow range)
        begin
            gst <= G_KEY; lv <= 1'b0; tr_pic <= 2'd1; ctl_narrow <= 1'b1; trans(1'b0, 1'b0);
            kmode <= 2'd0; k_arm <= 1'b0; sel <= 1'b0; idle_t <= 11'd0;
            k_act <= 2'd0; k_song <= 1'b0; k_res <= 2'd0; k_pos <= 7'd0; k_nno <= 7'd1; k_bar <= 5'd1; k_tm <= 6'd0; k_err <= 8'd0;   // b9
            set_s5(2'd0, 1'b1, 1'b1);                                         // b13 S5: tune 0 background
        end
    endtask
    task new_case1;                               // draw a target, start case 1
        begin
            ti <= r7; t_freq <= dr_f; user <= dr_user;
            gst <= G_TGT; lv <= 1'b0; tr_pic <= 2'd1; ctl_narrow <= 1'b1; trans(1'b0, 1'b0);
            listen <= L_YOURS; hint1 <= 2'd0; try1 <= 8'd0; assist1 <= 1'b0; deg1 <= 1'b0;
            hint2 <= 2'd0; try2 <= 8'd0; assist2 <= 1'b0; deg2 <= 1'b0; ref_fail <= 2'd0;
            expl_used <= sw_explain; fail_hi <= 1'b0; obs1_v <= 1'b0; sdiff <= 12'd0;
            show_tag <= TAG_TARGET; lt_clear; msg <= 4'd0; alt_seen <= 1'b0;
        end
    endtask
    task elink;
        begin
            if (n_elink != 8'hFF) n_elink <= n_elink + 1'b1;
            fail_cnt <= 2'd0;
            if (gst == G_HOME) begin gst <= G_BOOT; tr <= 1'b0; ui_live <= 1'b0; ui_stop <= 1'b1; tmr <= 10'd0; end
            else go_home;
        end
    endtask
    task op_fail;                                 // a failed operation (E_LINK on the third)
        begin
            if (fail_cnt == 2'd2) elink;
            else fail_cnt <= fail_cnt + 1'b1;
        end
    endtask
    task ref_failed;
        begin
            ctl_rclear <= 1'b1; ref_go <= 1'b0;
            if (ref_fail == 2'd2) begin
                ref_fail <= 2'd3;
                if (lv) deg2 <= 1'b1; else deg1 <= 1'b1;
                gst <= G_PLAY; msg <= 4'd3; msg_t <= 8'd0; idle_t <= 11'd0;
                tr_pic <= lv ? 2'd2 : 2'd1; trans(1'b1, 1'b1);     // page with the marker
            end else begin
                ref_fail <= ref_fail + 1'b1; msg <= 4'd2; msg_t <= 8'd0;
                gst <= G_TGT; s_force <= 1'b1;
            end
        end
    endtask
    task win_next;                                // after the banner (or a resume in WIN)
        begin
            if (!lv) begin
                gst <= G_TGT; lv <= 1'b1; tmodel <= r4; cand <= 2'd0; listen <= L_YOURS;
                tr_pic <= 2'd2; ctl_wide <= 1'b1; trans(1'b0, 1'b0);
                set_s5(2'd2, 1'b0, 1'b0);                                     // b13 S5: preload the report picture
                ref_fail <= 2'd0; show_tag <= TAG_TARGET; lt_clear; msg <= 4'd0; alt_seen <= 1'b0;
            end else begin
                gst <= G_REPORT; tr_pic <= 2'd3; ctl_wide <= 1'b1; trans(1'b0, 1'b0); cd_load(C_REPORT[6:0]);
                set_s5(2'd2, 1'b1, 1'b0);                                     // b13 S5: report on slot 5
            end
        end
    endtask

    // ------------------------------------------------------------ main
    integer k;
    reg boot_first;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            gst <= G_BOOT; lv <= 1'b0; tr <= 1'b0; ts <= TR_MUTE; tr_rep <= 1'b0; tr_pic <= 2'd0; paused <= 1'b0;
            tr_s5 <= 1'b0; tr_ch <= 1'b0; ld_due <= 1'b0; ld_v <= 1'b0; ld_want <= 2'd0; ld_c <= 2'd0; ld_gn <= 8'd1;   // b13 S5
            gen <= 8'd0; g_sess <= 8'd0; pw_try <= 2'd0; sc_try <= 2'd0; fail_cnt <= 2'd0;
            tmr <= 10'd0; pw_t <= 8'd0; idle_t <= 11'd0; msg_t <= 8'd0; msg <= 4'd0; cd_s <= 7'd0; cd_sub <= 4'd0;
            ref_go <= 1'b0; ref_seen <= 1'b0; ref_ok <= 1'b0; cue_c <= 23'd0; cue_run <= 1'b0; rel_ok <= 1'b0;
            rs <= 2'd0; pz_q <= 1'b0; elink_req <= 1'b0; boot_first <= 1'b1;
            sel <= 1'b0; m_rel <= 2'd0; m_auto <= 1'b1; m_spec <= 1'b1; alt_seen <= 1'b0;
            m_run <= 1'b0; m_aud <= 1'b0; m_bar <= 1'b0; m_res <= 2'd0; m_t <= 8'd0; m_at <= 5'd0; m_gd <= 2'd0;
            mic_inval <= 1'b0; mic_bar_set <= 1'b0; kmode <= 2'd0; k_arm <= 1'b0;
            k_act <= 2'd0; k_song <= 1'b0; k_res <= 2'd0; k_pos <= 7'd0; k_nno <= 7'd1; k_bar <= 5'd1; k_tm <= 6'd0; k_err <= 8'd0;   // b9
            ti <= 3'd0; t_freq <= 11'd349; user <= 11'd440; tmodel <= 2'd0; cand <= 2'd0; listen <= L_YOURS; alt_ph <= 1'b0;
            hint1 <= 2'd0; hint2 <= 2'd0; try1 <= 8'd0; try2 <= 8'd0; assist1 <= 1'b0; assist2 <= 1'b0;
            deg1 <= 1'b0; deg2 <= 1'b0; expl_used <= 1'b0; fail_hi <= 1'b0; ref_fail <= 2'd0; cue_step <= 2'd0;
            sdiff <= 12'd0; obs1_v <= 1'b0; obs1_p <= 16'd0; obs1_l <= 2'd0;
            lt <= 16'd0; lt_ds <= 4'd0; lt_s1 <= 4'd0; lt_s10 <= 3'd0; lt_m1 <= 4'd0; lt_m10 <= 4'd0; lt_over <= 1'b0;
            t1 <= 16'd0; t2 <= 16'd0; t1_bcd <= 16'd0; t2_bcd <= 16'd0; t1_over <= 1'b0; t2_over <= 1'b0;
            g_open <= 1'b0; g_seen <= 1'b0; g_wt <= 2'd0; g_code_o <= 8'd0;
            g_req <= 1'b0; g_code <= 8'd0; g_p0 <= 8'd0; g_p1 <= 8'd0; g_pfa <= 16'd0; g_pfb <= 16'd0;
            s_valid <= 1'b0; s_open <= 1'b0; s_okf <= 1'b0; s_force <= 1'b0; s_mode <= 2'd0; s_model <= 2'd0;
            s_fa <= 11'd0; s_fb <= 11'd0; s_tag <= TAG_NONE; tgt_id <= 8'd0; h_wr <= 2'd0; x_tag <= TAG_NONE; show_tag <= TAG_TARGET;
            for (k = 0; k < 4; k = k + 1) begin h_id[k] <= 8'd0; h_tag[k] <= TAG_NONE; end
            ctl_narrow <= 1'b0; ctl_wide <= 1'b0; ctl_rstart <= 1'b0; ctl_rclear <= 1'b0;
            ui_stop <= 1'b0; ui_pg_req <= 1'b0; ui_gen <= 8'd0; ui_live <= 1'b0;
            last_scn <= 8'd0; n_elink <= 8'd0; n_pages <= 8'd0;
        end else begin
            g_req <= 1'b0; ctl_narrow <= 1'b0; ctl_wide <= 1'b0; ctl_rstart <= 1'b0; ctl_rclear <= 1'b0;
            ui_stop <= 1'b0; ui_pg_req <= 1'b0;
            mic_inval <= 1'b0; mic_bar_set <= 1'b0;
            if (m_gd != 2'd3) m_gd <= m_gd + 1'b1;
            if (boot_first) begin boot_first <= 1'b0; ctl_wide <= 1'b1; ctl_rclear <= 1'b1; end

            // ---- command slot bookkeeping
            if (g_open && !g_seen) begin
                if (cmd_pending) begin
                    g_seen <= 1'b1;
                    if (g_code_o == C_SOURCE) begin
                        h_id[h_wr] <= cmd_id; h_tag[h_wr] <= s_tag; h_wr <= h_wr + 1'b1;
                        if (s_tag == TAG_TARGET && (gst == G_TGT || gst == G_REF)) tgt_id <= cmd_id;
                    end
                end else if (g_wt != 2'd2) g_wt <= g_wt + 1'b1;
            end
            if (g_end) begin
                g_open <= 1'b0; g_seen <= 1'b0; g_wt <= 2'd0;
                if (g_code_o == C_SOURCE) begin
                    s_open <= 1'b0;
                    if (g_rej || !(g_res == 8'h03 || g_res == 8'h04)) begin
                        s_okf <= 1'b0; s_force <= 1'b1;
                        if (!paused && gst != G_BOOT) begin
                            if (fail_cnt == 2'd2) elink_req <= 1'b1; else fail_cnt <= fail_cnt + 1'b1;
                        end
                    end else begin
                        s_okf <= 1'b1; fail_cnt <= 2'd0;
                    end
                end else if (g_code_o == C_SCENE) last_scn <= g_rej ? 8'hFE : g_res;
                else if (g_code_o == C_LOAD) begin                   // b13 S5: never a failed operation
                    ld_due <= 1'b0;
                    if (!g_rej && g_res == 8'h06) begin ld_v <= 1'b1; ld_c <= ld_want; end
                    else begin ld_v <= 1'b0; tr_s5 <= 1'b0; end
                end
                else if (g_code_o == C_RELEASE) begin                // S4: media sound release
                    if (!g_rej && g_res == 8'h05) m_rel <= 2'd2;
                    else begin
                        m_rel <= 2'd0;
                        if (!paused && gst == G_MEDIA) begin
                            if (fail_cnt == 2'd2) elink_req <= 1'b1; else fail_cnt <= fail_cnt + 1'b1;
                        end
                    end
                end
            end
            // executed source -> tag (row 0 follows A's report, not the request)
            for (k = 0; k < 4; k = k + 1)
                if (a_src_exec == h_id[k] && h_id[k] != 8'd0) x_tag <= h_tag[k];
            if (x_tag != TAG_NONE && x_tag != TAG_CUE && x_tag != TAG_MUTE && in_case) show_tag <= x_tag;

            // ---- level time (case in progress, not in transitions or pause)
            if (tick && in_case && gst != G_WIN && !tr && !paused) begin
                if (lt != 16'hFFFF) lt <= lt + 1'b1;
                if (!lt_over) begin
                    if (lt_ds != 4'd9) lt_ds <= lt_ds + 1'b1;
                    else begin
                        lt_ds <= 4'd0;
                        if (lt_s1 != 4'd9) lt_s1 <= lt_s1 + 1'b1;
                        else begin
                            lt_s1 <= 4'd0;
                            if (lt_s10 != 3'd5) lt_s10 <= lt_s10 + 1'b1;
                            else begin
                                lt_s10 <= 3'd0;
                                if (lt_m1 != 4'd9) lt_m1 <= lt_m1 + 1'b1;
                                else begin
                                    lt_m1 <= 4'd0;
                                    if (lt_m10 != 4'd9) lt_m10 <= lt_m10 + 1'b1;
                                    else begin lt_over <= 1'b1; lt_m10 <= 4'd9; lt_m1 <= 4'd9; lt_s10 <= 3'd5; lt_s1 <= 4'd9; end
                                end
                            end
                        end
                    end
                end
                if (lt >= N_ASSIST - 1 && gst != G_FAIL) begin
                    if (lv) assist2 <= 1'b1; else assist1 <= 1'b1;
                end
            end
            if (sw_explain && in_case) expl_used <= 1'b1;

            // ---- keys released gate
            if (busy) rel_ok <= 1'b0;
            else if (all_rel) rel_ok <= 1'b1;

            // ---- pause entry (immediate)
            if (paused && rs == 2'd0 && !g_open && (gst == G_BOOT || snd_sync ||
                                                     (gst == G_MEDIA && !tr && m_rel == 2'd2 && !g_req && !cmd_pending)))
                pz_q <= 1'b1;
            if (sw_diag && !paused) begin
                paused <= 1'b1; rs <= 2'd0; pz_q <= 1'b0; cue_run <= 1'b0; cue_c <= 23'd0;
                if (gst == G_REF) begin ctl_rclear <= 1'b1; ref_go <= 1'b0; end
            end

            // ---- faults: link / A session -> BOOT
            if (abort) begin
                gst <= G_BOOT; tr <= 1'b0; ui_live <= 1'b0; ui_stop <= 1'b1; ctl_rclear <= 1'b1; ctl_wide <= 1'b1;
                gen <= 8'd0; tmr <= 10'd0; fail_cnt <= 2'd0; ref_go <= 1'b0; cue_run <= 1'b0;
                s_valid <= 1'b0; s_force <= 1'b0; tgt_id <= 8'd0; x_tag <= TAG_NONE;
                ld_v <= 1'b0; ld_due <= 1'b0; tr_s5 <= 1'b0; tr_ch <= 1'b0;   // b13 S5
                for (k = 0; k < 4; k = k + 1) h_id[k] <= 8'd0;
                elink_req <= 1'b0;
                if (paused) rs <= 2'd0;
            end else if (elink_req && !paused) begin
                elink_req <= 1'b0; elink;
            end else if (paused) begin
                // ---- pause / resume
                if (!sw_diag && rs == 2'd0) rs <= 2'd1;
                if (sw_diag && rs != 2'd0) begin rs <= 2'd0; pz_q <= 1'b0; end
                else if (rs == 2'd1 && all_rel && rdbg_idle && !g_open) begin
                    if (gst == G_BOOT) begin paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; tmr <= 10'd0; end
                    else if (tr) begin
                        ts <= (tr_rep && gst == G_MEDIA) ? TR_PGN : tr_rep ? TR_SCN : TR_MUTE; pw_try <= 2'd0; pw_t <= 8'd0;
                        paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; s_force <= 1'b1;
                    end else case (gst)
                        G_TGT, G_REF: begin gst <= G_TGT; ref_go <= 1'b0; s_force <= 1'b1; paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; end
                        G_WIN: begin win_next; paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; end
                        G_MEDIA: begin paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; end      // S4: no sound to re-send
                        G_FAIL: begin gst <= G_PLAY; cue_step <= 2'd0; s_force <= 1'b1; rs <= 2'd2; pz_q <= 1'b0; end
                        default: begin s_force <= 1'b1; rs <= 2'd2; pz_q <= 1'b0; alt_ph <= 1'b0; tmr <= 10'd0; end
                    endcase
                end else if (rs == 2'd2 && snd_sync) begin
                    paused <= 1'b0; rs <= 2'd0; pz_q <= 1'b0; idle_t <= 11'd0;
                end
            end else if (tr) begin
                // ---- transition sub-flow
                if (tick && pw_t != 8'hFF) pw_t <= pw_t + 1'b1;
                case (ts)
                    TR_MUTE: if (snd_sync) ts <= TR_SCN;
                    TR_SCN: begin
                        if (ld_due) begin                             // b13 S5: the LOAD first
                            if (!g_open && !g_req && !cmd_pending) begin
                                g_req <= 1'b1; g_code <= C_LOAD; g_code_o <= C_LOAD; g_open <= 1'b1; g_wt <= 2'd0;
                                g_p0 <= {6'd0, ld_want}; g_p1 <= ld_gn; g_pfa <= 16'd0; g_pfb <= 16'd0;
                                ld_gn <= (ld_gn == 8'hFF) ? 8'h01 : ld_gn + 1'b1;
                            end
                        end else if (!g_open && !g_req && !cmd_pending) begin
                            g_req <= 1'b1; g_code <= C_SCENE; g_code_o <= C_SCENE; g_open <= 1'b1; g_wt <= 2'd0;
                            g_p0 <= tr_s5 ? 8'd4 : {6'd0, tr_pic}; g_p1 <= tr_ch ? 8'd2 : 8'd1;   // S4: style 1; b13 S5: slot 5 / chapter
                            g_pfa <= {gen_next, 8'd0}; g_pfb <= 16'd0;
                            gen <= gen_next; ts <= TR_PAGE; pw_t <= 8'd0; pw_try <= 2'd3;     // 3 = SCENE open
                        end
                    end
                    TR_PGN: begin
                        gen <= gen_next; ui_gen <= gen_next; ui_pg_req <= 1'b1; ts <= TR_PAGE; pw_t <= 8'd0; pw_try <= 2'd0;
                    end
                    default: begin                                    // TR_PAGE
                        if (pw_try == 2'd3) begin                     // SCENE open
                            pw_t <= 8'd0;
                            if (g_end) begin
                                if (!g_rej && g_res == 8'h06) begin
                                    ui_gen <= gen; ui_pg_req <= 1'b1; pw_try <= 2'd0;
                                end else begin
                                    ts <= TR_SCN; op_fail;
                                end
                            end
                        end else if (page_ok) begin
                            tr <= 1'b0; ui_live <= 1'b1; fail_cnt <= 2'd0; tmr <= 10'd0; idle_t <= 11'd0;
                            if (tr_s5 && (a_scene[3] || !a_scene[2])) ld_v <= 1'b0;   // b13 S5: A fell back -> LOAD again next time
                            if (n_pages != 8'hFF) n_pages <= n_pages + 1'b1;
                        end else if (pw_t >= ((tr_s5 || tr_ch) ? N_PAGE_WAIT_LONG : N_PAGE_WAIT)) begin   // b13 S5
                            pw_t <= 8'd0;
                            if (pw_try == 2'd0) begin
                                pw_try <= 2'd1; ui_pg_req <= 1'b1;            // the page again, same gen
                            end else if (sc_try == 2'd0) begin
                                sc_try <= 2'd1; ts <= (tr_rep && gst == G_MEDIA) ? TR_PGN : TR_SCN;   // SCENE again, new gen (media page: the page)
                            end else
                                elink;
                        end
                    end
                endcase
            end else begin
                // ---- stable states
                if (tick && tmr != 10'h3FF) tmr <= tmr + 1'b1;
                if (tick && msg_t != 8'hFF) msg_t <= msg_t + 1'b1;
                if (tick && msg != 4'd0 && msg_t >= N_MSG && gst == G_PLAY) msg <= 4'd0;
                // page lost (A KEY2, A UI timeout ...): send it again, keep the sound
                if (gst != G_BOOT && !shown_ok && img_ok) begin
                    if (tick && pw_t != 8'hFF) pw_t <= pw_t + 1'b1;
                    if (pw_t >= N_PAGE_WAIT) begin
                        if (gst == G_MEDIA) trans(1'b1, 1'b1);              // S4: only the page again
                        else begin tr_pic <= pic_of; trans(1'b1, 1'b0); tr_s5 <= s5_of; end   // b13 S5: s5_of, no LOAD
                    end
                end else if (!(gst != G_BOOT && !shown_ok)) pw_t <= 8'd0;
                case (gst)
                    G_BOOT: begin
                        if (tick && tmr != 10'h3FF) tmr <= tmr + 1'b1;
                        if (link_up && img_ok && tmr >= N_BOOT) begin
                            g_sess <= a_session; gen <= 8'd0; go_home;
                        end
                        if (!link_up) tmr <= 10'd0;
                    end
                    G_HOME: begin                                     // S4: mode choice
                        if (any_ev || sw_explain || (a_kp && k_nn != 2'd0)) idle_t <= 11'd0;   // S7: idle -> exhibit tour (S8: + note keys)
                        else if (tick && idle_t != 11'h7FF) idle_t <= idle_t + 1'b1;
                        if (ev_k1s) begin if (sel) enter_media; else new_case1; end
                        else if (ev_k4 && a_s7) enter_mic;                // S8
                        else if (k_press && a_kp) enter_kp;               // S8 keypad: a note key
                        else if (ev_k2 || ev_k3) sel <= !sel;
                        else if (!any_ev && !sw_explain && !sw_diag && idle_t >= N_HOME_IDLE) enter_media;
                    end
                    G_MEDIA: begin                                    // S4: media page
                        if (ev_k1l) go_home;
                        else if (m_rel == 2'd0 && !paused && !g_open && !g_req && !cmd_pending && link_up) begin
                            g_req <= 1'b1; g_code <= C_RELEASE; g_code_o <= C_RELEASE; g_open <= 1'b1; g_wt <= 2'd0;
                            g_p0 <= 8'd0; g_p1 <= 8'd0; g_pfa <= 16'd0; g_pfb <= 16'd0; m_rel <= 2'd1;
                        end else if (ev_k2 || ev_k3) begin
                            g_req <= 1'b1; g_code <= C_NEXT; g_code_o <= C_NEXT; g_open <= 1'b1; g_wt <= 2'd0;
                            g_p0 <= {7'd0, ev_k3 && !ev_k2}; g_p1 <= 8'd0; g_pfa <= 16'd0; g_pfb <= 16'd0;
                        end else if (ev_k4) begin m_auto <= !m_auto; trans(1'b1, 1'b1); end
                        else if (ev_k1s) begin m_spec <= !m_spec; trans(1'b1, 1'b1); end
                    end
                    G_KEY: begin                                      // S8 keypad page
                        if (any_ev || k_nn != 2'd0 || k_s13 || kp_many || (a_kd && (kp_n != 2'd0 || k_act == 2'd1))) idle_t <= 11'd0;
                        else if (tick && idle_t != 11'h7FF) idle_t <= idle_t + 1'b1;
                        if (kp_ready && kp_n == 2'd0 && !kp_many) k_arm <= 1'b1;
                        if (ev_k1l || idle_t >= N_IDLE) go_home;
                        else if (k_s13 && !k13_d && k_arm) kmode <= (kmode == 2'd2) ? 2'd0 : kmode + 1'b1;
                        // b9 demo / follow (a_kd: kf14 / kf15 / kf16 / k_one are 0 without bit4, k_act stays 0)
                        if (!(ev_k1l || idle_t >= N_IDLE)) begin
                            if (kf14) begin
                                k_res <= 2'd0;
                                if (k_act == 2'd1) k_act <= 2'd0;
                                else begin k_act <= 2'd1; k_pos <= 7'd0; k_nno <= 7'd1; k_bar <= 5'd1; k_tm <= k_ticks(k_t4, k_ent0[3:0]); end
                            end else if (kf15) begin
                                k_res <= 2'd0;
                                if (k_act == 2'd2) k_act <= 2'd0;
                                else begin k_act <= 2'd2; k_pos <= 7'd0; k_nno <= 7'd1; k_bar <= 5'd1; k_err <= 8'd0; end
                            end else if (kf16) begin
                                if (k_act == 2'd0) begin
                                    k_song <= !k_song; k_res <= 2'd0;
                                    if (a_s5) begin tr_pic <= 2'd1; trans(1'b0, 1'b0); set_s5({1'b0, !k_song}, 1'b1, 1'b1); end   // b13 S5
                                end
                            end else if (k_act == 2'd1) begin                  // demo: step on the ticks (not while paused)
                                if (tick && !paused) begin
                                    if (k_tm > 6'd1) k_tm <= k_tm - 1'b1;
                                    else if (k_pos + 7'd1 >= k_len) k_act <= 2'd0;
                                    else begin
                                        k_pos <= k_pos + 1'b1;
                                        k_tm <= k_ticks(k_t4, k_entn[3:0]);
                                        if (k_entn[8]) k_nno <= k_nno + 1'b1;
                                        if (k_entn[9]) k_bar <= k_bar + 1'b1;   // b13 KD
                                    end
                                end
                            end else if (k_act == 2'd2) begin                  // follow
                                if (k_pos >= k_len) begin k_act <= 2'd0; k_res <= 2'd3; end
                                else if (!k_ent[8]) begin k_pos <= k_pos + 1'b1; if (k_entn[9]) k_bar <= k_bar + 1'b1; end   // rest: skip (b13 KD: bar)
                                else if (k_one) begin
                                    if (kp_a == k_ent[7:4]) begin k_res <= 2'd1; k_pos <= k_pos + 1'b1; k_nno <= k_nno + 1'b1;
                                        if (k_entn[9]) k_bar <= k_bar + 1'b1; end   // b13 KD
                                    else begin k_res <= 2'd2; if (k_err != 8'hFF) k_err <= k_err + 1'b1; end
                                end
                            end
                        end
                    end
                    G_MIC: begin                                      // S8: microphone page
                        t_freq <= t_freq_tab;
                        if (tick && m_run && m_t != 8'hFF) m_t <= m_t + 1'b1;
                        if (tick && m_aud && snd_sync && m_at != 5'h1F) m_at <= m_at + 1'b1;
                        if (ev_k1l) go_home;
                        else if (ev_k1s) begin
                            m_aud <= 1'b0;
                            if (m_run) m_run <= 1'b0;
                            else begin m_run <= 1'b1; m_res <= 2'd0; m_t <= 8'd0; m_gd <= 2'd0; mic_inval <= 1'b1; end
                        end else if (ev_k2 || ev_k3) begin
                            ti <= ev_k2 ? ((ti == 3'd6) ? 3'd0 : ti + 1'b1) : ((ti == 3'd0) ? 3'd6 : ti - 1'b1);
                            m_run <= 1'b0; m_res <= 2'd0; mic_inval <= 1'b1;
                            trans(1'b1, 1'b1);                            // the page again (target bar)
                        end else if (ev_k4) begin
                            if (m_aud) m_aud <= 1'b0;
                            else begin m_aud <= 1'b1; m_at <= 5'd0; m_bar <= 1'b1; m_run <= 1'b0; mic_inval <= 1'b1; end
                        end else begin
                            if (m_aud && m_at >= N_AUD) m_aud <= 1'b0;
                            if (m_run && mic_succ && m_gd == 2'd3) begin m_run <= 1'b0; m_res <= 2'd1; end
                            else if (m_run && m_t >= N_MIC_TO) begin m_run <= 1'b0; m_res <= 2'd2; end
                            if (m_bar && !m_aud && snd_sync && s_mode == 2'd0) begin m_bar <= 1'b0; mic_bar_set <= 1'b1; end
                        end
                    end
                    G_REPORT: begin
                        if (tick) begin
                            if (cd_sub == 4'd0) begin cd_sub <= 4'd9; cd_s <= cd_s - 1'b1; end
                            else cd_sub <= cd_sub - 1'b1;
                        end
                        if (ev_k1s) new_case1;
                        else if (any_ev) cd_load(C_REPORT[6:0]);
                        else if (cd_s == 7'd0) go_home;
                    end
                    G_TGT: begin
                        ref_go <= 1'b0; cd_load(C_REF_CD[6:0]);
                        if (ev_k1l) go_home;
                        else if (snd_sync && d_tag == TAG_TARGET) begin
                            gst <= G_REF; tmr <= 10'd0; ref_seen <= 1'b0; ref_ok <= 1'b0; cd_load(C_REF_CD[6:0]);
                        end
                    end
                    G_REF: begin
                        if (ref_go && tick && cd_s != 7'd0) begin
                            if (cd_sub == 4'd0) begin cd_sub <= 4'd9; cd_s <= cd_s - 1'b1; end
                            else cd_sub <= cd_sub - 1'b1;
                        end
                        if (ref_go && (ref_state == 3'd1 || ref_state == 3'd2)) ref_seen <= 1'b1;
                        if (ev_k1l) begin ctl_rclear <= 1'b1; go_home; end
                        else if (!ref_go) begin
                            if (ref_cond) begin ctl_rstart <= 1'b1; ref_go <= 1'b1; cd_load(C_REF_CD[6:0]); end
                            else if (tmr >= N_REF_TO) ref_failed;
                        end else if (!ref_ok && (!ref_cond || (ref_seen && ref_state == 3'd4)))
                            ref_failed;
                        else if (!ref_ok && ref_seen && ref_frozen && ref_state == 3'd3) begin
                            if (ref_sess == a_session && ref_epoch == a_src_xep && ref_cfg == range_c) ref_ok <= 1'b1;
                            else ref_failed;
                        end else if (!ref_ok && tmr >= N_REF_TO)
                            ref_failed;
                        else if (ref_ok && cd_s == 7'd0) begin
                            gst <= G_PLAY; msg <= 4'd1; msg_t <= 8'd0; idle_t <= 11'd0; tmr <= 10'd0;
                        end
                    end
                    G_PLAY: begin
                        if (sw_explain) idle_t <= 11'd0;                // S4: no idle return while explaining
                        else if (tick && idle_t != 11'h7FF) idle_t <= idle_t + 1'b1;
                        if (idle_on && tick) begin
                            if (idle_t == N_IDLE) cd_load(C_IDLE_CD[6:0]);
                            else if (cd_sub == 4'd0) begin cd_sub <= 4'd9; cd_s <= cd_s - 1'b1; end
                            else cd_sub <= cd_sub - 1'b1;
                        end
                        // alternation (case 2): every N_ALT
                        if (lv && listen == L_MIX && tick) begin
                            if (tmr >= N_ALT - 1) begin tmr <= 10'd0; alt_ph <= !alt_ph; if (alt_ph) alt_seen <= 1'b1; end
                        end
                        if (idle_on && idle_t > N_IDLE && cd_s == 7'd0) go_home;
                        else if (ev_k1l) go_home;
                        else if (any_ev && idle_on) idle_t <= 11'd0;     // any key: back (key not used)
                        else if (any_ev) begin
                            idle_t <= 11'd0;
                            if (ev_k1s) begin
                                if (!lv) begin
                                    if (try1 != 8'hFF) try1 <= try1 + 1'b1;
                                    if (dabs <= 12'd1) begin
                                        gst <= G_WIN; cue_step <= 2'd0; cue_run <= 1'b0; tmr <= 10'd0;
                                        t1 <= lt; t1_bcd <= {lt_m10, lt_m1, 1'b0, lt_s10, lt_s1}; t1_over <= lt_over;
                                        sdiff <= dsig; obs1_v <= obs_hi; obs1_p <= (show_tag == TAG_MIX) ? obs_p : obs_ps;
                                        obs1_l <= (show_tag == TAG_MIX) ? 2'd2 : (show_tag == TAG_TARGET) ? 2'd1 : 2'd0;
                                    end else begin
                                        gst <= G_FAIL; cue_step <= 2'd0; cue_run <= 1'b0; fail_hi <= !dsig[11];
                                        if (hint1 != 2'd3) hint1 <= hint1 + 1'b1;
                                        if (hint1 == 2'd2) assist1 <= 1'b1;
                                    end
                                end else begin
                                    if (try2 != 8'hFF) try2 <= try2 + 1'b1;
                                    if (cand == tmodel) begin
                                        gst <= G_WIN; cue_step <= 2'd0; cue_run <= 1'b0; tmr <= 10'd0;
                                        t2 <= lt; t2_bcd <= {lt_m10, lt_m1, 1'b0, lt_s10, lt_s1}; t2_over <= lt_over;
                                    end else begin
                                        gst <= G_FAIL; cue_step <= 2'd0; cue_run <= 1'b0;
                                        if (hint2 != 2'd3) hint2 <= hint2 + 1'b1;
                                        if (hint2 == 2'd2) assist2 <= 1'b1;
                                    end
                                end
                            end else if (ev_k4) begin
                                listen <= (listen == L_MIX) ? L_YOURS : listen + 1'b1;
                                if (listen == L_TARGET) begin alt_ph <= 1'b0; tmr <= 10'd0; end
                            end else if (!lv) begin
                                // D1: TARGET + step -> YOURS with the step; MIX keeps the comparison
                                if (step != 13'sd0) begin
                                    user <= u_clamp;
                                    if (listen == L_TARGET) listen <= L_YOURS;
                                end
                            end else begin
                                if (ev_k2) cand <= cand + 1'b1;
                                if (ev_k3) cand <= cand - 1'b1;
                                if ((ev_k2 || ev_k3) && listen == L_TARGET) listen <= L_YOURS;
                            end
                        end
                    end
                    G_FAIL, G_WIN: begin
                        // cue: runs CUE_CYCLES once A executed it (03/04); a failed cue command is sent again
                        if (d_tag == TAG_CUE && (snd_sync || cue_run)) begin
                            cue_run <= 1'b1;
                            if (cue_c == CUE_CYCLES - 1) begin
                                cue_c <= 23'd0; cue_run <= 1'b0;
                                if (gst == G_FAIL) begin gst <= G_PLAY; cue_step <= 2'd0; idle_t <= 11'd0; end
                                else begin cue_step <= cue_step + 1'b1; tmr <= 10'd0; end
                            end else cue_c <= cue_c + 1'b1;
                        end
                        if (gst == G_WIN && cue_step == 2'd2 && tmr >= N_BANNER) win_next;
                    end
                    default: ;
                endcase
            end

            // ---- sound sender (one game command at a time; not while a SCENE is due)
            if (!abort && !d_none && !g_open && !g_req && !cmd_pending && (!s_valid || !d_eq || s_force) &&
                !(tr && (ts == TR_SCN || ts == TR_PGN)) && !(paused && (pz_q || rs == 2'd1) && rs != 2'd2) &&
                link_up && !elink_req) begin
                g_req <= 1'b1; g_code <= C_SOURCE; g_code_o <= C_SOURCE; g_open <= 1'b1; g_wt <= 2'd0;
                g_p0 <= {6'd0, d_mode}; g_p1 <= {6'd0, d_model}; g_pfa <= {5'd0, d_fa}; g_pfb <= {5'd0, d_fb};
                s_valid <= 1'b1; s_open <= 1'b1; s_okf <= 1'b0; s_force <= 1'b0;
                s_mode <= d_mode; s_model <= d_model; s_fa <= d_fa; s_fb <= d_fb; s_tag <= d_tag;
            end
        end
    end

    // ------------------------------------------------------------ page content
    assign ui_pic    = (gst == G_MEDIA) ? 2'd1 : tr_pic;          // S4: a media page uses the table of picture 1
    assign ui_flags  = (gst == G_MEDIA) ? {m_auto, 1'b1} : 2'b00;
    assign f_afa     = a_src_fa;
    assign f_afb     = a_src_fb;
    assign f_lname   = ti;
    assign f_song    = k_song;                                              // b9
    assign f_kname   = k_ent[7:4];
    assign ui_layers = (gst == G_MEDIA) ? (m_spec ? 6'h25 : 6'h00) : (gst == G_KEY) ? 6'h25 : (gst == G_MIC) ? 6'h27 :
                       (tr_pic == 2'd1) ? (6'h27 | (deg1 ? 6'h10 : 6'h00)) :
                       (tr_pic == 2'd2) ? (6'h2F | (deg2 ? 6'h10 : 6'h00)) : 6'h00;
    assign ui_marker = (gst == G_KEY) ? 6'd0 : (tr_pic == 2'd1) ? t_nbar : (tr_pic == 2'd2) ? t_wbar : 6'd0;
    assign ui_nticks = (tr_pic == 2'd2) ? t_nticks : 4'd0;
    assign ui_ticks  = t_ticks;
    assign f_user  = user;
    assign f_tgt   = t_freq;
    assign f_diff  = (gst == G_KEY) ? {9'd0, k_dhz} : dsig;                 // S8 keypad: contrast difference
    assign f_time  = {lt_m10, lt_m1, 1'b0, lt_s10, lt_s1};
    assign f_time_over = lt_over;
    assign f_t1 = t1_bcd;  assign f_t1_over = t1_over;
    assign f_t2 = t2_bcd;  assign f_t2_over = t2_over;
    assign f_try1 = (gst == G_KEY && a_kd) ? k_err : try1;  assign f_try2 = try2;   // b9: wrong presses
    // S8: microphone page
    wire [15:0] m_tgt10 = {2'd0, t_freq, 3'd0} + {4'd0, t_freq, 1'b0};    // target in tenths of Hz
    wire        m_low   = mic_est_t < m_tgt10;
    wire [15:0] m_dabs  = m_low ? m_tgt10 - mic_est_t : mic_est_t - m_tgt10;
    assign f_peak = (gst == G_MIC) ? mic_est_t : (gst == G_KEY) ? (k_xdual ? obs_p : obs_ps) :          // S8 keypad                                                         // S8
                    ((gst != G_MEDIA && show_tag == TAG_MIX) || (gst == G_MEDIA && a_s7 && m_dual)) ? obs_p : obs_ps;   // S6 / S7: a mix keeps the bin centre
    assign f_speak = (gst == G_MIC) ? m_dabs : obs1_p;
    assign mic_tgt_t = m_tgt10;
    assign mic_page  = gst == G_MIC && !tr && !paused;
    assign mic_hold  = m_bar || m_aud;
    assign f_sdiff = sdiff;
    assign f_candn = {1'b0, cand} + 3'd1;
    assign f_cname = cand;
    assign f_tname = tmodel;
    assign f_opt   = {expl_used, deg1 | deg2, assist1 | assist2};
    assign f_slab  = obs1_l;
    // S3: frames of this capture only (ref_seen: the analyser reported wait / collect after this start)
    assign f_rcnt  = (gst == G_KEY && a_kd) ? k_bar :                       // b9: note number; b13 KD: bar
                     (gst == G_REF && ref_go && ref_seen) ?
                     ((ref_state == 3'd2) ? ref_cnt : (ref_state == 3'd3) ? 5'd16 : 5'd0) : 5'd0;
    // card = candidate + 1; sonar_ui6 puts it only on row 3 of a picture-2 page (its own page picture),
    // so a row built while the game already left case 2 still matches its candidate text
    assign row3_card = {1'b0, cand} + 3'd1;
    wire in_lvl  = gst == G_TGT || gst == G_REF || gst == G_PLAY;
    wire show16  = k1_show && in_lvl && !tr && !paused;
    always @* begin
        if (gst == G_MIC)              f_cd = {mic_gain, 1'b0} + {1'b0, mic_gain, 2'b00};    // S8: 6 dB per step
        else if (gst == G_KEY && a_kd) f_cd = {2'd0, kd_nbar(k_song)};                        // b9: notes of the tune; b13 KD: bars
        else if (gst == G_REPORT)      f_cd = cd_s;
        else if (show16)               f_cd = k1_1s ? 7'd1 : 7'd2;
        else                           f_cd = cd_s;
    end
    // row 4 of a case page
    reg [6:0] r4_t;  reg [4:0] r4_a;
    always @* begin
        r4_t = 7'd0; r4_a = A_YELLOW;
        if (show16) begin r4_t = T_G16; r4_a = A_ORANGE; end
        else if (idle_on) begin r4_t = T_G11; r4_a = A_YELLOW | A_BLINK; end
        else if (gst == G_WIN) r4_t = 7'd0;
        else if (gst == G_TGT || (gst == G_REF && !ref_go))
            begin r4_t = (msg == 4'd2) ? T_G9 : T_G7A; r4_a = (msg == 4'd2) ? A_ORANGE : A_YELLOW; end
        else if (gst == G_REF) r4_t = ref_ok ? T_G8 : T_G7;
        else if (msg == 4'd1) r4_t = T_G8;
        else if (msg == 4'd3) begin r4_t = T_G10; r4_a = A_ORANGE; end
        else if (!lv) begin
            if (hint1 == 2'd0) r4_t = (dabs > 12'd20) ? T_P3 : (listen == L_MIX) ? T_P5 : T_P4;
            else if (hint1 == 2'd1) r4_t = T_P6;
            else r4_t = fail_hi ? T_P7 : T_P8;
        end else begin
            if (hint2 == 2'd0) r4_t = alt_seen ? T_T15 : T_T7;
            else if (hint2 == 2'd1) r4_t = T_T8;
            else r4_t = (tmodel == 2'd0) ? T_T11 : (tmodel == 2'd3) ? T_T10 : T_T9;
        end
    end
    wire [6:0] T_R4X = obs1_v ? T_R4 : T_R4B;
    reg [6:0]  t0, t1r, t2r, t3, t4, t5, t6, t7;
    reg [39:0] ra;
    always @* begin
        t0 = 7'd0; t1r = 7'd0; t2r = 7'd0; t3 = 7'd0; t5 = 7'd0; t6 = 7'd0; t7 = 7'd0;
        ra = {8{A_WHITE}};
        t4 = (pic_of == 2'd3) ? T_R4X : r4_t;
        if (gst == G_MEDIA) begin                          // S4: media page (table of picture 1)
            t0 = a_s7 ? T_M0N : T_M0; t4 = T_M4; t5 = T_M5; ra[24:20] = A_WHITE; ra[29:25] = A_WHITE;
            // b11: row 2 (current sound) also with the spectrum off when A has bit4 (a_kd); rows 3 / 7 only with it on
            if (m_spec || a_kd) begin
                if (rdbg_on) begin t2r = T_M2R; ra[14:10] = A_ORANGE; end
                else begin
                    t2r = (m_rel != 2'd2) ? T_M2W : m_rest ? T_M2Z : m_quiet ? T_M2M :
                          !a_s7 ? T_M2 : m_dual ? T_M2D : T_M2S;
                    ra[14:10] = (m_rel != 2'd2 || (m_quiet && !m_rest)) ? A_ORANGE : A_TEAL;
                end
            end
            if (m_spec) begin
                t7 = T_E1; ra[39:35] = A_GREY;
                if (!rdbg_on) begin
                    t3 = m_rest ? T_P11D : m_quiet ? T_P11E : (!m_obs_ok || (m_clip && bs_hold)) ? T_P11D : obs_low ? T_P11F :
                         m_clip ? T_MP11R : (a_s7 && m_dual) ? T_P11C : T_P11;                     // S8-R: MP11R
                    ra[19:15] = A_GREY;
                end
            end
        end else if (gst == G_KEY) begin                   // S8 keypad page (row table of picture 1)
            t0 = (kmode == 2'd2) ? T_KP0C : (a_kd && k_act != 2'd0) ? (kmode[0] ? T_KD0E : T_KD0P) :
                 kmode[0] ? T_KP0E : T_KP0P; ra[4:0] = (kmode == 2'd2) ? A_YELLOW : A_WHITE;
            t2r = k_rest ? T_M2Z : k_xdual ? T_M2D : T_M2S; ra[14:10] = A_TEAL;
            t3 = k_rest ? 7'd0 : !k_obs_ok ? T_P11D : obs_low ? T_P11F : k_xdual ? T_P11C : T_P11; ra[19:15] = A_GREY;
            t4 = kp_many ? T_KP4M : 7'd0; ra[24:20] = A_ORANGE;
            t5 = T_KP5; ra[29:25] = A_WHITE;
            if (a_kd) begin                                // b9 demo / follow rows
                t1r = (k_act == 2'd1) ? T_KD1DB : (k_act == 2'd2) ? T_KD1FB : 7'd0;   /* b13 KD: bar progress */ ra[9:5] = A_TEAL;
                if (!kp_many) begin
                    t4 = (k_act == 2'd2) ? T_KF4N : (k_act == 2'd0) ? T_KD4S : 7'd0;
                    ra[24:20] = (k_act == 2'd2) ? A_YELLOW : A_TEAL;
                end
                t5 = (k_act == 2'd1) ? T_KD5D : (k_act == 2'd2) ? T_KD5F : T_KP5;
                t6 = (k_act == 2'd2) ? ((k_res == 2'd1) ? T_KF6R : (k_res == 2'd2) ? T_KF6W : 7'd0) :
                     (k_act == 2'd0) ? ((k_res == 2'd3) ? T_KF6D : T_KD6) : 7'd0;
                ra[34:30] = (k_res == 2'd2 && k_act == 2'd2) ? A_ORANGE : (k_res != 2'd0) ? A_TEAL : A_WHITE;
            end
            if (k_xdual && audible) begin t7 = T_E2; ra[39:35] = A_YELLOW; end
            else begin t7 = T_E1; ra[39:35] = A_GREY; end
        end else if (gst == G_MIC) begin                   // S8: microphone page (row table of picture 1)
            t0 = T_MC0; t1r = T_MC1; t2r = T_MC2; ra[14:10] = A_TEAL;
            t3 = mic_fault ? T_MC3F : m_aud ? 7'd0 : mic_est_v ? T_MC3 : T_MC3N;
            ra[19:15] = (mic_fault || !mic_est_v) ? A_ORANGE : A_TEAL;
            t4 = m_aud ? T_MC4A : mic_est_v ? (m_low ? T_MC4L : T_MC4H) : m_run ? T_MC4P : T_MC4I; ra[24:20] = A_YELLOW;
            t5 = T_MC5;
            t6 = (m_res == 2'd1) ? T_MC6S : (m_res == 2'd2) ? T_MC6F : 7'd0;
            ra[34:30] = (m_res == 2'd1) ? A_YELLOW : A_ORANGE;
            t7 = T_E1; ra[39:35] = A_GREY;
        end else case (pic_of)
            2'd0: begin
                t6 = (gst == G_HOME) ? (sel ? (a_s7 ? T_H2N : T_H2) : T_H1) : 7'd0; ra[34:30] = A_YELLOW | A_BLINK;
                t4 = (gst == G_HOME) ? (sel ? (a_s7 ? T_H3BN : T_H3B) : (a_s7 ? T_H3AN : T_H3A)) : 7'd0; ra[24:20] = A_TEAL;
                t5 = (gst == G_HOME) ? (a_s7 ? T_H4M : T_H4) : 7'd0; ra[29:25] = A_WHITE;     // S8: H4M
                t7 = sw_explain ? T_G15 : 7'd0;
            end
            2'd3: begin
                t0 = T_P0; ra[4:0] = A_YELLOW;
                t1r = a_s7 ? T_R1N : T_R1;
                t2r = (sdiff == 12'd0) ? T_R2A : T_R2B;
                t3 = T_R3;
                ra[24:20] = A_WHITE;
                t5 = (f_opt != 3'd0) ? T_R5 : 7'd0; ra[29:25] = A_ORANGE;
                t6 = a_rv ? T_R7V : 7'd0; ra[34:30] = a_rv ? A_TEAL : A_WHITE;   // S8 结案回顾 (game11 r1: without bit2 = b7)
                t7 = T_R6; ra[39:35] = A_YELLOW;
            end
            default: begin                                // case pages
                if (mute_shw) begin
                    t0 = T_G12; ra[4:0] = A_ORANGE;
                end else case (show_tag)
                    TAG_MIX:   t0 = T_G3;
                    TAG_ALT_T: t0 = T_G4;
                    TAG_ALT_C: t0 = T_G5;
                    TAG_YOURS: t0 = T_G1;
                    default:   t0 = T_G2;
                endcase
                t1r = T_G6;
                ra[14:10] = A_TEAL; ra[19:15] = lv ? A_TEAL : A_GREY;
                ra[24:20] = r4_a; ra[29:25] = A_ORANGE; ra[34:30] = A_YELLOW;
                // row 7: energy label, "beat energy" only while A executes the mix audibly
                if (!lv && x_tag == TAG_MIX && audible) begin t7 = T_E2; ra[39:35] = A_YELLOW; end
                else begin t7 = T_E1; ra[39:35] = A_GREY; end
                if (!lv) begin
                    t2r = (gst == G_WIN) ? ((sdiff == 12'd0) ? (a_s7 ? T_P9N : T_P9) : (a_s7 ? T_P10N : T_P10)) : T_P1;
                    t3  = mute_shw ? T_P11E : !obs_ok ? T_P11D : obs_low ? T_P11F :
                          (show_tag == TAG_MIX) ? T_P11C : (show_tag == TAG_TARGET) ? T_P11B : T_P11;
                    t5  = assist1 ? (a_s7 ? T_P12N : T_P12) : sw_explain ? (a_s7 ? T_P2N : T_P2) : 7'd0;
                    t6  = (gst == G_WIN) ? T_P0A : 7'd0;
                end else begin
                    t2r = a_s7 ? T_T1N : T_T1;
                    t3  = T_T2;
                    t5  = assist2 ? T_T13 : sw_explain ? (a_s7 ? T_T14N : T_T14) : 7'd0;
                    t6  = (gst == G_WIN) ? T_T12 : 7'd0;
                end
            end
        endcase
    end
    // b12: with A_CAP bit5 the L4 templates (工具/s12_copy.py L4_MAP; M4 not sent); without it row_tid is that of b11
    function [6:0] l4map; input [6:0] t; begin
        case (t)
            T_P11:     l4map = T_P11L;
            T_P11B:    l4map = T_P11BL;
            T_P11C:    l4map = T_P11CL;
            T_MP11R:   l4map = T_MP11RL;
            T_MC3:     l4map = T_MC3L;
            T_R4:      l4map = T_R4L;
            T_E1:      l4map = T_E1L;
            T_E2:      l4map = T_E2L;
            T_KP0C:    l4map = T_KP0CL;
            T_M4:      l4map = 7'd0;
            T_M5:      l4map = T_M5L;
            default:   l4map = t;
        endcase
    end endfunction
    // row templates registered (one clock; keeps the game arithmetic off the UI builder's path)
    always @(posedge clk or posedge rst)
        if (rst) begin row_tid <= 56'd0; row_attr <= 40'd0; end
        else begin
            row_tid  <= a_l4 ? {l4map(t7), l4map(t6), l4map(t5), l4map(t4), l4map(t3), l4map(t2r), l4map(t1r), l4map(t0)} :
                               {t7, t6, t5, t4, t3, t2r, t1r, t0};
            row_attr <= ra;
        end
endmodule
