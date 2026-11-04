`timescale 1ns/1ps

// Refresh scheduler for the course SDRAM controller (sdr_as_ram with
// self_refresh_open=0). The controller takes continuous App_wr_en/App_rd_en
// bursts with no per-word ready, so refresh is only requested after all
// bursts have drained, and new bursts are held off until the controller's
// Sdr_init_ref_vld window has opened and closed again.
module sdram_access_arbiter #(
    // 64 ms / 4096 rows = 15.6 us = 781 cycles at 50 MHz. PERIOD plus the
    // worst drain (one 128-word burst + read return + QUIET) stays below it.
    parameter integer REFRESH_PERIOD = 550,
    parameter integer QUIET_CYCLES   = 16,
    parameter integer ACK_TIMEOUT    = 64
) (
    input  wire clk,
    input  wire rst_n,
    input  wire init_done,
    input  wire init_ref_vld,
    input  wire write_burst_active,
    input  wire read_burst_active,
    input  wire read_inflight_empty,
    input  wire app_wr_en,
    input  wire app_rd_en,
    output wire grant,
    output reg  app_ref_req,
    output reg  ref_timeout_seen,
    output reg  overlap_seen,
    output reg  late_refresh_seen
);
    localparam [1:0] ST_RUN   = 2'd0;
    localparam [1:0] ST_DRAIN = 2'd1;
    localparam [1:0] ST_ACK   = 2'd2;
    localparam [1:0] ST_BUSY  = 2'd3;
    localparam integer REFRESH_LIMIT = 781;

    reg [1:0]  state;
    reg [10:0] period_cnt;
    reg [5:0]  quiet_cnt;
    reg [6:0]  ack_cnt;

    wire idle_bus = !write_burst_active && !read_burst_active &&
                    read_inflight_empty && !app_wr_en && !app_rd_en;

    assign grant = init_done && state == ST_RUN && !init_ref_vld;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_RUN;
            period_cnt <= 11'd0;
            quiet_cnt <= 6'd0;
            ack_cnt <= 7'd0;
            app_ref_req <= 1'b0;
            ref_timeout_seen <= 1'b0;
            overlap_seen <= 1'b0;
            late_refresh_seen <= 1'b0;
        end else begin
            app_ref_req <= 1'b0;

            if (write_burst_active && read_burst_active)
                overlap_seen <= 1'b1;

            if (!init_done) begin
                state <= ST_RUN;
                period_cnt <= 11'd0;
            end else begin
                if (period_cnt != 11'h7ff)
                    period_cnt <= period_cnt + 1'b1;
                if (period_cnt == REFRESH_LIMIT)
                    late_refresh_seen <= 1'b1;

                case (state)
                    ST_RUN: if (period_cnt >= REFRESH_PERIOD) begin
                        quiet_cnt <= 6'd0;
                        state <= ST_DRAIN;
                    end
                    ST_DRAIN: begin
                        if (!idle_bus)
                            quiet_cnt <= 6'd0;
                        else if (quiet_cnt == QUIET_CYCLES - 1) begin
                            app_ref_req <= 1'b1;
                            ack_cnt <= 7'd0;
                            state <= ST_ACK;
                        end else
                            quiet_cnt <= quiet_cnt + 1'b1;
                    end
                    ST_ACK: begin
                        if (init_ref_vld)
                            state <= ST_BUSY;
                        else if (ack_cnt == ACK_TIMEOUT - 1) begin
                            ref_timeout_seen <= 1'b1;
                            period_cnt <= 11'd0;
                            state <= ST_RUN;
                        end else
                            ack_cnt <= ack_cnt + 1'b1;
                    end
                    ST_BUSY: if (!init_ref_vld) begin
                        period_cnt <= 11'd0;
                        state <= ST_RUN;
                    end
                    default: state <= ST_RUN;
                endcase
            end
        end
    end
endmodule
