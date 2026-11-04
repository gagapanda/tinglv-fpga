`timescale 1ns/1ps

// 任务10-S7 board-program sequencer of board A (video_clk; 实施契约-修订2 §5). Replaces the S6 picture tones
// (500 / 750 / 1000 / 1500 Hz) of sonar_source_ctl's LOCAL state. Tables: s7_prog_tab.vh (gen_s7.py from
// s7_copy.PROGRAMS). A program item is a list of elements (rest / single / dual tone, 0.45 / 0.5 / 0.8 s or
// sustained); element times count 48 kHz samples (tick) from the element's load.
//   run   = sonar_source_ctl is LOCAL. While run = 0 nothing advances and no element is offered (pend = 0);
//           the next run starts with a visit (start).
//   start = a new visit of the current board (entering LOCAL, RELEASE_LOCAL); a picture change while run is
//           a new visit too. A visit plays item ptr[board] and advances ptr[board] (per-board rotation pointer).
//   item end: auto = 1 (automatic mode in effect) -> the same item again; auto = 0 (manual) -> the next item,
//           and ptr[board] follows it (the next visit continues the rotation).
//   pend  = the loaded element is offered to sonar_source_ctl until ack (one issue per element); a new visit or
//           the element end drops an element not issued yet (never issued late, after its time).
//   hold  = carousel wait rule: the element ends within 0.5 s (and not on this clock); playback_control does
//           not start an automatic change while hold = 1, so a change waits for the element end (<= 0.5 s)
//           or, for longer remaining times and sustained elements, is a forced cut (the transition ramps the
//           sound through the gate, about 16 ms).
//   prog  = program line row of the current item (A media page text, s7_pline_rom).
// 任务11-S8 S8-R (实施契约-修订2 §4 / §5): S8_R = 1 adds the recording clips to board 3 (index 2, 同律四声):
// items 1..4 = clip 0..3, each enabled by clip_ok (a clip missing or rejected at boot is skipped by the rotation
// pointer and by the manual "next item"; item 0, the four synth models, is always there). A clip item is one
// element: request single / sine / s8_clip_hz(n) with el_clip = 1, el_cn = n; its end is clip_done of clip_play
// and the carousel wait rule uses clip_near (<= 0.5 s left). Both count only after this element was issued and
// its clip has started (clip_start after the ack), so the end of an earlier clip still fading cannot end it.
// Program line of clip n: row 3 + n (rows 3..6, reserved by S7). S8_R = 0: the S7 sequencer.
// e24b (工具/edit_e24b_prog.py): no pure-tone item on board 3 any more. Item 0 is enabled only while no clip is
// (en = {clip_ok, clip_ok == 0}), so the rotation goes clip 3 -> the first enabled clip directly; item 0 is then a
// sustained silence (rest, no duration: no end, no hold) on program row 2, which ends as soon as a clip becomes
// enabled and always moves on to the next enabled item (automatic mode too).
module s7_program #(
    parameter integer D45 = 21600,                  // samples (48 kHz): 0.45 s
    parameter integer D50 = 24000,                  // 0.5 s (rest, and the carousel wait limit)
    parameter integer D80 = 38400,                  // 0.8 s
    parameter integer S8_R = 0
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick,                        // 48 kHz sample tick
    input  wire        run,
    input  wire        start,
    input  wire [1:0]  board,                       // committed picture
    input  wire        auto,
    input  wire        ack,
    output reg         pend,
    output reg  [1:0]  el_mode,                     // synth mode: 0 silence (rest), 1 single, 2 dual
    output reg  [1:0]  el_model,
    output reg  [10:0] el_fa,
    output reg  [10:0] el_fb,
    output wire        hold,
    output reg  [3:0]  prog,
    output reg  [2:0]  seg,                        // e21: position in its item of the element executing now (acked)
    // S8-R
    input  wire [3:0]  clip_ok,
    input  wire        clip_start,                  // sonar_synth: a clip request applied (k = 0)
    input  wire        clip_done,                   // clip_play: the active clip ended
    input  wire        clip_near,                   // clip_play: <= 0.5 s left
    output reg         el_clip,
    output reg  [1:0]  el_cn
);
`include "s7_prog_tab.vh"
    // e21: 3-bit durations (s7_prog_tab.vh by gen_e21_prog.py): 4 1.2 s, 5 0.3 s, 6 5.0 s, 7 1.0 s (from D50)
    localparam [2:0] DU_45 = 3'd0, DU_50 = 3'd1, DU_80 = 3'd2, DU_INF = 3'd3, DU_120 = 3'd4, DU_30 = 3'd5,
                     DU_500 = 3'd6, DU_100 = 3'd7;
    localparam integer D120 = D50 * 12 / 5, D30 = D50 * 3 / 5, D500 = D50 * 10, D100 = D50 * 2;

    reg [2:0]  ptr [0:3];
    reg [1:0]  b_d;
    reg [1:0]  cb;                                  // board of this visit
    reg [2:0]  item;
    reg [5:0]  idx;
    reg        ld;                                  // load element idx on the next clock
    reg        eoi;
    reg [2:0]  dur;
    reg [17:0] cnt;                                 // samples since the element load (e21: 18 bits, 5 s)
    reg [2:0]  epos;                                // e21: position of the loaded element in its item
    reg        isclip;                              // the loaded element is a clip
    reg        issued;                              // ... and it has been acked
    reg        cl_run;                              // ... and its clip has started
    wire [4:0] en = {clip_ok, clip_ok == 4'd0};     // board 3 items enabled (S8_R); e24b: item 0 only without clips

    // board 3 (S8_R): the next enabled item after item i (enable mask m), cyclic over 5 items; a table of the 4
    // clip_ok bits (static after the boot load), shared by every use below. Every signal a function reads is an
    // argument: a continuous assignment is re-evaluated only when its arguments change (V-R3 r1)
    function [2:0] nx_en;
        input [4:0] m;
        input [2:0] i;
        reg [2:0] j, r;
        reg [3:0] d;
        begin
            r = 3'd0;
            for (d = 4'd5; d >= 4'd1; d = d - 4'd1) begin
                j = (i + d[2:0] >= 3'd5) ? i + d[2:0] - 3'd5 : i + d[2:0];
                if (m[j]) r = j;
            end
            nx_en = r;
        end
    endfunction
    wire [2:0] nxt0 = nx_en(en, 3'd0), nxt1 = nx_en(en, 3'd1), nxt2 = nx_en(en, 3'd2), nxt3 = nx_en(en, 3'd3),
               nxt4 = nx_en(en, 3'd4);
    wire [14:0] nts = {nxt4, nxt3, nxt2, nxt1, nxt0};
    // next item of board b after it (nt = the board-3 table nts)
    function [2:0] nx_item;
        input [1:0] b;
        input [2:0] it;
        input [14:0] nt;
        begin
            if (S8_R != 0 && b == 2'd2)
                case (it)
                    3'd0: nx_item = nt[2:0];
                    3'd1: nx_item = nt[5:3];
                    3'd2: nx_item = nt[8:6];
                    3'd3: nx_item = nt[11:9];
                    default: nx_item = nt[14:12];
                endcase
            else
                nx_item = (it + 3'd1 >= s7_nitem(b)) ? 3'd0 : it + 3'd1;
        end
    endfunction
    function [3:0] prog_of;
        input [1:0] b;
        input [2:0] it;
        prog_of = (S8_R != 0 && b == 2'd2 && it != 3'd0) ? {1'b0, it} + 4'd2 : s7_prog(b, it);
    endfunction
    function is_clip_it;
        input [1:0] b;
        input [2:0] it;
        is_clip_it = S8_R != 0 && b == 2'd2 && it != 3'd0;
    endfunction

    wire [2:0]  it_nx = nx_item(cb, item, nts);
    wire [17:0] dlen  = (dur == DU_45) ? D45[17:0] : (dur == DU_50) ? D50[17:0] : (dur == DU_80) ? D80[17:0] :
                        (dur == DU_120) ? D120[17:0] : (dur == DU_30) ? D30[17:0] : (dur == DU_500) ? D500[17:0] :
                        D100[17:0];
    wire        sil0   = S8_R != 0 && cb == 2'd2 && item == 3'd0;   // e24b: board 3 item 0 = the silence without clips
    wire        endnow = run && !ld && (isclip ? (cl_run && clip_done) : sil0 ? (clip_ok != 4'd0) :
                                       (dur != DU_INF && tick && cnt == dlen - 18'd1));
    assign hold = run && !ld && (isclip ? (cl_run && clip_near) : (dur != DU_INF && cnt + D50[17:0] >= dlen)) && !endnow;

    wire        visit = run && (start || board != b_d);
    // the rotation pointer of a board whose clip was rejected after the pointer moved to it: skip to the next
    wire [2:0]  vit0  = ptr[board];
    wire [2:0]  vit   = (S8_R != 0 && board == 2'd2 && !en[vit0]) ? nx_item(board, vit0, nts) : vit0;
    wire [2:0]  vit_nx = nx_item(board, vit, nts);
    wire [29:0] e     = s7_el(idx);                 // e21: 30 bits (3-bit duration)

    integer k;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (k = 0; k < 4; k = k + 1) ptr[k] <= 3'd0;
            b_d <= 2'd0; cb <= 2'd0; item <= 3'd0; idx <= 6'd0; ld <= 1'b0; eoi <= 1'b1; dur <= DU_50;
            cnt <= 18'd0; seg <= 3'd0; epos <= 3'd0; pend <= 1'b0; el_mode <= 2'd0; el_model <= 2'd0; el_fa <= 11'd0; el_fb <= 11'd0;
            prog <= 4'd0; isclip <= 1'b0; issued <= 1'b0; cl_run <= 1'b0; el_clip <= 1'b0; el_cn <= 2'd0;
        end else begin
            b_d <= board;
            if (ack) begin pend <= 1'b0; issued <= 1'b1; seg <= epos; end
            if (clip_start && issued && isclip) cl_run <= 1'b1;
            if (!run) begin
                pend <= 1'b0; ld <= 1'b0; dur <= DU_INF;     // idle: no element end, no hold
            end else if (visit) begin
                cb <= board; item <= vit; idx <= s7_base(board, vit); ld <= 1'b1; pend <= 1'b0; epos <= 3'd0;
                ptr[board] <= vit_nx; prog <= prog_of(board, vit);
            end else if (ld) begin
                ld <= 1'b0; cnt <= 18'd0; pend <= 1'b1; issued <= 1'b0; cl_run <= 1'b0;
                isclip <= is_clip_it(cb, item);
                el_clip <= is_clip_it(cb, item);
                el_cn <= item[1:0] - 2'd1;
                if (is_clip_it(cb, item)) begin
                    eoi <= 1'b1; dur <= DU_INF;
                    el_mode <= 2'd1; el_model <= 2'd0; el_fa <= s8_clip_hz(item[1:0] - 2'd1); el_fb <= 11'd0;
                end else if (sil0) begin                 // e24b: sustained silence (rest)
                    eoi <= 1'b1; dur <= DU_INF;
                    el_mode <= 2'd0; el_model <= 2'd0; el_fa <= 11'd0; el_fb <= 11'd0;
                end else begin
                eoi <= e[29]; dur <= e[28:26];
                el_mode <= e[25:24]; el_model <= e[23:22]; el_fa <= e[21:11]; el_fb <= e[10:0];
                end
            end else if (endnow) begin
                ld <= 1'b1; pend <= 1'b0;                // an element not issued yet is dropped
                if (!eoi) begin
                    idx <= idx + 6'd1; epos <= epos + 3'd1;
                end else if (auto && !sil0) begin
                    idx <= s7_base(cb, item); epos <= 3'd0;
                end
                else begin
                    item <= it_nx; idx <= s7_base(cb, it_nx); prog <= prog_of(cb, it_nx); epos <= 3'd0;
                    ptr[cb] <= nx_item(cb, it_nx, nts);
                end
            end else if (tick && dur != DU_INF && cnt != 18'h3FFFF)
                cnt <= cnt + 16'd1;
        end
    end
endmodule
