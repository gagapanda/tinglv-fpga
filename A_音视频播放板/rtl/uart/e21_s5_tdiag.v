`timescale 1ns/1ps

// e21 第 5 图位装载计时诊断（2026-11-01，Claude；只用于计时诊断版 S5_TDIAG = 1，交付配置不实例化）。
// mem_clk domain. KEY4 press: a LOAD of the next content (1, 2, 0, 1, ...; the boot preload already loaded 0) with its
// own gen (C0, C1, ...) straight into the slot-5 loader (beside the scene control's requests; a diagnostic gen can
// collide with a scene gen, irrelevant here). Times in ms (MS_CYCLES clocks), decimal, saturating at 999999.
// 8 digits (common anode, active low; dig_n[7] leftmost), KEY3 press steps the page (shows "P      n" for 0.5 s):
//   P0  last KEY4 LOAD, request -> result: [content][code 1 640 / 2 1280 / 3 320, E failed, - running][ms x 6]
//   P1  the same load, loader start -> result (no wait for a load in progress; 0 if it never ran): [content][code][ms x 6]
//   P2  [err hi][err lo][ ][gen hi][gen lo][s5_found][count hi][count lo]   (count = slot-5 results since reset)
//   P3  boot load, reset -> ingest done (includes the SD start-up delay): [b][ ][ms x 6]
//   P4  boot preload of content 0, ingest done -> its result: [0][code][ms x 6]
// e21 CRCC: P5 [C][ ][sectors with a data-CRC mismatch (error 05) x 6], P6 [sectors read x 8], both since reset (boot,
//   preload and every load), decimal; P7 [A auto on / - off][failed diagnostic loads x 3][diagnostic load results x 4].
//   KEY4 held AUTO_HOLD_MS: automatic loads on / off (each result -> AUTO_GAP_MS -> the next content 1, 2, 0, ...);
//   with automatic loads on a short KEY4 press sends nothing. The reader has no retry: a CRC mismatch fails its load.
// e21 CRCD: no truncation to zero on the display: P5 >= 1000000 shows 999999 and '-' in the 7th digit; P7 failures
//   >= 1000 show 999, results >= 10000 show 9999 (read as 'at least').
// e21 CRCT: those three counters hold only the shown digits (6 / 3 / 4) plus a sticky overflow bit (area: the 8-digit
//   versions flipped the mapping to K=6, 97.54 % slices); the sector counter keeps 8 digits.
module e21_s5_tdiag #(
    parameter integer SCAN_STEP_CYCLES = 8192,
    parameter integer DEBOUNCE_CYCLES  = 1000000,
    parameter integer MS_CYCLES        = 50000,
    parameter integer AUTO_HOLD_MS     = 1500,     // e21 CRCC
    parameter integer AUTO_GAP_MS      = 100,
    parameter integer TIMERS           = 1        // e21 CRCN: 0 = no ms timers (CRC-only diagnostic)
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        key3_n,
    input  wire        key4_n,
    input  wire        boot_done,          // ingest done (one clock)
    input  wire        s5_busy,
    input  wire        s5_done,
    input  wire        s5_ok,
    input  wire [1:0]  s5_c,
    input  wire [7:0]  s5_g,
    input  wire [1:0]  s5_code,
    input  wire [7:0]  s5_err,
    input  wire [2:0]  s5_found,
    input  wire        sec_done,           // e21 CRCC: a sector read (one clock)
    input  wire [7:0]  sec_err,            // its error code (05 = data CRC)
    output reg         dg_req,             // one clock
    output reg  [1:0]  dg_c,
    output reg  [7:0]  dg_g,
    output reg  [7:0]  seg_n,
    output reg  [7:0]  dig_n
);
    localparam [4:0] CH_DASH = 5'h10, CH_P = 5'h11, CH_BLANK = 5'h12;

    function [7:0] font;
        input [4:0] c;
        case (c)
            5'h00: font = 8'hC0;  5'h01: font = 8'hF9;  5'h02: font = 8'hA4;  5'h03: font = 8'hB0;
            5'h04: font = 8'h99;  5'h05: font = 8'h92;  5'h06: font = 8'h82;  5'h07: font = 8'hF8;
            5'h08: font = 8'h80;  5'h09: font = 8'h90;  5'h0A: font = 8'h88;  5'h0B: font = 8'h83;
            5'h0C: font = 8'hC6;  5'h0D: font = 8'hA1;  5'h0E: font = 8'h86;  5'h0F: font = 8'h8E;
            CH_DASH: font = 8'hBF;
            CH_P:    font = 8'h8C;
            default: font = 8'hFF;
        endcase
    endfunction

    // six-digit BCD + 1, saturating at 999999
    function [23:0] bcd_inc;
        input [23:0] v;
        integer i;
        reg c;
        begin
            bcd_inc = v;
            c = 1'b1;
            if (v != 24'h999999)
                for (i = 0; i < 6; i = i + 1)
                    if (c) begin
                        if (v[4*i +: 4] == 4'd9) bcd_inc[4*i +: 4] = 4'd0;
                        else begin bcd_inc[4*i +: 4] = v[4*i +: 4] + 4'd1; c = 1'b0; end
                    end
        end
    endfunction

    // e21 CRCC: eight-digit BCD + 1, saturating at 99999999
    function [31:0] bcd8_inc;
        input [31:0] v;
        integer i;
        reg c;
        begin
            bcd8_inc = v;
            c = 1'b1;
            if (v != 32'h99999999)
                for (i = 0; i < 8; i = i + 1)
                    if (c) begin
                        if (v[4*i +: 4] == 4'd9) bcd8_inc[4*i +: 4] = 4'd0;
                        else begin bcd8_inc[4*i +: 4] = v[4*i +: 4] + 4'd1; c = 1'b0; end
                    end
        end
    endfunction

    // e21 CRCT: four-digit BCD + 1, saturating at 9999
    function [15:0] bcd4_inc;
        input [15:0] v;
        integer i;
        reg c;
        begin
            bcd4_inc = v;
            c = 1'b1;
            if (v != 16'h9999)
                for (i = 0; i < 4; i = i + 1)
                    if (c) begin
                        if (v[4*i +: 4] == 4'd9) bcd4_inc[4*i +: 4] = 4'd0;
                        else begin bcd4_inc[4*i +: 4] = v[4*i +: 4] + 4'd1; c = 1'b0; end
                    end
        end
    endfunction

    // ---- keys (as sd_diag_seg7)
    reg [1:0]  k_s1, k_s2;          // [0] KEY3, [1] KEY4; 1 = pressed
    reg        k3_down, k4_down, k3_down_d, k4_down_d;
    reg [23:0] k3_cnt, k4_cnt;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            k_s1 <= 2'b00; k_s2 <= 2'b00;
            k3_down <= 1'b0; k4_down <= 1'b0; k3_down_d <= 1'b0; k4_down_d <= 1'b0;
            k3_cnt <= 24'd0; k4_cnt <= 24'd0;
        end else begin
            k_s1 <= ~{key4_n, key3_n};
            k_s2 <= k_s1;
            k3_down_d <= k3_down;
            k4_down_d <= k4_down;
            if (k_s2[0] == k3_down)
                k3_cnt <= 24'd0;
            else if (k3_cnt == DEBOUNCE_CYCLES - 1) begin
                k3_cnt <= 24'd0; k3_down <= k_s2[0];
            end else
                k3_cnt <= k3_cnt + 1'b1;
            if (k_s2[1] == k4_down)
                k4_cnt <= 24'd0;
            else if (k4_cnt == DEBOUNCE_CYCLES - 1) begin
                k4_cnt <= 24'd0; k4_down <= k_s2[1];
            end else
                k4_cnt <= k4_cnt + 1'b1;
        end
    end
    wire k3_press = k3_down && !k3_down_d;
    wire k4_press = k4_down && !k4_down_d;

    // ---- ms tick
    reg [16:0] pre;
    wire tick = pre == MS_CYCLES - 1;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) pre <= 17'd0;
        else pre <= tick ? 17'd0 : pre + 1'b1;

    // ---- e21 CRCC: sector / CRC counters, KEY4 hold -> automatic loads
    reg [31:0] n_sec;
    reg [23:0] n_crc;                               // e21 CRCT: 6 shown digits + crc_ovf
    reg        crc_ovf;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            n_sec <= 32'd0; n_crc <= 24'd0; crc_ovf <= 1'b0;
        end else if (sec_done) begin
            n_sec <= bcd8_inc(n_sec);
            if (sec_err == 8'h05) begin
                if (n_crc == 24'h999999) crc_ovf <= 1'b1;
                else n_crc <= bcd_inc(n_crc);
            end
        end
    reg        auto_on, hold_done;
    reg [11:0] hold_ms;
    reg [7:0]  gap_ms;
    wire       gap_ok = gap_ms >= AUTO_GAP_MS;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            auto_on <= 1'b0; hold_done <= 1'b0; hold_ms <= 12'd0;
        end else if (!k4_down) begin
            hold_done <= 1'b0; hold_ms <= 12'd0;
        end else if (tick && !hold_done) begin
            if (hold_ms >= AUTO_HOLD_MS - 1) begin auto_on <= !auto_on; hold_done <= 1'b1; end
            else hold_ms <= hold_ms + 1'b1;
        end

    // ---- timers and results
    reg        booted, pre_seen, pend, busy_d;
    reg [23:0] t_boot, t_pre, t_req, t_load, t_ld_run;
    reg [1:0]  pre_code, l_c, l_code;
    reg        pre_ok, l_ok, l_seen, run_seen;   // run_seen: the loader started after the KEY4 press
    reg [7:0]  l_err, l_g, n_res;
    reg [15:0] n_dres;                          // e21 CRCC: diagnostic load results / failures (BCD); CRCT: 4 / 3 digits
    reg [11:0] n_dfail;
    reg        fail_ovf, res_ovf;
    wire [15:0] dfail_inc = bcd4_inc({4'd0, n_dfail});   // e21 CRCT
    wire       fire = booted && ((k4_press && !auto_on) || (auto_on && !pend && gap_ok));   // e21 CRCC
    always @(posedge clk or negedge rst_n)
        if (!rst_n) gap_ms <= 8'd0;
        else if (fire || pend) gap_ms <= 8'd0;
        else if (tick && !gap_ok) gap_ms <= gap_ms + 1'b1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            booted <= 1'b0; pre_seen <= 1'b0; pend <= 1'b0; busy_d <= 1'b0;
            t_boot <= 24'd0; t_pre <= 24'd0; t_req <= 24'd0; t_load <= 24'd0; t_ld_run <= 24'd0;
            pre_code <= 2'd0; pre_ok <= 1'b0; run_seen <= 1'b0; l_c <= 2'd0; l_code <= 2'd0; l_ok <= 1'b0; l_seen <= 1'b0;
            l_err <= 8'd0; l_g <= 8'd0; n_res <= 8'd0; n_dres <= 16'd0; n_dfail <= 12'd0; fail_ovf <= 1'b0; res_ovf <= 1'b0;
            dg_req <= 1'b0; dg_c <= 2'd0; dg_g <= 8'hBF;
        end else begin
            dg_req <= 1'b0;
            busy_d <= s5_busy;
            if (!booted) begin
                if (boot_done) booted <= 1'b1;
                else if (tick && TIMERS != 0) t_boot <= bcd_inc(t_boot);          // e21 CRCN
            end else if (!pre_seen && tick && TIMERS != 0)
                t_pre <= bcd_inc(t_pre);
            if (s5_busy && !busy_d) begin t_ld_run <= 24'd0; run_seen <= 1'b1; end
            else if (s5_busy && tick && TIMERS != 0) t_ld_run <= bcd_inc(t_ld_run);   // e21 CRCN
            if (pend && tick && TIMERS != 0) t_req <= bcd_inc(t_req);
            if (fire) begin                                  // e21 CRCC (was: k4_press && booted)
                dg_req <= 1'b1;
                dg_c <= (l_seen ? l_c : 2'd0) == 2'd2 ? 2'd0 : (l_seen ? l_c : 2'd0) + 2'd1;
                dg_g <= dg_g + 8'd1 == 8'h00 ? 8'hC0 : dg_g + 8'd1;
                l_c <= (l_seen ? l_c : 2'd0) == 2'd2 ? 2'd0 : (l_seen ? l_c : 2'd0) + 2'd1;
                l_seen <= 1'b1;
                pend <= 1'b1; t_req <= 24'd0; run_seen <= 1'b0;
            end
            if (s5_done) begin
                n_res <= n_res + 8'd1;
                if (booted && !pre_seen) begin
                    pre_seen <= 1'b1; pre_ok <= s5_ok; pre_code <= s5_code;
                end
                if (pend && s5_c == dg_c && s5_g == dg_g) begin
                    pend <= 1'b0; l_ok <= s5_ok; l_code <= s5_code; l_err <= s5_err; l_g <= s5_g;
                    if (n_dres == 16'h9999) res_ovf <= 1'b1; else n_dres <= bcd4_inc(n_dres);      // e21 CRCC / CRCT
                    if (!s5_ok) begin if (n_dfail == 12'h999) fail_ovf <= 1'b1; else n_dfail <= dfail_inc[11:0]; end
                    t_load <= run_seen ? t_ld_run : 24'd0;   // no file (FF): the loader never ran
                end
            end
        end
    end

    // ---- page, "P n" for 0.5 s after KEY3
    reg [2:0]  page;
    reg [9:0]  pshow;               // ms left showing the page number
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            page <= 3'd0; pshow <= 10'd0;
        end else if (k3_press) begin
            page <= page + 1'b1; pshow <= 10'd500;          // e21 CRCC: P0..P7
        end else if (tick && pshow != 0)
            pshow <= pshow - 1'b1;

    wire [4:0] l_cd   = pend ? CH_DASH : !l_seen ? CH_BLANK : l_ok ? {3'b000, l_code} : 5'h0E;
    wire [4:0] p_cd   = !pre_seen ? CH_DASH : pre_ok ? {3'b000, pre_code} : 5'h0E;
    wire [23:0] ms_v  = (page == 3'd0) ? t_req : (page == 3'd1) ? t_load : (page == 3'd3) ? t_boot : t_pre;

    reg [15:0] scan_cnt;
    reg [2:0]  scan_idx;            // 0 = rightmost digit
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            scan_cnt <= 16'd0; scan_idx <= 3'd0;
        end else if (scan_cnt == SCAN_STEP_CYCLES - 1) begin
            scan_cnt <= 16'd0; scan_idx <= scan_idx + 1'b1;
        end else
            scan_cnt <= scan_cnt + 1'b1;

    reg [4:0] ch;
    always @* begin
        if (pshow != 0)
            ch = (scan_idx == 3'd7) ? CH_P : (scan_idx == 3'd0) ? {2'b00, page} : CH_BLANK;
        else if (page == 3'd5)                               // e21 CRCC
            ch = (scan_idx == 3'd7) ? 5'h0C : (scan_idx == 3'd6) ? (crc_ovf ? CH_DASH : CH_BLANK) :
                 crc_ovf ? 5'h09 : {1'b0, n_crc[4*scan_idx +: 4]};                      // e21 CRCD
        else if (page == 3'd6)
            ch = {1'b0, n_sec[4*scan_idx +: 4]};
        else if (page == 3'd7)
            ch = (scan_idx == 3'd7) ? (auto_on ? 5'h0A : CH_DASH) :
                 (scan_idx >= 3'd4) ? (fail_ovf ? 5'h09 : {1'b0, n_dfail[4*(scan_idx - 3'd4) +: 4]}) :
                 (res_ovf ? 5'h09 : {1'b0, n_dres[4*scan_idx +: 4]});                    // e21 CRCD
        else if (page == 3'd2)
            case (scan_idx)
                3'd7: ch = {1'b0, l_err[7:4]};   3'd6: ch = {1'b0, l_err[3:0]};   3'd5: ch = CH_BLANK;
                3'd4: ch = {1'b0, l_g[7:4]};     3'd3: ch = {1'b0, l_g[3:0]};     3'd2: ch = {2'b00, s5_found};
                3'd1: ch = {1'b0, n_res[7:4]};   default: ch = {1'b0, n_res[3:0]};
            endcase
        else if (scan_idx == 3'd7)
            ch = (page == 3'd3) ? 5'h0B : (page == 3'd4) ? 5'h00 : l_seen ? {3'b000, l_c} : CH_BLANK;
        else if (scan_idx == 3'd6)
            ch = (page == 3'd3) ? CH_BLANK : (page == 3'd4) ? p_cd : l_cd;
        else
            ch = {1'b0, ms_v[4*scan_idx +: 4]};
    end

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            seg_n <= 8'hFF; dig_n <= 8'hFF;
        end else begin
            seg_n <= font(ch);
            dig_n <= ~(8'b1 << scan_idx);
        end
endmodule
