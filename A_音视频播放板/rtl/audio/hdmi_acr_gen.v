`timescale 1ns/1ps

// HDMI Audio Clock Regeneration values for the core's I_acr_* port.
// Sink relation: 128 * fs = f_TMDS * N / CTS. For fs = 48 kHz the recommended N is
// 6144 = 128 * 48, so N / (128 * fs) = 1 ms and CTS = f_TMDS * 1 ms. The TMDS
// character clock here is video_clk = 25.000 MHz (50 MHz * 1/2 * 40 / 40, video_pll),
// not the 25.2 MHz CEA value, so CTS = 25 000 000 * 6144 / (128 * 48000) = 25000.
// Course reference: lecture 2 official example audio_arc_calculate.v (one I_acr_valid
// pulse after every N/128 = 48 audio samples, in the pixel clock domain). That module
// measures CTS by counting clocks; audio_rate_gen produces exactly 48 samples in every
// 25000 clocks, so the measured value would always be 25000 and the constant is sent.
module hdmi_acr_gen #(
    parameter integer CLOCK_HZ  = 25000000,
    parameter integer SAMPLE_HZ = 48000,
    parameter integer ACR_N     = 6144
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        sample_valid,
    output reg         acr_valid,
    output wire [19:0] acr_cts,
    output wire [19:0] acr_n
);
    localparam integer SAMPLES_PER_ACR = ACR_N / 128;                 // 48
    localparam integer ACR_RATE_HZ     = SAMPLE_HZ / SAMPLES_PER_ACR; // 1000
    localparam integer ACR_CTS         = CLOCK_HZ / ACR_RATE_HZ;      // 25000

    assign acr_cts = ACR_CTS;
    assign acr_n   = ACR_N;

    reg [7:0] count;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            count     <= 8'd0;
            acr_valid <= 1'b0;
        end else begin
            acr_valid <= 1'b0;
            if (sample_valid) begin
                if (count == SAMPLES_PER_ACR - 1) begin
                    count     <= 8'd0;
                    acr_valid <= 1'b1;
                end else
                    count <= count + 1'b1;
            end
        end
    end

    // synthesis translate_off
    initial begin
        if (ACR_N % 128 != 0 || SAMPLE_HZ % SAMPLES_PER_ACR != 0 || CLOCK_HZ % ACR_RATE_HZ != 0)
            $display("hdmi_acr_gen: N/CTS not exact for CLOCK_HZ=%0d SAMPLE_HZ=%0d N=%0d",
                     CLOCK_HZ, SAMPLE_HZ, ACR_N);
    end
    // synthesis translate_on
endmodule
