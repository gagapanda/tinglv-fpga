`timescale 1ns/1ps

// Read-only 8-digit hex view of the latched SD sector-failure snapshot, in the
// style of the course seg7_panel (8 digits, active-low scan). Common-anode board:
// seg_n {dp,g,f,e,d,c,b,a} and dig_n are active low, as the board-proven HX4S20
// demos drive them; dig_n[7] is the leftmost digit, so the high nibble is on the left.
// Pages: 0 calc|recv CRC, 1 LBA, 2..5 head bytes 0-3 .. 12-15 in arrival order.
// KEY4 press steps 0..5 and wraps; KEY3 held shows "P      n"; no snapshot shows dashes.
module sd_diag_seg7 #(
    parameter integer SCAN_STEP_CYCLES = 8192,
    parameter integer DEBOUNCE_CYCLES  = 1000000
) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         key3_n,
    input  wire         key4_n,
    input  wire         diag_valid,
    input  wire [15:0]  diag_crc_calc,
    input  wire [15:0]  diag_crc_recv,
    input  wire [31:0]  diag_lba,
    input  wire [127:0] diag_head,
    output reg  [7:0]   seg_n,
    output reg  [7:0]   dig_n
);
    localparam [4:0] CH_DASH = 5'h10, CH_P = 5'h11, CH_BLANK = 5'h12;

    function [7:0] font;
        input [4:0] c;
        case (c)
            5'h00: font = 8'hC0;  5'h01: font = 8'hF9;  5'h02: font = 8'hA4;  5'h03: font = 8'hB0;
            5'h04: font = 8'h99;  5'h05: font = 8'h92;  5'h06: font = 8'h82;  5'h07: font = 8'hF8;
            5'h08: font = 8'h80;  5'h09: font = 8'h90;  5'h0A: font = 8'h88;  5'h0B: font = 8'h83;
            5'h0C: font = 8'hC6;  5'h0D: font = 8'hA1;  5'h0E: font = 8'h86;  5'h0F: font = 8'h8E;
            CH_DASH: font = 8'hBF;
            CH_P:    font = 8'h8C;
            default: font = 8'hFF;
        endcase
    endfunction

    reg [1:0]  k_s1, k_s2;          // [0] KEY3, [1] KEY4; 1 = pressed
    reg        k3_down, k4_down, k4_down_d;
    reg [23:0] k3_cnt, k4_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            k_s1 <= 2'b00;
            k_s2 <= 2'b00;
            k3_down <= 1'b0;
            k4_down <= 1'b0;
            k4_down_d <= 1'b0;
            k3_cnt <= 24'd0;
            k4_cnt <= 24'd0;
        end else begin
            k_s1 <= ~{key4_n, key3_n};
            k_s2 <= k_s1;
            k4_down_d <= k4_down;
            if (k_s2[0] == k3_down)
                k3_cnt <= 24'd0;
            else if (k3_cnt == DEBOUNCE_CYCLES - 1) begin
                k3_cnt <= 24'd0;
                k3_down <= k_s2[0];
            end else
                k3_cnt <= k3_cnt + 1'b1;
            if (k_s2[1] == k4_down)
                k4_cnt <= 24'd0;
            else if (k4_cnt == DEBOUNCE_CYCLES - 1) begin
                k4_cnt <= 24'd0;
                k4_down <= k_s2[1];
            end else
                k4_cnt <= k4_cnt + 1'b1;
        end
    end

    reg [2:0] page;
    always @(posedge clk or negedge rst_n)
        if (!rst_n)
            page <= 3'd0;
        else if (k4_down && !k4_down_d)
            page <= (page == 3'd5) ? 3'd0 : page + 1'b1;

    wire [31:0] page_word =
        (page == 3'd0) ? {diag_crc_calc, diag_crc_recv} :
        (page == 3'd1) ? diag_lba :
        (page == 3'd2) ? diag_head[127:96] :
        (page == 3'd3) ? diag_head[95:64] :
        (page == 3'd4) ? diag_head[63:32] : diag_head[31:0];

    reg [15:0] scan_cnt;
    reg [2:0]  scan_idx;            // 0 = rightmost digit
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            scan_cnt <= 16'd0;
            scan_idx <= 3'd0;
        end else if (scan_cnt == SCAN_STEP_CYCLES - 1) begin
            scan_cnt <= 16'd0;
            scan_idx <= scan_idx + 1'b1;
        end else
            scan_cnt <= scan_cnt + 1'b1;

    wire [4:0] ch =
        k3_down     ? ((scan_idx == 3'd7) ? CH_P : (scan_idx == 3'd0) ? {2'b00, page} : CH_BLANK) :
        !diag_valid ? CH_DASH : {1'b0, page_word[4*scan_idx +: 4]};

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            seg_n <= 8'hFF;
            dig_n <= 8'hFF;
        end else begin
            seg_n <= font(ch);
            dig_n <= ~(8'b1 << scan_idx);
        end
endmodule
