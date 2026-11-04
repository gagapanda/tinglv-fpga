`timescale 1ns/1ps

// 任务11-S8 S8-M: 14-bit binary -> 5 BCD digits for the stand-alone 7-seg estimate (B top), sequential double
// dabble: a new value starts a conversion of 14 clocks, bcd holds the previous result until it ends (the estimate
// changes once per 32 ms frame). Same result as the combinational double dabble.
module mic_bcd5 (
    input  wire        clk,
    input  wire        rst,
    input  wire [13:0] bin,
    output reg  [19:0] bcd
);
    reg  [13:0] cur;
    reg  [33:0] sh;
    reg  [3:0]  n;
    reg         run;
    function [3:0] add3; input [3:0] d; add3 = (d >= 4'd5) ? d + 4'd3 : d; endfunction
    wire [33:0] adj = {add3(sh[33:30]), add3(sh[29:26]), add3(sh[25:22]), add3(sh[21:18]), add3(sh[17:14]), sh[13:0]};
    always @(posedge clk or posedge rst)
        if (rst) begin cur <= 14'd0; sh <= 34'd0; n <= 4'd0; run <= 1'b0; bcd <= 20'd0; end
        else if (!run) begin
            if (bin != cur) begin cur <= bin; sh <= {20'd0, bin}; n <= 4'd0; run <= 1'b1; end
        end else begin
            sh <= adj << 1;
            n  <= n + 4'd1;
            if (n == 4'd13) begin run <= 1'b0; bcd <= adj[32:13]; end
        end
endmodule
