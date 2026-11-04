// 任务11-S8（实施契约-修订2 §4 / 修订1 §8）：S8-Z 读图端三种尺寸（bmp24_decoder，开关 S8_Z）；S8-R 录音片段（开关 S8_R）：
// 开机在四张图之后读 CLIP1..4.WAV 进 SDRAM（clip_ingest，严格 44 字节头），展板 3 的节目项 1..4 播放它们（s7_program /
// sonar_synth / clip_play），SDRAM 读口由 clip_fetch 与读帧端按突发互斥共享；字节 22 = 来源（0x80 | n），字节 23 bit1。
// 任务10-S7（工具/edit_top_s7.py；实施契约-修订2 §1 / §5）：本地声音改为展板节目（s7_program，在 sonar_source_ctl
// 内部：五声 / 拍频双音 / 四声型 / 五种音阶，每块展板轮换节目项），轮播间隔第 4 调节项 2/3/5/8/12 s（默认 5 s）且
// 等当前元素 <= 0.5 s 内结束；媒体页节目行（sonar_display6，s7_pline_rom）与卷帘遮罩样式；A->B 字节 22 = 来源身份
// （S7 恒为合成器 00）、字节 23 = A 能力 01（S7 字集）。S6 B 不读字节 22 / 23，可配对（降级见 README）。
// 任务09-S6（S6-A，任务09-S6/工具/edit_top_s6.py 由 S4 改出；下一阶段方案-20261027 修订 2 §3）：SW4（C5）上 = 调节模式，
// KEY2 切换调节项（音量 / 屏幕亮度 / 底图亮度），KEY3 降一档、KEY4 升一档；此时 KEY2 不换图、KEY3 / KEY4 不进
// LED 与数码管诊断（s6_adjust）。音量 s6_volume 在分析抽头之后、HDMI 核之前：链路仍发送合成器的节目 PCM，
// 0 dB（默认）时 HDMI 样本与 S4 逐位相同。底图亮度 s6_base 只调图片帧（视频源与显示叠加之间），屏幕亮度与开机卡、
// 调节回显在 s6_post（显示叠加之后）。默认参数下视频与音频输出流与 S4 相同；链路字节、协议 V5 不变，可配 S4 B。
// S4 及更早说明：
// HX4S20C (EG4S20BG256) 640x480@60 HDMI：TF(FAT32) PIC1..PIC4.BMP -> SDRAM 四 bank 帧缓存 -> HDMI，保留彩条回退
// 四张全部加载完成后才启用读帧与图片显示。KEY2 下一张；SW1 上=自动轮播/下=手动；SW2 上=强制彩条/下=图片。
// 按住 KEY3/KEY4 在 LED 上显示错误码高/低 4 位，同时按住显示内部异常位。
// HDMI 48 kHz 音频：SW3 上=有声；仅在显示图片帧时发声，PIC1..4 = 500/750/1000/1500 Hz，其余为零样本。
// 任务08-S1：板间链路升级为协议 V4（任务08-S1/文档/双板链路协议V4.md）：SCENE 换图（scene_ctl4，S1 只做 style 0），
// SOURCE mode 0 静音，B 的 UI 页（载荷 05/06）按页代次整页提交（sonar_display4），A 字节 152 bit6/bit7、165–167。
// 任务08-S3：显示换为 sonar_display5（中文 UI：Unifont 中文/ASCII 字库、A 状态中文、横幅遮数据层、布局 L2 能量带、
// 音色卷宗候选档案卡框）；只能与 S3 B 配对（布局 L2）。其余与 S1 相同。
// 任务08-S4：链路协议 V5（版本字节 05，任务08-S4/文档/S4接口增量.md）；场景控制 scene_ctl5（扫描转场 style 1、
// 远程 NEXT 与媒体页本地换图由它统一裁决并按本次请求回报、看门狗）；显示 sonar_display6（256 字两库、
// 媒体页、A 本地媒体行、扫描遮罩、分层频谱、证据能量带、参考首冻高亮、动态频率标尺）；遮罩期间音频门控关闭
// （I4，经合成器缓坡）；媒体页时 KEY2 / 自动轮播改由场景控制做扫描换图，轮播开关取页标志 AUTO。只能与 S4 B 配对。
// 板间链路（协议 V3，A 为 SPI 主机，任务07开发/文档/双板链路协议V3.md）：送入 HDMI 核的实际 16 位 PCM
// 每 64 样本一帧发往板 B，帧内带声源代次与全部 64 个样本的原因 OR；板 B 的 NEXT 与 KEY2 走同一路径。
// 任务07：共享分时音源 sonar_synth 由 sonar_source_ctl 调度（本地图号音 / B 的 SOURCE / RELEASE_LOCAL /
// 断链淡出与 3 s 后本地演示），执行/稳定回执随 A 帧回报。B 回传的实时频谱（含调节中 ADJUST）、参考、
// 能量与状态文字由 sonar_display 在视频流上绘制。
// ENABLE_DIAG_UART = 0（交付配置）时不实例化只读诊断 UART，uart_tx 固定空闲高电平；数码管/LED 诊断不变。
module exhibit_top #(
    // 1: 使用 HDMI 核内部测试图，用于上板时隔离 color_bar/AXIS 路径
    parameter USE_CORE_TPG = 0,
    // 读扇区 SPI：50 MHz / (2*2) = 12.5 MHz（d18：A-SDT 实板矩阵选定 DIV2；d17 为 16 = 1.5625 MHz）；初始化固定 390 kHz
    parameter integer SD_SPI_CLK_DIV = 1,   // 工程A_f1：e21 F1 + 25 MHz（交付配置；只在本副本）
    parameter integer SD_STARTUP_DELAY_CYCLES = 5000000,
    // 按键与拨码开关消抖（video_clk 25 MHz）：500000 = 20 ms
    parameter integer KEY_DEBOUNCE_CYCLES = 500000,
    // 自动轮播周期，video_clk 25 MHz 计数：125000000 = 5 s（自实际换图提交起计）
    parameter integer AUTO_PERIOD_CYCLES = 125000000,
    // 诊断：1 = 读取器照常发 SDRAM 读请求，但把返回数据替换为八色图案（与彩条同序）
    parameter integer READER_DIAG_RETURN_PATTERN = 0,
    // 诊断：1 = 读取器不访问 SDRAM，直接向异步 FIFO 写八色图案；图片模式不再等待 image_complete。
    //       此时 LED4 常亮 = 视频链路异常，慢闪 = 仅读卡/解析失败（本实验可忽略）
    parameter integer READER_DIAG_SYNTH_STREAM = 0,
    // 读扇区数据 CRC16 校验
    parameter integer SD_CHECK_DATA_CRC = 1,
    // 诊断 UART 每位时钟数：50 MHz / 434 = 115200 8N1
    parameter integer DIAG_UART_CLKS_PER_BIT = 434,
    // 诊断数码管每位扫描时钟数（mem_clk 50 MHz，8 位整屏约 1.3 ms）
    parameter integer DIAG_SEG_SCAN_STEP_CYCLES = 8192,
    // 板间 SPI：SCLK = 25 MHz / (2*8) = 1.5625 MHz；块序号初值（仿真用于测试回绕）
    parameter integer LINK_CLK_DIV = 8,
    parameter [15:0]  LINK_SEQ_INIT = 16'h0000,
    // 1 = 实例化只读诊断 UART（板载 USB-UART 未能工作，交付配置为 0）
    parameter integer ENABLE_DIAG_UART = 0,
    // 断链后保持静音的时间，再进入本地四图音视频演示：75000000 = 3 s
    parameter integer OFFLINE_HOLD_CYCLES = 75000000,
    // 任务11-S8 编译开关（每项可单独关掉，关掉时该项行为与 S7 相同）：
    // S8_Z = 1：读图端接受 320x240（2 倍双线性放大）与 1280x960（2x2 均值缩小），SDRAM 中仍为 640x480
    parameter integer S8_Z = 1,
    // e21 N320（用户 11-01）：交付不含 320 源图；1 = 恢复 2 倍双线性放大路径（R1d 行为）
    parameter integer S8_Z_HALF = 0,
    // S8_R = 1：录音片段（CLIP1..4.WAV，24 kHz 单声道 16 位，每段 <= 6 s），展板 3 播放
    parameter integer S8_R = 1,
    // S8_R：加载结束时有格式错误的片段，开机卡保持的拍数（video_clk 25 MHz，4 s）
    parameter integer CLIP_ERR_HOLD = 100000000,
    // e21 S5_TDIAG = 1：第 5 图位装载计时诊断版（数码管显示装载毫秒，KEY4 发 LOAD，KEY3 翻页）；0 = 交付配置
    // e21 CRCN: S5_TDIAG_TIMERS = 0: the diagnostic without the ms timers (CRC-only)
    parameter integer S5_TDIAG_TIMERS = 1,
    parameter integer S5_TDIAG = 0
)(
    input  wire       clk,          // 50 MHz, R7
    input  wire       rst_n,        // KEY1, 按下为低
    input  wire       key2_n,
    input  wire       key3_n,
    input  wire       key4_n,
    input  wire       sw1,          // C8，拨上=1=自动轮播，拨下=0=手动
    input  wire       sw2,          // C7，拨上=1=强制彩条，拨下=0=图片
    input  wire       sw3,          // C6，拨上=1=HDMI 声音开，拨下=0=静音（仍发送零样本与 ACR）
    input  wire       sw4,          // S6：C5，拨上=1=调节模式（音量 / 屏幕亮度 / 底图亮度）
    output reg  [3:0] led,          // led[0]=LED1 ... led[3]=LED4，1 亮

    output wire       sd_cs_n,
    output wire       sd_sclk,
    output wire       sd_mosi,
    input  wire       sd_miso,

    output wire HDMI_CLK_P,
    output wire HDMI_D0_P,
    output wire HDMI_D1_P,
    output wire HDMI_D2_P,

    output wire HDMI_DDC_SCL,
    inout  wire HDMI_DDC_SDA,

    output wire uart_tx,        // D12，板载 USB-UART，只读诊断输出 115200 8N1

    // 8 位共阳数码管（SW6 拨上），段/位均低有效；dig_n[7] = SEL0 = 左起第 1 位
    output wire [7:0] seg_n,    // {dp,g,f,e,d,c,b,a}
    output wire [7:0] dig_n,

    // 板间链路，J2 扩展口（手册表与原理图 RN29/RN30 47R 核对）
    output wire       link_sclk,    // J2-1  P4
    output wire       link_mosi,    // J2-3  N3
    input  wire       link_miso,    // J2-5  M3（上拉：未接板 B 时读全 1，校验失败）
    output wire       link_cs_n     // J2-7  L3
);

