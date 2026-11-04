"""任务11-S8 结案回顾（成品提升评审 §3.6；统一安排：只在 B 因麦克风修正或采用 O1 而重建时加入）：s8_copy + 1 个模板。

结案报告第 6 行（layout_s4.py：40 / 234，L，40 格）“回顾:{LREV}”，LREV = 按目标律名序号（与 LNAME 相同的 b_lname）
调用子模板 V0..V6。只是知识说明，不改判据、不伪造观测；比值取自 s7_copy.LU（节目表.md 律名目标）。
B 只在 A 报告 A_CAP bit2（A 的字库含回顾用字）时发这一行，所以 b8 配 d17（无新字）时第 6 行为空。
容量（gen_s8rv.py 检查）：模板 98 个（< 100）；子模板 100..123（<= 127）；字段码 0x1A（<= 0x1F）；
中文字 220 + 6（顾 分 损 八 度 不，追加在 S7 字集之后，旧字编码不变）；模板 ROM > 2048 字节 -> 深度 4096。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s8_copy import *  # noqa: F401,F403,E402
import s8_copy as S8  # noqa: E402
import s7_copy as S7  # noqa: E402

# (律名序号 = s7_copy.LU 的顺序；比值用 ASCII，避免全角标点)
REVIEW = [
    "宫 1/1, 三分损益的开始",
    "商 9/8 = 宫 x3/2 x3/4 (损一, 益一)",
    "角 81/64 = 宫起四次损益",
    "徵 3/2 = 宫 x3/2 (三分损一)",
    "羽 27/16 = 商 x3/2 (三分损一)",
    "高宫 2/1 八度; 十二次损益回不到 2/1",
    "高商 9/4 = 商的高八度",
]
assert len(REVIEW) == len(S7.LU) and all(t.startswith(S7.LU[i][0] + " ") for i, t in enumerate(REVIEW))
for _i, (_n, _a, _b) in enumerate(S7.LU):
    assert "%d/%d" % (_a, _b) in REVIEW[_i], (_n, REVIEW[_i])

SUBS = list(S8.SUBS) + [("V%d" % i, t) for i, t in enumerate(REVIEW)]
NEW_SUBS = ["V%d" % i for i in range(len(REVIEW))]
FIELDS = list(S8.FIELDS) + [("LREV", None, "call", None)]          # 结案回顾（目标律名序号）
FCODE = {n: 0x03 + i for i, (n, _, _, _) in enumerate(FIELDS)}
assert max(FCODE.values()) <= 0x1F and all(FCODE[n] == c for n, c in S8.FCODE.items())
CALLS = dict(S8.CALLS)
CALLS["LREV"] = NEW_SUBS
TEMPLATES = copy.deepcopy(S8.TEMPLATES) + [
    ("R7V", "回顾:{LREV}", [("结案报告", 6)], S7.K_EXPLAIN, "（S8 新）",
     "结案回顾：按目标律名查表的律学说明，只在 A_CAP bit2 时发"),
]
NEW_IN_S8 = list(S8.NEW_IN_S8) + ["R7V"]
