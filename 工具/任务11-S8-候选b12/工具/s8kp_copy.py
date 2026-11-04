"""任务11-S8 按键弹奏页（诊断/S8按键矩阵-20261030/说明.md §6；b8 才有）：s8rv_copy + 5 个模板。

页面 G_KEY 用音高卷宗的行表（与现场采音页同一张图 2、窄档谱），行：
  0  KP0P / KP0E / KP0C      律制：三分损益 / 十二平均律 / 对照（对照行带两律差与拍数，DIFF = 三分损益 - 平均律，0..3 Hz）
  2  M2S / M2D / M2Z（复用）  A 实际执行的声音：单音 / 双音 / 休止（AFA / AFB = A 报告的执行频率，不是 B 的请求）
  3  P11 / P11c / P11d / P11f（复用）  观测峰（单音为分格内估计，双音为格中心）
  4  KP4M                    读到三个及以上按键（鬼键）：最多同时按两个键
  5  KP5                     按键说明
  7  E1 / E2（复用）          短时能量 / 双音时拍频能量
复用的模板只在 placement 里加上音高卷宗那一行（媒体页行 2 与音高卷宗行 2 同几何，layout_s4.MEDIA_ROWS）。
B 只在 A 报告 A_CAP bit3（A 的字库含弹奏页用字）时才让首页的音键进入本页，所以 b8 配 d17 时首页音键不起作用。
容量（gen_s8kp.py 检查）：模板 103 个，子模板 24 个改从 104 编号（104..127，7 位编号用满）；字段码不变；
中文字 226 + 8（由 弹 制 两 每 多 个 发），<= 256；模板 ROM 追加在 rv ROM 之后（rv 的字节是前缀）。
示范 / 屏上跟谱不做（编号空间已满；照谱弹奏用纸质简谱卡，见 实物稿）。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s8rv_copy import *  # noqa: F401,F403,E402
import s8rv_copy as RV  # noqa: E402
import s8_copy as S8  # noqa: E402
import s7_copy as S7  # noqa: E402

PAGE = S8.PAGE                                         # 音高卷宗
SUBS = list(RV.SUBS)
NEW_SUBS = list(RV.NEW_SUBS)
FIELDS = list(RV.FIELDS)
FCODE = dict(RV.FCODE)
CALLS = dict(RV.CALLS)
SUB_BASE = 104

# 本机两套律制（宫 = 262 Hz；键 S1..S12 = 5̣ 6̣ 1 2 3 5 6 1̇ 2̇ 3̇ 5̇ 6̇）
KP_DEG = [(5, -1), (6, -1), (1, 0), (2, 0), (3, 0), (5, 0), (6, 0), (1, 1), (2, 1), (3, 1), (5, 1), (6, 1)]
PYTH_RATIO = {1: (1, 1), 2: (9, 8), 3: (81, 64), 5: (3, 2), 6: (27, 16)}
ET_SEMI = {1: 0, 2: 2, 3: 4, 5: 7, 6: 9}


def _round(x):
    return int(x + 0.5)


KP_PYTH = [_round(S7.GONG * PYTH_RATIO[d][0] / PYTH_RATIO[d][1] * 2.0 ** o) for d, o in KP_DEG]
KP_ET = [_round(S7.GONG * 2.0 ** ((ET_SEMI[d] + 12 * o) / 12.0)) for d, o in KP_DEG]
assert KP_PYTH == [197, 221, 262, 295, 332, 393, 442, 524, 590, 663, 786, 884], KP_PYTH
assert KP_ET == [196, 220, 262, 294, 330, 393, 441, 524, 588, 660, 785, 881], KP_ET
assert all(100 <= f <= 1600 for f in KP_PYTH + KP_ET) and all(0 <= p - e <= 3 for p, e in zip(KP_PYTH, KP_ET))

TEMPLATES = copy.deepcopy(RV.TEMPLATES)
for _t in TEMPLATES:                                   # P11 / P11c / P11d / P11f 本来就用在音高卷宗行 3
    if _t[0] in ("M2S", "M2D", "M2Z"):
        assert (PAGE, 2) not in _t[2]
        _t[2].append((PAGE, 2))
ADDKP = [
    ("KP0P", "自由弹奏 三分损益", [(PAGE, 0)], S7.K_STATE, "（S8 新）", "弹奏页：律制 = 三分损益（默认）"),
    ("KP0E", "自由弹奏 十二平均律", [(PAGE, 0)], S7.K_STATE, "（S8 新）", "弹奏页：律制 = 十二平均律"),
    ("KP0C", "两律对照 差{DIFF}Hz 每秒约{DIFF}拍", [(PAGE, 0)], S7.K_EXPLAIN, "（S8 新）",
     "弹奏页对照：同一个音两种律制同时响；DIFF = 三分损益 - 平均律（0..3 Hz）"),
    ("KP4M", "最多同时按两个键", [(PAGE, 4)], S7.K_HINT, "（S8 新）", "读到三个及以上按键（鬼键作废）"),
    ("KP5", "按住音键发声  S13 换律制  长按确认 返回", [(PAGE, 5)], S7.K_ACT, "（S8 新）", "弹奏页按键"),
]
TEMPLATES += ADDKP
NEW_TEMPLATES = [a[0] for a in ADDKP]
NEW_IN_S8 = list(RV.NEW_IN_S8) + NEW_TEMPLATES
