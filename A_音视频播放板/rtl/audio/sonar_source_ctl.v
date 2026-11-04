`timescale 1ns/1ps

// Board A sound-source control for link V3 / V4 (video_clk). 任务10-S7: the LOCAL sound is the board program
// (s7_program, 实施契约-修订2 §5) instead of the S6 picture tones; see "S7" below.
// Board A sound-source control for link V3 / V4 (video_clk). 任务08-S1 (V4): SOURCE mode 0 (silence)
// is accepted, model / fa / fb ignored; it is issued as a hard request (0, 0, 0, 0): from a
// sound it ramps to 0 and executes there (03, then 04 on the next cause-0 sample); when the
// synth already plays mode 0 the request is an identical one and reports 04 at once. Decides what sonar_synth plays and
// reports the actual execution of remote commands (任务07开发/文档/双板链路协议V3.md, 2 and 6):
//   LOCAL    the board program of the current picture (S7: elements of s7_program, each a hard request:
//            ramp, cause bit2; never a GLIDE). A picture change is a new visit of the program.
//   REMOTE   the parameters of the last SOURCE command from B
//   OFFMUTE  the link went down: request OFF (about 16 ms ramp to silence, then zero
//            samples); after OFFLINE_HOLD clocks -> LOCAL (local media demo, sound follows
//            A SW3 through the gate); a link coming back -> LOCAL at once
// Entering LOCAL from REMOTE: on RELEASE_LOCAL, a new B session, a restored link.
// Commands (cmd_new pulse from link3_master_a, once per new command id):
//   SOURCE  parameters checked (mode 0, or 1..3 with fa / fb 100..1600 Hz) -> status 01 and a synth
//           request; 03 when the synth executes it, 04 when it is stable (04 implies 03)
//   RELEASE -> LOCAL, status 01; 05 when the first local program element has executed
//   bad     85 (parameters) / 86 (unknown code), immediate
// Status changes are offered on st_we / st_val for the command st_id; the link master keeps
// only the newest command. Every synth request gets a new internal id; ev_exec / ev_stable
// of the synth (aligned with pcm_valid) are matched against the latest request, so a
// superseded request never reports.
// S7: in LOCAL every element offered by s7_program (seq_pend) is issued as a hard request on the first clock
// without a command / OFF request (seq_ack = that clock). Entering LOCAL (reset, OFF -> LOCAL, peer_new) and
// RELEASE_LOCAL start a new visit (seq_start). RELEASE_LOCAL no longer issues at once: it reserves the next
// request (last_rq = next id, kind 2, its command, not done), so a late execution of the superseded SOURCE
// request cannot report, and the first element then completes the release (05) as the S6 local tone did.
// seq_hold / seq_prog: the carousel wait rule and the program line row (s7_program).
// 任务11-S8 S8-R: S8_R = 1 passes the clip status to s7_program and issues its clip elements with req_clip /
// req_cn (B commands and the offline mute never request a clip). S8_R = 0: the S7 controller.
module sonar_source_ctl #(
    parameter integer OFFLINE_HOLD = 75000000,     // 3 s at 25 MHz
    parameter integer SEQ_DIV      = 1,            // S7: element times / SEQ_DIV (unit tests only; build = 1)
    parameter integer S8_R         = 0             // S8-R: recording clips on board 3 (s7_program)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [1:0]  play_index,
    input  wire        tick,              // S7: 48 kHz sample tick (element times)
    input  wire        auto,              // S7: automatic mode in effect (playback_control auto_mode)
    output wire        seq_hold,          // S7: element ends within 0.5 s (carousel waits)
    output wire [2:0]  seq_seg,           // e21: position of the executing element in its item (s7_program seg)
    output wire [3:0]  seq_prog,          // S7: program line row of the current item
    input  wire        link_up,
    input  wire        peer_new,          // valid reply from a new B session / after link loss
    // command from the link master
    input  wire        cmd_new,
    input  wire [7:0]  cmd_id,
    input  wire [7:0]  cmd_code,          // 02 SOURCE, 03 RELEASE_LOCAL, other = unknown
    input  wire [1:0]  cmd_mode,
    input  wire [1:0]  cmd_model,
    input  wire [10:0] cmd_fa,
    input  wire [10:0] cmd_fb,
    output reg         st_we,
    output reg  [7:0]  st_id,
    output reg  [7:0]  st_val,
    // synth request
    output reg         req_valid,
    input  wire        req_ready,
    output reg  [7:0]  req_id,
    output reg  [1:0]  req_mode,
    output reg  [1:0]  req_model,
    output reg  [10:0] req_fa,
    output reg  [10:0] req_fb,
    output reg         req_hard,
    output reg         req_clip,          // S8-R: the request plays clip req_cn (program elements only)
    output reg  [1:0]  req_cn,
    // S8-R clip status (s7_program)
    input  wire [3:0]  clip_ok,
    input  wire        clip_start,
    input  wire        clip_done,
    input  wire        clip_near,
    // synth events
    input  wire        ev_exec,
    input  wire [7:0]  ev_id,
    input  wire        ev_stable,
    input  wire [7:0]  ev_stable_id,
    // status for the link (A bytes 152, 158, 164)
    output wire        remote,            // B owns the source and its command has executed
    output wire        offmute,
    output wire        req_open,          // latest request not executed yet
    output reg  [7:0]  exec_cmd,          // B command of the latest execution, 0 = local
    output reg  [7:0]  stable_cmd,
    output reg         exec_pulse         // one clock: the latest request executed (for the sample index)
);
    localparam [1:0] S_LOCAL = 2'd0, S_REMOTE = 2'd1, S_OFF = 2'd2;
    localparam [7:0] C_SOURCE = 8'h02, C_RELEASE = 8'h03;
    localparam [7:0] ST_PEND = 8'h01, ST_EXEC = 8'h03, ST_STABLE = 8'h04, ST_REL = 8'h05,
                     ST_BADPAR = 8'h85, ST_BADCODE = 8'h86;

    reg [1:0]  state;
    reg        link_d;
    reg [26:0] off_cnt;
    reg        local_due;                 // a new program visit is to be started
    reg        off_due;
    reg        remote_seen;               // a SOURCE of this remote period has executed

    // the latest request and what it belongs to
    reg [7:0]  rq_cnt;                    // internal request ids
    reg [7:0]  last_rq;
    reg [7:0]  last_cmd;                  // B command id of the latest request, 0 = local
    reg [1:0]  last_kind;                 // 0 local / off, 1 SOURCE, 2 RELEASE
    reg        last_done;                 // latest request executed
    reg        last_stable;
    // the newest command and its state
    reg [7:0]  cur_cmd;
    reg        cur_open;                  // waiting for an execution / stable report

    wire f_ok_a = cmd_fa >= 11'd100 && cmd_fa <= 11'd1600;
    wire f_ok_b = cmd_fb >= 11'd100 && cmd_fb <= 11'd1600;
    wire par_ok = (cmd_mode == 2'd1 || cmd_mode == 2'd3) ? f_ok_a :
                  (cmd_mode == 2'd2) ? (f_ok_a && f_ok_b) : 1'b1;     // mode 0: no parameters

    // ---- S7 board program
    reg         seq_start;
    wire        seq_pend;
    wire [1:0]  el_mode, el_model;
    wire [10:0] el_fa, el_fb;
    wire        el_clip;
    wire [1:0]  el_cn;
    wire        link_fall = link_d && !link_up;
    wire        seq_ack   = state == S_LOCAL && seq_pend && !cmd_new && !off_due && !link_fall && !local_due;
    s7_program #(.D45(21600 / SEQ_DIV), .D50(24000 / SEQ_DIV), .D80(38400 / SEQ_DIV), .S8_R(S8_R)) u_prog (
        .clk (clk), .rst (rst), .tick (tick), .run (state == S_LOCAL), .start (seq_start), .board (play_index),
        .auto (auto), .ack (seq_ack), .pend (seq_pend), .el_mode (el_mode), .el_model (el_model),
        .el_fa (el_fa), .el_fb (el_fb), .hold (seq_hold), .prog (seq_prog), .seg (seq_seg),   // e21:
        .clip_ok (clip_ok), .clip_start (clip_start), .clip_done (clip_done), .clip_near (clip_near),
        .el_clip (el_clip), .el_cn (el_cn)
    );

    assign remote   = state == S_REMOTE && remote_seen;
    assign offmute  = state == S_OFF;
    assign req_open = !last_done;

    task issue;
        input [1:0]  mode;
        input [1:0]  model;
        input [10:0] fa;
        input [10:0] fb;
        input        hard;
        input [7:0]  cmd;
        input [1:0]  kind;
        input        clip;
        input [1:0]  cn;
        begin
            req_valid <= 1'b1;
            req_clip  <= clip;
            req_cn    <= cn;
            req_id    <= rq_cnt + 8'd1;
            req_mode  <= mode;  req_model <= model;  req_fa <= fa;  req_fb <= fb;  req_hard <= hard;
            rq_cnt    <= rq_cnt + 8'd1;
            last_rq   <= rq_cnt + 8'd1;
            last_cmd  <= cmd;
            last_kind <= kind;
            last_done <= 1'b0;
            last_stable <= 1'b0;
        end
    endtask

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= S_LOCAL; link_d <= 1'b0; off_cnt <= 27'd0; seq_start <= 1'b0;
            local_due <= 1'b1; off_due <= 1'b0; remote_seen <= 1'b0;
            rq_cnt <= 8'd0; last_rq <= 8'd0; last_cmd <= 8'd0; last_kind <= 2'd0;
            last_done <= 1'b1; last_stable <= 1'b1; cur_cmd <= 8'd0; cur_open <= 1'b0;
            st_we <= 1'b0; st_id <= 8'd0; st_val <= 8'd0;
            req_valid <= 1'b0; req_id <= 8'd0; req_mode <= 2'd0; req_model <= 2'd0;
            req_fa <= 11'd0; req_fb <= 11'd0; req_hard <= 1'b0; req_clip <= 1'b0; req_cn <= 2'd0;
            exec_cmd <= 8'd0; stable_cmd <= 8'd0; exec_pulse <= 1'b0;
        end else begin
            st_we      <= 1'b0;
            exec_pulse <= 1'b0;
            link_d     <= link_up;
            seq_start  <= 1'b0;
            if (req_valid && req_ready)
                req_valid <= 1'b0;

            // ---- synth events (latest request only)
            if (ev_exec && ev_id == last_rq && !last_done) begin
                last_done  <= 1'b1;
                exec_cmd   <= last_cmd;
                exec_pulse <= 1'b1;
                if (last_kind == 2'd1) remote_seen <= 1'b1;
                if (cur_open && last_cmd == cur_cmd && last_kind != 2'd0) begin
                    st_we <= 1'b1; st_id <= cur_cmd;
                    st_val <= (last_kind == 2'd2) ? ST_REL : (ev_stable && ev_stable_id == last_rq) ? ST_STABLE : ST_EXEC;
                    if (last_kind == 2'd2 || (ev_stable && ev_stable_id == last_rq)) cur_open <= 1'b0;
                end
            end
            if (ev_stable && ev_stable_id == last_rq && !last_stable) begin
                last_stable <= 1'b1;
                stable_cmd  <= last_cmd;
                if (cur_open && last_cmd == cur_cmd && last_kind == 2'd1 && (last_done || ev_exec)) begin
                    st_we <= 1'b1; st_id <= cur_cmd; st_val <= ST_STABLE; cur_open <= 1'b0;
                end
            end

            // ---- link state
            if (link_d && !link_up && state != S_OFF) begin
                state <= S_OFF; off_cnt <= 27'd0; off_due <= 1'b1; local_due <= 1'b0;
                remote_seen <= 1'b0; cur_open <= 1'b0;
            end else if (state == S_OFF) begin
                if (link_up) begin
                    state <= S_LOCAL; local_due <= 1'b1;
                end else if (off_cnt == OFFLINE_HOLD - 1) begin
                    state <= S_LOCAL; local_due <= 1'b1;
                end else
                    off_cnt <= off_cnt + 1'b1;
            end else if (peer_new && state == S_REMOTE) begin
                state <= S_LOCAL; local_due <= 1'b1; remote_seen <= 1'b0; cur_open <= 1'b0;
            end

            // ---- commands
            if (cmd_new && state != S_OFF) begin
                cur_cmd <= cmd_id;
                if (cmd_code == C_SOURCE) begin
                    if (par_ok) begin
                        st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_PEND;
                        cur_open  <= 1'b1;
                        state     <= S_REMOTE;
                        local_due <= 1'b0;
                        if (cmd_mode == 2'd0)
                            issue(2'd0, 2'd0, 11'd0, 11'd0, 1'b1, cmd_id, 2'd1, 1'b0, 2'd0);
                        else
                            issue(cmd_mode, cmd_model, cmd_fa, (cmd_mode == 2'd2) ? cmd_fb : 11'd0, 1'b0, cmd_id, 2'd1, 1'b0, 2'd0);
                    end else begin
                        st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADPAR; cur_open <= 1'b0;
                    end
                end else if (cmd_code == C_RELEASE) begin
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_PEND;
                    cur_open    <= 1'b1;
                    state       <= S_LOCAL;
                    remote_seen <= 1'b0;
                    local_due   <= 1'b0;
                    seq_start   <= 1'b1;
                    last_rq     <= rq_cnt + 8'd1;     // reserved for the first element (see S7 above)
                    last_cmd    <= cmd_id;
                    last_kind   <= 2'd2;
                    last_done   <= 1'b0;
                    last_stable <= 1'b0;
                end else begin
                    st_we <= 1'b1; st_id <= cmd_id; st_val <= ST_BADCODE; cur_open <= 1'b0;
                end
            end else if (off_due && !(link_d && !link_up)) begin
                off_due <= 1'b0;
                issue(2'd0, 2'd0, 11'd0, 11'd0, 1'b1, 8'd0, 2'd0, 1'b0, 2'd0);
            end else if (state == S_LOCAL && local_due && !link_fall) begin
                local_due <= 1'b0;
                seq_start <= 1'b1;
            end else if (seq_ack) begin
                // program element in LOCAL: hard request; during a RELEASE the newest local
                // request completes it (last_cmd / last_kind are kept)
                if (cur_open && last_kind == 2'd2)
                    issue(el_mode, el_model, el_fa, el_fb, 1'b1, last_cmd, 2'd2, el_clip, el_cn);
                else
                    issue(el_mode, el_model, el_fa, el_fb, 1'b1, 8'd0, 2'd0, el_clip, el_cn);
            end
        end
    end
endmodule
