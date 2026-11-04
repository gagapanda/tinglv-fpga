`timescale 1ns/1ps

// Board B side of board-link protocol V5 (SPI slave, B system clock 50 MHz).
// 任务10-S7 (实施契约-修订2 §1): A byte 22 (source identity of the block: 00 synth, 0x80 | n clip n) is output
// per committed block (block_src, with block_epoch / block_ns); byte 23 (A capabilities: bit0 S7 glyph set, bit1
// recordings) from the last accepted frame (a_cap). An S6 A sends 00 / 00. Acceptance rules are unchanged.
// 任务08-S4: from the S3 link4_slave_b.v; version byte 05 both ways (a frame with another version is a
// format error: not accepted, no status, no samples). Command 01 NEXT carries the direction in byte 152
// (cmd_p0). The V4 description below applies otherwise.
// 任务08-S1: from the V3 link3_slave_b.v. V4 changes (任务08-S1/文档/双板链路协议V4.md): version
// byte 04 both ways; A bytes 165-167 (scene byte, front UI generation, UI format errors) are
// output from the last accepted frame (a_scene / a_ui_gen / a_ui_err); command 04 SCENE uses the
// generic command path (parameters 152 index, 153 style, 154 gen = cmd_p0 / cmd_p1 /
// cmd_pfa[15:8]; ends on 06 / 85 / 87). The V3 description below applies otherwise.
// V3 (任务07开发/文档/双板链路协议V3.md): 170-byte frames, version 03, CRC of 2..167 at
// 168-169; block_ns carries the whole cause byte 21; A bytes 152-164 (source status) are
// output from the last accepted frame (a_src_*); the reply carries the command code
// (cmd_code, latched with cmd_req) in byte 7 and its parameters (cmd_par*) in 152-157;
// a command ends on an A status other than 00 / 01 for its id (03 or 04 for SOURCE, 05
// RELEASE, 02 NEXT, 8x rejections). The V2 description below applies otherwise.
// V2 = V1 receive/acceptance/sequence/command rules (see 双板链路协议V1.md) with:
//   A->B frame 154 bytes: 0-19 as V1 (version 02), 20 source epoch of the block's last
//     sample, 21 non-stationary cause bits (bit7 = block not usable for stable analysis),
//     22-23 reserved, 24-151 64 samples (signed 16-bit big-endian), 152-153 CRC of 2..151
//   B->A reply 154 bytes in the same transaction: 0-13 as V1 (version 02), 14 analysis
//     status, 15 reference frame count, 16 payload type, 17 payload length, 18-151
//     payload (from the payload RAM, 00 when type 0), 152-153 CRC of 2..151
// A payload offered on pl_ready (page / type / length) is taken at CS fall (pl_take);
// its bytes are read from pl_raddr = {page, byte} one byte ahead while shifting.
// pause (B SW4, maintenance): MISO stays 1 (A sees invalid replies) and received frames
// are not accepted (counted in paused_frames), so both ends lose the link without any
// cable being touched.
module link5_slave_b #(
    parameter integer LINK_TIMEOUT = 1000000,    // 20 ms without a good frame -> down
    parameter integer CMD_TIMEOUT  = 50000000,   // 1 s without a final answer
    parameter integer CMD_TIMEOUT_LONG = 200000000   // b13 S5: 4 s for a SCENE to slot 5 (p0 = 4: A waits for the load)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [7:0]  b_session,
    input  wire        pause,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    input  wire        spi_cs_n,
    output reg         spi_miso,
    // command
    input  wire        cmd_req,
    input  wire [7:0]  cmd_code_in,           // 01 NEXT, 02 SOURCE, 03 RELEASE_LOCAL
    input  wire [7:0]  cmd_p0,                // mode
    input  wire [7:0]  cmd_p1,                // model
    input  wire [15:0] cmd_pfa,
    input  wire [15:0] cmd_pfb,
    output reg  [7:0]  cmd_code,
    output reg  [7:0]  cmd_id,
    output reg         cmd_pending,
    output reg  [7:0]  cmd_result,
    output reg  [1:0]  cmd_result_index,
    // reply status bytes and payload offer
    input  wire [7:0]  ana_status,
    input  wire [7:0]  ana_refcnt,
    input  wire        pl_ready,
    input  wire        pl_page,
    input  wire [7:0]  pl_type,
    input  wire [7:0]  pl_len,
    output reg         pl_take,
    output reg         tx_start,
    output reg  [8:0]  pl_raddr,
    input  wire [7:0]  pl_rdata,                // registered read
    // accepted blocks
    output reg         block_valid,
    output reg  [1:0]  block_slot,
    output reg  [15:0] block_seq,
    output reg  [31:0] block_first,
    output reg         block_contig,
    output reg  [7:0]  block_state,
    output reg  [7:0]  block_index,
    output reg  [7:0]  block_epoch,
    output reg  [7:0]  block_ns,
    output reg  [7:0]  block_src,             // S7: A byte 22 of the block
    output reg  [15:0] block_peak,
    input  wire [7:0]  ana_raddr,
    output wire [15:0] ana_rdata,
    // A status from the last accepted frame
    output reg  [7:0]  a_session,
    output reg  [7:0]  a_rx_bad,
    output reg  [7:0]  a_flags,
    output reg  [7:0]  a_ack_id,              // A bytes 14 / 15 of the last accepted frame
    output reg  [7:0]  a_ack_st,
    output reg  [7:0]  a_src_flags,           // A bytes 152..164 of the last accepted frame
    output reg  [7:0]  a_src_mode,
    output reg  [10:0] a_src_fa,
    output reg  [10:0] a_src_fb,
    output reg  [7:0]  a_src_exec,
    output reg  [7:0]  a_src_xep,
    output reg  [31:0] a_src_xn,
    output reg  [7:0]  a_src_stab,
    output reg  [7:0]  a_scene,               // V4 A bytes 165..167 of the last accepted frame
    output reg  [7:0]  a_ui_gen,
    output reg  [7:0]  a_ui_err,
    output reg  [7:0]  a_cap,                 // S7: A byte 23 of the last accepted frame
    // statistics
    output reg         link_up,
    output reg  [31:0] valid_samples,
    output reg  [15:0] good_blocks,
    output reg  [15:0] crc_err,
    output reg  [15:0] trunc_err,
    output reg  [15:0] fmt_err,
    output reg  [15:0] dup_cnt,
    output reg  [15:0] missing_cnt,
    output reg  [15:0] stale_cnt,
    output reg  [15:0] paused_frames,
    output reg  [7:0]  restarts,
    output reg  [7:0]  link_lost,
    output reg  [7:0]  err_mask
);
    localparam integer FRAME_BYTES = 170;

    // ------------------------------------------------------------ pin synchronisers
    reg [2:0] sclk_s, mosi_s, cs_s;
    always @(posedge clk or posedge rst)
        if (rst) begin
            sclk_s <= 3'b000; mosi_s <= 3'b111; cs_s <= 3'b111;
        end else begin
            sclk_s <= {sclk_s[1:0], spi_sclk};
            mosi_s <= {mosi_s[1:0], spi_mosi};
            cs_s   <= {cs_s[1:0], spi_cs_n};
        end
    wire cs_low  = ~cs_s[1];
    wire cs_fall = ~cs_s[1] &  cs_s[2];
    wire cs_rise =  cs_s[1] & ~cs_s[2];
    wire s_rise  =  sclk_s[1] & ~sclk_s[2] & cs_low;
    wire s_fall  = ~sclk_s[1] &  sclk_s[2] & cs_low;
    wire mosi_b  =  mosi_s[1];

    // ------------------------------------------------------------ reply header
    reg  [7:0]  rp_cnt;
    reg  [7:0]  rp [0:17];
    reg  [7:0]  rq [0:5];                 // reply bytes 152..157
    reg  [7:0]  f_src [0:15];             // frame bytes 152..167
    reg  [7:0]  c_p0, c_p1;
    reg  [15:0] c_pfa, c_pfb;
    reg  [15:0] last_seq;
    reg         nonzero;
    reg         tx_pause;
    reg         tx_page;
    reg  [7:0]  tx_type;
    reg  [7:0]  tx_len;                  // payload bytes beyond the length are sent as 00
    reg  [7:0]  tx_idx;
    reg  [2:0]  tx_bit;
    reg  [7:0]  tx_shift;
    reg  [15:0] tx_crc;
    wire [7:0]  rb8  = {5'd0, nonzero, |err_mask, link_up};
    wire [7:0]  rb12 = (crc_err > 16'd255) ? 8'hFF : crc_err[7:0];
    wire [7:0]  rb13 = (missing_cnt > 16'd255) ? 8'hFF : missing_cnt[7:0];
    wire [7:0]  nidx = tx_idx + 8'd1;
    wire [7:0]  nq      = nidx - 8'd152;
    wire [7:0]  tx_next = (nidx < 8'd18)  ? rp[nidx[4:0]] :
                          (nidx < 8'd152) ? ((tx_type == 8'd0 || nidx - 8'd18 >= tx_len) ? 8'h00 : pl_rdata) :
                          (nidx < 8'd158) ? rq[nq[2:0]] :
                          (nidx < 8'd168) ? 8'h00 :
                          (nidx == 8'd168) ? tx_crc[15:8] : (nidx == 8'd169) ? tx_crc[7:0] : 8'hFF;
    wire [15:0] tx_crc_next;
    link_crc16 u_txcrc (.crc_in(tx_crc), .data(tx_next), .crc_out(tx_crc_next));

    // ------------------------------------------------------------ receive
    reg  [7:0]  rx_idx;
    reg  [2:0]  rx_bit;
    reg  [7:0]  rx_shift;
    reg  [15:0] rx_crc;
    reg         bad_fmt, overlong, rx_pause;
    reg  [7:0]  f_asess, f_state, f_index, f_ack_id, f_ack_st, f_ack_idx, f_rxbad, f_flags, f_epoch, f_ns;
    reg  [7:0]  f_srcid, f_cap;                    // S7: bytes 22 / 23
    reg  [15:0] f_seq, f_crc;
    reg  [31:0] f_first;
    reg  [7:0]  s_hi;
    reg  [15:0] f_peak;
    reg  [1:0]  wslot;
    wire [7:0]  rx_byte = {rx_shift[6:0], mosi_b};
    wire [15:0] rx_crc_next;
    link_crc16 u_rxcrc (.crc_in(rx_crc), .data(rx_byte), .crc_out(rx_crc_next));

    reg         ram_we;
    reg  [7:0]  ram_waddr;
    reg  [15:0] ram_wdata;
    link_ram256x16 u_ram (.clk(clk), .we(ram_we), .waddr(ram_waddr), .wdata(ram_wdata),
                          .raddr(ana_raddr), .rdata(ana_rdata));

    wire [15:0] smp     = {s_hi, rx_byte};
    wire [6:0]  smp_j7  = rx_idx[7:1] - 7'd12;          // low byte 25+2j -> sample j
    wire [5:0]  smp_j   = smp_j7[5:0];
    wire [15:0] smp_abs = smp[15] ? (~smp + 16'd1) : smp;

    reg         have_stream;
    reg  [31:0] last_first;
    reg  [31:0] since_good;
    reg  [31:0] cmd_timer;
    reg         c_long;                        // b13 S5
    wire [15:0] delta = f_seq - last_seq;
    integer k;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            spi_miso <= 1'b1;
            rp_cnt <= 8'd0;
            for (k = 0; k < 18; k = k + 1) rp[k] <= 8'hFF;
            for (k = 0; k < 6; k = k + 1) rq[k] <= 8'h00;
            for (k = 0; k < 16; k = k + 1) f_src[k] <= 8'h00;
            a_scene <= 8'd0; a_ui_gen <= 8'd0; a_ui_err <= 8'd0; a_cap <= 8'd0; f_srcid <= 8'd0; f_cap <= 8'd0;
            c_p0 <= 8'd0; c_p1 <= 8'd0; c_pfa <= 16'd0; c_pfb <= 16'd0; cmd_code <= 8'd0;
            a_ack_id <= 8'd0; a_ack_st <= 8'd0;
            a_src_flags <= 8'd0; a_src_mode <= 8'd0; a_src_fa <= 11'd0; a_src_fb <= 11'd0;
            a_src_exec <= 8'd0; a_src_xep <= 8'd0; a_src_xn <= 32'd0; a_src_stab <= 8'd0;
            tx_pause <= 1'b0; tx_page <= 1'b0; tx_type <= 8'd0; tx_len <= 8'd0;
            tx_idx <= 8'd0; tx_bit <= 3'd0; tx_shift <= 8'hFF; tx_crc <= 16'hFFFF;
            pl_take <= 1'b0; tx_start <= 1'b0; pl_raddr <= 9'd0;
            rx_idx <= 8'd0; rx_bit <= 3'd0; rx_shift <= 8'd0; rx_crc <= 16'hFFFF;
            bad_fmt <= 1'b0; overlong <= 1'b0; rx_pause <= 1'b0;
            f_asess <= 8'd0; f_state <= 8'd0; f_index <= 8'd0; f_ack_id <= 8'd0; f_ack_st <= 8'd0;
            f_ack_idx <= 8'd0; f_rxbad <= 8'd0; f_flags <= 8'd0; f_epoch <= 8'd0; f_ns <= 8'd0;
            f_seq <= 16'd0; f_crc <= 16'd0; f_first <= 32'd0; s_hi <= 8'd0; f_peak <= 16'd0; wslot <= 2'd0;
            ram_we <= 1'b0; ram_waddr <= 8'd0; ram_wdata <= 16'd0;
            have_stream <= 1'b0; last_first <= 32'd0; last_seq <= 16'd0; since_good <= 32'd0; cmd_timer <= 32'd0;
            cmd_id <= 8'd0; cmd_pending <= 1'b0; cmd_result <= 8'd0; cmd_result_index <= 2'd0;
            block_valid <= 1'b0; block_slot <= 2'd0; block_seq <= 16'd0; block_first <= 32'd0; block_contig <= 1'b0;
            block_state <= 8'd0; block_index <= 8'd0; block_epoch <= 8'd0; block_ns <= 8'd0; block_src <= 8'd0; block_peak <= 16'd0;
            nonzero <= 1'b0; a_session <= 8'd0; a_rx_bad <= 8'd0; a_flags <= 8'd0;
            link_up <= 1'b0; valid_samples <= 32'd0; good_blocks <= 16'd0; crc_err <= 16'd0; trunc_err <= 16'd0;
            fmt_err <= 16'd0; dup_cnt <= 16'd0; missing_cnt <= 16'd0; stale_cnt <= 16'd0; paused_frames <= 16'd0;
            restarts <= 8'd0; link_lost <= 8'd0; err_mask <= 8'd0;
        end else begin
            block_valid <= 1'b0;
            ram_we      <= 1'b0;
            pl_take     <= 1'b0;
            tx_start    <= 1'b0;

            if (since_good != LINK_TIMEOUT)
                since_good <= since_good + 1'b1;
            else if (link_up) begin
                link_up <= 1'b0; link_lost <= link_lost + 1'b1; err_mask[7] <= 1'b1;
            end

            if (cmd_pending) begin
                cmd_timer <= cmd_timer + 1'b1;
                if (!link_up) begin
                    cmd_pending <= 1'b0; cmd_result <= 8'hFE;
                end else if (cmd_timer == (c_long ? CMD_TIMEOUT_LONG : CMD_TIMEOUT)) begin   // b13 S5
                    cmd_pending <= 1'b0; cmd_result <= 8'hFF;
                end
            end else if (cmd_req) begin
                if (link_up) begin
                    cmd_id <= (cmd_id == 8'hFF) ? 8'h01 : cmd_id + 1'b1;
                    cmd_pending <= 1'b1; cmd_timer <= 32'd0;
                    cmd_code <= cmd_code_in;
                    c_long <= cmd_code_in == 8'h04 && cmd_p0 == 8'd4;                   // b13 S5
                    c_p0 <= cmd_p0; c_p1 <= cmd_p1; c_pfa <= cmd_pfa; c_pfb <= cmd_pfb;
                end else
                    cmd_result <= 8'hFE;
            end

            // ---- transmit
            if (cs_fall) begin
                rp[0] <= 8'h5A; rp[1] <= 8'hA5; rp[2] <= 8'h05; rp[3] <= 8'h20;
                rp[4] <= b_session; rp[5] <= rp_cnt; rp[6] <= cmd_id; rp[7] <= cmd_pending ? cmd_code : 8'h00;
                rq[0] <= cmd_pending ? c_p0 : 8'h00;
                rq[1] <= cmd_pending ? c_p1 : 8'h00;
                rq[2] <= cmd_pending ? c_pfa[15:8] : 8'h00;
                rq[3] <= cmd_pending ? c_pfa[7:0]  : 8'h00;
                rq[4] <= cmd_pending ? c_pfb[15:8] : 8'h00;
                rq[5] <= cmd_pending ? c_pfb[7:0]  : 8'h00;
                rp[8] <= rb8; rp[9] <= a_session; rp[10] <= last_seq[15:8]; rp[11] <= last_seq[7:0];
                rp[12] <= rb12; rp[13] <= rb13; rp[14] <= ana_status; rp[15] <= ana_refcnt;
                rp[16] <= (pl_ready && !pause) ? pl_type : 8'd0;
                rp[17] <= (pl_ready && !pause) ? pl_len  : 8'd0;
                tx_type  <= (pl_ready && !pause) ? pl_type : 8'd0;
                tx_len   <= (pl_ready && !pause) ? pl_len  : 8'd0;
                tx_page  <= pl_page;
                pl_take  <= pl_ready && !pause;
                tx_start <= 1'b1;
                tx_pause <= pause;
                rp_cnt   <= rp_cnt + 1'b1;
                tx_idx   <= 8'd0; tx_bit <= 3'd0; tx_shift <= 8'h5A; tx_crc <= 16'hFFFF;
                spi_miso <= pause ? 1'b1 : 1'b0;           // 5A MSB = 0
            end else if (s_fall) begin
                if (tx_bit == 3'd7) begin
                    tx_bit <= 3'd0;
                    if (tx_idx != 8'd170) tx_idx <= nidx;
                    tx_shift <= tx_next;
                    spi_miso <= tx_pause ? 1'b1 : tx_next[7];
                    if (nidx >= 8'd2 && nidx <= 8'd167) tx_crc <= tx_crc_next;
                end else begin
                    tx_bit   <= tx_bit + 1'b1;
                    tx_shift <= {tx_shift[6:0], 1'b1};
                    spi_miso <= tx_pause ? 1'b1 : tx_shift[6];
                end
            end else if (!cs_low)
                spi_miso <= 1'b1;
            // payload byte one ahead of the shifter
            pl_raddr <= {tx_page, nidx - 8'd18};

            // ---- receive
            if (cs_fall) begin
                rx_idx <= 8'd0; rx_bit <= 3'd0; rx_crc <= 16'hFFFF;
                bad_fmt <= 1'b0; overlong <= 1'b0; f_peak <= 16'd0; rx_pause <= pause;
            end else if (s_rise) begin
                rx_shift <= rx_byte;
                rx_bit   <= rx_bit + 1'b1;
                if (rx_bit == 3'd7) begin
                    if (rx_idx == FRAME_BYTES) overlong <= 1'b1;
                    else rx_idx <= rx_idx + 1'b1;
                    if (rx_idx >= 8'd2 && rx_idx <= 8'd167) rx_crc <= rx_crc_next;
                    case (rx_idx)
                        8'd0:  if (rx_byte != 8'hA5) bad_fmt <= 1'b1;
                        8'd1:  if (rx_byte != 8'h5A) bad_fmt <= 1'b1;
                        8'd2:  if (rx_byte != 8'h05) bad_fmt <= 1'b1;
                        8'd3:  if (rx_byte != 8'h10) bad_fmt <= 1'b1;
                        8'd4:  f_asess <= rx_byte;
                        8'd5:  if (rx_byte != 8'd64) bad_fmt <= 1'b1;
                        8'd6:  f_seq[15:8] <= rx_byte;
                        8'd7:  f_seq[7:0]  <= rx_byte;
                        8'd8:  f_first[31:24] <= rx_byte;
                        8'd9:  f_first[23:16] <= rx_byte;
                        8'd10: f_first[15:8]  <= rx_byte;
                        8'd11: f_first[7:0]   <= rx_byte;
                        8'd12: f_state   <= rx_byte;
                        8'd13: f_index   <= rx_byte;
                        8'd14: f_ack_id  <= rx_byte;
                        8'd15: f_ack_st  <= rx_byte;
                        8'd16: f_ack_idx <= rx_byte;
                        8'd17: ;
                        8'd18: f_rxbad   <= rx_byte;
                        8'd19: f_flags   <= rx_byte;
                        8'd20: f_epoch   <= rx_byte;
                        8'd21: f_ns      <= rx_byte;
                        8'd22: f_srcid   <= rx_byte;
                        8'd23: f_cap     <= rx_byte;
                        8'd168: f_crc[15:8] <= rx_byte;
                        8'd169: f_crc[7:0]  <= rx_byte;
                        default: if (rx_idx >= 8'd152 && rx_idx <= 8'd167)
                            f_src[rx_idx - 8'd152] <= rx_byte;
                        else if (rx_idx < 8'd152) begin
                            if (!rx_idx[0])
                                s_hi <= rx_byte;
                            else begin
                                ram_we    <= 1'b1;
                                ram_waddr <= {wslot, smp_j};
                                ram_wdata <= smp;
                                if (smp_abs > f_peak) f_peak <= smp_abs;
                            end
                        end
                    endcase
                end
            end else if (cs_rise && (rx_idx != 0 || rx_bit != 0)) begin
                if (rx_pause) begin
                    paused_frames <= paused_frames + 1'b1;
                end else if (bad_fmt || overlong) begin
                    fmt_err <= fmt_err + 1'b1; err_mask[2] <= 1'b1;
                end else if (rx_idx != FRAME_BYTES || rx_bit != 0) begin
                    trunc_err <= trunc_err + 1'b1; err_mask[1] <= 1'b1;
                end else if (rx_crc != f_crc) begin
                    crc_err <= crc_err + 1'b1; err_mask[0] <= 1'b1;
                end else begin
                    since_good <= 32'd0;
                    link_up    <= 1'b1;
                    a_session  <= f_asess;
                    a_rx_bad   <= f_rxbad;
                    a_flags    <= f_flags;
                    a_ack_id   <= f_ack_id;
                    a_ack_st   <= f_ack_st;
                    a_src_flags <= f_src[0];
                    a_src_mode  <= f_src[1];
                    a_src_fa    <= {f_src[2][2:0], f_src[3]};
                    a_src_fb    <= {f_src[4][2:0], f_src[5]};
                    a_src_exec  <= f_src[6];
                    a_src_xep   <= f_src[7];
                    a_src_xn    <= {f_src[8], f_src[9], f_src[10], f_src[11]};
                    a_src_stab  <= f_src[12];
                    a_scene     <= f_src[13];
                    a_ui_gen    <= f_src[14];
                    a_ui_err    <= f_src[15];
                    a_cap       <= f_cap;
                    if (f_flags[1]) err_mask[6] <= 1'b1;
                    if (cmd_pending && have_stream && f_asess != a_session) begin
                        cmd_pending <= 1'b0; cmd_result <= 8'hFD;
                    end else if (cmd_pending && f_ack_id == cmd_id && f_ack_st != 8'h00 && f_ack_st != 8'h01) begin
                        cmd_pending <= 1'b0; cmd_result <= f_ack_st; cmd_result_index <= f_ack_idx[1:0];
                    end
                    if (!have_stream || f_asess != a_session) begin
                        if (have_stream) restarts <= restarts + 1'b1;
                        have_stream <= 1'b1;
                        commit(1'b0);
                    end else if (delta == 16'd0) begin
                        dup_cnt <= dup_cnt + 1'b1; err_mask[3] <= 1'b1;
                    end else if (delta == 16'd1) begin
                        commit(f_first == last_first + 32'd64);
                    end else if (!delta[15]) begin
                        missing_cnt <= missing_cnt + delta - 1'b1; err_mask[4] <= 1'b1;
                        commit(1'b0);
                    end else begin
                        stale_cnt <= stale_cnt + 1'b1; err_mask[5] <= 1'b1;
                    end
                end
            end
        end
    end

    task commit;
        input contig;
        begin
            block_valid   <= 1'b1;
            block_slot    <= wslot;
            block_seq     <= f_seq;
            block_first   <= f_first;
            block_contig  <= contig;
            block_state   <= f_state;
            block_index   <= f_index;
            block_epoch   <= f_epoch;
            block_ns      <= f_ns;
            block_src     <= f_srcid;
            block_peak    <= f_peak;
            nonzero       <= f_peak != 16'd0;
            wslot         <= wslot + 1'b1;
            last_seq      <= f_seq;
            last_first    <= f_first;
            valid_samples <= valid_samples + 32'd64;
            good_blocks   <= good_blocks + 1'b1;
        end
    endtask
endmodule
