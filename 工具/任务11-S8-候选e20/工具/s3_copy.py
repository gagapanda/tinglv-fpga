"""任务08-S3：中文界面文案的唯一来源（gen_s3.py 由此生成 B 模板 ROM 与 A 状态编码）。

S3 实现（2026-10-22，由 任务08-S3准备/工具/s3_copy.py R1 复制后修改）：按《S3准备复核意见》末节 R1 补充复核
的静音契约，案件一第 3 行新增 P11e“观测峰 已静音”（A 不可听）与 P11f“观测峰 能量过低”（有效稳态帧，
但谱峰低于显示底限 -60 dB），P11d 只用于调节中 / 无效 / 过期 / 试听源未对上；参考冻结并核对通过后
（REF 中 ref_ok）第 4 行即为 G8。两个新模板只用已有字，字集仍为 125。
以下为准备 R1 的原说明。

任务08-S3准备 R1：中文界面文案的唯一来源（S3 的 gen_text6.py 与 A 状态生成器都从这里取）。

R1（2026-10-21，复核意见与《产品表现力升级建议》）：证据采集文案与真实帧数字段 RCNT；目标播放阶段
G7A；静音反馈 G12；观测等待 P11d；能量带标签 E1/E2（新行 7，布局 L2）；候选档案卡号放在音色卷宗
第 3 行属性 bit7:5；恢复 P5“起伏”；为守住 128 个字槽，改写 G7/G8/G9/G10/G12/R6 的用词。R0 版本见 ../../任务08-S3准备-R0冻结/。

内容：
  FIELDS     运行时字段：码值顺序与 S2 gen_text5.py 相同（码 0x02 + 序号），最坏宽度（格）
  SUBS       子模板（候选名、快照标签、结案标志），名字与 S2 相同
  TEMPLATES  行模板：编号与 S2 相同（另有 S3 新增的 P0A、T14、G7A、G12、P11d、E1、E2），中文文案，显示位置，标注类别
  ASTAT      A 自报状态（A 在本地生成，不经 B）
  STATE_*    S2 游戏实际的行选择规则（摘自 sonar_game5.v 第 750–815 行），供预览与组合检查
文案中 ASCII 字符（数字、Hz、标点 , : ( ) ! + /）用 8x16 字形占 1 格，中文占 2 格。
字段内容只产生 ASCII（数字、'-'、'.'、':'、'+'），不会拆开中文的两格。
"""

# ---- 运行时字段：(名字, 最坏宽度格数, 类型, 最坏样例)。顺序决定码值，与 S2 一致，不得改动
FIELDS = [
    ("USER", 4, "num", "1000"),     # 你的设定频率 200..1000
    ("TGT", 3, "num", "659"),       # 目标频率（出题表 349..659）
    ("DIFF", 4, "num", "-459"),     # 设定差 user - target：-459..+651
    ("TIME", 6, "time", "99:59+"),  # 本关用时（饱和后写 99:59+）
    ("T1", 6, "time", "99:59+"),
    ("T2", 6, "time", "99:59+"),
    ("TRY1", 3, "num", "99+"),      # 尝试次数 >= 100 写 99+
    ("TRY2", 3, "num", "99+"),
    ("CD", 2, "num", "20"),         # 倒计时 3 / 10 / 20 / 2..1
    ("PEAK", 6, "num", "3984.4"),   # 观测峰（格中心，0.1 Hz），最高格 255 x 15.625
    ("SPEAK", 6, "num", "3984.4"),  # 过关快照的观测峰
    ("SDIFF", 2, "num", "-1"),      # 过关快照的设定差：只在 |d| <= 1 判定通过时写入，-1/0/1（S2 生成器按 4 格保守计）
    ("CANDN", 1, "num", "4"),
    ("CNAME", None, "call", None),
    ("TNAME", None, "call", None),
    ("OPTA", None, "opt", None),
    ("OPTD", None, "opt", None),
    ("OPTE", None, "opt", None),
    ("SLAB", None, "call", None),
    ("RCNT", 2, "num", "16"),       # R1 新增（码 0x15）：分析核参考实际已采的稳态帧数 0..16（ref_cnt）
]
FCODE = {n: 0x02 + i for i, (n, _, _, _) in enumerate(FIELDS)}

