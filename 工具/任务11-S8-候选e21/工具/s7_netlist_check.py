"""任务10-S7 V-N：两板 S7 布线后网表与源码连接检查（由 S6 的 s6_netlist_check.py 改写；基准改为 S6 网表）。

  python -B s7_netlist_check.py a [工程A/build/exhibit_pr_net.v]
  python -B s7_netlist_check.py b [工程B/build/sonar_b7_pr_net.v]
A:
  LINKTAP      源码连接：exhibit_top 中 u_link 的 pcm_sample = 合成器 u_audio 的 pcm_left[23:8]、pcm_src = 8'h00，
               HDMI 核的 I_audio_* 取 u_volume 输出，u_volume 输出不接其他实例；hdmi_audio_synth.v、sonar_synth.v、
               sonar_synth_roms.v、s6_volume.v 与 S6 冻结文件逐字节相同（link5_master_a.v 已改，由 V-L7 锁步覆盖）。
               网表：链路实例内没有以 u_volume/ 命名的单元或网络。
  CJKROMINIT / ASCIIROMINIT  u_display 字库 == 本树 生成/cjk16.hex、ascii8x16.hex（gen_s7 字集）
  S6ROMINIT    u_post/u_txt（1024 x 9）、u_post/u_gly（4096 x 8）== 工程A/rtl/s6/s6_roms.v 的 mem[]
  PLINEROMINIT u_display/u_pline（512 x 11）== 工程A/rtl/s7/s7_pline_rom.v 的 mem[]（未列出的字 = 默认空格）
  BRAMSAME     S6 A 网表的全部 BRAM 段名称、地址 / 数据偏移、深度、宽度不变；新增段只在 u_display/u_pline/ 下
  DSP          EG_PHY_MULT18 个数（S6 16 个）
B:
  TEXTROMINIT  u_ui/u_rom == 本树 sonar_text7.v 的 mem[]
  BRAMSAME     S6 B 网表的全部 BRAM 段都在且不变，没有新增段
  SUBLUT       源码：sonar_analyzer4 的 sub_lut 各项 == ../任务09-S6/证据/G0/g0_lut.hex；sonar_analyzer4.v 与 S6 相同
FIFO EQN addra、SYNTHROMINIT、DIAGPATHS 用 任务07开发/工具 的原脚本另跑（与 S6 相同做法）。
"""
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
S7 = os.path.normpath(os.path.join(HERE, ".."))
W = os.path.normpath(os.path.join(S7, ".."))
S6 = os.path.join(W, "任务09-S6")
SEC = re.compile(r"// address_offset=(\d+);data_offset=(\d+);depth=(\d+);width=(\d+);[^\n]*\n\s*// (\S+)\n"
                 r"\s*EG_PHY_BRAM #\((.*?)\)\s*\n", re.S)


def sections(path):
    return [(int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)), m.group(5), m.group(6))
            for m in SEC.finditer(open(path, encoding="utf-8", errors="replace").read())]


def rom_of(secs, prefix, size, quiet=False):
    got, n = {}, 0
    for aoff, doff, depth, width, name, params in secs:
        if not name.startswith(prefix):
            continue
        n += 1
        ini = {int(k, 16): int(v, 16) for k, v in re.findall(r"\.INIT_([0-9A-F]{2})\(256'h([0-9A-F]+)\)", params)}
        D = sum(v << (256 * k) for k, v in ini.items())
        if width == 9:
            # x9 mode: 8 data bits per word in INIT_xx, the 9th bit in INITP_xx (one bit per word)
            inp = {int(k, 16): int(v, 16) for k, v in re.findall(r"\.INITP_([0-9A-F]{2})\(256'h([0-9A-F]+)\)", params)}
            DP = sum(v << (256 * k) for k, v in inp.items())
            for a in range(depth):
                w = ((D >> (8 * a)) & 0xFF) | (((DP >> a) & 1) << 8)
                got[aoff + a] = got.get(aoff + a, 0) | (w << doff)
        elif 9 < width <= 18:
            # x18 mode (as 任务07开发/工具/check_synth_rom_init.py): 9-bit unit u = {INITP bit u, INIT byte u},
            # word a = unit 2a (bits 8..0) | unit 2a+1 (bits 17..9); the section uses the low `width` bits
            inp = {int(k, 16): int(v, 16) for k, v in re.findall(r"\.INITP_([0-9A-F]{2})\(256'h([0-9A-F]+)\)", params)}
            DP = sum(v << (256 * k) for k, v in inp.items())
            unit = lambda u: ((D >> (8 * u)) & 0xFF) | (((DP >> u) & 1) << 8)          # noqa: E731
            for a in range(depth):
                w = (unit(2 * a) | (unit(2 * a + 1) << 9)) & ((1 << width) - 1)
                got[aoff + a] = got.get(aoff + a, 0) | (w << doff)
        else:
            for a in range(depth):
                got[aoff + a] = got.get(aoff + a, 0) | (((D >> (width * a)) & ((1 << width) - 1)) << doff)
        if not quiet:
            print("  %-44s addr %4d data_offset %d width %d depth %d" % (name, aoff, doff, width, depth))
    return n, [got.get(a, 0) for a in range(size)]


