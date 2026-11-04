`timescale 1ns/1ps

// Board B game keys (任务08-S2, 任务08准备/01 section 4; the idea of the reference project's
// dual_key_chord_router, written new): KEY1 confirm, KEY2 +, KEY3 -, KEY4 listen (active low).
//   gate: the game takes events now. A press arms its key only when it starts with the gate
//     open; a key that is not armed gives no event at all (no short, long or repeat), and the
//     gate closing disarms every key, so presses during transitions / feedback never act later.
//   KEY1: k1_long the moment it has been held LONG_CYCLES (2 s); k1_short at the release of a
//     shorter armed press; never both. k1_show while held >= SHOW_CYCLES (0.5 s, "hold 2 s to
//     quit"), k1_1s while held >= 1 s (the countdown shows 1).
//   KEY2 / KEY3: press on the press edge; with rep_en, repeat HOLD_CYCLES after the press and
//     then every REPEAT_CYCLES while held.
//   KEY4: press on the press edge.
//   all_rel: all four keys released (debounced). k1_level: KEY1 held (debounced).
module sonar_keys5 #(
    parameter integer DEBOUNCE_CYCLES = 1000000,    // 20 ms
    parameter integer SHOW_CYCLES     = 25000000,   // 0.5 s
    parameter integer ONE_CYCLES      = 50000000,   // 1 s
    parameter integer LONG_CYCLES     = 100000000,  // 2 s
    parameter integer HOLD_CYCLES     = 20000000,   // 0.4 s
    parameter integer REPEAT_CYCLES   = 5000000     // 0.1 s
) (
    input  wire clk,
    input  wire rst,
    input  wire key1_n,
    input  wire key2_n,
    input  wire key3_n,
    input  wire key4_n,
    input  wire gate,
    input  wire rep_en,
    output reg  k1_short,
    output reg  k1_long,
    output wire k1_show,
    output wire k1_1s,
    output reg  k2_press,
    output reg  k2_rep,
    output reg  k3_press,
    output reg  k3_rep,
    output reg  k4_press,
    output wire all_rel,
    output wire k1_level
);
    localparam integer DB_BITS = (DEBOUNCE_CYCLES <= 2) ? 1 : $clog2(DEBOUNCE_CYCLES);
    localparam integer LW = $clog2(LONG_CYCLES + 1);
    localparam integer HW = $clog2(HOLD_CYCLES + 1);
    reg [3:0] s1, s2, ks, ks_d;                      // 1 = pressed
    reg [DB_BITS-1:0] cnt [0:3];
    integer i;
    always @(posedge clk or posedge rst)
        if (rst) begin
            s1 <= 4'd0; s2 <= 4'd0; ks <= 4'd0; ks_d <= 4'd0;
            for (i = 0; i < 4; i = i + 1) cnt[i] <= {DB_BITS{1'b0}};
        end else begin
            s1 <= {~key4_n, ~key3_n, ~key2_n, ~key1_n};
            s2 <= s1;
            ks_d <= ks;
            for (i = 0; i < 4; i = i + 1)
                if (s2[i] == ks[i])
                    cnt[i] <= {DB_BITS{1'b0}};
                else if (cnt[i] == DEBOUNCE_CYCLES - 1) begin
                    cnt[i] <= {DB_BITS{1'b0}};
                    ks[i] <= s2[i];
                end else
                    cnt[i] <= cnt[i] + 1'b1;
        end
    wire [3:0] pe = ks & ~ks_d;
    assign all_rel  = ks == 4'd0;
    assign k1_level = ks[0];

    reg [3:0]    armed;
    reg [LW-1:0] k1_cnt;
    reg          k1_done;                           // long fired for this press
    reg [HW-1:0] h2, h3;
    reg          r2, r3;                            // in the repeat phase
    assign k1_show = armed[0] && ks[0] && !k1_done && k1_cnt >= SHOW_CYCLES;
    assign k1_1s   = armed[0] && ks[0] && !k1_done && k1_cnt >= ONE_CYCLES;
    always @(posedge clk or posedge rst)
        if (rst) begin
            armed <= 4'd0; k1_cnt <= {LW{1'b0}}; k1_done <= 1'b0; h2 <= {HW{1'b0}}; h3 <= {HW{1'b0}};
            r2 <= 1'b0; r3 <= 1'b0;
            k1_short <= 1'b0; k1_long <= 1'b0; k2_press <= 1'b0; k2_rep <= 1'b0;
            k3_press <= 1'b0; k3_rep <= 1'b0; k4_press <= 1'b0;
        end else begin
            k1_short <= 1'b0; k1_long <= 1'b0; k2_press <= 1'b0; k2_rep <= 1'b0;
            k3_press <= 1'b0; k3_rep <= 1'b0; k4_press <= 1'b0;
            for (i = 0; i < 4; i = i + 1)
                if (!gate || !ks[i]) armed[i] <= 1'b0;
                else if (pe[i])      armed[i] <= 1'b1;
            // KEY1
            if (pe[0]) begin k1_cnt <= {LW{1'b0}}; k1_done <= 1'b0; end
            else if (ks[0] && armed[0] && !k1_done) begin
                if (k1_cnt == LONG_CYCLES - 1) begin
                    k1_done <= 1'b1; k1_long <= gate;
                end else
                    k1_cnt <= k1_cnt + 1'b1;
            end
            if (!ks[0] && ks_d[0] && armed[0] && !k1_done && gate) k1_short <= 1'b1;
            // KEY2 / KEY3
            if (pe[1] && gate) k2_press <= 1'b1;
            if (pe[2] && gate) k3_press <= 1'b1;
            if (!ks[1] || !armed[1] || pe[1]) begin h2 <= {HW{1'b0}}; r2 <= 1'b0; end
            else if (h2 == (r2 ? REPEAT_CYCLES - 1 : HOLD_CYCLES - 1)) begin
                h2 <= {HW{1'b0}}; r2 <= 1'b1; k2_rep <= rep_en && gate;
            end else h2 <= h2 + 1'b1;
            if (!ks[2] || !armed[2] || pe[2]) begin h3 <= {HW{1'b0}}; r3 <= 1'b0; end
            else if (h3 == (r3 ? REPEAT_CYCLES - 1 : HOLD_CYCLES - 1)) begin
                h3 <= {HW{1'b0}}; r3 <= 1'b1; k3_rep <= rep_en && gate;
            end else h3 <= h3 + 1'b1;
            if (pe[3] && gate) k4_press <= 1'b1;
        end
endmodule
