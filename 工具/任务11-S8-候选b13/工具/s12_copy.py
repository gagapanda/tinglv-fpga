"""任务11-S8 b12：L4 版式（e20 = d19 + T2，A_CAP bit5）用的模板，在 s9kd_copy 之上追加（2026-10-31，Claude）。

只在 A_CAP bit5（A 是 L4 版式 + 24 px 字形）时由 sonar_game8 换用（按模板编号映射，见 edit_b12.py）；否则与 b11 完全相同。
依据：清晰度方案-20261031/T2试构建/说明.md §2.4、清晰度方案-20261031/说明.md §8.2（估计值用词）。
  - 估计值：峰类带数值时写“约”（观测峰 / 目标峰 / 混音谱峰 / 最强峰 约 x Hz），麦克风基频写“基频估计 x Hz”（不加“约”）；
    无效 / 静音模板不带数值，不变。混音沿用“混音谱峰”，与结案报告第 4 行的 SLAB 子模板同一个词（不另加子模板）。
  - 第 7 行能量标签 4 格：能量 / 拍频。
  - 按键页“两律对照”（第 0 行 24 格）：两律差{DIFF}Hz 每秒{DIFF}拍（两音都是整数 Hz，拍数 = 差，不是估计，不加“约”）。
  - 展板讲解：第 4 行不发（L4 中节目行在 y 428）；按键说明合成第 5 行，B 行缓冲上限 40 格。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s9kd_copy import *  # noqa: F401,F403,E402
import s9kd_copy as KD  # noqa: E402
import s7_copy as S7  # noqa: E402

PAGE = KD.PAGE
TEMPLATES = copy.deepcopy(KD.TEMPLATES)
_T = {t[0]: t for t in TEMPLATES}


def _like(old, new_id, text, note):
    o = _T[old]
    return (new_id, text, list(o[2]), o[3], "（S8 b12 L4 新，代 %s）" % old, note)


ADDL4 = [
    _like("P11", "P11L", "观测峰 约{PEAK} Hz", "单音观测（L4 用词）"),
    _like("P11b", "P11bL", "目标峰 约{PEAK} Hz", "试听目标（L4 用词）"),
    _like("P11c", "P11cL", "混音谱峰 约{PEAK} Hz", "对照混音谱最高格（L4 用词）"),
    _like("MP11R", "MP11RL", "最强峰 约{PEAK} Hz", "录音片段（L4 用词）"),
    _like("MC3", "MC3L", "基频估计 {PEAK} Hz", "麦克风基频估计（L4 用词，不加“约”）"),
    _like("R4", "R4L", "设定差 {SDIFF} Hz  {SLAB} 约{SPEAK} Hz", "结案报告第 4 行（L4 用词）"),
    _like("E1", "E1L", "能量", "第 7 行能量标签（L4 4 格）"),
    _like("E2", "E2L", "拍频", "第 7 行拍频能量标签（L4 4 格）"),
    _like("KP0C", "KP0CL", "两律差{DIFF}Hz 每秒{DIFF}拍", "两律对照（L4 第 0 行 24 格）"),
    ("M5L", "-/+:换图 听:轮播 确认:频谱 长按确认:返回", [("媒体展示", 5)], S7.K_ACT, "（S8 b12 L4 新，代 M4 + M5）",
     "展板讲解按键说明（L4 第 5 行，第 4 行不发）"),
]
TEMPLATES += ADDL4
L4_TEMPLATES = [a[0] for a in ADDL4]
# L4 mapping of sonar_game8 (old template -> L4 template; None = row not sent)
L4_MAP = {"P11": "P11L", "P11b": "P11bL", "P11c": "P11cL", "MP11R": "MP11RL", "MC3": "MC3L", "R4": "R4L",
          "E1": "E1L", "E2": "E2L", "KP0C": "KP0CL", "M4": None, "M5": "M5L"}
NEW_IN_S8 = list(KD.NEW_IN_S8) + L4_TEMPLATES
assert len(TEMPLATES) <= 127, len(TEMPLATES)
