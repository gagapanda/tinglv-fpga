"""b13 V-N（2026-11-01，Claude）：B 网表核对，r2 起（文字 ROM 追加了两个模板）。
  python3 -B b13_vn.py [net.v]      # 缺省 ../工程B/build/sonar_b7_pr_net.v
  TEXTROMFULL  u_ui/u_rom 全深度 0..4095 == 本树 sonar_text7.v 的 mem[]（未列出的地址 = 0）；0..2827 == b12 r2 源码 ROM（含空条目 0）
  BRAMSAME_B12 文字 ROM 以外的 BRAM 段（含初值与参数）== b12 r2 网表
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import s7_netlist_check as s7n  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, ".."))
B12 = os.path.normpath(os.path.join(ROOT, "..", "任务11-S8-候选b12"))


def mem_of(p):
    return {int(m.group(1)): int(m.group(2), 16)
            for m in re.finditer(r"mem\[(\d+)\] = 8'h([0-9A-F]{2});", open(p, encoding="utf-8").read())}


def main():
    net = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "工程B", "build", "sonar_b7_pr_net.v")
    secs = s7n.sections(net)
    n, mem = s7n.rom_of(secs, "u_ui/u_rom/", 4096, True)
    rom = mem_of(os.path.join(ROOT, "工程B", "rtl", "sonar_text7.v"))
    old = mem_of(os.path.join(B12, "工程B", "rtl", "sonar_text7.v"))
    bad = sum(1 for a in range(4096) if mem[a] != rom.get(a, 0))
    bad_old = sum(1 for a in range(2828) if mem[a] != old.get(a, 0))
    ok1 = n > 0 and bad == 0 and bad_old == 0 and max(rom) == 2849
    print("TEXTROMFULL: %s (%d sections; 0..4095: %d bytes differ from the source, %d listed bytes, highest %d; 0..2827 vs b12 r2: %d differ)"
          % ("PASS" if ok1 else "FAIL", n, bad, len(rom), max(rom), bad_old))
    base = s7n.sections(os.path.join(B12, "工程B", "logs", "build_b12_r2", "sonar_b7_pr_net.v"))
    key = lambda x: (x[4], x[0], x[1], x[2], x[3])                     # noqa: E731
    is_rom = lambda x: x[4].startswith("u_ui/u_rom/")                  # noqa: E731
    b = {key(x) for x in base if not is_rom(x)}
    a = {key(x) for x in secs if not is_rom(x)}
    ok2 = a == b and len(a) > 0
    print("BRAM sections other than the text ROM: b13 %d, b12 r2 %d; only b13 %d, only b12 %d" % (len(a), len(b), len(a - b), len(b - a)))
    print("BRAMSAME_B12: %s" % ("PASS" if ok2 else "FAIL"))
    print("RESULT: %s" % ("PASS" if ok1 and ok2 else "FAIL"))
    return 0 if ok1 and ok2 else 1


if __name__ == "__main__":
    sys.exit(main())
