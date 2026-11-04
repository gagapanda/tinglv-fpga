`timescale 1ns/1ps

// 任务11-S8 S8-M (实施契约-修订2 §2.1 / §2.5): analyser source select of the B top, B 50 MHz.
// mic_act = microphone page (mic_page) or stand-alone (link down for SOLO clocks and no module fault: mic_solo).
// mic_sel = mic_act one clock later selects the analyser's block input: the link's accepted PCM blocks (source 0,
// A session) or mic_front's blocks (source 1, microphone session); each source delivers whole blocks, so the
// switch is at a block boundary; the analyser's queue head carries the source (blk_src = mic_sel) and its read
// port reads the RAM of the block's source (ana_rsrc). Link blocks while the microphone is selected are dropped
// here (link_pcm_drop, saturating) - the link itself keeps receiving, checking and reporting. mic_enter = the
// clock mic_act rises (new microphone session in mic_front).
module mic_src_sel #(
    parameter integer SOLO = 100000000              // 2 s
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        mic_page,
    input  wire        link_up,
    input  wire        mic_fault,
    output wire        mic_act,
    output reg         mic_solo,
    output reg         mic_sel,
    output wire        mic_enter,
    output reg  [15:0] link_pcm_drop,
    // link blocks
    input  wire        l_valid,
    input  wire [1:0]  l_slot,
    input  wire [7:0]  l_sess,
    input  wire [31:0] l_first,
    input  wire [7:0]  l_epoch,
    input  wire [7:0]  l_cause,
    input  wire [15:0] l_rdata,
    // microphone blocks
    input  wire        m_valid,
    input  wire [1:0]  m_slot,
    input  wire [7:0]  m_sess,
    input  wire [31:0] m_first,
    input  wire [7:0]  m_epoch,
    input  wire [7:0]  m_cause,
    input  wire [15:0] m_rdata,
    // analyser
    output wire        q_valid,
    output wire [1:0]  q_slot,
    output wire [7:0]  q_sess,
    output wire [31:0] q_first,
    output wire [7:0]  q_epoch,
    output wire [7:0]  q_cause,
    input  wire        q_rsrc,
    output wire [15:0] q_rdata
);
    localparam integer SW = $clog2(SOLO + 1);
    reg  [SW-1:0] solo_cnt;
    reg           act_d;
    assign mic_act   = mic_page || mic_solo;
    assign mic_enter = mic_act && !act_d;
    always @(posedge clk or posedge rst)
        if (rst) begin
            solo_cnt <= {SW{1'b0}}; mic_solo <= 1'b0; mic_sel <= 1'b0; act_d <= 1'b0; link_pcm_drop <= 16'd0;
        end else begin
            if (link_up || mic_fault) begin solo_cnt <= {SW{1'b0}}; mic_solo <= 1'b0; end
            else if (solo_cnt == SOLO - 1) mic_solo <= 1'b1;
            else solo_cnt <= solo_cnt + 1'b1;
            mic_sel <= mic_act;
            act_d   <= mic_act;
            if (l_valid && mic_sel && link_pcm_drop != 16'hFFFF) link_pcm_drop <= link_pcm_drop + 1'b1;
        end
    assign q_valid = mic_sel ? m_valid : l_valid;
    assign q_slot  = mic_sel ? m_slot  : l_slot;
    assign q_sess  = mic_sel ? m_sess  : l_sess;
    assign q_first = mic_sel ? m_first : l_first;
    assign q_epoch = mic_sel ? m_epoch : l_epoch;
    assign q_cause = mic_sel ? m_cause : l_cause;
    assign q_rdata = q_rsrc ? m_rdata : l_rdata;
endmodule
