///////////////////////////////////////////////////////////////////////////////
// SDRAM / TF 读图时钟，按 ip/video_pll.v（Anlogic IP Generator 生成）的格式手写：
// 同样的 REFCLK_DIV/FBCLK_DIV/CLKC0 反馈与环路参数（PFD 25 MHz, VCO 1000 MHz），
// 只增加 C1/C2 两路输出。相位 = (CPHASE+1)/DIV*360。
//	Input frequency:               50.000000MHz
//		Clock name	| Frequency 	| Phase shift
//		C0        	| 25.000000 MHZ	| 0.0000  DEG   (仅作反馈)
//		C1        	| 50.000000 MHZ	| 0.0000  DEG   mem_clk
//		C2        	| 50.000000 MHZ	| 144.0000 DEG  mem_clk_sft (SDRAM 时钟)
// C2 取 144° 而非 180°：TD 时序报告中写路径要求 SDRAM 时钟滞后 mem_clk ≥5.8 ns，
// 读数据回采要求 ≤9.3 ns；180°(10 ns) 读路径 -0.69 ns，126°(7 ns) 写 +0.09 ns、读 +2.31 ns；144°(8 ns) 取两侧均衡。
///////////////////////////////////////////////////////////////////////////////
`timescale 1 ns / 100 fs

module sys_pll (
  refclk,
  reset,
  extlock,
  clk0_out,
  clk1_out,
  clk2_out
);

  input refclk;
  input reset;
  output extlock;
  output clk0_out;
  output clk1_out;
  output clk2_out;

  wire clk0_buf;

  EG_LOGIC_BUFG bufg_feedback (
    .i(clk0_buf),
    .o(clk0_out)
  );

  EG_PHY_PLL #(
    .DPHASE_SOURCE("DISABLE"),
    .DYNCFG("DISABLE"),
    .FIN("50.000000"),
    .FEEDBK_MODE("NORMAL"),
    .FEEDBK_PATH("CLKC0_EXT"),
    .STDBY_ENABLE("DISABLE"),
    .PLLRST_ENA("ENABLE"),
    .SYNC_ENABLE("DISABLE"),
    .GMC_GAIN(2),
    .ICP_CURRENT(9),
    .KVCO(2),
    .LPF_CAPACITOR(1),
    .LPF_RESISTOR(8),
    .REFCLK_DIV(2),
    .FBCLK_DIV(1),
    .CLKC0_ENABLE("ENABLE"),
    .CLKC0_DIV(40),
    .CLKC0_CPHASE(39),
    .CLKC0_FPHASE(0),
    .CLKC1_ENABLE("ENABLE"),
    .CLKC1_DIV(20),
    .CLKC1_CPHASE(19),
    .CLKC1_FPHASE(0),
    .CLKC2_ENABLE("ENABLE"),
    .CLKC2_DIV(20),
    .CLKC2_CPHASE(7),
    .CLKC2_FPHASE(0)
  ) pll_inst (
    .refclk(refclk),
    .reset(reset),
    .stdby(1'b0),
    .extlock(extlock),
    .load_reg(1'b0),
    .psclk(1'b0),
    .psdown(1'b0),
    .psstep(1'b0),
    .psclksel(3'b000),
    .psdone(open),
    .dclk(1'b0),
    .dcs(1'b0),
    .dwe(1'b0),
    .di(8'b00000000),
    .daddr(6'b000000),
    .do({open, open, open, open, open, open, open, open}),
    .fbclk(clk0_out),
    .clkc({open, open, clk2_out, clk1_out, clk0_buf})
  );

endmodule
