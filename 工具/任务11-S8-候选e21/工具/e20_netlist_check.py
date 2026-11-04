"""任务11-S8 e20 V-N（2026-10-31，Claude；由本树 d18_netlist_check.py 复制修改）：
  python -B e20_netlist_check.py a [工程A/logs/build_e20_r1/exhibit_pr_net.v]
与 d18 版的差别只在 A：cjk16（u_display/u_cjk，9K）已删，CJKROMINIT 换成 GLYPH32KINIT：u_display/u_cjk24（mem_lo 4096 x 48 +
mem_hi 2048 x 48）、u_asc24（2304 x 24）、u_ban32（2048 x 64）在 BRAM32K 中的初值 == 工程A/rtl/osd/ 对应 .v 的 mem 赋值；
网表的 BRAM32K 只允许是这三个 ROM（d19 不用 BRAM32K）。其余各项与 d18 版相同。
d18 版原说明：
任务11-S8 d18 V-N（2026-10-31，Claude；由 任务11-S8/工具/s8_netlist_check.py 复制修改，只用于 A）：
  python -B d18_netlist_check.py a [工程A/logs/build_d18_r2/exhibit_pr_net.v]
与主树版的差别：根目录 = 本树；字库期望 = ../任务11-S8-候选b10/生成（249 字，d18 用的字集）；link5_master_a.v 与 S7 比较时
去掉 // 注释行（d18 只改了第 7 行注释：A_CAP 各位的说明）；BRAMSAME 另允许 CJK / 开机卡 ROM 的段变化（内容由
CJKROMINIT / S6ROMINIT 逐字核对）。
原说明：
任务11-S8 V-N：两板 S8 布线后网表与源码连接检查（由 s7_netlist_check.py 改写；基准改为 S7 网表）。

  python -B s8_netlist_check.py a [工程A/build/exhibit_pr_net.v]
  python -B s8_netlist_check.py b [工程B/build/sonar_b7_pr_net.v]
A:
  LINKTAP      源码连接：exhibit_top 中 u_link 的 pcm_sample = 合成器 u_audio 的 pcm_left[23:8]、pcm_valid 同源、
               pcm_src = 合成器的 smp_src（S8 字节 22），HDMI 核的 I_audio_* 取 u_volume 输出，u_volume 输出不接其他实例，
               u_volume 输入 = pcm_left；sonar_synth_roms.v、s6_volume.v、link5_master_a.v 与 S7 逐字节相同
               （sonar_synth.v、hdmi_audio_synth.v 已改：S8_R = 0 / clip_ok = 0000 时与 S7 逐拍相同由 V-PC8 覆盖）。
               网表：链路实例内没有以 u_volume/ 命名的单元或网络。
  CJKROMINIT / ASCIIROMINIT  u_display 字库 == 本树 生成/cjk16.hex、ascii8x16.hex
  S6ROMINIT    u_post/u_txt（2048 x 9，S8 开机卡加长）、u_post/u_gly（4096 x 8）== 工程A/rtl/s6/s6_roms.v 的 mem[]
  PLINEROMINIT u_display/u_pline（512 x 11）== 工程A/rtl/s7/s7_pline_rom.v 的 mem[]
  BRAMSAME     S7 A 网表的 BRAM 段都在且不变，只允许：EDID 读 FIFO 消失（I_edid_read_trig 接 0）、u_post/u_txt 换成
               2048 深；新增段只在 g_clip_fetch$u_clip_fetch/、g_clip$u_clip/、u_scale_line_buffer/、u_post/u_txt/ 下
  DSP          EG_PHY_MULT18 个数（S7 16 个，信息）
B:
  TEXTROMINIT  u_ui/u_rom == 本树 sonar_text7.v 的 mem[]
  BRAMSAME     S7 B 网表的 BRAM 段都在且不变，新增段只在 u_mic_front/、u_pitch/ 下
  SUBLUT       源码：sonar_analyzer4.v 与 mic_sub_lut.vh 的 sub_lut 各项 == ../任务09-S6/证据/G0/g0_lut.hex
FIFO EQN addra、SYNTHROMINIT、DIAGPATHS 用 任务07开发/工具 的原脚本另跑（与 S6 / S7 相同做法）。
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "..", "任务11-S8", "工具"))
import s7_netlist_check as s7n                                                   # noqa: E402

S8 = os.path.normpath(os.path.join(HERE, ".."))
W = os.path.normpath(os.path.join(S8, ".."))
GEN = os.path.join(W, "任务11-S8-候选b10", "生成")
S6 = os.path.join(W, "任务09-S6")
S7 = os.path.join(W, "任务10-S7")
sections, rom_of, hexfile, memfile, pline_mem, sha, r_ = (s7n.sections, s7n.rom_of, s7n.hexfile, s7n.memfile,
                                                          s7n.pline_mem, s7n.sha, s7n.r_)


SEC32 = re.compile(r"// address_offset=(\d+);data_offset=(\d+);depth=(\d+);width=(\d+);[^\n]*\n\s*// (\S+)\n"
                   r"\s*EG_PHY_BRAM32K #\((.*?)\)\s*\n", re.S)


def rom32_of(secs, prefix, size, width):
    """BRAM32K sections (x8 / x16): word a of a section = bits width*a.. of INIT_00..7F (LSB first)"""
    got, n = [0] * size, 0
    for aoff, doff, depth, w, name, params in secs:
        if not name.startswith(prefix):
            continue
        n += 1
        ini = {int(k, 16): int(v, 16) for k, v in re.findall(r"\.INIT_([0-9A-F]{2})\(256'h([0-9A-F]+)\)", params)}
        D = sum(v << (256 * k) for k, v in ini.items())
        for a in range(min(depth, size - aoff)):
            got[aoff + a] |= ((D >> (w * a)) & ((1 << w) - 1)) << doff
    return n, got


def same(base, new):
    k = lambda x: (x[4], x[0], x[1], x[2], x[3])                                 # noqa: E731
    b = {k(x) for x in base}
    n = {k(x) for x in new}
    miss = sorted(x for x in b if x not in n)
    add = sorted(x for x in n if x not in b)
    print("BRAM sections compared: S7 %d, S8 %d; S7 sections missing / changed: %d; unexpected new: %d" %
          (len(b), len(n), len(miss), len(add)))
    for x in miss[:10]:
        print("  missing", x)
    for x in add[:10]:
        print("  new", x)
    return not miss and not add


def main():
    which = sys.argv[1]
    ok = True
    if which == "a":
        net = sys.argv[2] if len(sys.argv) > 2 else os.path.join(S8, "工程A", "build", "exhibit_pr_net.v")
        top = open(os.path.join(S8, "工程A", "rtl", "top", "exhibit_top.v"), encoding="utf-8").read()
        inst = lambda name: top[re.search(r"[ )]%s\(" % name, top).start():][:4000].split(");")[0]   # noqa: E731
        link, hdmi, vol, aud = inst("u_link"), inst("u_hdmi_tx"), inst("u_volume"), inst("u_audio")
        c1 = re.search(r"\.pcm_sample\s*\(pcm_left\[23:8\]\)", link) is not None
        c2 = re.search(r"\.pcm_valid\s*\(pcm_valid\)", link) is not None
        c3 = re.search(r"\.pcm_left\s*\(pcm_left\)", aud) is not None
        c4 = all(re.search(r"\.%s\s*\(%s\)" % (p, w), hdmi) for p, w in
                 (("I_audio_valid", "hv_valid"), ("I_audio_left_data", "hv_left"), ("I_audio_right_data", "hv_right")))
        c5 = all(top.count(w) == 3 for w in ("hv_valid", "hv_left", "hv_right"))      # declaration + u_volume + HDMI core
        c6 = re.search(r"\.pcm_in\s*\(pcm_left\)", vol) is not None
        n_src = len(re.findall(r"\bsmp_src\b", top))
        c7 = (re.search(r"\.pcm_src\s*\(smp_src\)", link) is not None and
              re.search(r"\.smp_src\s*\(smp_src\)", aud) is not None)
        files = [("audio", "sonar_synth_roms.v"), ("s6", "s6_volume.v"), ("link", "link5_master_a.v")]
        def nocmt(p):
            return [ln for ln in open(p, encoding="utf-8").read().split("\n") if not ln.lstrip().startswith("//")]
        same_src = all(nocmt(os.path.join(S8, "工程A", "rtl", d, f)) == nocmt(os.path.join(S7, "工程A", "rtl", d, f))
                       for d, f in files)
        txt = open(net, encoding="utf-8", errors="replace").read()
        nlink = len(re.findall(r"\\u_link/[^\s]*u_volume", txt))
        print("  link pcm_sample = synth pcm_left[23:8]: %s; link pcm_valid = synth: %s; synth pcm_left: %s; "
              "pcm_src = synth smp_src: %s (smp_src named %d times in exhibit_top)" % (c1, c2, c3, c7, n_src))
        print("  HDMI audio = u_volume outputs: %s; volume outputs used only there: %s; volume input = synth pcm_left: %s" %
              (c4, c5, c6))
        print("  synth ROM / volume / link master identical to S7: %s; u_link nets named after u_volume: %d" %
              (same_src, nlink))
        ok &= r_("LINKTAP", c1 and c2 and c3 and c4 and c5 and c6 and c7 and same_src and nlink == 0)
        secs = sections(net)
        secs32 = [(int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)), m.group(5), m.group(6))
                  for m in SEC32.finditer(txt)]
        osd = os.path.join(S8, "工程A", "rtl", "osd")
        gbad, gtot = 0, 0
        for prefix, f, arr, depth, width in (("u_display/u_cjk24/ramread0_", "osd_cjk24_rom.v", "mem_lo", 4096, 48),
                                             ("u_display/u_cjk24/ramread1_", "osd_cjk24_rom.v", "mem_hi", 2048, 48),
                                             ("u_display/u_asc24/", "osd_asc24_rom.v", "mem", 2304, 24),
                                             ("u_display/u_ban32/", "osd_ban32_rom.v", "mem", 2048, 64)):
            src = open(os.path.join(osd, f), encoding="utf-8").read()
            exp = {int(a): int(v, 16) for a, v in re.findall(r"%s\[(\d+)\] = %d'h([0-9A-F]+);" % (arr, width), src)}
            n, got = rom32_of(secs32, prefix, depth, width)
            bad = sum(1 for a in range(depth) if got[a] != exp.get(a, 0))
            print("  %-28s %s %s: %d sections, %d listed words, %d of %d words differ" % (prefix, f, arr, n, len(exp), bad, depth))
            gbad += bad + (n == 0) + (len(exp) == 0)
            gtot += n
        other = sorted({x[4] for x in secs32 if not x[4].startswith(("u_display/u_cjk24/", "u_display/u_asc24/", "u_display/u_ban32/"))})
        ok &= r_("GLYPH32KINIT", gbad == 0 and gtot == len(secs32) == 16 and not other,
                 " (%d BRAM32K sections, all glyph ROMs: %s)" % (len(secs32), not other))
        n, mem = rom_of(secs, "u_display/u_font/", 2048, True)
        exp = hexfile(os.path.join(GEN, "ascii8x16.hex"))
        bad = sum(1 for a, b in zip(mem, exp) if a != b)
        ok &= r_("ASCIIROMINIT", n > 0 and bad == 0 and len(exp) == 2048, " (%d sections, %d bytes differ)" % (n, bad))
        roms = os.path.join(S8, "工程A", "rtl", "s6", "s6_roms.v")
        t_exp, g_exp = memfile(roms, "s6_text_rom", 3), memfile(roms, "s6_glyph_rom", 2)
        n1, t = rom_of(secs, "u_post/u_txt/", 2048)
        n2, g = rom_of(secs, "u_post/u_gly/", 4096)
        b1 = sum(1 for a in range(2048) if t[a] != t_exp.get(a, 0))
        b2 = sum(1 for a in range(4096) if g[a] != g_exp.get(a, 0))
        ok &= r_("S6ROMINIT", n1 > 0 and n2 > 0 and b1 == 0 and b2 == 0,
                 " (text %d sections %d of 2048 words differ, highest listed address %d; glyph %d sections %d bytes differ)"
                 % (n1, b1, max(t_exp), n2, b2))
        p_exp, p_n = pline_mem(os.path.join(S8, "工程A", "rtl", "s7", "s7_pline_rom.v"))
        n3, p = rom_of(secs, "u_display/u_pline/", 512)
        b3 = sum(1 for a in range(512) if p[a] != p_exp[a])
        ok &= r_("PLINEROMINIT", n3 > 0 and b3 == 0,
                 " (%d sections, %d of 512 words differ; %d listed words)" % (n3, b3, p_n))
        base = sections(os.path.join(S7, "工程A", "build", "exhibit_pr_net.v"))
        gone_ok = lambda nm: ("/u_hdmi_edid_wrapper/" in nm or nm.startswith("u_post/u_txt/") or        # noqa: E731
                              nm.startswith("u_display/u_cjk/") or nm.startswith("u_post/u_gly/"))
        new_ok = lambda nm: (nm.startswith("g_clip_fetch$u_clip_fetch/") or "/g_clip$u_clip/" in nm or   # noqa: E731
                             "/u_scale_line_buffer/" in nm or nm.startswith("u_post/u_txt/") or
                             nm.startswith("u_display/u_cjk/") or nm.startswith("u_post/u_gly/"))
        ok &= r_("BRAMSAME", same([x for x in base if not gone_ok(x[4])], [x for x in secs if not new_ok(x[4])]))
        print("info: BRAM sections S7 %d, S8 %d; removed as allowed: %s; new: %s" %
              (len(base), len(secs), sorted({x[4] for x in base if gone_ok(x[4])}),
               sorted({x[4] for x in secs if new_ok(x[4])})))
        nd = len(re.findall(r"\n\s*EG_PHY_MULT18 #\(", txt))
        print("DSP: %d EG_PHY_MULT18 (S7: 16)" % nd)
    else:
        net = sys.argv[2] if len(sys.argv) > 2 else os.path.join(S8, "工程B", "build", "sonar_b7_pr_net.v")
        secs = sections(net)
        n, mem = rom_of(secs, "u_ui/u_rom/", 2048, True)
        rom = {}
        for m in re.finditer(r"mem\[(\d+)\] = 8'h([0-9A-F]{2});",
                             open(os.path.join(S8, "工程B", "rtl", "sonar_text7.v"), encoding="utf-8").read()):
            rom[int(m.group(1))] = int(m.group(2), 16)
        bad = sum(1 for a in range(2048) if mem[a] != rom.get(a, 0))
        ok &= r_("TEXTROMINIT", n > 0 and bad == 0,
                 " (%d sections, %d of 2048 bytes differ; %d listed bytes)" % (n, bad, len(rom)))
        base = sections(os.path.join(S7, "工程B", "build", "sonar_b7_pr_net.v"))
        new_ok = lambda nm: nm.startswith("u_mic_front/") or nm.startswith("u_pitch/")             # noqa: E731
        ok &= r_("BRAMSAME", same(base, [x for x in secs if not new_ok(x[4])]))
        print("info: BRAM sections S7 %d, S8 %d; new: %s" %
              (len(base), len(secs), sorted({x[4] for x in secs if new_ok(x[4])})))
        exp = hexfile(os.path.join(S6, "证据", "G0", "g0_lut.hex"))
        bads = []
        for f in ("sonar_analyzer4.v", "mic_sub_lut.vh"):
            src = open(os.path.join(S8, "工程B", "rtl", f), encoding="utf-8").read()
            lut = {int(a): int(v) for a, v in re.findall(r"8'd(\d+): sub_lut = 7'd(\d+);", src)}
            bads.append(sum(1 for r in range(256) if lut.get(r, 0) != exp[r]))
        ok &= r_("SUBLUT", len(exp) == 256 and bads == [0, 0],
                 " (entries differ: sonar_analyzer4.v %d, mic_sub_lut.vh %d)" % tuple(bads))
        nd = len(re.findall(r"\n\s*EG_PHY_MULT18 #\(", open(net, encoding="utf-8", errors="replace").read()))
        print("DSP: %d EG_PHY_MULT18 (S7: 22)" % nd)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
