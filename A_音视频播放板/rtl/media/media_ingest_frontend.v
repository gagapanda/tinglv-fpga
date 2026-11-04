`timescale 1ns/1ps

module media_ingest_frontend #(
    parameter integer IMAGE_WIDTH = 640,
    parameter integer IMAGE_HEIGHT = 480,
    parameter integer ADDR_WIDTH = 21,
    parameter integer FIFO_DEPTH = 512,
    parameter integer STALL_TIMEOUT = 65535,
    parameter integer ALLOW_2X_SOURCE = 0,
    parameter integer ALLOW_HALF_SOURCE = 0,
    parameter integer LOAD_COUNT = 4,
    parameter integer LOAD_CLIPS = 0
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,
    output wire                  busy,
    output wire                  done,
    output wire [7:0]            ingest_error,
    output wire [7:0]            ingest_detail_error,
    output wire [1:0]            current_image,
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
    output wire                  reader_req,
    output wire [31:0]           reader_lba,
    output wire [2:0]            reader_phase,
    input  wire                  reader_busy,
    input  wire                  reader_valid,
    input  wire [7:0]            reader_byte,
    input  wire [8:0]            reader_byte_index,
    input  wire                  reader_done,
    input  wire [7:0]            reader_error,
    input  wire                  controller_init_done,
    input  wire                  controller_busy,
    input  wire                  refresh_active,
    input  wire                  burst_grant,
    output wire                  write_burst_active,
    output wire                  app_wr_en,
    output wire [ADDR_WIDTH-1:0] app_wr_addr,
    output wire [3:0]            app_wr_mask,
    output wire [31:0]           app_wr_data
);
    wire replay_busy;
    wire replay_valid;
    wire [7:0] replay_byte;
    wire [8:0] replay_byte_index;
    wire replay_done;
    wire [7:0] replay_error;
    wire ingest_sector_req;
    wire [31:0] ingest_sector_lba;
    wire ingest_busy;

    assign busy = ingest_busy || replay_busy;

    sd_sector_replay_buffer u_sector_replay (
        .clk(clk), .rst_n(rst_n),
        .sector_req(ingest_sector_req), .sector_lba(ingest_sector_lba),
        .sector_busy(replay_busy), .sector_valid(replay_valid),
        .sector_byte(replay_byte), .sector_byte_index(replay_byte_index),
        .sector_done(replay_done), .sector_error(replay_error),
        .reader_req(reader_req), .reader_lba(reader_lba),
        .reader_busy(reader_busy), .reader_valid(reader_valid),
        .reader_byte(reader_byte), .reader_byte_index(reader_byte_index),
        .reader_done(reader_done), .reader_error(reader_error)
    );

    media_ingest_pipeline #(
        .IMAGE_WIDTH(IMAGE_WIDTH), .IMAGE_HEIGHT(IMAGE_HEIGHT),
        .ADDR_WIDTH(ADDR_WIDTH), .FIFO_DEPTH(FIFO_DEPTH),
        .STALL_TIMEOUT(STALL_TIMEOUT), .ALLOW_2X_SOURCE(ALLOW_2X_SOURCE),
        .ALLOW_HALF_SOURCE(ALLOW_HALF_SOURCE), .LOAD_COUNT(LOAD_COUNT), .LOAD_CLIPS(LOAD_CLIPS)
    ) u_ingest_pipeline (
        .clk(clk), .rst_n(rst_n), .start(start), .busy(ingest_busy), .done(done),
        .ingest_error(ingest_error), .ingest_detail_error(ingest_detail_error),
        .current_image(current_image),
        .resource_valid(resource_valid), .image_complete(image_complete),
        .image_scale_2x(image_scale_2x), .image_scale_half(image_scale_half), .zi_hdr(zi_hdr), .zi_cur(zi_cur),
        .clip_ok(clip_ok), .clip_samples(clip_samples), .clip_err(clip_err), .clip_phase(clip_phase),
        .clip_cur(clip_cur),
        .s5_req(s5_req), .s5_rq_c(s5_rq_c), .s5_rq_g(s5_rq_g), .s5_allow(s5_allow), .s5_done(s5_done),
        .s5_ok(s5_ok), .s5_c(s5_c), .s5_g(s5_g), .s5_code(s5_code), .s5_err(s5_err), .s5_found(s5_found),
        .s5_busy(s5_busy),   // e21 P2
        .sector_req(ingest_sector_req), .sector_lba(ingest_sector_lba),
        .sector_phase(reader_phase),
        .sector_busy(replay_busy), .sector_valid(replay_valid),
        .sector_byte(replay_byte), .sector_byte_index(replay_byte_index),
        .sector_done(replay_done), .sector_error(replay_error),
        .controller_init_done(controller_init_done), .controller_busy(controller_busy),
        .refresh_active(refresh_active), .burst_grant(burst_grant),
        .write_burst_active(write_burst_active), .app_wr_en(app_wr_en),
        .app_wr_addr(app_wr_addr), .app_wr_mask(app_wr_mask), .app_wr_data(app_wr_data)
    );
endmodule
