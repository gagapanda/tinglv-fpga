"""任务11-S8 b13：扩展曲（s13_tunes.py）的示范 / 跟谱进度改按小节显示，在 s12_copy 之上追加两个模板（2026-11-01，Claude）。
  - 原 KD1D / KD1F 显示“第几个音 / 音数”，{RCNT} 只有 5 位（<= 31），扩展曲有 59 / 67 个音，放不下；方案 §2 原想按乐句
    （“第 n / 句数 句”），但“句”不在 A 的 24 px 字集里（加字要改 A 的字形 ROM 并重新构建 A）。改按**小节**：
    {RCNT} = 正在 / 该按的音所在的小节（1 起，第 1 小节含弱起），{CD} = 小节数（14 / 16）。
  - 文案“示范 {RCNT}/{CD}节”“跟谱 {RCNT}/{CD}节”：12 格，L3 行 1（12 格）与 L4（24 格）都放得下；“节”已在字集。
  - 编号接在 b12 之后（126 / 127），旧模板编号与 ROM 前缀不变；sonar_game8 在 b13 一律用新模板（edit_b13_kd.py）。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s12_copy import *  # noqa: F401,F403,E402
import s12_copy as S12  # noqa: E402

PAGE = S12.PAGE
TEMPLATES = copy.deepcopy(S12.TEMPLATES)
_T = {t[0]: t for t in TEMPLATES}


def _like(old, new_id, text, note):
    o = _T[old]
    return (new_id, text, list(o[2]), o[3], "（S8 b13 新，代 %s）" % old, note)


ADD13 = [
    _like("KD1D", "KD1DB", "示范 {RCNT}/{CD}节", "示范进度（b13）：RCNT = 正在发的音所在小节，CD = 小节数"),
    _like("KD1F", "KD1FB", "跟谱 {RCNT}/{CD}节", "跟谱进度（b13）：RCNT = 该按的音所在小节，CD = 小节数"),
]
TEMPLATES += ADD13
B13_TEMPLATES = [a[0] for a in ADD13]
L4_TEMPLATES = list(S12.L4_TEMPLATES)
NEW_IN_S8 = list(S12.NEW_IN_S8) + B13_TEMPLATES
assert len(TEMPLATES) <= 127, len(TEMPLATES)
