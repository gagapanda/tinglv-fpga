"""任务10-S7：文案、律名目标与展板声音节目的唯一来源（gen_s7.py 由此生成 A/B 的字库、模板 ROM、出题表与节目表）。

依据：产品设计讨论-20261028/实施契约-修订2-20261028.md（§1 字节 22/23、§5 节目与轮播、§6 音阶数据）、
      产品整体设计-修订1-20261028.md（§2.1 基准与取整、§2.2 展板、§3 流程）。
以 S4 的文案（s4_copy.py，S6 未改文案）为底：
  字集     S4 的 154 字编码不变（S6 B 配 S7 A 时旧字不移位），新字追加在后
  字段     新增 LNAME（律名，按出题序号调子模板）、AFB（A 实际执行的第二频率）
  新模板   只在 A 报告 S7 字集（字节 23 bit0）时使用；配 S6 A 时 B 仍用 S4 模板（gen_s7 检查同一行两套都放得下）
  A 本地   节目行（媒体页 R 632 / y 94，24 格，A 画，不经链路）
  预留     S8-M 现场采音、S8-R 录音片段用字只进字集（S7 的 A 字库已含，S8 的 B 才用）
"""
import copy
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import s4_copy as S4  # noqa: E402

# ---------------------------------------------------------------- 律名目标（案件一，7 项，宫 = 262 Hz）
GONG = 262
LU = [  # (名, 理论比值分子, 分母)
    ("宫", 1, 1), ("商", 9, 8), ("角", 81, 64), ("徵", 3, 2), ("羽", 27, 16), ("高宫", 2, 1), ("高商", 9, 4)]


def lu_hz(i):
    """先用未取整的理论比值算，再四舍五入到整 Hz（修订 1 §2.1）"""
    _, a, b = LU[i]
    return int(math.floor(GONG * a / b + 0.5))


TARGETS = [lu_hz(i) for i in range(len(LU))]
assert TARGETS == [262, 295, 332, 393, 442, 524, 590], TARGETS

# ---------------------------------------------------------------- 展板声音节目（A 本地，契约 §5）
# 元素：(类型, 声型, fa, fb, 时长码)；类型 0 休止 / 1 单音 / 2 双音（3 录音片段，S8-R 预留）
# 时长码 0 = 0.45 s、1 = 0.5 s、2 = 0.8 s、3 = 持续（只能是一项的唯一元素；轮播到时强制截止）
DUR_S = {0: 0.45, 1: 0.5, 2: 0.8}
FS = 48000
REST = (0, 0, 0, 0, 1)


def run(freqs, model=0):
    return [(1, model, f, 0, 0) for f in freqs] + [REST]


# 世界音阶（展板 4；宫 = 262 Hz 起，单位 Hz；性质如实标注，契约 §6）
SCALES = [
    ("中国五声", "三分损益理论值（《管子·地员》），取整", [262, 295, 332, 393, 442, 524]),
    ("十二平均律", "理论值 262 x 2^(n/12)，大调，取整", [262, 294, 330, 350, 393, 441, 495, 524]),
    ("日本都节", "教材常用的十二平均律近似（0 1 5 7 8 半音），取整", [262, 278, 350, 393, 416, 524]),
    ("印尼 slendro", "Gadjah Mada 研究 28 套甘美兰的平均音程（Polansky 等，Perspectives of New Music "
     "47(1), Winter 2009, pp. 69-110, 第 88 页 Table 9：232.8 / 238.8 / 245.5 / 243.6 / 251.6 音分），"
     "移调到宫 = 262 Hz，取整；不是某套乐器的实测频率", [262, 300, 344, 396, 456, 528]),
    ("阿拉伯 Rast", "二十四平均律的教材近似（含约 350 音分的中立三度），取整", [262, 294, 321, 350, 393, 441, 481, 524]),
]


