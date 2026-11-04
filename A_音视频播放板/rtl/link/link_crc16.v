`timescale 1ns/1ps

// Board-link protocol V1, shared by board A and board B (single copy).
// CRC-16/CCITT-FALSE: poly 0x1021, init 0xFFFF, MSB first, no reflection, no final XOR
// (check value of "123456789" = 0x29B1, same as Python binascii.crc_hqx(data, 0xFFFF)).
// One byte per call; the frame CRC covers byte 2 (version) to the last payload byte.
module link_crc16 (
    input  wire [15:0] crc_in,
    input  wire [7:0]  data,
    output wire [15:0] crc_out
);
    function [15:0] step;
        input [15:0] c;
        input [7:0]  d;
        integer i;
        reg [15:0] r;
        begin
            r = c ^ {d, 8'h00};
            for (i = 0; i < 8; i = i + 1)
                r = r[15] ? {r[14:0], 1'b0} ^ 16'h1021 : {r[14:0], 1'b0};
            step = r;
        end
    endfunction

    assign crc_out = step(crc_in, data);
endmodule
