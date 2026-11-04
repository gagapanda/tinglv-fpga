`timescale 1ns/1ps

// e21 P2d (2026-11-01, Claude): the frame reader shows picture slot 5 only while slot 5 is intact.
//   intact (mem_clk level, from media_ingest_pipeline): the last slot-5 load completed without an error and no load
//   has started since (s5_ok && !s5_busy). It falls on the clock a load is taken, long before its first pixel is
//   written (the file's first sectors and header come first), and is synchronised here by two flip-flops.
//   show_s5 = play_s5 && intact && !demoted. When slot 5 is the committed picture but no longer intact (a load that
//   started under the curtain while the transition then never committed, e.g. the T_COVER forced reveal), the reader
//   is switched to the committed row-table picture (playback_control's active_index: songs PIC2, report PIC4,
//   always complete after boot) from the next frame, and stays there until the next commit: a load finishing later
//   never makes the picture jump outside a transition. The load gate (exhibit_top v_allow) keeps loads from starting
//   while slot 5 is on screen; this guard is the second line for the fault paths.
module e21_s5_guard (
    input  wire clk,                // video_clk
    input  wire rst,
    input  wire m_intact,           // mem_clk level
    input  wire play_s5,            // playback_control active_s5
    input  wire commit,             // playback_control commit_pulse
    output wire v_intact,
    output wire show_s5,
    output reg  demoted
);
    reg [1:0] s;
    always @(posedge clk or posedge rst)
        if (rst) s <= 2'b00;
        else s <= {s[0], m_intact};
    assign v_intact = s[1];

    always @(posedge clk or posedge rst)
        if (rst) demoted <= 1'b0;
        else if (commit) demoted <= 1'b0;                    // the next clock sees the new play_s5
        else if (play_s5 && !v_intact) demoted <= 1'b1;

    assign show_s5 = play_s5 && v_intact && !demoted;
endmodule
