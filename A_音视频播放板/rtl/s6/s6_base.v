`timescale 1ns/1ps

// 任务09-S6 (S6-A) base (picture layer) brightness: one registered AXIS stage between video_frame_source
// and sonar_display6 (下一阶段方案修订 2 §3.3). Per channel out = (x * c + 128) >> 8, c = base_c(base) on
// picture frames (src_is_image), 256 (pass-through) otherwise; c = 256 is bit-exact pass-through. The level
// is taken at the transfer of the frame's first pixel (tuser) and held for the frame. valid / ready / user /
// last travel together; s_ready = !m_valid || m_ready (no dependence on s_valid).
module s6_base (
    input  wire        clk,
    input  wire        rst,
    input  wire [1:0]  base,
    input  wire        src_is_image,
    input  wire        s_user,
    input  wire        s_valid,
    input  wire        s_last,
    input  wire [23:0] s_data,
    output wire        s_ready,
    output reg         m_user,
    output reg         m_valid,
    output reg         m_last,
    output reg  [23:0] m_data,
    input  wire        m_ready
);
`include "s6_tables.vh"
    reg  [8:0] f_c;
    wire       load = !m_valid || m_ready;
    assign     s_ready = load;
    wire [8:0] c = s_user ? (src_is_image ? base_c(base) : 9'd256) : f_c;
    function [7:0] sc8;
        input [7:0] x;
        input [8:0] k;
        reg [16:0] p;
        begin p = x * k + 17'd128; sc8 = p[16] ? 8'hFF : p[15:8]; end
    endfunction
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            f_c <= 9'd256; m_user <= 1'b0; m_valid <= 1'b0; m_last <= 1'b0; m_data <= 24'd0;
        end else if (load) begin
            m_valid <= s_valid;
            if (s_valid) begin
                if (s_user) f_c <= c;
                m_user <= s_user; m_last <= s_last;
                m_data <= {sc8(s_data[23:16], c), sc8(s_data[15:8], c), sc8(s_data[7:0], c)};
            end
        end
    end
endmodule
