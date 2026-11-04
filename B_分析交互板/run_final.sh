#!/bin/bash
# 最终 B 构建（干净目录 工程B_final = b13 r2 源码 + kd_tunes.vh 已锁定文件头；scripts/build_b8kp.tcl，同 b13 r2）
cd "$(dirname "$0")"
P=/e/Competition/嵌入式安陆/比赛作品/任务11-S8/sim/s8_pids.txt
while tasklist | grep -qi "^run.exe"; do sleep 30; done
echo "$(date '+%F %T') final B TD r1 start (clean dir 任务11-S8-候选b13/工程B_final = b13 r2 sources + kd_tunes.vh locked header (工具/gen_b13_final_tunes.py, only line 2 differs); src_final.sha256 $(sha256sum src_final.sha256 | cut -c1-16); build_b8kp.tcl; log build_final.log)" >> $P
/d/software/Anlogic/TD_6.2.1_Engineer_6.2.168.116/bin/run.exe scripts/build_b8kp.tcl > build_final.log 2>&1
echo "$(date '+%F %T') final B TD r1 ended: exit $?" >> $P
sha256sum -c src_final.sha256 > src_after_build.chk 2>&1
python3 -B ../工具/b13_vn.py build/sonar_b7_pr_net.v > vn_final.log 2>&1
python3 -B ../工具/s8_netlist_check.py b build/sonar_b7_pr_net.v > s8nc_final.log 2>&1
echo "$(date '+%F %T') final B r1 checks: sources unchanged $(grep -c ': OK$' src_after_build.chk)/27; critical $(grep -ci critical build_final.log); b13_vn $(grep RESULT vn_final.log | tr '\n' ' '); s8_netlist_check $(grep -E 'RESULT|PASS|FAIL' s8nc_final.log | tr -s ' ' | tr '\n' ';' | cut -c1-200); bit $(sha256sum build/sonar_b7.bit | cut -c1-16)" >> $P
