"""任务11-S8 最终 B（2026-11-01 晚，Claude）：只用 gen_b13.write_tunes() 把 kd_tunes.vh 写进干净目录 工程B_final/rtl
（s13_tunes.TRIAL = False，来源已锁定）。不跑 gen_b13 的其余部分（模板 ROM 已在 b13 r2 生成，只运行一次）。
  python3 -B gen_b13_final_tunes.py    -> ../工程B_final/rtl/kd_tunes.vh；核对：与 b13 r2 快照只差文件头第 2 行
"""
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_b13 as GB  # noqa: E402

if GB.TU.TRIAL:
    sys.exit("gen_b13_final_tunes: s13_tunes still TRIAL")
OUT = os.path.normpath(os.path.join(HERE, "..", "工程B_final", "rtl"))
OLD = os.path.normpath(os.path.join(HERE, "..", "工程B", "rtl", "kd_tunes.vh"))
GB.B_RTL = OUT
GB.write_tunes()
a = open(OLD, encoding="utf-8").read().split("\n")
b = open(os.path.join(OUT, "kd_tunes.vh"), encoding="utf-8").read().split("\n")
diff = [i for i in range(max(len(a), len(b))) if i >= len(a) or i >= len(b) or a[i] != b[i]]
print("kd_tunes.vh lines %d / %d, differing lines %s" % (len(a), len(b), [i + 1 for i in diff]))
print("  new line 2:", b[1])
print("RESULT:", "PASS" if diff == [1] and len(a) == len(b) else "FAIL")