// ---------------------------------------------------------------- clocks
wire video_clk;     // 25 MHz
wire hdmi_5x_clk;   // 125 MHz, DDR 输出 -> 1.25 Gbps/lane
wire video_pll_lock;

video_pll u_video_pll(
    .refclk   (clk),
    .reset    (1'b0),
    .extlock  (video_pll_lock),
    .clk0_out (video_clk),
    .clk1_out (hdmi_5x_clk)
);

wire mem_clk;       // 50 MHz, SDRAM 控制器 / TF / FAT32 / BMP 写入
wire mem_clk_sft;   // 50 MHz 144°，SDRAM 时钟
wire sys_pll_lock;

sys_pll u_sys_pll(
    .refclk   (clk),
    .reset    (1'b0),
    .extlock  (sys_pll_lock),
    .clk0_out (),
    .clk1_out (mem_clk),
    .clk2_out (mem_clk_sft)
);

// ---------------------------------------------------------------- resets
// 异步置位、各自时钟域同步释放
wire      video_arst_n = rst_n & video_pll_lock;
reg [3:0] rst_sync;
always @(posedge video_clk or negedge video_arst_n) begin
    if (!video_arst_n)
        rst_sync <= 4'hF;
    else
        rst_sync <= {rst_sync[2:0], 1'b0};
end
wire video_rst   = rst_sync[3];
wire video_rst_n = ~video_rst;

wire      mem_arst_n = rst_n & sys_pll_lock;
reg [3:0] mem_rst_sync;
always @(posedge mem_clk or negedge mem_arst_n) begin
    if (!mem_arst_n)
        mem_rst_sync <= 4'h0;
    else
        mem_rst_sync <= {mem_rst_sync[2:0], 1'b1};
end
wire mem_rst_n = mem_rst_sync[3];

// ---------------------------------------------------------------- SDRAM
wire        sdr_init_done;
wire        sdr_init_ref_vld;
wire        sdr_busy;
wire        app_ref_req;
wire        app_wr_en;
wire [20:0] app_wr_addr;
wire [3:0]  app_wr_mask;
wire [31:0] app_wr_data;
wire        app_rd_en;
wire [20:0] app_rd_addr;
wire        sdr_rd_valid;
wire [31:0] sdr_rd_data;

sdram u_sdram(
    .Clk              (mem_clk),
    .Clk_sft          (mem_clk_sft),
    .Rst              (~mem_rst_n),
    .Sdr_init_done    (sdr_init_done),
    .Sdr_init_ref_vld (sdr_init_ref_vld),
    .Sdr_busy         (sdr_busy),
    .App_ref_req      (app_ref_req),
    .App_wr_en        (app_wr_en),
    .App_wr_addr      (app_wr_addr),
    .App_wr_dm        (app_wr_mask),
    .App_wr_din       (app_wr_data),
    .App_rd_en        (app_rd_en),
    .App_rd_addr      (app_rd_addr),
    .Sdr_rd_en        (sdr_rd_valid),
    .Sdr_rd_dout      (sdr_rd_data)
);

wire burst_grant;
wire write_burst_active;
wire read_burst_active;
wire read_inflight_empty;
wire ref_timeout_seen;
wire overlap_seen;
wire late_refresh_seen;

sdram_access_arbiter u_sdram_arbiter(
    .clk                 (mem_clk),
    .rst_n               (mem_rst_n),
    .init_done           (sdr_init_done),
    .init_ref_vld        (sdr_init_ref_vld),
    .write_burst_active  (write_burst_active),
    .read_burst_active   (read_burst_active),
    .read_inflight_empty (read_inflight_empty),
    .app_wr_en           (app_wr_en),
    .app_rd_en           (app_rd_en),
    .grant               (burst_grant),
    .app_ref_req         (app_ref_req),
    .ref_timeout_seen    (ref_timeout_seen),
    .overlap_seen        (overlap_seen),
    .late_refresh_seen   (late_refresh_seen)
);

// ---------------------------------------------------------------- TF -> FAT32 -> BMP -> SDRAM
reg ingest_started;
reg ingest_start;
always @(posedge mem_clk or negedge mem_rst_n) begin
    if (!mem_rst_n) begin
        ingest_started <= 1'b0;
        ingest_start <= 1'b0;
    end else begin
        ingest_start <= !ingest_started;
        ingest_started <= 1'b1;
    end
end

wire       ingest_busy;
wire       ingest_done;
wire [2:0] ingest_error_stage;
wire [7:0] ingest_error_code;
wire [7:0] ingest_error_detail;
wire       card_ready;
wire [3:0] resource_valid;
wire [3:0] image_complete;
wire [3:0] img_2x_mem, img_half_mem;    // d18: per-picture source size (mem_clk, latched as each picture completes)
wire [2:0] zi_hdr_mem;                  // d18: header of the file being read
wire [1:0] zi_cur_mem;
wire [3:0]  clip_ok_mem;        // S8-R：开机读入的录音片段（mem_clk 域，加载完成后不变）
wire [71:0] clip_samples_mem;
wire [31:0] clip_err_mem;
wire        clip_phase_mem;
wire [1:0]  clip_cur_mem;
// e21：第 5 图位（mem_clk 侧）。下面几根在后面才驱动，这里先声明（写口门控、读帧图号要用）
reg         all_loaded_mem;
wire        v_rd_en, c_rd_en, c_req, c_owner, v_burst, v_inflight_empty;
wire        play_s5;
wire        show_s5, s5_intact_v, s5_demoted;   // e21 P2d：读帧端实际读第 5 图位（e21_s5_guard）
wire        s5_req_m, s5_allow_m, s5_done_m, s5_ok_m, s5_busy_m;
wire [1:0]  s5_rc_m, s5_c_m, s5_code_m;
wire [7:0]  s5_rg_m, s5_g_m, s5_err_m;
wire [2:0]  s5_found_m;
wire        mon_sec_done;                // e21 CRCC: sector monitor (only the timing diagnostic uses it)
wire [7:0]  mon_sec_err;
wire        dg_req_m;                    // e21 S5_TDIAG：诊断 LOAD（S5_TDIAG = 0 时恒 0）
wire [1:0]  dg_c_m;
wire [7:0]  dg_g_m;
wire        s5_rd_want;                  // 读帧端要突发（写口让它先）
wire        diag_valid;
wire [7:0]  diag_error;
wire [31:0] diag_lba;
wire [2:0]  diag_phase;
wire [7:0]  diag_r1;
wire        diag_ccs;
wire [9:0]   diag_rx_count;
wire [15:0]  diag_crc_calc;
wire [15:0]  diag_crc_recv;
wire         diag_crc_seen;
wire [127:0] diag_head;

media_storage_ingest_top #(
    .ALLOW_2X_SOURCE           (S8_Z),
    .ALLOW_HALF_SOURCE         (S8_Z_HALF),     // e21 N320
    .SPI_CLK_DIV               (SD_SPI_CLK_DIV),
    .INIT_STARTUP_DELAY_CYCLES (SD_STARTUP_DELAY_CYCLES),
    .LOAD_COUNT                (4),
    .LOAD_CLIPS                (S8_R),
    .CHECK_DATA_CRC            (SD_CHECK_DATA_CRC != 0)
) u_ingest(
    .clk                  (mem_clk),
    .rst_n                (mem_rst_n),
    .start                (ingest_start),
    .busy                 (ingest_busy),
    .done                 (ingest_done),
    .error_stage          (ingest_error_stage),
    .error_code           (ingest_error_code),
    .error_detail         (ingest_error_detail),
    .card_ready           (card_ready),
    .card_high_capacity   (),
    .resource_valid       (resource_valid),
    .image_complete       (image_complete),
    .image_scale_2x       (img_2x_mem),
    .image_scale_half     (img_half_mem),
    .zi_hdr               (zi_hdr_mem),
    .zi_cur               (zi_cur_mem),
    .clip_ok              (clip_ok_mem),
    .clip_samples         (clip_samples_mem),
    .clip_err             (clip_err_mem),
    .clip_phase           (clip_phase_mem),
    .clip_cur             (clip_cur_mem),
    .s5_req               (s5_req_m | dg_req_m),                 // e21 S5_TDIAG：诊断请求并联
    .s5_rq_c              (dg_req_m ? dg_c_m : s5_rc_m),
    .s5_rq_g              (dg_req_m ? dg_g_m : s5_rg_m),
    .s5_allow             (s5_allow_m),
    .s5_done              (s5_done_m),
    .s5_ok                (s5_ok_m),
    .s5_c                 (s5_c_m),
    .s5_g                 (s5_g_m),
    .s5_code              (s5_code_m),
    .s5_err               (s5_err_m),
    .s5_found             (s5_found_m),
    .s5_busy              (s5_busy_m),
    .controller_init_done (sdr_init_done),
    .controller_busy      (sdr_busy),
    .refresh_active       (sdr_init_ref_vld),
    .burst_grant          (burst_grant & !(all_loaded_mem & (s5_rd_want | v_burst | !v_inflight_empty | c_req | c_owner))),   // e21：读帧 / 录音读优先
    .write_burst_active   (write_burst_active),
    .app_wr_en            (app_wr_en),
    .app_wr_addr          (app_wr_addr),
    .app_wr_mask          (app_wr_mask),
    .app_wr_data          (app_wr_data),
    .mon_sector_done      (mon_sec_done),             // e21 CRCC
    .mon_sector_error     (mon_sec_err),
    .diag_valid           (diag_valid),
    .diag_error           (diag_error),
    .diag_lba             (diag_lba),
    .diag_phase           (diag_phase),
    .diag_r1              (diag_r1),
    .diag_ccs             (diag_ccs),
    .diag_rx_count        (diag_rx_count),
    .diag_crc_calc        (diag_crc_calc),
    .diag_crc_recv        (diag_crc_recv),
    .diag_crc_seen        (diag_crc_seen),
    .diag_head            (diag_head),
    .sd_cs_n              (sd_cs_n),
    .sd_sclk              (sd_sclk),
    .sd_mosi              (sd_mosi),
    .sd_miso              (sd_miso)
);

// 四张图全部写入且加载流程无错结束后置位（粘滞至复位）。done 与 error_stage 同拍更新。
// 此时写端已空闲（image_complete[3] 在最后一个突发写完后才置位），读端随后才开始突发，二者互斥。
always @(posedge mem_clk or negedge mem_rst_n) begin
    if (!mem_rst_n)
        all_loaded_mem <= 1'b0;
    else if (ingest_done && ingest_error_stage == 3'd0 && image_complete == 4'b1111)
        all_loaded_mem <= 1'b1;
end

// 只读诊断 UART：仅读取上面已锁存的字段，不反馈到读卡状态机。ENABLE_DIAG_UART = 0 时不生成，
// TX 保持空闲高电平（D12 约束不变）。
generate if (ENABLE_DIAG_UART != 0) begin : g_diag_uart
sd_diag_uart #(
    .CLKS_PER_BIT (DIAG_UART_CLKS_PER_BIT),
    .CLK_KHZ      (50000),
    .SPI_CLK_DIV  (SD_SPI_CLK_DIV),
    .CHECK_CRC    (SD_CHECK_DATA_CRC)
) u_diag_uart(
    .clk               (mem_clk),
    .rst_n             (mem_rst_n),
    .diag_valid        (diag_valid),
    .diag_error        (diag_error),
    .diag_phase        (diag_phase),
    .diag_lba          (diag_lba),
    .diag_r1           (diag_r1),
    .diag_ccs          (diag_ccs),
    .diag_rx_count     (diag_rx_count),
    .diag_crc_calc     (diag_crc_calc),
    .diag_crc_recv     (diag_crc_recv),
    .diag_crc_seen     (diag_crc_seen),
    .diag_head         (diag_head),
    .load_error_stage  (ingest_error_stage),
    .load_error_code   (ingest_error_code),
    .load_error_detail (ingest_error_detail),
    .image_ready       (all_loaded_mem),
    .tx                (uart_tx)
);
end else begin : g_no_diag_uart
assign uart_tx = 1'b1;
end endgenerate

// S6：调节模式的屏蔽电平（video_clk，s6_adjust）两级同步到 mem_clk；为 1 时数码管诊断的 KEY3 / KEY4 视为松开
wire s6_blk;
reg  s6_blk_m1, s6_blk_m2;
always @(posedge mem_clk or negedge mem_rst_n) begin
    if (!mem_rst_n) begin
        s6_blk_m1 <= 1'b0;
        s6_blk_m2 <= 1'b0;
    end else begin
        s6_blk_m1 <= s6_blk;
        s6_blk_m2 <= s6_blk_m1;
    end
end

// 只读诊断数码管：页0 CRC 计算|收到，页1 LBA，页2..5 扇区首 16 字节；KEY4 翻页，按住 KEY3 显示页号。
// 按键在 mem_clk 域独立同步消抖（与 video_clk 的 LED/KEY2 逻辑互不影响），20 ms。
generate if (S5_TDIAG != 0) begin : g_tdiag
// e21 S5_TDIAG：第 5 图位装载计时（mem_clk），代替 SD 诊断数码管
e21_s5_tdiag #(
    .SCAN_STEP_CYCLES (DIAG_SEG_SCAN_STEP_CYCLES),
    .DEBOUNCE_CYCLES  (2 * KEY_DEBOUNCE_CYCLES),
    .MS_CYCLES        (50000),                      // mem_clk 50 MHz
    .TIMERS           (S5_TDIAG_TIMERS)             // e21 CRCN
) u_tdiag(
    .clk       (mem_clk),
    .rst_n     (mem_rst_n),
    .key3_n    (key3_n | s6_blk_m2),
    .key4_n    (key4_n | s6_blk_m2),
    .boot_done (ingest_done),
    .s5_busy   (s5_busy_m),
    .s5_done   (s5_done_m),
    .s5_ok     (s5_ok_m),
    .s5_c      (s5_c_m),
    .s5_g      (s5_g_m),
    .s5_code   (s5_code_m),
    .s5_err    (s5_err_m),
    .s5_found  (s5_found_m),
    .sec_done  (mon_sec_done),                   // e21 CRCC
    .sec_err   (mon_sec_err),
    .dg_req    (dg_req_m),
    .dg_c      (dg_c_m),
    .dg_g      (dg_g_m),
    .seg_n     (seg_n),
    .dig_n     (dig_n)
);
end else begin : g_segdiag
assign dg_req_m = 1'b0;
assign dg_c_m = 2'd0;
assign dg_g_m = 8'd0;
sd_diag_seg7 #(
    .SCAN_STEP_CYCLES (DIAG_SEG_SCAN_STEP_CYCLES),
    .DEBOUNCE_CYCLES  (2 * KEY_DEBOUNCE_CYCLES)
) u_diag_seg7(
    .clk           (mem_clk),
    .rst_n         (mem_rst_n),
    .key3_n        (key3_n | s6_blk_m2),
    .key4_n        (key4_n | s6_blk_m2),
    .diag_valid    (diag_valid),
    .diag_crc_calc (diag_crc_calc),
    .diag_crc_recv (diag_crc_recv),
    .diag_lba      (diag_lba),
    .diag_head     (diag_head),
    .seg_n         (seg_n),
    .dig_n         (dig_n)
);
end endgenerate   // e21 S5_TDIAG