def _check_scales():
    et = [int(math.floor(GONG * 2 ** (n / 12.0) + 0.5)) for n in (0, 2, 4, 5, 7, 9, 11, 12)]
    assert SCALES[1][2] == et, et
    mi = [int(math.floor(GONG * 2 ** (n / 12.0) + 0.5)) for n in (0, 1, 5, 7, 8, 12)]
    assert SCALES[2][2] == mi, mi
    c, sl = 0.0, [GONG]
    for step in (232.8, 238.8, 245.5, 243.6, 251.6):
        c += step
        sl.append(int(math.floor(GONG * 2 ** (c / 1200.0) + 0.5)))
    assert SCALES[3][2] == sl, sl
    q = [int(math.floor(GONG * 2 ** (n / 24.0) + 0.5)) for n in (0, 4, 7, 10, 14, 18, 21, 24)]
    assert SCALES[4][2] == q, q
    assert SCALES[0][2] == TARGETS[:5] + [TARGETS[5]]


_check_scales()

# 每块展板的节目项（自动：每次来到一项，轮换；手动：依次循环全部节目项）
PROGRAMS = [
    [run(TARGETS[:5])],                                               # 1 律从何来：五声上行 + 0.5 s 休止
    [[(2, 0, 262, 266, 3)]],                                          # 2 校律：262 + 266 Hz 双音（持续）
    [[(1, m, 393, 0, 2) for m in range(4)]],                          # 3 同律四声：徵 393 Hz 四种声型各 0.8 s
    [run(s[2]) for s in SCALES],                                      # 4 律通天下：五种音阶各上行一遍 + 0.5 s 休止
]
# A 本地节目行（24 格，右对齐到 x 632；每项一行）
PLINE_CELLS = 24
PLINE = [
    ["五声上行 宫商角徵羽"],
    ["拍频 262+266 Hz 约4拍/秒"],
    ["同律四声 徵 393 Hz"],
    ["音阶 %d/5 %s" % (i + 1, s[0]) for i, s in enumerate(SCALES)],
]
# 任务11-S8 S8-R：展板 3 的录音片段（项 1..4 = CLIP1..CLIP4.WAV；缺失或格式错误的片段在轮换中跳过）。
# (乐器名, 标称律名序号)；名称跟随实际录音素材（素材定下后改这里并重新生成节目行，不改 RTL）；名称限 2 字，
# 节目行 "录音 古筝 标称 徵 393 Hz" 正好 24 格。
CLIPS = [("竖笛", 3), ("古筝", 3), ("二胡", 3), ("钢琴", 3)]
CLIP_PLINE = ["录音 %s 标称 %s %d Hz" % (n, LU[i][0], TARGETS[i]) for n, i in CLIPS]
# S8-R 预留：录音片段的节目行（字只进字集）
PLINE_RESERVE = ["录音 1/4 竖笛 标称 徵 393 Hz", "古筝", "二胡", "小提琴", "钢琴", "吉他", "琵琶", "笛子", "长笛"]

# ---------------------------------------------------------------- B 文案
FIELDS = list(S4.FIELDS) + [("LNAME", None, "call", None),          # 律名（出题序号 0..6）
                            ("AFB", 4, "num", "1600")]                # A 实际执行的第二频率（双音）
FCODE = {n: 0x03 + i for i, (n, _, _, _) in enumerate(FIELDS)}
assert max(FCODE.values()) <= 0x1F
SUBS = list(S4.SUBS) + [("L%d" % i, LU[i][0]) for i in range(len(LU))]
CALLS = dict(S4.CALLS)
CALLS["LNAME"] = ["L%d" % i for i in range(len(LU))]
K_ACT, K_SET, K_OBS, K_LISTEN, K_HINT, K_ASSIST, K_EXPLAIN, K_DEGR, K_RESULT, K_STATE = (
    S4.K_ACT, S4.K_SET, S4.K_OBS, S4.K_LISTEN, S4.K_HINT, S4.K_ASSIST, S4.K_EXPLAIN, S4.K_DEGR, S4.K_RESULT,
    S4.K_STATE)
CASE = S4.CASE
MEDIA = S4.MEDIA
TEMPLATES = copy.deepcopy(S4.TEMPLATES)
for _t in TEMPLATES:                                   # 媒体页双音：第 3 行用混音谱峰（格中心）
    if _t[0] == "P11c":
        _t[2].append((MEDIA, 3))
