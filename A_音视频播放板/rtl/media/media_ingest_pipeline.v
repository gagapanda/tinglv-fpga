`timescale 1ns/1ps

// 任务11-S8 S8-R: LOAD_CLIPS = 1 loads CLIP1..CLIP4.WAV after the last picture: a second volume scan in clip mode
// (the scanner's resource registers then hold the clips), then each clip found, in order, through clip_ingest into
// SDRAM slot n at CLIP_BASE + n * CLIP_SLOT words. A clip failure is not an ingest error (clip_ok[n] = 0,
// clip_err[8n +: 8] its code; FF = no such file, FE = the clip scan failed). done comes after the last clip, so the
// frame reader (enabled by done) never overlaps these writes. LOAD_CLIPS = 0: the S7 pipeline.
// e21 P2 (LOAD_CLIPS != 0): after the clips a song scan (PIC5..PIC7.BMP -> resources 0..2, s5_found), then done,
// then a preload of PIC5 (content 0, gen 0). From then on a request (s5_req: content s5_rq_c 0..2, gen s5_rq_g;
// only the newest one is kept) is loaded into picture slot 5 (loader image_index 4) when the pipeline is idle and
// s5_allow = 1; the picture being loaded is finished first. Result: s5_done (one clock) with s5_ok / s5_c / s5_g /
// s5_code (1 640, 2 1280, 3 320; 0 failed) / s5_err (FF no such file). The boot loads are not changed.
module media_ingest_pipeline #(
    parameter integer IMAGE_WIDTH = 640,
    parameter integer IMAGE_HEIGHT = 480,
    parameter integer ADDR_WIDTH = 21,
    parameter integer FIFO_DEPTH = 512,
    parameter integer STALL_TIMEOUT = 65535,
    parameter integer ALLOW_2X_SOURCE = 0,
    parameter integer ALLOW_HALF_SOURCE = 0,
    // Loads PIC1..PIC(LOAD_COUNT); the scan only requires those files.
    parameter integer LOAD_COUNT = 4,
    parameter integer LOAD_CLIPS = 0,
    parameter integer CLIP_BASE = 1228800,
    parameter integer CLIP_SLOT = 131072
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,
    output wire                  busy,
    output reg                   done,
    output reg  [7:0]            ingest_error,
    output reg  [7:0]            ingest_detail_error,
    output reg  [1:0]            current_image,
    output wire [3:0]            resource_valid,
    output wire [3:0]            image_complete,
    output reg  [3:0]            image_scale_2x,
    output reg  [3:0]            image_scale_half,   // d18: per picture, latched with image_scale_2x
    output wire [2:0]            zi_hdr,             // d18: {320, 1280, 640} while the file's header is accepted
    output wire [1:0]            zi_cur,             // d18: picture being read
    output reg  [3:0]            clip_ok,
    output reg  [71:0]           clip_samples,      // 18 bits per clip
    output reg  [31:0]           clip_err,          // 8 bits per clip; FF = no such file
    output reg                   clip_phase,        // loading clips (boot card)
    output reg  [1:0]            clip_cur,
    // e21 P2: picture slot 5
    input  wire                  s5_req,
    input  wire [1:0]            s5_rq_c,
    input  wire [7:0]            s5_rq_g,
    input  wire                  s5_allow,
    output reg                   s5_done,
    output reg                   s5_ok,
    output reg  [1:0]            s5_c,
    output reg  [7:0]            s5_g,
    output reg  [1:0]            s5_code,
    output reg  [7:0]            s5_err,
    output reg  [2:0]            s5_found,
    output wire                  s5_busy,

    output wire                  sector_req,
    output wire [31:0]           sector_lba,
    // Phase of the most recent request: 1 LBA0, 2 boot sector, 3 root dir, 4 FAT, 5 file data.
    output reg  [2:0]            sector_phase,
    input  wire                  sector_busy,
    input  wire                  sector_valid,
    input  wire [7:0]            sector_byte,
    input  wire [8:0]            sector_byte_index,
    input  wire                  sector_done,
    input  wire [7:0]            sector_error,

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
    localparam integer IMAGE_WORDS = IMAGE_WIDTH * IMAGE_HEIGHT;
    localparam [3:0] LOAD_MASK = (4'b0001 << LOAD_COUNT) - 1'b1;
    localparam [1:0] LAST_IMAGE = LOAD_COUNT - 1;
    localparam ERR_NONE   = 8'h00;
    localparam ERR_SCAN   = 8'h80;
    localparam ERR_FILE   = 8'h82;
    localparam ERR_BMP    = 8'h83;
    localparam ERR_MEMORY = 8'h84;

    localparam ST_IDLE      = 4'd0;
    localparam ST_SCAN      = 3'd1;
    localparam ST_FILE_START= 3'd2;
    localparam ST_FILE      = 3'd3;
    localparam ST_FAIL_WAIT = 3'd4;
    localparam ST_CLIP_NEXT = 3'd5;
    localparam ST_CLIP      = 3'd6;
    localparam ST_CSCAN     = 3'd7;
    localparam ST_SSCAN     = 4'd8;    // e21 P2: song scan
    localparam ST_S5_SEL    = 4'd9;    // e21 P2: resource selected (registered) -> file_start 2 clocks later
    localparam ST_S5_START  = 4'd10;
    localparam ST_S5        = 4'd11;
    localparam integer S5 = LOAD_CLIPS != 0;

    reg [3:0] state;
    reg s_phase;                        // e21 P2: song scan
    reg s5_phase;                       // e21 P2: loading slot 5
    reg [1:0] s5_cur;
    reg [7:0] s5_gcur;
    reg boot_ok;                        // the boot load ended without an error
    reg s5_pv;                          // a request is pending (newest)
    reg [1:0] s5_pc;
    reg [7:0] s5_pg;
    assign s5_busy = s5_phase;
    reg s5_abt;                         // e21 P2b: abort the file of a failed slot-5 load (one clock)
    reg s5_sup;                         // e21 P2c: this slot-5 load was superseded by a newer request (aborted)
    reg scan_start;
    reg file_start;
    reg load_start;

    wire scan_busy;
    wire scan_done;
    wire [7:0] scan_error;
    wire [7:0] sectors_per_cluster;
    wire [31:0] fat_start_lba;
    wire [31:0] data_start_lba;
    wire [31:0] max_cluster;
    wire [31:0] partition_lba;
    wire [31:0] resource0_cluster, resource1_cluster;
    wire [31:0] resource2_cluster, resource3_cluster;
    wire [31:0] resource0_size, resource1_size;
    wire [31:0] resource2_size, resource3_size;
    reg          clip_start;
    wire         clip_done_w, clip_busy, clip_abort, clip_wr_en, clip_burst;
    wire [7:0]   clip_err_w;
    wire [17:0]  clip_samples_w;
    wire [ADDR_WIDTH-1:0] clip_wr_addr;
    wire [31:0]  clip_wr_data;
    wire         ld_wr_en, ld_burst;
    wire [ADDR_WIDTH-1:0] ld_wr_addr;
    wire [3:0]   ld_wr_mask;
    wire [31:0]  ld_wr_data;
    wire scan_sector_req;
    wire [31:0] scan_sector_lba;

    wire file_busy;
    wire file_done;
    wire file_valid;
    wire [7:0] file_byte;
    wire [31:0] file_byte_offset;
    wire [7:0] file_error;
    wire file_sector_req;
    wire [31:0] file_sector_lba;
    wire [31:0] selected_cluster;
    wire [31:0] selected_size;

    wire pixel_valid;
    wire [23:0] pixel_rgb;
    wire [15:0] pixel_x;
    wire [15:0] pixel_y;
    wire frame_commit;
    wire bmp_done;
    wire [7:0] bmp_error;
    wire source_scale_2x;
    wire source_scale_half, header_ok;                  // d18
    wire pixel_room;
    wire load_busy;
    wire load_done;
    wire [7:0] memory_error;

    assign busy = state != ST_IDLE;
    // d18: size of the file being read, for the boot card (s8_zinfo); 0 until its header is accepted and in the clip phase
    assign zi_hdr = (header_ok && !clip_phase && state == ST_FILE) ?
                    {source_scale_half, source_scale_2x, !source_scale_half && !source_scale_2x} : 3'd0;
    assign zi_cur = current_image;
    assign sector_req = scan_sector_req | file_sector_req;
    assign sector_lba = scan_sector_req ? scan_sector_lba : file_sector_lba;

    // LOAD_CLIPS: resource clip_cur while loading clips (the clip scan refilled the resources). The selection is
    // registered (trial build d4: the extra select level was the mem_clk critical path into the streamer's range
    // check); file_start comes >= 2 clocks after current_image / clip_cur change, so the streamer and the decoder see
    // the same values at file_start and afterwards as with the S7 combinational selection.
    generate if (LOAD_CLIPS != 0) begin : g_sel_q
        reg [31:0] sel_cluster_q, sel_size_q;
        wire [1:0] sel_res = s5_phase ? s5_cur : clip_phase ? clip_cur : current_image;
        always @(posedge clk) begin
            sel_cluster_q <= sel_res == 2'd0 ? resource0_cluster :
                             sel_res == 2'd1 ? resource1_cluster :
                             sel_res == 2'd2 ? resource2_cluster : resource3_cluster;
            sel_size_q <= sel_res == 2'd0 ? resource0_size :
                          sel_res == 2'd1 ? resource1_size :
                          sel_res == 2'd2 ? resource2_size : resource3_size;
        end
        assign selected_cluster = sel_cluster_q;
        assign selected_size = sel_size_q;
    end else begin : g_sel
        assign selected_cluster = current_image == 2'd0 ? resource0_cluster :
                                  current_image == 2'd1 ? resource1_cluster :
                                  current_image == 2'd2 ? resource2_cluster : resource3_cluster;
        assign selected_size = current_image == 2'd0 ? resource0_size :
                               current_image == 2'd1 ? resource1_size :
                               current_image == 2'd2 ? resource2_size : resource3_size;
    end endgenerate
    // the SDRAM write port: picture loader, or clip writer while loading clips (never both active)
    assign app_wr_en = ld_wr_en | clip_wr_en;
    assign app_wr_addr = clip_phase ? clip_wr_addr : ld_wr_addr;
    assign app_wr_mask = clip_phase ? 4'b0000 : ld_wr_mask;
    assign app_wr_data = clip_phase ? clip_wr_data : ld_wr_data;
    assign write_burst_active = ld_burst | clip_burst;

    fat32_volume_scanner #(.REQUIRED_MASK(LOAD_MASK), .SCAN_CLIPS(LOAD_CLIPS)) u_volume_scanner (
        .clk(clk), .rst_n(rst_n), .scan_start(scan_start), .clip_mode(clip_phase), .song_mode(s_phase),
        .scan_busy(scan_busy),
        .scan_done(scan_done), .fs_error(scan_error), .partition_lba(partition_lba),
        .sectors_per_cluster(sectors_per_cluster), .fat_start_lba(fat_start_lba),
        .data_start_lba(data_start_lba), .max_cluster(max_cluster),
        .resource_valid(resource_valid),
        .resource0_cluster(resource0_cluster), .resource1_cluster(resource1_cluster),
        .resource2_cluster(resource2_cluster), .resource3_cluster(resource3_cluster),
        .resource0_size(resource0_size), .resource1_size(resource1_size),
        .resource2_size(resource2_size), .resource3_size(resource3_size),
        .sector_req(scan_sector_req), .sector_lba(scan_sector_lba),
        .sector_busy(sector_busy), .sector_valid(sector_valid), .sector_byte(sector_byte),
        .sector_byte_index(sector_byte_index), .sector_done(sector_done),
        .sector_error(sector_error)
    );

    fat32_file_streamer u_file_streamer (
        .clk(clk), .rst_n(rst_n), .file_start(file_start), .file_abort(clip_abort | s5_abt),   // e21 P2b
        .first_cluster(selected_cluster), .file_size(selected_size),
        .sectors_per_cluster(sectors_per_cluster), .fat_start_lba(fat_start_lba),
        .data_start_lba(data_start_lba), .max_cluster(max_cluster),
        .file_busy(file_busy), .file_done(file_done), .file_valid(file_valid),
        .file_byte(file_byte), .file_byte_offset(file_byte_offset), .fs_error(file_error),
        .sector_req(file_sector_req), .sector_lba(file_sector_lba),
        .sector_busy(sector_busy), .sector_valid(sector_valid), .sector_byte(sector_byte),
        .sector_byte_index(sector_byte_index), .sector_done(sector_done),
        .sector_error(sector_error)
    );

    bmp24_decoder #(
        .EXPECTED_WIDTH(IMAGE_WIDTH), .EXPECTED_HEIGHT(IMAGE_HEIGHT),
        .ALLOW_2X_SOURCE(ALLOW_2X_SOURCE), .ALLOW_HALF_SOURCE(ALLOW_HALF_SOURCE)
    ) u_bmp_decoder (
        .clk(clk), .rst_n(rst_n), .pixel_room(pixel_room), .file_start(file_start && !clip_phase),
        .file_size(selected_size),
        .file_valid(file_valid && !clip_phase), .file_byte(file_byte), .file_byte_offset(file_byte_offset),
        .file_end(file_done && !clip_phase), .upstream_error(file_error), .header_accepted(header_ok),
        .pixel_valid(pixel_valid), .pixel_rgb(pixel_rgb), .pixel_x(pixel_x), .pixel_y(pixel_y),
        .frame_commit(frame_commit), .bmp_done(bmp_done), .bmp_error(bmp_error),
        .top_down(), .pixel_offset(), .row_stride(),
        .source_scale_2x(source_scale_2x), .source_scale_half(source_scale_half)
    );

    media_frame_loader #(
        .ADDR_WIDTH(ADDR_WIDTH), .IMAGE_WORDS(IMAGE_WORDS),
        .FIFO_DEPTH(FIFO_DEPTH), .STALL_TIMEOUT(STALL_TIMEOUT)
    ) u_frame_loader (
        .clk(clk), .rst_n(rst_n), .load_start(load_start), .image_index(s5_phase ? 3'd4 : {1'b0, current_image}),
        .pixel_valid(pixel_valid), .pixel_rgb(pixel_rgb),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .frame_commit(frame_commit),
        .decode_error(bmp_error), .load_busy(load_busy), .load_done(load_done), .pixel_room(pixel_room),
        .image_complete(image_complete), .memory_error(memory_error),
        .controller_init_done(controller_init_done), .controller_busy(controller_busy),
        .refresh_active(refresh_active), .burst_grant(burst_grant),
        .burst_active(ld_burst), .app_wr_en(ld_wr_en),
        .app_wr_addr(ld_wr_addr), .app_wr_mask(ld_wr_mask), .app_wr_data(ld_wr_data)
    );

    wire [31:0] clip_slot_w = CLIP_BASE + clip_cur * CLIP_SLOT;
    wire [ADDR_WIDTH-1:0] clip_slot_base = clip_slot_w[ADDR_WIDTH-1:0];
    generate if (LOAD_CLIPS != 0) begin : g_clip
        clip_ingest #(.ADDR_WIDTH(ADDR_WIDTH)) u_clip (
            .clk(clk), .rst_n(rst_n), .start(clip_start),
            .slot_base(clip_slot_base),
            .file_valid(file_valid && clip_phase), .file_byte(file_byte), .file_byte_offset(file_byte_offset),
            .file_end(file_done && clip_phase), .upstream_error(file_error), .file_abort(clip_abort),
            .done(clip_done_w), .err(clip_err_w), .samples(clip_samples_w), .busy(clip_busy),
            .controller_init_done(controller_init_done), .burst_grant(burst_grant),
            .burst_active(clip_burst), .app_wr_en(clip_wr_en), .app_wr_addr(clip_wr_addr),
            .app_wr_data(clip_wr_data));
    end else begin : g_noclip
        assign clip_abort = 1'b0;
        assign clip_done_w = 1'b0;
        assign clip_err_w = 8'd0;
        assign clip_samples_w = 18'd0;
        assign clip_busy = 1'b0;
        assign clip_burst = 1'b0;
        assign clip_wr_en = 1'b0;
        assign clip_wr_addr = {ADDR_WIDTH{1'b0}};
        assign clip_wr_data = 32'd0;
    end endgenerate

    // The scanner updates partition_lba together with the boot-sector LBA, and
    // the FAT region always lies below data_start_lba.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            sector_phase <= 3'd0;
        else if (scan_sector_req)
            sector_phase <= scan_sector_lba == 32'd0 ? 3'd1 :
                            scan_sector_lba == partition_lba ? 3'd2 : 3'd3;
        else if (file_sector_req)
            sector_phase <= file_sector_lba < data_start_lba ? 3'd4 : 3'd5;
    end

    // clips loaded (or skipped): the song scan (e21 P2), else done
    task clips_end;
        begin
            clip_phase <= 1'b0;
            if (S5) begin
                s_phase <= 1'b1; scan_start <= 1'b1; state <= ST_SSCAN;
            end else begin
                done <= 1'b1; state <= ST_IDLE;
            end
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            s_phase <= 1'b0; s5_phase <= 1'b0; s5_cur <= 2'd0; s5_gcur <= 8'd0; boot_ok <= 1'b0;
            s5_pv <= 1'b0; s5_pc <= 2'd0; s5_pg <= 8'd0; s5_done <= 1'b0; s5_ok <= 1'b0; s5_c <= 2'd0;
            s5_g <= 8'd0; s5_code <= 2'd0; s5_err <= 8'd0; s5_found <= 3'd0; s5_abt <= 1'b0; s5_sup <= 1'b0;
            scan_start <= 1'b0;
            file_start <= 1'b0;
            load_start <= 1'b0;
            done <= 1'b0;
            ingest_error <= ERR_NONE;
            ingest_detail_error <= ERR_NONE;
            current_image <= 2'd0;
            image_scale_2x <= 4'd0;
            image_scale_half <= 4'd0;
            clip_ok <= 4'd0;
            clip_samples <= 72'd0;
            clip_err <= {4{8'hFF}};
            clip_phase <= 1'b0;
            clip_cur <= 2'd0;
            clip_start <= 1'b0;
        end else begin
            scan_start <= 1'b0;
            file_start <= 1'b0;
            load_start <= 1'b0;
            clip_start <= 1'b0;
            done <= 1'b0;
            s5_done <= 1'b0;
            s5_abt <= 1'b0;

            case (state)
                ST_IDLE: if (start) begin
                    ingest_error <= ERR_NONE;
                    ingest_detail_error <= ERR_NONE;
                    current_image <= 2'd0;
                    image_scale_2x <= 4'd0;
                    image_scale_half <= 4'd0;
                    clip_ok <= 4'd0;
                    clip_err <= {4{8'hFF}};
                    clip_phase <= 1'b0;
                    clip_cur <= 2'd0;
                    scan_start <= 1'b1;
                    state <= ST_SCAN;
                    boot_ok <= 1'b0; s5_found <= 3'd0; s5_ok <= 1'b0; s_phase <= 1'b0; s5_phase <= 1'b0;
                end else if (S5 && boot_ok && s5_pv && s5_allow && !file_busy) begin   // e21 P2b: file idle
                    s5_pv <= 1'b0; s5_cur <= s5_pc; s5_gcur <= s5_pg; s5_ok <= 1'b0;
                    if (s5_pc <= 2'd2 && s5_found[s5_pc]) begin
                        s5_phase <= 1'b1; state <= ST_S5_SEL;
                    end else begin                  // no such file: result at once
                        s5_done <= 1'b1; s5_c <= s5_pc; s5_g <= s5_pg; s5_code <= 2'd0; s5_err <= 8'hFF;
                    end
                end
                ST_SCAN: if (scan_done) begin
                    if (scan_error != 0) begin
                        ingest_error <= ERR_SCAN;
                        ingest_detail_error <= scan_error;
                        state <= ST_FAIL_WAIT;
                    end else begin
                        current_image <= 2'd0;
                        state <= ST_FILE_START;
                    end
                end
                ST_FILE_START: begin
                    file_start <= 1'b1;
                    load_start <= 1'b1;
                    state <= ST_FILE;
                end
                ST_FILE: if (load_done) begin
                    if (file_error != 0) begin
                        ingest_error <= ERR_FILE;
                        ingest_detail_error <= file_error;
                        state <= ST_FAIL_WAIT;
                    end else if (bmp_error != 0) begin
                        ingest_error <= ERR_BMP;
                        ingest_detail_error <= bmp_error;
                        state <= ST_FAIL_WAIT;
                    end else if (memory_error != 0) begin
                        ingest_error <= ERR_MEMORY;
                        ingest_detail_error <= memory_error;
                        state <= ST_FAIL_WAIT;
                    end else if (current_image == LAST_IMAGE) begin
                        image_scale_2x[current_image] <= source_scale_2x;
                        image_scale_half[current_image] <= source_scale_half;
                        if (LOAD_CLIPS != 0) begin
                            clip_phase <= 1'b1;
                            clip_cur <= 2'd0;
                            scan_start <= 1'b1;
                            state <= ST_CSCAN;
                        end else begin
                            done <= 1'b1;
                            state <= ST_IDLE;
                        end
                    end else begin
                        image_scale_2x[current_image] <= source_scale_2x;
                        image_scale_half[current_image] <= source_scale_half;
                        current_image <= current_image + 1'b1;
                        state <= ST_FILE_START;
                    end
                end
                // clips: scan in clip mode, then the next one on the card (clip_cur counts 0..3), then done
                ST_CSCAN: if (scan_done) begin
                    if (scan_error != 0) begin
                        clip_err <= {4{8'hFE}};
                        clips_end;
                    end else
                        state <= ST_CLIP_NEXT;
                end
                ST_CLIP_NEXT: if (!file_busy) begin
                    if (resource_valid[clip_cur]) begin
                        file_start <= 1'b1;
                        clip_start <= 1'b1;
                        state <= ST_CLIP;
                    end else if (clip_cur == 2'd3) begin
                        clips_end;
                    end else
                        clip_cur <= clip_cur + 1'b1;
                end
                ST_CLIP: if (clip_done_w) begin
                    clip_ok[clip_cur] <= clip_err_w == 8'h00;
                    clip_err[clip_cur * 8 +: 8] <= clip_err_w;
                    clip_samples[clip_cur * 18 +: 18] <= (clip_err_w == 8'h00) ? clip_samples_w : 18'd0;
                    if (clip_cur == 2'd3) begin
                        clips_end;
                    end else begin
                        clip_cur <= clip_cur + 1'b1;
                        state <= ST_CLIP_NEXT;
                    end
                end
                // e21 P2: song scan, then done (boot) and the PIC5 preload
                ST_SSCAN: if (scan_done) begin
                    s_phase <= 1'b0;
                    s5_found <= (scan_error == 0) ? resource_valid[2:0] : 3'd0;
                    done <= 1'b1; boot_ok <= 1'b1;
                    if (!s5_pv) begin s5_pv <= 1'b1; s5_pc <= 2'd0; s5_pg <= 8'd0; end
                    state <= ST_IDLE;
                end
                ST_S5_SEL: state <= ST_S5_START;
                ST_S5_START: begin
                    s5_sup <= 1'b0;
                    file_start <= 1'b1;
                    load_start <= 1'b1;
                    state <= ST_S5;
                end
                ST_S5: if (load_done) begin
                    s5_phase <= 1'b0; s5_done <= 1'b1; s5_c <= s5_cur; s5_g <= s5_gcur;
                    s5_ok <= file_error == 0 && bmp_error == 0 && memory_error == 0;
                    // e21 P2c: an aborted (superseded) load reports FE
                    s5_err <= (s5_sup && (file_error != 0 || bmp_error != 0 || memory_error != 0)) ? 8'hFE :
                              (file_error != 0) ? file_error : (bmp_error != 0) ? bmp_error : memory_error;
                    s5_code <= (file_error != 0 || bmp_error != 0 || memory_error != 0) ? 2'd0 :
                               source_scale_2x ? 2'd2 : source_scale_half ? 2'd3 : 2'd1;   // e21 P2b: = zm_code
                    s5_abt <= file_busy && (file_error != 0 || bmp_error != 0 || memory_error != 0);
                    state <= ST_IDLE;
                end else if (s5_pv && file_busy && !s5_sup) begin
                    s5_sup <= 1'b1; s5_abt <= 1'b1;       // e21 P2c: a newer request: stop this file
                end
                ST_FAIL_WAIT: if (!scan_busy && !file_busy && !load_busy) begin
                    done <= 1'b1;
                    state <= ST_IDLE;
                end
                default: state <= ST_IDLE;
            endcase
            // e21 P2: the newest request (after the case: a request on the clock a pending one is taken stays)
            if (S5 && s5_req) begin s5_pv <= 1'b1; s5_pc <= s5_rq_c; s5_pg <= s5_rq_g; end
        end
    end
endmodule
