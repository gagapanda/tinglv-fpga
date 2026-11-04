`timescale 1ns/1ps

// 48 kHz sample tick from the 25 MHz video clock. 25 MHz / 48 kHz = 520.833 is not
// an integer, so a fractional accumulator (course pcm_media_tone rate_accumulator)
// adds SAMPLE_HZ every clock and wraps at CLOCK_HZ: exactly SAMPLE_HZ ticks per
// CLOCK_HZ clocks, intervals of 520 or 521 clocks, no long-term drift. With these
// values the pattern repeats every 25000 clocks = 48 ticks (1 ms).
module audio_rate_gen #(
    parameter integer CLOCK_HZ  = 25000000,
    parameter integer SAMPLE_HZ = 48000
) (
    input  wire clk,
    input  wire rst,
    output reg  tick
);
    localparam integer ACC_BITS = $clog2(CLOCK_HZ);

    reg [ACC_BITS-1:0] acc;
    wire [ACC_BITS:0]  acc_next = acc + SAMPLE_HZ;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            acc  <= {ACC_BITS{1'b0}};
            tick <= 1'b0;
        end else if (acc_next >= CLOCK_HZ) begin
            acc  <= acc_next - CLOCK_HZ;
            tick <= 1'b1;
        end else begin
            acc  <= acc_next[ACC_BITS-1:0];
            tick <= 1'b0;
        end
    end
endmodule
