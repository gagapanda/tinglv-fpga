`timescale 1ns/1ps

// 任务11-S8 e21 tb_e21 (任务11-S8-候选e21/工具/make_tb_e21.py): tb_e20 + the e21 display (MK_N 18, chapter glyphs,
// e21 program rows and segment highlight, chapter cards, DATA_DIM data dim, bar halo, report panel), model from the
// copy; stimulus = the T2 stimulus + an e21 tail (full close / covered frames with every card / full open).
// 任务11-S8 e20 tb_e20 (任务11-S8-候选e20/工具/make_tb_e20.py): T2 tb_t2 (r2 + r2b, bb73d480…) + the d19 curtain Y2
// model (edit_tb_osd_d19.py + fix_tb_osd_d19_r2.py), on the e20 RTL (d19 + T2). Stimulus = T2 osd4_stim.hex (751d8ab2…).
// 清晰度方案 T2 trial (清晰度方案-20261031/T2试构建, 2026-10-31): tb_osd_s4 adapted to the T2 display (layout L4, 2-bit
// glyphs, blending, one-line A status, media line / centred program line). The REF (S3 sonar_display5, compiled with the
// same L4 row table) still checks the handshake, page state, counters, row lengths / attributes and every data layer;
// the UI row geometry, glyph coverage (ROM data from gen_t2: data/cjk24.hex, asc24.hex, ban32.hex; banner map tb_bmap),
// blending (fg * w + base * (16 - w)) >> 4 and the A local lines (texts from the copy: tb_st_c / tb_ma_c / tb_pl_c) are
// computed by the model below. Per-pixel frame state (picture, front copies, blink phase, media) is shadowed from the
// DUT stage 0 -> 1 like the S4 TB shadowed the row slot.
// 任务10-S7: the model's scan mask is the S7 scroll curtain (bronze rod rows, silk weave); media frames also show
// the program line (tb_pl from s7_copy, ivory) and its dimmed box; seq_prog steps once per frame at (320, 100)
// and the model takes it at the frame start (per-frame latch).
// 任务08-S4 V-A1: unit test of the A display sonar_display6 (DUT) against
//   - the S3 sonar_display5 (REF, renamed sonar_display5_ref with the S3 CJK ROM renamed; same L3 row table)
//     run in lockstep on the same video and payloads, except that the REF gets every second-cell 02 as 01 and
//     header byte 13 as 00 (it does not know them), no mask and no media flag: pipeline handshake, commit-side
//     page state and counters (format errors: DUT = REF + header flag errors), every data layer that S4 does not
//     change (positions, peak hold, ticks, marker, dimming, cards) and the whole maintenance frame (S4 changes
//     maintenance frames only by the scan mask);
//   - an independent model in this TB for what S4 changes: UI cells after the receive normalisation of review
//     R1 (from the payload bytes kept by the TB, two libraries, CJK ROM data/cjk16_s4.hex), A status and the A
//     media line (tb_osd4_tab.vh from s4_copy), media pages (rows on picture 1's table, any picture), bar shades,
//     grid colour, energy segments, reference highlight (R7), frequency scale (R6), scan mask (R5).
// Every output pixel is compared. Media frames and mask frames are checked by the model only (the REF never
// shows them). Inputs: random s_valid gaps and m_ready patterns (incl. long stalls at the frame end).
// Register checks: stage-3 latch / ROM data / glyph select / extra flags frozen while load3 = 0.
`ifndef DDIM
`define DDIM 2
`endif
module tb_e21;
`include "tb_osd4_tab.vh"
`include "tb_t2_tab.vh"
`include "tb_e21_tab.vh"
    localparam integer LM = 1200000, EM = 1200000, TM = 2400000, UM = 2600000;
    reg clk = 1'b0, rst = 1'b1;
    always #20 clk = ~clk;
    integer seed = 7;

    // ---------------------------------------------------------------- inputs
    reg        s_user, s_valid, s_last;
    reg [23:0] s_data;
    reg        m_ready;
    reg        rp_we, pl_commit, pl_page;
    reg [8:0]  rp_addr;
    reg [7:0]  rp_data, rr_data_ref, pl_type, pl_len;
    reg        link_up, pic_change, ui_clear;
    reg [7:0]  b_ana_status;
    reg [1:0]  play_index;
    reg [1:0]  mk_mode;
    reg        loc_auto;
    reg        loc_auto_f;
    reg  [3:0] seq_prog = 4'd0, tb_prog = 4'd0;
    reg  [2:0] seq_seg = 3'd0, tb_seg = 3'd0;          // e21: program segment (steps on media frames, SEG_LIST)
    reg        cc_on = 1'b0, cc_fb = 1'b0;             // e21: chapter card inputs (stimulus op 11)
    reg  [2:0] cc_card = 3'd0;
    reg  [1:0] s5c = 2'd0;
    wire       rp_on;
    reg        tb_cc = 0, tb_cc_i = 0, tb_ccfb = 0, tb_ccfb_i = 0, tb_rp = 0, tb_rp_i = 0;
    reg  [2:0] tb_ccc = 0, tb_ccc_i = 0;
    integer    tr_clk = 0, tr_cc_clk = 0, tr_plpx = 0;     // r3 trace (info only)
    reg  [1:0] tb_s5c = 0, tb_s5c_i = 0;
    // the REF places a media page on the DUT's picture-1 table: it sees picture 1 while the DUT's page is media
    wire [1:0] r_pic;
    wire       d_s_ready, r_s_ready, d_mu, d_mv, d_ml, r_mu, r_mv, r_ml;
    wire [23:0] d_md, r_md;
    wire       d_uiv, r_uiv, d_adopt, r_adopt, d_umed, d_uauto, d_mkc, d_mko;
    wire [7:0] d_ugen, r_ugen, d_uerr, r_uerr, d_agen, r_agen;
    wire [15:0] d_c [0:8];
    wire [15:0] r_c [0:8];

    sonar_display6 #(.LIVE_MAX(LM), .ENERGY_MAX(EM), .TEXT_MAX(TM), .UI_MAX(UM), .MK_N(18), .DATA_DIM(`DDIM)) dut (
        .clk(clk), .rst(rst), .s_user(s_user), .s_valid(s_valid), .s_last(s_last), .s_data(s_data),
        .s_ready(d_s_ready), .m_user(d_mu), .m_valid(d_mv), .m_last(d_ml), .m_data(d_md), .m_ready(m_ready),
        .rp_we(rp_we), .rp_addr(rp_addr), .rp_data(rp_data), .pl_commit(pl_commit), .pl_page(pl_page),
        .pl_type(pl_type), .pl_len(pl_len), .link_up(link_up), .b_ana_status(b_ana_status),
        .play_index(play_index), .sc_phase(2'd0), .sc_gen(8'd0), .sc_index(2'd0), .sc_start(1'b0),
        .sc_commit(1'b0), .pic_change(pic_change), .ui_clear(ui_clear), .ui_valid(d_uiv), .ui_media(d_umed),
        .ui_mauto(d_uauto), .loc_auto(loc_auto), .mk_mode(mk_mode), .seq_prog(seq_prog), .seq_seg(seq_seg), .cc_on(cc_on), .cc_card(cc_card), .cc_fb(cc_fb),
        .s5_code(s5c), .rp_on(rp_on), .mk_closed(d_mkc), .mk_opened(d_mko),
        .ui_gen(d_ugen), .ui_err(d_uerr), .ui_adopt(d_adopt), .ui_adopt_gen(d_agen), .ui_hdr_commits(d_c[0]),
        .ui_row_commits(d_c[1]), .ui_drops(d_c[2]), .ui_adopts(d_c[3]), .live_commits(d_c[4]),
        .ref_commits(d_c[5]), .energy_commits(d_c[6]), .text_commits(d_c[7]), .dropped_commits(d_c[8]));
    assign rp_on = d_uiv && !d_umed && play_index == 2'd3;   // e21 top (no slot 5 here)
    // r2 (e21d2_r1_复核.md): the REF has no media flag; it gets picture 1 for a media page. r1 used one mapping on
    // every clock (front OR back page media), wrong when the two pages differ: while the REF decodes a row header
    // (C_URDEC, the row table check) it is the page the row is for (DUT r_med); on the frame flip (f_pic latch)
    // it is the page shown from that frame (DUT n_med); every other clock keeps the r1 mapping.
    wire [1:0] r_pic_r1 = (dut.u_fmed && dut.u_fvalid) || (dut.u_bhdr && dut.u_bmed) ? 2'd1 : play_index;
    assign r_pic = refd.frame_flip ? ((refd.u_adopt_now ? dut.u_bmed : dut.u_fmed && dut.u_fvalid) ? 2'd1 : play_index)
                 : (refd.cst == 4'd11) ? ((refd.r_isback ? dut.u_bmed : dut.u_fmed) ? 2'd1 : play_index) : r_pic_r1;
    integer n_rpic_row = 0, n_rpic_flip = 0;   // r2: clocks where r_pic differs from the r1 mapping
    always @(posedge clk) if (!rst && r_pic !== r_pic_r1) begin
        if (refd.frame_flip) n_rpic_flip = n_rpic_flip + 1; else n_rpic_row = n_rpic_row + 1;
        if (n_rpic_row + n_rpic_flip <= 20) $display("  info r2: REF picture %0d (r1 mapping %0d) at a %0s @%0t",
                                                       r_pic, r_pic_r1, refd.frame_flip ? "frame flip" : "row decode", $time);
    end
    sonar_display5_ref #(.LIVE_MAX(LM), .ENERGY_MAX(EM), .TEXT_MAX(TM), .UI_MAX(UM)) refd (
        .clk(clk), .rst(rst), .s_user(s_user), .s_valid(s_valid), .s_last(s_last), .s_data(s_data),
        .s_ready(r_s_ready), .m_user(r_mu), .m_valid(r_mv), .m_last(r_ml), .m_data(r_md), .m_ready(m_ready),
        .rp_we(rp_we), .rp_addr(rp_addr), .rp_data(rr_data_ref), .pl_commit(pl_commit), .pl_page(pl_page),
        .pl_type(pl_type), .pl_len(pl_len), .link_up(link_up), .b_ana_status(b_ana_status),
        .play_index(r_pic), .sc_phase(2'd0), .sc_gen(8'd0), .sc_index(2'd0), .sc_start(1'b0),
        .sc_commit(1'b0), .pic_change(pic_change), .ui_clear(ui_clear), .ui_valid(r_uiv), .ui_gen(r_ugen),
        .ui_err(r_uerr), .ui_adopt(r_adopt), .ui_adopt_gen(r_agen), .ui_hdr_commits(r_c[0]),
        .ui_row_commits(r_c[1]), .ui_drops(r_c[2]), .ui_adopts(r_c[3]), .live_commits(r_c[4]),
        .ref_commits(r_c[5]), .energy_commits(r_c[6]), .text_commits(r_c[7]), .dropped_commits(r_c[8]));

    // ---------------------------------------------------------------- model data
    reg [47:0] c24 [0:8191];                     // e21: chapter glyphs g = 256..
    reg [23:0] a24 [0:2303];
    reg [63:0] b32 [0:2047];
    reg [7:0] asc [0:2047];
    reg [7:0] stim [0:TB_STIM_N - 1];
    initial begin
        $readmemh("data/cjk24.hex", c24);
        $readmemh("data/asc24.hex", a24);
        $readmemh("data/ban32.hex", b32);
        $readmemh("data/ascii8x16.hex", asc);
        $readmemh("data/osd4_stim.hex", stim);
    end

    // ---------------------------------------------------------------- video source
    integer vx = 0, vy = 0, frame = 0, sv_mode = 0, mr_mode = 0, stall_n = 0;
    function [23:0] pat; input integer x, y, f;
        pat = {x[7:0] ^ f[7:0], y[7:0] + {x[9:8], 6'd0}, x[9:2] + y[8:1] + {f[3:0], 4'd0}};
    endfunction
    always @(posedge clk) begin
        if (rst) begin
            s_valid <= 1'b0; s_user <= 1'b0; s_last <= 1'b0; s_data <= 24'd0;
        end else if (!s_valid || d_s_ready) begin
            if (s_valid) begin
                if (vx == 639) begin
                    vx = 0;
                    if (vy == 479) begin vy = 0; frame = frame + 1; end else vy = vy + 1;
                end else vx = vx + 1;
            end
            if (({$random(seed)} % 100) < ((sv_mode == 0) ? 85 : (sv_mode == 1) ? 50 : 100)) begin
                s_valid <= 1'b1; s_user <= vx == 0 && vy == 0; s_last <= vx == 639; s_data <= pat(vx, vy, frame);
            end else s_valid <= 1'b0;
        end
    end
    reg alt = 1'b0;
    always @(posedge clk) begin
        alt <= ~alt;
        if (stall_n > 0) begin stall_n = stall_n - 1; m_ready <= 1'b0; end
        else case (mr_mode)
            1: m_ready <= alt;
            2: m_ready <= {$random(seed)} % 2;
            3: m_ready <= 1'b1;
            4: begin
                m_ready <= ({$random(seed)} % 100) < 85;
                if ((dut.x3 == 10'd639 && dut.y3 == 9'd479 && dut.v3) || ({$random(seed)} % 20000) == 0) stall_n = 100;
            end
            default: m_ready <= ({$random(seed)} % 100) < 85;
        endcase
    end
    initial m_ready = 1'b1;

    // ---------------------------------------------------------------- model of the UI rows (TB copy of the payload bytes)
    // per {row, copy}: raw bytes (len), normalised after R1 at the TB's own row commit; the copy written follows
    // the DUT's slot (the page bookkeeping itself is compared with the REF)
    reg [7:0] tb_raw [0:15][0:47];                 // T2 r2b: 48 cells (L4 lower rows)
    reg [8:0] tb_nrm [0:15][0:47];
    reg [5:0] tb_len [0:15];
    integer ri, rj;
    initial for (ri = 0; ri < 16; ri = ri + 1) begin tb_len[ri] = 0; for (rj = 0; rj < 48; rj = rj + 1) begin tb_raw[ri][rj] = 8'h20; tb_nrm[ri][rj] = 9'h020; end end
    reg [7:0] pay [0:255];                   // the payload being committed (TB side)
    function [8:0] nrm; input [7:0] c, n; input nv, bf; begin
        if (c >= 8'h20 && c <= 8'h7E) nrm = {1'b0, c};
        else if (c[7]) nrm = (nv && (n == 8'h01 || n == 8'h02)) ? {n == 8'h02, c} : 9'h020;
        else if ((c == 8'h01 || c == 8'h02) && bf) nrm = 9'h001;
        else nrm = 9'h020;
    end endfunction
    // at the DUT's row end (C_UEND) copy the TB's bytes of that payload into the slot (only bytes < len)
    reg [7:0] cur_pay [0:51];
    integer up;
    always @(posedge clk) if (!rst && dut.cst == 4'd13) begin
        for (up = 0; up < 48; up = up + 1) begin
            if (up < dut.c_ulen) begin
                tb_raw[dut.c_slot][up] = cur_pay[4 + up];
                tb_nrm[dut.c_slot][up] = nrm(cur_pay[4 + up], (up + 1 < dut.c_ulen) ? cur_pay[5 + up] : 8'h00,
                                             up + 1 < dut.c_ulen, up > 0 && cur_pay[3 + up][7]);
            end
        end
        tb_len[dut.c_slot] = dut.c_ulen;
    end

    // ---------------------------------------------------------------- T2 shadows of the per-pixel frame state (model inputs)
    // picture of the row table (media -> 1), front copies, blink phase: taken where the DUT takes them (stage 0 -> 1)
    // and carried with the pixel; lengths / attributes of the front copies are compared with the REF while idle
    reg [1:0] t_pic1, t_pic2, t_pic3; reg [7:0] t_us1, t_us2, t_us3; reg t_bl1, t_bl2, t_bl3; reg t_md1, t_md2, t_md3;
    always @(posedge clk) begin
        if (dut.load1) begin t_pic1 <= dut.c_med ? 2'd1 : dut.c_pic; t_us1 <= dut.u_sel; t_bl1 <= dut.f_blink[5]; t_md1 <= dut.c_med; end
        if (dut.load2) begin t_pic2 <= t_pic1; t_us2 <= t_us1; t_bl2 <= t_bl1; t_md2 <= t_md1; end
        if (dut.load3) begin t_pic3 <= t_pic2; t_us3 <= t_us2; t_bl3 <= t_bl2; t_md3 <= t_md2; end
    end
    // frame state of the model (latched at the DUT frame start like the DUT, from DUT page signals)
    reg tb_med, tb_hl, tb_wide; reg [1:0] tb_mkm, tb_mkm_i; reg [4:0] tb_mkk, tb_mkk_i; integer tb_hlc = 0;   // e21: 5 bits
    // the mask state of a frame follows its pixels: the model takes the input-side state when the output
    // stream reaches the first pixel of that frame (pixels of the previous frame still in the pipeline keep theirs)
    reg tb_have = 0; reg [25:0] tb_id = 0; reg [25:0] nid; reg tb_ref_shown;
    reg [4:0] nk;

    // ---------------------------------------------------------------- T2 glyph model (ROM data from gen_t2, read here)
    function [23:0] dimf; input [23:0] d; dimf = {2'b00, d[23:18], 2'b00, d[15:10], 2'b00, d[7:2]}; endfunction
    function [23:0] uicol; input [4:0] a;
        uicol = a[4] ? 24'h909090 : (a[1:0] == 2'd0) ? 24'hFFFFFF : (a[1:0] == 2'd1) ? 24'h00E0A0 :
                (a[1:0] == 2'd2) ? 24'hFF9000 : 24'hFFD040;
    endfunction
    function [1:0] cjka; input integer g, r, c; reg [47:0] w; begin w = c24[g * 24 + r]; cjka = (w >> (2 * (23 - c))) & 48'd3; end endfunction
    function [1:0] asca; input integer ch, r, c; reg [23:0] w; begin w = a24[(ch - 32) * 24 + r]; asca = (w >> (2 * (11 - c))) & 24'd3; end endfunction
    function [1:0] bana; input integer s, r, c; reg [63:0] w; begin w = b32[s * 32 + r]; bana = (w >> (2 * (31 - c))) & 64'd3; end endfunction
    // blend: (fg * w + base * (16 - w)) >> 4, w = 0, 5, 11, 16
    function [7:0] bl8; input [7:0] f, b; input [1:0] a; integer w; begin
        w = (a == 0) ? 0 : (a == 1) ? 5 : (a == 2) ? 11 : 16;
        bl8 = (f * w + b * (16 - w)) >> 4;
    end endfunction
    function [23:0] blend; input [23:0] f, b; input [1:0] a;
        blend = {bl8(f[23:16], b[23:16], a), bl8(f[15:8], b[15:8], a), bl8(f[7:0], b[7:0], a)};
    endfunction
    // A local cell {cjk, lib, code, half} -> coverage at glyph row r, column c (0..11 within the 12 px cell)
    function [1:0] aloc; input [10:0] e; input integer r, c; begin
        if (e[10] && !e[8]) aloc = cjka(256 + e[7:1], r, c + (e[0] ? 12 : 0));   // e21: chapter glyph
        else if (e[10]) aloc = cjka({e[9], e[7:1]}, r, c + (e[0] ? 12 : 0));
        else if (e[8:1] >= 8'h20 && e[8:1] <= 8'h7E) aloc = asca(e[8:1], r, c);
        else aloc = 2'd0;
    end endfunction

    // ---------------------------------------------------------------- expected pixel
    reg [8:0]  m_c, m_p, m_k;
    reg [6:0]  m_bm;
    reg [10:0] m_as;
    reg [28:0] m_rt;
    reg [23:0] exp, lower, base, m_tc;
    reg [1:0]  m_ta, m_ga;
    reg [4:0]  m_at;
    reg        m_mask, m_card, m_en, m_eiv, m_enbg, m_asbox, m_ambox, m_plbox, m_bar, m_ref, m_sc, m_cov, m_edg,
               m_plot_on, m_grid, m_hit, m_ban, m_hid, m_tui, m_tas, m_tam, m_tpl, m_isr, m_isl, m_l1, m_asc, m_bmiss;
    integer    m_cell, m_col, m_gr, m_x0, m_w, m_h, m_len, m_r, m_sl, mk20, lh, bdy, rh, ent, eh, mt, mb, mrr, m_k1, m_s1;
    integer    n_pl = 0, n_rod = 0, n_weave = 0;
    // ---- d19 curtain model (卷帘 Y2): eased position, gradient, twelve pipes, rod ends, shadow
    integer    md, me, mpi, mpc, mpl, msr, n_pipe = 0, n_node = 0, n_rim = 0, n_cap = 0, n_grad = 0, g_max = 0;
    integer    n_sh [0:5];
    initial for (md = 0; md < 6; md = md + 1) n_sh[md] = 0;
    function integer ease; input integer k;
        ease = (k >= 18) ? 240 : (240 * (3 * k * k * 18 - 2 * k * k * k) + 2916) / 5832;   // e21: round(240 s(k/18))
    endfunction
    function integer plen; input integer i;
        case (i) 0: plen = 72; 1: plen = 67; 2: plen = 64; 3: plen = 60; 4: plen = 57; 5: plen = 53;
            6: plen = 51; 7: plen = 48; 8: plen = 45; 9: plen = 43; 10: plen = 40; default: plen = 38; endcase
    endfunction
    function [7:0] gch; input integer nr, fr, i; gch = nr - (2 * (nr - fr) * i + 31) / 62; endfunction
    function [23:0] gradc; input integer i; gradc = {gch(8'h2C, 8'h0E, i), gch(8'h3C, 8'h15, i), gch(8'h46, 8'h1A, i)}; endfunction
    function [23:0] pbase; input integer c;
        case (c) 0: pbase = 24'h4C3A20; 1: pbase = 24'h7A5E34; 2: pbase = 24'hA8844C; 3: pbase = 24'hBC9658;
            4: pbase = 24'hA07C46; 5: pbase = 24'h86683A; 6: pbase = 24'h66502C; default: pbase = 24'h44341C; endcase
    endfunction
    function [23:0] pscl; input [23:0] c; input integer n, d; integer pr, pg, pb; begin
        pr = c[23:16] * n / d; pg = c[15:8] * n / d; pb = c[7:0] * n / d; pscl = {pr[7:0], pg[7:0], pb[7:0]};
    end endfunction
    function [23:0] capc; input [2:0] r;
        case (r) 3'd0: capc = 24'h2A1A10; 3'd1: capc = 24'h4A2E1C; 3'd2: capc = 24'h6A4428; 3'd3: capc = 24'h7E5634;
            3'd4: capc = 24'h6A4428; 3'd5: capc = 24'h553620; 3'd6: capc = 24'h3C2616; default: capc = 24'h24160C; endcase
    endfunction
    function [7:0] sh8; input [7:0] v; input integer r;
        case (r) 0: sh8 = v - v / 2; 1: sh8 = v - v / 4 - v / 8; 2: sh8 = v - v / 4; 3: sh8 = v - v / 8;
            4: sh8 = v - v / 16; 5: sh8 = v - v / 32; default: sh8 = v; endcase
    endfunction
    function [23:0] shx; input [23:0] c; input integer r; shx = {sh8(c[23:16], r), sh8(c[15:8], r), sh8(c[7:0], r)}; endfunction
    function [23:0] rodc; input [2:0] r;
        case (r)
            3'd0: rodc = 24'h4A3018; 3'd1: rodc = 24'h7A5228; 3'd2: rodc = 24'hB08040; 3'd3: rodc = 24'hE0B868;
            3'd4: rodc = 24'hF4D490; 3'd5: rodc = 24'hC89850; 3'd6: rodc = 24'h8C6430; default: rodc = 24'h5A3C1C;
        endcase
    endfunction
    // ---- e21 model helpers
    integer    c_n, c_x0, c_cell, c_col, c_gr, c_cd, n_cc_hid = 0, n_cc_fb = 0, n_cc_ovl = 0, n_cc_fr = 0, n_halo_m = 0, n_halo_u = 0,
               n_pan = 0, n_pedg = 0, n_ddat = 0, n_sg_dim = 0, ci;
    integer    n_cc [0:15];
    integer    n_sg [0:15];
    integer    n_pl_e21 [0:15];
    initial for (ci = 0; ci < 16; ci = ci + 1) begin n_cc[ci] = 0; n_sg[ci] = 0; n_pl_e21[ci] = 0; end
    reg        c_l1, c_ln, c_show, m_halo, m_rpin, m_rped;
    reg        m_ic; integer m_ick; reg [1:0] tb_pic = 2'd0;   // e24
    integer    n_ic [0:3];
    initial for (ci = 0; ci < 4; ci = ci + 1) n_ic[ci] = 0;
    reg [1:0]  c_a;
    reg [23:0] c_rgb;
    reg [15:0] m_sgr;
    function [7:0] ddim8; input [7:0] v; ddim8 = (`DDIM == 2) ? (v >> 1) + (v >> 3) : (`DDIM == 1) ? (v >> 1) : (v >> 2); endfunction
    function [23:0] ddim24; input [23:0] d; ddim24 = {ddim8(d[23:16]), ddim8(d[15:8]), ddim8(d[7:0])}; endfunction
    function [23:0] pan8; input [23:0] d; pan8 = {3'b000, d[23:19], 3'b000, d[15:11], 3'b000, d[7:3]}; endfunction
    // bar halo (方案 §1): the column right of a bar and the two rows above its top (bars of the live data, DATA_DIM != 0)
    function h_on; input ui; integer bx, by, bh; begin
        bx = refd.x3; by = refd.y3; bh = refd.lh;
        h_on = `DDIM != 0 && refd.fl3[0] && (ui ? refd.lay[0] : 1'b1) && bx >= 56 && bx < 568 && bh != 0 && by < 360 &&
               ((((bx - 56) % 8) == 6 && by >= 360 - bh) || (((bx - 56) % 8) < 6 && by < 360 - bh && by + 2 >= 360 - bh));
    end endfunction
    // a UI row box of the shown page covers (x, y) (coverage count of the chapter / UI overlap, same geometry as the UI model)
    function c_ovl; input [1:0] pic; input integer x, y; integer kk, ln, w, x0; reg [28:0] rt; begin
        c_ovl = 0;
        for (kk = 0; kk < 8; kk = kk + 1) begin
            rt = tb_rt(pic, kk[2:0]);
            ln = (dut.u_len[{kk[2:0], t_us3[kk]}] > rt[6:1]) ? rt[6:1] : dut.u_len[{kk[2:0], t_us3[kk]}];
            w = ln * (rt[0] ? 16 : 12);
            x0 = (rt[8:7] == 2'd0) ? rt[27:18] : (rt[8:7] == 2'd1) ? rt[27:18] - w : rt[27:18] - w / 2;
            if (rt[28] && ln != 0 && y >= rt[17:9] && y < rt[17:9] + (rt[0] ? 32 : 24) && x >= x0 && x < x0 + w) c_ovl = 1;
        end
    end endfunction
    integer    nerr = 0, n_px = 0, n_ui_on = 0, n_cjk_l = 0, n_cjk_r = 0, n_l1 = 0, n_asc = 0, n_mask_px = 0, n_edge_px = 0,
               n_as = 0, n_as_lk = 0, n_am = 0, n_med_fr_px = 0, n_maint = 0, n_uifr = 0, n_sc_n = 0, n_sc_w = 0, n_hl = 0,
               n_seg = 0, n_bar_sh [0:2], n_en_top = 0, n_card = 0, n_regerr = 0, n_stall_mask = 0, n_stall_glyph = 0,
               n_lev [0:3], n_ban = 0, n_ban_asc = 0, n_ban_r = 0, n_ban_miss = 0, n_ban_mask = 0, n_hid = 0, n_row_pl = 0,
               n_pic [0:3], n_r7 = 0, n_r6p3 = 0, n_st_sp [0:5];
    integer    k;
    initial for (k = 0; k < 6; k = k + 1) begin n_st_sp[k] = 0; if (k < 4) begin n_lev[k] = 0; n_pic[k] = 0; end if (k < 3) n_bar_sh[k] = 0; end
    task fail; input [8*48-1:0] what; begin
        nerr = nerr + 1;
        if (nerr <= 40 || (nerr % 500) == 0) $display("MISMATCH t=%0t frame=%0d (%0d,%0d) %0s dut=%06h exp=%06h ref=%06h", $time, frame,
                                 dut.x3, dut.y3, what, d_md, exp, r_md);
    end endtask

    // header flag format errors of the DUT (REF never sees flags)
    integer n_flagerr = 0, n_idle_cmp = 0;
    always @(posedge clk) if (!rst && dut.cst == 4'd9 && !dut.frame_flip && dut.c_b[13][7:2] != 6'd0 && dut.c_b[0] != 8'd0)
        n_flagerr = n_flagerr + 1;

    always @(negedge clk) if (!rst) begin
        if ({d_s_ready, d_mu, d_mv, d_ml} !== {r_s_ready, r_mu, r_mv, r_ml}) fail("handshake");
        if ({d_uiv, d_ugen, d_adopt, d_agen} !== {r_uiv, r_ugen, r_adopt, r_agen}) fail("ui state");
        if (d_uerr !== r_uerr + n_flagerr && d_uerr !== 8'hFF) fail("ui_err");
        if (dut.cst == 4'd0 && refd.cst == 4'd0) begin
            if ({dut.u_sel, dut.u_fvalid, dut.u_bhdr, dut.u_apend, dut.u_ipend} !==
                {refd.u_sel, refd.u_fvalid, refd.u_bhdr, refd.u_apend, refd.u_ipend}) fail("page state");
            for (k = 0; k < 9; k = k + 1) if (d_c[k] !== r_c[k]) fail("counters");
            for (k = 0; k < 16; k = k + 1) if (dut.u_len[k] !== refd.u_len[k] || dut.u_attr[k] !== refd.u_attr[k]) fail("row length / attribute");
            n_idle_cmp = n_idle_cmp + 1;
        end
        if (d_mv && m_ready) begin
            n_px = n_px + 1;
            // ---- mask (model)
            if (d_mu) begin tb_mkm = tb_mkm_i; tb_mkk = tb_mkk_i;
                tb_cc = tb_cc_i; tb_ccfb = tb_ccfb_i; tb_ccc = tb_ccc_i; tb_s5c = tb_s5c_i; tb_rp = tb_rp_i; end   // e21
            m_cov = 0; m_edg = 0; mrr = 0;
            mk20 = ease(tb_mkk);                   // d19: eased position
            mt = (tb_mkm == 2'd1) ? mk20 : (tb_mkm == 2'd2) ? 240 : 240 - mk20;
            mb = (tb_mkm == 2'd1) ? 480 - mk20 : (tb_mkm == 2'd2) ? 240 : 240 + mk20;
            if (tb_mkm != 2'd0) begin
                md = dut.y3; m_cov = md < mt || md >= mb;            // d19 r2: signed
                // d19 r2: signed compare (mt - 8 < 0 for the first eased closing frame)
                md = dut.y3;
                if (md >= mt - 8 && md < mt) begin m_edg = 1; mrr = md - (mt - 8); end
                if (md >= mb && md < mb + 8) begin m_edg = 1; mrr = md - mb; end
            end
            // d19 shadow row of an uncovered pixel (6 = none)
            msr = 6;
            if (tb_mkm != 2'd0 && !m_cov) begin
                if (mt != 0 && dut.y3 >= mt && dut.y3 - mt < 6) msr = dut.y3 - mt;
                if (mb != 480 && dut.y3 < mb && mb - 1 - dut.y3 < msr) msr = mb - 1 - dut.y3;
            end
            if (msr < 6) n_sh[msr] = n_sh[msr] + 1;
            if (m_cov) begin
                md = (dut.y3 < mt) ? mt - 1 - dut.y3 : dut.y3 - mb;
                me = md - 8; mpi = (dut.x3 - 250) / 12; mpc = (dut.x3 - 250) % 12; mpl = (dut.x3 >= 250) ? plen(mpi) : 0;
                if (m_edg) begin
                    exp = (dut.x3 < 12 || dut.x3 >= 628) ? capc(mrr) : rodc(mrr);
                    if (dut.x3 < 12 || dut.x3 >= 628) n_cap = n_cap + 1;
                end else if (dut.x3 >= 250 && dut.x3 < 394 && mpc < 8 && me >= 0 && me < mpl) begin
                    if (me >= mpl - 2) begin exp = pscl(pbase(mpc), 2, 5); n_rim = n_rim + 1; end
                    else if (me == 10 || me == 11) begin exp = pscl(pbase(mpc), 3, 4); n_node = n_node + 1; end
                    else exp = pbase(mpc);
                    n_pipe = n_pipe + 1;
                end else begin
                    exp = gradc((md / 8 > 31) ? 31 : md / 8);
                    n_grad = n_grad + 1; if (md / 8 > g_max) g_max = md / 8;
                end
                // e21: chapter card (model): lines y 150..173 / 300..323, centred x0 = 320 - 6 n, cells from the copy
                if (tb_cc && ((dut.y3 >= 150 && dut.y3 < 174) || (dut.y3 >= 300 && dut.y3 < 324))) begin
                    c_l1 = dut.y3 >= 300; c_cd = (c_l1 && tb_ccfb) ? 7 : tb_ccc; c_ln = c_l1 && !tb_ccfb;
                    c_n = tb_cc_n(c_cd, c_ln); c_x0 = 320 - 6 * c_n;
                    c_show = !(c_ln && (tb_ccc == 4 || tb_ccc == 5) && tb_s5c != 2'd3);
                    if (!c_show) n_cc_hid = n_cc_hid + 1;
                    else if (dut.x3 >= c_x0 && dut.x3 < c_x0 + 12 * c_n) begin
                        c_cell = (dut.x3 - c_x0) / 12; c_col = (dut.x3 - c_x0) % 12; c_gr = dut.y3 - (c_l1 ? 300 : 150);
                        c_a = aloc(tb_cc_c(c_cd, c_ln, c_cell), c_gr, c_col);
                        c_rgb = !c_l1 ? 24'hE0B868 : tb_ccfb ? 24'h909090 : 24'hF2E8D0;
                        if (c_a != 0) begin
                            exp = blend(c_rgb, exp, c_a);
                            n_cc[c_cd * 2 + c_ln] = n_cc[c_cd * 2 + c_ln] + 1; if (c_l1 && tb_ccfb) n_cc_fb = n_cc_fb + 1;
                            if (dut.ui3 && c_ovl(t_pic3, dut.x3, dut.y3)) n_cc_ovl = n_cc_ovl + 1;
                        end
                    end
                end
                if (tb_cc) n_cc_fr = n_cc_fr + 1;
                n_mask_px = n_mask_px + 1; if (m_edg) n_edge_px = n_edge_px + 1;
                if (m_edg) n_rod = n_rod + 1;
                if (d_md !== exp) fail(tb_cc ? "mask pixel (chapter frame)" : "mask pixel");
            end else if (!refd.ui3 && !dut.ui3) begin
                n_maint = n_maint + 1;
                exp = shx((h_on(0) && !(refd.on_hold && refd.lay[5]) && !(refd.fl3[2] && refd.in_plot_x && refd.rh != 0 &&
                           (refd.y3 == 360 - refd.rh || refd.y3 == 359 - refd.rh) && refd.lay[1])) ? refd.dim : r_md, msr);   // e21: halo
                if (h_on(0) && exp == shx(refd.dim, msr)) n_halo_m = n_halo_m + 1;
                if (d_md !== exp) fail("maintenance pixel");
            end else if (dut.ui3 && !tb_med && !refd.ui3) begin
                fail("UI frame only in DUT");
            end else begin
                n_uifr = n_uifr + 1;
                if (tb_med) n_med_fr_px = n_med_fr_px + 1;
                // ---- T2 UI row geometry (model): first row of the L4 table (row order) covering the pixel
                m_hit = 0; m_ban = 0; m_r = 0; m_sl = 0; m_cell = 0; m_col = 0; m_gr = 0; m_at = 0;
                for (k = 7; k >= 0; k = k - 1) begin
                    m_rt = tb_rt(t_pic3, k[2:0]);
                    m_sl = {k[2:0], t_us3[k]};
                    m_len = (dut.u_len[{k[2:0], t_us3[k]}] > m_rt[6:1]) ? m_rt[6:1] : dut.u_len[{k[2:0], t_us3[k]}];
                    m_w = m_len * (m_rt[0] ? 16 : 12);
                    m_h = m_rt[0] ? 32 : 24;
                    m_x0 = (m_rt[8:7] == 2'd0) ? m_rt[27:18] : (m_rt[8:7] == 2'd1) ? m_rt[27:18] - m_w : m_rt[27:18] - m_w / 2;
                    if (m_rt[28] && m_len != 0 && dut.y3 >= m_rt[17:9] && dut.y3 < m_rt[17:9] + m_h && dut.x3 >= m_x0 && dut.x3 < m_x0 + m_w) begin
                        m_hit = 1; m_ban = m_rt[0]; m_r = k;
                        m_cell = (dut.x3 - m_x0) / (m_rt[0] ? 16 : 12); m_col = (dut.x3 - m_x0) % (m_rt[0] ? 16 : 12);
                        m_gr = dut.y3 - m_rt[17:9]; m_at = dut.u_attr[{k[2:0], t_us3[k]}];
                    end
                end
                if (m_hit) m_sl = {m_r[2:0], t_us3[m_r]};          // T2 r2: slot of the hit row (the loop left row 0's)
                m_hid = m_hit && m_at[2] && t_bl3;
                // ---- data layers (positions from the REF; row boxes and A boxes from the model)
                m_plot_on = refd.plot_on;
                m_enbg = refd.x3 >= 52 && refd.x3 < 572 && refd.y3 >= 386 && refd.y3 < 424;
                eh = refd.enq3[5:0] - refd.enq3[5:2];
                ent = 420 - eh;
                m_en = refd.fl3[3] && refd.in_plot_x && refd.en_tag && refd.enq3[6] && refd.y3 < 420 && refd.y3 >= ent &&
                       !(refd.x3m56[0] || ((419 - refd.y3) % 4) == 3);
                m_eiv = refd.fl3[3] && refd.in_plot_x && refd.en_tag && !refd.enq3[6] && refd.y3 >= 416 && refd.y3 < 420;
                m_asbox = refd.x3 >= 400 && refd.x3 < 632 && refd.y3 >= 9 && refd.y3 < 37;
                m_ambox = t_md3 && refd.x3 >= 460 && refd.x3 < 632 && refd.y3 >= 48 && refd.y3 < 76;
                m_plbox = t_md3 && refd.x3 >= 12 && refd.x3 < 308 && refd.y3 >= 426 && refd.y3 < 454;
                lh = refd.lh; bdy = refd.y3 - (360 - lh);
                m_bar = refd.in_bar && refd.lay[0];
                rh = refd.rh;
                m_ref = refd.fl3[2] && refd.in_plot_x && rh != 0 && (refd.y3 == 360 - rh || refd.y3 == 359 - rh || (tb_hl && refd.y3 == 358 - rh)) && refd.lay[1];
                m_sc = 1'b0;
                if (refd.lay[0] && refd.fl3[0]) begin
                    if (refd.y3 >= 366 && refd.y3 < 368 && tb_tk(tb_wide, refd.x3)) m_sc = 1'b1;
                    if (refd.y3 >= 368 && refd.y3 < 384 && tb_fs(tb_wide, refd.x3 >> 3) != 8'h00) begin
                        m_c = asc[{tb_fs(tb_wide, refd.x3 >> 3) - 8'h20, refd.y3[3:0]}];
                        if (m_c[3'd7 - refd.x3[2:0]]) m_sc = 1'b1;
                    end
                end
                m_grid = refd.grid && refd.plot_bg && m_plot_on;
                m_halo = h_on(1);                                  // e21
                m_rpin = tb_rp && refd.x3 >= 36 && refd.x3 < 604 && refd.y3 >= 112 && refd.y3 < 368;
                m_rped = m_rpin && (refd.x3 < 38 || refd.x3 >= 602 || refd.y3 < 114 || refd.y3 >= 366);
                lower = (refd.on_hold && refd.lay[5]) ? 24'hFFFFFF : m_ref ? (tb_hl ? 24'hFFD080 : 24'hFF9000) :
                        refd.on_mark ? 24'hFF9000 :
                        m_bar ? ((bdy < 2) ? 24'h6BFFD8 : (bdy < (lh >> 1)) ? 24'h00E0A0 : 24'h009B78) :
                        refd.on_tick ? 24'hC9A45C : (m_en && refd.lay[2]) ? (refd.enq3[12] ? 24'hB0B0E0 : (refd.y3 == ent) ? 24'hFFE08A : 24'hC9A050) :
                        (m_eiv && refd.lay[2]) ? 24'h707070 : m_halo ? refd.dim : m_grid ? 24'h263445 :
                        (m_hit || m_asbox || m_ambox || m_plbox) ? refd.dim : m_rpin ? pan8(refd.d3) :
                        ((refd.plot_bg && m_plot_on) || (m_enbg && refd.lay[2])) ? ddim24(refd.d3) : refd.d3;
                m_ick = tb_prog - 3;                                // e24: instrument card frame (3 px)
                m_ic = tb_med && tb_pic == 2'd2 && tb_prog >= 4'd3 && tb_prog <= 4'd6 &&
                       refd.x3 >= 68 + 124 * m_ick && refd.x3 < 185 + 124 * m_ick && refd.y3 >= 249 && refd.y3 < 356 &&
                       (refd.x3 < 71 + 124 * m_ick || refd.x3 >= 182 + 124 * m_ick || refd.y3 < 252 || refd.y3 >= 353);
                m_card = (refd.on_card && !tb_med) || m_ic;
                if (m_ic) n_ic[m_ick] = n_ic[m_ick] + 1;
                m_mask = m_hit && m_ban && !m_hid;        // a banner row shown masks the data layers in its box
                base = m_card ? 24'h00E0A0 : m_sc ? 24'h99ABBC : m_rped ? 24'hB08040 : m_mask ? refd.dim : lower;
                if (!m_card && !m_sc && m_rped) n_pedg = n_pedg + 1;
                if (!m_card && !m_sc && !m_rped && !m_mask && lower == pan8(refd.d3) && m_rpin) n_pan = n_pan + 1;
                if (m_halo && lower == refd.dim) n_halo_u = n_halo_u + 1;
                if (!m_rpin && !m_hit && !m_asbox && !m_ambox && !m_plbox && ((refd.plot_bg && m_plot_on) || (m_enbg && refd.lay[2])) &&
                    lower == ddim24(refd.d3) && refd.d3 != 24'd0) n_ddat = n_ddat + 1;
                // ---- UI cell from the TB's normalised copy -> glyph coverage
                m_ga = 0; m_isl = 0; m_isr = 0; m_l1 = 0; m_asc = 0; m_bmiss = 0;
                if (m_hit) begin
                    m_c = (m_cell < tb_len[m_sl]) ? tb_nrm[m_sl][m_cell] : 9'h020;
                    m_p = (m_cell != 0) ? tb_nrm[m_sl][m_cell - 1] : 9'h020;
                    m_k = 9'h000;                            // {cjk, glyph} / {0, ASCII}; 0 = none
                    if (m_c[7:0] >= 8'h20 && m_c[7:0] <= 8'h7E) begin m_k = {1'b0, m_c[7:0]}; m_asc = 1; end
                    else if (m_c[7]) begin m_k = {1'b1, m_c[8], m_c[6:0]}; m_isl = 1; m_l1 = m_c[8]; end
                    else if (m_c[7:0] == 8'h01 && m_cell != 0 && m_p[7]) begin m_k = {1'b1, m_p[8], m_p[6:0]}; m_isr = 1; m_l1 = m_p[8]; end
                    if (m_ban) begin
                        m_bm = tb_bmap(m_k);
                        if ((m_isl || m_isr || m_asc) && m_bm[6]) m_ga = bana(m_bm[5:0], m_gr, m_col + (m_isr ? 16 : 0));
                        else if ((m_isl || m_isr || m_asc) && m_c[7:0] != 8'h20) m_bmiss = 1;
                    end else if (m_asc) m_ga = asca(m_c[7:0], m_gr, m_col);
                    else if (m_isl || m_isr) m_ga = cjka({m_k[7:0]}, m_gr, m_col + (m_isr ? 12 : 0));
                end
                m_tui = m_hit && !m_hid;
                // ---- A status (one line), media line, program line
                m_tas = 0; m_tam = 0; m_tpl = 0; m_tc = 24'hFFFFFF;
                if (!m_hit && refd.y3 >= 11 && refd.y3 < 35 && refd.x3 >= 404 && refd.x3 < 632) begin
                    m_cell = (refd.x3 - 404) / 12; m_col = (refd.x3 - 404) % 12; m_gr = refd.y3 - 11;
                    m_k1 = refd.fl3[5] ? 0 : 1;
                    m_s1 = (refd.fl3[0] && refd.fl3[6]) ? 3 : refd.fl3[0] ? 2 : refd.fl3[1] ? 4 : 5;
                    m_as = tb_st_c(m_k1, m_s1, m_cell);
                    m_tas = 1; m_ga = aloc(m_as, m_gr, m_col);
                    m_tc = (m_cell < 8) ? (refd.fl3[5] ? 24'h5CE08A : 24'hFF5A5A) : 24'hFFFFFF;
                    if (m_ga != 0) begin n_st_sp[m_s1] = n_st_sp[m_s1] + 1; if (m_cell < 8) n_as_lk = n_as_lk + 1; end
                end
                if (!m_hit && t_md3 && refd.y3 >= 50 && refd.y3 < 74 && refd.x3 >= 464 && refd.x3 < 632) begin
                    m_cell = (refd.x3 - 464) / 12; m_col = (refd.x3 - 464) % 12; m_gr = refd.y3 - 50;
                    m_as = tb_ma_c(loc_auto_f, m_cell);
                    if (m_cell == TB_MA_DIGIT) m_as = {2'b00, 8'h31 + dut.f_pic, 1'b0};
                    m_tam = 1; m_ga = aloc(m_as, m_gr, m_col); m_tc = 24'h00E0A0;
                end
                if (!m_hit && t_md3 && refd.y3 >= 428 && refd.y3 < 452 && refd.x3 >= 16 && refd.x3 < 304) begin
                    m_cell = (refd.x3 - 16) / 12; m_col = (refd.x3 - 16) % 12; m_gr = refd.y3 - 428;
                    m_as = tb_ple_c(tb_prog, m_cell);
                    m_tpl = 1; m_ga = aloc(m_as, m_gr, m_col);
                    m_sgr = tb_sg_c(tb_prog, tb_seg);                // e21: segment highlight (from the copy)
                    if (m_ga != 0) tr_plpx = tr_plpx + 1;            // r3 trace
                    if (!m_sgr[15]) m_tc = 24'hF2E8D0;
                    else if (m_cell >= m_sgr[14:9] && m_cell < m_sgr[8:3]) m_tc = tb_wx(m_sgr[2:0]);
                    else m_tc = 24'h5A5446;
                    if (m_ga != 0 && m_sgr[15]) begin
                        if (m_tc == 24'h5A5446) n_sg_dim = n_sg_dim + 1;
                        else n_sg[tb_prog[0] * 8 + tb_seg] = n_sg[tb_prog[0] * 8 + tb_seg] + 1;
                    end
                    if (m_ga != 0 && m_sgr[15] && tb_seg >= 5 && tb_prog == 0) n_sg[5] = n_sg[5] + 1;   // all dimmed
                    if (m_ga != 0 && tb_prog >= 2 && tb_prog <= 6) n_pl_e21[tb_prog] = n_pl_e21[tb_prog] + 1;
                end
                if (m_hit && t_md3 && refd.y3 >= 428 && refd.y3 < 452 && refd.x3 >= 16 && refd.x3 < 304) n_row_pl = n_row_pl + 1;
                if (m_tui) m_tc = uicol(m_at);
                m_ta = (m_tui || m_tas || m_tam || m_tpl) ? m_ga : 2'd0;
                exp = (m_ta != 0) ? blend(m_tc, base, m_ta) : base;
                exp = shx(exp, msr);                  // d19: shadow next to a visible curtain edge
                if (d_md !== exp) fail("UI frame pixel");
                if (m_tui && m_ga != 0) begin
                    n_ui_on = n_ui_on + 1; n_lev[m_ga] = n_lev[m_ga] + 1; n_pic[t_pic3] = n_pic[t_pic3] + 1;
                    if (m_r == 7) n_r7 = n_r7 + 1;
                    if (m_r == 6 && t_pic3 == 2'd3) n_r6p3 = n_r6p3 + 1;
                    if (m_ban) begin n_ban = n_ban + 1; if (m_asc) n_ban_asc = n_ban_asc + 1; if (m_isr) n_ban_r = n_ban_r + 1; end
                    else begin if (m_isl) n_cjk_l = n_cjk_l + 1; if (m_isr) n_cjk_r = n_cjk_r + 1; if (m_asc) n_asc = n_asc + 1; end
                    if (m_l1) n_l1 = n_l1 + 1;
                end
                if (m_hit && m_ban && m_bmiss && !m_hid) n_ban_miss = n_ban_miss + 1;
                if (m_hit && m_hid) n_hid = n_hid + 1;
                if (m_mask && lower != refd.dim && lower != refd.d3) n_ban_mask = n_ban_mask + 1;
                if (m_tas && m_ga != 0) n_as = n_as + 1;
                if (m_tam && m_ga != 0) n_am = n_am + 1;
                if (m_tpl && m_ga != 0) n_pl = n_pl + 1;
                if (m_sc && !tb_wide) n_sc_n = n_sc_n + 1;
                if (m_sc && tb_wide) n_sc_w = n_sc_w + 1;
                if (m_ref && tb_hl) n_hl = n_hl + 1;
                if (m_en && refd.lay[2]) n_seg = n_seg + 1;
                if (m_en && refd.lay[2] && refd.y3 == ent) n_en_top = n_en_top + 1;
                if (m_bar) n_bar_sh[(bdy < 2) ? 0 : (bdy < (lh >> 1)) ? 1 : 2] = n_bar_sh[(bdy < 2) ? 0 : (bdy < (lh >> 1)) ? 1 : 2] + 1;
                if (m_card) n_card = n_card + 1;
            end
        end
        if (d_mv && !m_ready) begin
            if (dut.xf3[3]) n_stall_mask = n_stall_mask + 1;
            if (dut.uh3 && dut.gs3 != 2'd0) n_stall_glyph = n_stall_glyph + 1;
        end
    end
    // ---------------------------------------------------------------- A text tables: RTL-derived (gen_t2) vs copy (make_tb_t2)
    integer n_tabdiff = 0, ti, tj, tc;
    initial begin
        for (ti = 0; ti < 2; ti = ti + 1) for (tj = 2; tj < 6; tj = tj + 1) for (tc = 0; tc < 19; tc = tc + 1)
            if (tb_st(ti, tj, tc) !== tb_st_c(ti, tj, tc)) n_tabdiff = n_tabdiff + 1;
        for (ti = 0; ti < 2; ti = ti + 1) for (tc = 0; tc < 14; tc = tc + 1)
            if (tc != TB_MA_DIGIT && tb_ma(ti, tc) !== tb_ma_c(ti, tc)) n_tabdiff = n_tabdiff + 1;
        for (ti = 0; ti < 16; ti = ti + 1) for (tc = 0; tc < 24; tc = tc + 1)
            if (tb_pl2e(ti, tc) !== tb_ple_c(ti, tc)) n_tabdiff = n_tabdiff + 1;   // e21: rows 1..6 = the e21 copy
        #1;
        for (ti = 0; ti < 8; ti = ti + 1) for (tj = 0; tj < 2; tj = tj + 1) for (tc = 0; tc < 64; tc = tc + 1)
            if (dut.u_chap.mem[ti * 128 + tj * 64 + tc] !== tb_cc_c(ti, tj, tc)) begin
                n_tabdiff = n_tabdiff + 1; if (n_tabdiff < 5) $display("TAB chapter ROM card %0d line %0d cell %0d", ti, tj, tc);
            end
    end
    // model frame state: latched at the DUT frame start (same rule as the DUT for the mask counter; the
    // highlight from the DUT page signals n_ref / identities, compared with the TB's own record)
    always @(posedge clk) if (!rst && dut.in_xfer && s_user) begin
        tb_med <= dut.n_med;
        tb_wide <= dut.n_lcfg == 2'd2;
        nk = (mk_mode == 2'd0) ? 0 : (mk_mode == 2'd2) ? 18 : (mk_mode == tb_mkm) ? ((tb_mkk == 18) ? 18 : tb_mkk + 1) : (mk_mode == 2'd3) ? 0 : 1;
        tb_cc_i <= cc_on && mk_mode == 2'd2; tb_ccfb_i <= cc_fb; tb_ccc_i <= cc_card; tb_s5c_i <= s5c; tb_rp_i <= rp_on;   // e21
        tb_seg <= seq_seg;
        tb_mkm_i <= mk_mode; tb_mkk_i <= nk;
        nid = dut.rf_pend ? dut.rf_id_b : dut.rf_id_f;
        tb_ref_shown = dut.n_ref;
        if (tb_ref_shown && !(tb_have && tb_id == nid)) begin tb_hlc = 30; tb_have <= 1; tb_id <= nid; end
        else if (tb_hlc > 0) tb_hlc = tb_hlc - 1;
        tb_hl <= tb_hlc > 0 && (tb_ref_shown && !(tb_have && tb_id == nid) || tb_hlc > 0);
        loc_auto_f <= loc_auto;
        tb_prog <= seq_prog;
        tb_pic <= play_index;   // e24 (as the DUT f_pic)
    end
    integer sg_i = 0;
    always @(posedge clk) if (!rst && dut.in_xfer && !s_user && dut.px == 10'd320 && dut.py == 9'd100 && dut.c_med) begin
        sg_i = sg_i + 1; {seq_prog, seq_seg} <= tb_seg_list(sg_i % TB_SEG_N);   // e21: (row, segment) list on media frames
        $display("  info r3: media frame %0d: step %0d (entry %0d -> %0d), program-line glyph px since the previous step %0d (shown row %0d seg %0d)",
                 frame, sg_i, (sg_i - 1) % TB_SEG_N, sg_i % TB_SEG_N, tr_plpx, tb_prog, tb_seg);
        tr_plpx = 0;
    end
    always @(posedge clk) begin
        tr_clk = tr_clk + 1;
        if (!rst && dut.in_xfer && s_user && frame >= 160 && frame <= 178)
            $display("  info r3: frame %0d flip: card shown %0d (on %0d card %0d fb %0d s5 %0d), op 11 %0d clocks before",
                     frame, cc_on && mk_mode == 2'd2, cc_on, cc_card, cc_fb, s5c, tr_clk - tr_cc_clk);
    end
    always @(posedge clk) if (!rst && (!link_up || ui_clear)) tb_have <= 0;
    initial begin tb_med = 0; tb_hl = 0; tb_wide = 0; tb_mkm = 0; tb_mkk = 0; tb_mkm_i = 0; tb_mkk_i = 0; loc_auto_f = 1; end
    // mk_closed / mk_opened timing
    // the pulses are registered: they come on the clock after the frame-start transfer that latched the frame
    integer n_mkc = 0, n_mko = 0, n_mkc_bad = 0;
    reg pv_fs1 = 0, pv_fs3 = 0;
    always @(posedge clk) if (!rst) begin
        if (d_mkc) begin n_mkc = n_mkc + 1; if (!pv_fs1) n_mkc_bad = n_mkc_bad + 1; end
        if (d_mko) begin n_mko = n_mko + 1; if (!pv_fs3) n_mkc_bad = n_mkc_bad + 1; end
        if ((pv_fs1 && !d_mkc) || (pv_fs3 && !d_mko)) n_mkc_bad = n_mkc_bad + 1;   // a due pulse missing
        pv_fs1 <= mk_mode == 2'd1 && dut.in_xfer && s_user && dut.n_mkk == 5'd18;
        pv_fs3 <= mk_mode == 2'd3 && dut.in_xfer && s_user && dut.n_mkk == 5'd18;
    end

    // ---------------------------------------------------------------- frozen registers while stalled
    reg [194:0] st3_prev; reg pl3;
    wire [194:0] st3_now = {dut.lat_v, dut.lat_code, dut.lat_cell, dut.lat_slot, dut.gs3, dut.gc3, dut.as3, dut.alk3, dut.cd3,
                            dut.font_q, dut.cjk24_q, dut.asc24_q, dut.ban32_q, dut.uat3, dut.xf3};
    always @(negedge clk) if (!rst) begin
        if (!pl3 && st3_now !== st3_prev) begin n_regerr = n_regerr + 1; if (n_regerr < 5) $display("REG stage 3 changed while stalled t=%0t", $time); end
        st3_prev <= st3_now; pl3 <= dut.load3;
    end

    // ---------------------------------------------------------------- stimulus
    integer pc = 0, ty, ln, j, pg = 0, wait_n;
    task commit_payload; input [7:0] t; input [7:0] l; integer b; begin
        while (dut.cst != 4'd0 || refd.cst != 4'd0) @(posedge clk);
        for (b = 0; b < l; b = b + 1) begin
            @(posedge clk); rp_we <= 1'b1; rp_addr <= {pg[0], b[7:0]}; rp_data <= stim[pc + b];
            // REF: second cells 02 -> 01 (rows), header byte 13 -> 0
            rr_data_ref <= (t == 8'h05 && b >= 4 && stim[pc + b] == 8'h02) ? 8'h01 : (t == 8'h06 && b == 13) ? 8'h00 : stim[pc + b];
            if (b < 52) cur_pay[b] <= stim[pc + b];
        end
        @(posedge clk); rp_we <= 1'b0; pl_commit <= 1'b1; pl_page <= pg[0]; pl_type <= t; pl_len <= l;
        @(posedge clk); pl_commit <= 1'b0;
        @(posedge clk);
        pg = pg + 1; pc = pc + l;
    end endtask
    initial begin
        rp_we = 0; rp_addr = 0; rp_data = 0; rr_data_ref = 0; pl_commit = 0; pl_page = 0; pl_type = 0; pl_len = 0;
        link_up = 1; pic_change = 0; ui_clear = 0; b_ana_status = 8'd3; play_index = 0; mk_mode = 0; loc_auto = 1;
        repeat (10) @(posedge clk);
        rst <= 1'b0;
        while (pc < TB_STIM_N && stim[pc] != 8'hFF) begin
            case (stim[pc])
                8'h01: begin wait_n = {stim[pc + 1], stim[pc + 2]}; pc = pc + 3; while (frame < wait_n) @(posedge clk); end
                8'h02: begin ty = stim[pc + 1]; ln = stim[pc + 2]; pc = pc + 3; commit_payload(ty, ln); end
                8'h03: begin @(posedge clk); play_index <= stim[pc + 1]; pc = pc + 2; end
                8'h04: begin @(posedge clk); link_up <= stim[pc + 1]; pc = pc + 2; end
                8'h05: begin @(posedge clk); pic_change <= 1'b1; @(posedge clk); pic_change <= 1'b0; pc = pc + 1; end
                8'h06: begin @(posedge clk); ui_clear <= 1'b1; @(posedge clk); ui_clear <= 1'b0; pc = pc + 1; end
                8'h07: begin @(posedge clk); b_ana_status <= stim[pc + 1]; pc = pc + 2; end
                8'h08: begin mr_mode = stim[pc + 1]; pc = pc + 2; end
                8'h09: begin sv_mode = stim[pc + 1]; pc = pc + 2; end
                8'h0C: begin @(negedge clk); dut.f_blink = stim[pc + 1]; refd.f_blink = stim[pc + 1]; pc = pc + 2; end
                8'h0D: begin @(posedge clk); mk_mode <= stim[pc + 1]; pc = pc + 2; end
                8'h0E: begin @(posedge clk); loc_auto <= stim[pc + 1]; pc = pc + 2; end
                8'h10: begin @(posedge clk); play_index <= stim[pc + 1]; pc = pc + 2; end   // local change (goto): no pic_change
                8'h11: begin while (vy != 240) @(posedge clk); @(posedge clk); tr_cc_clk = tr_clk;   // r3: op 11 applies at source line 240 (e21d2_r2_复核.md)
                       {cc_on, cc_fb} <= stim[pc + 1][7:6]; s5c <= stim[pc + 1][5:4]; cc_card <= stim[pc + 1][2:0]; pc = pc + 2; end   // e21
                default: begin $display("bad stim op %h at %0d", stim[pc], pc); $finish; end
            endcase
        end
        while (frame < TB_FRAMES) @(posedge clk);
        repeat (50) @(posedge clk);
        $display("pixels %0d (maintenance %0d, UI frames %0d, media %0d, mask %0d / front %0d), frames %0d, mismatches %0d",
                 n_px, n_maint, n_uifr, n_med_fr_px, n_mask_px, n_edge_px, frame, nerr);
        $display("T2 UI glyph px %0d (coverage 1/2/3: %0d %0d %0d): CJK left %0d, right %0d, ASCII %0d, library 1 %0d; pictures 0-3: %0d %0d %0d %0d; row 7 %0d, result row 6 %0d",
                 n_ui_on, n_lev[1], n_lev[2], n_lev[3], n_cjk_l, n_cjk_r, n_asc, n_l1, n_pic[0], n_pic[1], n_pic[2], n_pic[3], n_r7, n_r6p3);
        $display("T2 banner px %0d (ASCII %0d, right half %0d); unmapped banner cell px %0d; blink-hidden row px %0d; data masked under a banner %0d",
                 n_ban, n_ban_asc, n_ban_r, n_ban_miss, n_hid, n_ban_mask);
        $display("T2 A status px %0d (link %0d; LIVE %0d ADJUST %0d INVALID %0d NODATA %0d); media line %0d; program line %0d; row over the program line %0d",
                 n_as, n_as_lk, n_st_sp[2], n_st_sp[3], n_st_sp[4], n_st_sp[5], n_am, n_pl, n_row_pl);
        $display("S7 curtain rod px %0d; A text tables RTL vs copy: %0d differences", n_rod, n_tabdiff);
        $display("d19 curtain: pipe px %0d (node %0d, rim %0d), rod ends %0d, gradient px %0d (max step %0d), shadow rows %0d %0d %0d %0d %0d %0d",
                 n_pipe, n_node, n_rim, n_cap, n_grad, g_max, n_sh[0], n_sh[1], n_sh[2], n_sh[3], n_sh[4], n_sh[5]);
        $display("scale px narrow %0d wide %0d; reference highlight px %0d; energy segment px %0d (top %0d); bars top/upper/lower %0d %0d %0d; cards %0d",
                 n_sc_n, n_sc_w, n_hl, n_seg, n_en_top, n_bar_sh[0], n_bar_sh[1], n_bar_sh[2], n_card);
        $display("mk_closed %0d mk_opened %0d (bad %0d); stalls in the mask %0d, inside a glyph %0d; frozen-register errors %0d; flag format errors %0d; idle compares %0d",
                 n_mkc, n_mko, n_mkc_bad, n_stall_mask, n_stall_glyph, n_regerr, n_flagerr, n_idle_cmp);
        $display("commits: hdr %0d rows %0d drops %0d adopts %0d live %0d ref %0d energy %0d text %0d dropped %0d; ui_err %0d",
                 d_c[0], d_c[1], d_c[2], d_c[3], d_c[4], d_c[5], d_c[6], d_c[7], d_c[8], d_uerr);
        $display("e21 chapter px card/line: %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d; fallback %0d, hidden line px %0d, over a UI row box %0d, chapter frame px %0d",
                 n_cc[0], n_cc[1], n_cc[2], n_cc[3], n_cc[4], n_cc[5], n_cc[6], n_cc[7], n_cc[8], n_cc[9], n_cc[10], n_cc[11], n_cc[12], n_cc[13], n_cc[14],
                 n_cc_fb, n_cc_hid, n_cc_ovl, n_cc_fr);
        $display("e21 segments lit px row 0 seg 0..5: %0d %0d %0d %0d %0d %0d, row 1 seg 0..3: %0d %0d %0d %0d; dimmed %0d; e21 rows 2..6 px %0d %0d %0d %0d %0d",
                 n_sg[0], n_sg[1], n_sg[2], n_sg[3], n_sg[4], n_sg[5], n_sg[8], n_sg[9], n_sg[10], n_sg[11], n_sg_dim,
                 n_pl_e21[2], n_pl_e21[3], n_pl_e21[4], n_pl_e21[5], n_pl_e21[6]);
        $display("e24 instrument frame px card 0..3: %0d %0d %0d %0d", n_ic[0], n_ic[1], n_ic[2], n_ic[3]);
        $display("info e21 r2: REF picture differs from the r1 mapping on %0d row-decode clocks, %0d frame flips", n_rpic_row, n_rpic_flip);
        $display("e21 DATA_DIM %0d: data dim px %0d; halo px UI %0d maintenance %0d; report panel px %0d, edge %0d", `DDIM, n_ddat, n_halo_u, n_halo_m, n_pan, n_pedg);
        if (nerr == 0 && n_regerr == 0 && n_tabdiff == 0 &&
            n_cc[0] > 0 && n_cc[1] > 0 && n_cc[2] > 0 && n_cc[3] > 0 && n_cc[4] > 0 && n_cc[5] > 0 && n_cc[6] > 0 && n_cc[7] > 0 &&
            n_cc[8] > 0 && n_cc[9] > 0 && n_cc[10] > 0 && n_cc[11] > 0 && n_cc[12] > 0 && n_cc[13] > 0 && n_cc[14] > 0 &&
            n_cc_fb > 0 && n_cc_hid > 0 && n_cc_ovl > 0 &&
            n_ic[0] > 0 && n_ic[1] > 0 && n_ic[2] > 0 && n_ic[3] > 0 &&   // e24
            n_sg[0] > 0 && n_sg[1] > 0 && n_sg[2] > 0 && n_sg[3] > 0 && n_sg[4] > 0 && n_sg[5] > 0 &&
            n_sg[8] > 0 && n_sg[9] > 0 && n_sg[10] > 0 && n_sg[11] > 0 && n_sg_dim > 0 &&
            (`DDIM == 0 || (n_halo_u > 0 && n_halo_m > 0)) && n_ddat > 0 && n_pan > 0 && n_pedg > 0 && n_cjk_l > 0 && n_cjk_r > 0 && n_asc > 0 && n_l1 > 0 &&
            n_lev[1] > 0 && n_lev[2] > 0 && n_lev[3] > 0 && n_pic[0] > 0 && n_pic[1] > 0 && n_pic[2] > 0 && n_pic[3] > 0 &&
            n_r7 > 0 && n_r6p3 > 0 && n_ban > 0 && n_ban_asc > 0 && n_ban_r > 0 && n_ban_miss > 0 && n_hid > 0 && n_ban_mask > 0 &&
            n_as > 0 && n_as_lk > 0 && n_st_sp[2] > 0 && n_st_sp[3] > 0 && n_st_sp[4] > 0 && n_am > 0 && n_pl > 0 && n_row_pl > 0 &&
            n_med_fr_px > 0 && n_mask_px > 0 && n_edge_px > 0 && n_sc_n > 0 && n_sc_w > 0 && n_hl > 0 && n_seg > 0 && n_en_top > 0 &&
            n_bar_sh[0] > 0 && n_bar_sh[1] > 0 && n_bar_sh[2] > 0 && n_card > 0 && n_mkc > 0 && n_mko > 0 && n_mkc_bad == 0 &&
            n_stall_mask > 0 && n_stall_glyph > 0 && n_flagerr > 0 && n_maint > 0 && n_rod > 0 &&
            n_pipe > 0 && n_node > 0 && n_rim > 0 && n_cap > 0 && n_grad > 0 && g_max >= 29 &&
            n_sh[0] > 0 && n_sh[1] > 0 && n_sh[2] > 0 && n_sh[3] > 0 && n_sh[4] > 0 && n_sh[5] > 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end
    integer lastf = -1;
    always @(posedge clk) if (frame != lastf) begin lastf = frame; $display("[PROGRESS] frame %0d t=%0t mismatches %0d", frame, $time, nerr); $fflush; end
endmodule
