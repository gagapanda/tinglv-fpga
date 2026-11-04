`timescale 1ns/1ps

// dB code of a linear power value P (FFT power / 2^46 scale, see sonar_model_v2):
//   P = 0 -> 255; e = index of the MSB, m = the next 8 bits below it,
//   log2_q8 = 256 e + LOG2_LUT[m], code = (DB_OFFSET_X2 - (K_X2 * log2_q8 >> 8) + 128) >> 8,
//   clipped to 0..255 (0 = 0 dBFS, 0.5 dB per step). Bit-exact with db_code_fixed().
// go -> done after 4 clocks; code holds until the next go.
module sonar_dbcode (
    input  wire        clk,
    input  wire        rst,
    input  wire        go,
    input  wire [47:0] p,
    output reg         done,
    output reg  [7:0]  code
);
    localparam integer DB_OFFSET_X2 = 64733;
    localparam integer K_X2 = 1541;

    function [5:0] msb48;
        input [47:0] v;
        integer i;
        begin
            msb48 = 6'd0;
            for (i = 0; i < 48; i = i + 1)
                if (v[i]) msb48 = i[5:0];
        end
    endfunction

    reg  [47:0] v1;
    reg  [5:0]  e1, e2, e3;
    reg         z1, z2, z3;
    reg  [7:0]  m2;
    reg  [2:0]  ph;
    wire [8:0]  lut;
    sonar_rom_log2 u_lut (.clk(clk), .addr(m2), .data(lut));

    wire [47:0] sh_r = v1 >> (e1 - 6'd8);
    wire [15:0] sh_l = {8'd0, v1[7:0]} << (6'd8 - e1);
    wire [14:0] log2_q8 = {e3, 8'd0} + {6'd0, lut};
    wire [25:0] kl      = K_X2 * log2_q8;
    wire signed [26:0] code_q8 = DB_OFFSET_X2 - $signed({1'b0, kl[25:8]});
    wire signed [26:0] code_r  = (code_q8 + 27'sd128) >>> 8;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            v1 <= 48'd0; e1 <= 6'd0; e2 <= 6'd0; e3 <= 6'd0; z1 <= 1'b1; z2 <= 1'b1; z3 <= 1'b1;
            m2 <= 8'd0; ph <= 3'd0; done <= 1'b0; code <= 8'd255;
        end else begin
            done <= 1'b0;
            case (ph)
                3'd0: if (go) begin
                    v1 <= p; e1 <= msb48(p); z1 <= (p == 48'd0); ph <= 3'd1;
                end
                3'd1: begin                          // mantissa -> ROM address
                    m2 <= (e1 >= 6'd8) ? sh_r[7:0] : sh_l[7:0];
                    e2 <= e1; z2 <= z1; ph <= 3'd2;
                end
                3'd2: begin e3 <= e2; z3 <= z2; ph <= 3'd3; end     // ROM read
                default: begin
                    if (z3)
                        code <= 8'd255;
                    else if (code_r < 0)
                        code <= 8'd0;
                    else if (code_r > 255)
                        code <= 8'd255;
                    else
                        code <= code_r[7:0];
                    done <= 1'b1;
                    ph <= 3'd0;
                end
            endcase
        end
    end
endmodule
