# e21 两工艺角分角报告（复用 工程A_f1 的布线库副本，不改网表、不出 bit）
# 在工程根目录执行：run.exe scripts/corner_r1b.tcl。默认报告已是 slow + fast 合并（Check Corner: Both），这里分角各出一份。
import_device eagle_s20.db -package EG4S20BG256
open_project -single_run ./exhibit.al
import_db build_corner/r1b_pr.db
update_timing -mode final
report_timing_summary -file build_corner/both.timing
report_timing_status -file build_corner/both.ts
update_timing -mode final -check_corner slow
report_timing_summary -file build_corner/slow.timing
report_timing_status -file build_corner/slow.ts
update_timing -mode final -check_corner fast
report_timing_summary -file build_corner/fast.timing
report_timing_status -file build_corner/fast.ts
close_project
