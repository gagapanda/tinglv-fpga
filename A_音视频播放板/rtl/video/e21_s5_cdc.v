`timescale 1ns/1ps

// 任务11-S8 e21 P2 (实施契约-e21b13 §1.2 / §1.4): picture slot 5 request / result between video_clk and mem_clk.
//   video -> mem: a request (content 0..2, gen) is held in v_c / v_g and announced by a toggle; the mem side takes the
//     values two clocks after the synchronised toggle changes (requests come from link commands, milliseconds apart,
//     so the held values are stable when read). allow (video level) is synchronised by two flip-flops.
//   mem -> video: a load result (s5_done of media_ingest_pipeline) is held in r_* and announced by a toggle; the
//     video side latches it two clocks after the toggle changes.
//   ready (video) = the latest result is a success of the latest request (same gen and content): slot 5 holds that
//     picture completely. A new request clears it on the same clock (its gen differs from every older result).
//   code (video) = size code of the latest successful result (1 640, 2 1280, 3 320), 0 before one.
// Reset (either side) clears everything: slot 5 is invalid until a load after the reset.
module e21_s5_cdc (
    // video_clk
    input  wire       vclk,
    input  wire       vrst,
    input  wire       v_req,              // one clock: new request
    input  wire [1:0] v_rc,
    input  wire [7:0] v_rg,
    input  wire       v_allow,
    output wire       v_ready,
    output reg  [1:0] v_code,
    output reg  [7:0] v_err,              // last result's error (00 = ok)
    output reg        v_res,              // a result for the latest request has arrived
    // mem_clk
    input  wire       mclk,
    input  wire       mrst_n,
    output reg        m_req,              // one clock
    output reg  [1:0] m_rc,
    output reg  [7:0] m_rg,
    output reg        m_allow,
    input  wire       m_done,
    input  wire       m_ok,
    input  wire [1:0] m_c,
    input  wire [7:0] m_g,
    input  wire [1:0] m_code,
    input  wire [7:0] m_err
);
    // ---------------------------------------------------------------- video side: request
    reg       q_tog;
    reg [1:0] q_c;
    reg [7:0] q_g;
    always @(posedge vclk or posedge vrst) begin
        if (vrst) begin
            q_tog <= 1'b0; q_c <= 2'd0; q_g <= 8'd0;
        end else if (v_req) begin
            q_tog <= ~q_tog; q_c <= v_rc; q_g <= v_rg;
        end
    end
    // ---------------------------------------------------------------- mem side: take the request, allow
    reg [3:0] mt;                          // toggle synchroniser + edge delay
    reg [1:0] ma;
    always @(posedge mclk or negedge mrst_n) begin
        if (!mrst_n) begin
            mt <= 4'd0; ma <= 2'd0; m_req <= 1'b0; m_rc <= 2'd0; m_rg <= 8'd0; m_allow <= 1'b0;
        end else begin
            mt <= {mt[2:0], q_tog};
            ma <= {ma[0], v_allow};
            m_allow <= ma[1];
            m_req <= mt[3] != mt[2];
            if (mt[3] != mt[2]) begin m_rc <= q_c; m_rg <= q_g; end
        end
    end
    // ---------------------------------------------------------------- mem side: result
    reg       r_tog, r_ok;
    reg [1:0] r_c, r_code;
    reg [7:0] r_g, r_err;
    always @(posedge mclk or negedge mrst_n) begin
        if (!mrst_n) begin
            r_tog <= 1'b0; r_ok <= 1'b0; r_c <= 2'd0; r_code <= 2'd0; r_g <= 8'd0; r_err <= 8'd0;
        end else if (m_done) begin
            r_tog <= ~r_tog; r_ok <= m_ok; r_c <= m_c; r_g <= m_g; r_code <= m_code; r_err <= m_err;
        end
    end
    // ---------------------------------------------------------------- video side: result
    reg [3:0] vt;
    reg       l_ok, l_have;
    reg [1:0] l_c;
    reg [7:0] l_g;
    always @(posedge vclk or posedge vrst) begin
        if (vrst) begin
            vt <= 4'd0; l_ok <= 1'b0; l_have <= 1'b0; l_c <= 2'd0; l_g <= 8'd0; v_code <= 2'd0; v_err <= 8'd0;
            v_res <= 1'b0;
        end else begin
            vt <= {vt[2:0], r_tog};
            if (vt[3] != vt[2]) begin
                l_ok <= r_ok; l_have <= 1'b1; l_c <= r_c; l_g <= r_g; v_err <= r_err;
                if (r_ok) v_code <= r_code;
            end
            if (v_req) v_res <= 1'b0;
            else if (vt[3] != vt[2] && r_g == q_g && r_c == q_c) v_res <= 1'b1;
        end
    end
    assign v_ready = l_have && l_ok && l_g == q_g && l_c == q_c && !v_req;
endmodule