def hexfile(p):
    return [int(x, 16) for x in open(p, encoding="utf-8") if x.strip() and not x.startswith("//")]


def memfile(path, module, width_hex):
    s = open(path, encoding="utf-8").read()
    s = s[s.index("module %s" % module):]
    s = s[:s.index("endmodule")]
    return {int(a): int(v, 16) for a, v in re.findall(r"mem\[(\d+)\] = \d+'h([0-9A-F]{%d});" % width_hex, s)}


def pline_mem(path):
    # mem[a] = {cjk, lib, 8'hXX, half}; default {2'b00, 8'h20, 1'b0}
    s = open(path, encoding="utf-8").read()
    m = {a: 0x20 << 1 for a in range(512)}
    n = 0
    for a, c, l, code, h in re.findall(r"mem\[(\d+)\] = \{1'b([01]), 1'b([01]), 8'h([0-9A-F]{2}), 1'b([01])\};", s):
        m[int(a)] = (int(c) << 10) | (int(l) << 9) | (int(code, 16) << 1) | int(h)
        n += 1
    assert "mem[i] = {2'b00, 8'h20, 1'b0};" in s and n > 20, n
    return [m[a] for a in range(512)], n


def same(base, new, ignore_new):
    k = lambda x: (x[4], x[0], x[1], x[2], x[3])                                 # noqa: E731
    b = {k(x) for x in base}
    n = {k(x) for x in new}
    miss = sorted(x for x in b if x not in n)
    add = sorted(x for x in n if x not in b and not ignore_new(x[0]))
    print("BRAM sections: S6 %d, S7 %d; S6 sections missing / changed: %d; unexpected new: %d" %
          (len(b), len(n), len(miss), len(add)))
    for x in miss[:10]:
        print("  missing", x)
    for x in add[:10]:
        print("  new", x)
    return not miss and not add


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def r_(name, cond, extra=""):
    print("%s: %s%s" % (name, "PASS" if cond else "FAIL", extra))
    return cond


