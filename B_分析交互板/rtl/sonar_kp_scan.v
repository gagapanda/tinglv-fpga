`timescale 1ns/1ps

// 任务11-S8 keypad (诊断/S8按键矩阵-20261030/说明.md section 5 / 6): 4x4 module without diodes on J1 odd pins 13..27
// (kp[0] = module pin 1 ... kp[7] = module pin 8). From the module schematic: rows 1..4 = pins 5..8, columns 1..4 =
// pins 4, 3, 2, 1; key S(4(r-1)+c) joins pin (5 - c) and pin (4 + r). KP_REV = 1: the header was plugged the other
// way round (the diagnostic bit reads (9 - b, 9 - a)), rows = pins 4..1, columns = pins 5..8.
// Row scan, open drain: the active row is driven 0, every other line is high-Z (internal pull-up); a 1 is never
// driven, so two keys held together never make two outputs fight. Phase 0..3 = row 1..4, phase 4 = no row
// (idle check: a column low here is a line tied low = fault). Columns are sampled at the end of a phase
// (2^STEP_BITS clocks, settled). One full scan = 5 phases; a scan result is taken only when two scans in a row are
// equal (debounce, about 2 scans = 2 x 5 x 2^STEP_BITS clocks = 26 ms at STEP_BITS 17).
// Outputs (key index 0..15 = S1..S16):
//   kp_keys  the debounced bitmap of the last valid result (0, 1 or 2 keys)
//   kp_n     0 / 1 / 2 keys in kp_keys; kp_a < kp_b their indices (kp_b = kp_a when one key)
//   kp_many  the latest stable scan read 3 or more keys (a ghost key of a matrix without diodes reads 3 keys as 4):
//            kp_keys / kp_n / kp_a / kp_b keep the last valid result; when the scan reads 2 or fewer again the
//            outputs follow the actual keys at once
//   kp_fault a column read low with no row driven (stable): kp_keys = 0 while it lasts
//   kp_ready after reset: high once a stable scan with no key and no fault has been seen; before that every
//            key output and kp_many are 0 (a key held through power-up / reset gives nothing until it has been
//            released); kp_fault is reported from the first stable scan on
module sonar_kp_scan #(
    parameter integer STEP_BITS = 17,
    parameter integer KP_REV    = 0
) (
    input  wire        clk,
    input  wire        rst,
    inout  wire [7:0]  kp,
    output reg  [15:0] kp_keys,
    output reg  [1:0]  kp_n,
    output reg  [3:0]  kp_a,
    output reg  [3:0]  kp_b,
    output reg         kp_many,
    output reg         kp_fault,
    output reg         kp_ready
);
    // line of row r (0..3) and column c (0..3)
    function [2:0] row_l; input [1:0] r; row_l = KP_REV ? 3'd3 - r : 3'd4 + r; endfunction
    function [2:0] col_l; input [1:0] c; col_l = KP_REV ? 3'd4 + c : 3'd3 - c; endfunction

    reg  [2:0] ph;                                     // 0..3 row, 4 idle
    reg  [STEP_BITS-1:0] t;
    genvar gi;
    generate for (gi = 0; gi < 8; gi = gi + 1) begin : g_od
        assign kp[gi] = (ph < 3'd4 && row_l(ph[1:0]) == gi) ? 1'b0 : 1'bz;
    end endgenerate
    reg  [7:0] kp_s1, kp_s2;
    always @(posedge clk) begin kp_s1 <= kp; kp_s2 <= kp_s1; end
    wire [3:0] col_low = {~kp_s2[col_l(2'd3)], ~kp_s2[col_l(2'd2)], ~kp_s2[col_l(2'd1)], ~kp_s2[col_l(2'd0)]};

    reg  [15:0] cur, prev;
    reg         idle_low, idle_prev;

    // the result of a stable scan
    reg  [4:0] cnt;
    reg  [3:0] fa, fb;
    integer i;
    always @* begin
        cnt = 5'd0; fa = 4'd0; fb = 4'd0;
        for (i = 15; i >= 0; i = i - 1)
            if (prev[i]) begin cnt = cnt + 5'd1; fb = fa; fa = i; end
        if (cnt == 5'd1) fb = fa;
    end

    always @(posedge clk or posedge rst)
        if (rst) begin
            ph <= 3'd0; t <= {STEP_BITS{1'b0}}; cur <= 16'd0; prev <= 16'hffff; idle_low <= 1'b0; idle_prev <= 1'b1;
            kp_keys <= 16'd0; kp_n <= 2'd0; kp_a <= 4'd0; kp_b <= 4'd0; kp_many <= 1'b0; kp_fault <= 1'b0;
            kp_ready <= 1'b0;
        end else begin
            t <= t + 1'b1;
            if (&t) begin
                if (ph == 3'd4) begin
                    ph <= 3'd0;
                    prev <= cur; idle_prev <= |col_low;
                    if (cur == prev && (|col_low) == idle_prev) begin
                        // stable scan (two equal scans): prev / idle_prev hold it on this clock
                        kp_fault <= idle_prev;
                        kp_many  <= kp_ready && !idle_prev && cnt >= 5'd3;
                        if (idle_prev) begin
                            kp_keys <= 16'd0; kp_n <= 2'd0; kp_a <= 4'd0; kp_b <= 4'd0;
                        end else if (!kp_ready) begin
                            if (cnt == 5'd0) kp_ready <= 1'b1;
                        end else if (cnt <= 5'd2) begin
                            kp_keys <= prev; kp_n <= cnt[1:0]; kp_a <= fa; kp_b <= fb;
                        end
                    end
                end else begin
                    cur[ph[1:0] * 4 +: 4] <= col_low;
                    ph <= ph + 3'd1;
                end
            end
        end
endmodule
