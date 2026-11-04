`timescale 1ns/1ps

// 任务11-S8 S8-M (实施契约-修订2 §2.2 / §2.3): fundamental estimate from the bin powers of one analyser frame
// (sonar_analyzer4 bin tap: bin_v / bin_k / bin_p of the frame pass, k = 0..255, P[k] = re^2 + im^2, k0 / 4).
// Bit-exact model: 工具/mic_pitch_model.py estimate().
//   k1   first maximum of P[k] over the narrow range k = 12..75 (as the analyser's narrow peak)
//   sig  peak significant: at least 32 of the 64 narrow bins have 32 P[k] <= P[k1] (>= 15.05 dB below the peak,
//        i.e. the median of the narrow bins is >= 15 dB below it)
//   harmonics: for d = 3, then 2: c = round(k1 / d); m = the first maximum of P over c - 1 .. c + 1 (bins >= 8);
//        a candidate when 16 P[m] >= P[k1] (within 12.04 dB of the peak). k0 = the candidate of d = 3, else of
//        d = 2, else k1 (the lowest-frequency candidate); div = 3 / 2 / 1
//   sub-bin estimate of k0 as the analyser's S6 rule: s = +1, Pn = P[k0 + 1] if P[k0 + 1] >= P[k0 - 1], else
//        s = -1, Pn = P[k0 - 1]; d7 = 0 if P[k0] = 0 or Pn = 0, LUT[255] if Pn >= P[k0], else LUT[floor(256 Pn /
//        P[k0])]; q = 128 k0 + s d7; t = (625 q + 256) >> 9 tenths of Hz
//   inr  2000 <= t <= 10000 (200..1000 Hz)
// The frame's bins are stored (256 x 48, block RAM); the evaluation runs after bin 255 (about 90 clocks) and ends
// with p_done. A new frame's bins during an evaluation are not expected (frames are 32 ms apart).
// Area (任务11-S8 b1 -> r3): one 49-bit register acc holds, by phase, the harmonic window maximum (S_H / S_HW),
// P[k0 - 1] then Pn (S_NB: Pn = the larger neighbour as it is read) and the divider remainder (S_DIV); the
// results are those of r2 (same rule, same order of comparisons). P[k0] is not copied: the read address stays at
// k0 after the S_NB reads, so rq = P[k0] through S_DIV (no bins are written during an evaluation, see above).
module mic_pitch_core (
    input  wire        clk,
    input  wire        rst,
    input  wire        bin_v,
    input  wire [7:0]  bin_k,
    input  wire [47:0] bin_p,
    output reg         p_done,
    output reg  [7:0]  p_k1,
    output reg  [7:0]  p_k0,
    output reg  [1:0]  p_div,
    output reg  [15:0] p_t,
    output reg         p_sig,
    output wire        p_inr
);
`include "mic_sub_lut.vh"
    reg  [47:0] pm [0:255];
    reg  [7:0]  ra;
    reg  [47:0] rq;
    always @(posedge clk) begin
        if (bin_v) pm[bin_k] <= bin_p;
        rq <= pm[ra];
    end

    localparam [3:0] S_IDLE = 4'd0, S_SIG = 4'd1, S_H = 4'd2, S_HW = 4'd3, S_SEL = 4'd4, S_NB = 4'd5,
                     S_DIV = 4'd6, S_LUT = 4'd7, S_Q = 4'd8, S_T = 4'd9;
    reg  [3:0]  st;
    reg  [7:0]  k1, k0, ri;
    reg  [47:0] p1;
    reg         have;
    reg  [6:0]  nlow;
    reg  [1:0]  d;                                   // 3 or 2 while the harmonic reads run
    reg  [7:0]  hc;                                  // centre c
    reg  [1:0]  hj;                                  // read index 0..2 (c - 1, c, c + 1)
    reg  [48:0] acc;                                 // window max / P[k0 - 1], Pn / remainder (by phase)
    wire [47:0] hm = acc[47:0];
    reg  [7:0]  hk;
    reg         hh;
    reg  [7:0]  c3k, c2k;
    reg         c3, c2;
    reg  [2:0]  rd_n;                                // reads issued in this phase
    reg  [2:0]  rv;                                  // read valid pipeline (data at rv[1])
    reg  [7:0]  rk0, rk1;                            // bin of the read in flight
    wire [47:0] pk = rq;                             // P[k0]: ra = k0 from the clock after the S_NB reads
    reg         s;
    wire [47:0] pr_v = (k0 == 8'd255) ? 48'd0 : rq;   // P[k0 + 1] as it is read (P[256] = 0)
    reg  [7:0]  r;
    reg  [3:0]  i;
    reg         z;
    reg  [6:0]  d7;
    reg  [14:0] q;

    assign p_inr = p_t >= 16'd2000 && p_t <= 16'd10000;
    wire [16:0] c3p = ({9'd0, k1} + 17'd1) * 17'd171;       // (k1 + 1) * 171 in 17 bits (r1: 9-bit product = 0)
    wire [7:0]  c3w = c3p[16:9];                             // round(k1 / 3), exact for k1 <= 75
    wire [7:0]  c2w = (k1 + 8'd1) >> 1;                      // round(k1 / 2)
    wire [7:0]  hk_rd = hc + {6'd0, hj} - 8'd1;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st <= S_IDLE; k1 <= 8'd0; k0 <= 8'd0; ri <= 8'd0; p1 <= 48'd0; have <= 1'b0; nlow <= 7'd0;
            d <= 2'd0; hc <= 8'd0; hj <= 2'd0; acc <= 49'd0; hk <= 8'd0; hh <= 1'b0; c3k <= 8'd0; c2k <= 8'd0;
            c3 <= 1'b0; c2 <= 1'b0; rd_n <= 3'd0; rv <= 3'd0; rk0 <= 8'd0; rk1 <= 8'd0; ra <= 8'd0;
            s <= 1'b0; r <= 8'd0; i <= 4'd0;
            z <= 1'b0; d7 <= 7'd0; q <= 15'd0;
            p_done <= 1'b0; p_k1 <= 8'd0; p_k0 <= 8'd0; p_div <= 2'd0; p_t <= 16'd0; p_sig <= 1'b0;
        end else begin
            p_done <= 1'b0;
            rv <= {rv[1:0], 1'b0};
            rk1 <= rk0;
            // running first maximum over the narrow range while the bins stream
            if (bin_v) begin
                if (bin_k == 8'd0)
                    have <= 1'b0;
                else if (bin_k >= 8'd12 && bin_k <= 8'd75 && (!have || bin_p > p1)) begin
                    k1 <= bin_k; p1 <= bin_p; have <= 1'b1;
                end
            end
            case (st)
                S_IDLE: if (bin_v && bin_k == 8'd255) begin
                    st <= S_SIG; ri <= 8'd12; nlow <= 7'd0; rd_n <= 3'd0;
                end
                // significance: read k = 12..75, count 32 P[k] <= P[k1]
                S_SIG: begin
                    if (ri <= 8'd75) begin
                        ra <= ri; rv[0] <= 1'b1; rk0 <= ri; ri <= ri + 8'd1;
                    end
                    if (rv[1] && {rq, 5'd0} <= {5'd0, p1}) nlow <= nlow + 7'd1;
                    if (ri > 8'd75 && rv == 3'd0) begin
                        st <= S_H; d <= 2'd3; hc <= c3w; hj <= 2'd0; hh <= 1'b0; rd_n <= 3'd0;
                        c3 <= 1'b0; c2 <= 1'b0;
                    end
                end
                // harmonic window of divisor d: reads c - 1, c, c + 1 (bins >= 8 only)
                S_H: begin
                    if (rd_n < 3'd3) begin
                        if (hk_rd >= 8'd8 && hc != 8'd0) begin ra <= hk_rd; rv[0] <= 1'b1; rk0 <= hk_rd; end
                        hj <= hj + 2'd1; rd_n <= rd_n + 3'd1;
                    end
                    if (rv[1] && (!hh || rq > hm)) begin acc <= {1'b0, rq}; hk <= rk1; hh <= 1'b1; end
                    if (rd_n == 3'd3 && rv == 3'd0) st <= S_HW;
                end
                S_HW: begin
                    if (d == 2'd3) begin
                        c3 <= hh && {hm, 4'd0} >= {4'd0, p1}; c3k <= hk;
                        d <= 2'd2; hc <= c2w; hj <= 2'd0; hh <= 1'b0; rd_n <= 3'd0;
                        st <= S_H;
                    end else begin
                        c2 <= hh && {hm, 4'd0} >= {4'd0, p1}; c2k <= hk;
                        st <= S_SEL;
                    end
                end
                S_SEL: begin
                    k0 <= c3 ? c3k : c2 ? c2k : k1;
                    p_div <= c3 ? 2'd3 : c2 ? 2'd2 : 2'd1;
                    rd_n <= 3'd0;
                    st <= S_NB;
                end
                // P[k0 - 1], P[k0], P[k0 + 1] (P[-1] = P[256] = 0)
                S_NB: begin
                    if (rd_n < 3'd3) begin
                        ra <= k0 + {5'd0, rd_n} - 8'd1; rv[0] <= 1'b1; rk0 <= {6'd0, rd_n[1:0]};
                        rd_n <= rd_n + 3'd1;
                    end else
                        ra <= k0;                            // rq = P[k0] from here to the end of S_DIV (pk)
                    if (rv[1]) begin
                        // P[k0 - 1] -> acc; P[k0 + 1]: s = +1 and Pn = P[k0 + 1] if it is >= P[k0 - 1],
                        // else s = -1 and Pn = P[k0 - 1] (already in acc)
                        if (rk1 == 8'd0) acc <= (k0 == 8'd0) ? 49'd0 : {1'b0, rq};
                        if (rk1 == 8'd2) begin
                            s <= !(pr_v >= acc[47:0]);
                            if (pr_v >= acc[47:0]) acc <= {1'b0, pr_v};
                        end
                    end
                    if (rd_n == 3'd3 && rv == 3'd0) begin
                        st <= S_DIV; i <= 4'd1;
                    end
                end
                S_DIV: begin
                    // acc = Pn, then the remainder
                    if (i == 4'd1) begin
                        z   <= pk == 48'd0 || acc[47:0] == 48'd0;
                        r   <= (acc[47:0] >= pk) ? 8'd255 : 8'd0;
                        i   <= (acc[47:0] >= pk) ? 4'd10 : 4'd2;
                    end else if (i != 4'd10) begin
                        if ({acc[47:0], 1'b0} >= {1'b0, pk}) begin
                            acc <= {acc[47:0], 1'b0} - {1'b0, pk}; r <= {r[6:0], 1'b1};
                        end else begin
                            acc <= {acc[47:0], 1'b0};              r <= {r[6:0], 1'b0};
                        end
                        i <= i + 4'd1;
                    end else
                        st <= S_LUT;
                end
                S_LUT: begin
                    d7 <= z ? 7'd0 : sub_lut(r);
                    st <= S_Q;
                end
                S_Q: begin
                    q <= s ? {k0, 7'd0} - {8'd0, d7} : {k0, 7'd0} + {8'd0, d7};
                    st <= S_T;
                end
                default: begin                               // S_T
                    p_t   <= ({1'b0, q, 9'd0} + {4'd0, q, 6'd0} + {5'd0, q, 5'd0} + {6'd0, q, 4'd0} + {10'd0, q} +
                              25'd256) >> 9;
                    p_k1  <= k1;
                    p_k0  <= k0;
                    p_sig <= nlow >= 7'd32;
                    p_done <= 1'b1;
                    st <= S_IDLE;
                end
            endcase
        end
    end
endmodule
