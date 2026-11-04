`timescale 1ns/1ps

module media_storage_ingest_top #(
    parameter integer SPI_CLK_DIV = 4,
    parameter integer IMAGE_WIDTH = 640,
    parameter integer IMAGE_HEIGHT = 480,
    parameter integer ADDR_WIDTH = 21,
    parameter integer FIFO_DEPTH = 512,
    parameter integer STALL_TIMEOUT = 65535,
    parameter integer ALLOW_2X_SOURCE = 0,
    parameter integer ALLOW_HALF_SOURCE = 0,
    parameter integer INIT_STARTUP_DELAY_CYCLES = 4000000,
    parameter integer LOAD_COUNT = 4,
    parameter integer LOAD_CLIPS = 0,
    parameter CHECK_DATA_CRC = 1'b1
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,
    output wire                  busy,
    output reg                   done,
    output reg  [2:0]            error_stage,
    output reg  [7:0]            error_code,
    output reg  [7:0]            error_detail,
    output wire                  card_ready,
    output wire                  card_high_capacity,
    output wire [3:0]            resource_valid,
    output wire [3:0]            image_complete,
    output wire [3:0]            image_scale_2x,
    output wire [3:0]            image_scale_half,   // d18
    output wire [2:0]            zi_hdr,
    output wire [1:0]            zi_cur,
    output wire [3:0]            clip_ok,
    output wire [71:0]           clip_samples,
    output wire [31:0]           clip_err,
    output wire                  clip_phase,
    output wire [1:0]            clip_cur,
    input  wire                  s5_req,        // e21 P2: picture slot 5 (media_ingest_pipeline)
    input  wire [1:0]            s5_rq_c,
    input  wire [7:0]            s5_rq_g,
    input  wire                  s5_allow,
    output wire                  s5_done,
    output wire                  s5_ok,
    output wire [1:0]            s5_c,
    output wire [7:0]            s5_g,
    output wire [1:0]            s5_code,
    output wire [7:0]            s5_err,
    output wire [2:0]            s5_found,
    output wire                  s5_busy,
    input  wire                  controller_init_done,
    input  wire                  controller_busy,
    input  wire                  refresh_active,
    input  wire                  burst_grant,
    output wire                  write_burst_active,
    output wire                  app_wr_en,
    output wire [ADDR_WIDTH-1:0] app_wr_addr,
    output wire [3:0]            app_wr_mask,
    output wire [31:0]           app_wr_data,
    // e21 CRCC: every sector read (one clock) and its error code (05 = data CRC), read-only monitor for the timing
    // diagnostic; left open in the delivered configuration.
    output wire                  mon_sector_done,
    output wire [7:0]            mon_sector_error,
    // First low-level sector_reader failure since reset; never overwritten.
    output reg                   diag_valid,
    output reg  [7:0]            diag_error,
    output reg  [31:0]           diag_lba,
    output reg  [2:0]            diag_phase,
    output reg  [7:0]            diag_r1,
    output reg                   diag_ccs,
    output reg  [9:0]            diag_rx_count,
    output reg  [15:0]           diag_crc_calc,
    output reg  [15:0]           diag_crc_recv,
    output reg                   diag_crc_seen,
    output reg  [127:0]          diag_head,
    output wire                  sd_cs_n,
    output wire                  sd_sclk,
    output wire                  sd_mosi,
    input  wire                  sd_miso
);
    localparam ST_IDLE = 2'd0;
    localparam ST_INIT = 2'd1;
    localparam ST_INGEST = 2'd2;
    localparam ERR_STAGE_NONE = 3'd0;
    localparam ERR_STAGE_INIT = 3'd1;
    localparam ERR_STAGE_INGEST = 3'd2;

    reg [1:0] state;
    reg init_start;
    reg ingest_start;
    wire init_done;
    wire [7:0] init_error;
    wire service_sector_req;
    wire [31:0] service_sector_lba;
    wire service_sector_busy;
    wire service_sector_done;
    wire service_sector_valid;
    wire [7:0] service_sector_byte;
    wire [8:0] service_sector_byte_index;
    wire [7:0] service_sector_error;
    wire [7:0] service_last_r1;
    wire [2:0] service_sector_phase;
    wire [9:0] service_rx_count;
    wire [15:0] service_crc_calc;
    wire [15:0] service_crc_recv;
    wire service_crc_seen;
    wire [127:0] service_head;
    wire ingest_done;
    wire [7:0] ingest_error;
    wire [7:0] ingest_detail_error;

    assign busy = state != ST_IDLE;

    sd_media_service #(.SPI_CLK_DIV(SPI_CLK_DIV),
                       .INIT_STARTUP_DELAY_CYCLES(INIT_STARTUP_DELAY_CYCLES),
                       .CHECK_DATA_CRC(CHECK_DATA_CRC))
        u_sd_service (
        .clk(clk), .rst_n(rst_n), .init_start(init_start), .init_busy(),
        .init_done(init_done), .init_ready(card_ready), .init_error(init_error),
        .card_high_capacity(card_high_capacity), .card_ocr(), .owner_reader(),
        .sector_req(service_sector_req), .sector_lba(service_sector_lba),
        .sector_busy(service_sector_busy), .sector_done(service_sector_done),
        .sector_valid(service_sector_valid), .sector_byte(service_sector_byte),
        .sector_byte_index(service_sector_byte_index),
        .sector_error(service_sector_error), .sector_last_r1(service_last_r1),
        .sector_rx_count(service_rx_count), .sector_crc_calc(service_crc_calc),
        .sector_crc_recv(service_crc_recv), .sector_crc_seen(service_crc_seen),
        .sector_head(service_head),
        .sd_cs_n(sd_cs_n),
        .sd_sclk(sd_sclk), .sd_mosi(sd_mosi), .sd_miso(sd_miso)
    );

    media_ingest_frontend #(
        .IMAGE_WIDTH(IMAGE_WIDTH), .IMAGE_HEIGHT(IMAGE_HEIGHT),
        .ADDR_WIDTH(ADDR_WIDTH), .FIFO_DEPTH(FIFO_DEPTH),
        .STALL_TIMEOUT(STALL_TIMEOUT), .ALLOW_2X_SOURCE(ALLOW_2X_SOURCE),
        .ALLOW_HALF_SOURCE(ALLOW_HALF_SOURCE), .LOAD_COUNT(LOAD_COUNT), .LOAD_CLIPS(LOAD_CLIPS)
    ) u_ingest_frontend (
        .clk(clk), .rst_n(rst_n), .start(ingest_start), .busy(),
        .done(ingest_done), .ingest_error(ingest_error),
        .ingest_detail_error(ingest_detail_error), .current_image(),
        .resource_valid(resource_valid), .image_complete(image_complete),
        .image_scale_2x(image_scale_2x), .image_scale_half(image_scale_half), .zi_hdr(zi_hdr), .zi_cur(zi_cur),
        .clip_ok(clip_ok), .clip_samples(clip_samples), .clip_err(clip_err), .clip_phase(clip_phase),
        .clip_cur(clip_cur),
        .s5_req(s5_req), .s5_rq_c(s5_rq_c), .s5_rq_g(s5_rq_g), .s5_allow(s5_allow), .s5_done(s5_done),
        .s5_ok(s5_ok), .s5_c(s5_c), .s5_g(s5_g), .s5_code(s5_code), .s5_err(s5_err), .s5_found(s5_found),
        .s5_busy(s5_busy),   // e21 P2
        .reader_req(service_sector_req), .reader_lba(service_sector_lba),
        .reader_phase(service_sector_phase), .reader_busy(service_sector_busy), .reader_valid(service_sector_valid),
        .reader_byte(service_sector_byte),
        .reader_byte_index(service_sector_byte_index),
        .reader_done(service_sector_done), .reader_error(service_sector_error),
        .controller_init_done(controller_init_done),
        .controller_busy(controller_busy), .refresh_active(refresh_active),
        .burst_grant(burst_grant), .write_burst_active(write_burst_active),
        .app_wr_en(app_wr_en), .app_wr_addr(app_wr_addr),
        .app_wr_mask(app_wr_mask), .app_wr_data(app_wr_data)
    );

    assign mon_sector_done  = service_sector_done;    // e21 CRCC
    assign mon_sector_error = service_sector_error;

    // reader_lba and the phase stay held by the replay buffer / pipeline
    // until the next request, so they still describe the failing read here.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            diag_valid <= 1'b0;
            diag_error <= 8'd0;
            diag_lba <= 32'd0;
            diag_phase <= 3'd0;
            diag_r1 <= 8'hff;
            diag_ccs <= 1'b0;
            diag_rx_count <= 10'd0;
            diag_crc_calc <= 16'd0;
            diag_crc_recv <= 16'd0;
            diag_crc_seen <= 1'b0;
            diag_head <= 128'd0;
        end else if (!diag_valid && service_sector_done && service_sector_error != 8'd0) begin
            diag_valid <= 1'b1;
            diag_error <= service_sector_error;
            diag_lba <= service_sector_lba;
            diag_phase <= service_sector_phase;
            diag_r1 <= service_last_r1;
            diag_ccs <= card_high_capacity;
            diag_rx_count <= service_rx_count;
            diag_crc_calc <= service_crc_calc;
            diag_crc_recv <= service_crc_recv;
            diag_crc_seen <= service_crc_seen;
            diag_head <= service_head;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            init_start <= 1'b0;
            ingest_start <= 1'b0;
            done <= 1'b0;
            error_stage <= ERR_STAGE_NONE;
            error_code <= 8'd0;
            error_detail <= 8'd0;
        end else begin
            init_start <= 1'b0;
            ingest_start <= 1'b0;
            done <= 1'b0;
            case (state)
                ST_IDLE: if (start) begin
                    error_stage <= ERR_STAGE_NONE;
                    error_code <= 8'd0;
                    error_detail <= 8'd0;
                    init_start <= 1'b1;
                    state <= ST_INIT;
                end
                ST_INIT: if (init_done) begin
                    if (!card_ready || init_error != 0) begin
                        error_stage <= ERR_STAGE_INIT;
                        error_code <= init_error;
                        error_detail <= init_error;
                        done <= 1'b1;
                        state <= ST_IDLE;
                    end else begin
                        ingest_start <= 1'b1;
                        state <= ST_INGEST;
                    end
                end
                ST_INGEST: if (ingest_done) begin
                    if (ingest_error != 0) begin
                        error_stage <= ERR_STAGE_INGEST;
                        error_code <= ingest_error;
                        error_detail <= ingest_detail_error;
                    end
                    done <= 1'b1;
                    state <= ST_IDLE;
                end
                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
