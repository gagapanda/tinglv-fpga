`timescale 1ns/1ps

module promax_scale_line_buffer #(
    parameter integer DEPTH = 640,
    parameter integer ADDRESS_WIDTH = 10
) (
    input  wire                     clk,
    input  wire                     write_enable,
    input  wire [ADDRESS_WIDTH-1:0] write_address,
    input  wire [26:0]              write_data,
    input  wire                     read_enable,
    input  wire [ADDRESS_WIDTH-1:0] read_address,
    output reg  [26:0]              read_data
);
    reg [26:0] memory [0:DEPTH-1] /* fehdl force_ram=1, ram_style="bram" */;

    always @(posedge clk) begin
        if (write_enable)
            memory[write_address] <= write_data;
        if (read_enable)
            read_data <= memory[read_address];
    end
endmodule

// 任务11-S8 S8-Z: three 4:3 source sizes, all stored as EXPECTED_WIDTH x EXPECTED_HEIGHT in SDRAM.
//   W x H        : direct (S7 path, cycle-identical outputs);
//   2W x 2H      : 2 x 2 mean (the inherited ALLOW_2X_SOURCE branch, paced by the file bytes);
//   W/2 x H/2    : 2x bilinear up (ALLOW_HALF_SOURCE). Source rows go into a three-row ring in the line
//                  buffer; when a source row is complete a generator writes the output rows that need it,
//                  each row whole and in column order (the loader's bursts must be contiguous), paced by
//                  pixel_room. Output (2Y + i, 2X + j) = mean of the source pixels (Y .. Y + i, X .. X + j)
//                  with the last row / column repeated, rounded half up: even/even = source, even/odd and
//                  odd/even = (a + b + 1) >> 1, odd/odd = (a + b + c + d + 2) >> 2.
//                  A source row completing while the generator is still busy is ERR_SCALE (never expected:
//                  one source row takes >= 2 SD sectors, the generator <= 3 x 640 x 5 clocks + back-pressure).
module bmp24_decoder #(
    parameter integer EXPECTED_WIDTH = 640,
    parameter integer EXPECTED_HEIGHT = 480,
    parameter integer ALLOW_2X_SOURCE = 0,
    parameter integer ALLOW_HALF_SOURCE = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    // the loader can take one more pixel (used by the W/2 x H/2 generator only)
    input  wire        pixel_room,
    input  wire        file_start,
    input  wire [31:0] file_size,
    input  wire        file_valid,
    input  wire [7:0]  file_byte,
    input  wire [31:0] file_byte_offset,
    input  wire        file_end,
    input  wire [7:0]  upstream_error,
    output reg         header_accepted,
    output reg         pixel_valid,
    output reg  [23:0] pixel_rgb,
    output reg  [15:0] pixel_x,
    output reg  [15:0] pixel_y,
    output reg         frame_commit,
    output reg         bmp_done,
    output reg  [7:0]  bmp_error,
    output reg         top_down,
    output reg  [31:0] pixel_offset,
    output reg  [31:0] row_stride,
    output wire        source_scale_2x,
    output wire        source_scale_half
);
    localparam ERR_NONE        = 8'h00;
    localparam ERR_SIGNATURE   = 8'h31;
    localparam ERR_DIMENSIONS  = 8'h32;
    localparam ERR_PLANES      = 8'h33;
    localparam ERR_BPP         = 8'h34;
    localparam ERR_COMPRESSION = 8'h35;
    localparam ERR_OFFSET      = 8'h36;
    localparam ERR_TRUNCATED   = 8'h37;
    localparam ERR_UPSTREAM    = 8'h38;
    localparam ERR_SCALE       = 8'h39;
    localparam integer BASE_ROW_STRIDE = ((EXPECTED_WIDTH * 3 + 3) / 4) * 4;
    localparam integer DOUBLE_ROW_STRIDE = ((EXPECTED_WIDTH * 6 + 3) / 4) * 4;
    localparam integer BASE_DATA_BYTES = BASE_ROW_STRIDE * EXPECTED_HEIGHT;
    localparam integer DOUBLE_DATA_BYTES = DOUBLE_ROW_STRIDE * EXPECTED_HEIGHT * 2;
    localparam integer HALF_W = EXPECTED_WIDTH / 2;
    localparam integer HALF_H = EXPECTED_HEIGHT / 2;
    localparam integer HALF_ROW_STRIDE = ((HALF_W * 3 + 3) / 4) * 4;
    localparam integer HALF_DATA_BYTES = HALF_ROW_STRIDE * HALF_H;
    localparam [8:0] LAST_Y = EXPECTED_HEIGHT - 1;
    localparam integer LB_DEPTH = (ALLOW_HALF_SOURCE != 0) ? 1024 : EXPECTED_WIDTH;

    reg [7:0] header [0:53];
    reg decode_enabled;
    // 任务11-S8: the counters are kept at the widths their values can reach (byte_in_row <= 3839, physical_row
    // <= 960, pixels_received <= 307200, x_count <= 1280) and read zero-extended, so every value is the S7 one
    reg [11:0] bir_r;
    reg [10:0] prow_r;
    reg [18:0] prx_r;
    wire [31:0] byte_in_row = {20'd0, bir_r};
    wire [31:0] physical_row = {21'd0, prow_r};
    wire [31:0] pixels_received = {13'd0, prx_r};
    reg [1:0] channel_phase;
    reg [7:0] blue_hold;
    reg [7:0] green_hold;
    reg [10:0] xc_r;
    wire [15:0] x_count = {5'd0, xc_r};
    reg [31:0] source_width;
    reg [31:0] source_height;
    reg source_is_2x;
    reg source_is_half;
    reg [11:0] row_bytes;                  // source_width * 3 of the accepted mode
    reg [7:0] pair_red;
    reg [7:0] pair_green;
    reg [7:0] pair_blue;
    wire row_pair_write_enable;
    wire row_pair_read_enable;
    wire [9:0] row_pair_address;
    wire [26:0] row_pair_write_data;
    wire [26:0] row_pair_read_data;
    reg signature_ok_q;
    reg signed [31:0] parsed_height_q;
    reg [31:0] absolute_height_q;
    reg [31:0] parsed_width_q;
    reg [31:0] parsed_offset_q;
    reg [31:0] parsed_stride_q;
    reg [31:0] required_bytes_q;
    reg [31:0] required_end_q;
    reg [31:0] dib_size_q;
    reg [31:0] header_file_size_q;
    reg [15:0] planes_q;
    reg [15:0] bpp_q;
    reg [31:0] compression_q;

    // ---- W/2 x H/2 up-scaler state
    reg [1:0]  wslot;                      // ring slot of the source row being received
    reg [1:0]  pslot;                      // ring slot of the previous source row
    reg        g_busy;
    reg [1:0]  g_row;                      // 0 between (prev, cur), 1 own (cur), 2 repeated last row
    reg [9:0]  g_c;                        // output column
    reg [2:0]  g_s;                        // 0 wait for room, 1..4 reads, 5 output
    reg [9:0]  g_pb, g_cb;                 // ring bases of the previous / current source row
    reg [8:0]  g_y_btw, g_y_own;
    reg        g_rep;                      // this job also writes the repeated last output row
    reg [9:0]  acc_r, acc_g, acc_b;
    reg        end_pend;                   // file_end seen while the generator still had rows to write
    reg [7:0]  end_uerr;
    wire       half_byte = file_valid && decode_enabled && file_byte_offset >= pixel_offset &&
                           physical_row < source_height && source_is_half;
    wire       half_row_end = half_byte && byte_in_row == row_stride - 1'b1;
    wire [8:0] half_y = top_down ? physical_row[8:0] : HALF_H - 1 - physical_row[8:0];
    wire [8:0] g_x0 = g_c[9:1];
    wire [8:0] g_x1 = (g_c[0] && g_x0 != HALF_W - 1) ? g_x0 + 1'b1 : g_x0;
    wire [9:0] g_rp = (g_row == 2'd0) ? g_pb : g_cb;       // the upper row: prev for between rows
    // reads 1..4: (upper, x0), (cur, x0), (upper, x1), (cur, x1) - one adder
    wire [9:0] g_addr = (g_s[0] ? g_rp : g_cb) + ((g_s <= 3'd2) ? g_x0 : g_x1);
    wire       g_re = g_busy && g_s >= 3'd1 && g_s <= 3'd4;
    wire [9:0] g_sum_r = acc_r + row_pair_read_data[25:18];
    wire [9:0] g_sum_g = acc_g + row_pair_read_data[16:9];
    wire [9:0] g_sum_b = acc_b + row_pair_read_data[7:0];
    wire [9:0] g_out_r = g_sum_r + 10'd2;
    wire [9:0] g_out_g = g_sum_g + 10'd2;
    wire [9:0] g_out_b = g_sum_b + 10'd2;

    function [9:0] slot_base;
        input [1:0] slot;
        slot_base = (slot == 2'd0) ? 10'd0 : (slot == 2'd1) ? HALF_W : 2 * HALF_W;
    endfunction

    wire       pair_we = file_valid && decode_enabled &&
                         file_byte_offset >= pixel_offset &&
                         physical_row < source_height &&
                         byte_in_row < row_bytes &&
                         channel_phase == 2'd2 && source_is_2x &&
                         !physical_row[0] && x_count[0];
    wire       pair_re = file_valid && decode_enabled &&
                         file_byte_offset >= pixel_offset &&
                         physical_row < source_height &&
                         byte_in_row < row_bytes &&
                         channel_phase == 2'd0 && source_is_2x &&
                         physical_row[0] && !x_count[0];
    wire       half_we = half_byte && byte_in_row < row_bytes && channel_phase == 2'd2;

    assign source_scale_2x = source_is_2x;
    assign source_scale_half = source_is_half;
    assign row_pair_address = x_count[10:1];
    assign row_pair_write_data = source_is_half ?
        {1'b0, file_byte, 1'b0, green_hold, 1'b0, blue_hold} : {
        {1'b0, pair_red} + {1'b0, file_byte},
        {1'b0, pair_green} + {1'b0, green_hold},
        {1'b0, pair_blue} + {1'b0, blue_hold}
    };
    assign row_pair_write_enable = pair_we || (ALLOW_HALF_SOURCE != 0 && half_we);
    assign row_pair_read_enable = pair_re || (ALLOW_HALF_SOURCE != 0 && g_re);
    wire [9:0] lb_waddr = source_is_half ? slot_base(wslot) + x_count[9:0] : row_pair_address;
    wire [9:0] lb_raddr = source_is_half ? g_addr : row_pair_address;

    promax_scale_line_buffer #(
        .DEPTH(LB_DEPTH),
        .ADDRESS_WIDTH(10)
    ) u_scale_line_buffer (
        .clk(clk),
        .write_enable(row_pair_write_enable),
        .write_address(lb_waddr),
        .write_data(row_pair_write_data),
        .read_enable(row_pair_read_enable),
        .read_address(lb_raddr),
        .read_data(row_pair_read_data)
    );

    function [7:0] average_four;
        input [8:0] first_row_pair;
        input [7:0] second_row_first;
        input [7:0] second_row_second;
        reg [9:0] total;
        begin
            total = {1'b0, first_row_pair} +
                    {2'b00, second_row_first} +
                    {2'b00, second_row_second} + 10'd2;
            average_four = total[9:2];
        end
    endfunction

    function [15:0] le16;
        input integer offset;
        begin
            le16 = {header[offset+1], header[offset]};
        end
    endfunction

    function [31:0] le32;
        input integer offset;
        begin
            le32 = {header[offset+3], header[offset+2], header[offset+1], header[offset]};
        end
    endfunction

    task validate_header;
        begin
            if (!signature_ok_q) begin
                bmp_error <= ERR_SIGNATURE;
                decode_enabled <= 1'b0;
            end else if (!((parsed_width_q == EXPECTED_WIDTH &&
                            absolute_height_q == EXPECTED_HEIGHT) ||
                           (ALLOW_2X_SOURCE != 0 &&
                            parsed_width_q == EXPECTED_WIDTH*2 &&
                            absolute_height_q == EXPECTED_HEIGHT*2) ||
                           (ALLOW_HALF_SOURCE != 0 &&
                            parsed_width_q == HALF_W &&
                            absolute_height_q == HALF_H)) ||
                         dib_size_q < 40) begin
                bmp_error <= ERR_DIMENSIONS;
                decode_enabled <= 1'b0;
            end else if (planes_q != 1) begin
                bmp_error <= ERR_PLANES;
                decode_enabled <= 1'b0;
            end else if (bpp_q != 24) begin
                bmp_error <= ERR_BPP;
                decode_enabled <= 1'b0;
            end else if (compression_q != 0) begin
                bmp_error <= ERR_COMPRESSION;
                decode_enabled <= 1'b0;
            end else if (parsed_offset_q < 54 || parsed_offset_q >= file_size) begin
                bmp_error <= ERR_OFFSET;
                decode_enabled <= 1'b0;
            end else if (required_end_q > file_size ||
                         header_file_size_q < required_end_q ||
                         header_file_size_q > file_size) begin
                bmp_error <= ERR_TRUNCATED;
                decode_enabled <= 1'b0;
            end else begin
                header_accepted <= 1'b1;
                decode_enabled <= 1'b1;
                top_down <= parsed_height_q[31];
                pixel_offset <= parsed_offset_q;
                row_stride <= parsed_stride_q;
                source_width <= parsed_width_q;
                source_height <= absolute_height_q;
                source_is_2x <= (parsed_width_q == EXPECTED_WIDTH*2);
                source_is_half <= (ALLOW_HALF_SOURCE != 0 && parsed_width_q == HALF_W);
                row_bytes <= (parsed_width_q == EXPECTED_WIDTH*2) ? EXPECTED_WIDTH * 6 :
                             (parsed_width_q == HALF_W) ? HALF_W * 3 : EXPECTED_WIDTH * 3;
            end
        end
    endtask

    // the inherited file_end decision (at file_end, or deferred until the up-scaler has written its rows)
    task finish_file;
        input [7:0] uerr;
        begin
            bmp_done <= 1'b1;
            if (uerr != 0) begin
                bmp_error <= ERR_UPSTREAM;
            end else if (bmp_error == ERR_NONE && header_accepted &&
                         pixels_received == EXPECTED_WIDTH * EXPECTED_HEIGHT) begin
                frame_commit <= 1'b1;
            end else if (bmp_error == ERR_NONE) begin
                bmp_error <= ERR_TRUNCATED;
            end
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            header_accepted <= 1'b0;
            pixel_valid <= 1'b0;
            pixel_rgb <= 24'd0;
            pixel_x <= 16'd0;
            pixel_y <= 16'd0;
            frame_commit <= 1'b0;
            bmp_done <= 1'b0;
            bmp_error <= ERR_NONE;
            top_down <= 1'b0;
            pixel_offset <= 32'd0;
            row_stride <= 32'd0;
            decode_enabled <= 1'b0;
            bir_r <= 12'd0;
            prow_r <= 11'd0;
            prx_r <= 19'd0;
            channel_phase <= 2'd0;
            blue_hold <= 8'd0;
            green_hold <= 8'd0;
            xc_r <= 11'd0;
            source_width <= EXPECTED_WIDTH;
            source_height <= EXPECTED_HEIGHT;
            source_is_2x <= 1'b0;
            source_is_half <= 1'b0;
            row_bytes <= EXPECTED_WIDTH * 3;
            wslot <= 2'd0;
            pslot <= 2'd0;
            g_busy <= 1'b0;
            g_row <= 2'd0;
            g_c <= 10'd0;
            g_s <= 3'd0;
            end_pend <= 1'b0;
            end_uerr <= 8'd0;
            pair_red <= 8'd0;
            pair_green <= 8'd0;
            pair_blue <= 8'd0;
            signature_ok_q <= 1'b0;
            parsed_height_q <= 32'sd0;
            absolute_height_q <= 32'd0;
            parsed_width_q <= 32'd0;
            parsed_offset_q <= 32'd0;
            parsed_stride_q <= 32'd0;
            required_bytes_q <= 32'd0;
            required_end_q <= 32'd0;
            dib_size_q <= 32'd0;
            header_file_size_q <= 32'd0;
            planes_q <= 16'd0;
            bpp_q <= 16'd0;
            compression_q <= 32'd0;
            g_pb <= 10'd0;
            g_cb <= 10'd0;
            g_y_btw <= 9'd0;
            g_y_own <= 9'd0;
            g_rep <= 1'b0;
            acc_r <= 10'd0;
            acc_g <= 10'd0;
            acc_b <= 10'd0;
        end else begin
            pixel_valid <= 1'b0;
            frame_commit <= 1'b0;
            bmp_done <= 1'b0;

            if (file_start) begin
                header_accepted <= 1'b0;
                bmp_error <= ERR_NONE;
                top_down <= 1'b0;
                pixel_offset <= 32'd0;
                row_stride <= 32'd0;
                decode_enabled <= 1'b0;
                bir_r <= 12'd0;
                prow_r <= 11'd0;
                prx_r <= 19'd0;
                channel_phase <= 2'd0;
                xc_r <= 11'd0;
                source_width <= EXPECTED_WIDTH;
                source_height <= EXPECTED_HEIGHT;
                source_is_2x <= 1'b0;
                source_is_half <= 1'b0;
                row_bytes <= EXPECTED_WIDTH * 3;
                wslot <= 2'd0;
                pslot <= 2'd0;
                g_busy <= 1'b0;
                g_row <= 2'd0;
                g_c <= 10'd0;
                g_s <= 3'd0;
                end_pend <= 1'b0;
                end_uerr <= 8'd0;
                pair_red <= 8'd0;
                pair_green <= 8'd0;
                pair_blue <= 8'd0;
                signature_ok_q <= 1'b0;
                parsed_height_q <= 32'sd0;
                absolute_height_q <= 32'd0;
                parsed_width_q <= 32'd0;
                parsed_offset_q <= 32'd0;
                parsed_stride_q <= 32'd0;
                required_bytes_q <= 32'd0;
                required_end_q <= 32'd0;
                dib_size_q <= 32'd0;
                header_file_size_q <= 32'd0;
                planes_q <= 16'd0;
                bpp_q <= 16'd0;
                compression_q <= 32'd0;
            end

            if (file_valid && file_byte_offset < 54)
                header[file_byte_offset] <= file_byte;

            if (file_valid && file_byte_offset == 2)
                signature_ok_q <= (header[0] == "B" && header[1] == "M");

            if (file_valid && file_byte_offset == 40) begin
                parsed_height_q <= le32(22);
                parsed_width_q <= le32(18);
                parsed_offset_q <= le32(10);
                dib_size_q <= le32(14);
                header_file_size_q <= le32(2);
                planes_q <= le16(26);
                bpp_q <= le16(28);
                compression_q <= le32(30);
            end

            if (file_valid && file_byte_offset == 41) begin
                absolute_height_q <= parsed_height_q[31] ?
                                     (~parsed_height_q + 1'b1) : parsed_height_q;
                if (parsed_width_q == EXPECTED_WIDTH) begin
                    parsed_stride_q <= BASE_ROW_STRIDE;
                    required_bytes_q <= BASE_DATA_BYTES;
                end else if (ALLOW_HALF_SOURCE != 0 && parsed_width_q == HALF_W) begin
                    parsed_stride_q <= HALF_ROW_STRIDE;
                    required_bytes_q <= HALF_DATA_BYTES;
                end else begin
                    parsed_stride_q <= DOUBLE_ROW_STRIDE;
                    required_bytes_q <= DOUBLE_DATA_BYTES;
                end
            end

            if (file_valid && file_byte_offset == 42)
                required_end_q <= parsed_offset_q + required_bytes_q;

            if (file_valid && file_byte_offset == 52)
                validate_header();

            if (file_valid && decode_enabled && file_byte_offset >= pixel_offset &&
                physical_row < source_height) begin
                if (byte_in_row < row_bytes) begin
                    case (channel_phase)
                        2'd0: begin
                            blue_hold <= file_byte;
                            channel_phase <= 2'd1;
                        end
                        2'd1: begin
                            green_hold <= file_byte;
                            channel_phase <= 2'd2;
                        end
                        default: begin
                            if (source_is_half) begin
                                // stored in the ring by half_we; the generator writes the output
                            end else if (!source_is_2x) begin
                                pixel_valid <= 1'b1;
                                pixel_rgb <= {file_byte, green_hold, blue_hold};
                                pixel_x <= x_count;
                                if (top_down)
                                    pixel_y <= physical_row[15:0];
                                else
                                    pixel_y <= EXPECTED_HEIGHT - 1 - physical_row[15:0];
                                prx_r <= prx_r + 1'b1;
                            end else if (!x_count[0]) begin
                                pair_red <= file_byte;
                                pair_green <= green_hold;
                                pair_blue <= blue_hold;
                            end else if (physical_row[0]) begin
                                pixel_valid <= 1'b1;
                                pixel_rgb <= {
                                    average_four(row_pair_read_data[26:18], pair_red, file_byte),
                                    average_four(row_pair_read_data[17:9], pair_green, green_hold),
                                    average_four(row_pair_read_data[8:0], pair_blue, blue_hold)
                                };
                                pixel_x <= x_count >> 1;
                                if (top_down)
                                    pixel_y <= physical_row[15:1];
                                else
                                    pixel_y <= EXPECTED_HEIGHT - 1 - physical_row[15:1];
                                prx_r <= prx_r + 1'b1;
                            end
                            xc_r <= xc_r + 1'b1;
                            channel_phase <= 2'd0;
                        end
                    endcase
                end

                if (byte_in_row == row_stride - 1'b1) begin
                    bir_r <= 12'd0;
                    prow_r <= prow_r + 1'b1;
                    channel_phase <= 2'd0;
                    xc_r <= 11'd0;
                    if (ALLOW_HALF_SOURCE != 0 && source_is_half) begin
                        if (g_busy) begin
                            bmp_error <= ERR_SCALE;
                            decode_enabled <= 1'b0;
                            g_busy <= 1'b0;            // no pixel after the error (the loader has stopped)
                        end else begin
                            g_busy <= 1'b1;
                            g_row <= (physical_row == 0) ? 2'd1 : 2'd0;
                            g_c <= 10'd0;
                            g_s <= 3'd0;
                            g_pb <= slot_base(pslot);
                            g_cb <= slot_base(wslot);
                            g_y_own <= {half_y[7:0], 1'b0};
                            g_y_btw <= top_down ? {half_y[7:0], 1'b0} - 1'b1 : {half_y[7:0], 1'b1};
                            g_rep <= top_down ? (physical_row == HALF_H - 1) : (physical_row == 0);
                        end
                        pslot <= wslot;
                        wslot <= (wslot == 2'd2) ? 2'd0 : wslot + 1'b1;
                    end
                end else begin
                    bir_r <= bir_r + 1'b1;
                end
            end

            // ---- W/2 x H/2 generator: one output pixel = 4 ring reads (upper x0, cur x0, upper x1, cur x1)
            if (ALLOW_HALF_SOURCE != 0 && g_busy && bmp_error != ERR_NONE) begin
                g_busy <= 1'b0;
            end else if (ALLOW_HALF_SOURCE != 0 && g_busy) begin
                case (g_s)
                    3'd0: if (pixel_room) g_s <= 3'd1;
                    3'd1: g_s <= 3'd2;
                    3'd2: begin
                        acc_r <= {2'b00, row_pair_read_data[25:18]};
                        acc_g <= {2'b00, row_pair_read_data[16:9]};
                        acc_b <= {2'b00, row_pair_read_data[7:0]};
                        g_s <= 3'd3;
                    end
                    3'd3, 3'd4: begin
                        acc_r <= g_sum_r;
                        acc_g <= g_sum_g;
                        acc_b <= g_sum_b;
                        g_s <= g_s + 1'b1;
                    end
                    default: begin
                        pixel_valid <= 1'b1;
                        pixel_rgb <= {g_out_r[9:2], g_out_g[9:2], g_out_b[9:2]};
                        pixel_x <= {6'd0, g_c};
                        pixel_y <= {7'd0, (g_row == 2'd0) ? g_y_btw :
                                          (g_row == 2'd1) ? g_y_own : LAST_Y};
                        prx_r <= prx_r + 1'b1;
                        g_s <= 3'd0;
                        if (g_c == EXPECTED_WIDTH - 1) begin
                            g_c <= 10'd0;
                            if (g_row == 2'd0)
                                g_row <= 2'd1;
                            else if (g_row == 2'd1 && g_rep)
                                g_row <= 2'd2;
                            else
                                g_busy <= 1'b0;
                        end else begin
                            g_c <= g_c + 1'b1;
                        end
                    end
                endcase
            end

            if (file_end) begin
                decode_enabled <= 1'b0;
                if (ALLOW_HALF_SOURCE != 0 && source_is_half && (g_busy || half_row_end)) begin
                    end_pend <= 1'b1;
                    end_uerr <= upstream_error;
                end else begin
                    finish_file(upstream_error);
                end
            end else if (end_pend && !g_busy) begin
                end_pend <= 1'b0;
                finish_file(end_uerr);
            end
        end
    end
endmodule
