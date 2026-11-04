# b8 候选（结案回顾 + O1 + 按键弹奏页）构建：build_b8.tcl + route 前 set_param route fix_hold off（O1 试构建 r2 的流程）。在工程B根目录执行：run.exe scripts/build_b8kp.tcl（输出在 build/）
import_device eagle_s20.db -package EG4S20BG256
open_project -single_run ./sonar_b7.al

file mkdir build
elaborate -top sonar_b7_top
read_adc ./constraints/sonar_b7.adc
optimize_rtl
report_area -file build/sonar_b7_rtl.area

read_sdc ./constraints/sonar_b.sdc
optimize_gate -packarea build/sonar_b7_gate.area
legalize_phy_inst
read_sdc ./constraints/sonar_b.sdc
export_db build/sonar_b7_gate.db

# 任务08-S2: congestion-oriented placement / routing (B at ~72 % slices)
# 任务08-S4: kept from S3 - adaptive_pin_density (lower_pin_density failed in the hold-fix route, see make_projects6.py)
set_param place pack_mode adaptive_pin_density
set_param route effort routability
place
update_timing -mode manhattan
report_timing_summary -file build/sonar_b7_place.timing

# O1 trial r2: the built-in hold fix of route failed (PHY-8023 in its incremental route, build_o1_FAIL-8023.out);
# as TD doc/scripts/DefaultFlow.tcl: route without it, then the standalone fix_hold below (as b7).
set_param route fix_hold off
route
# 任务11-S8: B is above 90 % slices, where route's built-in hold fix is skipped (b3: hold -44 ps, 6 FEP). The
# standalone fix_hold (as TD doc/scripts/DefaultFlow.tcl after route) is not limited by utilisation (probe fh2 on b3:
# 81 EP fixed by LUT bridge / pin / net delay, hold +22 ps, setup unchanged, eco open net 0).
update_timing -mode final
report_timing_summary -file build/sonar_b7_route.timing
fix_hold
report_area -io_info -file build/sonar_b7_phy.area
update_timing -mode final
report_timing_status -file build/sonar_b7_phy.ts
report_timing_summary -file build/sonar_b7_pr.timing
export_db build/sonar_b7_pr.db
write_verilog build/sonar_b7_pr_net.v

bitgen -bit build/sonar_b7.bit
close_project
