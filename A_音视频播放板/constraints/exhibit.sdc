create_clock -name clk -period 20 -waveform {0 10} [get_ports {clk}]
derive_clocks
rename_clock -name {video_clk}   [get_clocks {u_video_pll/pll_inst.clkc[0]}]
rename_clock -name {hdmi_5x_clk} [get_clocks {u_video_pll/pll_inst.clkc[1]}]
rename_clock -name {mem_fb_clk}  [get_clocks {u_sys_pll/pll_inst.clkc[0]}]
rename_clock -name {mem_clk}     [get_clocks {u_sys_pll/pll_inst.clkc[1]}]
rename_clock -name {mem_clk_sft} [get_clocks {u_sys_pll/pll_inst.clkc[2]}]
# 像素域与存储域之间只经过异步 FIFO（格雷码指针）和两级同步的慢变状态位
set_clock_groups -asynchronous -group [get_clocks {video_clk hdmi_5x_clk}] -group [get_clocks {mem_clk mem_clk_sft mem_fb_clk}]
