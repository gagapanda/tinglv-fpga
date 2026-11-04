`timescale 1ns/1ps

// 任务11-S8 S8-R (实施契约-修订2 §4): audio-domain (video_clk) side of a recording clip: mailbox from clip_fetch,
// 24 kHz -> 48 kHz 2x linear interpolation, position and the end.
// Output sample k (k = 0 .. 2N - 1, N = samples of the clip, s = the clip's 24 kHz samples):
//   k even  s[k / 2]
//   k odd   (s[i] + s[i + 1] + 1) >>> 1 with i = (k - 1) / 2; the last odd sample pairs s[N - 1] with itself (no
//           read beyond the clip)
// start  (sonar_synth: the apply sample of a new clip request) - k = 0, a new session to clip_fetch; the samples
//        come a few microseconds later, so the first adv of a session waits (no output advance, sample 0) until
//        s[0] is here; a missing sample later is an underrun (under_seen; never expected).
// adv    one 48 kHz tick of the playing clip: `sample` is the value of this tick (sonar_synth latches it on the
//        same clock), then k advances. done pulses when k reaches 2N; rem = 2N - k; fade = rem <= FADE (the synth
//        starts its 16 ms ramp-down there), near = rem <= NEAR (the carousel waits, s7_program hold).
module clip_play #(
    parameter integer FADE = 768,                   // >= 763 samples of the synth ramp (RAMP_STEP 43)
    parameter integer NEAR = 24000                  // 0.5 s
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [71:0] clip_samples,                // N per clip (18 bits), static after the boot load
    input  wire        start,
    input  wire [1:0]  start_clip,
    input  wire        adv,
    output reg  [15:0] sample,
    output wire [18:0] rem,
    output reg         done,
    output wire        fade,
    output wire        near,
    output reg         under_seen,
    // clip_fetch
    output reg         cmd_tog,
    output reg  [1:0]  cmd_clip,
    output reg  [1:0]  cmd_sess,
    input  wire        mb_tog,
    input  wire [1:0]  mb_sess,
    input  wire [15:0] mb_data,
    output reg         ack_tog
);
    reg [18:0] rem_r;                                  // 2N - k (output samples left)
    reg        odd;                                    // k[0]
    reg [15:0] sa, sb;
    reg        va, vb, primed;
    reg [2:0]  mb_s;
    wire       mb_new = mb_s[2] != ack_tog;             // a mailbox toggle not acknowledged yet
    wire       last = (rem_r == 19'd1);
    wire       need_b = odd && !last;
    wire       have = va && (!need_b || vb);
    wire signed [16:0] avg2 = $signed({sa[15], sa}) + $signed({(need_b ? sb[15] : sa[15]), (need_b ? sb : sa)}) + 17'sd1;
    assign rem  = rem_r;
    assign fade = rem_r <= FADE;
    assign near = rem_r <= NEAR;

    always @(*) begin
        if (!have || rem_r == 19'd0)
            sample = 16'd0;
        else if (!odd)
            sample = sa;
        else
            sample = avg2[16:1];
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            rem_r <= 19'd0; odd <= 1'b0; sa <= 16'd0; sb <= 16'd0; va <= 1'b0; vb <= 1'b0; primed <= 1'b0;
            mb_s <= 3'd0; done <= 1'b0; under_seen <= 1'b0;
            cmd_tog <= 1'b0; cmd_clip <= 2'd0; cmd_sess <= 2'd0; ack_tog <= 1'b0;
        end else begin
            mb_s <= {mb_s[1:0], mb_tog};
            done <= 1'b0;
            if (start) begin
                odd <= 1'b0;
                rem_r <= {clip_samples[start_clip * 18 +: 18], 1'b0};
                va <= 1'b0; vb <= 1'b0; primed <= 1'b0;
                cmd_clip <= start_clip;
                cmd_sess <= cmd_sess + 2'd1;
                cmd_tog <= ~cmd_tog;
            end else begin
                if (adv && rem_r != 19'd0) begin
                    if (have) begin
                        primed <= 1'b1;
                        rem_r <= rem_r - 19'd1;
                        odd <= ~odd;
                        if (rem_r == 19'd1) done <= 1'b1;
                        if (odd) begin                     // s[i] used up
                            sa <= sb; va <= vb; vb <= 1'b0;
                        end
                    end else if (primed)
                        under_seen <= 1'b1;
                end
                // mailbox: every toggle is acknowledged; a sample of this session fills a free slot
                // (mb_sess / mb_data were stable before the toggle and stay until the acknowledgement)
                if (mb_new && !(adv && have && odd)) begin
                    if (mb_sess != cmd_sess) begin
                        ack_tog <= mb_s[2];
                    end else if (!va) begin
                        sa <= mb_data; va <= 1'b1; ack_tog <= mb_s[2];
                    end else if (!vb) begin
                        sb <= mb_data; vb <= 1'b1; ack_tog <= mb_s[2];
                    end
                end
            end
        end
    end
endmodule