// ---------------------------------------------------------------- SDRAM -> video_clk
wire        img_frame_start;
wire [1:0]  play_index;         // video_clk 域，帧边界提交
wire        img_consume;
wire        img_valid;
wire [23:0] img_rgb;
wire        reader_underflow;
wire [7:0]  reader_error;

// 读端只在四张全部写完后启用；写端此后不再发起突发，二者互斥。
// active_index 由 playback_control 在 img_frame_start 当拍提交，读端下一拍采样。
// S8-R：录音读口 clip_fetch 与读帧端共享 SDRAM 读口，按突发互斥：clip_fetch 要读时（c_req）读帧端拿不到 grant，
// 它只在读帧端无突发、无在途字时开始；在途字归属由 c_owner 判定。刷新调度看两者的合并状态。
wire [20:0] v_rd_addr, c_rd_addr;   // e21：v_rd_en .. v_inflight_empty 已在前面声明
assign app_rd_en   = v_rd_en | c_rd_en;
assign app_rd_addr = c_rd_en ? c_rd_addr : v_rd_addr;
assign read_burst_active   = v_burst | c_owner;
assign read_inflight_empty = v_inflight_empty & !c_owner;
wire        clip_cmd_tog, clip_ack_tog, clip_mb_tog;
wire [1:0]  clip_cmd_clip, clip_cmd_sess, clip_mb_sess;
wire [15:0] clip_mb_data;
wire        clip_ovf_mem;
generate if (S8_R != 0) begin : g_clip_fetch
clip_fetch #(.ADDR_WIDTH(21)) u_clip_fetch(
    .clk                  (mem_clk),
    .rst_n                (mem_rst_n),
    .clip_samples         (clip_samples_mem),
    .cmd_tog              (clip_cmd_tog),
    .cmd_clip             (clip_cmd_clip),
    .cmd_sess             (clip_cmd_sess),
    .controller_init_done (sdr_init_done & all_loaded_mem),
    .burst_grant          (burst_grant),
    .other_busy           (v_burst | !v_inflight_empty | write_burst_active),   // e21：第 5 图位写突发
    .req                  (c_req),
    .owner                (c_owner),
    .app_rd_en            (c_rd_en),
    .app_rd_addr          (c_rd_addr),
    .sdram_rd_valid       (sdr_rd_valid),
    .sdram_rd_data        (sdr_rd_data),
    .mb_tog               (clip_mb_tog),
    .mb_sess              (clip_mb_sess),
    .mb_data              (clip_mb_data),
    .ack_tog              (clip_ack_tog),
    .overflow_seen        (clip_ovf_mem)
);
end else begin : g_no_clip_fetch
    assign c_req = 1'b0; assign c_owner = 1'b0; assign c_rd_en = 1'b0; assign c_rd_addr = 21'd0;
    assign clip_mb_tog = 1'b0; assign clip_mb_sess = 2'd0; assign clip_mb_data = 16'd0; assign clip_ovf_mem = 1'b0;
