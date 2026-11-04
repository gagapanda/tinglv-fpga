#!/bin/bash
# Usage (from this directory): DDIM=2 LOG=e21d2 ./run_e21.sh [compile]   (DDIM = DATA_DIM 0 / 1 / 2)
#   任务11-S8 e21 tb_e21 (../../工具/make_tb_e21.py): tb_e20 + e21 display model; DUT = ../../工程A/rtl/osd (e21)
set -e
cd "$(dirname "$0")"
IV=/d/software/iverilog/bin
A=../../工程A/rtl/osd
S3=../../../任务08-S3/工程A/rtl/osd
DDIM=${DDIM:-2}
LOG=${LOG:-e21d$DDIM}
mkdir -p ref
sed 's/^module sonar_display5 #(/module sonar_display5_ref #(/; s/^    sonar_cjk16_rom u_cjk /    sonar_cjk16_rom_s3 u_cjk /' $S3/sonar_display5.v > ref/sonar_display5_ref.v
sed 's/^module sonar_cjk16_rom (/module sonar_cjk16_rom_s3 (/' $S3/sonar_cjk16_rom.v > ref/sonar_cjk16_rom_s3.v
grep -q "^module sonar_display5_ref #(" ref/sonar_display5_ref.v && grep -q "sonar_cjk16_rom_s3 u_cjk" ref/sonar_display5_ref.v
cp $S3/a_status_codes.vh ref/a_status_codes_s3.vh
sed -i 's/`include "a_status_codes.vh"/`include "a_status_codes_s3.vh"/' ref/sonar_display5_ref.v
"$IV/iverilog" -g2012 -Wall -Wno-timescale -Wno-portbind -DDDIM=$DDIM -I . -I ref -I $A -o e21d$DDIM.vvp -s tb_e21 tb_e21.v \
  $A/sonar_display6.v $A/osd_font_rom.v $A/osd_cjk24_rom.v $A/osd_asc24_rom.v $A/osd_ban32_rom.v $A/ui_row_table.v $A/e21_chap_rom.v \
  ../../工程A/rtl/s7/s7_pline_rom.v ref/sonar_display5_ref.v ref/sonar_cjk16_rom_s3.v \
  > ${LOG}_compile.log 2>&1 || { cat ${LOG}_compile.log; exit 1; }
[ "$1" = "compile" ] && exit 0
date > ${LOG}_start.txt
"$IV/vvp" -n e21d$DDIM.vvp > $LOG.log 2>&1 || true
date > ${LOG}_done.txt
grep -v "^\[PROGRESS\]" $LOG.log | tail -20
