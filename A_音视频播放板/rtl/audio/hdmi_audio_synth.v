`timescale 1ns/1ps

// Board audio path for task 07, video_clk (25 MHz) domain only. From the task-06
// hdmi_audio_tone; pcm_sine_source is replaced by the shared harmonic source sonar_synth
// (requests from sonar_source_ctl, epoch / cause tags and execution events out):
//   SW3 (2-FF sync + stable-count debounce) and the frame gate -> synth gate
//   audio_rate_gen (48 kHz tick) -> sonar_synth (16-bit PCM)
//   -> 24-bit core samples {pcm16, 8'h00}, L = R -> hdmi_acr_gen (N = 6144, CTS = 25000).
// The core input contract follows the lecture 2 official example (top_tf_hdmi_audio.v):
// I_audio_valid is a one-clock pulse per 48 kHz sample in the pixel clock domain with
// 24-bit signed left/right data, I_acr_valid a one-clock pulse every 48 samples.
// pcm_valid / pcm_left / pcm_right are exactly the samples handed to the core (tap for
// waveform display and the analysis board).
// 任务11-S8 S8-R: clip_play (recording clips, 24 kHz -> 48 kHz) sits beside sonar_synth; its mailbox / command
// ports go to clip_fetch (mem_clk) through the top. With req_clip = 0 the path is the S7 one.
module hdmi_audio_synth #(
    parameter integer CLOCK_HZ           = 25000000,
    parameter integer SW_DEBOUNCE_CYCLES = 500000       // 20 ms at 25 MHz
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        sw_audio_raw,    // SW3 (C6): 1 = up = sound on
    input  wire        image_frame,     // current frame is an image frame
    // source request (sonar_source_ctl)
    input  wire        req_valid,
    output wire        req_ready,
    input  wire [7:0]  req_id,
    input  wire [1:0]  req_mode,
    input  wire [1:0]  req_model,
    input  wire [10:0] req_fa,
    input  wire [10:0] req_fb,
    input  wire        req_hard,
    input  wire        req_clip,
    input  wire [1:0]  req_cn,
    // S8-R clips
    input  wire [71:0] clip_samples,    // N per clip (video_clk copy, static)
    output wire        clip_cmd_tog,
    output wire [1:0]  clip_cmd_clip,
    output wire [1:0]  clip_cmd_sess,
    input  wire        clip_mb_tog,
    input  wire [1:0]  clip_mb_sess,
    input  wire [15:0] clip_mb_data,
    output wire        clip_ack_tog,
    output wire        clip_start,
    output wire        clip_done,
    output wire        clip_near,
    output wire        clip_under,
    output wire        act_clip,
    output wire [1:0]  act_cn,
    output wire [7:0]  smp_src,
    output reg         audio_on,        // debounced SW3
    output wire        sample_tick,     // 48 kHz tick: parameters / gate are applied here
    output wire        audible,         // gate: SW3 on and an image frame
    output wire [7:0]  smp_epoch,       // epoch / cause of the sample at pcm_valid
    output wire [5:0]  smp_cause,
    output wire        ev_exec,
    output wire        ev_stable,
    output wire [7:0]  ev_id,
    output wire [7:0]  ev_stable_id,
    output wire [1:0]  act_mode,
    output wire [1:0]  act_model,
    output wire [10:0] act_fa,
    output wire [10:0] act_fb,
    output wire [4:0]  act_terms,
    output wire        act_aud,
    output wire        aligned,
    output wire [1:0]  ramp_state,
    output wire        pcm_valid,
    output wire [23:0] pcm_left,
    output wire [23:0] pcm_right,
    output wire        acr_valid,
    output wire [19:0] acr_cts,
    output wire [19:0] acr_n
);
    localparam integer DB_BITS = (SW_DEBOUNCE_CYCLES <= 2) ? 1 : $clog2(SW_DEBOUNCE_CYCLES);

    reg sw_s1, sw_s2;
    reg [DB_BITS-1:0] db_cnt;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sw_s1    <= 1'b0;
            sw_s2    <= 1'b0;
            db_cnt   <= {DB_BITS{1'b0}};
            audio_on <= 1'b0;
        end else begin
            sw_s1 <= sw_audio_raw;
            sw_s2 <= sw_s1;
            if (sw_s2 == audio_on)
                db_cnt <= {DB_BITS{1'b0}};
            else if (db_cnt == SW_DEBOUNCE_CYCLES - 1) begin
                db_cnt   <= {DB_BITS{1'b0}};
                audio_on <= sw_s2;
            end else
                db_cnt <= db_cnt + 1'b1;
        end
    end

    wire tick;
    assign audible = audio_on && image_frame;
    assign sample_tick = tick;

    audio_rate_gen #(
        .CLOCK_HZ  (CLOCK_HZ),
        .SAMPLE_HZ (48000)
    ) u_rate (
        .clk  (clk),
        .rst  (rst),
        .tick (tick)
    );

    wire signed [15:0] pcm16;
    wire [7:0] st_exec_id, st_exec_epoch, st_stable_id, st_rej_id;
    wire [1:0] st_rej_code;
    wire signed [15:0] clip_s;
    wire       clip_fade, clip_adv;
    wire [1:0] clip_start_cn;
    clip_play u_clip (
        .clk(clk), .rst(rst), .clip_samples(clip_samples), .start(clip_start), .start_clip(clip_start_cn),
        .adv(clip_adv), .sample(clip_s), .rem(), .done(clip_done), .fade(clip_fade), .near(clip_near),
        .under_seen(clip_under), .cmd_tog(clip_cmd_tog), .cmd_clip(clip_cmd_clip), .cmd_sess(clip_cmd_sess),
        .mb_tog(clip_mb_tog), .mb_sess(clip_mb_sess), .mb_data(clip_mb_data), .ack_tog(clip_ack_tog));
    sonar_synth u_synth (
        .clk(clk), .rst(rst), .tick(tick), .gate(audible),
        .req_valid(req_valid), .req_ready(req_ready), .req_id(req_id), .req_mode(req_mode),
        .req_model(req_model), .req_fa(req_fa), .req_fb(req_fb), .req_hard(req_hard),
        .req_clip(req_clip), .req_cn(req_cn), .clip_sample(clip_s), .clip_fade(clip_fade),
        .clip_start(clip_start), .clip_start_cn(clip_start_cn), .clip_adv(clip_adv),
        .act_clip(act_clip), .act_cn(act_cn), .smp_src(smp_src),
        .pcm_valid(pcm_valid), .pcm(pcm16), .smp_epoch(smp_epoch), .smp_cause(smp_cause),
        .st_exec_id(st_exec_id), .st_exec_epoch(st_exec_epoch), .st_stable_id(st_stable_id),
        .ev_exec(ev_exec), .ev_stable(ev_stable), .ev_id(ev_id), .ev_stable_id(ev_stable_id),
        .st_rej_id(st_rej_id), .st_rej_code(st_rej_code),
        .act_mode(act_mode), .act_model(act_model), .act_fa(act_fa), .act_fb(act_fb),
        .act_terms(act_terms), .act_aud(act_aud), .aligned(aligned), .ramp_state(ramp_state));

    // 16-bit sample in the top bits of the 24-bit word (same scale, no clipping)
    assign pcm_left  = {pcm16, 8'h00};
    assign pcm_right = {pcm16, 8'h00};

    hdmi_acr_gen #(
        .CLOCK_HZ  (CLOCK_HZ),
        .SAMPLE_HZ (48000),
        .ACR_N     (6144)
    ) u_acr (
        .clk          (clk),
        .rst          (rst),
        .sample_valid (pcm_valid),
        .acr_valid    (acr_valid),
        .acr_cts      (acr_cts),
        .acr_n        (acr_n)
    );
endmodule