end endgenerate

media_frame_reader #(
    .ADDR_WIDTH          (21),
    .IMAGE_WORDS         (307200),
    .DIAG_RETURN_PATTERN (READER_DIAG_RETURN_PATTERN),
    .DIAG_SYNTH_STREAM   (READER_DIAG_SYNTH_STREAM)
) u_frame_reader(
    .mem_clk              (mem_clk),
    .mem_rst_n            (mem_rst_n),
    .controller_init_done (sdr_init_done & all_loaded_mem),
    .controller_busy      (sdr_busy),
    .refresh_active       (sdr_init_ref_vld),
    .burst_grant          (burst_grant & !c_req & !c_owner & !write_burst_active),   // e21：不在写突发中开始
    .read_burst_active    (v_burst),
    .burst_want           (s5_rd_want),
    .read_inflight_empty  (v_inflight_empty),
    .app_rd_en            (v_rd_en),
    .app_rd_addr          (v_rd_addr),
    .sdram_rd_valid       (sdr_rd_valid & !c_owner),
    .sdram_rd_data        (sdr_rd_data),
    .pix_clk              (video_clk),
    .pix_rst_n            (video_rst_n),
    .frame_start          (img_frame_start),
    .active_index         (show_s5 ? 3'd4 : {1'b0, play_index}),   // e21：4 = 第 5 图位（P2d：只在完整时读）
    .pixel_consume        (img_consume),
    .pixel_rgb            (img_rgb),
    .pixel_valid          (img_valid),
    .underflow            (reader_underflow),
    .reader_busy          (),
    .frame_read_done      (),
    .reader_index         (),
    .reader_error         (reader_error)
);

