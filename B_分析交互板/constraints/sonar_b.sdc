create_clock -name clk -period 20 -waveform {0 10} [get_ports {clk}]
# 任务11-S8 S8-M I2S (实施契约-修订2 §3): mic_sck / mic_ws are registers of clk (SCK high 8 clocks, low 8 / 9);
# mic_sd is sampled by the IOB register sd_q on the clk edge that raises SCK, >= 160 ns (8 clocks) after the SCK
# falling edge on which the microphone drives it (data sheet: valid <= 75 ns after the falling edge), i.e. about
# 85 ns of margin less the board delays. The capture is therefore not a single-cycle path of clk: false paths.
set_false_path -from [get_ports {mic_sd}]
set_false_path -to [get_ports {mic_sck mic_ws}]
# 任务11-S8 按键模块：静态扫描（每相 1.31 ms，相末采样），伪路径
set_false_path -from [get_ports {kp[*]}]
set_false_path -to [get_ports {kp[*]}]
