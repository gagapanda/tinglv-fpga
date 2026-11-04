`timescale 1ns/1ps

module media_frame_loader #(
    parameter integer ADDR_WIDTH = 21,
    parameter integer IMAGE_WORDS = 307200,
    parameter integer FIFO_DEPTH = 512,
    parameter integer BURST_SIZE = 128,
    parameter integer IMAGE_WIDTH = 640,
    parameter integer STALL_TIMEOUT = 65535,
    parameter integer SLOT5_BASE = 1753088     // e21 P2: picture slot 5 (after the four clip slots)
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  load_start,
    input  wire [2:0]            image_index,   // e21 P2: 4 = picture slot 5
    input  wire                  pixel_valid,
    input  wire [23:0]           pixel_rgb,
    input  wire [15:0]           pixel_x,
    input  wire [15:0]           pixel_y,
    input  wire                  frame_commit,
    input  wire [7:0]            decode_error,
    output wire                  load_busy,
    output reg                   load_done,
    // S8-Z: room for one more pixel with a margin (the W/2 x H/2 up-scaler waits for it)
    output wire                  pixel_room,
    output reg  [3:0]            image_complete,
    output reg  [7:0]            memory_error,
    input  wire                  controller_init_done,
    input  wire                  controller_busy,
    input  wire                  refresh_active,
    // Arbiter permission, sampled only when a burst starts; never splits one.
    input  wire                  burst_grant,
    output reg                   burst_active,
    output reg                   app_wr_en,
    output wire [ADDR_WIDTH-1:0] app_wr_addr,
    output reg  [3:0]            app_wr_mask,
    output wire [31:0]           app_wr_data
);
    localparam ERR_NONE          = 8'h00;
    localparam ERR_NOT_ACTIVE    = 8'h41;
    localparam ERR_FIFO_OVERFLOW = 8'h42;
    localparam ERR_PIXEL_COUNT   = 8'h43;
    localparam ERR_DECODE        = 8'h44;
    localparam ERR_SHORT_FRAME   = 8'h45;
    localparam ERR_WRITE_STALL   = 8'h46;
    localparam ERR_BURST_ALIGN   = 8'h47;
    localparam ERR_SLOT5_RANGE   = 8'h48;   // e21 P2: a slot-5 write outside slot 5 (never written)

    localparam integer PTR_WIDTH = (FIFO_DEPTH <= 2) ? 1 : $clog2(FIFO_DEPTH);
    localparam [PTR_WIDTH:0] EFFECTIVE_BURST =
        (BURST_SIZE < FIFO_DEPTH) ? BURST_SIZE : FIFO_DEPTH;
    localparam [ADDR_WIDTH-1:0] BANK0_BASE = 0;
    localparam [ADDR_WIDTH-1:0] BANK1_BASE = IMAGE_WORDS;
    localparam [ADDR_WIDTH-1:0] BANK2_BASE = IMAGE_WORDS * 2;
    localparam [ADDR_WIDTH-1:0] BANK3_BASE = IMAGE_WORDS * 3;

    reg active;
    reg [2:0] active_image;
    reg commit_seen;
    reg [31:0] pixels_received;
    reg [31:0] pixels_written;
    reg [31:0] stall_count;
    // S0 (任务08-S0): the pixel and address queues live in a reset-free process so TD can
    // infer block RAM (in src7 the arrays sat in the reset process and became LUT logic).
    // The arrays are 2*FIFO_DEPTH deep with one more pointer bit, while fifo_count still
    // limits the queue to FIFO_DEPTH entries: write and read addresses are then never equal,
    // so the legal full + push + pop cycle (which read the old entry in the src7 register
    // array) does not depend on the BRAM read/write collision behaviour. The read stays one
    // registered stage (the cycle of the src7 output registers); rd_seen keeps the outputs 0
    // after reset as the src7 registers were.
    localparam integer MEM_PTR_W = PTR_WIDTH + 1;
    reg [23:0] fifo_mem [0:2*FIFO_DEPTH-1];
    // Display-order word offset (y*W + x) for each queued pixel; BMP rows
    // arrive bottom-up, so file order is not display order.
    reg [ADDR_WIDTH-1:0] addr_mem [0:2*FIFO_DEPTH-1];
    reg [23:0] rd_data_q;
    reg [ADDR_WIDTH-1:0] rd_addr_q;
    reg rd_seen;
    wire [ADDR_WIDTH-1:0] pixel_word_offset = pixel_y * IMAGE_WIDTH + pixel_x;
    // e21 P2: a slot-5 pixel whose address would fall outside slot 5 stops the load before it is queued
    wire s5_bad = active_image == 3'd4 && pixel_valid && pixel_word_offset >= IMAGE_WORDS;
    localparam integer BURST_ALIGN_W = (BURST_SIZE <= 2) ? 1 : $clog2(BURST_SIZE);
    reg burst_first;
    reg wr_first_q;
    reg [ADDR_WIDTH-1:0] wr_prev_addr;
    // A burst must start on a burst-aligned word and stay contiguous: one
    // App_wr_en run is assumed to target consecutive columns of one row.
    wire wr_addr_bad = app_wr_en &&
        (wr_first_q ? (app_wr_addr[BURST_ALIGN_W-1:0] != 0)
                    : (app_wr_addr != wr_prev_addr + 1'b1));
    reg [MEM_PTR_W-1:0] wr_ptr;
    reg [MEM_PTR_W-1:0] rd_ptr;
    reg [PTR_WIDTH:0] fifo_count;
    reg [PTR_WIDTH:0] burst_remaining;
    wire pop_allowed;
    wire push_allowed;
    wire start_burst;
    wire [PTR_WIDTH:0] next_burst_words;

    assign load_busy = active;
    assign pixel_room = fifo_count < FIFO_DEPTH - 4;
    // The inherited controller consumes a continuous App_wr_en burst and
    // handles busy/refresh internally. Those status outputs are not per-word
    // ready signals and must not split an active write burst.
    assign start_burst = active && controller_init_done && burst_grant && !burst_active &&
                         fifo_count != 0 &&
                         (fifo_count >= EFFECTIVE_BURST || commit_seen);
    assign next_burst_words = (fifo_count >= EFFECTIVE_BURST) ?
                              EFFECTIVE_BURST : fifo_count;
    assign pop_allowed = active && controller_init_done && burst_active &&
                         fifo_count != 0;
    assign push_allowed = active && pixel_valid &&
                          (fifo_count < FIFO_DEPTH || pop_allowed);
    // the queue is written / read exactly when the src7 process did (its error-free branch)
    wire mem_guard = active && decode_error == 0 &&
                     !(pixel_valid && pixels_received >= IMAGE_WORDS) &&
                     !(pixel_valid && !push_allowed) && !wr_addr_bad && !s5_bad;
    wire push_fire = mem_guard && push_allowed;
    wire pop_fire  = mem_guard && pop_allowed;

    function [ADDR_WIDTH-1:0] bank_base;
        input [2:0] index;
        begin
            case (index)
                3'd0: bank_base = BANK0_BASE;
                3'd1: bank_base = BANK1_BASE;
                3'd2: bank_base = BANK2_BASE;
                3'd3: bank_base = BANK3_BASE;
                default: bank_base = SLOT5_BASE;
            endcase
        end
    endfunction

    task fail_load;
        input [7:0] code;
        begin
            memory_error <= code;
            active <= 1'b0;
            burst_active <= 1'b0;
            burst_remaining <= 0;
            load_done <= 1'b1;
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active <= 1'b0;
            active_image <= 3'd0;
            commit_seen <= 1'b0;
            pixels_received <= 32'd0;
            pixels_written <= 32'd0;
            stall_count <= 32'd0;
            wr_ptr <= {MEM_PTR_W{1'b0}};
            rd_ptr <= {MEM_PTR_W{1'b0}};
            fifo_count <= {(PTR_WIDTH+1){1'b0}};
            burst_active <= 1'b0;
            burst_remaining <= 0;
            burst_first <= 1'b0;
            wr_first_q <= 1'b0;
            wr_prev_addr <= {ADDR_WIDTH{1'b0}};
            load_done <= 1'b0;
            image_complete <= 4'd0;
            memory_error <= ERR_NONE;
            app_wr_en <= 1'b0;
            app_wr_mask <= 4'b0000;
            rd_seen <= 1'b0;
        end else begin
            load_done <= 1'b0;
            app_wr_en <= 1'b0;
            if (app_wr_en)
                wr_prev_addr <= app_wr_addr;

            if (load_start && !active) begin
                active <= 1'b1;
                active_image <= image_index;
                commit_seen <= 1'b0;
                pixels_received <= 32'd0;
                pixels_written <= 32'd0;
                stall_count <= 32'd0;
                wr_ptr <= {MEM_PTR_W{1'b0}};
                rd_ptr <= {MEM_PTR_W{1'b0}};
                fifo_count <= {(PTR_WIDTH+1){1'b0}};
                burst_active <= 1'b0;
                burst_remaining <= 0;
                memory_error <= ERR_NONE;
                case (image_index)
                    3'd0: image_complete[0] <= 1'b0;
                    3'd1: image_complete[1] <= 1'b0;
                    3'd2: image_complete[2] <= 1'b0;
                    3'd3: image_complete[3] <= 1'b0;
                    default: ;
                endcase
            end

            if (active) begin
                if (decode_error != 0) begin
                    fail_load(ERR_DECODE);
                end else if (pixel_valid && pixels_received >= IMAGE_WORDS) begin
                    fail_load(ERR_PIXEL_COUNT);
                end else if (pixel_valid && !push_allowed) begin
                    fail_load(ERR_FIFO_OVERFLOW);
                end else if (wr_addr_bad) begin
                    fail_load(ERR_BURST_ALIGN);
                end else if (s5_bad) begin
                    fail_load(ERR_SLOT5_RANGE);
                end else begin
                    if (start_burst) begin
                        burst_active <= 1'b1;
                        burst_first <= 1'b1;
                        burst_remaining <= next_burst_words;
                    end

                    if (push_allowed) begin
                        wr_ptr <= wr_ptr + 1'b1;
                        pixels_received <= pixels_received + 1'b1;
                    end

                    if (pop_allowed) begin
                        app_wr_en <= 1'b1;
                        rd_seen <= 1'b1;
                        wr_first_q <= burst_first;
                        burst_first <= 1'b0;
                        app_wr_mask <= 4'b0000;
                        rd_ptr <= rd_ptr + 1'b1;
                        pixels_written <= pixels_written + 1'b1;
                        stall_count <= 32'd0;
                        if (burst_remaining == 1) begin
                            burst_active <= 1'b0;
                            burst_remaining <= 0;
                        end else begin
                            burst_remaining <= burst_remaining - 1'b1;
                        end
                    end else if (fifo_count != 0 &&
                                 (commit_seen || fifo_count >= EFFECTIVE_BURST)) begin
                        if (stall_count == STALL_TIMEOUT)
                            fail_load(ERR_WRITE_STALL);
                        else
                            stall_count <= stall_count + 1'b1;
                    end else begin
                        stall_count <= 32'd0;
                    end

                    case ({push_allowed, pop_allowed})
                        2'b10: fifo_count <= fifo_count + 1'b1;
                        2'b01: fifo_count <= fifo_count - 1'b1;
                        default: fifo_count <= fifo_count;
                    endcase

                    if (frame_commit)
                        commit_seen <= 1'b1;

                    if (commit_seen && fifo_count == 0 && !pop_allowed &&
                        !burst_active) begin
                        if (pixels_received != IMAGE_WORDS || pixels_written != IMAGE_WORDS) begin
                            fail_load(ERR_SHORT_FRAME);
                        end else begin
                            case (active_image)
                                3'd0: image_complete[0] <= 1'b1;
                                3'd1: image_complete[1] <= 1'b1;
                                3'd2: image_complete[2] <= 1'b1;
                                3'd3: image_complete[3] <= 1'b1;
                                default: ;
                            endcase
                            active <= 1'b0;
                            load_done <= 1'b1;
                        end
                    end
                end
            end else if (pixel_valid) begin
                memory_error <= ERR_NOT_ACTIVE;
            end
        end
    end

    // queue storage: reset-free, simple dual port, registered read with enable
    always @(posedge clk) begin
        if (push_fire) begin
            fifo_mem[wr_ptr] <= pixel_rgb;
            addr_mem[wr_ptr] <= bank_base(active_image) + pixel_word_offset;
        end
        if (pop_fire) begin
            rd_data_q <= fifo_mem[rd_ptr];
            rd_addr_q <= addr_mem[rd_ptr];
        end
    end
    assign app_wr_data = rd_seen ? {8'h00, rd_data_q} : 32'd0;
    assign app_wr_addr = rd_seen ? rd_addr_q : {ADDR_WIDTH{1'b0}};
endmodule
