`timescale 1ns/1ps

// 任务11-S8 S8-R (实施契约-修订2 §4): one recording clip CLIPn.WAV from the FAT32 file stream into its SDRAM slot
// (mem_clk). Header rule (byte by byte, file order; the same definition as 工具/clip_fmt.py check()):
//   bytes 0..39  must equal the canonical 44-byte header (bytes 4..7, the RIFF size, unchecked); the first byte that
//                differs, or is missing at the file end, fails with its field's code (0x51..0x5A);
//   bytes 40..43 data length n: even, 2..288000, else 0x5B (also a file ending inside it);
//   data         bytes 44 .. 43 + n; a file ending earlier is 0x5C. Bytes after them are not read (file_abort).
// A header error aborts the file at once. Samples are packed two per word in file order
// ({sample 2w+1, sample 2w} = {byte 4w+3, 4w+2, 4w+1, 4w}; an odd last sample pads the high half with 0) and written
// from word 0 of the slot at slot_base in bursts of up to BURST words, each burst-aligned and contiguous (the
// media_frame_loader contract with the controller), started on burst_grant like the loader's.
// done pulses once after file_end (file_done of the streamer) and the last write; err = 0 means the clip is valid,
// samples = n / 2. Other codes: 0x5D write queue overflow, 0x5E upstream (SD / FAT32) error.
module clip_ingest #(
    parameter integer ADDR_WIDTH = 21,
    parameter integer BURST = 32,
    parameter integer QDEPTH = 64
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,             // with the streamer's file_start
    input  wire [ADDR_WIDTH-1:0] slot_base,         // burst-aligned
    input  wire                  file_valid,
    input  wire [7:0]            file_byte,
    input  wire [31:0]           file_byte_offset,
    input  wire                  file_end,
    input  wire [7:0]            upstream_error,
    output reg                   file_abort,
    output reg                   done,
    output reg  [7:0]            err,
    output reg  [17:0]           samples,
    output wire                  busy,
    input  wire                  controller_init_done,
    input  wire                  burst_grant,
    output reg                   burst_active,
    output reg                   app_wr_en,
    output wire [ADDR_WIDTH-1:0] app_wr_addr,
    output wire [31:0]           app_wr_data
);
    localparam [7:0] E_OK = 8'h00, E_RIFF = 8'h51, E_WAVE = 8'h52, E_FMT = 8'h53, E_PCM = 8'h54, E_CHAN = 8'h55,
                     E_RATE = 8'h56, E_BRATE = 8'h57, E_ALIGN = 8'h58, E_BITS = 8'h59, E_DATA = 8'h5A,
                     E_LEN = 8'h5B, E_SHORT = 8'h5C, E_OVF = 8'h5D, E_FILE = 8'h5E;
    localparam integer QW = $clog2(QDEPTH);

    // canonical header byte (bytes 4..7 unchecked) and the field code of a header byte
    function [7:0] canon;
        input [5:0] o;
        case (o)
            6'd0: canon = "R"; 6'd1: canon = "I"; 6'd2: canon = "F"; 6'd3: canon = "F";
            6'd8: canon = "W"; 6'd9: canon = "A"; 6'd10: canon = "V"; 6'd11: canon = "E";
            6'd12: canon = "f"; 6'd13: canon = "m"; 6'd14: canon = "t"; 6'd15: canon = " ";
            6'd16: canon = 8'd16;                               // fmt size 16
            6'd20: canon = 8'd1;                                // PCM
            6'd22: canon = 8'd1;                                // mono
            6'd24: canon = 8'hC0; 6'd25: canon = 8'h5D;         // 24000
            6'd28: canon = 8'h80; 6'd29: canon = 8'hBB;         // 48000
            6'd32: canon = 8'd2;                                // block align
            6'd34: canon = 8'd16;                               // bits
            6'd36: canon = "d"; 6'd37: canon = "a"; 6'd38: canon = "t"; 6'd39: canon = "a";
            default: canon = 8'd0;
        endcase
    endfunction
    function [7:0] field;
        input [5:0] o;
        field = (o < 6'd4) ? E_RIFF : (o < 6'd12) ? E_WAVE : (o < 6'd20) ? E_FMT : (o < 6'd22) ? E_PCM :
                (o < 6'd24) ? E_CHAN : (o < 6'd28) ? E_RATE : (o < 6'd32) ? E_BRATE : (o < 6'd34) ? E_ALIGN :
                (o < 6'd36) ? E_BITS : (o < 6'd40) ? E_DATA : E_LEN;
    endfunction

    reg        active;                  // between start and done
    reg        hdr_ok;                  // all 44 header bytes checked and n valid
    reg        stop;                    // no more bytes taken (error or all data read)
    reg        fend;                    // file_end seen
    reg [5:0]  nxt;                     // header: next expected offset (bytes arrive in order from 0)
    reg [31:0] n;                       // data length
    reg [18:0] got;                     // data bytes received
    reg [23:0] sh;                      // bytes 0..2 of the current word
    reg [QW:0] qcnt;
    reg [QW-1:0] wp, rp;
    reg [17:0] wcnt;                    // words written (address of the next write)
    reg [5:0]  brem;
    reg        rd_seen;
    reg [31:0] rd_q;
    reg [31:0] qmem [0:QDEPTH-1];

    wire        hb = active && !stop && file_valid && file_byte_offset < 32'd44;
    wire [5:0]  ho = file_byte_offset[5:0];
    wire        db = active && !stop && hdr_ok && file_valid;
    wire        last_byte = db && (got + 19'd1 == n[18:0]);
    wire        push = db && (got[1:0] == 2'd3 || last_byte);
    wire [31:0] word = (got[1:0] == 2'd3) ? {file_byte, sh} :
                       (got[1:0] == 2'd1) ? {16'd0, file_byte, sh[7:0]} : 32'd0;   // last word: odd sample count
    wire        pop = burst_active && qcnt != 0;
    wire        flush = (fend || stop) && hdr_ok;
    wire        start_burst = active && hdr_ok && controller_init_done && burst_grant && !burst_active &&
                              !app_wr_en && qcnt != 0 && (qcnt >= BURST || flush);
    assign busy = active;
    assign app_wr_data = rd_seen ? rd_q : 32'd0;
    reg [ADDR_WIDTH-1:0] wa_q;
    assign app_wr_addr = rd_seen ? wa_q : {ADDR_WIDTH{1'b0}};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active <= 1'b0; hdr_ok <= 1'b0; stop <= 1'b0; fend <= 1'b0; nxt <= 6'd0; n <= 32'd0; got <= 19'd0;
            sh <= 24'd0; qcnt <= 0; wp <= 0; rp <= 0; wcnt <= 18'd0; brem <= 6'd0; burst_active <= 1'b0;
            app_wr_en <= 1'b0; rd_seen <= 1'b0; wa_q <= {ADDR_WIDTH{1'b0}};
            file_abort <= 1'b0; done <= 1'b0; err <= E_OK; samples <= 18'd0;
        end else begin
            done <= 1'b0;
            file_abort <= 1'b0;
            app_wr_en <= 1'b0;
            if (start) begin
                active <= 1'b1; hdr_ok <= 1'b0; stop <= 1'b0; fend <= 1'b0; nxt <= 6'd0; n <= 32'd0; got <= 19'd0;
                qcnt <= 0; wp <= 0; rp <= 0; wcnt <= 18'd0; burst_active <= 1'b0; err <= E_OK; samples <= 18'd0;
            end else if (active) begin
                // ---- header
                if (hb) begin
                    nxt <= ho + 6'd1;
                    if (ho >= 6'd40)
                        n[ho[1:0] * 8 +: 8] <= file_byte;
                    if (ho < 6'd40 && !(ho >= 6'd4 && ho < 6'd8) && file_byte != canon(ho)) begin
                        err <= field(ho); stop <= 1'b1; file_abort <= 1'b1;
                    end else if (ho == 6'd43) begin
                        if ({file_byte, n[23:0]} == 32'd0 || n[0] || {file_byte, n[23:0]} > 32'd288000) begin
                            err <= E_LEN; stop <= 1'b1; file_abort <= 1'b1;
                        end else begin
                            hdr_ok <= 1'b1;
                            samples <= {file_byte, n[23:0]} >> 1;
                        end
                    end
                end
                // ---- data
                if (db) begin
                    got <= got + 19'd1;
                    sh[got[1:0] * 8 +: 8] <= file_byte;
                    if (last_byte) begin
                        stop <= 1'b1; file_abort <= 1'b1;      // the rest of the file is not needed
                    end
                end
                if (push && qcnt == QDEPTH && !pop) begin
                    err <= E_OVF; stop <= 1'b1; file_abort <= 1'b1; hdr_ok <= 1'b0;
                end
                // ---- file end
                if (file_end) begin
                    fend <= 1'b1;
                    if (upstream_error != 0 && err == E_OK && !(hdr_ok && stop)) begin
                        err <= E_FILE; hdr_ok <= 1'b0;
                    end else if (err == E_OK && !stop) begin
                        // the file ended before the header or the data were complete
                        err <= hdr_ok ? E_SHORT : (nxt >= 6'd40) ? E_LEN :
                               (nxt >= 6'd4 && nxt < 6'd8) ? E_WAVE : field(nxt);
                        hdr_ok <= 1'b0;
                    end
                end
                // ---- write bursts
                if (start_burst) begin
                    burst_active <= 1'b1;
                    brem <= (qcnt >= BURST) ? BURST[5:0] : qcnt[5:0];
                end
                if (pop) begin
                    app_wr_en <= 1'b1;
                    rd_seen <= 1'b1;
                    rp <= rp + 1'b1;
                    wa_q <= slot_base + wcnt;
                    wcnt <= wcnt + 18'd1;
                    if (brem == 6'd1) burst_active <= 1'b0;
                    brem <= brem - 6'd1;
                end
                if (push && !(qcnt == QDEPTH && !pop)) wp <= wp + 1'b1;
                case ({push && !(qcnt == QDEPTH && !pop), pop})
                    2'b10: qcnt <= qcnt + 1'b1;
                    2'b01: qcnt <= qcnt - 1'b1;
                    default: ;
                endcase
                // ---- done: the file has ended (fend, registered: err is final) and every queued word of a valid
                // clip is written; an invalid clip drops its queue
                if (fend && !burst_active && !app_wr_en && !start_burst && (qcnt == 0 || !hdr_ok)) begin
                    active <= 1'b0; done <= 1'b1;
                end
            end
        end
    end

    // write queue: reset-free, registered read (as media_frame_loader)
    always @(posedge clk) begin
        if (push && !(qcnt == QDEPTH && !pop)) qmem[wp] <= word;
        if (pop) rd_q <= qmem[rp];
    end
endmodule
