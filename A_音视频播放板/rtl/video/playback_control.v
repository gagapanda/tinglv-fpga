`timescale 1ns/1ps

// Four-image playback control, video_clk (25 MHz) domain only.
// Course sources: lecture 3 dual_key_long_hold_guard.v (2-FF sync + stable-count
// debounce, used here for SW1/SW2) and lecture 8 media_player_control.v (next/auto
// request, index committed on frame_start). Differences from lecture 8: single clock
// domain (no index/toggle CDC), all four banks required, timer runs on video_clk and
// restarts from the actual commit, forced bar cancels a pending request and pauses.
//
// 任务08-S1 (link V4): goto_req / goto_index request a given picture (SCENE); it is committed
// on frame_start like a NEXT (commit_goto marks that commit), has priority over a NEXT / KEY2 /
// timer request and is dropped like them when playing ends. auto_hold (board B owns the
// screen: UI page shown or a scene in progress) stops the automatic rotation timer.
//
// 任务08-S4 (link V5): with a media page shown (divert = 1) a KEY2 press or the automatic timer does not
// request a picture here but gives one loc_req pulse to scene_ctl5 (scan transition, goto); the automatic
// mode is then auto_ovr (the page's AUTO flag) instead of SW1 (auto_mode reports the mode in effect).
// goto_cancel drops a goto not committed yet (scene_ctl5 watchdog: no asynchronous picture change).
// commit_now = commit on this clock. With divert = 0, auto_ovr unused and goto_cancel = 0 the behaviour is
// that of S3 clock for clock.
//
// 任务10-S7 (实施契约-修订2 §5): ivl selects the automatic period AUTO_PERIOD_CYCLES x {2, 3, 5, 8, 12} / 5
// (2 / 3 / 5 / 8 / 12 s; ivl = 2 = AUTO_PERIOD_CYCLES); seq_hold (s7_program: the current program element ends
// within 0.5 s) delays a due change until the element end. The timer runs from the end of a scene (auto_hold)
// as before. With ivl = 2 and seq_hold = 0 the behaviour is that of S6 clock for clock.
//
// active_index changes only on the clock edge where frame_start (= img_frame_start
// from video_frame_source) is high; media_frame_reader samples active_index one
// cycle later, so every image frame is read from exactly one bank.
module playback_control #(
    // 5 s at 25 MHz video_clk
    parameter integer AUTO_PERIOD_CYCLES = 125000000,
    // 20 ms at 25 MHz
    parameter integer SW_DEBOUNCE_CYCLES = 500000
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       sw_auto_raw,      // SW1 (C8): 1 = up = auto, 0 = down = manual
    input  wire       sw_bar_raw,       // SW2 (C7): 1 = up = forced colour bar
    input  wire       next_press,       // debounced KEY2 press, one pulse per press
    input  wire       images_ready,     // all four banks loaded (synchronised)
    input  wire       bar_hold,         // other reasons to show the bar (reader error)
    input  wire       frame_start,      // img_frame_start: next frame is an image frame
    input  wire       goto_req,         // V4 SCENE: show goto_index (one pulse)
    input  wire [1:0] goto_index,
    input  wire       goto_s5,          // e21: with goto_req: picture slot 5 (goto_index = its row-table picture)
    input  wire       auto_hold,        // V4: no automatic rotation
    input  wire       divert,           // S4: media page shown: local requests -> loc_req
    input  wire       auto_ovr,         // S4: automatic mode of the media page (used when divert)
    input  wire       goto_cancel,      // S4: drop a goto not committed yet
    input  wire [2:0] ivl,              // S7: automatic period level 0..4 (2 / 3 / 5 / 8 / 12 s), 5..7 = 12 s
    input  wire       seq_hold,         // S7: wait for the program element end
    output reg        loc_req,          // S4: one clock, local change request of a media page
    output wire       commit_now,       // S4: commit on this clock
    output reg  [1:0] active_index,
    output reg        active_s5,        // e21: slot 5 is shown
    output reg        loc_timer,        // e21: with loc_req: the automatic timer (not KEY2)
    output wire       auto_mode,        // mode in effect (SW1, or the media page's AUTO flag)
    output reg        bar_mode,
    output reg        request_pending,
    output reg        commit_pulse,
    output reg        commit_goto       // with commit_pulse: the commit was a goto
);
    localparam integer DB_BITS = (SW_DEBOUNCE_CYCLES <= 2) ? 1 : $clog2(SW_DEBOUNCE_CYCLES);
    localparam integer P0 = AUTO_PERIOD_CYCLES / 5 * 2 + AUTO_PERIOD_CYCLES % 5 * 2 / 5;
    localparam integer P1 = AUTO_PERIOD_CYCLES / 5 * 3 + AUTO_PERIOD_CYCLES % 5 * 3 / 5;
    localparam integer P3 = AUTO_PERIOD_CYCLES / 5 * 8 + AUTO_PERIOD_CYCLES % 5 * 8 / 5;
    localparam integer P4 = AUTO_PERIOD_CYCLES / 5 * 12 + AUTO_PERIOD_CYCLES % 5 * 12 / 5;
    localparam integer TM_BITS = (P4 <= 2) ? 1 : $clog2(P4);

    reg [1:0] sw_s1;
    reg [1:0] sw_s2;
    reg [DB_BITS-1:0] auto_db_cnt;
    reg [DB_BITS-1:0] bar_db_cnt;
    reg [TM_BITS-1:0] auto_cnt;
    reg               sw_auto;          // debounced SW1
    assign auto_mode = divert ? auto_ovr : sw_auto;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sw_s1 <= 2'b00;
            sw_s2 <= 2'b00;
        end else begin
            sw_s1 <= {sw_bar_raw, sw_auto_raw};
            sw_s2 <= sw_s1;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            auto_db_cnt <= {DB_BITS{1'b0}};
            bar_db_cnt <= {DB_BITS{1'b0}};
            sw_auto <= 1'b0;
            bar_mode <= 1'b0;
        end else begin
            if (sw_s2[0] == sw_auto)
                auto_db_cnt <= {DB_BITS{1'b0}};
            else if (auto_db_cnt == SW_DEBOUNCE_CYCLES - 1) begin
                auto_db_cnt <= {DB_BITS{1'b0}};
                sw_auto <= sw_s2[0];
            end else
                auto_db_cnt <= auto_db_cnt + 1'b1;

            if (sw_s2[1] == bar_mode)
                bar_db_cnt <= {DB_BITS{1'b0}};
            else if (bar_db_cnt == SW_DEBOUNCE_CYCLES - 1) begin
                bar_db_cnt <= {DB_BITS{1'b0}};
                bar_mode <= sw_s2[1];
            end else
                bar_db_cnt <= bar_db_cnt + 1'b1;
        end
    end

    wire playing   = images_ready && !bar_mode && !bar_hold;
    wire commit    = frame_start && request_pending;
    assign commit_now = commit;
    wire [TM_BITS-1:0] per_m1 = (ivl == 3'd0) ? P0 - 1 : (ivl == 3'd1) ? P1 - 1 :
                                (ivl == 3'd2) ? AUTO_PERIOD_CYCLES - 1 : (ivl == 3'd3) ? P3 - 1 : P4 - 1;
    wire tm_end    = auto_cnt >= per_m1;
    wire timer_due = auto_mode && playing && !request_pending && !auto_hold && tm_end && !seq_hold;

    reg       goto_pend;
    reg [1:0] goto_idx;
    reg       goto_s5p;             // e21:

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            active_index <= 2'd0;
            active_s5 <= 1'b0; goto_s5p <= 1'b0; loc_timer <= 1'b0;
            request_pending <= 1'b0;
            commit_pulse <= 1'b0;
            commit_goto <= 1'b0;
            goto_pend <= 1'b0;
            goto_idx <= 2'd0;
            auto_cnt <= {TM_BITS{1'b0}};
            loc_req <= 1'b0;
        end else begin
            commit_pulse <= 1'b0;
            commit_goto <= 1'b0;
            loc_req <= 1'b0;

            // A frame_start already issued means the next frame is an image frame,
            // so a pending request is committed even if the bar was requested meanwhile.
            // A goto arriving on the commit edge waits for the next frame_start.
            if (commit) begin
                active_index <= goto_pend ? goto_idx : active_index + 1'b1;   // e21: slot 5 too (its row-table picture)
                active_s5 <= goto_pend && goto_s5p;
                request_pending <= goto_req && playing;
                goto_pend <= goto_req && playing;
                if (goto_req) begin goto_idx <= goto_index; goto_s5p <= goto_s5; end
                commit_pulse <= 1'b1;
                commit_goto <= goto_pend;
            end else if (!playing || goto_cancel) begin
                request_pending <= 1'b0;
                goto_pend <= 1'b0;
            end else if (goto_req) begin
                request_pending <= 1'b1;
                goto_pend <= 1'b1;
                goto_idx <= goto_index;
                goto_s5p <= goto_s5;
            end else if ((next_press || timer_due) && divert) begin
                loc_req <= 1'b1;
                loc_timer <= !next_press;
            end
            else if (next_press || timer_due)
                request_pending <= 1'b1;

            if (commit || !auto_mode || !playing || auto_hold || loc_req)
                auto_cnt <= {TM_BITS{1'b0}};
            else if (!request_pending && !tm_end)
                auto_cnt <= auto_cnt + 1'b1;
        end
    end
endmodule
