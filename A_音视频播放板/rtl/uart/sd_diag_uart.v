`timescale 1ns/1ps

// Read-only diagnostic UART (8N1 via the course uart_tx_byte). After reset it
// prints one BOOT line, then at most once each: SDFAIL (first sector-failure
// snapshot), LOADERR (top-level load error), IMGREADY. Every field is taken
// from latched, never-overwritten inputs; nothing here drives the design.
// count is decimal, all other numeric fields are upper-case hex.
module sd_diag_uart #(
    parameter integer CLKS_PER_BIT     = 434,
    parameter integer CLK_KHZ          = 50000,
    parameter integer SPI_CLK_DIV      = 16,
    parameter integer CHECK_CRC        = 1,
    parameter integer BOOT_IDLE_CYCLES = 50000
) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         diag_valid,
    input  wire [7:0]   diag_error,
    input  wire [2:0]   diag_phase,
    input  wire [31:0]  diag_lba,
    input  wire [7:0]   diag_r1,
    input  wire         diag_ccs,
    input  wire [9:0]   diag_rx_count,
    input  wire [15:0]  diag_crc_calc,
    input  wire [15:0]  diag_crc_recv,
    input  wire         diag_crc_seen,
    input  wire [127:0] diag_head,
    input  wire [2:0]   load_error_stage,
    input  wire [7:0]   load_error_code,
    input  wire [7:0]   load_error_detail,
    input  wire         image_ready,
    output wire         tx
);
    localparam integer BOOT_LEN  = 69;
    localparam integer FAIL_LEN  = 132;
    localparam integer LOAD_LEN  = 35;
    localparam integer READY_LEN = 10;
    localparam integer MAX_LEN   = FAIL_LEN;

    localparam [1:0] K_BOOT = 2'd0, K_FAIL = 2'd1, K_LOAD = 2'd2, K_READY = 2'd3;

    localparam integer SCLK_KHZ = CLK_KHZ / (2 * SPI_CLK_DIV);

    function [7:0] hx;
        input [3:0] n;
        hx = (n < 4'ha) ? (8'h30 + {4'b0, n}) : (8'h37 + {4'b0, n});
    endfunction

    function [7:0] dec;
        input integer v;
        dec = 8'h30 + v % 10;
    endfunction

    function [8*32-1:0] hx128;
        input [127:0] v;
        integer i;
        begin
            for (i = 0; i < 32; i = i + 1)
                hx128[8*i +: 8] = hx(v[4*i +: 4]);
        end
    endfunction

    function [11:0] bcd3;
        input [9:0] v;
        integer i;
        reg [21:0] s;
        begin
            s = {12'd0, v};
            for (i = 0; i < 10; i = i + 1) begin
                if (s[13:10] >= 4'd5) s[13:10] = s[13:10] + 4'd3;
                if (s[17:14] >= 4'd5) s[17:14] = s[17:14] + 4'd3;
                if (s[21:18] >= 4'd5) s[21:18] = s[21:18] + 4'd3;
                s = s << 1;
            end
            bcd3 = s[21:10];
        end
    endfunction

    reg [11:0] count_bcd;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) count_bcd <= 12'd0;
        else        count_bcd <= bcd3(diag_rx_count);

    wire [8*BOOT_LEN-1:0] boot_line = {
        "BOOT exhibit-pic1-uartdiag-20261004 spi_div=",
        dec(SPI_CLK_DIV / 10), dec(SPI_CLK_DIV),
        " sclk_khz=", dec(SCLK_KHZ / 10000), dec(SCLK_KHZ / 1000), dec(SCLK_KHZ / 100), dec(SCLK_KHZ / 10), dec(SCLK_KHZ),
        " crc=", dec(CHECK_CRC != 0), 8'h0d, 8'h0a};

    wire [8*FAIL_LEN-1:0] fail_line = {
        "SDFAIL code=", hx(diag_error[7:4]), hx(diag_error[3:0]),
        " phase=", hx({1'b0, diag_phase}),
        " lba=", hx(diag_lba[31:28]), hx(diag_lba[27:24]), hx(diag_lba[23:20]), hx(diag_lba[19:16]),
                 hx(diag_lba[15:12]), hx(diag_lba[11:8]), hx(diag_lba[7:4]), hx(diag_lba[3:0]),
        " r1=", hx(diag_r1[7:4]), hx(diag_r1[3:0]),
        " ccs=", hx({3'b0, diag_ccs}),
        " count=", hx(count_bcd[11:8]), hx(count_bcd[7:4]), hx(count_bcd[3:0]),
        " calc=", hx(diag_crc_calc[15:12]), hx(diag_crc_calc[11:8]), hx(diag_crc_calc[7:4]), hx(diag_crc_calc[3:0]),
        " recv=", hx(diag_crc_recv[15:12]), hx(diag_crc_recv[11:8]), hx(diag_crc_recv[7:4]), hx(diag_crc_recv[3:0]),
        " crcv=", hx({3'b0, diag_crc_seen}),
        " headv=", hx({3'b0, diag_rx_count >= 10'd16}),
        " head=", hx128(diag_head), 8'h0d, 8'h0a};

    wire [8*LOAD_LEN-1:0] load_line = {
        "LOADERR stage=", hx({1'b0, load_error_stage}),
        " code=", hx(load_error_code[7:4]), hx(load_error_code[3:0]),
        " detail=", hx(load_error_detail[7:4]), hx(load_error_detail[3:0]), 8'h0d, 8'h0a};

    wire [8*READY_LEN-1:0] ready_line = {"IMGREADY", 8'h0d, 8'h0a};

    reg  [1:0]  kind;
    reg  [7:0]  idx;
    reg         sending;
    reg         boot_sent, fail_sent, load_sent, ready_sent;
    reg  [15:0] idle_cnt;
    reg         tx_start;
    reg  [7:0]  tx_data;
    wire        tx_busy, tx_done;

    wire [8*MAX_LEN-1:0] line =
        (kind == K_BOOT) ? {boot_line,  {(MAX_LEN-BOOT_LEN)*8{1'b0}}} :
        (kind == K_FAIL) ? fail_line :
        (kind == K_LOAD) ? {load_line,  {(MAX_LEN-LOAD_LEN)*8{1'b0}}} :
                           {ready_line, {(MAX_LEN-READY_LEN)*8{1'b0}}};
    wire [7:0] len = (kind == K_BOOT) ? BOOT_LEN : (kind == K_FAIL) ? FAIL_LEN :
                     (kind == K_LOAD) ? LOAD_LEN : READY_LEN;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            kind <= K_BOOT;
            idx <= 8'd0;
            sending <= 1'b0;
            boot_sent <= 1'b0;
            fail_sent <= 1'b0;
            load_sent <= 1'b0;
            ready_sent <= 1'b0;
            idle_cnt <= 16'd0;
            tx_start <= 1'b0;
            tx_data <= 8'h00;
        end else begin
            tx_start <= 1'b0;
            if (!sending) begin
                idx <= 8'd0;
                if (!boot_sent) begin
                    if (idle_cnt == BOOT_IDLE_CYCLES - 1) begin
                        kind <= K_BOOT; boot_sent <= 1'b1; sending <= 1'b1;
                    end else
                        idle_cnt <= idle_cnt + 1'b1;
                end else if (diag_valid && !fail_sent) begin
                    kind <= K_FAIL; fail_sent <= 1'b1; sending <= 1'b1;
                end else if (load_error_stage != 3'd0 && !load_sent) begin
                    kind <= K_LOAD; load_sent <= 1'b1; sending <= 1'b1;
                end else if (image_ready && !ready_sent) begin
                    kind <= K_READY; ready_sent <= 1'b1; sending <= 1'b1;
                end
            end else if (!tx_busy && !tx_start && !tx_done) begin
                if (idx == len)
                    sending <= 1'b0;
                else begin
                    tx_data <= line[8*(MAX_LEN-1-idx) +: 8];
                    tx_start <= 1'b1;
                    idx <= idx + 1'b1;
                end
            end
        end
    end

    uart_tx_byte #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst_n(rst_n), .start(tx_start), .data(tx_data),
        .tx(tx), .busy(tx_busy), .done(tx_done)
    );
endmodule
