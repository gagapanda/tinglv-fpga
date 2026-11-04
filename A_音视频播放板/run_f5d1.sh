#!/bin/bash
cd "$(dirname "$0")"
P=/e/Competition/嵌入式安陆/比赛作品/任务11-S8/sim/s8_pids.txt
while tasklist | grep -qi "^run.exe"; do sleep 30; done
echo "$(date '+%F %T') e21 TD f5d1 r1 start (final A candidate e24b: 工程A_f4d1 + board 3 without the pure-tone item + PLINE 2, same flow, clean dir 工程A_f5d1; log build_f5d1.log)" >> $P
/d/software/Anlogic/TD_6.2.1_Engineer_6.2.168.116/bin/run.exe scripts/build_f5d1.tcl > build_f5d1.log 2>&1
echo "$(date '+%F %T') e21 TD f5d1 r1 finished: exit $?, $(grep 'Mapping with K' build_f5d1.log | tr -s ' ' | cut -c1-40 | tr '\n' ' '), $(grep 'slices percentage' build_f5d1.log | tail -1 | tr -s ' ')" >> $P
mkdir -p build_corner && cp build/exhibit_pr.db build_corner/r1b_pr.db
/d/software/Anlogic/TD_6.2.1_Engineer_6.2.168.116/bin/run.exe scripts/corner.tcl > corner.log 2>&1
r=""; for c in slow fast; do r="$r $c: $(awk '/C-Period/{f=1} f&&/clk[0-2] /{printf "%s %s/%s ", $1, $9, $11}' build_corner/$c.timing)"; done
python3 -B ../工具/e21_cb_netlist_check.py build/exhibit_pr_net.v > e21_netlist_check.log 2>&1
(cd rtl && sha256sum -c ../src_f5d1.sha256 > ../src_after_build.chk 2>&1; echo "src after build: $(grep -c ': OK$' ../src_after_build.chk) OK, $(grep -vc ': OK$' ../src_after_build.chk) other")
echo "$(date '+%F %T') e21 f5d1 r1 corners (SWNS/HWNS per clock):$r; netlist $(grep RESULT e21_netlist_check.log); bit $(sha256sum build/exhibit.bit | cut -c1-16); $(cd rtl && sha256sum -c ../src_f5d1.sha256 2>/dev/null | grep -c ': OK$') sources unchanged" >> $P
