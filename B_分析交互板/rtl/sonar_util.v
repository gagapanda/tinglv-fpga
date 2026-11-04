`timescale 1ns/1ps

// Small sequential arithmetic helpers for the board-B analyser.

// Restoring division, 39-bit dividend / 9-bit divisor, 39 clocks.
module sonar_div39 (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [38:0] dividend,
    input  wire [8:0]  divisor,
    output reg         busy,
    output reg         done,
    output reg  [38:0] quotient,
    output reg  [8:0]  remainder
);
    reg [5:0]  cnt;
    reg [38:0] q;
    reg [9:0]  r;
    reg [8:0]  dv;
    wire [9:0] r_sh  = {r[8:0], q[38]};
    wire [9:0] r_sub = r_sh - {1'b0, dv};
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy <= 1'b0; done <= 1'b0; cnt <= 6'd0; q <= 39'd0; r <= 10'd0; dv <= 9'd1;
            quotient <= 39'd0; remainder <= 9'd0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                busy <= 1'b1; cnt <= 6'd0; q <= dividend; r <= 10'd0; dv <= divisor;
            end else if (busy) begin
                if (!r_sub[9]) begin
                    r <= r_sub;
                    q <= {q[37:0], 1'b1};
                end else begin
                    r <= r_sh;
                    q <= {q[37:0], 1'b0};
                end
                if (cnt == 6'd38) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                    quotient  <= !r_sub[9] ? {q[37:0], 1'b1} : {q[37:0], 1'b0};
                    remainder <= !r_sub[9] ? r_sub[8:0] : r_sh[8:0];
                end else
                    cnt <= cnt + 1'b1;
            end
        end
    end
endmodule

// floor(sqrt(x)) for x < 2^32, digit-by-digit, 16 clocks.
module sonar_isqrt32 (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [31:0] x,
    output reg         busy,
    output reg         done,
    output reg  [16:0] root
);
    reg [4:0]  cnt;
    reg [31:0] rem_x;          // remaining input bits, two per step
    reg [17:0] rem;            // partial remainder
    reg [16:0] res;
    wire [17:0] rem_sh = {rem[15:0], rem_x[31:30]};
    wire [17:0] trial  = {res[15:0], 2'b01};
    wire [17:0] rem_t  = rem_sh - trial;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy <= 1'b0; done <= 1'b0; cnt <= 5'd0; rem_x <= 32'd0; rem <= 18'd0; res <= 17'd0; root <= 17'd0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                busy <= 1'b1; cnt <= 5'd0; rem_x <= x; rem <= 18'd0; res <= 17'd0;
            end else if (busy) begin
                rem_x <= {rem_x[29:0], 2'b00};
                if (!rem_t[17]) begin
                    rem <= rem_t;
                    res <= {res[15:0], 1'b1};
                end else begin
                    rem <= rem_sh;
                    res <= {res[15:0], 1'b0};
                end
                if (cnt == 5'd15) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                    root <= !rem_t[17] ? {res[15:0], 1'b1} : {res[15:0], 1'b0};
                end else
                    cnt <= cnt + 1'b1;
            end
        end
    end
endmodule
