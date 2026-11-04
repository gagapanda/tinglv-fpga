# e24b f5d1（11-02，Claude）：= 工程A_f4d1（e24，DATA_DIM 1）+ 展板 3 去掉纯音基准（工具/edit_e24b_prog.py，s7_program.v）+ 节目行 2 改“录音未载入 静音”（gen_e21_cb.py，osd_cjk24_rom / s7_pline_rom），最终 A 候选，同一流程，干净目录。
# e24 f4d1（11-02，Claude）：= 工程A_f4，只把顶层 DATA_DIM 改为 1（用户实屏选 50 %），最终 A 候选。
# e24（11-02，Claude）：= 工程A_f3（e23）+ 展板 3 乐器卡同步选框（工具/edit_e24_disp.py）+ 节目行 3..6 新文字（gen_e21_cb.py PLINE，osd_cjk24_rom / s7_pline_rom 重生成），同一流程，干净目录 工程A_f4。
# e23（11-02，Claude）：= 工程A_f2（e22 换图修正）+ 音量两表（工具/edit_e22_vol.py），同一流程。
# e21 最终 A 候选 f1（工程A_f1 = 工程A（含 e21 F1）+ SD_SPI_CLK_DIV 1，干净目录）：= 工程A/scripts/build_area_off.tcl。
# 在工程根目录执行：run.exe scripts/build_area_fh.tcl（输出在 build/）；= build_area_lp.tcl + 独立 fix_hold（d18 r2）
import_device eagle_s20.db -package EG4S20BG256
open_project -single_run ./exhibit.al

file mkdir build
# 任务11-S8 试构建 d4：面积优先映射（TD 官方策略 AreaOptimizeHigh 的参数）
set_param gate add_map_lut_struct off   ;# e21 11-01（用户同意）：high 时第二轮映射会翻到 K=6；off 两轮都 K=5（crc25s / div1s）。回退 = build_area_fh.tcl（high）
set_param gate map_mode area_prior
set_param rtl resource_sharing auto
elaborate -top exhibit_top
read_adc ./constraints/exhibit.adc
optimize_rtl
report_area -file build/exhibit_rtl.area

read_sdc ./constraints/exhibit.sdc
optimize_gate -packarea build/exhibit_gate.area
legalize_phy_inst
read_sdc ./constraints/exhibit.sdc
export_db build/exhibit_gate.db

# 任务08-S4: routability (the default route failed in the hold-fix incremental route: PHY-8023 on a
# u_display reset duplicate, logs/s4-tdbuild-r0-routefail; attempt 构建尝试/A-rout)
# 任务11-S8 d15 (= variant v1, PASS): lower_pin_density + routability
set_param place pack_mode lower_pin_density
set_param route effort routability
place
update_timing -mode manhattan
report_timing_summary -file build/exhibit_place.timing

# 任务11-S8 d18 r2: r1 (build_area_lp) failed in route's built-in hold-fix incremental route (PHY-8023 at u_display
# reset duplicates, logs/build_d18_r1_FAIL-8023). As B O1 r2 / b8..b10 and TD doc/scripts/DefaultFlow.tcl: route without
# the built-in hold fix, then the standalone fix_hold.
set_param route fix_hold off
route
update_timing -mode final
report_timing_summary -file build/exhibit_route.timing
fix_hold
report_area -io_info -file build/exhibit_phy.area
update_timing -mode final
report_timing_status -file build/exhibit_phy.ts
report_timing_summary -file build/exhibit_pr.timing
report_timing_exception -file build/exhibit_exception.timing
report_clock_utilization -file build/exhibit_clock_utilization.txt
export_db build/exhibit_pr.db
write_verilog build/exhibit_pr_net.v

bitgen -bit build/exhibit.bit
close_project
