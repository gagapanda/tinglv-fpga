`timescale 1ns/1ps

module sd_spi_byte_engine #(
    parameter integer CLK_DIV = 4
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [7:0] tx_byte,
    input  wire       miso,
    output reg        busy,
    output reg        done,
    output reg  [7:0] rx_byte,
    output reg        sclk,
    output reg        mosi
);

    localparam ST_IDLE = 2'd0;
    localparam ST_RUN  = 2'd1;
    localparam ST_END  = 2'd2;
    localparam integer DIV_BITS = (CLK_DIV <= 2) ? 1 : $clog2(CLK_DIV);

    reg [1:0] state;
    // e21 SPI25: CLK_DIV = 1 uses its own sequence (MOSI on falling edges, MISO sampled at the next falling edge)
    reg [DIV_BITS-1:0] div_count;
    reg [2:0] bit_count;
    reg [7:0] tx_shift;
    reg [7:0] rx_shift;

    generate if (CLK_DIV >= 2) begin : g_div
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= ST_IDLE;
            div_count <= {DIV_BITS{1'b0}};
            bit_count <= 3'd0;
            tx_shift  <= 8'hff;
            rx_shift  <= 8'h00;
            rx_byte   <= 8'h00;
            busy      <= 1'b0;
            done      <= 1'b0;
            sclk      <= 1'b0;
            mosi      <= 1'b1;
        end else begin
            done <= 1'b0;
            case (state)
                ST_IDLE: begin
                    busy      <= 1'b0;
                    sclk      <= 1'b0;
                    div_count <= {DIV_BITS{1'b0}};
                    bit_count <= 3'd0;
                    if (start) begin
                        busy     <= 1'b1;
                        tx_shift <= tx_byte;
                        rx_shift <= 8'h00;
                        mosi     <= tx_byte[7];
                        state    <= ST_RUN;
                    end
                end
                ST_RUN: begin
                    busy <= 1'b1;
                    if (!sclk && div_count == 0 && bit_count != 0)
                        mosi <= tx_shift[7];
                    if (div_count == CLK_DIV-1) begin
                        div_count <= {DIV_BITS{1'b0}};
                        if (!sclk) begin
                            sclk     <= 1'b1;
                            rx_shift <= {rx_shift[6:0], miso};
                            if (bit_count == 3'd7)
                                rx_byte <= {rx_shift[6:0], miso};
                        end else begin
                            sclk <= 1'b0;
                            if (bit_count == 3'd7) begin
                                state <= ST_END;
                            end else begin
                                bit_count <= bit_count + 1'b1;
                                tx_shift  <= {tx_shift[6:0], 1'b0};
                            end
                        end
                    end else begin
                        div_count <= div_count + 1'b1;
                    end
                end
                ST_END: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    sclk  <= 1'b0;
                    mosi  <= 1'b1;
                    state <= ST_IDLE;
                end
                default: state <= ST_IDLE;
            endcase
        end
    end
    end else begin : g_div1
    // e21 SPI25 (CLK_DIV = 1): one clk per SCLK half period. In ST_RUN sclk toggles every clock; on the clock sclk
    // falls the bit the card put out after the previous falling edge is sampled and MOSI moves to the next bit.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= ST_IDLE;
            div_count <= {DIV_BITS{1'b0}};
            bit_count <= 3'd0;
            tx_shift  <= 8'hff;
            rx_shift  <= 8'h00;
            rx_byte   <= 8'h00;
            busy      <= 1'b0;
            done      <= 1'b0;
            sclk      <= 1'b0;
            mosi      <= 1'b1;
        end else begin
            done <= 1'b0;
            div_count <= {DIV_BITS{1'b0}};
            case (state)
                ST_IDLE: begin
                    busy      <= 1'b0;
                    sclk      <= 1'b0;
                    bit_count <= 3'd0;
                    if (start) begin
                        busy     <= 1'b1;
                        tx_shift <= {tx_byte[6:0], 1'b1};
                        rx_shift <= 8'h00;
                        mosi     <= tx_byte[7];
                        state    <= ST_RUN;
                    end
                end
                ST_RUN: begin
                    busy <= 1'b1;
                    if (!sclk) begin
                        sclk <= 1'b1;                       // rising edge: the card samples MOSI
                    end else begin
                        sclk     <= 1'b0;                   // falling edge: sample MISO, next MOSI bit
                        rx_shift <= {rx_shift[6:0], miso};
                        mosi     <= tx_shift[7];
                        tx_shift <= {tx_shift[6:0], 1'b1};
                        if (bit_count == 3'd7) begin
                            rx_byte <= {rx_shift[6:0], miso};
                            state   <= ST_END;
                        end else
                            bit_count <= bit_count + 1'b1;
                    end
                end
                ST_END: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    sclk  <= 1'b0;
                    mosi  <= 1'b1;
                    state <= ST_IDLE;
                end
                default: state <= ST_IDLE;
            endcase
        end
    end
    end endgenerate
endmodule
