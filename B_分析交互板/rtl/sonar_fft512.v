`timescale 1ns/1ps

// 512-point radix-2 decimation-in-time FFT, 24-bit complex data, one butterfly at a
// time (8 clocks), in place in a 512 x 48 RAM. Bit-exact model: fft_fixed() in
// 参考模型/输入依据/sonar_ref_model.py:
//   input: real Q1.23 written to the bit-reversed address (ld_*), imaginary 0
//   stage s = 0..8, half = 2^s, butterfly (a, b = a + half), twiddle W^(j*2^(8-s))
//   t = round(b * W, 17)  (round-half-up = add 2^16, arithmetic shift)
//   a' = sat24(round((a + t) / 2)), b' = sat24(round((a - t) / 2))
// Output X[k] / 512 in Q1.23 through rd_* while idle: rd_addr in clock c -> data in c+2.
// 2304 butterflies x 8 clocks + overhead = 18.5k clocks (0.37 ms at 50 MHz).
module sonar_fft512 (
    input  wire               clk,
    input  wire               rst,
    input  wire               ld_we,
    input  wire [8:0]         ld_addr,          // already bit-reversed by the caller
    input  wire signed [23:0] ld_re,
    input  wire               start,
    output reg                busy,
    output reg                done,             // one-clock pulse
    input  wire [8:0]         rd_addr,
    output wire signed [23:0] rd_re,
    output wire signed [23:0] rd_im
);
    // ---------------------------------------------------------------- RAM
    reg  [47:0] mem [0:511];
    reg  [8:0]  ram_raddr;
    reg  [47:0] ram_rdata;
    wire        ram_we;
    wire [8:0]  ram_waddr;
    wire [47:0] ram_wdata;
    always @(posedge clk) begin
        if (ram_we)
            mem[ram_waddr] <= ram_wdata;
        ram_rdata <= mem[ram_raddr];
    end
    assign rd_re = ram_rdata[47:24];
    assign rd_im = ram_rdata[23:0];

    // ---------------------------------------------------------------- twiddle ROM
    reg  [7:0]  tw_addr;
    wire [35:0] tw_data;
    sonar_rom_twiddle u_tw (.clk(clk), .addr(tw_addr), .data(tw_data));

    // ---------------------------------------------------------------- control
    localparam [2:0] B0 = 3'd0, B1 = 3'd1, B2 = 3'd2, B3 = 3'd3, B4 = 3'd4, B5 = 3'd5,
                     B6 = 3'd6, B7 = 3'd7;
    reg  [2:0]  ph;
    reg  [3:0]  stage;                  // 0..8
    reg  [7:0]  bfly;                   // 0..255
    reg  signed [23:0] a_re, a_im, b_re, b_im;
    reg  signed [17:0] w_re, w_im;
    reg  signed [41:0] p1, p2, p3, p4;
    reg  signed [25:0] t_re, t_im;
    reg  signed [23:0] nb_re, nb_im;

    // butterfly addresses: a = group * 2 * half + j, b = a + half
    wire [8:0] half_m1 = (9'd1 << stage) - 9'd1;
    wire [8:0] j_idx   = {1'b0, bfly} & half_m1;
    wire [8:0] grp     = {1'b0, bfly} >> stage;
    wire [8:0] addr_a  = ((grp << 1) << stage) | j_idx;
    wire [8:0] addr_b  = addr_a | (9'd1 << stage);
    wire [7:0] tw_idx  = j_idx[7:0] << (4'd8 - stage);

    function signed [23:0] sat24;
        input signed [26:0] v;
        sat24 = (v > 27'sd8388607) ? 24'sd8388607 : (v < -27'sd8388608) ? -24'sd8388608 : v[23:0];
    endfunction

    wire signed [26:0] sum_re = a_re + t_re;
    wire signed [26:0] sum_im = a_im + t_im;
    wire signed [26:0] dif_re = a_re - t_re;
    wire signed [26:0] dif_im = a_im - t_im;
    wire signed [23:0] na_re  = sat24((sum_re + 27'sd1) >>> 1);
    wire signed [23:0] na_im  = sat24((sum_im + 27'sd1) >>> 1);
    wire signed [23:0] nbr    = sat24((dif_re + 27'sd1) >>> 1);
    wire signed [23:0] nbi    = sat24((dif_im + 27'sd1) >>> 1);

    assign ram_we    = ld_we | (busy && (ph == B6 || ph == B7));
    assign ram_waddr = ld_we ? ld_addr : (ph == B6) ? addr_a : addr_b;
    assign ram_wdata = ld_we ? {ld_re, 24'sd0} : (ph == B6) ? {na_re, na_im} : {nb_re, nb_im};

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy <= 1'b0; done <= 1'b0; ph <= B0; stage <= 4'd0; bfly <= 8'd0;
            ram_raddr <= 9'd0; tw_addr <= 8'd0;
            a_re <= 0; a_im <= 0; b_re <= 0; b_im <= 0; w_re <= 0; w_im <= 0;
            p1 <= 0; p2 <= 0; p3 <= 0; p4 <= 0; t_re <= 0; t_im <= 0; nb_re <= 0; nb_im <= 0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                ram_raddr <= rd_addr;
                if (start) begin
                    busy <= 1'b1; ph <= B0; stage <= 4'd0; bfly <= 8'd0;
                end
            end else begin
                case (ph)
                    B0: begin ram_raddr <= addr_a; tw_addr <= tw_idx; ph <= B1; end
                    B1: begin ram_raddr <= addr_b; ph <= B2; end
                    B2: begin a_re <= ram_rdata[47:24]; a_im <= ram_rdata[23:0];
                              w_re <= tw_data[35:18];   w_im <= tw_data[17:0]; ph <= B3; end
                    B3: begin b_re <= ram_rdata[47:24]; b_im <= ram_rdata[23:0]; ph <= B4; end
                    B4: begin
                        p1 <= b_re * w_re; p2 <= b_im * w_im;
                        p3 <= b_re * w_im; p4 <= b_im * w_re; ph <= B5;
                    end
                    B5: begin
                        t_re <= (p1 - p2 + 42'sd65536) >>> 17;
                        t_im <= (p3 + p4 + 42'sd65536) >>> 17;
                        ph <= B6;
                    end
                    B6: begin nb_re <= nbr; nb_im <= nbi; ph <= B7; end      // writes a
                    B7: begin                                                 // writes b
                        ph <= B0;
                        if (bfly == 8'd255) begin
                            bfly <= 8'd0;
                            if (stage == 4'd8) begin
                                busy <= 1'b0;
                                done <= 1'b1;
                                ram_raddr <= rd_addr;
                            end else
                                stage <= stage + 1'b1;
                        end else
                            bfly <= bfly + 1'b1;
                    end
                endcase
            end
        end
    end
endmodule