def main():
    which = sys.argv[1]
    ok = True
    if which == "a":
        net = sys.argv[2] if len(sys.argv) > 2 else os.path.join(S7, "工程A", "build", "exhibit_pr_net.v")
        top = open(os.path.join(S7, "工程A", "rtl", "top", "exhibit_top.v"), encoding="utf-8").read()
        inst = lambda name: top[re.search(r"[ )]%s\(" % name, top).start():][:4000].split(");")[0]   # noqa: E731
        link, hdmi, vol = inst("u_link"), inst("u_hdmi_tx"), inst("u_volume")
        c1 = re.search(r"\.pcm_sample\s*\(pcm_left\[23:8\]\)", link) is not None
        c2 = re.search(r"\.pcm_valid\s*\(pcm_valid\)", link) is not None
        c3 = re.search(r"\.pcm_left\s*\(pcm_left\)", inst("u_audio")) is not None
        c4 = all(re.search(r"\.%s\s*\(%s\)" % (p, w), hdmi) for p, w in
                 (("I_audio_valid", "hv_valid"), ("I_audio_left_data", "hv_left"), ("I_audio_right_data", "hv_right")))
        c5 = all(top.count(w) == 3 for w in ("hv_valid", "hv_left", "hv_right"))      # declaration + u_volume + HDMI core
        c6 = re.search(r"\.pcm_in\s*\(pcm_left\)", vol) is not None
        c7 = re.search(r"\.pcm_src\s*\(8'h00\)", link) is not None
        files = [("audio", "hdmi_audio_synth.v"), ("audio", "sonar_synth.v"), ("audio", "sonar_synth_roms.v"),
                 ("s6", "s6_volume.v")]
        same_src = all(sha(os.path.join(S7, "工程A", "rtl", d, f)) == sha(os.path.join(S6, "工程A", "rtl", d, f))
                       for d, f in files)
        txt = open(net, encoding="utf-8", errors="replace").read()
        nlink = len(re.findall(r"\\u_link/[^\s]*u_volume", txt))
        print("  link pcm_sample = synth pcm_left[23:8]: %s; link pcm_valid = synth: %s; synth pcm_left: %s; pcm_src 00: %s" %
              (c1, c2, c3, c7))
        print("  HDMI audio = u_volume outputs: %s; volume outputs used only there: %s; volume input = synth pcm_left: %s" %
              (c4, c5, c6))
        print("  synth / volume sources identical to S6: %s; u_link nets named after u_volume: %d" % (same_src, nlink))
        ok &= r_("LINKTAP", c1 and c2 and c3 and c4 and c5 and c6 and c7 and same_src and nlink == 0)
        secs = sections(net)
        n, mem = rom_of(secs, "u_display/u_cjk/", 8192, True)
        exp = hexfile(os.path.join(S7, "生成", "cjk16.hex"))
        bad = sum(1 for a, b in zip(mem, exp) if a != b)
        ok &= r_("CJKROMINIT", n > 0 and bad == 0 and len(exp) == 8192, " (%d sections, %d bytes differ)" % (n, bad))
        n, mem = rom_of(secs, "u_display/u_font/", 2048, True)
        exp = hexfile(os.path.join(S7, "生成", "ascii8x16.hex"))
        bad = sum(1 for a, b in zip(mem, exp) if a != b)
        ok &= r_("ASCIIROMINIT", n > 0 and bad == 0 and len(exp) == 2048, " (%d sections, %d bytes differ)" % (n, bad))
        roms = os.path.join(S7, "工程A", "rtl", "s6", "s6_roms.v")
        t_exp, g_exp = memfile(roms, "s6_text_rom", 3), memfile(roms, "s6_glyph_rom", 2)
        n1, t = rom_of(secs, "u_post/u_txt/", 1024)
        n2, g = rom_of(secs, "u_post/u_gly/", 4096)
        b1 = sum(1 for a in range(1024) if t[a] != t_exp.get(a, 0))
        b2 = sum(1 for a in range(4096) if g[a] != g_exp.get(a, 0))
        ok &= r_("S6ROMINIT", n1 > 0 and n2 > 0 and b1 == 0 and b2 == 0,
                 " (text %d sections %d words differ, glyph %d sections %d bytes differ)" % (n1, b1, n2, b2))
        p_exp, p_n = pline_mem(os.path.join(S7, "工程A", "rtl", "s7", "s7_pline_rom.v"))
        n3, p = rom_of(secs, "u_display/u_pline/", 512)
        b3 = sum(1 for a in range(512) if p[a] != p_exp[a])
        ok &= r_("PLINEROMINIT", n3 > 0 and b3 == 0,
                 " (%d sections, %d of 512 words differ; %d listed words)" % (n3, b3, p_n))
        base = sections(os.path.join(S6, "工程A", "build", "exhibit_pr_net.v"))
        names = {x[4] for x in secs}
        ok &= r_("BRAMSAME", same(base, secs, lambda nm: nm.startswith("u_display/u_pline/")))
        print("info: BRAM sections S6 %d, S7 %d (new under u_display/u_pline/: %s)" %
              (len(base), len(secs), sorted(nm for nm in names if nm.startswith("u_display/u_pline/"))))
        nd = len(re.findall(r"\n\s*EG_PHY_MULT18 #\(", txt))
        print("DSP: %d EG_PHY_MULT18 (S6: 16)" % nd)
    else:
        net = sys.argv[2] if len(sys.argv) > 2 else os.path.join(S7, "工程B", "build", "sonar_b7_pr_net.v")
        secs = sections(net)
        n, mem = rom_of(secs, "u_ui/u_rom/", 2048, True)
        rom = {}
        for m in re.finditer(r"mem\[(\d+)\] = 8'h([0-9A-F]{2});", open(os.path.join(S7, "工程B", "rtl", "sonar_text7.v"),
                                                                     encoding="utf-8").read()):
            rom[int(m.group(1))] = int(m.group(2), 16)
        bad = sum(1 for a in range(2048) if mem[a] != rom.get(a, 0))
        ok &= r_("TEXTROMINIT", n > 0 and bad == 0, " (%d sections, %d of 2048 bytes differ)" % (n, bad))
        base = sections(os.path.join(S6, "工程B", "build", "sonar_b7_pr_net.v"))
        ok &= r_("BRAMSAME", same(base, secs, lambda nm: False))
        a4 = os.path.join(S7, "工程B", "rtl", "sonar_analyzer4.v")
        src = open(a4, encoding="utf-8").read()
        lut = {int(a): int(v) for a, v in re.findall(r"8'd(\d+): sub_lut = 7'd(\d+);", src)}
        exp = hexfile(os.path.join(S6, "证据", "G0", "g0_lut.hex"))
        bad = sum(1 for r in range(256) if lut.get(r, 0) != exp[r])
        s6same = sha(a4) == sha(os.path.join(S6, "工程B", "rtl", "sonar_analyzer4.v"))
        ok &= r_("SUBLUT", bad == 0 and len(exp) == 256 and s6same,
                 " (%d entries differ; sonar_analyzer4.v identical to S6: %s)" % (bad, s6same))
        nd = len(re.findall(r"\n\s*EG_PHY_MULT18 #\(", open(net, encoding="utf-8", errors="replace").read()))
        print("DSP: %d EG_PHY_MULT18 (S6: 22)" % nd)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
