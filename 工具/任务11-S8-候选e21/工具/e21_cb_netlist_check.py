#!/usr/bin/env python3
"""e21 C-b 探针网表核对（2026-11-01，Claude）：只核字形 ROM 与节目行 ROM 的实际 RAM 映射与内容，不是完整 V-N。
  python3 -B e21_cb_netlist_check.py [net.v]     # 缺省 ../工程A/build/exhibit_pr_net.v
  GLYPH32K  u_cjk24 mem_lo / mem_hi（各 4096 x 48）、u_ban32（2048 x 64）在 BRAM32K 中逐字 = RTL；16 块全是这两个 ROM
  ASC9K     u_asc24（2304 x 24）在 BRAM9K（EG_PHY_BRAM）中逐字 = RTL，且没有 BRAM32K 段
  PLINE     u_pline（512 x 11）= RTL（章节字格 code < 0x80）
  CHAPROM   u_chap（1024 x 11，e21 初版的章节卡 ROM，网表里有时才核）= RTL
"""
import os
import re
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import e20_netlist_check as E  # noqa: E402

E21 = os.path.normpath(os.path.join(HERE, ".."))
OSD = os.path.join(E21, "工程A", "rtl", "osd")


def exp_of(f, arr, width):
    src = open(os.path.join(OSD, f), encoding="utf-8").read()
    return {int(a): int(v, 16) for a, v in re.findall(r"%s\[(\d+)\] = %d'h([0-9A-F]+);" % (arr, width), src)}


def main():
    net = sys.argv[1] if len(sys.argv) > 1 else os.path.join(E21, "工程A", "build", "exhibit_pr_net.v")
    txt = open(net, encoding="utf-8", errors="replace").read()
    secs32 = [(int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)), m.group(5), m.group(6))
              for m in E.SEC32.finditer(txt)]
    secs = E.sections(net)
    ok = True
    print("net %s (sha256 %s)" % (net, E.sha(net)[:16]))
    gbad, gtot = 0, 0
    for prefix, f, arr, depth, width in (("u_display/u_cjk24/ramread0_", "osd_cjk24_rom.v", "mem_lo", 4096, 48),
                                         ("u_display/u_cjk24/ramread1_", "osd_cjk24_rom.v", "mem_hi", 4096, 48),
                                         ("u_display/u_ban32/", "osd_ban32_rom.v", "mem", 2048, 64)):
        exp = exp_of(f, arr, width)
        n, got = E.rom32_of(secs32, prefix, depth, width)
        bad = sum(1 for a in range(depth) if got[a] != exp.get(a, 0))
        print("  %-28s %s: %d BRAM32K sections, %d listed words, %d of %d words differ" % (prefix, arr, n, len(exp), bad, depth))
        gbad += bad + (n == 0) + (len(exp) == 0)
        gtot += n
    other = sorted({x[4] for x in secs32 if not x[4].startswith(("u_display/u_cjk24/", "u_display/u_ban32/"))})
    ok &= E.r_("GLYPH32K", gbad == 0 and gtot == len(secs32) == 16 and not other,
               " (%d BRAM32K sections; others: %s)" % (len(secs32), other or "none"))
    exp = exp_of("osd_asc24_rom.v", "mem", 24)
    a9 = [x for x in secs if x[4].startswith("u_display/u_asc24/")]
    n, got = E.rom_of(secs, "u_display/u_asc24/", 2304, True)
    bad = sum(1 for a in range(2304) if got[a] != exp.get(a, 0))
    a32 = [x for x in secs32 if x[4].startswith("u_display/u_asc24/")]
    print("  u_display/u_asc24: %d BRAM9K sections (%s), %d listed words, %d of 2304 words differ, BRAM32K sections %d"
          % (n, ", ".join("a%d d%d %dx%d" % (x[0], x[1], x[2], x[3]) for x in a9), len(exp), bad, len(a32)))
    ok &= E.r_("ASC9K", n > 0 and bad == 0 and not a32 and len(exp) > 0, " (%d BRAM9K)" % n)
    p_exp, p_n = E.pline_mem(os.path.join(E21, "工程A", "rtl", "s7", "s7_pline_rom.v"))
    n3, p = E.rom_of(secs, "u_display/u_pline/", 512, True)
    b3 = sum(1 for a in range(512) if p[a] != p_exp[a])
    chap = sum(1 for a in range(512) if (p_exp[a] >> 10) & 1 and not (p_exp[a] >> 8) & 1)
    ok &= E.r_("PLINE", n3 > 0 and b3 == 0 and chap > 0,
               " (%d sections, %d of 512 words differ; %d listed words, %d chapter-glyph cells)" % (n3, b3, p_n, chap))
    # e21 first version: chapter-card ROM (1024 x 11), when present in the netlist
    cpath = os.path.join(E21, "工程A", "rtl", "osd", "e21_chap_rom.v")
    if os.path.exists(cpath) and any(x[4].startswith("u_display/u_chap/") for x in secs):
        src = open(cpath, encoding="utf-8").read()
        c_exp = {a: 0x20 << 1 for a in range(1024)}
        for a, c, l, code, h in re.findall(r"mem\[(\d+)\] = \{1'b([01]), 1'b([01]), 8'h([0-9A-F]{2}), 1'b([01])\};", src):
            c_exp[int(a)] = (int(c) << 10) | (int(l) << 9) | (int(code, 16) << 1) | int(h)
        n4, cq = E.rom_of(secs, "u_display/u_chap/", 1024, True)
        b4 = sum(1 for a in range(1024) if cq[a] != c_exp[a])
        ok &= E.r_("CHAPROM", n4 > 0 and b4 == 0, " (%d sections, %d of 1024 words differ)" % (n4, b4))
    print("RESULT: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