# 新模板（A 有 S7 字集时代替括号中的 S4 模板）
ADD = [
    ("H2N", "按确认进入讲解", [("首页", 6)], K_ACT, "（S7 新，代 H2）", "首页选中展板讲解"),
    ("H3AN", "[互动破案]    展板讲解 ", [("首页", 4)], K_ACT, "（S7 新，代 H3A）", "原“媒体展示”改称展板讲解"),
    ("H3BN", " 互动破案    [展板讲解]", [("首页", 4)], K_ACT, "（S7 新，代 H3B）", ""),
    ("M0N", "展板讲解", [(MEDIA, 0)], K_STATE, "（S7 新，代 M0）", "媒体页标题"),
    ("M2S", "当前声音:{AFA} Hz", [(MEDIA, 2)], K_SET, "（S7 新，代 M2）", "A 执行单音（节目元素）；AFA 为设定值"),
    ("M2D", "当前声音:双音 {AFA}+{AFB} Hz", [(MEDIA, 2)], K_SET, "（S7 新）", "A 执行双音"),
    ("M2Z", "当前声音:休止", [(MEDIA, 2)], K_STATE, "（S7 新）", "A 执行节目中的休止（模式 0），不是静音"),
    ("P9N", "完全对齐:{LNAME} {TGT} Hz", [("音高卷宗", 2)], K_RESULT, "（S7 新，代 P9）", "设定差 0；显示律名"),
    ("P10N", "设定差 {DIFF} Hz,通过:{LNAME}", [("音高卷宗", 2)], K_RESULT, "（S7 新，代 P10）", "设定差 ±1"),
    ("P2N", "讲解:目标 {LNAME} {TGT} Hz  设定差 {DIFF} Hz", [("音高卷宗", 5)], K_EXPLAIN, "（S7 新，代 P2）", ""),
    ("P12N", "侦探助手:目标 {LNAME} {TGT} Hz 差 {DIFF} Hz", [("音高卷宗", 5)], K_ASSIST, "（S7 新，代 P12）", ""),
    ("T1N", "基频 {LNAME} {TGT} Hz(案件一)", [("音色卷宗", 2)], K_SET, "（S7 新，代 T1）", ""),
    ("T14N", "讲解:目标 {LNAME} {TGT} Hz  {TNAME}", [("音色卷宗", 5)], K_EXPLAIN, "（S7 新，代 T14）", ""),
    ("R1N", "目标(设定):{LNAME} {TGT} Hz  {TNAME}", [("结案报告", 1)], K_SET, "（S7 新，代 R1）", ""),
]
TEMPLATES += ADD
NEW_IN_S7 = [a[0] for a in ADD]
REPLACES = {"H2N": "H2", "H3AN": "H3A", "H3BN": "H3B", "M0N": "M0", "M2S": "M2", "P9N": "P9", "P10N": "P10",
            "P2N": "P2", "P12N": "P12", "T1N": "T1", "T14N": "T14", "R1N": "R1"}

# S8 预留用字（现场采音页、录音片段；这里只决定 A 字库包含哪些字，模板由 S8 定）
RESERVE = [
    " 互动破案   展板讲解   [现场采音]",
    "现场采音 增益 +30 dB 目标 徵 393 Hz",
    "基频估计 391.6 Hz(估计) 比目标低 1.4 Hz 比目标高",
    "实测判定 校准成功 再试一次 未检测到稳定音高 麦克风无信号 链路断开",
    "听 试听目标  -/+ 换目标  确认 开始/停止实测校律  长按确认 返回",
    "正在试听目标 请对着麦克风吹奏或哼唱 最强峰 录音 标称 按设定参数判定",
] + PLINE_RESERVE

ASTAT = dict(S4.ASTAT)
ASTAT_X, ASTAT_Y, ASTAT_BOX = S4.ASTAT_X, S4.ASTAT_Y, S4.ASTAT_BOX
AMEDIA = dict(S4.AMEDIA)
MA_DIGIT = S4.MA_DIGIT
A_WHITE, A_TEAL, A_ORANGE, A_YELLOW, A_BLINK, A_GREY = (S4.A_WHITE, S4.A_TEAL, S4.A_ORANGE, S4.A_YELLOW,
                                                        S4.A_BLINK, S4.A_GREY)
a_card = S4.a_card
case_rows = S4.case_rows
home_rows = S4.home_rows
media_rows = S4.media_rows
report_rows = S4.report_rows
NEW_IN_S4 = list(S4.NEW_IN_S4)            # gen_s4 的报表沿用这两个名字；S7 新模板见 NEW_IN_S7 / 说明列
REWRITTEN_IN_S4 = list(S4.REWRITTEN_IN_S4)
