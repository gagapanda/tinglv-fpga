`timescale 1ns/1ps

// 任务11-S8 S8-M (工具/edit_s8m_b.py): block source blk_src (0 link, 1 microphone) in the queue head; contig also
// requires the same source and a source change acts as a session change, so the two sources never share an FFT /
// RMS window; fr_src = source of the frame, ana_rsrc = source of the block being read (with ana_raddr; the top
// selects the read port by it); bin tap bin_v / bin_k / bin_p (frame pass, one clock per bin, the P[k] of the peak
// and bars) for mic_pitch_core. With blk_src = 0 every other output is that of S7.
// 任务09-S6 (S6-B; from the S4 sonar_analyzer3.v by 任务09-S6/工具/edit_b_s6.py): sub-bin peak frequency.
// While the frame's bins stream (S_BIN) the powers of the left / right neighbours of the running peak are
// kept (pk_l, pk_r; P[k+1] of k = 255 is 0). After the last bin of a frame pass (not the reference pass)
// S_SUB0..S_SUB4: s = +1 / Pn = P[k+1] if P[k+1] >= P[k-1], else s = -1 / Pn = P[k-1]; d7 = 0 if P[k] = 0
// or Pn = 0, LUT[255] if Pn >= P[k], else LUT[floor(256 Pn / P[k])] (8 shift-subtract steps); LUT[r] =
// round(128 d(sqrt((r + 0.5) / 256))), d(a) = (2a - 1) / (a + 1) (Hann, amplitude ratio); q = 128k + s d7;
// fr_peak_t = (625 q + 256) >> 9 tenths of Hz, latched in S_FIN with fr_peak_k (0 for a frame without
// data). Bit-exact with 任务09-S6/工具/g0_subbin.py estimate(); d7 = 0 gives the S4 value (625k + 2) >> 2.
// Every other output is unchanged (fr_peak_k is still the first maximum). S4 description:

// Board-B analysis of the real PCM blocks received from board A (50 MHz, one clock), link V3.
// From the task-06 sonar_analyzer (V2); bit-exact against 任务07开发/参考模型/sonar_model_v3.py
// (class BModel), definitions in 任务07开发/文档/双板链路协议V3.md section 4. Per block:
//   - the block's cause byte (link byte 21): 0 = stationary, exactly 0xA0 = GLIDE only
//     (phase-continuous frequency change), any other non-zero value = hard
//   - data run counter cc: cleared by a hard block, a gap (first != previous + 64), an
//     A-session change, or an epoch change not explained by GLIDE; +1 per sample of a
//     non-hard block. Decimator ok / frame data_valid / energy valid use cc.
//   - stationary run counter cs: cleared by any non-zero cause, a gap, a session change or
//     any epoch change; +1 per sample of a cause-0 block. Frame stationary (cs >= 3197)
//     gates the reference capture; adjusting = data valid and not stationary.
//   - 48 kHz history ring (256), energy: sum x^2 over n = 480q..480q+479, point valid
//     if cc >= 480 at its last sample, rms = floor(sqrt(sum / 480)) (unsigned, 32768 max)
//   - decimator at n % 6 == 0: y = sat18(round(sum h[i] x[n-i], 15)), 131 taps, Q1.17,
//     ok if cc >= 131; written to the 512-entry decimated ring at d = n / 6
//   - at d % 256 == 255 (d >= 511) a frame: valid if cc >= 3197; window (Q0.18),
//     sonar_fft512, P = re^2 + im^2 (k0: /4), 64 bars (narrow k12..75 / wide MAX of 4),
//     peak bin, dB codes (sonar_dbcode); reference capture state machine
// Controls (cfg / reference start / clear) are latched and applied at the next block
// start, in the order range, clear, start.
module sonar_analyzer4 (
    input  wire        clk,
    input  wire        rst,
    // accepted blocks (link)
    input  wire        blk_valid,
    input  wire [1:0]  blk_slot,
    input  wire [7:0]  blk_sess,
    input  wire [31:0] blk_first,
    input  wire [7:0]  blk_epoch,
    input  wire [7:0]  blk_cause,
    input  wire        blk_src,            // S8: 0 link, 1 microphone
    output reg  [7:0]  ana_raddr,
    output reg         ana_rsrc,           // S8: source of the block being read (with ana_raddr)
    input  wire [15:0] ana_rdata,          // registered read, 1 clock
    // controls (pulses)
    input  wire        ctl_narrow,
    input  wire        ctl_wide,
    input  wire        ctl_ref_start,
    input  wire        ctl_ref_clear,
    output reg  [1:0]  cfg,                // 1 narrow, 2 wide
    output wire        idle,
    output reg  [7:0]  queue_overflow,
    // decimator tap (verification)
    output reg         dec_valid,
    output reg  [7:0]  dec_sess,
    output reg  [31:0] dec_n,
    output reg  [31:0] dec_d,
    output reg  signed [17:0] dec_y,
    output reg         dec_ok,
    // energy points
    output reg         en_valid,
    output reg  [7:0]  en_sess,
    output reg  [31:0] en_q,
    output reg  [31:0] en_first,
    output reg         en_ok,
    output reg  [7:0]  en_epoch,
    output reg  [16:0] en_rms,
    output reg         en_adj,             // valid point from a window with GLIDE (cs < 480)
    // frame results (live spectrum); bars in page fr_page
    output reg         fr_done,
    output reg  [15:0] fr_seq,
    output reg  [7:0]  fr_sess,
    output reg         fr_src,             // S8
    output reg  [31:0] fr_n,
    output reg  [31:0] fr_d,
    output reg         fr_valid,           // data valid: FFT computed from real contiguous PCM
    output reg         fr_stat,            // stationary (reference-grade) window
    output reg  [7:0]  fr_epoch,
    output reg  [1:0]  fr_cfg,
    output reg  [31:0] fr_first,
    output reg  [31:0] fr_last,
    output reg  [7:0]  fr_peak_k,
    output reg  [7:0]  fr_peak_code,
    output reg  [15:0] fr_peak_t,          // S6: sub-bin peak frequency, tenths of Hz (with fr_peak_k)
    output reg  [7:0]  fr_sub_r,           // S6 (verification): ratio index r and signed offset s d7
    output reg  signed [7:0] fr_sub_d,
    output reg         fr_page,
    output wire        bin_v,              // S8: bin tap (frame pass; wires of the bin step, see below)
    output wire [7:0]  bin_k,
    output wire [47:0] bin_p,
    input  wire [6:0]  bar_raddr,          // {page, bar}
    input  wire [6:0]  bar_raddr_n,        // O1: payload's next bar_raddr (the D input of its register)
    output wire [7:0]  bar_rdata,
    // reference
    output reg         ref_ev,             // pulse on every state change
    output reg  [31:0] ref_ev_n,
    output reg  [2:0]  ref_state,          // 0 none 1 wait 2 collect 3 frozen 4 fail
    output reg  [2:0]  ref_reason,         // 0 - 1 invalid 2 identity 3 timeout 4 A restart
    output reg  [4:0]  ref_cnt,
    output reg         ref_frozen,
    output reg  [15:0] ref_seq,
    output reg  [7:0]  ref_sess,
    output reg  [7:0]  ref_epoch,
    output reg  [1:0]  ref_cfg,
    output reg  [31:0] ref_first,
    output reg  [31:0] ref_last,
    output reg  [7:0]  ref_peak_k,
    output reg  [7:0]  ref_peak_code,
    output reg         ref_page,
    input  wire [6:0]  ref_raddr_ext,      // {page, bar}
    input  wire [6:0]  ref_raddr_n_ext,    // O1: payload's next ref_raddr
    output wire [7:0]  ref_rdata_ext
);
    localparam integer FIR_TAPS   = 131;
    localparam integer FRAME_SPAN = 3197;
    localparam [2:0] RF_NONE = 3'd0, RF_WAIT = 3'd1, RF_COLLECT = 3'd2, RF_FROZEN = 3'd3, RF_FAIL = 3'd4;
    localparam [2:0] RS_NONE = 3'd0, RS_INVALID = 3'd1, RS_IDENTITY = 3'd2, RS_TIMEOUT = 3'd3, RS_RESTART = 3'd4;

    // ---------------------------------------------------------------- block queue (4)
    reg [58:0] q_mem [0:3];
    reg [1:0]  q_wr, q_rd;
    reg [2:0]  q_cnt;
    wire       q_pop;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            q_wr <= 2'd0; q_rd <= 2'd0; q_cnt <= 3'd0; queue_overflow <= 8'd0;
        end else begin
            if (blk_valid) begin
                if (q_cnt != 3'd4 || q_pop) begin
                    q_mem[q_wr] <= {blk_src, blk_slot, blk_sess, blk_first, blk_epoch, blk_cause};
                    q_wr <= q_wr + 1'b1;
                end else if (queue_overflow != 8'hFF)
                    queue_overflow <= queue_overflow + 1'b1;
            end
            if (q_pop) q_rd <= q_rd + 1'b1;
            case ({blk_valid && (q_cnt != 3'd4 || q_pop), q_pop})
                2'b10: q_cnt <= q_cnt + 1'b1;
                2'b01: q_cnt <= q_cnt - 1'b1;
                default: ;
            endcase
        end
    end
    wire [58:0] q_head = q_mem[q_rd];

    // ---------------------------------------------------------------- memories
    reg [15:0] hist_mem [0:255];
    reg [7:0]  hist_raddr;
    reg [15:0] hist_rdata;
    reg        hist_we;
    reg [7:0]  hist_waddr;
    reg [15:0] hist_wdata;
    always @(posedge clk) begin
        if (hist_we) hist_mem[hist_waddr] <= hist_wdata;
        hist_rdata <= hist_mem[hist_raddr];
    end

    reg [17:0] dring_mem [0:511];
    reg [8:0]  dring_raddr;
    reg [17:0] dring_rdata;
    reg        dring_we;
    reg [8:0]  dring_waddr;
    reg [17:0] dring_wdata;
    always @(posedge clk) begin
        if (dring_we) dring_mem[dring_waddr] <= dring_wdata;
        dring_rdata <= dring_mem[dring_raddr];
    end

    reg [51:0] racc_mem [0:255];
    reg [7:0]  racc_raddr;
    reg [51:0] racc_rdata;
    reg        racc_we;
    reg [7:0]  racc_waddr;
    reg [51:0] racc_wdata;
    always @(posedge clk) begin
        if (racc_we) racc_mem[racc_waddr] <= racc_wdata;
        racc_rdata <= racc_mem[racc_raddr];
    end

    // O1 (工具/edit_s8o1.py): bar / reference-bar stores in block RAM (reset-free, synchronous read at the payload's
    // next address), a same-address bypass, and one valid bit per entry (reset / page clear = invalid = reads 255).
    // bar_rdata at clock t = the S7 combinational bar_mem[bar_raddr(t)] (writes of the same edge included).
    reg [7:0]   bar_ram [0:127];
    reg [7:0]   rbar_ram [0:127];
    reg [7:0]   bar_q, rbar_q, bar_bd, rbar_bd;
    reg         bar_byp, rbar_byp;
    reg [127:0] bar_v, rbar_v;
    reg         bar_we, rbar_we;
    reg [6:0]   bar_wa, rbar_wa;
    reg [7:0]   bar_wd, rbar_wd;
    always @(posedge clk) begin
        if (bar_we) bar_ram[bar_wa] <= bar_wd;
        bar_q   <= bar_ram[bar_raddr_n];
        bar_byp <= bar_we && bar_wa == bar_raddr_n;
        bar_bd  <= bar_wd;
        if (rbar_we) rbar_ram[rbar_wa] <= rbar_wd;
        rbar_q   <= rbar_ram[ref_raddr_n_ext];
        rbar_byp <= rbar_we && rbar_wa == ref_raddr_n_ext;
        rbar_bd  <= rbar_wd;
    end
    assign bar_rdata     = bar_v[bar_raddr]      ? (bar_byp ? bar_bd : bar_q)   : 8'd255;
    assign ref_rdata_ext = rbar_v[ref_raddr_ext] ? (rbar_byp ? rbar_bd : rbar_q) : 8'd255;

    reg  [7:0]  fir_addr;
    wire [17:0] fir_data;
    sonar_rom_fir  u_fir  (.clk(clk), .addr(fir_addr),  .data(fir_data));
    reg  [8:0]  hann_addr;
    wire [17:0] hann_data;
    sonar_rom_hann u_hann (.clk(clk), .addr(hann_addr), .data(hann_data));

    // ---------------------------------------------------------------- FFT / dB / div / sqrt
    reg         fft_ld_we;
    reg  [8:0]  fft_ld_addr;
    reg  signed [23:0] fft_ld_re;
    reg         fft_start;
    wire        fft_busy, fft_done;
    reg  [8:0]  fft_rd_addr;
    wire signed [23:0] fft_re, fft_im;
    sonar_fft512 u_fft (
        .clk(clk), .rst(rst), .ld_we(fft_ld_we), .ld_addr(fft_ld_addr), .ld_re(fft_ld_re),
        .start(fft_start), .busy(fft_busy), .done(fft_done),
        .rd_addr(fft_rd_addr), .rd_re(fft_re), .rd_im(fft_im));

    reg  [47:0] db_in;
    reg         db_go;
    wire [7:0]  db_code;
    wire        db_done;
    sonar_dbcode u_db (.clk(clk), .rst(rst), .go(db_go), .p(db_in), .done(db_done), .code(db_code));

    reg         div_start;
    reg  [38:0] div_num;
    reg  [8:0]  div_den;
    wire        div_busy, div_done;
    wire [38:0] div_q;
    wire [8:0]  div_r;
    sonar_div39 u_div (.clk(clk), .rst(rst), .start(div_start), .dividend(div_num), .divisor(div_den),
                       .busy(div_busy), .done(div_done), .quotient(div_q), .remainder(div_r));

    reg         sq_start;
    reg  [31:0] sq_x;
    wire        sq_busy, sq_done;
    wire [16:0] sq_root;
    sonar_isqrt32 u_sq (.clk(clk), .rst(rst), .start(sq_start), .x(sq_x), .busy(sq_busy), .done(sq_done), .root(sq_root));

    // ---------------------------------------------------------------- state
    localparam [4:0] S_IDLE = 5'd0, S_START = 5'd1, S_DIV6 = 5'd2, S_DIV480 = 5'd3, S_RD = 5'd4,
                     S_W1 = 5'd5, S_X = 5'd6, S_E = 5'd7, S_EDIV = 5'd8, S_ESQ = 5'd9, S_D = 5'd10,
                     S_FIR = 5'd11, S_DEC = 5'd12, S_FRAME = 5'd13, S_WIN = 5'd14, S_FFT = 5'd15,
                     S_BIN = 5'd16, S_FIN = 5'd17, S_REF = 5'd18, S_NEXT = 5'd19, S_DIVW = 5'd20,
                     S_SUB0 = 5'd21, S_SUB1 = 5'd22, S_SUB2 = 5'd23, S_SUB3 = 5'd24, S_SUB4 = 5'd25;
    reg [4:0]  st;
    assign idle = (st == S_IDLE) && (q_cnt == 3'd0);
    assign q_pop = (st == S_IDLE) && (q_cnt != 3'd0);

    reg        p_narrow, p_wide, p_rstart, p_rclear;
    reg        have;
    reg [7:0]  prev_sess, prev_epoch;
    reg        prev_src, c_src;           // S8
    reg [31:0] prev_first;
    reg [12:0] cc, cs;
    reg [1:0]  c_slot;
    reg [7:0]  c_sess, c_epoch;
    reg [31:0] c_first;
    reg [7:0]  c_cause;
    reg [6:0]  j;
    reg [31:0] n, dq, qq, last_n;
    reg [2:0]  r6;
    reg [8:0]  r480;
    reg [38:0] eacc;
    reg [1:0]  divsel;               // 0: /6, 1: /480 (block start), 2: energy

    // FIR / window pipelines
    reg [9:0]  pi;                   // issue index
    reg        v1, v2, v3;
    reg [8:0]  t1, t2, t3;
    reg signed [42:0] facc;
    reg signed [33:0] fprod;
    reg signed [36:0] wprod;

    // bins
    reg        bin_ref;              // 0: FFT frame, 1: reference pass
    reg [8:0]  k;
    reg [3:0]  kp;
    reg [47:0] binP;
    reg [51:0] r_old;
    reg [47:0] sq_re, sq_im;
    reg [1:0]  bcfg;
    reg [47:0] gmax, pkP;
    reg [7:0]  gcode, pk_k, pk_code;
    reg        pk_have;
    reg [1:0]  acc_mode;             // 0 none, 1 start (store), 2 add
    reg        f_valid, f_stat;
    reg [7:0]  f_peak_k, f_peak_code;
    // S6: sub-bin estimate
    reg [47:0] pv_p, pk_l, pk_r, sb_pn;
    reg        pk_nr;                // the bin after the running peak is still to be taken as P[k+1]
    reg        sb_s;                 // 1: left neighbour (s = -1)
    reg [48:0] sb_rem;
    reg [7:0]  sb_r;
    reg [3:0]  sb_i;
    reg        sb_z;                 // d7 = 0
    reg [6:0]  sb_d7;
    reg [14:0] sb_q;
    reg [15:0] sb_t;
    function [6:0] sub_lut;
        input [7:0] r;
        case (r)
            8'd65: sub_lut = 7'd1;
            8'd66: sub_lut = 7'd2;
            8'd67: sub_lut = 7'd2;
            8'd68: sub_lut = 7'd3;
            8'd69: sub_lut = 7'd4;
            8'd70: sub_lut = 7'd4;
            8'd71: sub_lut = 7'd5;
            8'd72: sub_lut = 7'd5;
            8'd73: sub_lut = 7'd6;
            8'd74: sub_lut = 7'd7;
            8'd75: sub_lut = 7'd7;
            8'd76: sub_lut = 7'd8;
            8'd77: sub_lut = 7'd8;
            8'd78: sub_lut = 7'd9;
            8'd79: sub_lut = 7'd9;
            8'd80: sub_lut = 7'd10;
            8'd81: sub_lut = 7'd11;
            8'd82: sub_lut = 7'd11;
            8'd83: sub_lut = 7'd12;
            8'd84: sub_lut = 7'd12;
            8'd85: sub_lut = 7'd13;
            8'd86: sub_lut = 7'd13;
            8'd87: sub_lut = 7'd14;
            8'd88: sub_lut = 7'd14;
            8'd89: sub_lut = 7'd15;
            8'd90: sub_lut = 7'd15;
            8'd91: sub_lut = 7'd16;
            8'd92: sub_lut = 7'd16;
            8'd93: sub_lut = 7'd17;
            8'd94: sub_lut = 7'd17;
            8'd95: sub_lut = 7'd18;
            8'd96: sub_lut = 7'd18;
            8'd97: sub_lut = 7'd19;
            8'd98: sub_lut = 7'd19;
            8'd99: sub_lut = 7'd19;
            8'd100: sub_lut = 7'd20;
            8'd101: sub_lut = 7'd20;
            8'd102: sub_lut = 7'd21;
            8'd103: sub_lut = 7'd21;
            8'd104: sub_lut = 7'd22;
            8'd105: sub_lut = 7'd22;
            8'd106: sub_lut = 7'd23;
            8'd107: sub_lut = 7'd23;
            8'd108: sub_lut = 7'd23;
            8'd109: sub_lut = 7'd24;
            8'd110: sub_lut = 7'd24;
            8'd111: sub_lut = 7'd25;
            8'd112: sub_lut = 7'd25;
            8'd113: sub_lut = 7'd25;
            8'd114: sub_lut = 7'd26;
            8'd115: sub_lut = 7'd26;
            8'd116: sub_lut = 7'd27;
            8'd117: sub_lut = 7'd27;
            8'd118: sub_lut = 7'd27;
            8'd119: sub_lut = 7'd28;
            8'd120: sub_lut = 7'd28;
            8'd121: sub_lut = 7'd29;
            8'd122: sub_lut = 7'd29;
            8'd123: sub_lut = 7'd29;
            8'd124: sub_lut = 7'd30;
            8'd125: sub_lut = 7'd30;
            8'd126: sub_lut = 7'd31;
            8'd127: sub_lut = 7'd31;
            8'd128: sub_lut = 7'd31;
            8'd129: sub_lut = 7'd32;
            8'd130: sub_lut = 7'd32;
            8'd131: sub_lut = 7'd32;
            8'd132: sub_lut = 7'd33;
            8'd133: sub_lut = 7'd33;
            8'd134: sub_lut = 7'd33;
            8'd135: sub_lut = 7'd34;
            8'd136: sub_lut = 7'd34;
            8'd137: sub_lut = 7'd34;
            8'd138: sub_lut = 7'd35;
            8'd139: sub_lut = 7'd35;
            8'd140: sub_lut = 7'd35;
            8'd141: sub_lut = 7'd36;
            8'd142: sub_lut = 7'd36;
            8'd143: sub_lut = 7'd36;
            8'd144: sub_lut = 7'd37;
            8'd145: sub_lut = 7'd37;
            8'd146: sub_lut = 7'd37;
            8'd147: sub_lut = 7'd38;
            8'd148: sub_lut = 7'd38;
            8'd149: sub_lut = 7'd38;
            8'd150: sub_lut = 7'd39;
            8'd151: sub_lut = 7'd39;
            8'd152: sub_lut = 7'd39;
            8'd153: sub_lut = 7'd40;
            8'd154: sub_lut = 7'd40;
            8'd155: sub_lut = 7'd40;
            8'd156: sub_lut = 7'd40;
            8'd157: sub_lut = 7'd41;
            8'd158: sub_lut = 7'd41;
            8'd159: sub_lut = 7'd41;
            8'd160: sub_lut = 7'd42;
            8'd161: sub_lut = 7'd42;
            8'd162: sub_lut = 7'd42;
            8'd163: sub_lut = 7'd43;
            8'd164: sub_lut = 7'd43;
            8'd165: sub_lut = 7'd43;
            8'd166: sub_lut = 7'd43;
            8'd167: sub_lut = 7'd44;
            8'd168: sub_lut = 7'd44;
            8'd169: sub_lut = 7'd44;
            8'd170: sub_lut = 7'd45;
            8'd171: sub_lut = 7'd45;
            8'd172: sub_lut = 7'd45;
            8'd173: sub_lut = 7'd45;
            8'd174: sub_lut = 7'd46;
            8'd175: sub_lut = 7'd46;
            8'd176: sub_lut = 7'd46;
            8'd177: sub_lut = 7'd46;
            8'd178: sub_lut = 7'd47;
            8'd179: sub_lut = 7'd47;
            8'd180: sub_lut = 7'd47;
            8'd181: sub_lut = 7'd48;
            8'd182: sub_lut = 7'd48;
            8'd183: sub_lut = 7'd48;
            8'd184: sub_lut = 7'd48;
            8'd185: sub_lut = 7'd49;
            8'd186: sub_lut = 7'd49;
            8'd187: sub_lut = 7'd49;
            8'd188: sub_lut = 7'd49;
            8'd189: sub_lut = 7'd50;
            8'd190: sub_lut = 7'd50;
            8'd191: sub_lut = 7'd50;
            8'd192: sub_lut = 7'd50;
            8'd193: sub_lut = 7'd51;
            8'd194: sub_lut = 7'd51;
            8'd195: sub_lut = 7'd51;
            8'd196: sub_lut = 7'd51;
            8'd197: sub_lut = 7'd52;
            8'd198: sub_lut = 7'd52;
            8'd199: sub_lut = 7'd52;
            8'd200: sub_lut = 7'd52;
            8'd201: sub_lut = 7'd53;
            8'd202: sub_lut = 7'd53;
            8'd203: sub_lut = 7'd53;
            8'd204: sub_lut = 7'd53;
            8'd205: sub_lut = 7'd53;
            8'd206: sub_lut = 7'd54;
            8'd207: sub_lut = 7'd54;
            8'd208: sub_lut = 7'd54;
            8'd209: sub_lut = 7'd54;
            8'd210: sub_lut = 7'd55;
            8'd211: sub_lut = 7'd55;
            8'd212: sub_lut = 7'd55;
            8'd213: sub_lut = 7'd55;
            8'd214: sub_lut = 7'd56;
            8'd215: sub_lut = 7'd56;
            8'd216: sub_lut = 7'd56;
            8'd217: sub_lut = 7'd56;
            8'd218: sub_lut = 7'd56;
            8'd219: sub_lut = 7'd57;
            8'd220: sub_lut = 7'd57;
            8'd221: sub_lut = 7'd57;
            8'd222: sub_lut = 7'd57;
            8'd223: sub_lut = 7'd57;
            8'd224: sub_lut = 7'd58;
            8'd225: sub_lut = 7'd58;
            8'd226: sub_lut = 7'd58;
            8'd227: sub_lut = 7'd58;
            8'd228: sub_lut = 7'd59;
            8'd229: sub_lut = 7'd59;
            8'd230: sub_lut = 7'd59;
            8'd231: sub_lut = 7'd59;
            8'd232: sub_lut = 7'd59;
            8'd233: sub_lut = 7'd60;
            8'd234: sub_lut = 7'd60;
            8'd235: sub_lut = 7'd60;
            8'd236: sub_lut = 7'd60;
            8'd237: sub_lut = 7'd60;
            8'd238: sub_lut = 7'd61;
            8'd239: sub_lut = 7'd61;
            8'd240: sub_lut = 7'd61;
            8'd241: sub_lut = 7'd61;
            8'd242: sub_lut = 7'd61;
            8'd243: sub_lut = 7'd62;
            8'd244: sub_lut = 7'd62;
            8'd245: sub_lut = 7'd62;
            8'd246: sub_lut = 7'd62;
            8'd247: sub_lut = 7'd62;
            8'd248: sub_lut = 7'd63;
            8'd249: sub_lut = 7'd63;
            8'd250: sub_lut = 7'd63;
            8'd251: sub_lut = 7'd63;
            8'd252: sub_lut = 7'd63;
            8'd253: sub_lut = 7'd64;
            8'd254: sub_lut = 7'd64;
            8'd255: sub_lut = 7'd64;
            default: sub_lut = 7'd0;
        endcase
    endfunction

    // reference bookkeeping
    reg [7:0]  ref_wait;
    reg [7:0]  ri_sess, ri_epoch;
    reg [1:0]  ri_cfg;

    function [8:0] bitrev9;
        input [8:0] v;
        bitrev9 = {v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]};
    endfunction

    function signed [17:0] sat18;
        input signed [42:0] v;
        sat18 = (v > 43'sd131071) ? 18'sd131071 : (v < -43'sd131072) ? -18'sd131072 : v[17:0];
    endfunction

    function signed [23:0] sat24w;
        input signed [36:0] v;
        sat24w = (v > 37'sd8388607) ? 24'sd8388607 : (v < -37'sd8388608) ? -24'sd8388608 : v[23:0];
    endfunction

    wire [12:0] cc_inc  = (cc == 13'h1FFF) ? cc : cc + 1'b1;
    wire [12:0] cs_inc  = (cs == 13'h1FFF) ? cs : cs + 1'b1;
    wire        c_hard  = c_cause != 8'h00 && c_cause != 8'hA0;
    wire signed [15:0] x_s = ana_rdata;
    wire [31:0] x_sq = x_s * x_s;
    wire        contig = have && c_sess == prev_sess && c_src == prev_src && c_first == prev_first + 32'd64;
    wire        blk_hd_src   = q_head[58];
    wire [1:0]  blk_hd_slot  = q_head[57:56];
    wire [7:0]  blk_hd_sess  = q_head[55:48];
    wire [31:0] blk_hd_first = q_head[47:16];
    wire [7:0]  blk_hd_epoch = q_head[15:8];
    wire [7:0]  blk_hd_cause = q_head[7:0];
    wire        match = ri_sess == c_sess && ri_epoch == c_epoch && ri_cfg == cfg;

    task ref_event;
        input [2:0] s_;
        input [2:0] r_;
        input [4:0] c_;
        begin
            ref_state  <= s_;
            ref_reason <= r_;
            ref_cnt    <= c_;
            ref_ev     <= 1'b1;
            ref_ev_n   <= last_n;
        end
    endtask

    integer ii;

    // O1: the bar writes of the S_BIN bin step (kp = 7: the case default below), same conditions and values
    always @* begin
        bar_we = 1'b0; bar_wa = 7'd0; bar_wd = 8'd0; rbar_we = 1'b0; rbar_wa = 7'd0; rbar_wd = 8'd0;
        if (st == S_BIN && kp > 4'd6) begin
            if (bcfg == 2'd1) begin
                if (k >= 9'd12 && k <= 9'd75) begin
                    if (bin_ref) begin rbar_we = 1'b1; rbar_wa = {~ref_page, k[5:0] - 6'd12}; rbar_wd = db_code; end
                    else         begin bar_we  = 1'b1; bar_wa  = {~fr_page,  k[5:0] - 6'd12}; bar_wd  = db_code; end
                end
            end else if (k[1:0] == 2'd3) begin
                if (bin_ref) begin rbar_we = 1'b1; rbar_wa = {~ref_page, k[7:2]}; rbar_wd = (binP > gmax) ? db_code : gcode; end
                else         begin bar_we  = 1'b1; bar_wa  = {~fr_page,  k[7:2]}; bar_wd  = (binP > gmax) ? db_code : gcode; end
            end
        end
    end
    // O1: valid bits (reset: all invalid = 255; S_FRAME without a valid window: the next page's 64 entries)
    always @(posedge clk or posedge rst)
        if (rst) begin
            bar_v <= 128'd0; rbar_v <= 128'd0;
        end else begin
            if (st == S_FRAME && !(cc >= FRAME_SPAN)) begin
                if (fr_page) bar_v[63:0] <= 64'd0;            // {~fr_page, bar}: page 0 = entries 0..63
                else         bar_v[127:64] <= 64'd0;
            end
            if (bar_we)  bar_v[bar_wa]   <= 1'b1;
            if (rbar_we) rbar_v[rbar_wa] <= 1'b1;
        end

    // S8 bin tap: the bin step of a frame pass (S_BIN, kp = 7, the clock the bars / peak take binP of bin k)
    assign bin_v = st == S_BIN && kp == 4'd7 && !bin_ref;
    assign bin_k = k[7:0];
    assign bin_p = binP;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st <= S_IDLE;
            cfg <= 2'd2;
            p_narrow <= 1'b0; p_wide <= 1'b0; p_rstart <= 1'b0; p_rclear <= 1'b0;
            have <= 1'b0; prev_sess <= 8'd0; prev_epoch <= 8'd0; prev_first <= 32'd0;
            prev_src <= 1'b0; c_src <= 1'b0; ana_rsrc <= 1'b0; fr_src <= 1'b0;
            cc <= 13'd0; cs <= 13'd0; c_slot <= 2'd0; c_sess <= 8'd0; c_epoch <= 8'd0; c_first <= 32'd0;
            c_cause <= 8'd0;
            j <= 7'd0; n <= 32'd0; dq <= 32'd0; qq <= 32'd0; last_n <= 32'd0; r6 <= 3'd0; r480 <= 9'd0;
            eacc <= 39'd0; divsel <= 2'd0;
            pi <= 10'd0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0; t1 <= 9'd0; t2 <= 9'd0; t3 <= 9'd0;
            facc <= 43'sd0; fprod <= 34'sd0; wprod <= 37'sd0;
            bin_ref <= 1'b0; k <= 9'd0; kp <= 4'd0; binP <= 48'd0; r_old <= 52'd0; sq_re <= 48'd0; sq_im <= 48'd0;
            bcfg <= 2'd2; gmax <= 48'd0; pkP <= 48'd0; gcode <= 8'd0; pk_k <= 8'd0; pk_code <= 8'd255; pk_have <= 1'b0;
            acc_mode <= 2'd0; f_valid <= 1'b0; f_stat <= 1'b0; f_peak_k <= 8'd0; f_peak_code <= 8'd255;
            ref_wait <= 8'd0; ri_sess <= 8'd0; ri_epoch <= 8'd0; ri_cfg <= 2'd0;
            ana_raddr <= 8'd0;
            hist_we <= 1'b0; hist_waddr <= 8'd0; hist_wdata <= 16'd0; hist_raddr <= 8'd0;
            dring_we <= 1'b0; dring_waddr <= 9'd0; dring_wdata <= 18'd0; dring_raddr <= 9'd0;
            racc_we <= 1'b0; racc_waddr <= 8'd0; racc_wdata <= 52'd0; racc_raddr <= 8'd0;
            fir_addr <= 8'd0; hann_addr <= 9'd0;
            fft_ld_we <= 1'b0; fft_ld_addr <= 9'd0; fft_ld_re <= 24'sd0; fft_start <= 1'b0; fft_rd_addr <= 9'd0;
            db_in <= 48'd0; db_go <= 1'b0;
            div_start <= 1'b0; div_num <= 39'd0; div_den <= 9'd1; sq_start <= 1'b0; sq_x <= 32'd0;
            dec_valid <= 1'b0; dec_sess <= 8'd0; dec_n <= 32'd0; dec_d <= 32'd0; dec_y <= 18'sd0; dec_ok <= 1'b0;
            en_valid <= 1'b0; en_sess <= 8'd0; en_q <= 32'd0; en_first <= 32'd0; en_ok <= 1'b0; en_epoch <= 8'd0; en_rms <= 17'd0;
            en_adj <= 1'b0; fr_stat <= 1'b0;
            fr_done <= 1'b0; fr_seq <= 16'd0; fr_sess <= 8'd0; fr_n <= 32'd0; fr_d <= 32'd0; fr_valid <= 1'b0;
            fr_epoch <= 8'd0; fr_cfg <= 2'd0; fr_first <= 32'd0; fr_last <= 32'd0; fr_peak_k <= 8'd0;
            fr_peak_code <= 8'd255; fr_page <= 1'b0;
            fr_peak_t <= 16'd0; fr_sub_r <= 8'd0; fr_sub_d <= 8'sd0;
            pv_p <= 48'd0; pk_l <= 48'd0; pk_r <= 48'd0; sb_pn <= 48'd0; pk_nr <= 1'b0; sb_s <= 1'b0;
            sb_rem <= 49'd0; sb_r <= 8'd0; sb_i <= 4'd0; sb_z <= 1'b0; sb_d7 <= 7'd0; sb_q <= 15'd0; sb_t <= 16'd0;
            ref_ev <= 1'b0; ref_ev_n <= 32'd0; ref_state <= RF_NONE; ref_reason <= RS_NONE; ref_cnt <= 5'd0;
            ref_frozen <= 1'b0; ref_seq <= 16'd0; ref_sess <= 8'd0; ref_epoch <= 8'd0; ref_cfg <= 2'd0;
            ref_first <= 32'd0; ref_last <= 32'd0; ref_peak_k <= 8'd0; ref_peak_code <= 8'd255; ref_page <= 1'b0;
        end else begin
            hist_we <= 1'b0; dring_we <= 1'b0; racc_we <= 1'b0; fft_ld_we <= 1'b0; fft_start <= 1'b0;
            db_go <= 1'b0; div_start <= 1'b0; sq_start <= 1'b0;
            dec_valid <= 1'b0; en_valid <= 1'b0; fr_done <= 1'b0; ref_ev <= 1'b0;
            if (ctl_narrow)    p_narrow <= 1'b1;
            if (ctl_wide)      p_wide   <= 1'b1;
            if (ctl_ref_start) p_rstart <= 1'b1;
            if (ctl_ref_clear) p_rclear <= 1'b1;

            case (st)
            // ---------------------------------------------------------- block start
            S_IDLE: if (q_cnt != 3'd0) begin
                c_slot <= blk_hd_slot; c_sess <= blk_hd_sess; c_first <= blk_hd_first; c_src <= blk_hd_src;
                c_epoch <= blk_hd_epoch; c_cause <= blk_hd_cause;
                // pending controls (model: events before this block), one event per block
                if (p_narrow) cfg <= 2'd1;
                if (p_wide)   cfg <= 2'd2;
                p_narrow <= 1'b0; p_wide <= 1'b0; p_rclear <= 1'b0; p_rstart <= 1'b0;
                if (p_rstart) begin
                    ref_frozen <= 1'b0;
                    ref_wait   <= 8'd0;
                    ref_event(RF_WAIT, RS_NONE, 5'd0);
                end else if (p_rclear) begin
                    ref_frozen <= 1'b0;
                    ref_event(RF_NONE, RS_NONE, 5'd0);
                end
                st <= S_START;
            end
            S_START: begin
                // A-session change (model: before the clean-run update)
                if (have && (c_sess != prev_sess || c_src != prev_src)) begin
                    if (ref_state == RF_WAIT || ref_state == RF_COLLECT)
                        ref_event(RF_FAIL, RS_RESTART, ref_cnt);
                    else if (ref_state == RF_FROZEN) begin
                        ref_frozen <= 1'b0;
                        ref_event(RF_NONE, RS_RESTART, ref_cnt);
                    end
                end
                if (c_hard || !contig || (have && c_epoch != prev_epoch && c_cause != 8'hA0))
                    cc <= 13'd0;
                if (c_cause != 8'h00 || !contig || (have && c_epoch != prev_epoch))
                    cs <= 13'd0;
                have <= 1'b1; prev_sess <= c_sess; prev_first <= c_first; prev_epoch <= c_epoch; prev_src <= c_src;
                div_num <= {7'd0, c_first}; div_den <= 9'd6; div_start <= 1'b1; divsel <= 2'd0;
                st <= S_DIVW;
            end
            S_DIVW: st <= S_DIV6;                          // divider sees start
            S_DIV6: if (div_done) begin
                if (divsel == 2'd0) begin
                    dq <= div_q[31:0]; r6 <= div_r[2:0];
                    div_num <= {7'd0, c_first}; div_den <= 9'd480; div_start <= 1'b1; divsel <= 2'd1;
                    st <= S_DIVW;
                end else begin
                    qq <= div_q[31:0]; r480 <= div_r;
                    n <= c_first; j <= 7'd0;
                    st <= S_RD;
                end
            end

            // ---------------------------------------------------------- one sample
            S_RD: begin ana_raddr <= {c_slot, j[5:0]}; ana_rsrc <= c_src; st <= S_W1; end
            S_W1: st <= S_X;
            S_X: begin
                last_n <= n;
                if (!c_hard) cc <= cc_inc;
                if (c_cause == 8'h00) cs <= cs_inc;
                hist_we <= 1'b1; hist_waddr <= n[7:0]; hist_wdata <= ana_rdata;
                eacc <= (r480 == 9'd0) ? {7'd0, x_sq} : eacc + {7'd0, x_sq};
                st <= S_E;
            end
            S_E: begin
                if (r480 == 9'd479) begin
                    if (cc >= 13'd480) begin
                        div_num <= eacc; div_den <= 9'd480; div_start <= 1'b1;
                        st <= S_EDIV;
                    end else begin
                        en_valid <= 1'b1; en_sess <= c_sess; en_q <= qq; en_first <= n - 32'd479;
                        en_ok <= 1'b0; en_epoch <= c_epoch; en_rms <= 17'd0; en_adj <= 1'b0;
                        st <= S_D;
                    end
                end else
                    st <= S_D;
            end
            S_EDIV: if (div_done) begin sq_x <= div_q[31:0]; sq_start <= 1'b1; st <= S_ESQ; end
            S_ESQ: if (sq_done) begin
                en_valid <= 1'b1; en_sess <= c_sess; en_q <= qq; en_first <= n - 32'd479;
                en_ok <= 1'b1; en_epoch <= c_epoch; en_rms <= sq_root; en_adj <= cs < 13'd480;
                st <= S_D;
            end
            S_D: begin
                if (r6 == 3'd0) begin
                    pi <= 10'd0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0; facc <= 43'sd0;
                    st <= S_FIR;
                end else
                    st <= S_NEXT;
            end

            // ---------------------------------------------------------- decimator
            S_FIR: begin
                if (pi < FIR_TAPS) begin
                    hist_raddr <= n[7:0] - pi[7:0];
                    fir_addr   <= pi[7:0];
                    pi <= pi + 1'b1;
                    v1 <= 1'b1;
                end else
                    v1 <= 1'b0;
                v2 <= v1;
                if (v2) fprod <= $signed(hist_rdata) * $signed(fir_data);
                v3 <= v2;
                if (v3) facc <= facc + fprod;
                if (pi == FIR_TAPS && !v1 && !v2 && !v3)
                    st <= S_DEC;
            end
            S_DEC: begin
                dring_we <= 1'b1; dring_waddr <= dq[8:0];
                dring_wdata <= sat18((facc + 43'sd16384) >>> 15);
                dec_valid <= 1'b1; dec_sess <= c_sess; dec_n <= n; dec_d <= dq;
                dec_y <= sat18((facc + 43'sd16384) >>> 15); dec_ok <= cc >= FIR_TAPS;
                if (dq[7:0] == 8'hFF && dq >= 32'd511)
                    st <= S_FRAME;
                else
                    st <= S_NEXT;
            end

            // ---------------------------------------------------------- frame
            S_FRAME: begin
                f_valid <= cc >= FRAME_SPAN;
                f_stat  <= cs >= FRAME_SPAN;
                fr_sess <= c_sess; fr_src <= c_src; fr_n <= n; fr_d <= dq; fr_epoch <= c_epoch; fr_cfg <= cfg;
                fr_first <= n - (FRAME_SPAN - 1); fr_last <= n;
                acc_mode <= (cs >= FRAME_SPAN && ref_state == RF_WAIT) ? 2'd1 :
                            (cs >= FRAME_SPAN && ref_state == RF_COLLECT && match) ? 2'd2 : 2'd0;
                if (cc >= FRAME_SPAN) begin
                    pi <= 10'd0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0;
                    st <= S_WIN;
                end else begin
                    // O1: the next page's bars are cleared through the valid bits (see above)
                    f_peak_k <= 8'd0; f_peak_code <= 8'd255;
                    st <= S_FIN;
                end
            end
            S_WIN: begin
                if (pi < 10'd512) begin
                    dring_raddr <= dq[8:0] - 9'd511 + pi[8:0];
                    hann_addr   <= pi[8:0];
                    t1 <= pi[8:0];
                    v1 <= 1'b1;
                    pi <= pi + 1'b1;
                end else
                    v1 <= 1'b0;
                v2 <= v1; t2 <= t1;
                if (v2) wprod <= $signed(dring_rdata) * $signed({1'b0, hann_data});
                v3 <= v2; t3 <= t2;
                if (v3) begin
                    fft_ld_we <= 1'b1; fft_ld_addr <= bitrev9(t3);
                    fft_ld_re <= sat24w((wprod + 37'sd2048) >>> 12);
                end
                if (pi == 10'd512 && !v1 && !v2 && !v3) begin
                    fft_start <= 1'b1;
                    st <= S_FFT;
                end
            end
            S_FFT: if (fft_done) begin
                bin_ref <= 1'b0; bcfg <= cfg; k <= 9'd0; kp <= 4'd0; pk_have <= 1'b0;
                pv_p <= 48'd0; pk_l <= 48'd0; pk_r <= 48'd0; pk_nr <= 1'b0;
                st <= S_BIN;
            end

            // ---------------------------------------------------------- bins (frame or reference)
            S_BIN: begin
                kp <= kp + 1'b1;
                case (kp)
                    4'd0: begin fft_rd_addr <= k; racc_raddr <= k[7:0]; end
                    4'd1: ;
                    4'd2: ;
                    4'd3: begin
                        sq_re <= $signed(fft_re) * $signed(fft_re);
                        sq_im <= $signed(fft_im) * $signed(fft_im);
                        r_old <= racc_rdata;
                    end
                    4'd4: begin
                        if (bin_ref)
                            binP <= r_old[51:4];
                        else
                            binP <= (k == 9'd0) ? ((sq_re + sq_im) >> 2) : (sq_re + sq_im);
                    end
                    4'd5: begin
                        db_in <= binP; db_go <= 1'b1;
                        if (!bin_ref && acc_mode != 2'd0) begin
                            racc_we <= 1'b1; racc_waddr <= k[7:0];
                            racc_wdata <= (acc_mode == 2'd1) ? {4'd0, binP} : r_old + {4'd0, binP};
                        end
                    end
                    4'd6: if (!db_done) kp <= kp;           // wait for the dB code
                    default: begin                         // 7: bars / peak
                        kp <= 4'd0;
                        // peak (first maximum)
                        pv_p <= binP;                                   // S6: P[k-1] of the next bin
                        if ((bcfg == 2'd1 ? (k >= 9'd12 && k <= 9'd75) : (k >= 9'd1)) && (!pk_have || binP > pkP)) begin
                            pk_have <= 1'b1; pkP <= binP; pk_k <= k[7:0]; pk_code <= db_code;
                            pk_l <= pv_p; pk_r <= 48'd0; pk_nr <= 1'b1;   // S6
                        end else if (pk_nr) begin
                            pk_r <= binP; pk_nr <= 1'b0;                   // S6: P[k+1]
                        end
                        // bars
                        if (bcfg == 2'd1) begin
                            if (k >= 9'd12 && k <= 9'd75) begin
                                ;                                // O1: bar write through bar_we / rbar_we
                            end
                        end else begin
                            if (k[1:0] == 2'd0 || binP > gmax) begin
                                gmax <= binP; gcode <= db_code;
                            end
                            if (k[1:0] == 2'd3) begin
                                ;                                // O1: bar write through bar_we / rbar_we
                            end
                        end
                        if (k == 9'd255) begin
                            k <= 9'd0;
                            st <= bin_ref ? S_REF : S_SUB0;              // S6: sub-bin before S_FIN
                        end else
                            k <= k + 1'b1;
                    end
                endcase
            end
            // ---------------------------------------------------------- S6: sub-bin estimate (frame pass)
            S_SUB0: begin
                sb_s  <= !(pk_r >= pk_l);
                sb_pn <= (pk_r >= pk_l) ? pk_r : pk_l;
                st <= S_SUB1;
                sb_i <= 4'd0;
            end
            S_SUB1: begin
                if (sb_i == 4'd0) begin
                    sb_z   <= pkP == 48'd0 || sb_pn == 48'd0;
                    sb_rem <= {1'b0, sb_pn};
                    sb_r   <= (sb_pn >= pkP) ? 8'd255 : 8'd0;
                    sb_i   <= (sb_pn >= pkP) ? 4'd9 : 4'd1;
                end else if (sb_i != 4'd9) begin
                    // r = floor(256 Pn / P[k]) for Pn < P[k]: 8 restoring steps, MSB first
                    if ({sb_rem[47:0], 1'b0} >= {1'b0, pkP}) begin
                        sb_rem <= {sb_rem[47:0], 1'b0} - {1'b0, pkP}; sb_r <= {sb_r[6:0], 1'b1};
                    end else begin
                        sb_rem <= {sb_rem[47:0], 1'b0};               sb_r <= {sb_r[6:0], 1'b0};
                    end
                    sb_i <= sb_i + 1'b1;
                end else
                    st <= S_SUB2;
            end
            S_SUB2: begin
                sb_d7 <= sb_z ? 7'd0 : sub_lut(sb_r);
                st <= S_SUB3;
            end
            S_SUB3: begin
                sb_q <= sb_s ? {pk_k, 7'd0} - {8'd0, sb_d7} : {pk_k, 7'd0} + {8'd0, sb_d7};
                st <= S_SUB4;
            end
            S_SUB4: begin
                // (625 q + 256) >> 9, 625 = 512 + 64 + 32 + 16 + 1
                sb_t <= ({1'b0, sb_q, 9'd0} + {4'd0, sb_q, 6'd0} + {5'd0, sb_q, 5'd0} + {6'd0, sb_q, 4'd0} +
                         {10'd0, sb_q} + 25'd256) >> 9;
                st <= S_FIN;
            end
            S_FIN: begin
                if (bin_ref) begin
                    // unreachable (reference pass ends in S_REF)
                    st <= S_NEXT;
                end else begin
                    fr_valid <= f_valid;
                    fr_stat  <= f_stat;
                    fr_peak_k    <= f_valid ? pk_k : 8'd0;
                    fr_peak_code <= f_valid ? pk_code : 8'd255;
                    fr_peak_t    <= f_valid ? sb_t : 16'd0;                         // S6
                    fr_sub_r     <= (f_valid && !sb_z) ? sb_r : 8'd0;
                    fr_sub_d     <= !f_valid ? 8'sd0 : sb_s ? -$signed({1'b0, sb_d7}) : $signed({1'b0, sb_d7});
                    fr_page <= ~fr_page;
                    fr_seq  <= fr_seq + 1'b1;
                    fr_done <= 1'b1;
                    // reference state machine (model BModel._ref_frame)
                    if (ref_state == RF_WAIT) begin
                        if (f_stat) begin
                            ri_sess <= c_sess; ri_epoch <= c_epoch; ri_cfg <= cfg;
                            ref_first <= n - (FRAME_SPAN - 1);
                            ref_event(RF_COLLECT, RS_NONE, 5'd1);
                        end else if (ref_wait + 1'b1 >= 8'd64)
                            ref_event(RF_FAIL, RS_TIMEOUT, ref_cnt);
                        ref_wait <= ref_wait + 1'b1;
                        st <= S_NEXT;
                    end else if (ref_state == RF_COLLECT) begin
                        if (!f_stat) begin
                            ref_event(RF_FAIL, RS_INVALID, ref_cnt); st <= S_NEXT;
                        end else if (!match) begin
                            ref_event(RF_FAIL, RS_IDENTITY, ref_cnt); st <= S_NEXT;
                        end else begin
                            ref_cnt  <= ref_cnt + 1'b1;
                            ref_last <= n;
                            if (ref_cnt == 5'd15) begin
                                bin_ref <= 1'b1; bcfg <= ri_cfg; k <= 9'd0; kp <= 4'd0; pk_have <= 1'b0;
                                st <= S_BIN;
                            end else
                                st <= S_NEXT;
                        end
                    end else
                        st <= S_NEXT;
                end
            end
            S_REF: begin
                ref_frozen    <= 1'b1;
                ref_seq       <= ref_seq + 1'b1;
                ref_sess      <= ri_sess; ref_epoch <= ri_epoch; ref_cfg <= ri_cfg;
                ref_peak_k    <= pk_k; ref_peak_code <= pk_code;
                ref_page      <= ~ref_page;
                ref_event(RF_FROZEN, RS_NONE, 5'd16);
                st <= S_NEXT;
            end

            // ---------------------------------------------------------- advance
            S_NEXT: begin
                n <= n + 1'b1;
                if (r6 == 3'd5) begin r6 <= 3'd0; dq <= dq + 1'b1; end else r6 <= r6 + 1'b1;
                if (r480 == 9'd479) begin r480 <= 9'd0; qq <= qq + 1'b1; end else r480 <= r480 + 1'b1;
                if (j == 7'd63)
                    st <= S_IDLE;
                else begin
                    j <= j + 1'b1;
                    st <= S_RD;
                end
            end
            default: st <= S_IDLE;
            endcase
        end
    end
endmodule
