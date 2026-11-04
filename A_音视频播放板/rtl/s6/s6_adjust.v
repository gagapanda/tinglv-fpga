`timescale 1ns/1ps

// 任务09-S6 (S6-A) adjustment mode of board A (video_clk). 下一阶段方案-20261027 修订 2 §3.1.
//   SW4 (C5): 2-FF sync + stable-count debounce (as SW3). adj = 1 (up) = adjustment mode.
//   blk = adj or lock: KEY2 does not change the picture, KEY3 / KEY4 do not drive the LED / 7-segment
//   diagnostics (the 7-segment block is re-synchronised in mem_clk by the top). lock is set by every SW4
//   change and cleared once KEY2..KEY4 are all released, so a key held across the switch does nothing.
//   In adjustment mode (adj and not lock), on key presses (debounced levels of the top, rising edges):
//     KEY2: item 0 volume -> 1 screen brightness -> 2 base brightness -> 3 carousel interval (S7) -> 0
//     KEY3 (-): level index + 1 (quieter / darker), KEY4 (+): index - 1; clamped; both at once: nothing.
//     Item 3 (任务10-S7, 实施契约-修订2 §5): ivl 0..4 = 2 / 3 / 5 / 8 / 12 s, KEY4 (+) longer, KEY3 (-) shorter.
//   Indices: vol 0..10 = +15..-15 dB synthesiser / +6..-24 dB clips (e22; default 1 = +12 / +3 dB), scr 0..5 = 100..25 % (default 0), base 0..3 =
//   100..25 % (default 0), ivl default 2 = 5 s. Not stored: every reset returns to the defaults.
module s6_adjust #(
    parameter integer DEBOUNCE_CYCLES = 500000,      // 20 ms at 25 MHz
    parameter [3:0]   VOL_DEF = 4'd1                 // e22: +12 dB synthesiser / +3 dB clips (s6_tables.vh VOL_DEF)
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       sw4_raw,
    input  wire [2:0] key_down,                      // {KEY4, KEY3, KEY2} debounced levels, 1 = pressed
    output reg        adj,
    output wire       blk,
    output wire       key2_play,                     // KEY2 press for playback_control (S4 key2_press when !blk)
    output wire       key3_led,                      // KEY3 / KEY4 levels for the LED diagnostics
    output wire       key4_led,
    output reg  [1:0] item,
    output reg  [3:0] vol,
    output reg  [2:0] scr,
    output reg  [1:0] base,
    output reg  [2:0] ivl
);
    localparam integer DB_BITS = (DEBOUNCE_CYCLES <= 2) ? 1 : $clog2(DEBOUNCE_CYCLES);
    reg sw_s1, sw_s2, adj_d, lock;
    reg [DB_BITS-1:0] db_cnt;
    reg [2:0] key_d;
    wire [2:0] press = key_down & ~key_d;
    assign blk = adj | lock | (adj != adj_d);         // covers the clock before lock is set
    assign key2_play = press[0] && !blk;
    assign key3_led  = key_down[1] && !blk;
    assign key4_led  = key_down[2] && !blk;
    wire act = adj && !lock && adj == adj_d;       // adjustment events
    wire dn = act && press[1] && !press[2];          // KEY3: index + 1
    wire up = act && press[2] && !press[1];          // KEY4: index - 1
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sw_s1 <= 1'b0; sw_s2 <= 1'b0; db_cnt <= {DB_BITS{1'b0}}; adj <= 1'b0; adj_d <= 1'b0; lock <= 1'b0;
            key_d <= 3'b000; item <= 2'd0; vol <= VOL_DEF; scr <= 3'd0; base <= 2'd0;
            ivl <= 3'd2;
        end else begin
            sw_s1 <= sw4_raw;
            sw_s2 <= sw_s1;
            if (sw_s2 == adj)
                db_cnt <= {DB_BITS{1'b0}};
            else if (db_cnt == DEBOUNCE_CYCLES - 1) begin
                db_cnt <= {DB_BITS{1'b0}};
                adj    <= sw_s2;
            end else
                db_cnt <= db_cnt + 1'b1;
            adj_d <= adj;
            key_d <= key_down;
            if (adj != adj_d)
                lock <= 1'b1;
            else if (key_down == 3'b000)
                lock <= 1'b0;
            if (act && press[0])
                item <= item + 1'b1;
            if (item == 2'd0) begin
                if (dn && vol != 4'd10) vol <= vol + 1'b1;
                if (up && vol != 4'd0)  vol <= vol - 1'b1;
            end else if (item == 2'd1) begin
                if (dn && scr != 3'd5) scr <= scr + 1'b1;
                if (up && scr != 3'd0) scr <= scr - 1'b1;
            end else if (item == 2'd2) begin
                if (dn && base != 2'd3) base <= base + 1'b1;
                if (up && base != 2'd0) base <= base - 1'b1;
            end else begin
                if (up && ivl != 3'd4) ivl <= ivl + 1'b1;
                if (dn && ivl != 3'd0) ivl <= ivl - 1'b1;
            end
        end
    end
endmodule
