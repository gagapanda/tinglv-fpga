`timescale 1ns/1ps

// AXI4-Stream video source for the encrypted HDMI core.
// The timing generator's DE is only a pacing credit: one pixel becomes due
// per DE cycle, and a pixel is transferred only on valid && ready. Frame
// position (tuser at (0,0), tlast at x=W-1) comes from counters that advance
// on transfers, so a stalled ready never drops or mislabels a pixel. With
// ready held high the output is cycle-identical to video_rgb_to_axis_640x480
// (valid one clock after DE).
// The source (colour bar or frame buffer) is chosen only at frame boundaries.
module video_frame_source #(
    parameter integer WIDTH  = 640,
    parameter integer HEIGHT = 480,
    parameter [23:0]  FILL_RGB = 24'h000000
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        timing_vs,
    input  wire        timing_de,

    input  wire        force_bar,
    input  wire        image_ready,

    input  wire        img_valid,
    input  wire [23:0] img_rgb,
    output wire        img_consume,
    output reg         img_frame_start,

    output reg         m_user,
    output reg         m_valid,
    output reg         m_last,
    output reg  [23:0] m_data,
    input  wire        m_ready,

    output reg         started,
    output reg         source_is_image,
    output reg         ready_low_seen,
    output reg         credit_overflow_seen,
    output reg         sync_slip_seen,
    output reg         img_underflow_seen
);
    localparam integer CREDIT_MAX = 2047;

    reg        vs_d;
    reg        de_d;
    reg        arm;
    reg [10:0] credits;
    reg [9:0]  sx;
    reg [9:0]  sy;

    wire timing_sof = timing_de && !de_d && arm;
    wire credit_add = timing_de && (started || timing_sof);
    wire load = ((credits != 0) || credit_add) && (!m_valid || m_ready);
    wire frame_end = (sx == WIDTH - 1) && (sy == HEIGHT - 1);

    assign img_consume = load && source_is_image;

    function [23:0] bar_rgb;
        input [9:0] x;
        begin
            if (x < 10'd80)       bar_rgb = 24'hffffff;
            else if (x < 10'd160) bar_rgb = 24'hffff00;
            else if (x < 10'd240) bar_rgb = 24'h00ffff;
            else if (x < 10'd320) bar_rgb = 24'h00ff00;
            else if (x < 10'd400) bar_rgb = 24'hff00ff;
            else if (x < 10'd480) bar_rgb = 24'hff0000;
            else if (x < 10'd560) bar_rgb = 24'h0000ff;
            else                  bar_rgb = 24'h000000;
        end
    endfunction

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            vs_d <= 1'b0;
            de_d <= 1'b0;
            arm <= 1'b0;
            credits <= 11'd0;
            sx <= 10'd0;
            sy <= 10'd0;
            img_frame_start <= 1'b0;
            m_user <= 1'b0;
            m_valid <= 1'b0;
            m_last <= 1'b0;
            m_data <= 24'd0;
            started <= 1'b0;
            source_is_image <= 1'b0;
            ready_low_seen <= 1'b0;
            credit_overflow_seen <= 1'b0;
            sync_slip_seen <= 1'b0;
            img_underflow_seen <= 1'b0;
        end else begin
            vs_d <= timing_vs;
            de_d <= timing_de;
            img_frame_start <= 1'b0;

            // SOF = first DE after any VS edge (same rule as the proven adapter).
            if (vs_d != timing_vs)
                arm <= 1'b1;
            else if (timing_sof)
                arm <= 1'b0;

            if (timing_sof) begin
                started <= 1'b1;
                if (started && (credits != 0 || sx != 0 || sy != 0))
                    sync_slip_seen <= 1'b1;
            end

            case ({credit_add, load})
                2'b10: begin
                    if (credits == CREDIT_MAX)
                        credit_overflow_seen <= 1'b1;
                    else
                        credits <= credits + 1'b1;
                end
                2'b01: credits <= credits - 1'b1;
                default: credits <= credits;
            endcase

            if (m_valid && !m_ready)
                ready_low_seen <= 1'b1;

            if (load) begin
                m_valid <= 1'b1;
                m_user <= (sx == 0) && (sy == 0);
                m_last <= (sx == WIDTH - 1);
                if (!source_is_image)
                    m_data <= bar_rgb(sx);
                else if (img_valid)
                    m_data <= img_rgb;
                else begin
                    m_data <= FILL_RGB;
                    img_underflow_seen <= 1'b1;
                end

                if (sx == WIDTH - 1) begin
                    sx <= 10'd0;
                    sy <= frame_end ? 10'd0 : sy + 1'b1;
                end else begin
                    sx <= sx + 1'b1;
                end

                if (frame_end) begin
                    source_is_image <= image_ready && !force_bar;
                    img_frame_start <= image_ready && !force_bar;
                end
            end else if (m_ready) begin
                m_valid <= 1'b0;
                m_user <= 1'b0;
                m_last <= 1'b0;
            end
        end
    end
endmodule
