`timescale 1ns/1ps
// 任务08-S4 (from the S1..S3 sonar_payload4.v by 任务08-S4/工具/edit_payload5.py): only the live spectrum 01 may be
// built ahead while another payload is offered (pl_ready); every other type is started only when no page is
// offered. This keeps the G-11a bound B frame -> A commit <= 2 reply slots + 1 transfer (3.55 ms): with a
// non-01 payload built ahead, a frame completing meanwhile waited for a third slot (V-I first run 3.964 ms).
// Payload formats, priorities and schedules are unchanged. S1 description:

// 任务08-S1 (link V4): UI payloads 06 (page header) / 05 (row) offered by sonar_ui4 (ui_pend /
// ui_type / ui_len, bytes on ui_raddr -> ui_rdata, ui_done after the copy) are built after the
// reference and before the status text: priority 01 > 03 > 02 > 06/05 > 04.
// Board B reply payloads for link protocol V3 (task 07; generated from the task-06
// sonar_payload by 任务07开发/工具/make_payload3.py, see 任务07开发/文档/双板链路协议V3.md
// section 5): spectrum flags bit5 adjusting / bit6 stationary, energy byte 10 = adjusting
// mask, status text "SET ... | observation | REF ..." built from A's reported actual source
// (a_src_*), never from B's own requests.
// V2 description (one payload per reply, see 任务06接口V2.md):
//   01 live spectrum  (82 bytes)  after every analyser frame
//   02 reference      (82 bytes)  when frozen, then every REF_REPEAT clocks
//   03 energy batch   (12+2n, n <= 4) consecutive points of one A session / epoch
//   04 status text    (48 ASCII)  when it changes (at most every TEXT_MIN clocks) and
//                                  every TEXT_REPEAT clocks
// Priority 01 > 03 > 02 > 04. Two 256-byte pages in a RAM: one is offered to the link
// (pl_ready) while the next is built in the other; the link reads the taken page during
// its transaction.
module sonar_payload5 #(
    parameter integer REF_REPEAT  = 25000000,      // 0.5 s
    parameter integer TEXT_MIN    = 5000000,       // 0.1 s
    parameter integer TEXT_REPEAT = 50000000       // 1 s
) (
    input  wire        clk,
    input  wire        rst,
    // analyser
    input  wire        fr_done,
    input  wire [15:0] fr_seq,
    input  wire [7:0]  fr_sess,
    input  wire        fr_valid,
    input  wire        fr_stat,
    input  wire [7:0]  fr_epoch,
    input  wire [1:0]  fr_cfg,
    input  wire [31:0] fr_first,
    input  wire [31:0] fr_last,
    input  wire [7:0]  fr_peak_k,
    input  wire [7:0]  fr_peak_code,
    input  wire        fr_page,
    output reg  [6:0]  bar_raddr,
    output wire [6:0]  bar_raddr_n,            // O1: the D input of bar_raddr (analyser RAM read address)
    input  wire [7:0]  bar_rdata,              // combinational
    input  wire        ref_ev,
    input  wire [2:0]  ref_state,
    input  wire [2:0]  ref_reason,
    input  wire [4:0]  ref_cnt,
    input  wire        ref_frozen,
    input  wire [15:0] ref_seq,
    input  wire [7:0]  ref_sess,
    input  wire [7:0]  ref_epoch,
    input  wire [1:0]  ref_cfg,
    input  wire [31:0] ref_first,
    input  wire [31:0] ref_last,
    input  wire [7:0]  ref_peak_k,
    input  wire [7:0]  ref_peak_code,
    input  wire        ref_page,
    output reg  [6:0]  ref_raddr,
    output wire [6:0]  ref_raddr_n,            // O1: the D input of ref_raddr
    input  wire [7:0]  ref_rdata,              // combinational
    input  wire        en_valid,
    input  wire [7:0]  en_sess,
    input  wire [31:0] en_q,
    input  wire        en_ok,
    input  wire [7:0]  en_epoch,
    input  wire [16:0] en_rms,
    input  wire        en_adj,
    // A's actual source (link V3 A bytes 152-157)
    input  wire [7:0]  a_src_flags,
    input  wire [7:0]  a_src_mode,
    input  wire [10:0] a_src_fa,
    input  wire [10:0] a_src_fb,
    input  wire [1:0]  cfg,
    // V4 UI payloads (sonar_ui4)
    input  wire        ui_pend,
    input  wire [7:0]  ui_type,
    input  wire [7:0]  ui_len,
    output wire [5:0]  ui_raddr,
    input  wire [7:0]  ui_rdata,
    output reg         ui_done,
    // link
    output reg         pl_ready,
    output reg         pl_page,
    output reg  [7:0]  pl_type,
    output reg  [7:0]  pl_len,
    input  wire        pl_take,
    input  wire        tx_start,               // every CS fall (with or without take)
    input  wire [8:0]  pl_raddr,
    output reg  [7:0]  pl_rdata,
    output reg  [15:0] energy_dropped
);
    // ---------------------------------------------------------------- payload RAM
    reg  [7:0] pmem [0:511];
    reg        pw_we;
    reg  [8:0] pw_addr;
    reg  [7:0] pw_data;
    always @(posedge clk) begin
        if (pw_we) pmem[pw_addr] <= pw_data;
        pl_rdata <= pmem[pl_raddr];
    end

    // ---------------------------------------------------------------- live / ref snapshots
    reg        live_pend;
    reg [15:0] lv_seq;  reg [7:0] lv_sess, lv_epoch, lv_pk, lv_pc; reg lv_valid, lv_stat; reg [1:0] lv_cfg;
    reg [31:0] lv_first, lv_last; reg lv_page;
    reg        ref_pend;
    reg [31:0] ref_timer;
    reg [15:0] ref_sent_seq;

    // ---------------------------------------------------------------- energy batches (n <= 4)
    reg [2:0]  ea_n;  reg [31:0] ea_q; reg [7:0] ea_sess, ea_epoch; reg [3:0] ea_mask, ea_adj; reg [63:0] ea_rms;
    reg        eb_full; reg [2:0] eb_n; reg [31:0] eb_q; reg [7:0] eb_sess, eb_epoch; reg [3:0] eb_mask, eb_adj;
    reg [63:0] eb_rms; reg [15:0] eb_seq;
    wire       ea_fits = ea_n != 3'd0 && ea_n != 3'd4 && en_q == ea_q + ea_n && en_sess == ea_sess &&
                         en_epoch == ea_epoch;
    wire [15:0] en_rms16 = en_rms[16] ? 16'hFFFF : en_rms[15:0];   // rms <= 32768 always fits

    // ---------------------------------------------------------------- status text (48 chars)
    reg [7:0]  txt [0:47];
    reg        txt_dirty, txt_pend;
    reg [31:0] txt_timer;
    reg        last_valid, last_stat; reg [7:0] last_pk, last_pc;
    reg [7:0]  src_seen_flags, src_seen_mode; reg [10:0] src_seen_fa, src_seen_fb;

    // decimal digits of a 16-bit value by repeated subtraction, 5 digits
    reg        bcd_go, bcd_busy;
    reg [16:0] bcd_v;
    reg [2:0]  bcd_pos;
    reg [3:0]  bcd_d [0:4];
    reg [3:0]  bcd_cnt;
    wire [16:0] pow10 = (bcd_pos == 3'd0) ? 17'd10000 : (bcd_pos == 3'd1) ? 17'd1000 :
                        (bcd_pos == 3'd2) ? 17'd100 : (bcd_pos == 3'd3) ? 17'd10 : 17'd1;

    // ---------------------------------------------------------------- builder
    localparam [2:0] B_IDLE = 3'd0, B_HDR = 3'd1, B_BARS = 3'd2, B_ENERGY = 3'd3, B_TEXT = 3'd4, B_DONE = 3'd5,
                     B_UI = 3'd6;
    reg [2:0]  bst;
    reg        bpage;                  // page being built
    reg [7:0]  bidx;
    reg [7:0]  btype, blen;
    reg        b_ref;                  // building the reference payload
    reg [7:0]  hdr [0:17];
    reg        busy_v, busy_page;       // page being read by the link in this transaction
    wire [7:0] bar_next8 = bidx - 8'd17;
    wire [5:0] bar_next  = bar_next8[5:0];
    // O1: exactly the assignments of bar_raddr / ref_raddr in the builder below (B_HDR at byte 17, B_BARS), else hold
    assign bar_raddr_n = rst ? 7'd0 : (bst == B_HDR && bidx == 8'd17) ? {lv_page, 6'd0} :
                         (bst == B_BARS) ? {lv_page, bar_next} : bar_raddr;
    assign ref_raddr_n = rst ? 7'd0 : (bst == B_HDR && bidx == 8'd17) ? {ref_page, 6'd0} :
                         (bst == B_BARS) ? {ref_page, bar_next} : ref_raddr;
    wire       page_free = !(busy_v && busy_page == bpage) && !(pl_ready && pl_page == bpage);
    integer    i;
    assign     ui_raddr = bidx[5:0];

    function [7:0] dch;                // digit -> ASCII
        input [3:0] d;
        dch = 8'h30 + {4'd0, d};
    endfunction

    // text generation state
    localparam [2:0] T_IDLE = 3'd0, T_SETA = 3'd1, T_FREQW = 3'd2, T_SETB = 3'd3, T_DBW = 3'd4, T_REF = 3'd5,
                     T_OBS = 3'd6;
    // actual source of A: 0 PIC (local picture tone), 1..4 sine/tri/square/saw (remote),
    // 5 dual, 6 cue, 7 off
    wire [1:0] s_mode  = a_src_mode[1:0];
    wire [1:0] s_model = a_src_mode[3:2];
    wire [2:0] s_kind  = (s_mode == 2'd0) ? 3'd7 : (s_mode == 2'd2) ? 3'd5 : (s_mode == 2'd3) ? 3'd6 :
                         (!a_src_flags[0] && s_model == 2'd0) ? 3'd0 : {1'b0, s_model} + 3'd1;
    reg [2:0]  tst;
    reg        t_req;
    reg [3:0]  f_d [0:4];

    task put;                          // write txt[a] .. from a constant string
        input integer a;
        input [8*19-1:0] str;
        input integer len;
        integer m;
        begin
            for (m = 0; m < len; m = m + 1)
                txt[a + m] <= str[8 * (len - 1 - m) +: 8];
        end
    endtask

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pw_we <= 1'b0; pw_addr <= 9'd0; pw_data <= 8'd0;
            pl_ready <= 1'b0; pl_page <= 1'b0; pl_type <= 8'd0; pl_len <= 8'd0;
            live_pend <= 1'b0; lv_seq <= 16'd0; lv_sess <= 8'd0; lv_epoch <= 8'd0; lv_pk <= 8'd0; lv_pc <= 8'd255;
            lv_valid <= 1'b0; lv_stat <= 1'b0; lv_cfg <= 2'd2; lv_first <= 32'd0; lv_last <= 32'd0; lv_page <= 1'b0;
            ea_adj <= 4'd0; eb_adj <= 4'd0; last_stat <= 1'b0;
            src_seen_flags <= 8'd0; src_seen_mode <= 8'd0; src_seen_fa <= 11'd0; src_seen_fb <= 11'd0;
            ref_pend <= 1'b0; ref_timer <= 32'd0; ref_sent_seq <= 16'hFFFF;
            ea_n <= 3'd0; ea_q <= 32'd0; ea_sess <= 8'd0; ea_epoch <= 8'd0; ea_mask <= 4'd0; ea_rms <= 64'd0;
            eb_full <= 1'b0; eb_n <= 3'd0; eb_q <= 32'd0; eb_sess <= 8'd0; eb_epoch <= 8'd0; eb_mask <= 4'd0;
            eb_rms <= 64'd0; eb_seq <= 16'd0; energy_dropped <= 16'd0;
            for (i = 0; i < 48; i = i + 1) txt[i] <= 8'h20;
            txt_dirty <= 1'b1; txt_pend <= 1'b0; txt_timer <= 32'd0;
            last_valid <= 1'b0; last_pk <= 8'd0; last_pc <= 8'd255;
            bcd_go <= 1'b0; bcd_busy <= 1'b0; bcd_v <= 17'd0; bcd_pos <= 3'd0; bcd_cnt <= 4'd0;
            for (i = 0; i < 5; i = i + 1) begin bcd_d[i] <= 4'd0; f_d[i] <= 4'd0; end
            bst <= B_IDLE; bpage <= 1'b0; bidx <= 8'd0; btype <= 8'd0; blen <= 8'd0; b_ref <= 1'b0;
            for (i = 0; i < 18; i = i + 1) hdr[i] <= 8'd0;
            busy_v <= 1'b0; busy_page <= 1'b0;
            bar_raddr <= 7'd0; ref_raddr <= 7'd0;
            tst <= T_IDLE; t_req <= 1'b1; ui_done <= 1'b0;
        end else begin
            pw_we <= 1'b0;
            ui_done <= 1'b0;

            // ---- offer / take
            if (tx_start) begin
                busy_v    <= pl_take;
                busy_page <= pl_page;
            end
            if (pl_take) begin
                pl_ready <= 1'b0;
            end

            // ---- live snapshot
            if (fr_done) begin
                live_pend <= 1'b1;
                lv_seq <= fr_seq; lv_sess <= fr_sess; lv_valid <= fr_valid; lv_stat <= fr_stat; lv_epoch <= fr_epoch;
                lv_cfg <= fr_cfg; lv_first <= fr_first; lv_last <= fr_last; lv_pk <= fr_peak_k;
                lv_pc <= fr_peak_code; lv_page <= fr_page;
                last_valid <= fr_valid; last_stat <= fr_stat; last_pk <= fr_peak_k; last_pc <= fr_peak_code;
                t_req <= 1'b1;
            end
            if (ref_ev) t_req <= 1'b1;
            // A's reported source changed -> rebuild the text
            src_seen_flags <= a_src_flags; src_seen_mode <= a_src_mode; src_seen_fa <= a_src_fa; src_seen_fb <= a_src_fb;
            if (src_seen_flags[0] != a_src_flags[0] || src_seen_mode[3:0] != a_src_mode[3:0] ||
                src_seen_fa != a_src_fa || src_seen_fb != a_src_fb)
                t_req <= 1'b1;

            // ---- reference schedule
            if (!ref_frozen) begin
                ref_pend <= 1'b0; ref_timer <= 32'd0;
            end else if (ref_seq != ref_sent_seq || ref_timer == REF_REPEAT) begin
                ref_pend <= 1'b1;
            end else
                ref_timer <= ref_timer + 1'b1;

            // ---- text schedule
            if (txt_timer != TEXT_REPEAT) txt_timer <= txt_timer + 1'b1;
            if ((txt_dirty && txt_timer >= TEXT_MIN) || txt_timer == TEXT_REPEAT)
                txt_pend <= 1'b1;

            // ---- energy accumulation
            if (en_valid) begin
                if (ea_fits) begin
                    ea_n <= ea_n + 1'b1;
                    ea_mask[ea_n[1:0]] <= en_ok;
                    ea_adj[ea_n[1:0]]  <= en_adj;
                    ea_rms[16 * ea_n[1:0] +: 16] <= en_rms16;
                    if (ea_n == 3'd3) begin                  // 4th point: hand over
                        if (eb_full) energy_dropped <= energy_dropped + 1'b1;
                        else begin
                            eb_full <= 1'b1; eb_n <= 3'd4; eb_q <= ea_q; eb_sess <= ea_sess; eb_epoch <= ea_epoch;
                            eb_mask <= {en_ok, ea_mask[2:0]};
                            eb_adj  <= {en_adj, ea_adj[2:0]};
                            eb_rms  <= {en_rms16, ea_rms[47:0]};
                        end
                        ea_n <= 3'd0;
                    end
                end else begin
                    if (ea_n != 3'd0) begin                  // break: hand over the partial batch
                        if (eb_full) energy_dropped <= energy_dropped + 1'b1;
                        else begin
                            eb_full <= 1'b1; eb_n <= ea_n; eb_q <= ea_q; eb_sess <= ea_sess; eb_epoch <= ea_epoch;
                            eb_mask <= ea_mask; eb_rms <= ea_rms; eb_adj <= ea_adj;
                        end
                    end
                    ea_n <= 3'd1; ea_q <= en_q; ea_sess <= en_sess; ea_epoch <= en_epoch;
                    ea_mask <= {3'd0, en_ok}; ea_rms <= {48'd0, en_rms16}; ea_adj <= {3'd0, en_adj};
                end
            end

            // ---- text generator (status line, 48 chars):
            //   0-15  set source from A's report: "SET PIC  0500HZ ", "SET SAW  0440HZ ",
            //         "SET DU 0440/0443", "SET CUE  1046HZ ", "SET OFF  ----HZ "
            //   16-34 observation: "PK dddd.dHZ -dd.dDB" / "NO VALID WINDOW    " /
            //         "PK ---- BELOW -60DB" / "ADJUSTING MIXED WIN"
            //   35-47 reference: "REF NONE     " ...
            case (tst)
                T_IDLE: if (t_req && !bcd_busy && bst != B_TEXT) begin
                    t_req <= 1'b0;
                    case (s_kind)
                        3'd0: put(0, "SET PIC  ", 9);
                        3'd1: put(0, "SET SIN  ", 9);
                        3'd2: put(0, "SET TRI  ", 9);
                        3'd3: put(0, "SET SQR  ", 9);
                        3'd4: put(0, "SET SAW  ", 9);
                        3'd5: put(0, "SET DU ", 7);
                        3'd6: put(0, "SET CUE  ", 9);
                        default: put(0, "SET OFF  ----HZ ", 16);
                    endcase
                    if (s_kind == 3'd7)
                        tst <= T_OBS;
                    else begin
                        bcd_v <= {6'd0, a_src_fa};
                        bcd_go <= 1'b1;
                        tst <= T_SETA;
                    end
                end
                T_SETA: if (!bcd_go && !bcd_busy) begin
                    if (s_kind == 3'd5) begin
                        txt[7] <= dch(bcd_d[1]); txt[8] <= dch(bcd_d[2]); txt[9] <= dch(bcd_d[3]);
                        txt[10] <= dch(bcd_d[4]); txt[11] <= "/";
                        bcd_v <= {6'd0, a_src_fb};
                        bcd_go <= 1'b1;
                        tst <= T_SETB;
                    end else begin
                        txt[9] <= dch(bcd_d[1]); txt[10] <= dch(bcd_d[2]); txt[11] <= dch(bcd_d[3]);
                        txt[12] <= dch(bcd_d[4]); txt[13] <= "H"; txt[14] <= "Z"; txt[15] <= " ";
                        tst <= T_OBS;
                    end
                end
                T_SETB: if (!bcd_go && !bcd_busy) begin
                    txt[12] <= dch(bcd_d[1]); txt[13] <= dch(bcd_d[2]); txt[14] <= dch(bcd_d[3]);
                    txt[15] <= dch(bcd_d[4]);
                    tst <= T_OBS;
                end
                T_OBS: begin
                    if (!last_valid) begin
                        put(16, "NO VALID WINDOW    ", 19);
                        tst <= T_REF;
                    end else if (!last_stat) begin
                        put(16, "ADJUSTING MIXED WIN", 19);
                        tst <= T_REF;
                    end else if (last_pc > 8'd120) begin
                        put(16, "PK ---- BELOW -60DB", 19);
                        tst <= T_REF;
                    end else begin
                        bcd_v <= ({9'd0, last_pk} * 17'd625) >> 2;    // tenths of Hz
                        bcd_go <= 1'b1;
                        tst <= T_FREQW;
                    end
                end
                T_FREQW: if (!bcd_go && !bcd_busy) begin
                    txt[16] <= "P"; txt[17] <= "K"; txt[18] <= " ";
                    txt[19] <= dch(bcd_d[0]); txt[20] <= dch(bcd_d[1]); txt[21] <= dch(bcd_d[2]);
                    txt[22] <= dch(bcd_d[3]); txt[23] <= "."; txt[24] <= dch(bcd_d[4]);
                    txt[25] <= "H"; txt[26] <= "Z"; txt[27] <= " "; txt[28] <= "-";
                    bcd_v <= {9'd0, last_pc} * 17'd5;                 // tenths of dB
                    bcd_go <= 1'b1;
                    tst <= T_DBW;
                end
                T_DBW: if (!bcd_go && !bcd_busy) begin
                    txt[29] <= dch(bcd_d[2]); txt[30] <= dch(bcd_d[3]); txt[31] <= ".";
                    txt[32] <= dch(bcd_d[4]); txt[33] <= "D"; txt[34] <= "B";
                    tst <= T_REF;
                end
                T_REF: begin
                    case (ref_state)
                        3'd1: put(35, "REF WAIT     ", 13);
                        3'd2: begin
                            put(35, "REF COLL     ", 13);
                            txt[44] <= dch(ref_cnt / 10); txt[45] <= dch(ref_cnt % 10);
                        end
                        3'd3: if (ref_cfg == 2'd1) put(35, "REF FROZEN N ", 13); else put(35, "REF FROZEN W ", 13);
                        3'd4: case (ref_reason)
                                  3'd1: put(35, "REF FAIL INV ", 13);
                                  3'd2: put(35, "REF FAIL SRC ", 13);
                                  3'd3: put(35, "REF FAIL TMO ", 13);
                                  default: put(35, "REF FAIL RST ", 13);
                              endcase
                        default: put(35, "REF NONE     ", 13);
                    endcase
                    txt_dirty <= 1'b1;
                    tst <= T_IDLE;
                end
                default: tst <= T_IDLE;
            endcase

            // ---- decimal conversion (5 digits, repeated subtraction)
            if (bcd_go) begin
                bcd_go <= 1'b0; bcd_busy <= 1'b1; bcd_pos <= 3'd0; bcd_cnt <= 4'd0;
            end else if (bcd_busy) begin
                if (bcd_v >= pow10) begin
                    bcd_v <= bcd_v - pow10; bcd_cnt <= bcd_cnt + 1'b1;
                end else begin
                    bcd_d[bcd_pos] <= bcd_cnt; bcd_cnt <= 4'd0;
                    if (bcd_pos == 3'd4) bcd_busy <= 1'b0;
                    else bcd_pos <= bcd_pos + 1'b1;
                end
            end

            // ---- builder
            case (bst)
                B_IDLE: if (page_free && (live_pend || !pl_ready)) begin   // S4: build ahead only 01
                    bidx <= 8'd0;
                    if (live_pend) begin
                        live_pend <= 1'b0; b_ref <= 1'b0; btype <= 8'h01; blen <= 8'd82;
                        hdr[0] <= lv_seq[15:8]; hdr[1] <= lv_seq[7:0]; hdr[2] <= {6'd0, lv_cfg};
                        hdr[3] <= {1'b0, lv_valid && lv_stat, lv_valid && !lv_stat, lv_cfg == 2'd2, lv_cfg == 2'd2, 1'b0,
                                   lv_valid && lv_pc <= 8'd120, lv_valid};
                        hdr[4] <= lv_epoch; hdr[5] <= 8'd1;
                        hdr[6] <= lv_first[31:24]; hdr[7] <= lv_first[23:16]; hdr[8] <= lv_first[15:8]; hdr[9] <= lv_first[7:0];
                        hdr[10] <= lv_last[31:24]; hdr[11] <= lv_last[23:16]; hdr[12] <= lv_last[15:8]; hdr[13] <= lv_last[7:0];
                        hdr[14] <= lv_sess; hdr[15] <= 8'd0; hdr[16] <= lv_pk; hdr[17] <= lv_pc;
                        bst <= B_HDR;
                    end else if (eb_full) begin
                        btype <= 8'h03; blen <= 8'd12 + {4'd0, eb_n, 1'b0};
                        bst <= B_ENERGY;
                    end else if (ref_pend && ref_frozen) begin
                        ref_pend <= 1'b0; ref_timer <= 32'd0; ref_sent_seq <= ref_seq;
                        b_ref <= 1'b1; btype <= 8'h02; blen <= 8'd82;
                        hdr[0] <= ref_seq[15:8]; hdr[1] <= ref_seq[7:0]; hdr[2] <= {6'd0, ref_cfg};
                        hdr[3] <= {2'b01, 1'b0, ref_cfg == 2'd2, ref_cfg == 2'd2, 1'b1, ref_peak_code <= 8'd120, 1'b1};
                        hdr[4] <= ref_epoch; hdr[5] <= 8'd16;
                        hdr[6] <= ref_first[31:24]; hdr[7] <= ref_first[23:16]; hdr[8] <= ref_first[15:8]; hdr[9] <= ref_first[7:0];
                        hdr[10] <= ref_last[31:24]; hdr[11] <= ref_last[23:16]; hdr[12] <= ref_last[15:8]; hdr[13] <= ref_last[7:0];
                        hdr[14] <= ref_sess; hdr[15] <= 8'd0; hdr[16] <= ref_peak_k; hdr[17] <= ref_peak_code;
                        bst <= B_HDR;
                    end else if (ui_pend && !ui_done) begin
                        btype <= ui_type; blen <= ui_len;
                        bst <= B_UI;
                    end else if (txt_pend && tst == T_IDLE && !t_req) begin
                        txt_pend <= 1'b0; txt_dirty <= 1'b0; txt_timer <= 32'd0;
                        btype <= 8'h04; blen <= 8'd48;
                        bst <= B_TEXT;
                    end
                end
                B_HDR: begin                        // bytes 0..17
                    pw_we <= 1'b1; pw_addr <= {bpage, bidx}; pw_data <= hdr[bidx[4:0]];
                    if (bidx == 8'd17) begin
                        bidx <= 8'd18;
                        bar_raddr <= {lv_page, 6'd0}; ref_raddr <= {ref_page, 6'd0};
                        bst <= B_BARS;
                    end else
                        bidx <= bidx + 1'b1;
                end
                B_BARS: begin                       // bytes 18..81 (combinational bar read)
                    pw_we <= 1'b1; pw_addr <= {bpage, bidx}; pw_data <= b_ref ? ref_rdata : bar_rdata;
                    bar_raddr <= {lv_page, bar_next};
                    ref_raddr <= {ref_page, bar_next};
                    if (bidx == 8'd81) bst <= B_DONE; else bidx <= bidx + 1'b1;
                end
                B_ENERGY: begin
                    pw_we <= 1'b1; pw_addr <= {bpage, bidx};
                    case (bidx)
                        8'd0: pw_data <= eb_seq[15:8];
                        8'd1: pw_data <= eb_seq[7:0];
                        8'd2: pw_data <= 8'd1;                     // energy config 1
                        8'd3: pw_data <= {5'd0, eb_n};
                        8'd4: pw_data <= eb_q[31:24];
                        8'd5: pw_data <= eb_q[23:16];
                        8'd6: pw_data <= eb_q[15:8];
                        8'd7: pw_data <= eb_q[7:0];
                        8'd8: pw_data <= eb_sess;
                        8'd9: pw_data <= eb_epoch;
                        8'd10: pw_data <= {4'd0, eb_adj};
                        8'd11: pw_data <= {4'd0, eb_mask};
                        default: pw_data <= bidx[0] ? eb_rms[16 * ((bidx - 8'd12) >> 1) +: 8]
                                                    : eb_rms[16 * ((bidx - 8'd12) >> 1) + 8 +: 8];
                    endcase
                    if (bidx == blen - 8'd1) begin
                        eb_full <= 1'b0; eb_seq <= eb_seq + 1'b1;
                        bst <= B_DONE;
                    end else
                        bidx <= bidx + 1'b1;
                end
                B_TEXT: begin
                    pw_we <= 1'b1; pw_addr <= {bpage, bidx}; pw_data <= txt[bidx[5:0]];
                    if (bidx == 8'd47) bst <= B_DONE; else bidx <= bidx + 1'b1;
                end
                B_UI: begin                         // bytes 0..len-1 from sonar_ui4
                    pw_we <= 1'b1; pw_addr <= {bpage, bidx}; pw_data <= ui_rdata;
                    if (bidx == blen - 8'd1) begin
                        ui_done <= 1'b1;
                        bst <= B_DONE;
                    end else
                        bidx <= bidx + 1'b1;
                end
                B_DONE: if (!pl_ready) begin
                    // offer this page; the next payload goes to the other page
                    pl_ready <= 1'b1; pl_page <= bpage; pl_type <= btype; pl_len <= blen;
                    bpage <= ~bpage;
                    bst <= B_IDLE;
                end
                default: bst <= B_IDLE;
            endcase
        end
    end
endmodule