reg reader_err_seen_mem;
always @(posedge mem_clk or negedge mem_rst_n) begin
    if (!mem_rst_n)
        reader_err_seen_mem <= 1'b0;
    else if (reader_error != 8'd0)
        reader_err_seen_mem <= 1'b1;
end

wire mem_anomaly_mem = ref_timeout_seen | overlap_seen | late_refresh_seen;

// 扇区诊断：LBA 类别 0:=0  1:<2^15  2:<2^23(4GiB)  3:>=2^23
wire [1:0] diag_lba_cat = (diag_lba == 32'd0)       ? 2'd0 :
                          (diag_lba[31:15] == 17'd0) ? 2'd1 :
                          (diag_lba[31:23] == 9'd0)  ? 2'd2 : 2'd3;
// last_r1 摘要 0:未收到 R1(FF)  1:R1=00  2:R1=01(卡回到空闲)  3:其他错误位
wire [1:0] diag_r1_sum  = (diag_r1 == 8'hff) ? 2'd0 :
                          (diag_r1 == 8'h00) ? 2'd1 :
                          (diag_r1 == 8'h01) ? 2'd2 : 2'd3;

// 慢变/粘滞电平，逐位两级同步即可（诊断字段锁存一次后不再变化）
localparam integer STATUS_W = 32;
wire [STATUS_W-1:0] status_mem = {
    diag_valid,                   // 31
    diag_error[3:0],              // 30:27
    diag_phase,                   // 26:24
    diag_ccs,                     // 23
    diag_lba_cat,                 // 22:21
    diag_r1_sum,                  // 20:19
    ingest_error_detail,          // 18:11
    ingest_error_stage,           // 10:8
    card_ready,                   // 7
    all_loaded_mem,               // 6
    reader_err_seen_mem,          // 5
    mem_anomaly_mem,              // 4
    ingest_error_stage != 3'd0,   // 3
    ingest_busy,                  // 2
    &resource_valid,              // 1
    sdr_init_done                 // 0
};
reg [STATUS_W-1:0] status_s1;
reg [STATUS_W-1:0] status_s2;
always @(posedge video_clk or posedge video_rst) begin
    if (video_rst) begin
        status_s1 <= {STATUS_W{1'b0}};
        status_s2 <= {STATUS_W{1'b0}};
    end else begin
        status_s1 <= status_mem;
        status_s2 <= status_s1;
    end
end
wire [7:0] v_error_detail = status_s2[18:11];
wire       v_card_ready   = status_s2[7];
wire       v_image_loaded = status_s2[6];   // 四张全部加载完成
wire       v_reader_err   = status_s2[5];
wire       v_mem_anomaly  = status_s2[4];
wire       v_ingest_error = status_s2[3];
wire       v_diag_valid   = status_s2[31];
wire [3:0] v_diag_code    = status_s2[30:27];
wire [2:0] v_diag_phase   = status_s2[26:24];
wire       v_diag_ccs     = status_s2[23];
wire [2:0] v_error_stage  = status_s2[10:8];
wire [1:0] v_diag_lba_cat = status_s2[22:21];
wire [1:0] v_diag_r1_sum  = status_s2[20:19];

// ---------------------------------------------------------------- keys
reg [2:0]  key_s1;
reg [2:0]  key_s2;
reg [2:0]  key_stable;          // 1 = 按下
reg [2:0]  key_stable_d;
reg [19:0] key_cnt;
always @(posedge video_clk or posedge video_rst) begin
    if (video_rst) begin
        key_s1 <= 3'b000;
        key_s2 <= 3'b000;
        key_stable <= 3'b000;
        key_stable_d <= 3'b000;
        key_cnt <= 20'd0;
    end else begin
        key_s1 <= ~{key4_n, key3_n, key2_n};
        key_s2 <= key_s1;
        key_stable_d <= key_stable;
        if (key_s2 == key_stable)
            key_cnt <= 20'd0;
        else if (key_cnt == KEY_DEBOUNCE_CYCLES - 1) begin
            key_cnt <= 20'd0;
            key_stable <= key_s2;
        end else
            key_cnt <= key_cnt + 1'b1;
    end
end
// S6：SW4 调节模式（s6_adjust）。KEY2 换图与 KEY3 / KEY4 的 LED 诊断只在未屏蔽时有效（与 S4 相同的消抖电平与边沿）
wire       s6_adj, key2_press, key3_down, key4_down;
wire [1:0] s6_item, s6_blev;
wire [3:0] s6_vol;
wire [2:0] s6_scr;
wire [2:0] s6_ivl;          // S7：轮播间隔档 0..4 = 2/3/5/8/12 s
wire       seq_hold;        // S7：当前节目元素 0.5 s 内结束（轮播等待）
wire [3:0] seq_prog;        // S7：节目行号
wire [2:0] seq_seg;         // e21：当前节目项内正在执行的元素序号（逐段点亮）
s6_adjust #(
    .DEBOUNCE_CYCLES (KEY_DEBOUNCE_CYCLES)
) u_adjust(
    .clk       (video_clk),
    .rst       (video_rst),
    .sw4_raw   (sw4),
    .key_down  (key_stable),
    .adj       (s6_adj),
    .blk       (s6_blk),
    .key2_play (key2_press),
    .key3_led  (key3_down),
    .key4_led  (key4_down),
    .item      (s6_item),
    .vol       (s6_vol),
    .scr       (s6_scr),
    .base      (s6_blev),
    .ivl       (s6_ivl)
);

// S6：已就绪图数（image_complete 各位粘滞至复位，逐位两级同步）
reg [3:0] s6_ic1, s6_ic2;
always @(posedge video_clk or posedge video_rst) begin
    if (video_rst) begin
        s6_ic1 <= 4'd0;
        s6_ic2 <= 4'd0;
    end else begin
        s6_ic1 <= image_complete;
        s6_ic2 <= s6_ic1;
    end
end
wire [2:0] s6_n = {2'b00, s6_ic2[0]} + {2'b00, s6_ic2[1]} + {2'b00, s6_ic2[2]} + {2'b00, s6_ic2[3]};
// S8-R：图片与录音都已就绪、录音格式错误的保持页已结束（S8_R = 0 时就是 v_image_loaded）
wire       v_loaded_g;

// ---------------------------------------------------------------- playback
// 加载未完成时 KEY2 与自动计时均无效，只有四个 bank 全部就绪后才可能换图。
wire       play_auto;
wire       play_bar;
wire       play_pending;
wire       play_commit;
wire       play_commit_goto;   // V4：本次提交是 SCENE 的指定图号
wire       scn_goto_req;
wire [1:0] scn_goto_index;
wire       scn_goto_s5, scn_loc_timer;   // e21：第 5 图位（play_s5 已在前面声明）
wire       ui_valid;
wire [1:0] scn_phase;
wire       ui_media, ui_mauto;     // S4：前台为媒体页 / 其 AUTO 标志
wire       scn_goto_cancel, scn_loc_req, play_commit_now, scn_busy, scn_mk_on, scn_lc_clear;
wire [1:0] scn_mk_mode;
wire       mk_closed, mk_opened;
wire       nx_cmd, cmd_any;

playback_control #(
    .AUTO_PERIOD_CYCLES (AUTO_PERIOD_CYCLES),
    .SW_DEBOUNCE_CYCLES (KEY_DEBOUNCE_CYCLES)
) u_playback(
    .clk             (video_clk),
    .rst             (video_rst),
    .sw_auto_raw     (sw1),
    .sw_bar_raw      (sw2),
    .next_press      (key2_press),
    .images_ready    (v_loaded_g || READER_DIAG_SYNTH_STREAM != 0),
    .bar_hold        (v_reader_err),
    .frame_start     (img_frame_start),
    .goto_req        (scn_goto_req),
    .goto_index      (scn_goto_index),
    .goto_s5         (scn_goto_s5),
    .auto_hold       ((ui_valid && !ui_media) || scn_phase != 2'd0),
    .divert          (ui_media),
    .auto_ovr        (ui_mauto),
    .goto_cancel     (scn_goto_cancel),
    .ivl             (s6_ivl),
    .seq_hold        (seq_hold),
    .loc_req         (scn_loc_req),
    .commit_now      (play_commit_now),
    .active_index    (play_index),
    .active_s5       (play_s5),
    .loc_timer       (scn_loc_timer),
    .auto_mode       (play_auto),
    .bar_mode        (play_bar),
    .request_pending (play_pending),
    .commit_pulse    (play_commit),
    .commit_goto     (play_commit_goto)
);

// ---------------------------------------------------------------- video
wire       cb_hs;
wire       cb_vs;
wire       cb_de;

color_bar u_color_bar(
    .clk   (video_clk),
    .rst   (video_rst),
    .hs    (cb_hs),
    .vs    (cb_vs),
    .de    (cb_de),
    .rgb_r (),
    .rgb_g (),
    .rgb_b ()
);

wire        src_user;
wire        src_valid;
wire        src_last;
wire [23:0] src_data;
wire        src_ready;
wire        axis_user;
wire        axis_valid;
wire        axis_last;
wire [23:0] axis_data;
wire        axis_ready;
wire        src_started;
wire        src_is_image;
wire        src_ready_low_seen;
wire        src_credit_overflow;
wire        src_sync_slip;
wire        src_underflow;
wire        bs_user, bs_valid, bs_last, bs_ready;     // S6：底图亮度之后
wire [23:0] bs_data;
wire        dp_user, dp_valid, dp_last, dp_ready;     // S6：显示叠加之后、开机卡 / 回显 / 屏幕亮度之前
wire [23:0] dp_data;

video_frame_source #(
    .WIDTH  (640),
    .HEIGHT (480)
) u_frame_source(
    .clk                  (video_clk),
    .rst                  (video_rst),
    .timing_vs            (cb_vs),
    .timing_de            (cb_de),
    .force_bar            (play_bar | v_reader_err),
    .image_ready          (v_loaded_g || READER_DIAG_SYNTH_STREAM != 0),
    .img_valid            (img_valid),
    .img_rgb              (img_rgb),
    .img_consume          (img_consume),
    .img_frame_start      (img_frame_start),
    .m_user               (src_user),
    .m_valid              (src_valid),
    .m_last               (src_last),
    .m_data               (src_data),
    .m_ready              (src_ready),
    .started              (src_started),
    .source_is_image      (src_is_image),
    .ready_low_seen       (src_ready_low_seen),
    .credit_overflow_seen (src_credit_overflow),
    .sync_slip_seen       (src_sync_slip),
    .img_underflow_seen   (src_underflow)
);

// S6：底图亮度（只调图片帧，帧首锁存）
s6_base u_base(
    .clk          (video_clk),
    .rst          (video_rst),
    .base         (s6_blev),
    .src_is_image (src_is_image),
    .s_user       (src_user),
    .s_valid      (src_valid),
    .s_last       (src_last),
    .s_data       (src_data),
    .s_ready      (src_ready),
    .m_user       (bs_user),
    .m_valid      (bs_valid),
    .m_last       (bs_last),
    .m_data       (bs_data),
    .m_ready      (bs_ready)
);

// ---------------------------------------------------------------- audio (task 07)
// sonar_source_ctl 决定音源：本地 = 当前已提交图号的图号音（PIC1..4 = 500/750/1000/1500 Hz 正弦，0.07 FS RMS，
// 换图为硬变更：缓坡切换，不作 GLIDE）；远程 = B 的 SOURCE；断链淡出静音，3 s 后回本地演示。
// src_is_image 逐帧给出当前帧是否图片帧，彩条（加载中 / SW2 / 读端错误回退）与 SW3 关闭时为门控静音。
wire        audio_on;
wire        audio_audible;
wire        audio_tick;
// 实际送入 HDMI 核的样本（波形显示 / 从板分析接口），video_clk 域，每样本一拍 valid
wire        pcm_valid;
wire [23:0] pcm_left;
wire [23:0] pcm_right;
wire        acr_valid;
wire [19:0] acr_cts;
wire [19:0] acr_n;
wire [7:0]  smp_epoch;
wire [5:0]  smp_cause;
wire        syn_req_valid, syn_req_ready, syn_req_hard;
wire [7:0]  syn_req_id;
wire [1:0]  syn_req_mode, syn_req_model;
wire [10:0] syn_req_fa, syn_req_fb;
wire        ev_exec, ev_stable, act_aud, syn_aligned;
wire [7:0]  ev_id, ev_stable_id;
wire [1:0]  act_mode, act_model, ramp_state;
wire [10:0] act_fa, act_fb;
wire [4:0]  act_terms;
// S8-R
wire        syn_req_clip, clip_start, clip_done, clip_near, clip_under, act_clip;
wire [1:0]  syn_req_cn, act_cn;
wire [7:0]  smp_src;
// 录音片段表的 video_clk 副本：mem_clk 域在加载完成前已定，v_image_loaded（两级同步）之后才使用
// （clip_samples_v 无复位：只在 clip_ok_v 置位之后被使用，见 s7_program；试构建 d1 的保持违例在它的复位端）
reg  [3:0]  clip_ok_v;
reg  [71:0] clip_samples_v = 72'd0;
always @(posedge video_clk or posedge video_rst) begin
    if (video_rst)
        clip_ok_v <= 4'd0;
    else if (!v_image_loaded)
        clip_ok_v <= 4'd0;
    else if (S8_R != 0)
        clip_ok_v <= clip_ok_mem;
end
always @(posedge video_clk)
    if (v_image_loaded && S8_R != 0)
        clip_samples_v <= clip_samples_mem;

// S8-R 开机卡（实施契约-修订2 §4）：读录音阶段“正在读取声音 k/4”；加载结束时有格式错误的片段，开机卡保持
// CLIP_ERR_HOLD 拍，“声音 m/4  CLIPn 格式错误 dd”，之后才放图、播放（v_loaded_g）。见 s6/s8_boot_ctl.v
wire        s8_cld, s8_cbad;
wire [2:0]  s8_n, s8_es;
wire [7:0]  s8_ed;
s8_boot_ctl #(.S8_R(S8_R), .HOLD(CLIP_ERR_HOLD)) u_boot8 (
    .clk            (video_clk),
    .rst            (video_rst),
    .image_loaded   (v_image_loaded),
    .clip_phase_mem (clip_phase_mem),
    .clip_cur_mem   (clip_cur_mem),
    .clip_err_mem   (clip_err_mem),
    .clip_ok_v      (clip_ok_v),
    .n_s7           (s6_n),
    .e_stage_s7     (v_error_stage),
    .e_detail_s7    (v_error_detail),
    .loaded_g       (v_loaded_g),
    .cld            (s8_cld),
    .cbad           (s8_cbad),
    .n_ready        (s8_n),
    .e_stage        (s8_es),
    .e_detail       (s8_ed)
);

hdmi_audio_synth #(
    .CLOCK_HZ           (25000000),
    .SW_DEBOUNCE_CYCLES (KEY_DEBOUNCE_CYCLES)
) u_audio(
    .clk          (video_clk),
    .rst          (video_rst),
    .sw_audio_raw (sw3),
    .image_frame  (src_is_image && !v_reader_err && !scn_mk_on),   // S4：遮罩期间门控关闭（I4）
    .req_valid    (syn_req_valid),
    .req_ready    (syn_req_ready),
    .req_id       (syn_req_id),
    .req_mode     (syn_req_mode),
    .req_model    (syn_req_model),
    .req_fa       (syn_req_fa),
    .req_fb       (syn_req_fb),
    .req_hard     (syn_req_hard),
    .req_clip     (syn_req_clip),
    .req_cn       (syn_req_cn),
    .clip_samples (clip_samples_v),
    .clip_cmd_tog (clip_cmd_tog),
    .clip_cmd_clip(clip_cmd_clip),
    .clip_cmd_sess(clip_cmd_sess),
    .clip_mb_tog  (clip_mb_tog),
    .clip_mb_sess (clip_mb_sess),
    .clip_mb_data (clip_mb_data),
    .clip_ack_tog (clip_ack_tog),
    .clip_start   (clip_start),
    .clip_done    (clip_done),
    .clip_near    (clip_near),
    .clip_under   (clip_under),
    .act_clip     (act_clip),
    .act_cn       (act_cn),
    .smp_src      (smp_src),
    .audio_on     (audio_on),
    .sample_tick  (audio_tick),
    .audible      (audio_audible),
    .smp_epoch    (smp_epoch),
    .smp_cause    (smp_cause),
    .ev_exec      (ev_exec),
    .ev_stable    (ev_stable),
    .ev_id        (ev_id),
    .ev_stable_id (ev_stable_id),
    .act_mode     (act_mode),
    .act_model    (act_model),
    .act_fa       (act_fa),
    .act_fb       (act_fb),
    .act_terms    (act_terms),
    .act_aud      (act_aud),
    .aligned      (syn_aligned),
    .ramp_state   (ramp_state),
    .pcm_valid    (pcm_valid),
    .pcm_left     (pcm_left),
    .pcm_right    (pcm_right),
    .acr_valid    (acr_valid),
    .acr_cts      (acr_cts),
    .acr_n        (acr_n)
);

// S6：HDMI 音量（分析抽头之后）。链路 pcm_sample 仍取合成器的 pcm_left[23:8]
wire        hv_valid;
wire [23:0] hv_left, hv_right;
s6_volume u_volume(
    .clk       (video_clk),
    .rst       (video_rst),
    .vol       (s6_vol),
    .clip      (smp_src[7]),            // e22：录音与合成分两张增益表（分析抽头之前不变）
    .pcm_valid (pcm_valid),
    .pcm_in    (pcm_left),
    .out_valid (hv_valid),
    .out_left  (hv_left),
    .out_right (hv_right),
    .gain      ()
);

// ---------------------------------------------------------------- board link (A = SPI master)
// 会话号不随 KEY1 复位清零：每次 video_rst 释放加一，板 B 据此识别 A 重启
reg [7:0] a_session = 8'd0;
reg       video_rst_d = 1'b1;
always @(posedge video_clk) begin
    video_rst_d <= video_rst;
    if (video_rst_d && !video_rst)
        a_session <= a_session + 1'b1;
end

wire [7:0]  link_b_session;
wire [15:0] link_rx_good;
wire [7:0]  link_rx_bad;
wire [7:0]  link_cmd_id;
wire [7:0]  link_cmd_status;
wire [1:0]  link_cmd_index;
wire        link_overflow;
wire [15:0] link_frames;

wire        rp_we;
wire [8:0]  rp_addr;
wire [7:0]  rp_data;
wire        pl_commit;
wire        pl_page;
wire [7:0]  pl_type;
wire [7:0]  pl_len;
wire [7:0]  b_status;
wire [7:0]  b_ana_status;
wire [7:0]  b_ana_refcnt;

// ---------------------------------------------------------------- source control (V3; V4 mode 0)
wire        link_up;
wire        src_cmd, src_st_we, peer_new, src_remote, src_offmute, src_open, src_exec_pulse;
wire        scn_cmd, scn_st_we;
wire [7:0]  scn_st_id, scn_st_val;
wire [7:0]  src_cmd_code, src_par0, src_par1, src_st_id, src_st_val, src_exec_cmd, src_stable_cmd;
wire [15:0] src_par_fa, src_par_fb;
wire [31:0] src_exec_n;
wire [7:0]  src_exec_epoch;

sonar_source_ctl #(
    .OFFLINE_HOLD (OFFLINE_HOLD_CYCLES),
    .S8_R         (S8_R)
) u_srcctl(
    .clk          (video_clk),
    .rst          (video_rst),
    .play_index   (play_index),
    .tick         (audio_tick),
    .auto         (play_auto),
    .seq_hold     (seq_hold),
    .seq_prog     (seq_prog),
    .seq_seg      (seq_seg),
    .link_up      (link_up),
    .peer_new     (peer_new),
    .cmd_new      (src_cmd),
    .cmd_id       (link_cmd_id),
    .cmd_code     (src_cmd_code),
    .cmd_mode     (src_par0[1:0]),
    .cmd_model    (src_par1[1:0]),
    .cmd_fa       ((src_par_fa[15:11] != 5'd0) ? 11'd2047 : src_par_fa[10:0]),
    .cmd_fb       ((src_par_fb[15:11] != 5'd0) ? 11'd2047 : src_par_fb[10:0]),
    .st_we        (src_st_we),
    .st_id        (src_st_id),
    .st_val       (src_st_val),
    .req_valid    (syn_req_valid),
    .req_ready    (syn_req_ready),
    .req_id       (syn_req_id),
    .req_mode     (syn_req_mode),
    .req_model    (syn_req_model),
    .req_fa       (syn_req_fa),
    .req_fb       (syn_req_fb),
    .req_hard     (syn_req_hard),
    .req_clip     (syn_req_clip),
    .req_cn       (syn_req_cn),
    .clip_ok      (clip_ok_v),
    .clip_start   (clip_start),
    .clip_done    (clip_done),
    .clip_near    (clip_near),
    .ev_exec      (ev_exec),
    .ev_id        (ev_id),
    .ev_stable    (ev_stable),
    .ev_stable_id (ev_stable_id),
    .remote       (src_remote),
    .offmute      (src_offmute),
    .req_open     (src_open),
    .exec_cmd     (src_exec_cmd),
    .stable_cmd   (src_stable_cmd),
    .exec_pulse   (src_exec_pulse)
);

// ---------------------------------------------------------------- scene control (V4)
wire        scn_start, scn_commit_p, ui_adopt;
wire [7:0]  scn_gen, scn_b165, ui_gen, ui_err, ui_adopt_gen;
wire [1:0]  scn_index;
wire [15:0] scn_n_done, scn_n_timeout;
reg         link_up_d;
always @(posedge video_clk or posedge video_rst)
    if (video_rst) link_up_d <= 1'b0;
    else           link_up_d <= link_up;
wire        ui_clear = (link_up_d && !link_up) || peer_new;

// e21：scene_ctl6（实施契约-e21b13 §1：LOAD、第 5 图位就绪 / 回退、MIN_HOLD、T_LOAD / T_COVER、章节卡）
wire       scn_ld_req, scn_cc_on, scn_cc_fb, s5_ready_v;
wire       s5_res_v;                    // e21 P2c：最新 LOAD 的结果已到（声明提前，场景要用）
wire [1:0] scn_ld_c, scn_phase_d, s5_code_v;
wire [7:0] scn_ld_g;
wire [2:0] scn_cc_card;
scene_ctl6 #(
    .UI_WAIT (10000000),                 // 400 ms
    .WD      (12500000)                  // 500 ms
) u_scene(
    .clk          (video_clk),
    .rst          (video_rst),
    .cmd          (scn_cmd),
    .cmd_code     (src_cmd_code),
    .cmd_id       (link_cmd_id),
    .p_index      (src_par0),
    .p_style      (src_par1),
    .p_gen        (src_par_fa[15:8]),
    .nx_cmd       (nx_cmd),
    .nx_dir       (src_par0),
    .cmd_any      (cmd_any),
    .loc_req      (scn_loc_req),
    .loc_timer    (scn_loc_timer),
    .med          (ui_media),
    .playing      ((v_loaded_g || READER_DIAG_SYNTH_STREAM != 0) && !play_bar && !v_reader_err),
    .play_index   (play_index),
    .play_s5      (show_s5),                 // e21 P2d：b165 报实际显示
    .commit       (play_commit),
    .commit_goto  (play_commit_goto),
    .commit_now   (play_commit_now),
    .frame_start  (img_frame_start),
    .mk_closed    (mk_closed),
    .mk_opened    (mk_opened),
    .ui_adopt     (ui_adopt),
    .ui_adopt_gen (ui_adopt_gen),
    .ui_clear     (ui_clear),
    .s5_ready     (s5_ready_v),
    .s5_res       (s5_res_v),
    .st_we        (scn_st_we),
    .st_id        (scn_st_id),
    .st_val       (scn_st_val),
    .goto_req     (scn_goto_req),
    .goto_index   (scn_goto_index),
    .goto_s5      (scn_goto_s5),
    .goto_cancel  (scn_goto_cancel),
    .phase        (scn_phase),
    .phase_d      (scn_phase_d),
    .mk_mode      (scn_mk_mode),
    .mk_on        (scn_mk_on),
    .sc_busy      (scn_busy),
    .lc_clear     (scn_lc_clear),
    .sc_gen       (scn_gen),
    .sc_index     (scn_index),
    .sc_start     (scn_start),
    .sc_commit    (scn_commit_p),
    .ld_req       (scn_ld_req),
    .ld_c         (scn_ld_c),
    .ld_g         (scn_ld_g),
    .cc_on        (scn_cc_on),
    .cc_card      (scn_cc_card),
    .cc_fb        (scn_cc_fb),
    .b165         (scn_b165),
    .n_done       (scn_n_done),
    .n_timeout    (scn_n_timeout),
    .n_wd         ()
);

link5_master_a #(
    .CLK_DIV    (LINK_CLK_DIV),
    .SEQ_INIT   (LINK_SEQ_INIT),
    .MISS_LIMIT (16),
    .GAP_CYCLES (64),
    .A_CAP      ((S8_R != 0) ? 8'h7F : 8'h3D)     // e21：bit6 第 5 图位与 LOAD（S8_R）；字节 23：bit0 S7 字集，bit1 录音片段，bit2 结案回顾用字（edit_s8rv.py），bit3 按键弹奏页用字（edit_s8kp.py），bit4 示范 / 跟谱用字（edit_s9kd.py），bit5 L4 版式 + 24 px 字形（e20，T2）
) u_link(
    .clk           (video_clk),
    .rst           (video_rst),
    .a_session     (a_session),
    .pcm_valid     (pcm_valid),
    .pcm_sample    (pcm_left[23:8]),
    .pcm_epoch     (smp_epoch),
    .pcm_cause     ({2'b00, smp_cause}),
    .pcm_src       (smp_src),
    .meta          ({v_reader_err, play_auto, play_bar, v_image_loaded, src_is_image,
                     audio_audible, audio_on}),
    .play_index    (play_index),
    .play_commit   (play_commit),
    .tst_repeat    (1'b0),
    .tst_skip      (1'b0),
    .src_flags     ({ui_valid, scn_phase != 2'd0, syn_aligned, act_aud, ramp_state != 2'd0, src_open, src_offmute,
                     src_remote}),
    .src_modeb     ({act_terms[3:0] - 4'd1, act_model, act_mode}),
    .src_fa        (act_fa),
    .src_fb        (act_fb),
    .src_exec_cmd  (src_exec_cmd),
    .src_stable_cmd(src_stable_cmd),
    .exec_pulse    (src_exec_pulse),
    .src_cmd       (src_cmd),
    .scn_cmd       (scn_cmd),
    .nx_cmd        (nx_cmd),
    .cmd_any       (cmd_any),
    .src_cmd_code  (src_cmd_code),
    .src_par0      (src_par0),
    .src_par1      (src_par1),
    .src_par_fa    (src_par_fa),
    .src_par_fb    (src_par_fb),
    .src_st_we     (src_st_we),
    .src_st_id     (src_st_id),
    .src_st_val    (src_st_val),
    .scn_st_we     (scn_st_we),
    .scn_st_id     (scn_st_id),
    .scn_st_val    (scn_st_val),
    .a_b165        (scn_b165),
    .a_b166        (ui_gen),
    .a_b167        (ui_err),
    .peer_new      (peer_new),
    .exec_n        (src_exec_n),
    .exec_epoch    (src_exec_epoch),
    .spi_sclk      (link_sclk),
    .spi_mosi      (link_mosi),
    .spi_cs_n      (link_cs_n),
    .spi_miso      (link_miso),
    .remote_next   (),
    .link_up       (link_up),
    .b_session     (link_b_session),
    .rx_good       (link_rx_good),
    .rx_bad        (link_rx_bad),
    .cmd_id        (link_cmd_id),
    .cmd_status    (link_cmd_status),
    .cmd_index     (link_cmd_index),
    .overflow_seen (link_overflow),
    .frames_sent   (link_frames),
    .rp_we         (rp_we),
    .rp_addr       (rp_addr),
    .rp_data       (rp_data),
    .pl_commit     (pl_commit),
    .pl_page       (pl_page),
    .pl_type       (pl_type),
    .pl_len        (pl_len),
    .b_status      (b_status),
    .b_ana_status  (b_ana_status),
    .b_ana_refcnt  (b_ana_refcnt)
);

// ---------------------------------------------------------------- spectrum display (V3) + UI pages (V4)
wire [15:0] disp_live_commits;
wire [15:0] disp_ref_commits;
wire [15:0] disp_energy_commits;
wire [15:0] disp_text_commits;
wire [15:0] disp_dropped;

wire [15:0] ui_hdr_commits, ui_row_commits, ui_drops, ui_adopts;

sonar_display6 #(
    .MK_N     (18),                     // e21：18 帧缓动
    .DATA_DIM (1)   // e24 f4d1: final candidate, 50 % (user 11-02 screen check); f4 = 2 (62.5 %)
) u_display(
    .clk             (video_clk),
    .rst             (video_rst),
    .s_user          (bs_user),
    .s_valid         (bs_valid),
    .s_last          (bs_last),
    .s_data          (bs_data),
    .s_ready         (bs_ready),
    .m_user          (dp_user),
    .m_valid         (dp_valid),
    .m_last          (dp_last),
    .m_data          (dp_data),
    .m_ready         (dp_ready),
    .rp_we           (rp_we),
    .rp_addr         (rp_addr),
    .rp_data         (rp_data),
    .pl_commit       (pl_commit),
    .pl_page         (pl_page),
    .pl_type         (pl_type),
    .pl_len          (pl_len),
    .link_up         (link_up),
    .b_ana_status    (b_ana_status),
    .play_index      (play_index),
    .sc_phase        (scn_busy ? scn_phase_d : 2'd0),   // S4：只有 SCENE 进行中才按场景规则（e21：提交前为 1）
    .sc_gen          (scn_gen),
    .sc_index        (scn_index),
    .sc_start        (scn_start),
    .sc_commit       (scn_commit_p),
    .pic_change      ((play_commit && !play_commit_goto) || scn_lc_clear),
    .ui_clear        (ui_clear),
    .ui_valid        (ui_valid),
    .ui_media        (ui_media),
    .ui_mauto        (ui_mauto),
    .loc_auto        (play_auto),
    .mk_mode         (scn_mk_mode),
    .seq_prog        (seq_prog),
    .seq_seg         (seq_seg),
    .cc_on           (scn_cc_on),
    .cc_card         (scn_cc_card),
    .cc_fb           (scn_cc_fb),
    .s5_code         (s5_code_v),
    .rp_on           (ui_valid && !ui_media && play_index == 2'd3 && !show_s5),   // e21 P2d
    .mk_closed       (mk_closed),
    .mk_opened       (mk_opened),
    .ui_gen          (ui_gen),
    .ui_err          (ui_err),
    .ui_adopt        (ui_adopt),
    .ui_adopt_gen    (ui_adopt_gen),
    .ui_hdr_commits  (ui_hdr_commits),
    .ui_row_commits  (ui_row_commits),
    .ui_drops        (ui_drops),
    .ui_adopts       (ui_adopts),
    .live_commits    (disp_live_commits),
    .ref_commits     (disp_ref_commits),
    .energy_commits  (disp_energy_commits),
    .text_commits    (disp_text_commits),
    .dropped_commits (disp_dropped)
);

// e21 P2d：第 5 图位完整才读（故障路径的安全回退，见 rtl/video/e21_s5_guard.v）
e21_s5_guard u_s5guard(
    .clk      (video_clk),
    .rst      (video_rst),
    .m_intact (s5_ok_m && !s5_busy_m),
    .play_s5  (play_s5),
    .commit   (play_commit),
    .v_intact (s5_intact_v),
    .show_s5  (show_s5),
    .demoted  (s5_demoted)
);

// e21：第 5 图位请求 / 结果过域（video ↔ mem）。开机后读卡自动预装 PIC5（内容 0，代次 0），与复位后的请求初值一致
wire [7:0] s5_err_v;
// e21 P2c：s5_res_v 已在场景控制前声明
e21_s5_cdc u_s5cdc(
    .vclk    (video_clk),
    .vrst    (video_rst),
    .v_req   (scn_ld_req),
    .v_rc    (scn_ld_c),
    .v_rg    (scn_ld_g),
    .v_allow (!show_s5 || (scn_phase == 2'd2 && scn_phase_d == 2'd1)),   // e21 P2d：show_s5   // e21 P2c：第 5 图位在屏上时不装（全遮未提交除外）
    .v_ready (s5_ready_v),
    .v_code  (s5_code_v),
    .v_err   (s5_err_v),
    .v_res   (s5_res_v),
    .mclk    (mem_clk),
    .mrst_n  (mem_rst_n),
    .m_req   (s5_req_m),
    .m_rc    (s5_rc_m),
    .m_rg    (s5_rg_m),
    .m_allow (s5_allow_m),
    .m_done  (s5_done_m),
    .m_ok    (s5_ok_m),
    .m_c     (s5_c_m),
    .m_g     (s5_g_m),
    .m_code  (s5_code_m),
    .m_err   (s5_err_m)
);

// d18：缩放信息（s8_zinfo）。开机卡：最近被接受的文件头 {图号, 尺寸}（握手过域）；展板讲解页：当前显示图的尺寸
// （每图尺寸位，加载完成后使用；zm_on = UI 帧且前台为媒体页且已加载完成，即 A 本地媒体行出现的页）。
wire       zb_v;
wire [1:0] zb_code, zb_img, zm_code;
wire [1:0] zm_code_e = show_s5 ? s5_code_v : zm_code;   // e21（P2d：show_s5）
s8_zinfo u_zinfo(
    .mclk       (mem_clk),
    .mrst_n     (mem_rst_n),
    .hdr        (zi_hdr_mem),
    .cur        (zi_cur_mem),
    .clip_phase (clip_phase_mem),
    .img_2x     (img_2x_mem),
    .img_half   (img_half_mem),
    .img_done   (image_complete),
    .vclk       (video_clk),
    .vrst       (video_rst),
    .zb_v       (zb_v),
    .zb_code    (zb_code),
    .zb_img     (zb_img),
    .pic        (play_index),
    .zm_code    (zm_code)
);

// S6：开机卡（当前帧不是图片帧、SW2 在下、读端无错误；读卡出错时为失败页）、调节回显、屏幕亮度
s6_post u_post(
    .clk      (video_clk),
    .rst      (video_rst),
    .adj      (s6_adj),
    .item     (s6_item),
    .vol      (s6_vol),
    .scr      (s6_scr),
    .base     (s6_blev),
    .ivl      (s6_ivl),
    .mute     (!audio_on),
    .ui       (ui_valid),
    .boot     (!src_is_image && !play_bar && !v_reader_err && READER_DIAG_SYNTH_STREAM == 0),
    .fail     (v_ingest_error),
    .n_ready  (s8_n),
    .e_stage  (s8_es),
    .e_detail (s8_ed),
    .cld      (s8_cld),
    .cbad     (s8_cbad),
    .zb_v     (zb_v),
    .zb_code  (zb_code),
    .zb_img   (zb_img),
    .zm_on    (ui_valid && ui_media && v_loaded_g),
    .zm_code  (zm_code_e),
    .s_user   (dp_user),
    .s_valid  (dp_valid),
    .s_last   (dp_last),
    .s_data   (dp_data),
    .s_ready  (dp_ready),
    .m_user   (axis_user),
    .m_valid  (axis_valid),
    .m_last   (axis_last),
    .m_data   (axis_data),
    .m_ready  (axis_ready)
);

wire edid_trig;

startup_pulse #(
    .CNT_MAX (20'd100000)
) u_startup_pulse(
    .I_clk   (video_clk),
    .I_rst   (video_rst),
    .O_pulse (edid_trig)
);

wire [9:0] tmds_ch0;
wire [9:0] tmds_ch1;
wire [9:0] tmds_ch2;
wire [9:0] tmds_clk;
wire       hdmi_video_locked;

hdmi_1_4b_transmitter_core_wrapper #(
    .DEVICE            ("EG"),
    .HTOTAL            (800),
    .HSA               (96),
    .HFP               (16),
    .HBP               (48),
    .HACTIVE           (640),
    .VTOTAL            (525),
    .VSA               (2),
    .VFP               (10),
    .VBP               (33),
    .VACTIVE           (480),
    .VIDEO_VIC         (1),
    .VIDEO_TPG         (USE_CORE_TPG ? "Enable" : "Disable"),
    .VIDEO_FORMAT      ("RGB"),
    .AUDIO_SAMPLE_RATE ("48K"),
    .IIC_SCL_DIV       (250)
) u_hdmi_tx(
    .I_pixel_clk        (video_clk),
    .I_rst              (video_rst),
    .I_edid_read_trig   (1'b0),                 // 任务11-S8 area: EDID never read (its data was unused; DDC idle)
    .O_edid_read_valid  (),
    .O_edid_read_data   (),

    .I_axis_s_user      (axis_user),
    .I_axis_s_valid     (axis_valid & axis_ready),   // S8 fix (S6 blue screen): the core writes its FIFO on valid alone
    .I_axis_s_last      (axis_last),
    .I_axis_s_data      (axis_data),
    .O_axis_s_ready     (axis_ready),

    .I_audio_valid      (hv_valid),             // S6：音量级输出
    .I_audio_left_data  (hv_left),
    .I_audio_right_data (hv_right),
    .I_acr_valid        (acr_valid),
    .I_acr_cts          (acr_cts),
    .I_acr_n            (acr_n),

    .O_video_locked     (hdmi_video_locked),
    .O_ddc_scl          (HDMI_DDC_SCL),
    .IO_ddc_sda         (HDMI_DDC_SDA),

    .O_ch0_tmds_data    (tmds_ch0),
    .O_ch1_tmds_data    (tmds_ch1),
    .O_ch2_tmds_data    (tmds_ch2),
    .O_clk_tmds_data    (tmds_clk)
);

hdmi_phy_wrapper #(
    .DEVICE ("EG")
) u_hdmi_phy(
    .I_pixel_clk        (video_clk),
    .I_serial_clk       (hdmi_5x_clk),
    .I_rst              (video_rst),
    .I_tmds_channel_0   (tmds_ch0),
    .I_tmds_channel_1   (tmds_ch1),
    .I_tmds_channel_2   (tmds_ch2),
    .I_tmds_channel_clk (tmds_clk),
    .O_tmds_ch0_p       (HDMI_D0_P),
    .O_tmds_ch1_p       (HDMI_D1_P),
    .O_tmds_ch2_p       (HDMI_D2_P),
    .O_tmds_clk_p       (HDMI_CLK_P)
);

// ---------------------------------------------------------------- LEDs
// 常态：LED1 HDMI 锁定；LED2 TF 卡就绪；LED3 常亮=正在显示图像，慢闪=四图已入 SDRAM 但显示彩条，
//       快闪=已锁存扇区诊断；LED4 常亮=读卡/解析错误，快闪=帧缓存/握手异常。
// 已锁存扇区诊断时（LED1 为最高位）：KEY3=底层错误码；KEY4=阶段(LED1-3)+CCS(LED4)；
//       KEY3+KEY4=LBA 类别(LED1-2)+last_r1 摘要(LED3-4)。未锁存时按键含义同旧版。
reg [24:0] blink_cnt;
always @(posedge video_clk or posedge video_rst) begin
    if (video_rst)
        blink_cnt <= 25'd0;
    else
        blink_cnt <= blink_cnt + 1'b1;
end
wire blink_slow = blink_cnt[24];
wire blink_fast = blink_cnt[22];

wire video_anomaly = reader_underflow | src_underflow | src_sync_slip |
                     src_credit_overflow | v_reader_err | v_mem_anomaly;

always @(posedge video_clk or posedge video_rst) begin
    if (video_rst)
        led <= 4'b0000;
    else if (v_diag_valid && key3_down && key4_down)
        led <= {v_diag_r1_sum[0], v_diag_r1_sum[1], v_diag_lba_cat[0], v_diag_lba_cat[1]};
    else if (v_diag_valid && key3_down)
        led <= {v_diag_code[0], v_diag_code[1], v_diag_code[2], v_diag_code[3]};
    else if (v_diag_valid && key4_down)
        led <= {v_diag_ccs, v_diag_phase[0], v_diag_phase[1], v_diag_phase[2]};
    else if (key3_down && key4_down)
        led <= {v_mem_anomaly,
                v_reader_err | src_sync_slip | src_credit_overflow,
                reader_underflow | src_underflow,
                src_ready_low_seen};
    else if (key3_down)
        led <= {v_error_detail[4], v_error_detail[5], v_error_detail[6], v_error_detail[7]};
    else if (key4_down)
        led <= {v_error_detail[0], v_error_detail[1], v_error_detail[2], v_error_detail[3]};
    else if (READER_DIAG_SYNTH_STREAM != 0)
        led <= {video_anomaly ? 1'b1 : (v_ingest_error & blink_slow),
                src_is_image ? 1'b1 : v_diag_valid ? blink_fast : (v_image_loaded & blink_slow),
                v_card_ready,
                hdmi_video_locked};
    else
        led <= {v_ingest_error ? 1'b1 : (video_anomaly & blink_fast),
                src_is_image ? 1'b1 : v_diag_valid ? blink_fast : (v_image_loaded & blink_slow),
                v_card_ready,
                hdmi_video_locked};
end

endmodule
