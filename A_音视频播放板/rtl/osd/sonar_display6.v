`timescale 1ns/1ps

// 任务11-S8 d19 (工具/edit_e20_curtain.py): curtain C1 / Y2 (卷帘方案-20261031). Frame counts, mk_closed /
//   mk_opened and the start / end of the cover unchanged. Position: smoothstep table for MK_N = 12 (ends as
//   linear). Cover: no weave, 32-step gradient by the distance d from the curtain edge (rods at d 0..7).
//   CURTAIN_Y2 = 1: twelve pipes (idealised 律管 ornament, three-fifths lengths; not a replica) on the cover
//   next to each rod, x 250 + 12 i, 8 px wide, rim / node shading; dark wooden rod ends x < 12, x >= 628.
//   Shadow: picture rows r = 0..5 next to a visible curtain edge darkened (v - shifts), on the final output.
// 清晰度方案 T2 trial (清晰度方案-20261031/T2试构建/工具/edit_t2_display.py; layout L4, 2-bit glyphs): UI rows in
//   12 px cells (banner rows = x2: 16 px), 24 px high (banner 32); cell = dx / 12 = (dx * 683) >> 13. Glyphs from
//   osd_cjk24_rom (24x24), osd_asc24_rom (12x24) and osd_ban32_rom (32x32 via t2_bmap, osd_bmap.vh; characters
//   outside the banner set are blank), 2 bit per pixel, blended over the layers below:
//   out = (fg * w + base * (16 - w)) >> 4, w = 0 / 5 / 11 / 16. A local lines in 12 px cells: status one line
//   x 404 / y 11 (link 8 cells, blank, spectrum state), media line x 464 / y 50, program line x 16 / y 428 (left
//   by its ROM). The Unifont CJK ROM is no longer used; osd_font_rom serves the scale and maintenance text only.
// 任务10-S7 (工具/edit_display7.py): program line and scroll-curtain style.
//   - Program line (media page): R 632 / y 94, 24 cells (x 440..631), ivory F2E8D0, cells {cjk, lib, code, half}
//     from s7_pline_rom (addr {prog, cell}, read at stage 0 -> 1 like the A status / media line cells); prog
//     (seq_prog of sonar_source_ctl) is latched per frame; box x 436..631 / y 92..109 dimmed.
//   - Mask (scroll curtain): cover 26343A with a silk weave 304248 where ((x+y)&7)==0 or ((x-y)&7)==0; 8 px
//     bronze rod (8-colour gradient) at the curtain edges. Upper curtain ends at T, lower starts at B: closing
//     T = sk, B = 480 - sk; covered T = B = 240; opening T = 240 - sk, B = 240 + sk; rods at T-8..T-1 and
//     B..B+7 (inside the cover), so the last closing frame, the covered frames and the first opening frame are
//     identical. Coverage (mk_cov) and mk_closed / mk_opened are those of S4.
// 任务08-S4 (link V5, layout L3; from the S3 sonar_display5.v by 任务08-S4/工具/edit_display6.py; design
// 任务08-S4设计/S4设计方案-20261022.md and its review revision R1 / R5 / R6 / R7). Pair S4 A with S4 B only.
//   - UI RAM 1024 x 9 = {library, cell}. Rows are normalised on receipt, per row (R1): a cell is written once
//     the next byte of the same row is known (the last one after the row's last byte): ASCII 20-7E as is; a
//     CJK first cell 80-FF followed by 01 / 02 -> {library = (next == 02), byte}, otherwise blank; 01 / 02
//     after a first cell -> 01 (right half), alone -> blank; anything else -> blank. got / in-page flags are
//     set after the whole row is written (as S3). CJK ROM 8192 x 8, address {lib, code, row, half}.
//   - Page header byte 13 (V5): bit0 MEDIA (rows placed with the row table of picture 1; a media page is not
//     cleared by a local picture change, which is a goto of scene_ctl5), bit1 AUTO; bits 7:2 != 0 -> format
//     error (page still taken). ui_media / ui_mauto report the front page.
//   - A local media line (front media page): R 632 / y 52, 14 cells, teal, "图n/4 自动轮播 / 手动换图" with
//     n = picture + 1 and the automatic mode in effect (loc_auto); box x 516-631 / y 50-67 dimmed.
//   - Scan mask (R5): mk_mode of scene_ctl5 (0 none, 1 closing, 2 covered, 3 opening) is latched at each
//     input frame start with a frame counter k: closing k = 1..N covers y < sk and y >= 480 - sk, opening
//     k = 0..N leaves 240 - sk <= y < 240 + sk uncovered (k = 0: whole frame), covered = whole frame
//     (N = parameter MK_N, 12 by default, s = 240 / N); 2 px teal front lines (and the
//     centre lines y 239 / 240 while covered), texture every 4th line. mk_closed / mk_opened pulse at the
//     frame start that latches the first fully covered / uncovered frame. The cover of a pixel is computed
//     at stage 0 -> 1 and travels with it; it has the highest priority (maintenance frames too).
//   - UI frames only (maintenance frames stay pixel-identical to S3): bars in three shades (top 2 px
//     6BFFD8, upper half 00E0A0, lower half 009B78), grid 263445; energy band in segments (first column of
//     each 2 px slot, 3 lines on / 1 off counted from the base, top line FFE08A, others C9A050, adjusting
//     B0B0E0); reference highlight (R7): 30 frames 3 px FFD080 from the first frame showing a reference whose
//     identity (payload 02 seq, epoch, range) differs from the last highlighted one (cleared on link loss /
//     ui_clear); dynamic frequency scale (R6) y 366-383 (freq_scale.vh) for the range of this frame's live
//     data, drawn when the page shows live bars and the live data are valid.
// S3 description:
//
// 任务08-S3 (generated by 任务08-S3/工具/patch_display5.py from the S1 sonar_display4.v): Chinese UI
// and layout L2 (A and B row tables generated from the same 任务08-S3/工具/layout_s3.py; pair S3 A
// with S3 B only). UI cells: 0x20-0x7E ASCII (8x16, GNU Unifont), 0x80-0xFF the left half of a 16x16
// CJK glyph (sonar_cjk16_rom, GNU Unifont), 0x01 the right half of the CJK glyph of the cell just
// before it in the same row (latched: set by a CJK first cell, kept by 0x01, cleared by any other
// cell; used only if the slot matches and the cell is the next one), others blank (a lone 0x01
// too). Both glyph ROMs are read in stage 3 with en(load3); the latch advances with load3 on valid
// UI pixels only, so ready stalls cannot split a glyph. A status (UI mode) in Chinese, box from
// y 6, text at y 8 / 24. A 2x row shown (not in its blink-off phase) masks the data layers inside
// its box (the box is still dimmed). UI mode: energy band y 386-424, base 420, height
// h - (h >> 2); maintenance frames keep the S1 geometry. Picture 2: row 3 attribute bit7:5 =
// selected candidate card (1..4; 0 and 5..7 draw none): 2 px teal frame of card k, taken with the
// front copy of row 3 at the frame start. Everything else as in S1:
//
// 任务08-S1 (link V4, 任务08-S1/文档/双板链路协议V4.md 3.3-3.6): from the V3 sonar_display.v.
// UI pages: payload 06 (page header: gen, row mask, layers, parameter marker, harmonic ticks)
// and 05 (row: row, attribute, gen, length, cells). Two copies per row in one 1024 x 8 RAM
// ({row, copy}, cell); u_sel[r] is the front copy. A header with a new gen (not the front gen;
// during a scene only the scene gen) starts a back page (back lengths cleared); its rows go to
// the back copies; once header and all rows of the mask are in, the page is adopted at the next
// frame start (all rows, layers, marker, ticks at once; ui_gen = gen, ui_adopt). During a scene
// (sc_phase 1 / 2) only the scene's page is adopted and only in phase 2 (after its picture is
// committed). A row with the front gen and no back page in progress is an in-page update: it
// is written to the back copy of that row, which becomes the front copy at the next frame
// start. Other gens (old, repeated, wrapped, from before a reset) are dropped. sc_commit hides
// the front UI from the first frame of the new picture; a picture change that is not a scene
// (A KEY2, NEXT), a link loss or a new B session clear both pages. A UI without any 05 / 06
// for UI_MAX clocks is not shown (ui_valid = 0, like TEXT_MAX). Row positions come from
// ui_row_table (picture, row); the length is clamped to the row's maximum (format error,
// ui_err). S1 renders the cells with the 8x16 ASCII font: 0x20-0x7E as ASCII, a CJK cell
// 0x80-0xFF as '[' and its second cell 0x01 as ']', others blank; attribute colour white /
// teal / orange / yellow, grey, blink (32 frames on / 32 off), 2x. While a UI is shown the A
// status is drawn at x 456 / y 8 and 24 (link, spectrum state), the B text row (payload 04,
// maintenance) is hidden and the data layers follow the page layers; without a UI the V3
// picture is drawn unchanged.
//
// Board A spectrum display (video_clk 25 MHz), inserted as an AXIS stage between
// video_frame_source and the HDMI core. Task 07 (link V3, generated from the task-06 file
// by 任务07开发/工具/patch_display3.py): a live result marked adjusting (window across a
// phase-continuous GLIDE) is drawn and labelled SPEC:ADJUST and resets the peak hold;
// adjusting energy points use their own colour. Draws, from the board-B results actually
// received over the link (task-06 interface, 任务06开发/文档/任务06接口V2.md):
//   - 64 live bars (code 0..120 = 0..-60 dBFS -> 240..0 px, base y = 360), x = 56 + 8i,
//     6 px wide; peak-hold marker (2 px, white, just above the held height) per bar
//   - reference outline (orange, 2 px, full 8 px) when B reports a frozen reference and
//     its range equals the live range
//   - energy band: 256 points x 2 px, base y = 440, 40 px = 0.156 FS rms (rms >> 7)
//   - text row 0 (A status: link / spectrum state / bin width) and row 1 (B status text)
// Payloads are copied from the reply RAM on pl_commit into back pages; pages flip and the
// per-frame display state is latched at the first pixel (tuser) of a frame, so a frame
// never mixes two results. Live bars are shown only when the link is up, the last live
// result is younger than LIVE_MAX and marked valid; a valid silent result draws empty
// bars (floor), an invalid or stale one draws none ("SPEC:INVALID" / "SPEC:NODATA").
// Pipeline: 3 registered stages with valid/ready (ready does not depend on s_valid);
// RAM reads advance with their stage, so ready stalls keep pixels and data aligned.
module sonar_display6 #(
    parameter integer LIVE_MAX   = 5000000,     // 200 ms
    parameter integer ENERGY_MAX = 5000000,     // 200 ms
    parameter integer TEXT_MAX   = 37500000,    // 1.5 s
    parameter integer UI_MAX     = 37500000,    // 1.5 s without 05 / 06: UI not shown
    parameter integer MK_N       = 12,          // S4: scan frames of closing / opening (240 / MK_N px per frame; 2..15, divides 240)
    parameter integer CURTAIN_Y2 = 1,           // d19: 1 = curtain Y2 (C1 + pipes + rod ends), 0 = C1
    parameter integer DATA_DIM   = 2            // e21 P1: data area dim 0 = 25 %, 1 = 50 %, 2 = 62.5 %
) (
    input  wire        clk,
    input  wire        rst,
    // video in / out
    input  wire        s_user,
    input  wire        s_valid,
    input  wire        s_last,
    input  wire [23:0] s_data,
    output wire        s_ready,
    output wire        m_user,
    output wire        m_valid,
    output wire        m_last,
    output wire [23:0] m_data,
    input  wire        m_ready,
    // link V2 replies
    input  wire        rp_we,
    input  wire [8:0]  rp_addr,
    input  wire [7:0]  rp_data,
    input  wire        pl_commit,
    input  wire        pl_page,
    input  wire [7:0]  pl_type,
    input  wire [7:0]  pl_len,
    input  wire        link_up,
    input  wire [7:0]  b_ana_status,     // [2:0] reference state (3 = frozen)
    // V4 scene / UI
    input  wire [1:0]  play_index,       // picture committed (row table)
    input  wire [1:0]  sc_phase,         // scene_ctl4
    input  wire [7:0]  sc_gen,
    input  wire [1:0]  sc_index,
    input  wire        sc_start,
    input  wire        sc_commit,
    input  wire        pic_change,       // picture changed, not by a scene
    input  wire        ui_clear,         // link loss / new B session
    output wire        ui_valid,         // A byte 152 bit7
    output wire        ui_media,         // S4: the front page is a media page (and the UI is valid)
    output wire        ui_mauto,         // S4: its AUTO flag
    input  wire        loc_auto,         // S4: automatic mode in effect (media line text)
    input  wire [1:0]  mk_mode,          // S4: scan mask mode (scene_ctl5)
    input  wire [3:0]  seq_prog,         // S7: program line row (sonar_source_ctl seq_prog)
    input  wire [2:0]  seq_seg,          // e21 P1: executing element of the program item (segment highlight)
    input  wire        cc_on,            // e21 P1: chapter card (cover)
    input  wire [2:0]  cc_card,
    input  wire        cc_fb,            // e21 P1: fallback line
    input  wire [1:0]  s5_code,          // e21 P1: slot-5 source size code (3 = 320)
    input  wire        rp_on,            // e21 P1: report panel (R-c)
    output reg         mk_closed,        // S4: this frame is fully covered (closing done)
    output reg         mk_opened,        // S4: this frame is not covered (opening done)
    output reg  [7:0]  ui_gen,           // A byte 166
    output reg  [7:0]  ui_err,           // A byte 167 (format errors, saturating)
    output reg         ui_adopt,
    output reg  [7:0]  ui_adopt_gen,
    output reg  [15:0] ui_hdr_commits,
    output reg  [15:0] ui_row_commits,
    output reg  [15:0] ui_drops,
    output reg  [15:0] ui_adopts,
    // status (verification / diagnostics)
    output reg  [15:0] live_commits,
    output reg  [15:0] ref_commits,
    output reg  [15:0] energy_commits,
    output reg  [15:0] text_commits,
    output reg  [15:0] dropped_commits
);
    localparam [4:0] MK_N4    = MK_N;   // e21 P1: 5 bits (MK_N 18)
    localparam [8:0] MK_STEP9 = 240 / MK_N;
    // ================================================================ memories
    reg  [7:0]  rr_mem [0:511];                 // reply payload pages
    reg  [8:0]  rr_addr;
    reg  [7:0]  rr_data;
    always @(posedge clk) begin
        if (rp_we) rr_mem[rp_addr] <= rp_data;
        rr_data <= rr_mem[rr_addr];
    end

    reg  [15:0] lv_mem [0:127];                 // {code, hold}, {page, bar}
    reg         lv_we;  reg [6:0] lv_waddr;  reg [15:0] lv_wdata;
    reg  [7:0]  rf_mem [0:127];                 // reference code, {page, bar}
    reg         rf_we;  reg [6:0] rf_waddr;  reg [7:0]  rf_wdata;
    reg  [12:0] en_mem [0:511];                 // {adjusting, written, tag q[12:9], valid, height[5:0]}
    reg         en_we;  reg [8:0] en_waddr;  reg [12:0] en_wdata;
    reg  [7:0]  tx_mem [0:127];                 // B text, {page, char}
    reg         tx_we;  reg [6:0] tx_waddr;  reg [7:0]  tx_wdata;
    reg  [7:0]  hd_mem [0:63];                  // peak hold (commit side only)
    reg  [5:0]  hd_raddr; reg [7:0] hd_rdata;
    reg         hd_we;  reg [5:0] hd_waddr;  reg [7:0]  hd_wdata;
    always @(posedge clk) begin
        if (lv_we) lv_mem[lv_waddr] <= lv_wdata;
        if (rf_we) rf_mem[rf_waddr] <= rf_wdata;
        if (en_we) en_mem[en_waddr] <= en_wdata;
        if (tx_we) tx_mem[tx_waddr] <= tx_wdata;
        if (hd_we) hd_mem[hd_waddr] <= hd_wdata;
        hd_rdata <= hd_mem[hd_raddr];
    end

    wire       in_xfer;
    wire       frame_flip;

    // ---------------------------------------------------------------- UI pages (V4)
    reg  [8:0]  ui_mem [0:1023];                // {row, copy, cell} -> {library, cell} (S4)
    reg         ui_we;  reg [9:0] ui_waddr;  reg [8:0] ui_wdata;
    always @(posedge clk)
        if (ui_we) ui_mem[ui_waddr] <= ui_wdata;
    reg  [7:0]  u_sel;                          // front copy of each row
    reg  [5:0]  u_len  [0:15];                  // per {row, copy}
    reg  [4:0]  u_attr [0:15];
    reg  [2:0]  u_card [0:1];                   // row 3 attribute bit7:5 per copy (candidate card)
    reg         u_fvalid;
    reg         u_fmed, u_fauto, u_bmed, u_bauto;   // S4: page flags (header byte 13), front / back
    reg  [5:0]  u_flay, u_blay;                 // layers: 0 bars 1 ref 2 energy 3 ticks 4 marker 5 hold
    reg  [5:0]  u_fmark, u_bmark;
    reg  [5:0]  u_ftk [0:7];                    // harmonic tick bars (list, count u_fn / u_bn)
    reg  [5:0]  u_btk [0:7];
    reg  [3:0]  u_fn, u_bn;
    reg         u_bhdr;                         // back page header received
    reg  [7:0]  u_bgen, u_bneed, u_bgot;
    reg         u_apend;                        // back page complete
    reg  [7:0]  u_ipend;                        // in-page row updates waiting for the frame start
    reg  [31:0] u_age;
    reg  [2:0]  c_row;  reg [3:0] c_slot;  reg [5:0] c_ulen;  reg [4:0] c_uattr;  reg [2:0] c_ucard;
    reg         c_back; reg [7:0] c_gen;
    wire        u_fresh     = u_age < UI_MAX;
    assign      ui_valid    = u_fvalid && u_fresh && link_up;
    assign      ui_media    = ui_valid && u_fmed;
    assign      ui_mauto    = u_fauto;
    wire        u_adopt_ok  = u_apend && (sc_phase == 2'd0 || (sc_phase == 2'd2 && u_bgen == sc_gen));
    wire        u_adopt_now = frame_flip && u_adopt_ok;

    // ================================================================ commit side
    reg        lv_front, rf_front, tx_front;    // page shown
    reg        lv_pend, rf_pend, tx_pend;       // back page complete, flip at next frame
    reg [1:0]  lv_cfg_b, rf_cfg_b;
    reg        lv_valid_b, lv_adj_b;
    reg [1:0]  lv_cfg_prev;  reg lv_valid_prev;
    reg [25:0] rf_id_b, rf_id_f;                // S4: reference identity {seq, epoch, range} per page
    reg [31:0] lv_age, en_age, tx_age;
    reg        rf_have;
    reg [7:0]  e_sess;
    reg [31:0] e_head;
    reg        e_have;

    localparam [3:0] C_IDLE = 4'd0, C_HDR = 4'd1, C_LBAR = 4'd2, C_RBAR = 4'd3, C_EN = 4'd4,
                     C_TXT = 4'd5, C_END = 4'd6, C_CLR = 4'd7,
                     C_UHDR = 4'd8, C_UHEND = 4'd9, C_UROW = 4'd10, C_URDEC = 4'd11, C_UCPY = 4'd12,
                     C_UEND = 4'd13, C_ULAST = 4'd14;
    reg        clr_ret;                         // 1: continue with the energy batch after clearing
    reg [8:0]  clr_addr;
    reg [3:0]  cst;
    reg        c_page;
    reg [7:0]  c_type, c_len, c_idx;
    reg [1:0]  c_ph;
    reg [7:0]  c_b [0:15];                      // header bytes (UI header: 0..12)
    reg [7:0]  c_code;
    reg [15:0] c_rms;
    reg [2:0]  c_i;
    reg        hold_reset;
    wire [8:0] hold_inc = {1'b0, hd_rdata} + 9'd1;
    wire [7:0] hold_dec = hold_inc[8] ? 8'd255 : hold_inc[7:0];
    wire [31:0] c_q0 = {c_b[4], c_b[5], c_b[6], c_b[7]};
    wire [31:0] c_qi = c_q0 + {29'd0, c_i};
    wire [15:0] c_rms_now = {c_rms[15:8], rr_data};
    wire [15:0] c_rms_sh  = c_rms_now >> 7;
    wire [5:0]  c_h       = (c_rms_sh > 16'd40) ? 6'd40 : c_rms_sh[5:0];
    integer k;

    // UI row header (c_b[0] row, [1] attribute, [2] gen, [3] length) against the row table of
    // the picture the row is for (the scene picture while a scene is in progress)
    wire        r_isback  = u_bhdr && c_b[2] == u_bgen;
    wire        r_isfront = !u_bhdr && u_fvalid && c_b[2] == ui_gen;
    wire        r_med     = r_isback ? u_bmed : u_fmed;
    wire [1:0]  r_pic     = r_med ? 2'd1 : (r_isback && sc_phase != 2'd0) ? sc_index : play_index;
    wire        rx_pres, rx_x2;
    wire [5:0]  rx_max;
    ui_row_table u_rt_rx (.pic(r_pic), .row(c_b[0][2:0]), .present(rx_pres), .anchor(), .y(), .align(),
                          .maxc(rx_max), .x2(rx_x2));
    wire        r_over    = c_b[3] > {2'b00, rx_max};
    wire [5:0]  r_len     = !rx_pres ? 6'd0 : r_over ? rx_max : c_b[3][5:0];
    wire        r_bad     = !rx_pres || r_over || c_b[1][3] != rx_x2;
    // UI header: harmonic tick bars c_b[5..12], count c_b[4] (at most 8 used)
    wire [3:0]  hdr_n = (c_b[4] > 8'd8) ? 4'd8 : c_b[4][3:0];
    // S4 (R1): cell normalisation on receipt; c = cell, n = next byte of the row (n_v: there is one),
    // bf = the byte before c is a CJK first cell
    reg  [7:0]  pv;                             // previous byte of the row being copied
    reg         pp;                             // the byte before pv is a CJK first cell
    function [8:0] norm;
        input [7:0] c, n;
        input       n_v, bf;
        begin
            if (c >= 8'h20 && c <= 8'h7E)               norm = {1'b0, c};
            else if (c[7])                              norm = (n_v && (n == 8'h01 || n == 8'h02)) ? {n == 8'h02, c} : 9'h020;
            else if ((c == 8'h01 || c == 8'h02) && bf)  norm = 9'h001;
            else                                        norm = 9'h020;
        end
    endfunction

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cst <= C_CLR; c_page <= 1'b0; c_type <= 8'd0; c_len <= 8'd0; c_idx <= 8'd0; c_ph <= 2'd0;
            for (k = 0; k < 16; k = k + 1) c_b[k] <= 8'd0;
            ui_we <= 1'b0; ui_waddr <= 10'd0; ui_wdata <= 9'd0; pv <= 8'd0; pp <= 1'b0;
            rf_id_b <= 26'd0; rf_id_f <= 26'd0; u_fmed <= 1'b0; u_fauto <= 1'b0; u_bmed <= 1'b0; u_bauto <= 1'b0;
            u_sel <= 8'd0; u_fvalid <= 1'b0; u_flay <= 6'd0; u_blay <= 6'd0; u_fmark <= 6'd0; u_bmark <= 6'd0;
            for (k = 0; k < 8; k = k + 1) begin u_ftk[k] <= 6'd0; u_btk[k] <= 6'd0; end
            u_fn <= 4'd0; u_bn <= 4'd0; u_bhdr <= 1'b0; u_bgen <= 8'd0; u_bneed <= 8'd0; u_bgot <= 8'd0;
            u_apend <= 1'b0; u_ipend <= 8'd0; u_age <= 32'hFFFFFFFF;
            for (k = 0; k < 16; k = k + 1) begin u_len[k] <= 6'd0; u_attr[k] <= 5'd0; end
            u_card[0] <= 3'd0; u_card[1] <= 3'd0;
            c_row <= 3'd0; c_slot <= 4'd0; c_ulen <= 6'd0; c_uattr <= 5'd0; c_ucard <= 3'd0; c_back <= 1'b0; c_gen <= 8'd0;
            ui_gen <= 8'd0; ui_err <= 8'd0; ui_adopt <= 1'b0; ui_adopt_gen <= 8'd0;
            ui_hdr_commits <= 16'd0; ui_row_commits <= 16'd0; ui_drops <= 16'd0; ui_adopts <= 16'd0;
            c_code <= 8'd0; c_rms <= 16'd0; c_i <= 3'd0; hold_reset <= 1'b1;
            rr_addr <= 9'd0; lv_we <= 1'b0; lv_waddr <= 7'd0; lv_wdata <= 16'd0;
            rf_we <= 1'b0; rf_waddr <= 7'd0; rf_wdata <= 8'd0; en_we <= 1'b0; en_waddr <= 9'd0; en_wdata <= 13'd0;
            lv_adj_b <= 1'b0;
            clr_ret <= 1'b0; clr_addr <= 9'd0;
            tx_we <= 1'b0; tx_waddr <= 7'd0; tx_wdata <= 8'd0; hd_we <= 1'b0; hd_waddr <= 6'd0; hd_wdata <= 8'd0;
            hd_raddr <= 6'd0;
            lv_cfg_b <= 2'd2; rf_cfg_b <= 2'd2; lv_valid_b <= 1'b0; lv_cfg_prev <= 2'd0; lv_valid_prev <= 1'b0;
            lv_age <= 32'hFFFFFFFF; en_age <= 32'hFFFFFFFF; tx_age <= 32'hFFFFFFFF;
            e_sess <= 8'd0; e_head <= 32'd0; e_have <= 1'b0; rf_have <= 1'b0;
            lv_front <= 1'b0; rf_front <= 1'b0; tx_front <= 1'b0;
            lv_pend <= 1'b0; rf_pend <= 1'b0; tx_pend <= 1'b0;
            live_commits <= 16'd0; ref_commits <= 16'd0; energy_commits <= 16'd0; text_commits <= 16'd0;
            dropped_commits <= 16'd0;
        end else begin
            lv_we <= 1'b0; rf_we <= 1'b0; en_we <= 1'b0; tx_we <= 1'b0; hd_we <= 1'b0;
            ui_we <= 1'b0; ui_adopt <= 1'b0;
            if (pl_commit && (pl_type == 8'h05 || pl_type == 8'h06)) u_age <= 32'd0;
            else if (u_age != 32'hFFFFFFFF) u_age <= u_age + 1'b1;
            // UI: page adoption / in-page row flips at the first pixel of a frame
            if (u_adopt_now) begin
                u_sel <= ~u_sel; ui_gen <= u_bgen; u_fvalid <= 1'b1; u_fmed <= u_bmed; u_fauto <= u_bauto;
                u_flay <= u_blay; u_fmark <= u_bmark; u_fn <= u_bn;
                for (k = 0; k < 8; k = k + 1) u_ftk[k] <= u_btk[k];
                u_bhdr <= 1'b0; u_apend <= 1'b0; u_ipend <= 8'd0;
                ui_adopt <= 1'b1; ui_adopt_gen <= u_bgen; ui_adopts <= ui_adopts + 1'b1;
            end else if (frame_flip) begin
                u_sel <= u_sel ^ u_ipend; u_ipend <= 8'd0;
            end
            if (lv_age != 32'hFFFFFFFF) lv_age <= lv_age + 1'b1;
            if (en_age != 32'hFFFFFFFF) en_age <= en_age + 1'b1;
            if (tx_age != 32'hFFFFFFFF) tx_age <= tx_age + 1'b1;
            case (cst)
                C_IDLE: if (pl_commit) begin
                    // a back page still waiting for its flip is not overwritten
                    if ((pl_type == 8'h01 && lv_pend) || (pl_type == 8'h02 && rf_pend) ||
                        (pl_type == 8'h04 && tx_pend) || pl_type == 8'h00 || pl_type > 8'h06)
                        dropped_commits <= dropped_commits + 1'b1;
                    else begin
                        c_page <= pl_page; c_type <= pl_type; c_len <= pl_len;
                        c_idx <= 8'd0; c_ph <= 2'd0;
                        rr_addr <= {pl_page, 8'd0};
                        cst <= (pl_type == 8'h04) ? C_TXT : (pl_type == 8'h05) ? C_UROW :
                               (pl_type == 8'h06) ? C_UHDR : C_HDR;
                    end
                end
                // header bytes 0..11 (RAM read: address set, data two clocks later)
                C_HDR: begin
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_b[c_idx[3:0]] <= rr_data;
                        c_ph <= 2'd0;
                        if (c_idx == 8'd11) begin
                            if (c_type == 8'h03) begin
                                c_idx <= 8'd12; c_i <= 3'd0; rr_addr <= {c_page, 8'd12};
                                if (c_b[3][2:0] == 3'd0)
                                    cst <= C_IDLE;
                                else if (e_have && (c_b[8] != e_sess || c_q0 != e_head + 32'd1)) begin
                                    clr_ret <= 1'b1; clr_addr <= 9'd0; e_have <= 1'b0;
                                    cst <= C_CLR;
                                end else
                                    cst <= C_EN;
                            end else begin
                                c_idx <= 8'd18; rr_addr <= {c_page, 8'd18};
                                hd_raddr <= 6'd0;
                                // byte 2 = range, byte 3 bit0 = valid
                                hold_reset <= (c_b[2][1:0] != lv_cfg_prev) || !lv_valid_prev || c_b[3][5];
                                cst <= (c_type == 8'h01) ? C_LBAR : C_RBAR;
                            end
                        end else begin
                            c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                        end
                    end
                end
                C_LBAR: begin                     // bars 18..81 with peak hold
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_ph <= 2'd0;
                        lv_we <= 1'b1; lv_waddr <= {~lv_front, c_idx[5:0] - 6'd18};
                        hd_we <= 1'b1; hd_waddr <= c_idx[5:0] - 6'd18;
                        if (!c_b[3][0]) begin
                            lv_wdata <= {8'd255, 8'd255}; hd_wdata <= 8'd255;
                        end else if (hold_reset || rr_data <= hold_dec) begin
                            lv_wdata <= {rr_data, rr_data}; hd_wdata <= rr_data;
                        end else begin
                            lv_wdata <= {rr_data, hold_dec}; hd_wdata <= hold_dec;
                        end
                        if (c_idx == 8'd81) begin
                            lv_cfg_b <= c_b[2][1:0]; lv_valid_b <= c_b[3][0]; lv_adj_b <= c_b[3][0] && c_b[3][5];
                            lv_cfg_prev <= c_b[2][1:0]; lv_valid_prev <= c_b[3][0];
                            lv_pend <= 1'b1; lv_age <= 32'd0; live_commits <= live_commits + 1'b1;
                            cst <= C_IDLE;
                        end else begin
                            c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                            hd_raddr <= c_idx[5:0] - 6'd17;
                        end
                    end
                end
                C_RBAR: begin
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_ph <= 2'd0;
                        rf_we <= 1'b1; rf_waddr <= {~rf_front, c_idx[5:0] - 6'd18}; rf_wdata <= rr_data;
                        if (c_idx == 8'd81) begin
                            rf_cfg_b <= c_b[2][1:0]; rf_pend <= 1'b1; rf_have <= 1'b1;
                            rf_id_b <= {c_b[0], c_b[1], c_b[4], c_b[2][1:0]};
                            ref_commits <= ref_commits + 1'b1;
                            cst <= C_IDLE;
                        end else begin
                            c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                        end
                    end
                end
                C_EN: begin                       // n points, 2 bytes each
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_ph <= 2'd0;
                        if (!c_idx[0]) begin
                            c_rms[15:8] <= rr_data;
                            c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                        end else begin
                            en_we <= 1'b1; en_waddr <= c_qi[8:0];
                            en_wdata <= {c_b[10][c_i[1:0]], 1'b1, c_qi[12:9], c_b[11][c_i[1:0]], c_h};
                            if (c_i + 1'b1 == c_b[3][2:0]) begin
                                e_head <= c_qi; e_sess <= c_b[8]; e_have <= 1'b1; en_age <= 32'd0;
                                energy_commits <= energy_commits + 1'b1;
                                cst <= C_IDLE;
                            end else begin
                                c_i <= c_i + 1'b1;
                                c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                            end
                        end
                    end
                end
                C_TXT: begin
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_ph <= 2'd0;
                        tx_we <= 1'b1; tx_waddr <= {~tx_front, c_idx[5:0]}; tx_wdata <= rr_data;
                        if (c_idx == 8'd47) begin
                            tx_pend <= 1'b1; tx_age <= 32'd0; text_commits <= text_commits + 1'b1;
                            cst <= C_IDLE;
                        end else begin
                            c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1};
                        end
                    end
                end
                // ---- V4 UI page header (06): bytes 0..13 (S4: byte 13 = page flags)
                C_UHDR: begin
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_b[c_idx[3:0]] <= rr_data;
                        c_ph <= 2'd0;
                        if (c_idx == 8'd13) cst <= C_UHEND;
                        else begin c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1}; end
                    end
                end
                C_UHEND: if (!frame_flip) begin   // not on a flip edge (page state changes there)
                    ui_hdr_commits <= ui_hdr_commits + 1'b1;
                    cst <= C_IDLE;
                    if ((c_b[0] == 8'd0 || c_b[13][7:2] != 6'd0) && ui_err != 8'hFF)
                        ui_err <= ui_err + 1'b1;
                    if (c_b[0] == 8'd0) begin
                        // gen 0: format error only
                    end else if (u_fvalid && c_b[0] == ui_gen) begin
                        // header of the page shown: keep-alive only
                    end else if (sc_phase != 2'd0 && c_b[0] != sc_gen) begin
                        ui_drops <= ui_drops + 1'b1;               // not the page of this scene
                    end else begin
                        u_bhdr <= 1'b1; u_bgen <= c_b[0]; u_bneed <= c_b[1]; u_bgot <= 8'd0;
                        u_bmed <= c_b[13][0]; u_bauto <= c_b[13][1];
                        u_blay <= c_b[2][5:0]; u_bmark <= c_b[3][5:0]; u_bn <= hdr_n;
                        for (k = 0; k < 8; k = k + 1) u_btk[k] <= c_b[5 + k][5:0];
                        u_apend <= c_b[1] == 8'd0;
                        u_ipend <= 8'd0;
                        for (k = 0; k < 8; k = k + 1) u_len[2 * k + (u_sel[k] ? 0 : 1)] <= 6'd0;
                        u_card[~u_sel[3]] <= 3'd0;
                    end
                end
                // ---- V4 UI row (05): bytes 0..3, then the cells
                C_UROW: begin
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_b[c_idx[3:0]] <= rr_data;
                        c_ph <= 2'd0;
                        if (c_idx == 8'd3) cst <= C_URDEC;
                        else begin c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1}; end
                    end
                end
                C_URDEC: if (!frame_flip) begin
                    c_idx <= 8'd4; rr_addr <= {c_page, 8'd4}; c_ph <= 2'd0;
                    if (c_b[0] > 8'd7) begin
                        if (ui_err != 8'hFF) ui_err <= ui_err + 1'b1;
                        cst <= C_IDLE;
                    end else if (r_isback || r_isfront) begin
                        if (r_bad && ui_err != 8'hFF) ui_err <= ui_err + 1'b1;
                        c_row <= c_b[0][2:0]; c_slot <= {c_b[0][2:0], ~u_sel[c_b[0][2:0]]};
                        c_ulen <= r_len; c_uattr <= c_b[1][4:0]; c_ucard <= c_b[1][7:5]; c_back <= r_isback; c_gen <= c_b[2];
                        // the copy being written must not become front meanwhile
                        if (r_isback) u_apend <= 1'b0;
                        else          u_ipend[c_b[0][2:0]] <= 1'b0;
                        cst <= (r_len == 6'd0) ? C_UEND : C_UCPY;
                    end else begin
                        ui_drops <= ui_drops + 1'b1;
                        cst <= C_IDLE;
                    end
                end
                C_UCPY: begin                     // S4: cell i - 1 is written when byte i is read
                    c_ph <= c_ph + 1'b1;
                    if (c_ph == 2'd2) begin
                        c_ph <= 2'd0;
                        pv <= rr_data;
                        if (c_idx[5:0] == 6'd4) pp <= 1'b0;
                        else begin
                            ui_we <= 1'b1; ui_waddr <= {c_slot, c_idx[5:0] - 6'd5}; ui_wdata <= norm(pv, rr_data, 1'b1, pp);
                            pp <= pv[7];
                        end
                        if (c_idx[5:0] - 6'd4 == c_ulen - 6'd1) cst <= C_ULAST;
                        else begin c_idx <= c_idx + 1'b1; rr_addr <= {c_page, c_idx + 8'd1}; end
                    end
                end
                C_ULAST: begin                    // S4: the row's last cell (no next byte)
                    ui_we <= 1'b1; ui_waddr <= {c_slot, c_ulen - 6'd1}; ui_wdata <= norm(pv, 8'h00, 1'b0, pp);
                    cst <= C_UEND;
                end
                C_UEND: begin
                    u_len[c_slot] <= c_ulen; u_attr[c_slot] <= c_uattr;
                    if (c_row == 3'd3) u_card[c_slot[0]] <= c_ucard;
                    cst <= C_IDLE;
                    if (c_back && u_bhdr && u_bgen == c_gen) begin
                        u_bgot <= u_bgot | (8'd1 << c_row);
                        if (((u_bgot | (8'd1 << c_row)) & u_bneed) == u_bneed) u_apend <= 1'b1;
                        ui_row_commits <= ui_row_commits + 1'b1;
                    end else if (!c_back && !u_bhdr && u_fvalid && ui_gen == c_gen) begin
                        u_ipend[c_row] <= 1'b1;
                        ui_row_commits <= ui_row_commits + 1'b1;
                    end else
                        ui_drops <= ui_drops + 1'b1;               // page cleared meanwhile
                end
                C_CLR: begin                      // 512 clocks, entries -> not written
                    en_we <= 1'b1; en_waddr <= clr_addr; en_wdata <= 13'd0;
                    clr_addr <= clr_addr + 1'b1;
                    if (clr_addr == 9'd511) begin
                        rr_addr <= {c_page, 8'd12};
                        c_ph <= 2'd0;
                        cst <= clr_ret ? C_EN : C_IDLE;
                        clr_ret <= 1'b0;
                    end
                end
                default: cst <= C_IDLE;
            endcase
            if (pl_commit && cst != C_IDLE)    // cannot happen at the link frame rate; counted
                dropped_commits <= dropped_commits + 1'b1;
            if (!link_up || b_ana_status[2:0] != 3'd3) rf_have <= 1'b0;
            // UI events (after the state machine: they win over a row finishing on this clock)
            if (sc_commit) begin
                u_fvalid <= 1'b0;
                if (sc_gen == 8'd0) ui_gen <= 8'd0;
            end
            if (sc_start && u_bhdr && u_bgen != sc_gen) begin
                u_bhdr <= 1'b0; u_apend <= 1'b0;
            end
            if (pic_change || ui_clear) begin
                u_fvalid <= 1'b0; ui_gen <= 8'd0; u_bhdr <= 1'b0; u_apend <= 1'b0; u_ipend <= 8'd0;
            end
            if (frame_flip && rf_pend) rf_id_f <= rf_id_b;
            // page flips at the first pixel of a frame (see video side)
            if (frame_flip) begin
                if (lv_pend) begin lv_front <= ~lv_front; lv_pend <= 1'b0; end
                if (rf_pend) begin rf_front <= ~rf_front; rf_pend <= 1'b0; end
                if (tx_pend) begin tx_front <= ~tx_front; tx_pend <= 1'b0; end
            end
        end
    end

    // ================================================================ video pipeline
    reg [9:0]  xi;
    reg [8:0]  yi;
    assign     in_xfer = s_valid && s_ready;
    wire [9:0] px = s_user ? 10'd0 : xi;
    wire [8:0] py = s_user ? 9'd0 : yi;
    assign     frame_flip = in_xfer && s_user;

    // per-frame display state, latched with the frame's first pixel
    reg        f_live, f_inval, f_ref, f_en, f_txt, f_link, f_adj;
    reg        f_ui;                       // V4: a UI page is shown in this frame
    reg [1:0]  f_pic;
    reg [2:0]  f_card;                     // S3: candidate card of picture 2 (row 3 front copy)
    reg        f_med;                      // S4: this frame shows a media page
    reg [1:0]  mk_m;  reg [4:0] mk_k;      // S4: scan mask mode / frame counter of this frame (e21 P1: 5 bits)
    reg        f_cc, f_ccfb;  reg [2:0] f_ccc;  reg [2:0] f_seg;  reg f_rp;  reg [1:0] f_s5c;   // e21 P1
    reg        f_hl;  reg [4:0] hl_cnt;    // S4: reference highlight (R7)
    reg        hl_have;  reg [25:0] hl_id;
    reg        f_lauto;                    // S4: automatic mode of the media line (latched per frame)
    reg  [3:0] f_prog;                     // S7: program line row of this frame
    reg [5:0]  f_blink;                    // frame counter (blink: bit 5)
    reg        f_lpage, f_rpage, f_tpage;
    reg [31:0] f_head;
    reg        f_lv_valid, f_lv_adj;
    reg [1:0]  f_lv_cfg, f_rf_cfg;
    wire n_live  = link_up && lv_age < LIVE_MAX && (lv_pend ? lv_valid_b : f_lv_valid);
    wire n_adj   = n_live && (lv_pend ? lv_adj_b : f_lv_adj);
    wire n_inval = link_up && lv_age < LIVE_MAX && !(lv_pend ? lv_valid_b : f_lv_valid);
    wire [1:0] n_lcfg = lv_pend ? lv_cfg_b : f_lv_cfg;
    wire [1:0] n_rcfg = rf_pend ? rf_cfg_b : f_rf_cfg;
    wire n_ref   = n_live && b_ana_status[2:0] == 3'd3 && n_rcfg == n_lcfg && rf_have;
    wire n_en    = link_up && en_age < ENERGY_MAX && e_have;
    wire n_txt   = link_up && tx_age < TEXT_MAX;
    wire n_ui    = link_up && u_fresh && (u_adopt_now || u_fvalid);
    // front copy of row 3 after this flip (page adoption flips all rows, an in-page update one)
    wire n_sel3  = u_adopt_now ? ~u_sel[3] : (u_sel[3] ^ u_ipend[3]);
    wire [2:0] n_card = u_card[n_sel3];
    wire       n_med  = n_ui && (u_adopt_now ? u_bmed : u_fmed);
    // scan mask of the next frame
    wire [4:0] mk_k1  = (mk_k == MK_N4) ? MK_N4 : mk_k + 5'd1;
    // closing starts at k = 1, opening at k = 0 (the first opening frame is still fully covered: the first
    // frame of a new picture is never shown before the opening starts), covered = 12
    wire [4:0] n_mkk  = (mk_mode == 2'd0) ? 5'd0 : (mk_mode == 2'd2) ? MK_N4 : (mk_mode == mk_m) ? mk_k1 :
                        (mk_mode == 2'd3) ? 5'd0 : 5'd1;
    // reference highlight: a reference shown with an identity not highlighted yet
    wire [25:0] n_rid  = rf_pend ? rf_id_b : rf_id_f;
    wire       hl_new = n_ref && !(hl_have && hl_id == n_rid);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            xi <= 10'd0; yi <= 9'd0;
            f_live <= 1'b0; f_inval <= 1'b0; f_ref <= 1'b0; f_en <= 1'b0; f_txt <= 1'b0; f_link <= 1'b0;
            f_lpage <= 1'b0; f_rpage <= 1'b0; f_tpage <= 1'b0; f_head <= 32'd0;
            f_lv_valid <= 1'b0; f_lv_cfg <= 2'd2; f_rf_cfg <= 2'd2; f_lv_adj <= 1'b0; f_adj <= 1'b0;
            f_ui <= 1'b0; f_pic <= 2'd0; f_blink <= 6'd0; f_card <= 3'd0;
            f_med <= 1'b0; mk_m <= 2'd0; mk_k <= 5'd0; mk_closed <= 1'b0; mk_opened <= 1'b0;
            f_cc <= 1'b0; f_ccfb <= 1'b0; f_ccc <= 3'd0; f_seg <= 3'd0; f_rp <= 1'b0; f_s5c <= 2'd0;
            f_hl <= 1'b0; hl_cnt <= 5'd0; hl_have <= 1'b0; hl_id <= 26'd0; f_lauto <= 1'b0; f_prog <= 4'd0;
        end else if (in_xfer) begin
            mk_closed <= 1'b0; mk_opened <= 1'b0;
            if (!link_up || ui_clear) hl_have <= 1'b0;
            if (s_last) begin xi <= 10'd0; yi <= py + 1'b1; end
            else begin xi <= px + 1'b1; yi <= py; end
            if (s_user) begin
                f_live <= n_live; f_inval <= n_inval; f_ref <= n_ref; f_en <= n_en; f_txt <= n_txt;
                f_link <= link_up;
                f_lpage <= lv_pend ? ~lv_front : lv_front;
                f_rpage <= rf_pend ? ~rf_front : rf_front;
                f_tpage <= tx_pend ? ~tx_front : tx_front;
                f_head <= e_head;
                f_lv_valid <= lv_pend ? lv_valid_b : f_lv_valid;
                f_lv_adj   <= lv_pend ? lv_adj_b : f_lv_adj;
                f_adj      <= n_adj;
                f_lv_cfg <= n_lcfg; f_rf_cfg <= n_rcfg;
                f_ui <= n_ui; f_pic <= play_index; f_blink <= f_blink + 1'b1; f_card <= n_card;
                f_med <= n_med; mk_m <= mk_mode; mk_k <= n_mkk; f_lauto <= loc_auto; f_prog <= seq_prog;
                f_cc <= cc_on && mk_mode == 2'd2; f_ccfb <= cc_fb; f_ccc <= cc_card; f_seg <= seq_seg;
                f_rp <= rp_on; f_s5c <= s5_code;
                mk_closed <= mk_mode == 2'd1 && n_mkk == MK_N4;
                mk_opened <= mk_mode == 2'd3 && n_mkk == MK_N4;
                f_hl <= hl_new || hl_cnt > 5'd1;
                hl_cnt <= hl_new ? 5'd30 : (hl_cnt != 5'd0) ? hl_cnt - 5'd1 : 5'd0;
                if (hl_new) begin hl_have <= 1'b1; hl_id <= n_rid; end
            end
        end else begin
            mk_closed <= 1'b0; mk_opened <= 1'b0;
            if (!link_up || ui_clear) hl_have <= 1'b0;
        end
    end
    // the user pixel already uses the new frame state
    wire       c_live = s_user ? n_live  : f_live;
    wire       c_inval= s_user ? n_inval : f_inval;
    wire       c_ref  = s_user ? n_ref   : f_ref;
    wire       c_en   = s_user ? n_en    : f_en;
    wire       c_txt  = s_user ? n_txt   : f_txt;
    wire       c_link = s_user ? link_up : f_link;
    wire       c_adj  = s_user ? n_adj   : f_adj;
    wire       c_lp   = s_user ? (lv_pend ? ~lv_front : lv_front) : f_lpage;
    wire       c_rp   = s_user ? (rf_pend ? ~rf_front : rf_front) : f_rpage;
    wire       c_tp   = s_user ? (tx_pend ? ~tx_front : tx_front) : f_tpage;
    wire [31:0] c_head = s_user ? e_head : f_head;
    wire       c_ui   = s_user ? n_ui    : f_ui;
    wire [1:0] c_pic  = s_user ? play_index : f_pic;
    wire [2:0] c_card = s_user ? n_card  : f_card;
    wire       c_med  = s_user ? n_med   : f_med;
    wire       c_lauto = s_user ? loc_auto : f_lauto;
    wire [3:0] c_prog = s_user ? seq_prog : f_prog;
    wire       c_hl   = s_user ? hl_new || hl_cnt > 5'd1 : f_hl;
    wire [1:0] c_mkm  = s_user ? mk_mode : mk_m;
    wire [4:0] c_mkk  = s_user ? n_mkk   : mk_k;
    wire       c_cc   = s_user ? (cc_on && mk_mode == 2'd2) : f_cc;      // e21 P1
    wire       c_ccfb = s_user ? cc_fb : f_ccfb;
    wire [2:0] c_ccc  = s_user ? cc_card : f_ccc;
    wire [2:0] c_seg  = s_user ? seq_seg : f_seg;
    wire       c_rpn  = s_user ? rp_on : f_rp;
    wire [1:0] c_s5c  = s_user ? s5_code : f_s5c;
    wire       c_wide = (s_user ? n_lcfg : f_lv_cfg) == 2'd2;
    // scan mask of the input pixel (R5; S7 scroll curtain): cover / bronze rod (row) / silk weave
    // d19: eased position for MK_N = 12 (0 and 240 at the ends as before), linear otherwise
    function [8:0] mk_pos; input [4:0] k; begin
        mk_pos = k * MK_STEP9;
        if (MK_N == 18) case (k)   // e21 P1: smoothstep, 18 frames
        5'd0: mk_pos = 9'd0;
        5'd1: mk_pos = 9'd2;
        5'd2: mk_pos = 9'd8;
        5'd3: mk_pos = 9'd18;
        5'd4: mk_pos = 9'd30;
        5'd5: mk_pos = 9'd45;
        5'd6: mk_pos = 9'd62;
        5'd7: mk_pos = 9'd81;
        5'd8: mk_pos = 9'd100;
        5'd9: mk_pos = 9'd120;
        5'd10: mk_pos = 9'd140;
        5'd11: mk_pos = 9'd159;
        5'd12: mk_pos = 9'd178;
        5'd13: mk_pos = 9'd195;
        5'd14: mk_pos = 9'd210;
        5'd15: mk_pos = 9'd222;
        5'd16: mk_pos = 9'd232;
        5'd17: mk_pos = 9'd238;
        5'd18: mk_pos = 9'd240;
        default: mk_pos = 9'd240;
        endcase
        else if (MK_N == 12) case (k)
        5'd0: mk_pos = 9'd0;
        5'd1: mk_pos = 9'd5;
        5'd2: mk_pos = 9'd18;
        5'd3: mk_pos = 9'd38;
        5'd4: mk_pos = 9'd62;
        5'd5: mk_pos = 9'd90;
        5'd6: mk_pos = 9'd120;
        5'd7: mk_pos = 9'd150;
        5'd8: mk_pos = 9'd178;
        5'd9: mk_pos = 9'd202;
        5'd10: mk_pos = 9'd222;
        5'd11: mk_pos = 9'd235;
        5'd12: mk_pos = 9'd240;
        default: mk_pos = 9'd240;
        endcase
    end endfunction
    function [6:0] pp_len; input [3:0] i; begin
        case (i)
        4'd0: pp_len = 7'd72;
        4'd1: pp_len = 7'd67;
        4'd2: pp_len = 7'd64;
        4'd3: pp_len = 7'd60;
        4'd4: pp_len = 7'd57;
        4'd5: pp_len = 7'd53;
        4'd6: pp_len = 7'd51;
        4'd7: pp_len = 7'd48;
        4'd8: pp_len = 7'd45;
        4'd9: pp_len = 7'd43;
        4'd10: pp_len = 7'd40;
        4'd11: pp_len = 7'd38;
        default: pp_len = 7'd0;
        endcase
    end endfunction
    wire [8:0] mk20   = mk_pos(c_mkk);                       // d19: eased (was k * (240 / MK_N))
    wire [8:0] mk_t   = (c_mkm == 2'd1) ? mk20 : (c_mkm == 2'd2) ? 9'd240 : 9'd240 - mk20;     // upper curtain end
    wire [8:0] mk_b   = (c_mkm == 2'd1) ? 9'd480 - mk20 : (c_mkm == 2'd2) ? 9'd240 : 9'd240 + mk20;   // lower start
    wire       mk_cov = c_mkm != 2'd0 && (py < mk_t || py >= mk_b);
    wire       rod_t  = py + 9'd8 >= mk_t && py < mk_t;
    wire       rod_b  = py >= mk_b && py < mk_b + 9'd8;
    wire       mk_edg = c_mkm != 2'd0 && (rod_t || rod_b);
    wire [8:0] mk_rr  = rod_t ? py + 9'd8 - mk_t : py - mk_b;
    // d19: distance from the curtain edge into the cover (rods 0..7), gradient step, Y2 pipes / rod ends, shadow
    wire [8:0] mk_d   = (py < mk_t) ? mk_t - 9'd1 - py : py - mk_b;
    wire [4:0] mk_gi  = (mk_d[8:3] > 6'd31) ? 5'd31 : mk_d[7:3];
    wire [8:0] mk_e   = mk_d - 9'd8;                         // rows beyond the rod (valid when mk_d >= 8)
    wire [9:0] pp_rel = px - 10'd250;
    reg  [3:0] pp_i;
    reg  [9:0] pp_c;
    integer    pp_j;
    always @* begin
        pp_i = 4'd0;
        for (pp_j = 1; pp_j < 12; pp_j = pp_j + 1) if (pp_rel >= 12 * pp_j) pp_i = pp_j;
        pp_c = pp_rel - 10'd12 * pp_i;
    end
    wire [6:0] pp_l   = pp_len(pp_i);
    wire       mk_pp  = CURTAIN_Y2 != 0 && mk_cov && px >= 10'd250 && px < 10'd394 && pp_c < 10'd8 &&
                        mk_d >= 9'd8 && mk_e < {2'b00, pp_l};
    wire [1:0] mk_pv  = (mk_e + 9'd2 >= {2'b00, pp_l}) ? 2'd2 : (mk_e == 9'd10 || mk_e == 9'd11) ? 2'd1 : 2'd0;
    wire       mk_cap = CURTAIN_Y2 != 0 && mk_edg && (px < 10'd12 || px >= 10'd628);
    wire [8:0] sh_u   = py - mk_t;                           // rows below the upper curtain end
    wire [8:0] sh_d   = mk_b - 9'd1 - py;                    // rows above the lower curtain start
    wire       sh_uv  = mk_t != 9'd0 && py >= mk_t && sh_u < 9'd6;
    wire       sh_dv  = mk_b != 9'd480 && py < mk_b && sh_d < 9'd6;
    wire [2:0] mk_sr  = (c_mkm == 2'd0 || mk_cov) ? 3'd7 :
                        (sh_uv && (!sh_dv || sh_u <= sh_d)) ? sh_u[2:0] : sh_dv ? sh_d[2:0] : 3'd7;
    // candidate card frame (2 px) of card c_card (1..4) on picture 2
    reg  [8:0] cd_y0;
    always @* case (c_card)
        3'd1: cd_y0 = 9'd118;
        3'd2: cd_y0 = 9'd180;
        3'd3: cd_y0 = 9'd242;
        default: cd_y0 = 9'd304;
    endcase
    wire [8:0] cd_dy  = py - cd_y0;
    wire       cd_sel = c_card >= 3'd1 && c_card <= 3'd4 && c_pic == 2'd2 && !c_med;
    wire       cd_in  = px >= 10'd576 && px < 10'd636 && py >= cd_y0 && cd_dy < 9'd58;
    wire       cd_edge = px < 10'd578 || px >= 10'd634 || cd_dy < 9'd2 || cd_dy >= 9'd56;
    // e24 (工具/edit_e24_disp.py): instrument card frame (3 px) on picture 2 in the media page while program row 3 + k
    // (recording clip k) is shown: outer x 68 + 124 k .. 185 + 124 k, y 249 .. 356 (PIC3 of 上卡包-e24)
    wire [1:0] ic_k    = c_prog[1:0] - 2'd3;                  // rows 3..6 -> 0..3
    wire [9:0] ic_x0   = 10'd68 + {1'b0, ic_k, 7'd0} - {6'd0, ic_k, 2'd0};   // 68 + 124 k
    wire [9:0] ic_dx   = px - ic_x0;
    wire       ic_sel  = c_med && c_pic == 2'd2 && c_prog >= 4'd3 && c_prog <= 4'd6;
    wire       ic_in   = px >= ic_x0 && ic_dx < 10'd117 && py >= 9'd249 && py < 9'd356;
    wire       ic_edge = ic_dx < 10'd3 || ic_dx >= 10'd114 || py < 9'd252 || py >= 9'd353;

    // ---- UI rows of the current line: at the first pixel of each line the eight rows of the
    // frame's picture are scanned (one per clock) and the rows covering this line are kept as two
    // candidates (the row table never has more than two rows on one line, gen_ui_rows.py checks
    // it). The first UI pixel of any row is at x >= 16, so the scan (8 clocks) is done before it.
    reg  [2:0] pr;
    reg        pr_run, l_done;
    reg  [8:0] l_y;
    wire       pr_pres, pr_x2;
    wire [9:0] pr_anc;
    wire [8:0] pr_y;
    wire [1:0] pr_al;
    wire [5:0] pr_max;
    ui_row_table u_rt_px (.pic(f_med ? 2'd1 : f_pic), .row(pr), .present(pr_pres), .anchor(pr_anc), .y(pr_y), .align(pr_al),
                          .maxc(pr_max), .x2(pr_x2));
    wire [3:0] pr_slot = {pr, u_sel[pr]};
    wire [5:0] pr_len0 = u_len[pr_slot];
    wire [5:0] pr_len  = (pr_len0 > pr_max) ? pr_max : pr_len0;
    wire [9:0] pr_w    = pr_x2 ? {pr_len, 4'd0} : {1'b0, pr_len, 3'd0} + {2'b00, pr_len, 2'd0};   // T2: 16 / 12 px
    wire [9:0] pr_x0   = (pr_al == 2'd0) ? pr_anc : (pr_al == 2'd1) ? pr_anc - pr_w : pr_anc - {1'b0, pr_w[9:1]};
    wire [8:0] pr_dy   = l_y - pr_y;
    wire       pr_hit  = pr_pres && pr_len != 6'd0 && l_y >= pr_y && pr_dy < (pr_x2 ? 9'd32 : 9'd24);
    reg        ca_v, cb_v;                         // two candidates: x range, row offset, 2x, slot, attribute
    reg  [9:0] ca_x0, ca_x1, cb_x0, cb_x1;
    reg  [4:0] ca_dy, cb_dy;
    reg        ca_s, cb_s;
    reg  [3:0] ca_sl, cb_sl;
    reg  [4:0] ca_at, cb_at;
    wire       line_start = in_xfer && px == 10'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pr <= 3'd0; pr_run <= 1'b0; l_done <= 1'b0; l_y <= 9'd0;
            ca_v <= 1'b0; cb_v <= 1'b0; ca_x0 <= 10'd0; ca_x1 <= 10'd0; cb_x0 <= 10'd0; cb_x1 <= 10'd0;
            ca_dy <= 5'd0; cb_dy <= 5'd0; ca_s <= 1'b0; cb_s <= 1'b0; ca_sl <= 4'd0; cb_sl <= 4'd0;
            ca_at <= 5'd0; cb_at <= 5'd0;
        end else if (line_start) begin
            l_y <= py; pr <= 3'd0; pr_run <= 1'b1; l_done <= 1'b0; ca_v <= 1'b0; cb_v <= 1'b0;
        end else if (pr_run) begin
            pr <= pr + 1'b1;
            if (pr == 3'd7) begin pr_run <= 1'b0; l_done <= 1'b1; end
            if (pr_hit && !ca_v) begin
                ca_v <= 1'b1; ca_x0 <= pr_x0; ca_x1 <= pr_x0 + pr_w; ca_dy <= pr_dy[4:0]; ca_s <= pr_x2;
                ca_sl <= pr_slot; ca_at <= u_attr[pr_slot];
            end else if (pr_hit && !cb_v) begin
                cb_v <= 1'b1; cb_x0 <= pr_x0; cb_x1 <= pr_x0 + pr_w; cb_dy <= pr_dy[4:0]; cb_s <= pr_x2;
                cb_sl <= pr_slot; cb_at <= u_attr[pr_slot];
            end
        end
    end
    // ---- stage 0: does a candidate cover the input pixel
    wire       ha     = ca_v && px >= ca_x0 && px < ca_x1;
    wire       hb     = cb_v && px >= cb_x0 && px < cb_x1;
    wire       uh0    = l_done && !line_start && (ha || hb);
    wire [9:0] u_dx   = px - (ha ? ca_x0 : cb_x0);
    wire       u_s    = ha ? ca_s : cb_s;
    wire [4:0] u_dy   = ha ? ca_dy : cb_dy;
    wire [19:0] u_m683 = {10'd0, u_dx} * 20'd683;              // T2: dx / 12 = (dx * 683) >> 13 (dx < 1024)
    wire [5:0]  u_q12  = u_m683[18:13];
    wire [9:0]  u_r12  = u_dx - {4'd0, u_q12} * 10'd12;
    wire [5:0] u_cell0 = u_s ? u_dx[9:4] : u_q12;
    wire [3:0] u_col0  = u_s ? u_dx[3:0] : u_r12[3:0];
    wire [4:0] u_grow0 = u_dy;
    wire [3:0] u_sl0   = ha ? ca_sl : cb_sl;
    wire [4:0] u_at0   = ha ? ca_at : cb_at;

    // ---- stage registers
    reg        v1, v2, v3;
    reg        u1, u2, u3, l1, l2, l3;
    reg [23:0] d1, d2, d3;
    reg [9:0]  x1, x2, x3;
    reg [8:0]  y1, y2, y3;
    reg [7:0]  fl1, fl2, fl3;             // {ui, adjust, link, txt, en, ref, inval, live}
    reg        uh1, uh2, uh3;             // V4 UI row pixel
    reg [3:0]  usl1, usl2;
    reg [5:0]  uce1, uce2;
    reg        cd1, cd2, cd3;             // S3: candidate card frame pixel
    reg        ic1, ic2, ic3;             // e24: instrument card frame pixel
    reg        as_cjk2, as_half2;         // S3: A status cell (stage 2): CJK half or ASCII (ch2)
    reg [6:0]  as_code2;
    reg        as_lib2;                   // S4: library of the A cell
    reg        as_chap2;                  // e21 C-b: A cell is a chapter glyph (cjk, code < 0x80: g = 256 + code[6:0])
    reg [3:0]  fr2;                       // S4: font row of a non-UI-row glyph (A status / media line / scale)
    reg [7:0]  xf1, xf2, xf3;             // S4: {media line, media, highlight, wide, mask cover, rod, weave, scale}
    reg [2:0]  mr1, mr2, mr3;             // S7: rod row 0..7 (d19: pipe column 0..7 on a pipe pixel)
    reg [10:0] cz1, cz2, cz3;             // d19: {shadow row (7 none), rod end, pipe shade, gradient step}
    reg        pl1, pl2, pl3;             // S7: program line pixel
    reg        cc1, cc2, cc3;             // e21 P1: chapter card pixel
    reg  [1:0] ccl2, ccl3;               // e21 P1: chapter line colour 0 brass, 1 ivory, 2 grey
    reg        sgo1, sgo2, sgo3;          // e21 P1: program cell in the current segment
    reg  [2:0] sgc1, sgc2, sgc3;          // e21 P1: five-element colour of the current segment (0 none)
    reg        ccl1a, ccl1f;
    reg        rpn1, rpn2, rpn3;             // e21 P1: report panel frame
    reg  [1:0] gs3;                       // T2: stage-3 glyph source (0 none, 1 ASCII 12x24, 2 CJK 24x24, 3 banner)
    reg  [4:0] gc3;                       // T2: glyph column (CJK right half 12.., banner right half 16..)
    reg  [4:0] acell1, acol1, acol2;      // T2: A local line cell / column
    reg        ast1, ast2, as3;           // T2: A status pixel
    reg        alk2, alk3;                // T2: A status cell of the link part (green / red)
    reg        as_asc2;                   // T2: A line ASCII cell
    reg  [7:0] as_chr2;
    reg  [4:0] ar2;                       // T2: A line glyph row 0..23
    wire [1:0] gsrc2;                     // T2: stage-2 glyph source / column (defined with the glyph reads)
    wire [4:0] gcol2;
    reg        lat_v;                     // S3: last CJK first cell of the current row
    reg [7:0]  lat_code;                  // S4: {library, code}
    reg [5:0]  lat_cell;
    reg [3:0]  lat_slot;
    reg [3:0]  uco1, uco2, uco3;
    reg [4:0]  ugr1, ugr2;
    reg [4:0]  uat1, uat2, uat3;          // attribute; bit2 = hidden by the blink phase
    reg [8:0]  uq2;                       // UI cell {library, byte} (RAM read with stage 2)
    reg        as1;                       // A status area (UI mode) character pixel
    reg        lp1, rp1, tp1;
    reg [8:0]  ea1;  reg [3:0] et1, et2, et3;
    reg [15:0] lvq3; reg [7:0] rfq3; reg [12:0] enq3;
    reg [15:0] lvq2; reg [7:0] rfq2; reg [12:0] enq2;
    reg [7:0]  ch2;                        // character code for the font read
    wire [7:0] font_q;

    wire load3 = !v3 || m_ready;
    wire load2 = !v2 || load3;
    wire load1 = !v1 || load2;
    assign s_ready = load1;
    assign m_valid = v3;
    assign m_user  = u3;
    assign m_last  = l3;

    // A status row (32 chars)
    localparam [8*8-1:0]  S_LOK = "LINK:OK ", S_LNO = "LINK:-- ";
    localparam [8*13-1:0] S_SLV = " SPEC:LIVE   ", S_SIN = " SPEC:INVALID", S_SND = " SPEC:NODATA ",
                          S_SAD = " SPEC:ADJUST ";
    localparam [8*11-1:0] S_BIN = " BIN 15.6HZ";
`include "a_status_codes.vh"
    // T2 A status cell (one line): cells 0..7 link, 8 blank, 9..18 spectrum state; {cjk, lib, code, half}, blank
    // (ASCII space) beyond the text
    function [10:0] as1_cell;
        input [4:0] c;
        input lk, lv, inv, adj;
        integer j;                             // constant indices only (no index arithmetic)
        begin
            as1_cell = {2'b00, 8'h20, 1'b0};
            for (j = 0; j < 8; j = j + 1)
                if (c == j) begin
                    if (lk) as1_cell = AS1_L_OK[11 * (AS1_L_OK_N - 1 - j) +: 11];
                    else    as1_cell = AS1_L_NO[11 * (AS1_L_NO_N - 1 - j) +: 11];
                end
            for (j = 0; j < 10; j = j + 1)
                if (c == j + 9) begin
                    if (lv && adj) begin
                        if (j < AS1_S_ADJ_N) as1_cell = AS1_S_ADJ[11 * (AS1_S_ADJ_N - 1 - j) +: 11];
                    end else if (lv) begin
                        if (j < AS1_S_LIVE_N) as1_cell = AS1_S_LIVE[11 * (AS1_S_LIVE_N - 1 - j) +: 11];
                    end else if (inv) begin
                        if (j < AS1_S_INV_N) as1_cell = AS1_S_INV[11 * (AS1_S_INV_N - 1 - j) +: 11];
                    end else begin
                        if (j < AS1_S_ND_N) as1_cell = AS1_S_ND[11 * (AS1_S_ND_N - 1 - j) +: 11];
                    end
                end
        end
    endfunction
    wire [10:0] as_c1;
    // S4: A local media line cell (14 cells): automatic / manual text, cell AS_MA_DIGIT = picture digit
    function [10:0] am_cell;
        input [3:0] c;
        input       auto;
        input [1:0] pic;
        integer j;
        begin
            am_cell = {2'b00, 8'h20, 1'b0};
            for (j = 0; j < 14; j = j + 1)
                if (c == j) begin
                    if (j == AS_MA_DIGIT)  am_cell = {2'b00, 8'h31 + {6'd0, pic}, 1'b0};   // '1' + picture
                    else if (auto)         am_cell = AS_MA_AUTO[11 * (AS_MA_AUTO_N - 1 - j) +: 11];
                    else                   am_cell = AS_MA_MAN[11 * (AS_MA_MAN_N - 1 - j) +: 11];
                end
        end
    endfunction
`include "freq_scale.vh"

    function [7:0] row0_char;
        input [5:0] c;
        input lk, lv, inv, adj;
        reg [8*8-1:0] a; reg [8*13-1:0] b;
        begin
            a = lk ? S_LOK : S_LNO;
            b = (lv && adj) ? S_SAD : lv ? S_SLV : inv ? S_SIN : S_SND;
            if (c < 6'd8)       row0_char = a[8 * (7 - c) +: 8];
            else if (c < 6'd21) row0_char = b[8 * (20 - c) +: 8];
            else if (c < 6'd32) row0_char = S_BIN[8 * (31 - c) +: 8];
            else                row0_char = 8'h20;
        end
    endfunction

    wire [9:0] x1m56 = x1 - 10'd56;
    wire [9:0] x1m16 = x1 - 10'd16;
    wire [8:0] y1m8   = y1 - 9'd8;
    reg        am_auto1; reg [1:0] am_pic1;
    // T2 A local lines (12 px cells, 24 px rows): status x 404..631 / y 11..34, media line x 464..631 / y 50..73,
    // program line x 16..303 / y 428..451 (cell {cjk, lib, code, half} read at stage 0 -> 1); cell = dx / 12
    wire       st0    = c_ui && py >= 9'd11 && py < 9'd35 && px >= 10'd404 && px < 10'd632;
    wire       am0    = c_ui && c_med && py >= 9'd50 && py < 9'd74 && px >= 10'd464 && px < 10'd632;
    wire       pl0    = c_ui && c_med && py >= 9'd428 && py < 9'd452 && px >= 10'd16 && px < 10'd304;
    wire [9:0] a_dx0  = px - (pl0 ? 10'd16 : am0 ? 10'd464 : 10'd404);
    wire [17:0] a_m683 = {9'd0, a_dx0[8:0]} * 18'd683;
    wire [4:0] a_cell0 = a_m683[17:13];
    wire [8:0] a_col9 = a_dx0[8:0] - {4'd0, a_cell0} * 9'd12;
    wire [10:0] pl_q;
    s7_pline_rom u_pline (.clk(clk), .en(load1), .addr({c_prog, a_cell0}), .data(pl_q));
    // e21 P1b chapter card: line 0 y 150..173, line 1 y 300..323, centred (chap_len cells of 12 px)
`include "e21_chap_tab.vh"
    wire       cc_l1  = py >= 9'd300;
    wire [2:0] cc_cd  = (cc_l1 && c_ccfb) ? 3'd7 : c_ccc;
    wire [5:0] cc_n   = chap_len(cc_cd, cc_l1 && !c_ccfb);
    wire       cc_lok = !(cc_l1 && !c_ccfb && (c_ccc == 3'd4 || c_ccc == 3'd5) && c_s5c != 2'd3);
    wire [9:0] cc_x0  = 10'd320 - {cc_n, 2'b00} - {1'b0, cc_n, 1'b0};      // 320 - 6 n
    wire [9:0] cc_dx  = px - cc_x0;
    wire       cc0    = c_cc && cc_lok && ((py >= 9'd150 && py < 9'd174) || (py >= 9'd300 && py < 9'd324)) &&
                        px >= cc_x0 && cc_dx < {cc_n, 3'b000} + {1'b0, cc_n, 2'b00};
    wire [18:0] cc_m683 = {9'd0, cc_dx} * 19'd683;
    wire [5:0] cc_cell0 = cc_m683[18:13];
    wire [9:0] cc_col10 = cc_dx - {4'd0, cc_cell0} * 10'd12;
    wire [10:0] cc_q;
    e21_chap_rom u_chap (.clk(clk), .en(load1), .addr({cc_cd, cc_l1 && !c_ccfb, cc_cell0}), .data(cc_q));
    // e21 P1 program-line segments: cells [lo, hi) of the current segment (rows 0 / 1; others: none)
    function [11:0] seg_of; input [3:0] pr; input [2:0] sg; begin
        seg_of = 12'd0;
        if (pr == 4'd0) case (sg)       // e21 F1: 五声上行 宫商角徵羽 (cell 8 = space): 宫 9..10, 商 11..12, 角 13..14, 徵 15..16, 羽 17..18
            3'd0: seg_of = {6'd9, 6'd11};  3'd1: seg_of = {6'd11, 6'd13}; 3'd2: seg_of = {6'd13, 6'd15};
            3'd3: seg_of = {6'd15, 6'd17}; 3'd4: seg_of = {6'd17, 6'd19}; default: seg_of = 12'd0;
        endcase
        else if (pr == 4'd1) case (sg)  // 先听262 再听266 一起听: 0..6 / 8..14 / 16..21 (the rest: 16..21 too)
            3'd0: seg_of = {6'd0, 6'd7};   3'd1: seg_of = {6'd8, 6'd15};  default: seg_of = {6'd16, 6'd22};
        endcase
    end endfunction
    wire [11:0] sg_r  = seg_of(c_prog, c_seg);
    wire        sg_use = c_prog == 4'd0 || c_prog == 4'd1;
    wire        sg_on0 = !sg_use || (a_cell0 >= sg_r[11:6] && a_cell0 < sg_r[5:0]);
    wire [2:0]  sg_col0 = (c_prog == 4'd0 && c_seg <= 3'd4) ? c_seg + 3'd1 : 3'd0;   // 1..5 = 宫..羽 colour
    assign     as_c1  = cc1 ? cc_q : pl1 ? pl_q :
                        xf1[7] ? am_cell(acell1[3:0], am_auto1, am_pic1)
                               : as1_cell(acell1, fl1[5], fl1[0], fl1[1], fl1[6]);
    // UI cell RAM read with stage 2 (address from stage 1)
    always @(posedge clk)
        if (load2) uq2 <= ui_mem[{usl1, uce1}];
    reg  [31:0] f1_head;
    wire [31:0] eq1  = f1_head - 32'd255 + {24'd0, x1m56[8:1]};
    reg  [7:0]  r1_char;                   // row-0 character (A text)
    reg         row1_1;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0;
            u1 <= 1'b0; u2 <= 1'b0; u3 <= 1'b0; l1 <= 1'b0; l2 <= 1'b0; l3 <= 1'b0;
            d1 <= 24'd0; d2 <= 24'd0; d3 <= 24'd0; x1 <= 10'd0; x2 <= 10'd0; x3 <= 10'd0;
            y1 <= 9'd0; y2 <= 9'd0; y3 <= 9'd0; fl1 <= 8'd0; fl2 <= 8'd0; fl3 <= 8'd0;
            uh1 <= 1'b0; uh2 <= 1'b0; uh3 <= 1'b0; usl1 <= 4'd0; uce1 <= 6'd0; usl2 <= 4'd0; uce2 <= 6'd0;
            cd1 <= 1'b0; cd2 <= 1'b0; cd3 <= 1'b0; ic1 <= 1'b0; ic2 <= 1'b0; ic3 <= 1'b0; as_cjk2 <= 1'b0; as_half2 <= 1'b0; as_code2 <= 7'd0;
            gs3 <= 2'd0; gc3 <= 5'd0; acell1 <= 5'd0; acol1 <= 5'd0; acol2 <= 5'd0; ast1 <= 1'b0; ast2 <= 1'b0;
            as3 <= 1'b0; alk2 <= 1'b0; alk3 <= 1'b0; as_asc2 <= 1'b0; as_chr2 <= 8'h20; ar2 <= 5'd0;
            lat_v <= 1'b0; lat_code <= 8'd0; lat_cell <= 6'd0; lat_slot <= 4'd0;
            as_lib2 <= 1'b0; as_chap2 <= 1'b0; fr2 <= 4'd0; xf1 <= 8'd0; xf2 <= 8'd0; xf3 <= 8'd0; am_auto1 <= 1'b0; am_pic1 <= 2'd0;
            mr1 <= 3'd0; mr2 <= 3'd0; mr3 <= 3'd0; pl1 <= 1'b0; pl2 <= 1'b0; pl3 <= 1'b0;
            cc1 <= 1'b0; cc2 <= 1'b0; cc3 <= 1'b0; ccl2 <= 2'd0; ccl3 <= 2'd0; ccl1a <= 1'b0; ccl1f <= 1'b0;
            sgo1 <= 1'b1; sgo2 <= 1'b1; sgo3 <= 1'b1; sgc1 <= 3'd0; sgc2 <= 3'd0; sgc3 <= 3'd0;
            rpn1 <= 1'b0; rpn2 <= 1'b0; rpn3 <= 1'b0;
            cz1 <= {3'd7, 8'd0}; cz2 <= {3'd7, 8'd0}; cz3 <= {3'd7, 8'd0};
            uco1 <= 4'd0; uco2 <= 4'd0; uco3 <= 4'd0; ugr1 <= 5'd0; ugr2 <= 5'd0;
            uat1 <= 5'd0; uat2 <= 5'd0; uat3 <= 5'd0; as1 <= 1'b0;
            lp1 <= 1'b0; rp1 <= 1'b0; tp1 <= 1'b0; f1_head <= 32'd0; ea1 <= 9'd0;
            et1 <= 4'd0; et2 <= 4'd0; et3 <= 4'd0;
            lvq2 <= 16'hFFFF; rfq2 <= 8'hFF; enq2 <= 13'd0; lvq3 <= 16'hFFFF; rfq3 <= 8'hFF; enq3 <= 13'd0;
            ch2 <= 8'h20; r1_char <= 8'h20; row1_1 <= 1'b0;
        end else begin
            if (load1) begin
                v1 <= s_valid; u1 <= s_user; l1 <= s_last; d1 <= s_data; x1 <= px; y1 <= py;
                fl1 <= {c_ui, c_adj, c_link, c_txt, c_en, c_ref, c_inval, c_live};
                uh1 <= c_ui && uh0 && !cc0; usl1 <= u_sl0;   // e21 F1: chapter card pixels never take a UI row glyph
                uce1 <= u_cell0; uco1 <= u_col0; ugr1 <= u_grow0;
                uat1 <= {u_at0[4], u_s, u_at0[2] && f_blink[5], u_at0[1:0]};   // bit3 = 2x of the row table
                // T2 A local lines: status, media line, program line
                as1 <= st0 || am0 || pl0 || cc0;
                cc1 <= cc0; ccl1a <= cc_l1; ccl1f <= c_ccfb; sgo1 <= sg_on0; sgc1 <= sg_col0;
                rpn1 <= c_rpn;
                // S4: {media line, media, highlight, wide, cover, front, texture, scale label band} (d19: texture = pipe)
                xf1 <= {am0, c_med, c_hl, c_wide, mk_cov, mk_edg, mk_pp, c_ui && py >= 9'd368 && py < 9'd384};
                mr1 <= mk_edg ? mk_rr[2:0] : pp_c[2:0]; pl1 <= pl0;
                cz1 <= {mk_sr, mk_cap, mk_pv, mk_gi};
                acell1 <= cc0 ? cc_cell0[4:0] : a_cell0; acol1 <= cc0 ? cc_col10[4:0] : a_col9[4:0]; ast1 <= st0;
                am_auto1 <= c_lauto; am_pic1 <= c_pic;
                cd1 <= c_ui && cd_sel && cd_in && cd_edge;
                ic1 <= c_ui && ic_sel && ic_in && ic_edge;   // e24
                lp1 <= c_lp; rp1 <= c_rp; tp1 <= c_tp; f1_head <= c_head;
            end
            if (load2) begin
                v2 <= v1; u2 <= u1; l2 <= l1; d2 <= d1; x2 <= x1; y2 <= y1; fl2 <= fl1;
                lvq2 <= lv_mem[{lp1, x1m56[8:3]}];
                rfq2 <= rf_mem[{rp1, x1m56[8:3]}];
                enq2 <= en_mem[eq1[8:0]];
                et2  <= eq1[12:9];
                as_cjk2 <= as1 && as_c1[10]; as_lib2 <= as_c1[9]; as_code2 <= as_c1[7:1]; as_half2 <= as_c1[0];
                as_chap2 <= as_c1[10] && !as_c1[8];
                fr2  <= xf1[0] ? y1[3:0] : y1m8[3:0];
                ar2  <= y1[4:0] - (cc1 ? (ccl1a ? 5'd12 : 5'd22) : pl1 ? 5'd12 : xf1[7] ? 5'd18 : 5'd11);   // y - 300 / 150 / 428 / 50 / 11
                cc2 <= cc1; ccl2 <= !ccl1a ? 2'd0 : ccl1f ? 2'd2 : 2'd1; sgo2 <= sgo1; sgc2 <= sgc1; rpn2 <= rpn1;
                as_asc2 <= as1 && !as_c1[10]; as_chr2 <= as_c1[8:1]; acol2 <= acol1;
                ast2 <= ast1; alk2 <= ast1 && acell1 < 5'd8;
                xf2  <= xf1; mr2 <= mr1; pl2 <= pl1; cz2 <= cz1;
                ch2  <= as1 ? as_c1[8:1] :
                        xf1[0] ? fs_char(xf1[4], x1[9:3]) :
                        (y1 >= 9'd24) ? tx_mem[{tp1, x1m16[8:3]}]
                                      : row0_char(x1m16[8:3], fl1[5], fl1[0], fl1[1], fl1[6]);
                uh2 <= uh1; uco2 <= uco1; ugr2 <= ugr1; uat2 <= uat1; usl2 <= usl1; uce2 <= uce1; cd2 <= cd1; ic2 <= ic1;
            end
            if (load3) begin
                v3 <= v2; u3 <= u2; l3 <= l2; d3 <= d2; x3 <= x2; y3 <= y2; fl3 <= fl2;
                lvq3 <= lvq2; rfq3 <= rfq2; enq3 <= enq2; et3 <= et2;
                uh3 <= uh2; uco3 <= uco2; uat3 <= uat2; cd3 <= cd2; ic3 <= ic2; xf3 <= xf2;
                gs3 <= gsrc2; gc3 <= gcol2; as3 <= ast2 && !uh2; alk3 <= alk2;
                mr3 <= mr2; pl3 <= pl2; cz3 <= cz2;
                cc3 <= cc2; ccl3 <= ccl2; sgo3 <= sgo2; sgc3 <= sgc2; rpn3 <= rpn2;
                // right-half latch: only valid UI pixels of stage 2 (bubbles leave it unchanged)
                if (v2 && uh2) begin
                    if (uq2[7]) begin lat_v <= 1'b1; lat_code <= {uq2[8], uq2[6:0]}; lat_cell <= uce2; lat_slot <= usl2; end
                    else if (uq2[7:0] != 8'h01) lat_v <= 1'b0;
                end
            end
        end
    end

    // font read with stage 3 (addr from stage 2)
    wire [7:0] ch2c = (ch2 < 8'h20 || ch2 > 8'h7F) ? 8'h20 : ch2;
    wire [6:0] gl2  = ch2c[6:0] - 7'h20;
    wire [8:0] y2m8 = y2 - 9'd8;
    // UI cell (S3): ASCII 20..7E; CJK first cell 80..FF = left half; 01 = right half of the latched
    // CJK cell when it is the previous cell of the same row; else blank
    wire       u_rh2  = uq2[7:0] == 8'h01 && lat_v && lat_slot == usl2 && {1'b0, lat_cell} + 7'd1 == {1'b0, uce2};
`include "osd_bmap.vh"
    // T2 glyph of the stage-2 pixel: UI row (normal: ASCII 12x24 / CJK 24x24 left or right half; banner: t2_bmap ->
    // banner ROM, blank outside the banner set) or A local line (ASCII 12x24 / CJK 24x24 with the cell's half)
    wire       u_asc2 = uq2[7:0] >= 8'h20 && uq2[7:0] <= 8'h7E;
    wire       u_cj2  = uq2[7] || u_rh2;
    wire [7:0] u_g2   = uq2[7] ? {uq2[8], uq2[6:0]} : lat_code;   // CJK glyph number {lib, code}
    wire [6:0] u_bm2  = t2_bmap(u_cj2 ? {1'b1, u_g2} : {1'b0, uq2[7:0]});
    wire       u_ban2 = uat2[3];
    wire [1:0] u_src2 = u_ban2 ? (((u_cj2 || u_asc2) && u_bm2[6]) ? 2'd3 : 2'd0) : u_cj2 ? 2'd2 : u_asc2 ? 2'd1 : 2'd0;
    wire [4:0] u_gc2  = (u_rh2 ? (u_ban2 ? 5'd16 : 5'd12) : 5'd0) + {1'b0, uco2};
    wire [1:0] a_src2 = as_cjk2 ? 2'd2 : as_asc2 ? 2'd1 : 2'd0;
    wire [4:0] a_gc2  = (as_half2 ? 5'd12 : 5'd0) + acol2;
    assign     gsrc2  = uh2 ? u_src2 : a_src2;
    assign     gcol2  = uh2 ? u_gc2 : a_gc2;
    wire [8:0] c_g2   = uh2 ? {1'b0, u_g2} : {as_chap2, as_lib2, as_code2};   // e21 C-b: 9-bit glyph (chapter >= 256)
    wire [4:0] c_r2   = uh2 ? ugr2 : ar2;
    wire [12:0] cjk24_a2 = {c_g2, 4'd0} + {c_g2, 3'd0} + c_r2;     // g * 24 + row
    wire [6:0] a_c2   = (uh2 ? uq2[6:0] : as_chr2[6:0]) - 7'h20;
    wire [11:0] asc24_a2 = {a_c2, 4'd0} + {a_c2, 3'd0} + c_r2;    // (ch - 20) * 24 + row
    wire [10:0] ban32_a2 = {u_bm2[5:0], ugr2};
    wire [47:0] cjk24_q;
    wire [23:0] asc24_q;
    wire [63:0] ban32_q;
    osd_font_rom u_font (.clk(clk), .en(load3), .addr({gl2, fr2}), .data(font_q));
    osd_cjk24_rom u_cjk24 (.clk(clk), .en(load3), .addr(cjk24_a2), .data(cjk24_q));
    osd_asc24_rom u_asc24 (.clk(clk), .en(load3), .addr(asc24_a2), .data(asc24_q));
    osd_ban32_rom u_ban32 (.clk(clk), .en(load3), .addr(ban32_a2), .data(ban32_q));
    wire [7:0] glyph_q = font_q;
    // stage 3: 2-bit coverage of column gc3 (leftmost pixel in the top bits)
    wire [47:0] c_sh  = cjk24_q << {gc3, 1'b0};
    wire [23:0] a_sh  = asc24_q << {gc3, 1'b0};
    wire [63:0] b_sh  = ban32_q << {gc3, 1'b0};
    wire [1:0]  g_a3  = (gs3 == 2'd2) ? c_sh[47:46] : (gs3 == 2'd1) ? a_sh[23:22] : (gs3 == 2'd3) ? b_sh[63:62] : 2'd0;

    // ---- stage 3: compose
    wire [9:0] x3m56 = x3 - 10'd56;
    wire [9:0] x3m16 = x3 - 10'd16;
    wire       in_plot_x = x3 >= 10'd56 && x3 < 10'd568;
    wire       bar_col   = x3m56[2:0] < 3'd6;
    wire [7:0] lcode = lvq3[15:8], hcode = lvq3[7:0];
    wire [7:0] lc = (lcode > 8'd120) ? 8'd120 : lcode;
    wire [7:0] hc = (hcode > 8'd120) ? 8'd120 : hcode;
    wire [7:0] rc = (rfq3  > 8'd120) ? 8'd120 : rfq3;
    wire [8:0] lh = {8'd120 - lc, 1'b0};             // height in px
    wire [8:0] hh = {8'd120 - hc, 1'b0};
    wire [8:0] rh = {8'd120 - rc, 1'b0};
    wire       in_bar  = fl3[0] && in_plot_x && bar_col && y3 < 9'd360 && y3 >= 9'd360 - lh;
    wire [8:0] bar_dy  = y3 - (9'd360 - lh);                  // S4: offset below the bar top
    wire [23:0] bar_rgb = !fl3[7] ? 24'h00E0A0 : (bar_dy < 9'd2) ? 24'h6BFFD8 :
                          (bar_dy < {1'b0, lh[8:1]}) ? 24'h00E0A0 : 24'h009B78;
    // peak-hold marker: the two rows just above the held height (never covers the bar)
    wire       on_hold = fl3[0] && in_plot_x && bar_col && hh != 9'd0 &&
                         (y3 == 9'd359 - hh || y3 == 9'd358 - hh);
    wire       hl3     = fl3[7] && xf3[5];                   // S4: reference highlight frame (fl3[7] = ui3)
    wire       on_ref  = fl3[2] && in_plot_x && rh != 9'd0 &&
                         (y3 == 9'd360 - rh || y3 == 9'd359 - rh || (hl3 && y3 == 9'd358 - rh));
    wire       grid    = in_plot_x && (y3 == 9'd120 || y3 == 9'd160 || y3 == 9'd200 || y3 == 9'd240 ||
                                       y3 == 9'd280 || y3 == 9'd320 || y3 == 9'd360);
    wire       plot_bg = x3 >= 10'd52 && x3 < 10'd572 && y3 >= 9'd114 && y3 < 9'd366;
    wire       ui3     = fl3[7];
    // energy band: UI mode layout L2 (box 386-424, base 420, h - (h >> 2), invalid 416-420),
    // maintenance frames as S1 (box 396-444, base 440, 40 px, invalid 436-440)
    wire       en_bg   = x3 >= 10'd52 && x3 < 10'd572 && (ui3 ? (y3 >= 9'd386 && y3 < 9'd424) : (y3 >= 9'd396 && y3 < 9'd444));
    wire       en_tag  = enq3[11] && enq3[10:7] == et3;
    wire [5:0] eh      = enq3[5:0];
    wire [5:0] eh30    = eh - {2'b00, eh[5:2]};
    wire [8:0] e_base  = ui3 ? 9'd420 : 9'd440;
    wire [8:0] en_top  = e_base - {3'd0, ui3 ? eh30 : eh};
    wire [8:0] en_dy   = 9'd419 - y3;                        // S4: lines above the UI base
    wire       on_en   = fl3[3] && in_plot_x && en_tag && enq3[6] && y3 < e_base && y3 >= en_top &&
                         !(ui3 && (x3m56[0] || en_dy[1:0] == 2'd3));
    wire [23:0] en_rgb = !ui3 ? (enq3[12] ? 24'hB0B0E0 : 24'hE0E040) : enq3[12] ? 24'hB0B0E0 :
                         (y3 == en_top) ? 24'hFFE08A : 24'hC9A050;
    wire       en_adj  = enq3[12];
    wire       on_eiv  = fl3[3] && in_plot_x && en_tag && !enq3[6] && y3 >= e_base - 9'd4 && y3 < e_base;
    // D-S3-2: a 2x row shown (not blink-hidden) masks the data layers in its box
    wire       dl_ok   = !(uh3 && uat3[3] && !uat3[2]);
    wire       txt_bg  = !ui3 && x3 >= 10'd12 && x3 < 10'd404 && y3 >= 9'd6 && y3 < 9'd42;
    wire       row0    = !ui3 && y3 >= 9'd8 && y3 < 9'd24 && x3 >= 10'd16 && x3 < 10'd272;
    wire       row1    = !ui3 && fl3[4] && y3 >= 9'd24 && y3 < 9'd40 && x3 >= 10'd16 && x3 < 10'd400;
    wire       glyph   = (row0 || row1) && glyph_q[3'd7 - x3m16[2:0]];
    wire [23:0] dim    = {2'b00, d3[23:18], 2'b00, d3[15:10], 2'b00, d3[7:2]};
    // e21 P1: data-area dim (DATA_DIM), report panel 12.5 %
    function [7:0] ddim; input [7:0] v; begin
        ddim = (DATA_DIM == 2) ? (v >> 1) + (v >> 3) : (DATA_DIM == 1) ? (v >> 1) : (v >> 2);
    end endfunction
    wire [23:0] ddat   = {ddim(d3[23:16]), ddim(d3[15:8]), ddim(d3[7:0])};
    wire [23:0] dpan   = {3'b000, d3[23:19], 3'b000, d3[15:11], 3'b000, d3[7:3]};
    wire        rp_in  = rpn3 && ui3 && x3 >= 10'd36 && x3 < 10'd604 && y3 >= 9'd112 && y3 < 9'd368;
    wire        rp_edg = rp_in && (x3 < 10'd38 || x3 >= 10'd602 || y3 < 9'd114 || y3 >= 9'd366);
    // V4 UI mode: page layers (without a UI: bars, reference, energy, peak hold as in V3)
    wire [5:0] lay     = ui3 ? u_flay : 6'b100111;
    wire       plot_on = lay[0] || lay[1] || lay[3] || lay[4] || lay[5];
    // e21 P1: bar halo: the column right of a bar (x3m56[2:0] == 6) and the 2 rows above its top, dimmed to 25 %
    wire        halo   = DATA_DIM != 0 && fl3[0] && lay[0] && in_plot_x && lh != 9'd0 && y3 < 9'd360 &&
                         ((x3m56[2:0] == 3'd6 && y3 >= 9'd360 - lh) ||
                          (bar_col && y3 < 9'd360 - lh && y3 + 9'd2 >= 9'd360 - lh));
    wire       x_mid   = x3m56[2:0] == 3'd2 || x3m56[2:0] == 3'd3;
    reg        tick_bar;                   // this bar is one of the page's tick bars
    integer    tq;
    always @* begin
        tick_bar = 1'b0;
        for (tq = 0; tq < 8; tq = tq + 1)
            if (tq < u_fn && u_ftk[tq] == x3m56[8:3]) tick_bar = 1'b1;
    end
    wire       on_tick = ui3 && lay[3] && in_plot_x && x_mid && tick_bar && y3 >= 9'd362 && y3 < 9'd366;
    wire       on_mark = ui3 && lay[4] && in_plot_x && x_mid && x3m56[8:3] == u_fmark &&
                         y3 >= 9'd120 && y3 < 9'd360 && !y3[2];
    wire       t_ui    = uh3 && !uat3[2];                  // T2 text layers (their pixels take g_a3)
    wire [23:0] ui_rgb = uat3[4] ? 24'h909090 : (uat3[1:0] == 2'd0) ? 24'hFFFFFF : (uat3[1:0] == 2'd1) ? 24'h00E0A0 :
                         (uat3[1:0] == 2'd2) ? 24'hFF9000 : 24'hFFD040;
    wire       as_box  = ui3 && x3 >= 10'd400 && x3 < 10'd632 && y3 >= 9'd9 && y3 < 9'd37;   // T2 (D-S3-3)
    wire       t_as    = as3;
    wire       on_card = cd3 && ui3;
    wire       on_icard = ic3 && ui3;                 // e24
    wire [23:0] as_rgb = !alk3 ? 24'hFFFFFF : fl3[5] ? 24'h5CE08A : 24'hFF5A5A;
    // S4: media line, scale, mask
    wire       t_am    = xf3[7] && !uh3;
    wire       am_box  = ui3 && xf3[6] && x3 >= 10'd460 && x3 < 10'd632 && y3 >= 9'd48 && y3 < 9'd76;
    wire       sc_on   = ui3 && lay[0] && fl3[0] &&
                         ((y3 >= 9'd366 && y3 < 9'd368 && fs_tick(xf3[4], x3)) || (xf3[0] && glyph_q[3'd7 - x3[2:0]]));
    wire       t_pl    = pl3 && !uh3;
    wire       pl_box  = ui3 && xf3[6] && x3 >= 10'd12 && x3 < 10'd308 && y3 >= 9'd426 && y3 < 9'd454;
    reg  [23:0] rod_rgb;                   // S7 bronze rod, top to bottom
    always @* case (mr3)
        3'd0: rod_rgb = 24'h4A3018;
        3'd1: rod_rgb = 24'h7A5228;
        3'd2: rod_rgb = 24'hB08040;
        3'd3: rod_rgb = 24'hE0B868;
        3'd4: rod_rgb = 24'hF4D490;
        3'd5: rod_rgb = 24'hC89850;
        3'd6: rod_rgb = 24'h8C6430;
        3'd7: rod_rgb = 24'h5A3C1C;
    endcase
    // d19: cover gradient (d >> 3, near 2C3C46 .. far 0E151A), Y2 pipe colours by column and shade, rod ends
    reg  [23:0] cg_rgb, pp_rgb, cap_rgb;
    always @* case (cz3[4:0])
        5'd0: cg_rgb = 24'h2C3C46;
        5'd1: cg_rgb = 24'h2B3B45;
        5'd2: cg_rgb = 24'h2A3943;
        5'd3: cg_rgb = 24'h293842;
        5'd4: cg_rgb = 24'h283740;
        5'd5: cg_rgb = 24'h27363F;
        5'd6: cg_rgb = 24'h26343D;
        5'd7: cg_rgb = 24'h25333C;
        5'd8: cg_rgb = 24'h24323B;
        5'd9: cg_rgb = 24'h233139;
        5'd10: cg_rgb = 24'h222F38;
        5'd11: cg_rgb = 24'h212E36;
        5'd12: cg_rgb = 24'h202D35;
        5'd13: cg_rgb = 24'h1F2C34;
        5'd14: cg_rgb = 24'h1E2A32;
        5'd15: cg_rgb = 24'h1D2931;
        5'd16: cg_rgb = 24'h1D282F;
        5'd17: cg_rgb = 24'h1C272E;
        5'd18: cg_rgb = 24'h1B252C;
        5'd19: cg_rgb = 24'h1A242B;
        5'd20: cg_rgb = 24'h19232A;
        5'd21: cg_rgb = 24'h182228;
        5'd22: cg_rgb = 24'h172027;
        5'd23: cg_rgb = 24'h161F25;
        5'd24: cg_rgb = 24'h151E24;
        5'd25: cg_rgb = 24'h141D23;
        5'd26: cg_rgb = 24'h131B21;
        5'd27: cg_rgb = 24'h121A20;
        5'd28: cg_rgb = 24'h11191E;
        5'd29: cg_rgb = 24'h10181D;
        5'd30: cg_rgb = 24'h0F161B;
        5'd31: cg_rgb = 24'h0E151A;
    endcase
    always @* case ({cz3[6:5], mr3})
        {2'd0, 3'd0}: pp_rgb = 24'h4C3A20;
        {2'd0, 3'd1}: pp_rgb = 24'h7A5E34;
        {2'd0, 3'd2}: pp_rgb = 24'hA8844C;
        {2'd0, 3'd3}: pp_rgb = 24'hBC9658;
        {2'd0, 3'd4}: pp_rgb = 24'hA07C46;
        {2'd0, 3'd5}: pp_rgb = 24'h86683A;
        {2'd0, 3'd6}: pp_rgb = 24'h66502C;
        {2'd0, 3'd7}: pp_rgb = 24'h44341C;
        {2'd1, 3'd0}: pp_rgb = 24'h392B18;
        {2'd1, 3'd1}: pp_rgb = 24'h5B4627;
        {2'd1, 3'd2}: pp_rgb = 24'h7E6339;
        {2'd1, 3'd3}: pp_rgb = 24'h8D7042;
        {2'd1, 3'd4}: pp_rgb = 24'h785D34;
        {2'd1, 3'd5}: pp_rgb = 24'h644E2B;
        {2'd1, 3'd6}: pp_rgb = 24'h4C3C21;
        {2'd1, 3'd7}: pp_rgb = 24'h332715;
        {2'd2, 3'd0}: pp_rgb = 24'h1E170C;
        {2'd2, 3'd1}: pp_rgb = 24'h302514;
        {2'd2, 3'd2}: pp_rgb = 24'h43341E;
        {2'd2, 3'd3}: pp_rgb = 24'h4B3C23;
        {2'd2, 3'd4}: pp_rgb = 24'h40311C;
        {2'd2, 3'd5}: pp_rgb = 24'h352917;
        {2'd2, 3'd6}: pp_rgb = 24'h282011;
        {2'd2, 3'd7}: pp_rgb = 24'h1B140B;
        default: pp_rgb = 24'h000000;
    endcase
    always @* case (mr3)
        3'd0: cap_rgb = 24'h2A1A10;
        3'd1: cap_rgb = 24'h4A2E1C;
        3'd2: cap_rgb = 24'h6A4428;
        3'd3: cap_rgb = 24'h7E5634;
        3'd4: cap_rgb = 24'h6A4428;
        3'd5: cap_rgb = 24'h553620;
        3'd6: cap_rgb = 24'h3C2616;
        3'd7: cap_rgb = 24'h24160C;
    endcase
    wire [23:0] mk_rgb = xf3[2] ? (cz3[7] ? cap_rgb : rod_rgb) : xf3[1] ? pp_rgb : cg_rgb;
    // d19: shadow next to a visible curtain edge on the final output
    function [7:0] shd8; input [7:0] v; input [2:0] r; begin
        case (r)
        3'd0: shd8 = v - (v >> 1);
        3'd1: shd8 = v - (v >> 2) - (v >> 3);
        3'd2: shd8 = v - (v >> 2);
        3'd3: shd8 = v - (v >> 3);
        3'd4: shd8 = v - (v >> 4);
        3'd5: shd8 = v - (v >> 5);
        default: shd8 = v;
        endcase
    end endfunction
    wire [23:0] m_pre;
    assign m_data = {shd8(m_pre[23:16], cz3[10:8]), shd8(m_pre[15:8], cz3[10:8]), shd8(m_pre[7:0], cz3[10:8])};

    // T2: text layers blended over the composite below them
    function [7:0] mix;
        input [7:0] f, b;
        input [1:0] a;
        reg   [8:0]  s;
        reg   [7:0]  x;
        reg   [11:0] t;
        begin
            s = {1'b0, f} + {1'b0, b};
            x = a[1] ? f : b;
            t = {1'b0, s, 2'b00} + {3'b000, s} + {2'b00, x, 2'b00} + {3'b000, x, 1'b0};   // 5 (f + b) + 6 x
            mix = (a == 2'd3) ? f : (a == 2'd0) ? b : t[11:4];
        end
    endfunction
    wire        t_on  = (t_ui || t_as || t_am || t_pl) && !cc3;
    wire [1:0]  t_a   = t_on ? g_a3 : 2'd0;
    // e21 P1: chapter card colours; program line: current segment ivory or its five-element colour, others dimmed
    reg  [23:0] wx_rgb;
    always @* case (sgc3)
        3'd1: wx_rgb = 24'hE8C547;
        3'd2: wx_rgb = 24'hF0F0F0;
        3'd3: wx_rgb = 24'h4FC08D;
        3'd4: wx_rgb = 24'hE0604A;
        3'd5: wx_rgb = 24'h7FA7D9;
        default: wx_rgb = 24'hF2E8D0;
    endcase
    wire [23:0] pl_rgb = !sgo3 ? 24'h5A5446 : wx_rgb;
    wire [23:0] cc_rgb = (ccl3 == 2'd0) ? 24'hE0B868 : (ccl3 == 2'd1) ? 24'hF2E8D0 : 24'h909090;
    wire        t_cc   = cc3;
    wire [23:0] t_rgb = t_ui ? ui_rgb : t_as ? as_rgb : t_am ? 24'h00E0A0 : pl_rgb;
    wire [23:0] base_rgb;
    wire [1:0]  cc_a  = t_cc ? g_a3 : 2'd0;
    assign m_pre  = (xf3[3] && cc_a != 2'd0) ? {mix(cc_rgb[23:16], mk_rgb[23:16], cc_a), mix(cc_rgb[15:8], mk_rgb[15:8], cc_a),
                                               mix(cc_rgb[7:0], mk_rgb[7:0], cc_a)} :
                    xf3[3] ? mk_rgb :
                    (t_a != 2'd0) ? {mix(t_rgb[23:16], base_rgb[23:16], t_a), mix(t_rgb[15:8], base_rgb[15:8], t_a),
                                     mix(t_rgb[7:0], base_rgb[7:0], t_a)} : base_rgb;
    assign base_rgb = glyph   ? 24'hFFFFFF :
                    (on_card || on_icard) ? 24'h00E0A0 :
                    sc_on   ? 24'h99ABBC :
                    rp_edg  ? 24'hB08040 :
                    !dl_ok  ? dim :
                    (on_hold && lay[5]) ? 24'hFFFFFF :
                    (on_ref && lay[1])  ? (hl3 ? 24'hFFD080 : 24'hFF9000) :
                    on_mark ? 24'hFF9000 :
                    (in_bar && lay[0])  ? bar_rgb :
                    on_tick ? 24'hC9A45C :
                    (on_en && lay[2])   ? en_rgb :
                    (on_eiv && lay[2])  ? 24'h707070 :
                    halo    ? dim :
                    (grid && plot_bg && plot_on) ? (ui3 ? 24'h263445 : 24'h404040) :
                    (txt_bg || uh3 || as_box || am_box || pl_box) ? dim :
                    rp_in   ? dpan :
                    ((plot_bg && plot_on) || (en_bg && lay[2])) ? (ui3 ? ddat : dim) : d3;
endmodule
