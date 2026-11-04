`timescale 1ns/1ps

// 任务11-S8 S8-M (实施契约-修订2 §2.1 / §3): I2S master receiver for an ICS-43434 class microphone (24-bit two's
// complement, MSB one SCK after the WS edge, the unused half frame high-Z), B 50 MHz.
// SCK (MODE 0, fractional): every SCK period is 16 or 17 clocks; acc <- (acc + 53) mod 192 once per period, a
// carry makes this period 17 clocks: 139 x 16 + 53 x 17 = 3125 clocks per 192 periods, fs = 50 MHz / (3125 / 3)
// = 48 kHz exactly (relative to the B oscillator). High 8 clocks (160 ns), low 8 / 9 (160 / 180 ns).
// SCK (MODE 1, reference): 16 clocks always (3.125 MHz, fs 48828.125 Hz, no jitter).
// WS changes at the falling edge of SCK cycles 31 and 63 of the 64-cycle frame (one toggle per 32 SCK, a full
// WS period = 64 SCK); WS = 0 (left) for cycles 0..31. The receiver samples SD on the system-clock edge that raises
// SCK (the IOB register sd_q), >= 160 ns after the falling edge on which the microphone drives the bit. Bit j
// (MSB first) of a word is sampled at the rising edge of cycle 1 + j (left) / 33 + j (right); CH selects the channel
// (the microphone's L/R pin decides which half it drives - set after the vendor documents).
// en = 0 stops SCK / WS (low) and clears the frame. warm: the first WARM clocks after en rises are flagged (samples
// marked not valid; data sheet start-up about 20 ms, 50 ms here). fault: FAULT_N consecutive words all 0 or all 1
// (0.5 s: SD stuck / no module), cleared by the first other word. (WS is generated here, so a WS frame count error
// cannot occur at this receiver; the contract's WS check does not apply.)
module mic_i2s_rx #(
    parameter integer MODE    = 0,
    parameter integer CH      = 0,                    // 0 left (WS low), 1 right
    parameter integer WARM    = 2500000,              // 50 ms
    parameter integer FAULT_N = 24000                 // words (0.5 s)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    output reg         sck,
    output reg         ws,
    input  wire        sd,
    output reg         smp_valid,                     // one clock per word of channel CH
    output reg  [23:0] smp,
    output reg         smp_warm,                      // the word was taken within WARM clocks of en
    output reg         fault
);
    reg  [4:0]  p;                                    // clock within the SCK period
    reg         len17;                                // this period is 17 clocks
    reg  [7:0]  acc;
    reg  [5:0]  b;                                    // SCK cycle within the WS frame
    reg  [23:0] sh;
    reg         sd_q /* synthesis syn_useioff = 1 */;
    reg  [21:0] wcnt;
    reg         warm;
    reg  [14:0] fcnt;
    wire [8:0]  acc_n = {1'b0, acc} + 9'd53;
    wire        carry = acc_n >= 9'd192;
    wire        last  = p == (len17 ? 5'd16 : 5'd15);
    wire [5:0]  b0    = CH ? 6'd33 : 6'd1;            // cycle of the MSB

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            p <= 5'd0; len17 <= 1'b0; acc <= 8'd0; b <= 6'd0; sck <= 1'b0; ws <= 1'b0; sh <= 24'd0; sd_q <= 1'b0;
            smp_valid <= 1'b0; smp <= 24'd0; smp_warm <= 1'b1; fault <= 1'b0; wcnt <= 22'd0; warm <= 1'b1;
            fcnt <= 15'd0;
        end else begin
            smp_valid <= 1'b0;
            if (!en) begin
                p <= 5'd0; len17 <= 1'b0; acc <= 8'd0; b <= 6'd0; sck <= 1'b0; ws <= 1'b0;
                wcnt <= 22'd0; warm <= 1'b1;
            end else begin
                if (warm) begin
                    if (wcnt == WARM - 1) warm <= 1'b0;
                    wcnt <= wcnt + 22'd1;
                end
                if (last) begin
                    // next period starts: SCK rises, SD is sampled on this edge
                    p <= 5'd0;
                    sck <= 1'b1;
                    sd_q <= sd;
                    b <= b + 6'd1;
                    if (MODE == 0) begin
                        len17 <= carry;
                        acc <= carry ? acc_n[7:0] - 8'd192 : acc_n[7:0];
                    end
                end else begin
                    p <= p + 5'd1;
                    if (p == 5'd7) begin
                        sck <= 1'b0;                  // falling edge
                        if (b == 6'd31) ws <= 1'b1;
                        if (b == 6'd63) ws <= 1'b0;
                    end
                end
                // one clock after the rising edge: shift the bit sampled there (sd_q, cycle b)
                if (p == 5'd0 && sck) begin
                    if (b >= b0 && b < b0 + 6'd24) sh <= {sh[22:0], sd_q};
                    if (b == b0 + 6'd24) begin
                        smp <= sh;
                        smp_valid <= 1'b1;
                        smp_warm <= warm;
                        if (sh == 24'd0 || sh == 24'hFFFFFF) begin
                            if (fcnt == FAULT_N - 1) fault <= 1'b1;
                            else fcnt <= fcnt + 15'd1;
                        end else begin
                            fcnt <= 15'd0;
                            fault <= 1'b0;
                        end
                    end
                end
            end
        end
    end
endmodule
