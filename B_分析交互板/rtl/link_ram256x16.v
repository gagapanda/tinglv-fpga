`timescale 1ns/1ps

// 256 x 16 simple dual-port RAM, one clock, registered read (block-RAM inference).
// Used for the A sample FIFO and the B received-block slots.
module link_ram256x16 (
    input  wire        clk,
    input  wire        we,
    input  wire [7:0]  waddr,
    input  wire [15:0] wdata,
    input  wire [7:0]  raddr,
    output reg  [15:0] rdata
);
    reg [15:0] mem [0:255];

    always @(posedge clk) begin
        if (we)
            mem[waddr] <= wdata;
        rdata <= mem[raddr];
    end
endmodule
