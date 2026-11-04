#!/bin/bash
# Usage (from this directory): ./run_prog21.sh [compile]   (任务11-S8-候选e21/工具/make_tb_prog24.py) -> prog21.log
set -e
cd "$(dirname "$0")"
IV=/d/software/iverilog/bin
A=../../工程A/rtl
"$IV/iverilog" -g2005 -Wall -Wno-timescale -I $A/s7 -I . $DEF -o tb_prog24.vvp -s tb_prog24 tb_prog24.v \
  $A/video/playback_control.v $A/audio/sonar_source_ctl.v $A/s7/s7_program.v $A/audio/hdmi_audio_synth.v $A/audio/clip_play.v \
  $A/audio/clip_fetch.v $A/audio/hdmi_acr_gen.v $A/audio/audio_rate_gen.v $A/audio/sonar_synth.v $A/audio/sonar_synth_roms.v \
  > prog24_compile.log 2>&1 || { cat prog24_compile.log; exit 1; }
[ "$1" = "compile" ] && { grep -v "sensitive to all\|constant selects" prog24_compile.log || true; exit 0; }
LOG=${LOG:-prog24}
"$IV/vvp" -n tb_prog24.vvp > $LOG.log 2>&1 || true
grep -v "  PASS  \|info REQ" $LOG.log | tail -40
