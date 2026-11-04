`timescale 1ns/1ps

// Board A side of board-link protocol V5 (SPI master, video_clk 25 MHz domain).
// 任务10-S7 (实施契约-修订2 §1): A->B byte 22 = source identity of the block (00 synth, 0x80 | n clip n; pcm_src of
// each sample), latched per block with its epoch / cause: the source of sample 0; a change inside the block gives
// the source of the last sample and cause bit 2 (hard, i.e. 0x84 or more): the block is not usable. Byte 23 =
// A_CAP (capabilities: bit0 S7 glyph set, bit1 recordings, bit2 S8 review glyphs, bit3 S8 keypad page glyphs, bit4 b9 demo / follow glyphs, bit5 e20 L4 layout + 24 px glyphs). An S6 B ignores both bytes (only in the CRC).
// 任务08-S4: from the S3 link4_master_a.v. V5 changes (任务08-S4/文档/S4接口增量.md): version byte 05 both
// ways (a reply with another version is not valid: no command, no payload, counted as a bad reply); command
// 01 NEXT (152 = direction) is rejected here as before (81 / 82 / 83) or handed to scene_ctl5 (nx_cmd), whose
// status (02 only when this NEXT's own goto commits, 84 / 85 / 88) comes back on scn_st_* like SCENE; the S3
// rule "any picture commit completes a NEXT" is removed. cmd_any = a new command of any code (one clock).
// 任务08-S1: from the V3 link3_master_a.v (任务08-S0 = src7). V4 changes (任务08-S1/文档/双板链路协议V4.md):
// version byte 04 both ways; command 04 SCENE goes to the scene control (scn_cmd, parameters
// on src_par0 / src_par1 / src_par_fa[15:8]) and its status comes back on scn_st_*; A bytes
// 165 / 166 / 167 = scene byte, front UI generation, UI format errors (snapshot at the frame
// start like bytes 152-164; byte 152 bits 6 / 7 come with src_flags). The V3 description
// below applies otherwise.
// V3 (任务07开发/文档/双板链路协议V3.md): frames 170 bytes both ways, version 03, CRC of
// bytes 2..167 at 168-169; block cause byte 21 = OR of the cause bits of all 64 samples
// (index 0..63, bit7 = any); A bytes 152-167 = source status snapshot (src_* inputs,
// execution sample index / epoch captured here on exec_pulse); B bytes 152-157 = command
// parameters. Command codes: 01 NEXT (as V1), 02 SOURCE / 03 RELEASE_LOCAL / other ->
// src_cmd pulse to the source control, whose status (st_we) becomes the command status.
// The V2 description below applies otherwise.
// V2 = V1 (双板链路协议V1.md: blocks of 64 real HDMI samples, sequence, A status,
// remote NEXT de-duplication, link-down detection) with:
//   A->B frame 154 bytes: 0-19 as V1 with version 02, 20 source epoch of the block's
//     last sample, 21 non-stationary cause bits (OR of the causes of epoch changes on
//     samples 1..63 of the block; bit7 = any), 22-23 reserved 00, 24-151 samples,
//     152-153 CRC-16/CCITT-FALSE of bytes 2..151
//   B->A reply 154 bytes: 0-17 header (16 payload type, 17 payload length), 18-151
//     payload written to the reply RAM page (rp_we / rp_addr / rp_data), 152-153 CRC of
//     2..151. Only a reply whose whole CRC is correct is used: header fields update and
//     a non-empty payload is offered on pl_commit (page / type / length). Pages alternate
//     per frame, so the consumer has a whole frame time to copy the committed page.
module link5_master_a #(
    parameter integer CLK_DIV    = 8,
    parameter [15:0]  SEQ_INIT   = 16'h0000,
    parameter integer MISS_LIMIT = 16,        // bad replies in a row -> link down
    parameter integer GAP_CYCLES = 64,        // CS high time between frames
    parameter [7:0]   A_CAP      = 8'h01      // S7: byte 23 (bit0 S7 glyph set, bit1 recordings)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [7:0]  a_session,
    input  wire        pcm_valid,
    input  wire [15:0] pcm_sample,
    input  wire [7:0]  pcm_epoch,     // source epoch of this sample
    input  wire [7:0]  pcm_cause,     // cause bits of this sample (sonar_synth smp_cause)
    input  wire [7:0]  pcm_src,       // S7: source identity of this sample (00 synth, 0x80 | n clip n)
    input  wire [6:0]  meta,          // {reader_err, auto, bar, loaded, image, audible, audio_on}
    input  wire [1:0]  play_index,
    input  wire        play_commit,
    input  wire        tst_repeat,    // test hook: send the previous block again (tie 0)
    input  wire        tst_skip,      // test hook: drop the oldest block unsent (tie 0)
    // source control (V3)
    input  wire [7:0]  src_flags,     // A byte 152
    input  wire [7:0]  src_modeb,     // A byte 153
    input  wire [10:0] src_fa,
    input  wire [10:0] src_fb,
    input  wire [7:0]  src_exec_cmd,
    input  wire [7:0]  src_stable_cmd,
    input  wire        exec_pulse,    // the latest source request executed (1 clock after its pcm_valid)
    output reg         src_cmd,       // new SOURCE / RELEASE / unknown command
    output reg         scn_cmd,       // new SCENE command (V4)
    output reg         nx_cmd,        // new NEXT command for the scene control (V5)
    output reg         cmd_any,       // new command of any code (V5)
    output reg  [7:0]  src_cmd_code,
    output reg  [7:0]  src_par0,      // B bytes 152..157
    output reg  [7:0]  src_par1,
    output reg  [15:0] src_par_fa,
    output reg  [15:0] src_par_fb,
    input  wire        src_st_we,
    input  wire [7:0]  src_st_id,
    input  wire [7:0]  src_st_val,
    input  wire        scn_st_we,     // SCENE status (V4)
    input  wire [7:0]  scn_st_id,
    input  wire [7:0]  scn_st_val,
    input  wire [7:0]  a_b165,        // V4 A bytes 165..167
    input  wire [7:0]  a_b166,
    input  wire [7:0]  a_b167,
    output reg         peer_new,      // valid reply from a new B session or after link loss
    output reg  [31:0] exec_n,        // sample index of the latest execution
    output reg  [7:0]  exec_epoch,
    output reg         spi_sclk,
    output reg         spi_mosi,
    output reg         spi_cs_n,
    input  wire        spi_miso,
    output reg         remote_next,
    output reg         link_up,
    output reg  [7:0]  b_session,
    output reg  [15:0] rx_good,
    output reg  [7:0]  rx_bad,
    output reg  [7:0]  cmd_id,
    output reg  [7:0]  cmd_status,
    output reg  [1:0]  cmd_index,
    output reg         overflow_seen,
    output reg  [15:0] frames_sent,
    // reply payload
    output reg         rp_we,
    output reg  [8:0]  rp_addr,       // {page, byte 0..133}
    output reg  [7:0]  rp_data,
    output reg         pl_commit,
    output reg         pl_page,
    output reg  [7:0]  pl_type,
    output reg  [7:0]  pl_len,
    output reg  [7:0]  b_status,      // reply bytes 8 / 14 / 15 of the last valid reply
    output reg  [7:0]  b_ana_status,
    output reg  [7:0]  b_ana_refcnt
);
    localparam integer FRAME_BYTES = 170;
    localparam integer HDR_BYTES   = 18;
    localparam [7:0] ST_NONE = 8'h00, ST_PENDING = 8'h01, ST_DONE = 8'h02,
                     ST_REJ_LOAD = 8'h81, ST_REJ_BAR = 8'h82, ST_REJ_ERR = 8'h83,
                     ST_CANCEL = 8'h84;
    localparam integer DIV_BITS = (CLK_DIV <= 2) ? 1 : $clog2(CLK_DIV);

    // ------------------------------------------------------------ sample FIFO
    reg  [31:0] wr_cnt;               // samples written = index of the next sample
    reg  [25:0] rd_block;             // next block to send
    wire [25:0] wr_blocks = wr_cnt[31:6];
    wire [25:0] pending   = wr_blocks - rd_block;

    reg  [7:0]  raddr;
    wire [15:0] rdata;
    link_ram256x16 u_ram (
        .clk   (clk),
        .we    (pcm_valid),
        .waddr (wr_cnt[7:0]),
        .wdata (pcm_sample),
        .raddr (raddr),
        .rdata (rdata)
    );

    // per-block state: first-sample state, change flag, last image index (4 entries)
    wire [8:0] state_now = {meta, play_index};
    reg  [8:0] cur_first;
    reg        cur_changed;
    reg  [8:0] mf_first [0:3];
    reg        mf_changed [0:3];
    reg  [1:0] mf_last [0:3];
    reg  [7:0]  mf_epoch [0:3];
    reg  [7:0]  mf_cause [0:3];
    reg  [7:0]  mf_src [0:3];         // S7
    reg  [7:0]  cur_cause;
    reg  [7:0]  cur_src;              // S7: source of sample 0
    reg         cur_schg;             // S7: source changed inside the block
    wire        src_chg = cur_schg || pcm_src != cur_src;   // at sample 63 (pcm_valid, wr_cnt[5:0] == 63)

    // ------------------------------------------------------------ frame engine
    localparam [1:0] F_IDLE = 2'd0, F_LEAD = 2'd1, F_RUN = 2'd2, F_TAIL = 2'd3;
    reg [1:0]  fstate;
    reg [15:0] gap_cnt;
    reg [DIV_BITS-1:0] half_cnt;
    reg [1:0]  lead_cnt;
    reg [7:0]  byte_idx;
    reg [2:0]  bit_cnt;
    reg [7:0]  tx_shift;
    reg [7:0]  rx_shift;
    reg [15:0] crc;
    reg [25:0] blk;                   // block in this frame
    reg [25:0] blk_after;             // rd_block after this frame
    reg [1:0]  slot;
    reg        repeat_req, skip_req;

    // header snapshot
    reg [15:0] h_seq;
    reg [31:0] h_first;
    reg [8:0]  h_state;
    reg        h_changed;
    reg [1:0]  h_last;
    reg [7:0]  h_cmd_id, h_cmd_status;
    reg [1:0]  h_cmd_index;
    reg [7:0]  h_bsess, h_rxbad;
    reg [1:0]  h_flags;
    reg [7:0]  h_epoch, h_cause, h_src;
    reg [7:0]  h_sflags, h_smode, h_sexec, h_sstab, h_xep;
    reg [10:0] h_sfa, h_sfb;
    reg [31:0] h_xn;
    reg        cmd_next;              // the current command is a NEXT
    reg        cmd_scn;               // the current command is a SCENE (V4)
    reg [7:0]  h_b165, h_b166, h_b167;
    reg [7:0]  r_par [0:5];
    reg        r_page;

    // reply
    reg [7:0]  r_buf [0:HDR_BYTES-1];
    reg [15:0] r_crc_rx;              // reply bytes 168-169
    reg [7:0]  miss;                  // consecutive bad replies
    reg [15:0] r_crc;
    reg [1:0]  miso_s;

    wire [15:0] crc_next, r_crc_next;

    // sample j of the current block holds bytes 24+2j (high) and 25+2j (low)
    function [5:0] sample_of;
        input [7:0] b;
        sample_of = (b >= 8'd24) ? ((b - 8'd24) >> 1) : 6'd0;
    endfunction

    function [7:0] frame_byte;
        input [7:0] b;
        input [15:0] s;
        begin
            case (b)
                8'd0:  frame_byte = 8'hA5;
                8'd1:  frame_byte = 8'h5A;
                8'd2:  frame_byte = 8'h05;
                8'd3:  frame_byte = 8'h10;
                8'd4:  frame_byte = a_session;
                8'd5:  frame_byte = 8'd64;
                8'd6:  frame_byte = h_seq[15:8];
                8'd7:  frame_byte = h_seq[7:0];
                8'd8:  frame_byte = h_first[31:24];
                8'd9:  frame_byte = h_first[23:16];
                8'd10: frame_byte = h_first[15:8];
                8'd11: frame_byte = h_first[7:0];
                8'd12: frame_byte = {1'b0, h_state[8:2]};
                8'd13: frame_byte = {h_changed, 3'b000, h_last, h_state[1:0]};
                8'd14: frame_byte = h_cmd_id;
                8'd15: frame_byte = h_cmd_status;
                8'd16: frame_byte = {6'd0, h_cmd_index};
                8'd17: frame_byte = h_bsess;
                8'd18: frame_byte = h_rxbad;
                8'd19: frame_byte = {6'd0, h_flags};
                8'd20: frame_byte = h_epoch;
                8'd21: frame_byte = h_cause;
                8'd22: frame_byte = h_src;
                8'd23: frame_byte = A_CAP;
                8'd152: frame_byte = h_sflags;
                8'd153: frame_byte = h_smode;
                8'd154: frame_byte = {5'd0, h_sfa[10:8]};
                8'd155: frame_byte = h_sfa[7:0];
                8'd156: frame_byte = {5'd0, h_sfb[10:8]};
                8'd157: frame_byte = h_sfb[7:0];
                8'd158: frame_byte = h_sexec;
                8'd159: frame_byte = h_xep;
                8'd160: frame_byte = h_xn[31:24];
                8'd161: frame_byte = h_xn[23:16];
                8'd162: frame_byte = h_xn[15:8];
                8'd163: frame_byte = h_xn[7:0];
                8'd164: frame_byte = h_sstab;
                8'd165: frame_byte = h_b165;
                8'd166: frame_byte = h_b166;
                8'd167: frame_byte = h_b167;
                8'd168: frame_byte = crc[15:8];
                8'd169: frame_byte = crc[7:0];
                default: frame_byte = b[0] ? s[7:0] : s[15:8];   // 24..151
            endcase
        end
    endfunction

    wire [7:0] next_byte = frame_byte(byte_idx + 8'd1, rdata);
    link_crc16 u_crc  (.crc_in(crc),   .data(next_byte), .crc_out(crc_next));
    link_crc16 u_rcrc (.crc_in(r_crc), .data({rx_shift[6:0], miso_s[1]}), .crc_out(r_crc_next));

    wire reply_ok = r_buf[0] == 8'h5A && r_buf[1] == 8'hA5 && r_buf[2] == 8'h05 &&
                    r_buf[3] == 8'h20 && r_crc == r_crc_rx;
    wire [7:0] rp_bsess = r_buf[4];
    wire [7:0] rp_cmd_id = r_buf[6];
    wire [7:0] rp_cmd_code = r_buf[7];

    wire loaded  = meta[3];
    wire bar     = meta[4];
    wire rd_err  = meta[6];
    wire playing = loaded && !bar && !rd_err;

    integer k;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            wr_cnt        <= 32'd0;
            rd_block      <= 26'd0;
            cur_first     <= 9'd0;
            cur_changed   <= 1'b0;
            cur_src       <= 8'd0;
            cur_schg      <= 1'b0;
            for (k = 0; k < 4; k = k + 1) begin
                mf_first[k]   <= 9'd0;
                mf_changed[k] <= 1'b0;
                mf_last[k]    <= 2'd0;
                mf_epoch[k]   <= 8'd0;
                mf_cause[k]   <= 8'd0;
                mf_src[k]     <= 8'd0;
            end
            fstate        <= F_IDLE;
            gap_cnt       <= 16'd0;
            half_cnt      <= {DIV_BITS{1'b0}};
            lead_cnt      <= 2'd0;
            byte_idx      <= 8'd0;
            bit_cnt       <= 3'd0;
            tx_shift      <= 8'hFF;
            rx_shift      <= 8'h00;
            crc           <= 16'hFFFF;
            r_crc         <= 16'hFFFF;
            r_crc_rx      <= 16'h0000;
            r_page        <= 1'b0;
            h_epoch       <= 8'd0;
            h_sflags <= 8'd0; h_smode <= 8'd0; h_sexec <= 8'd0; h_sstab <= 8'd0; h_xep <= 8'd0;
            h_sfa <= 11'd0; h_sfb <= 11'd0; h_xn <= 32'd0; cmd_next <= 1'b0; cmd_scn <= 1'b0;
            h_b165 <= 8'd0; h_b166 <= 8'd0; h_b167 <= 8'd0; scn_cmd <= 1'b0; nx_cmd <= 1'b0; cmd_any <= 1'b0;
            for (k = 0; k < 6; k = k + 1) r_par[k] <= 8'd0;
            src_cmd <= 1'b0; src_cmd_code <= 8'd0; src_par0 <= 8'd0; src_par1 <= 8'd0;
            src_par_fa <= 16'd0; src_par_fb <= 16'd0; peer_new <= 1'b0; exec_n <= 32'd0; exec_epoch <= 8'd0;
            h_cause       <= 8'd0;
            h_src         <= 8'd0;
            cur_cause     <= 8'd0;
            rp_we         <= 1'b0;
            rp_addr       <= 9'd0;
            rp_data       <= 8'd0;
            pl_commit     <= 1'b0;
            pl_page       <= 1'b0;
            pl_type       <= 8'd0;
            pl_len        <= 8'd0;
            b_status      <= 8'd0;
            b_ana_status  <= 8'd0;
            b_ana_refcnt  <= 8'd0;
            blk                     <= 26'd0;
            blk_after     <= 26'd0;
            slot          <= 2'd0;
            raddr         <= 8'd0;
            repeat_req    <= 1'b0;
            skip_req      <= 1'b0;
            h_seq         <= 16'd0;
            h_first       <= 32'd0;
            h_state       <= 9'd0;
            h_changed     <= 1'b0;
            h_last        <= 2'd0;
            h_cmd_id      <= 8'd0;
            h_cmd_status  <= 8'd0;
            h_cmd_index   <= 2'd0;
            h_bsess       <= 8'd0;
            h_rxbad       <= 8'd0;
            h_flags       <= 2'd0;
            for (k = 0; k < HDR_BYTES; k = k + 1)
                r_buf[k] <= 8'h00;
            miso_s        <= 2'b11;
            spi_sclk      <= 1'b0;
            spi_mosi      <= 1'b1;
            spi_cs_n      <= 1'b1;
            remote_next   <= 1'b0;
            link_up       <= 1'b0;
            b_session     <= 8'd0;
            rx_good       <= 16'd0;
            rx_bad        <= 8'd0;
            cmd_id        <= 8'd0;
            cmd_status    <= ST_NONE;
            cmd_index     <= 2'd0;
            overflow_seen <= 1'b0;
            frames_sent   <= 16'd0;
            miss          <= 8'd0;
        end else begin
            miso_s      <= {miso_s[0], spi_miso};
            remote_next <= 1'b0;
            src_cmd     <= 1'b0;
            scn_cmd     <= 1'b0;
            nx_cmd      <= 1'b0;
            cmd_any     <= 1'b0;
            peer_new    <= 1'b0;
            rp_we       <= 1'b0;
            // execution sample index: exec_pulse is one clock after that sample's pcm_valid
            if (exec_pulse) begin
                exec_n     <= wr_cnt - 32'd1;
                exec_epoch <= pcm_epoch;
            end
            if (src_st_we && src_st_id == cmd_id && !cmd_next && !cmd_scn)
                cmd_status <= src_st_val;
            if (scn_st_we && scn_st_id == cmd_id && (cmd_scn || cmd_next)) begin
                cmd_status <= scn_st_val;
                if (cmd_next) cmd_index <= play_index;   // the picture this NEXT committed (02)
            end
            pl_commit   <= 1'b0;
            if (tst_repeat) repeat_req <= 1'b1;
            if (tst_skip)   skip_req   <= 1'b1;

            // ---- sample FIFO write and per-block state
            if (pcm_valid) begin
                wr_cnt <= wr_cnt + 1'b1;
                if (wr_cnt[5:0] == 6'd0) begin
                    cur_first   <= state_now;
                    cur_changed <= 1'b0;
                    cur_cause   <= pcm_cause;         // V3: sample 0 counts (all 64 samples)
                    cur_src     <= pcm_src;
                    cur_schg    <= 1'b0;
                end else begin
                    if (state_now != cur_first)
                        cur_changed <= 1'b1;
                    cur_cause <= cur_cause | pcm_cause;
                    if (pcm_src != cur_src)
                        cur_schg <= 1'b1;
                end
                if (wr_cnt[5:0] == 6'd63) begin
                    mf_first[wr_cnt[7:6]]   <= cur_first;
                    mf_changed[wr_cnt[7:6]] <= cur_changed || (state_now != cur_first);
                    mf_last[wr_cnt[7:6]]    <= play_index;
                    mf_epoch[wr_cnt[7:6]]   <= pcm_epoch;
                    mf_cause[wr_cnt[7:6]]   <= ((cur_cause | pcm_cause) != 8'd0 || src_chg) ?
                                               ((cur_cause | pcm_cause) | {5'b10000, src_chg, 2'b00}) : 8'h00;
                    mf_src[wr_cnt[7:6]]     <= pcm_src;
                end
            end


            case (fstate)
                F_IDLE: begin
                    spi_cs_n <= 1'b1;
                    spi_sclk <= 1'b0;
                    if (gap_cnt != GAP_CYCLES)
                        gap_cnt <= gap_cnt + 1'b1;
                    else if (skip_req && pending != 0) begin
                        // test hook: drop the oldest block unsent (B must see a gap)
                        skip_req <= 1'b0;
                        rd_block <= rd_block + 1'b1;
                    end else if (pending != 0 && !(pcm_valid && wr_cnt[5:0] == 6'd63 && pending >= 26'd3)) begin
                        // choose the block (test hooks only)
                        if (repeat_req && rd_block != 0) begin
                            blk       <= rd_block - 1'b1;
                            blk_after <= rd_block;
                            slot      <= rd_block[1:0] - 2'd1;
                            raddr     <= {rd_block[1:0] - 2'd1, 6'd0};
                            h_seq     <= SEQ_INIT + rd_block[15:0] - 16'd1;
                            h_first   <= {rd_block - 1'b1, 6'd0};
                            h_state   <= mf_first[rd_block[1:0] - 2'd1];
                            h_changed <= mf_changed[rd_block[1:0] - 2'd1];
                            h_last    <= mf_last[rd_block[1:0] - 2'd1];
                            h_epoch   <= mf_epoch[rd_block[1:0] - 2'd1];
                            h_cause   <= mf_cause[rd_block[1:0] - 2'd1];
                            h_src     <= mf_src[rd_block[1:0] - 2'd1];
                        end else begin
                            blk       <= rd_block;
                            blk_after <= rd_block + 1'b1;
                            slot      <= rd_block[1:0];
                            raddr     <= {rd_block[1:0], 6'd0};
                            h_seq     <= SEQ_INIT + rd_block[15:0];
                            h_first   <= {rd_block, 6'd0};
                            h_state   <= mf_first[rd_block[1:0]];
                            h_changed <= mf_changed[rd_block[1:0]];
                            h_last    <= mf_last[rd_block[1:0]];
                            h_epoch   <= mf_epoch[rd_block[1:0]];
                            h_cause   <= mf_cause[rd_block[1:0]];
                            h_src     <= mf_src[rd_block[1:0]];
                        end
                        if (repeat_req && rd_block != 0) repeat_req <= 1'b0;
                        h_cmd_id     <= cmd_id;
                        h_cmd_status <= (src_st_we && src_st_id == cmd_id && !cmd_next && !cmd_scn) ? src_st_val :
                                        (scn_st_we && scn_st_id == cmd_id && (cmd_scn || cmd_next)) ? scn_st_val : cmd_status;
                        h_cmd_index  <= (scn_st_we && scn_st_id == cmd_id && cmd_next) ? play_index :
                                        (cmd_status == ST_DONE) ? cmd_index : play_index;
                        h_bsess      <= b_session;
                        h_rxbad      <= rx_bad;
                        h_flags      <= {overflow_seen, link_up};
                        h_sflags     <= src_flags;
                        h_smode      <= src_modeb;
                        h_sfa        <= src_fa;
                        h_sfb        <= src_fb;
                        h_sexec      <= src_exec_cmd;
                        h_sstab      <= src_stable_cmd;
                        h_b165       <= a_b165;
                        h_b166       <= a_b166;
                        h_b167       <= a_b167;
                        h_xep        <= exec_pulse ? pcm_epoch : exec_epoch;
                        h_xn         <= exec_pulse ? wr_cnt - 32'd1 : exec_n;
                        spi_cs_n     <= 1'b0;
                        spi_mosi     <= 1'b1;            // byte 0 = A5, MSB 1
                        tx_shift     <= 8'hA5;
                        byte_idx     <= 8'd0;
                        bit_cnt      <= 3'd0;
                        half_cnt     <= {DIV_BITS{1'b0}};
                        lead_cnt     <= 2'd0;
                        crc          <= 16'hFFFF;
                        r_crc        <= 16'hFFFF;
                        fstate       <= F_LEAD;
                    end
                end

                // two half periods with CS low and SCLK low before the first edge
                F_LEAD: begin
                    if (half_cnt == CLK_DIV - 1) begin
                        half_cnt <= {DIV_BITS{1'b0}};
                        lead_cnt <= lead_cnt + 1'b1;
                        if (lead_cnt == 2'd1)
                            fstate <= F_RUN;
                    end else
                        half_cnt <= half_cnt + 1'b1;
                end

                F_RUN: begin
                    // the next byte's sample is read while this byte shifts out
                    raddr <= {slot, sample_of(byte_idx + 8'd1)};
                    if (half_cnt == CLK_DIV - 1) begin
                        half_cnt <= {DIV_BITS{1'b0}};
                        if (!spi_sclk) begin
                            spi_sclk <= 1'b1;                       // rising: sample MISO
                            rx_shift <= {rx_shift[6:0], miso_s[1]};
                            if (bit_cnt == 3'd7) begin
                                if (byte_idx < HDR_BYTES)
                                    r_buf[byte_idx] <= {rx_shift[6:0], miso_s[1]};
                                else if (byte_idx < 8'd152) begin
                                    rp_we   <= 1'b1;
                                    rp_addr <= {r_page, byte_idx - 8'd18};
                                    rp_data <= {rx_shift[6:0], miso_s[1]};
                                end else if (byte_idx < 8'd158)
                                    r_par[byte_idx - 8'd152] <= {rx_shift[6:0], miso_s[1]};
                                else if (byte_idx == 8'd168)
                                    r_crc_rx[15:8] <= {rx_shift[6:0], miso_s[1]};
                                else if (byte_idx == 8'd169)
                                    r_crc_rx[7:0]  <= {rx_shift[6:0], miso_s[1]};
                                if (byte_idx >= 8'd2 && byte_idx <= 8'd167)
                                    r_crc <= r_crc_next;
                            end
                        end else begin
                            spi_sclk <= 1'b0;                       // falling: next MOSI bit
                            if (bit_cnt == 3'd7) begin
                                bit_cnt <= 3'd0;
                                if (byte_idx == FRAME_BYTES - 1) begin
                                    fstate <= F_TAIL;
                                end else begin
                                    byte_idx <= byte_idx + 1'b1;
                                    tx_shift <= next_byte;
                                    spi_mosi <= next_byte[7];
                                    if (byte_idx + 8'd1 >= 8'd2 && byte_idx + 8'd1 <= 8'd167)
                                        crc <= crc_next;
                                end
                            end else begin
                                bit_cnt  <= bit_cnt + 1'b1;
                                tx_shift <= {tx_shift[6:0], 1'b1};
                                spi_mosi <= tx_shift[6];
                            end
                        end
                    end else
                        half_cnt <= half_cnt + 1'b1;
                end

                // one half period after the last falling edge, then CS high
                F_TAIL: begin
                    if (half_cnt == CLK_DIV - 1) begin
                        half_cnt    <= {DIV_BITS{1'b0}};
                        spi_cs_n    <= 1'b1;
                        spi_mosi    <= 1'b1;
                        fstate      <= F_IDLE;
                        gap_cnt     <= 16'd0;
                        rd_block    <= blk_after;
                        frames_sent <= frames_sent + 1'b1;
                        r_page      <= ~r_page;
                        if (reply_ok) begin
                            b_status     <= r_buf[8];
                            b_ana_status <= r_buf[14];
                            b_ana_refcnt <= r_buf[15];
                            if (r_buf[16] != 8'd0) begin
                                pl_commit <= 1'b1;
                                pl_page   <= r_page;
                                pl_type   <= r_buf[16];
                                pl_len    <= r_buf[17];
                            end
                            rx_good   <= rx_good + 1'b1;
                            link_up   <= 1'b1;
                            b_session <= rp_bsess;
                            // new peer (B reset / reconnect): forget command history
                            if (!link_up || rp_bsess != b_session) begin
                                cmd_id     <= 8'd0;
                                cmd_status <= ST_NONE;
                                peer_new   <= 1'b1;
                            end
                            if (rp_cmd_code != 8'h00 && rp_cmd_code != 8'h01 && rp_cmd_id != 8'd0 &&
                                (rp_cmd_id != cmd_id || !link_up || rp_bsess != b_session)) begin
                                // SOURCE / RELEASE_LOCAL / unknown: executed by the source control;
                                // SCENE (V4): executed by the scene control
                                cmd_id       <= rp_cmd_id;
                                cmd_next     <= 1'b0;
                                // e21: 05 LOAD goes to the scene control like 04 SCENE
                                cmd_scn      <= rp_cmd_code == 8'h04 || rp_cmd_code == 8'h05;
                                cmd_status   <= ST_PENDING;
                                src_cmd      <= rp_cmd_code != 8'h04 && rp_cmd_code != 8'h05;
                                scn_cmd      <= rp_cmd_code == 8'h04 || rp_cmd_code == 8'h05;
                                cmd_any      <= 1'b1;
                                src_cmd_code <= rp_cmd_code;
                                src_par0     <= r_par[0];
                                src_par1     <= r_par[1];
                                src_par_fa   <= {r_par[2], r_par[3]};
                                src_par_fb   <= {r_par[4], r_par[5]};
                            end
                            if (rp_cmd_code == 8'h01 && rp_cmd_id != 8'd0 &&
                                (rp_cmd_id != cmd_id || !link_up || rp_bsess != b_session)) begin
                                cmd_id <= rp_cmd_id;
                                cmd_next <= 1'b1;
                                cmd_scn  <= 1'b0;
                                cmd_index <= play_index;
                                cmd_any   <= 1'b1;
                                src_par0  <= r_par[0];
                                if (!loaded)
                                    cmd_status <= ST_REJ_LOAD;
                                else if (rd_err)
                                    cmd_status <= ST_REJ_ERR;
                                else if (bar)
                                    cmd_status <= ST_REJ_BAR;
                                else begin
                                    cmd_status  <= ST_PENDING;
                                    nx_cmd      <= 1'b1;      // V5: executed by scene_ctl5 (direction src_par0)
                                end
                            end
                            miss <= 8'd0;
                        end else begin
                            if (rx_bad != 8'hFF) rx_bad <= rx_bad + 1'b1;
                            if (miss >= MISS_LIMIT - 1)
                                link_up <= 1'b0;
                            else
                                miss <= miss + 1'b1;
                        end
                    end else
                        half_cnt <= half_cnt + 1'b1;
                end
            endcase
        end
    end

endmodule