# ---- 子模板（名字与 S2 相同）
SUBS = [
    ("N0", "纯音源(正弦)"),
    ("N1", "柔音源(三角)"),
    ("N2", "方音源(方波)"),
    ("N3", "齿音源(锯齿)"),
    ("SL0", "观测峰"),            # 过关时试听为你的声音
    ("SL1", "目标峰"),            # 试听为目标
    ("SL2", "混音谱峰"),          # 试听为对照混音：混音谱的最高格，不代表你的单音
    ("OA", "已用助手  "),
    ("OD", "参数参考(未实测)  "),
    ("OE", "讲解模式"),
]
CALLS = {"CNAME": ["N0", "N1", "N2", "N3"], "TNAME": ["N0", "N1", "N2", "N3"],
         "SLAB": ["SL0", "SL1", "SL2"], "OPTA": ["OA"], "OPTD": ["OD"], "OPTE": ["OE"]}

# 标注类别（显示在文案表里，说明这行是什么性质的信息）
K_ACT, K_SET, K_OBS, K_LISTEN, K_HINT, K_ASSIST, K_EXPLAIN, K_DEGR, K_RESULT, K_STATE = (
    "操作", "设定", "观测", "试听", "提示", "辅助", "讲解", "降级", "结果", "状态")

CASE = ["音高卷宗", "音色卷宗"]
# (编号, 中文文案, [(页, 行)], 类别, S2 的 ASCII 占位（对照）, 说明)
TEMPLATES = [
    ("H1", "按确认开始破案", [("首页", 6)], K_ACT, "PRESS OK TO START", "2 倍字，黄色闪烁"),
    ("G15", "讲解模式", [("首页", 7)], K_EXPLAIN, "EXPLAIN", "SW1 讲解模式"),
    ("G1", "试听:你的声音", [(p, 0) for p in CASE], K_LISTEN, "LISTEN:YOURS", "按 A 实际执行的命令"),
    ("G2", "试听:目标声音", [(p, 0) for p in CASE], K_LISTEN, "LISTEN:TARGET", ""),
    ("G3", "试听:对照混音(目标+你的)", [("音高卷宗", 0)], K_LISTEN, "LISTEN:MIX(TGT+YOURS, MIXED)",
     "明确是混音；同屏的观测行标“混音谱峰”"),
    ("G4", "试听:交替(目标)", [("音色卷宗", 0)], K_LISTEN, "LISTEN:ALT(TARGET)", "交替中 A 正在执行目标"),
    ("G5", "试听:交替(候选)", [("音色卷宗", 0)], K_LISTEN, "LISTEN:ALT(CANDIDATE)", "交替中 A 正在执行候选"),
    ("G6", "用时 {TIME}", [(p, 1) for p in CASE], K_STATE, "TIME {TIME}", ""),
    ("G7A", "目标声音已开始,等待采集", [(p, 4) for p in CASE], K_STATE, "RECORDING TARGET {CD}",
     "R1 新增：目标已发出、采集尚未开始（绑定条件未满足前）"),
    ("G7", "采集声音证据中 {RCNT}/16 帧", [(p, 4) for p in CASE], K_STATE, "RECORDING TARGET {CD}",
     "R1：帧数取分析核 ref_cnt（实际已采的稳态帧），不用 3 s 定时器；超时 4 s 规则不变"),
    ("G8", "证据已采集,对照目标参考线", [(p, 4) for p in CASE], K_STATE, "TARGET SPECTRUM RECORDED",
     "参考已冻结（实测）后才出现"),
    ("G9", "采集无效,再放一次目标", [(p, 4) for p in CASE], K_STATE, "RECORD INVALID, REPLAYING TARGET", "第 1、2 次失败"),
    ("G10", "未采到有效证据,用参数参考线", [(p, 4) for p in CASE], K_DEGR, "PARAM REF(UNMEASURED)",
     "第 3 次失败降级；画面同时出现参数标记虚线"),
    ("G11", "按确认继续  {CD}", [(p, 4) for p in CASE], K_STATE, "PRESS ANY KEY  {CD}",
     "40 s 无操作，闪烁；任一键都可恢复（字槽不足，文案只写确认键），恢复的这一下不算提交"),
    ("G12", "试听:已静音", [(p, 0) for p in CASE], K_LISTEN, "（S2 无）",
     "R1 新增：A 报告不可听（152 bit4 = 0，A SW3 静音）时代替第 0 行，与“链路:断开”区分"),
    ("G16", "再按住 {CD} 秒放弃", [(p, 4) for p in CASE], K_ACT, "HOLD {CD} S TO QUIT", "KEY1 按住 0.5 s 起"),
    ("P1", "你的声音(设定) {USER} Hz", [("音高卷宗", 2)], K_SET, "YOURS(SET) {USER} Hz", "青绿；参数，不是观测"),
    ("P2", "讲解:目标 {TGT} Hz  设定差 {DIFF} Hz", [("音高卷宗", 5)], K_EXPLAIN,
     "TARGET {TGT} Hz  DIFF {DIFF} Hz", "只在讲解模式"),
    ("P3", "调节你的声音,对准目标参考", [("音高卷宗", 4)], K_HINT, "TUNE YOURS TO THE REFERENCE", "差 > 20 Hz"),
    ("P4", "已接近,切到对照混音细调", [("音高卷宗", 4)], K_HINT, "CLOSE: USE MIX TO FINE-TUNE", "差 <= 20 Hz"),
    ("P5", "听拍频起伏,继续细调", [("音高卷宗", 4)], K_HINT, "LISTEN TO THE BEATS, KEEP TUNING", "对照混音中"),
    ("P6", "未匹配,切到对照混音再试", [("音高卷宗", 4)], K_HINT, "NO MATCH: TRY MIX LISTENING", "第 1 次失败"),
    ("P7", "未匹配:你的声音偏高", [("音高卷宗", 4)], K_HINT, "NO MATCH: YOURS IS TOO HIGH", "第 2 次起"),
    ("P8", "未匹配:你的声音偏低", [("音高卷宗", 4)], K_HINT, "NO MATCH: YOURS IS TOO LOW", "第 2 次起"),
    ("P0A", "音高对准!", [("音高卷宗", 6)], K_RESULT, "SOLVED!", "S3 新增模板：案件一通过横幅（S2 与结案共用 P0）"),
    ("P0", "破案!", [("结案报告", 0)], K_RESULT, "SOLVED!", "结案页横幅"),
    ("P9", "完全对齐", [("音高卷宗", 2)], K_RESULT, "EXACT MATCH", "设定差 0"),
    ("P10", "设定差 {DIFF} Hz,判定通过", [("音高卷宗", 2)], K_RESULT, "DIFF {DIFF} Hz, PASS", "设定差 ±1"),
    ("P11", "观测峰 {PEAK} Hz(估计)", [("音高卷宗", 3)], K_OBS, "PEAK {PEAK} Hz(EST)", "灰色；FFT 格中心；只在稳态"),
    ("P11b", "目标峰 {PEAK} Hz(估计)", [("音高卷宗", 3)], K_OBS, "TGT PEAK {PEAK} Hz(EST)", "试听目标时"),
    ("P11c", "混音谱峰 {PEAK} Hz(估计)", [("音高卷宗", 3)], K_OBS, "MIX PEAK {PEAK} Hz(EST)",
     "混音谱最高格，不代表你的单音"),
    ("P11d", "观测峰 等待稳定帧", [("音高卷宗", 3)], K_OBS, "（S2 为空行）",
     "R1 新增：没有可用的稳态帧时（调节中、无效、过期）稳定显示，不留旧峰"),
    ("P11e", "观测峰 已静音", [("音高卷宗", 3)], K_OBS, "（S2 为空行）",
     "S3 新增：A 报告不可听（152 bit4 = 0）时；不输出频率估计，也不把有效的静音写成等待"),
    ("P11f", "观测峰 能量过低", [("音高卷宗", 3)], K_OBS, "（S2 为空行）",
     "S3 新增：有效稳态帧、试听源对上，但谱峰低于显示底限（码 > 120，即 -60 dB）；不输出频率估计"),
    ("E1", "短时能量", [(p, 7) for p in CASE], K_OBS, "（S2 无）", "R1 新增行 7：能量带标签（灰）"),
    ("E2", "拍频能量", [(p, 7) for p in CASE], K_OBS, "（S2 无）", "R1 新增：A 实际执行对照混音时（黄）"),
    ("P12", "侦探助手:目标 {TGT} Hz  设定差 {DIFF} Hz", [("音高卷宗", 5)], K_ASSIST,
     "ASSIST: TARGET {TGT} Hz  DIFF {DIFF} Hz", "第 3 次失败或 90 s"),
    ("T1", "基频 {TGT} Hz(案件一目标)", [("音色卷宗", 2)], K_SET, "F0 {TGT} Hz(AS CASE 1)", "青绿；设定值"),
    ("T2", "候选 {CANDN}/4:{CNAME}", [("音色卷宗", 3)], K_SET, "CAND {CANDN}/4:{CNAME}", "S3 改为青绿（S2 为灰色）"),
    ("T7", "看谐波的位置,对准目标参考", [("音色卷宗", 4)], K_HINT, "LOOK AT THE HARMONIC POSITIONS", ""),
    ("T8", "未指认正确,再看谐波的位置", [("音色卷宗", 4)], K_HINT, "WRONG, CHECK THE HARMONICS AGAIN", "第 1 次失败"),
    ("T9", "提示:目标只有奇次谐波", [("音色卷宗", 4)], K_HINT, "HINT: TARGET HAS ODD HARMONICS ONLY", "三角/方波"),
    ("T10", "提示:目标有偶次谐波", [("音色卷宗", 4)], K_HINT, "HINT: TARGET HAS EVEN HARMONICS", "锯齿"),
    ("T11", "提示:目标只有基频峰", [("音色卷宗", 4)], K_HINT, "HINT: TARGET HAS THE FUNDAMENTAL ONLY", "正弦"),
    ("T12", "指认正确!", [("音色卷宗", 6)], K_RESULT, "MATCHED!", "2 倍字"),
    ("T13", "侦探助手:目标 {TNAME}", [("音色卷宗", 5)], K_ASSIST, "ASSIST: {TNAME}", "第 3 次失败或 90 s"),
    ("T14", "讲解:目标 {TGT} Hz  {TNAME}", [("音色卷宗", 5)], K_EXPLAIN, "TARGET:{TGT} Hz  {TNAME}",
     "S3 新增模板（S2 借用 R1）"),
    ("R1", "目标(设定):{TGT} Hz  {TNAME}", [("结案报告", 1)], K_SET, "TARGET:{TGT} Hz  {TNAME}", ""),
    ("R2a", "案件一 用时 {T1} 尝试 {TRY1} 次 完全对齐", [("结案报告", 2)], K_RESULT,
     "CASE1 TIME {T1} TRIES {TRY1} EXACT", ""),
    ("R2b", "案件一 用时 {T1} 尝试 {TRY1} 次 差 {SDIFF} Hz", [("结案报告", 2)], K_RESULT,
     "CASE1 TIME {T1} TRIES {TRY1} DIFF {SDIFF} Hz", "设定差 ±1"),
    ("R3", "案件二 用时 {T2} 尝试 {TRY2} 次", [("结案报告", 3)], K_RESULT, "CASE2 TIME {T2} TRIES {TRY2}", ""),
    ("R4", "设定差 {SDIFF} Hz  {SLAB} {SPEAK} Hz(估计)", [("结案报告", 4)], K_OBS,
     "DIFF {SDIFF} Hz  {SLAB} {SPEAK} Hz(EST)", "过关时的快照"),
    ("R4b", "设定差 {SDIFF} Hz  观测峰 未测到", [("结案报告", 4)], K_OBS, "DIFF {SDIFF} Hz  PEAK MISSING",
     "过关时没有有效稳态帧"),
    ("R5", "{OPTA}{OPTD}{OPTE}", [("结案报告", 5)], K_ASSIST, "{OPTA}{OPTD}{OPTE}", "标志：辅助/降级/讲解"),
    ("R6", "按确认再次开始  {CD}", [("结案报告", 7)], K_ACT, "PRESS OK TO RESTART  {CD}", "20 s 无操作回首页"),
]
NEW_IN_S3 = ["P0A", "T14", "G7A", "G12", "P11d", "P11e", "P11f", "E1", "E2"]   # S3 新增的模板号
# B 游戏状态机在 S3 的行选择改动见 06 文档 B-2（R1 共 8 处）

