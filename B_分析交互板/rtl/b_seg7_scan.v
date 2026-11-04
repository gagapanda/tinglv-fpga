`timescale 1ns/1ps

// 8-digit scan of an 8-character text (5-bit codes: 0..F hex, 10 '-', 11 'P', 12 blank,
// 13 'L', 14 'o' - the last two added in 任务08-S2 for "LoAd"); 任务11-S8: decimal points dp.
// Same board, font and pin polarity as board A's sd_diag_seg7 (board-proven): common
// anode, seg_n {dp,g,f,e,d,c,b,a} and dig_n active low, dig_n[7] = leftmost digit.
module b_seg7_scan #(
    parameter integer SCAN_STEP_CYCLES = 8192      // 50 MHz: whole display ~1.3 ms
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [39:0] text,                       // [39:35] leftmost .. [4:0] rightmost
    input  wire [7:0]  dp,                         // 任务11-S8: decimal point of digit i (1 = on; [0] rightmost)
    output reg  [7:0]  seg_n,
    output reg  [7:0]  dig_n
);
    function [7:0] font;
        input [4:0] c;
        case (c)
            5'h00: font = 8'hC0;  5'h01: font = 8'hF9;  5'h02: font = 8'hA4;  5'h03: font = 8'hB0;
            5'h04: font = 8'h99;  5'h05: font = 8'h92;  5'h06: font = 8'h82;  5'h07: font = 8'hF8;
            5'h08: font = 8'h80;  5'h09: font = 8'h90;  5'h0A: font = 8'h88;  5'h0B: font = 8'h83;
            5'h0C: font = 8'hC6;  5'h0D: font = 8'hA1;  5'h0E: font = 8'h86;  5'h0F: font = 8'h8E;
            5'h10: font = 8'hBF;  // -
            5'h11: font = 8'h8C;  // P
            5'h13: font = 8'hC7;  // L (任务08-S2)
            5'h14: font = 8'hA3;  // o (任务08-S2)
            default: font = 8'hFF;
        endcase
    endfunction

    localparam integer CNT_BITS = (SCAN_STEP_CYCLES <= 2) ? 1 : $clog2(SCAN_STEP_CYCLES);
    reg [CNT_BITS-1:0] scan_cnt;
    reg [2:0]          scan_idx;                   // 0 = rightmost digit

    always @(posedge clk or posedge rst)
        if (rst) begin
            scan_cnt <= {CNT_BITS{1'b0}};
            scan_idx <= 3'd0;
            seg_n    <= 8'hFF;
            dig_n    <= 8'hFF;
        end else begin
            if (scan_cnt == SCAN_STEP_CYCLES - 1) begin
                scan_cnt <= {CNT_BITS{1'b0}};
                scan_idx <= scan_idx + 1'b1;
            end else
                scan_cnt <= scan_cnt + 1'b1;
            seg_n <= font(text[5*scan_idx +: 5]) & ~{dp[scan_idx], 7'd0};
            dig_n <= ~(8'b1 << scan_idx);
        end
endmodule
