#!/bin/bash
# Usage (from this directory): ./run_vi.sh [compile]
#   e21 + b13 合并 V-I (bench from ../../工具/make_vi_e21b13.py; A = e21 工程A/rtl, B = b13 工程B/rtl)
#   was: e20 + b12 合并 V-I (bench from ../../工具/make_vi_e20b12.py): A = e20 工程A/rtl, B = b12 工程B/rtl (+ sonar_kp_scan.v, ui_row_table_l3.v)
#   任务11-S8 V-I: S8 A RTL (S8_R = 1) + B top -> game_top10.log (bench from ../工具/make_tb_game_top10.py); MKN=n: bench scan frames (default 3, as the S4 V-I PASS run; the build uses 12)
set -e
cd "$(dirname "$0")"
IV=D:/software/iverilog/bin
R=../../工程A/rtl
RB="E:/Competition/嵌入式安陆/比赛作品/任务11-S8-候选b13/工程B/rtl"
"$IV/iverilog" -g2005 -Wall -Wno-timescale -I $RB -I $R/osd -I $R/s6 -I $R/s7 -I . -DMKN=${MKN:-3} -o tb_game_top10.vvp -s tb_game_top7 \
  tb_game_top10.v $R/s7/s7_program.v $R/s7/s7_pline_rom.v $R/audio/*.v $R/s6/s6_base.v $R/s6/s6_post.v $R/s6/s6_volume.v $R/s6/s6_roms.v $R/video/playback_control.v $R/video/scene_ctl6.v $R/video/e21_s5_guard.v $R/video/e21_s5_cdc.v $R/link/link_crc16.v \
  $R/link/link_ram256x16.v $R/link/link5_master_a.v $RB/link5_slave_b.v \
  $R/osd/sonar_display6.v $R/osd/ui_row_table.v $R/osd/osd_font_rom.v $R/osd/osd_cjk24_rom.v $R/osd/osd_asc24_rom.v $R/osd/osd_ban32_rom.v $R/osd/e21_chap_rom.v \
  $RB/sonar_b7_top.v $RB/b_seg7_scan.v $RB/sonar_analyzer4.v $RB/sonar_fft512.v $RB/sonar_dbcode.v \
  $RB/sonar_util.v $RB/sonar_roms.v $RB/sonar_payload5.v $RB/sonar_ui7.v $RB/sonar_game8.v $RB/sonar_keys5.v $RB/sonar_kp_scan.v $RB/ui_row_table_l3.v \
  $RB/sonar_text7.v $RB/mic_i2s_rx.v $RB/mic_front.v $RB/mic_src_sel.v $RB/mic_pitch_core.v $RB/mic_judge.v \
  $RB/mic_bcd5.v > game_top10_compile.log 2>&1 || { cat game_top10_compile.log; exit 1; }
[ "$1" = "compile" ] && { grep -v "sensitive to all" game_top10_compile.log || true; exit 0; }
LOG=${LOG:-vi}
date > ${LOG}_start.txt
"$IV/vvp" -n tb_game_top10.vvp > $LOG.log 2>&1 || true
date > ${LOG}_done.txt
grep -v "^\[PROGRESS\]\|  PASS  " $LOG.log | tail -40