# ---- A 自报状态：A 本地生成（S1/S2 为 LINK:OK / SPEC:...），每行从 x 456 起，y 8 / 24
ASTAT = {
    "L_OK": "链路:正常", "L_NO": "链路:断开",
    "S_LIVE": "频谱:实时", "S_ADJ": "频谱:调节中", "S_INV": "频谱:无效", "S_ND": "频谱:无数据",
}
ASTAT_X, ASTAT_Y = 456, (8, 24)
ASTAT_BOX = (452, 6, 632, 42)     # D-S3-3：框上边由 y 8 改为 y 6，文字仍在 y 8 / 24

# ---- 属性（与 sonar_game5.v 相同）
A_WHITE, A_TEAL, A_ORANGE, A_YELLOW, A_BLINK, A_GREY = 0x00, 0x01, 0x02, 0x03, 0x04, 0x10


def a_card(cand):
    """R1：音色卷宗第 3 行属性 bit7:5 = 选中的候选档案卡号 1..4（cand 0..3）；0 = 不画卡框"""
    return (cand + 1) << 5


def case_rows(st):
    """S2 sonar_game5.v 的案件页行选择（第 752–815 行），加 S3 的 P0A/T14。返回 {行: (模板, 属性)}。
    st: page 1/2, gst TGT/REF/PLAY/FAIL/WIN, ref_go, msg 0..3, show16, idle, hint 0..2, far(dabs>20),
        listen YOURS/TARGET/MIX/ALT_T/ALT_C, fail_hi, tmodel 0..3, obs_ok, assist, explain, sdiff,
        R1: audible（A 152 bit4）, cand 0..3；S3: low（谱峰低于显示底限）, ref_ok（REF 中已冻结核对）"""
    lv = st["page"] == 2
    gst = st["gst"]
    r = {}
    tag = st["listen"]
    if not st.get("audible", 1):
        r[0] = ("G12", A_ORANGE)
    else:
        r[0] = ({"MIX": "G3", "ALT_T": "G4", "ALT_C": "G5", "YOURS": "G1"}.get(tag, "G2"), A_WHITE)
    r[1] = ("G6", A_WHITE)
    a4 = A_YELLOW
    if st["show16"]:
        t4, a4 = "G16", A_ORANGE
    elif st["idle"]:
        t4, a4 = "G11", A_YELLOW | A_BLINK
    elif gst == "WIN":
        t4 = None
    elif gst == "TGT" or (gst == "REF" and not st["ref_go"]):
        t4, a4 = ("G9", A_ORANGE) if st["msg"] == 2 else ("G7A", A_YELLOW)
    elif gst == "REF":
        t4 = "G8" if st.get("ref_ok", 0) else "G7"          # S3：冻结并核对通过后即为 G8
    elif st["msg"] == 1:
        t4 = "G8"
    elif st["msg"] == 3:
        t4, a4 = "G10", A_ORANGE
    elif not lv:
        h = st["hint"]
        t4 = (("P3" if st["far"] else "P5" if tag == "MIX" else "P4") if h == 0 else "P6" if h == 1 else
              "P7" if st["fail_hi"] else "P8")
    else:
        h = st["hint"]
        t4 = "T7" if h == 0 else "T8" if h == 1 else {0: "T11", 3: "T10"}.get(st["tmodel"], "T9")
    r[4] = (t4, a4)
    if not lv:
        r[2] = (("P9" if st["sdiff"] == 0 else "P10") if gst == "WIN" else "P1", A_TEAL)
        # S3（R1 补充复核）：不可听 -> 已静音；有效稳态帧但低于显示底限 -> 能量过低；
        # 其他没有可用稳态帧的情况 -> 等待稳定帧；只有可听且高于底限才写频率估计
        if not st.get("audible", 1):
            t3 = "P11e"
        elif st["obs_ok"] and st.get("low", 0):
            t3 = "P11f"
        elif st["obs_ok"]:
            t3 = "P11c" if tag == "MIX" else "P11b" if tag == "TARGET" else "P11"
        else:
            t3 = "P11d"
        r[3] = (t3, A_GREY)
        r[5] = ("P12" if st["assist"] else "P2" if st["explain"] else None, A_ORANGE)
        r[6] = ("P0A" if gst == "WIN" else None, A_YELLOW)
    else:
        r[2] = ("T1", A_TEAL)
        r[3] = ("T2", A_TEAL | a_card(st.get("cand", 0)))   # S3：青绿（候选是设定）；bit7:5 档案卡号
        r[5] = ("T13" if st["assist"] else "T14" if st["explain"] else None, A_ORANGE)
        r[6] = ("T12" if gst == "WIN" else None, A_YELLOW)
    r[7] = ("E2", A_YELLOW) if (not lv and tag == "MIX" and st.get("audible", 1)) else ("E1", A_GREY)
    return {k: v for k, v in r.items() if v[0] is not None}


def home_rows(st):
    r = {}
    if st.get("home", True):
        r[6] = ("H1", A_YELLOW | A_BLINK)
    if st["explain"]:
        r[7] = ("G15", A_WHITE)
    return r


def report_rows(st):
    r = {0: ("P0", A_YELLOW), 1: ("R1", A_WHITE), 2: ("R2a" if st["sdiff"] == 0 else "R2b", A_WHITE),
         3: ("R3", A_WHITE), 4: ("R4" if st["obs_ok"] else "R4b", A_WHITE), 7: ("R6", A_YELLOW)}
    if st["opts"]:
        r[5] = ("R5", A_ORANGE)
    return r
