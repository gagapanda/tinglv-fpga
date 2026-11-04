`timescale 1ns/1ps

// 任务11-S8 S8-R (实施契约-修订2 §4, 修订1 §5.1): the low-rate SDRAM read port of the recording clips and the sample
// mailbox to the audio clock domain.
// mem_clk side
//   cmd_tog / cmd_clip / cmd_sess (from video_clk; cmd_clip and cmd_sess are stable before cmd_tog toggles):
//     a new clip: the queue and the remaining word count are reset (after any read burst still in flight has
//     returned - its words are dropped), then words 0 .. ceil(N / 2) - 1 of slot cmd_clip are read in bursts of up
//     to BURST words whenever the queue has room for a whole burst.
//   Bus sharing with the frame reader (media_frame_reader): req is registered and, while it is 1, the reader's
//   burst_grant is taken away (top: grant_v = burst_grant & !req & !owner), so the reader cannot start a burst;
//   the clip burst itself starts only when the reader has no burst active and nothing in flight. The two never
//   overlap, and returned words belong to the clip exactly while owner = 1 (burst active or words in flight).
//   Refresh: like the reader's, a burst starts only on burst_grant (the arbiter takes the grant away before a
//   refresh and waits for idle_bus, which includes owner through the top's busy / in-flight OR).
// Mailbox: one 16-bit sample at a time, in file order (low half of each word first); mb_sess / mb_data are stable
//   when mb_tog toggles. The audio side acknowledges every toggle it sees (ack_tog = the mb_tog level it took,
//   stale sessions included), and a sample is sent only while ack_tog == mb_tog, so the channel never holds two
//   samples and a new session never sees an old acknowledgement. Samples beyond N are not sent.
module clip_fetch #(
    parameter integer ADDR_WIDTH = 21,
    parameter integer CLIP_BASE = 1228800,
    parameter integer CLIP_SLOT = 131072,
    parameter integer BURST = 32,
    parameter integer QDEPTH = 256
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [71:0]           clip_samples,      // N per clip (18 bits each), static after the boot load
    // command from the audio domain
    input  wire                  cmd_tog,
    input  wire [1:0]            cmd_clip,
    input  wire [1:0]            cmd_sess,
    // SDRAM
    input  wire                  controller_init_done,
    input  wire                  burst_grant,
    input  wire                  other_busy,        // frame reader: burst active or words in flight
    output reg                   req,
    output wire                  owner,
    output reg                   app_rd_en,
    output reg  [ADDR_WIDTH-1:0] app_rd_addr,
    input  wire                  sdram_rd_valid,
    input  wire [31:0]           sdram_rd_data,
    // mailbox
    output reg                   mb_tog,
    output reg  [1:0]            mb_sess,
    output reg  [15:0]           mb_data,
    input  wire                  ack_tog,
    output reg                   overflow_seen
);
    localparam integer QW = $clog2(QDEPTH);
    reg [2:0]  cmd_s;
    reg [1:0]  ack_s;
    reg        pend_cmd;                // a command waits for the bus to drain
    reg [1:0]  clip_q, sess_q;
    reg [17:0] wleft;                   // words still to read
    reg [16:0] waddr;                   // next word of the slot
    reg [17:0] sleft;                   // samples still to send
    reg        active;
    reg        burst;
    reg [5:0]  bcnt;
    reg [6:0]  inflight;
    reg [QW:0] qcnt;
    reg [QW-1:0] wp, rp;
    reg [31:0] qmem [0:QDEPTH-1];
    reg [31:0] rd_q;
    reg        rd_v;                    // rd_q holds the popped word
    reg        half;                    // the next sample is the high half of rd_q

    wire       cmd_new = cmd_s[2] != cmd_s[1];
    wire [17:0] n_samp = clip_samples[clip_q * 18 +: 18];
    assign owner = burst || inflight != 0;
    wire [QW:0] room = QDEPTH - qcnt - inflight;
    wire       want = active && !pend_cmd && wleft != 0 && room >= BURST;
    wire       start_b = req && controller_init_done && burst_grant && !other_busy && !owner;
    wire       ret = sdram_rd_valid && inflight != 0;
    wire       push = ret && !pend_cmd;
    wire       pop = qcnt != 0 && !rd_v && !pend_cmd;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_s <= 3'd0; ack_s <= 2'd0; pend_cmd <= 1'b0; clip_q <= 2'd0; sess_q <= 2'd0;
            wleft <= 18'd0; waddr <= 17'd0; sleft <= 18'd0; active <= 1'b0; burst <= 1'b0; bcnt <= 6'd0;
            inflight <= 7'd0; qcnt <= 0; wp <= 0; rp <= 0; rd_v <= 1'b0; half <= 1'b0;
            req <= 1'b0; app_rd_en <= 1'b0; app_rd_addr <= {ADDR_WIDTH{1'b0}};
            mb_tog <= 1'b0; mb_sess <= 2'd0; mb_data <= 16'd0; overflow_seen <= 1'b0;
        end else begin
            cmd_s <= {cmd_s[1:0], cmd_tog};
            ack_s <= {ack_s[0], ack_tog};
            app_rd_en <= 1'b0;
            // ---- command: drop everything, wait for the clip's own reads in flight to return
            if (cmd_new) begin
                pend_cmd <= 1'b1;
                clip_q <= cmd_clip;
                sess_q <= cmd_sess;
                active <= 1'b0;
                req <= 1'b0;
            end else if (pend_cmd && !owner) begin
                pend_cmd <= 1'b0;
                active <= 1'b1;
                qcnt <= 0; wp <= 0; rp <= 0; rd_v <= 1'b0; half <= 1'b0;
                waddr <= 17'd0;
                wleft <= (n_samp + 18'd1) >> 1;
                sleft <= n_samp;
            end
            // ---- read bursts
            if (!cmd_new && !pend_cmd)
                req <= want && !start_b;
            if (start_b) begin
                burst <= 1'b1;
                bcnt <= (wleft >= BURST) ? BURST[5:0] : wleft[5:0];
            end
            if (burst) begin
                app_rd_en <= 1'b1;
                app_rd_addr <= CLIP_BASE + clip_q * CLIP_SLOT + waddr;
                waddr <= waddr + 17'd1;
                wleft <= wleft - 18'd1;
                if (bcnt == 6'd1) burst <= 1'b0;
                bcnt <= bcnt - 6'd1;
            end
            case ({burst, ret})
                2'b10: inflight <= inflight + 7'd1;
                2'b01: inflight <= inflight - 7'd1;
                default: ;
            endcase
            // ---- queue
            if (push) wp <= wp + 1'b1;
            if (pop) begin rp <= rp + 1'b1; rd_v <= 1'b1; end
            if (push && qcnt == QDEPTH && !pop) overflow_seen <= 1'b1;
            case ({push && !(qcnt == QDEPTH && !pop), pop})
                2'b10: qcnt <= qcnt + 1'b1;
                2'b01: qcnt <= qcnt - 1'b1;
                default: ;
            endcase
            // ---- mailbox: one sample, then wait for the ack
            if (active && !pend_cmd && !cmd_new && ack_s[1] == mb_tog && rd_v && sleft != 0) begin
                mb_data <= half ? rd_q[31:16] : rd_q[15:0];
                mb_sess <= sess_q;
                mb_tog <= ~mb_tog;
                sleft <= sleft - 18'd1;
                half <= ~half;
                if (half) rd_v <= 1'b0;
            end
        end
    end

    always @(posedge clk) begin
        if (push && !(qcnt == QDEPTH && !pop)) qmem[wp] <= sdram_rd_data;
        if (pop) rd_q <= qmem[rp];
    end
endmodule
