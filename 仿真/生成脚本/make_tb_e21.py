#!/usr/bin/env python3
"""任务11-S8 e21 像素验证 tb_e21（2026-11-01 晚，Claude；契约 §5 “tb_e21（像素）”）= e20 的 tb_e20（PASS，c11647e9…）
+ e21 显示核的改动，参照模型按文案独立生成，激励 = T2 激励（逐字节相同的前缀）+ e21 尾段。
  python3 -B 工具/make_tb_e21.py      -> sim/t2e21/（tb_e21.v、tb_e21_tab.vh、tb_osd4_tab.vh、tb_t2_tab.vh、run_e21.sh、data/）
  DDIM=2 LOG=e21d2 ./run_e21.sh；DDIM=1 LOG=e21d1 ./run_e21.sh（契约：两档 DATA_DIM 各一次）

来源（只读，核对 SHA 后才生成）：
  - 任务11-S8-候选e20/sim/t2e20/tb_e20.v（c11647e9…，e20 tb_e20 PASS 的那一份）、data/ascii8x16.hex；
  - 清晰度方案-20261031/T2试构建/工具/make_tb_t2.py（200f07a3…）：在本脚本里改输出目录后执行，生成的激励前缀必须与
    T2 的 osd4_stim.hex（751d8ab2…）逐字节相同，再接 e21 尾段；
  - 本树 sim/data/cjk24.hex（8192 行，含章节字）/ asc24.hex / ban32.hex、sim/tb_t2_tab.vh（gen_e20 生成）、
    生成/章节字.txt、工具/gen_e21_cb.py 的文案（CARDS、PLINE）、工程A/rtl/s7/s7_pline_rom.v（只用来生成“RTL 表”，
    与文案表逐格比较）。

e21 改动与模型（模型的几何、颜色、段范围都由文案和契约 / 方案的规格独立算出，不抄 RTL 的表）：
  1. MK_N 18：缓动表 smoothstep 19 项；mk_closed / mk_opened 在第 18 帧。
  2. 汉字 ROM 8192 行：A 本地格 cjk 且 code < 0x80 = 章节字 g = 256 + code。
  3. 节目行：第 1..6 行换成 e21 文案；逐段点亮：第 0 行（五声上行 宫商角徵羽）当前律名按五行色，其余格压暗 5A5446，
     段 5..7 = 全部压暗；第 1 行（先听262 再听266 一起听）按空格分三段，段 >= 2 = 第三段；其他行不分段（象牙色）。
     段的格范围由文案的格位置算（宫商角徵羽各占 2 格）。seq_prog / seq_seg 只在媒体帧推进，按 SEG_LIST 的顺序。
  4. 章节卡：cc_on 且 mk_mode = 2 的帧，第 0 行 y 150..173 古铜 E0B868，第 1 行 y 300..323 象牙 F2E8D0，按格数居中
     （x0 = 320 - 6 n）；cc_fb = 第 1 行换成卡 7（灰 909090）；卡 4 / 5 的第 1 行只在 s5_code = 3 时画。叠在全遮的
     卷帘上（混合规则同 UI 字）。尾段让 UI 页（图 4 行表，第 0 / 1 / 5 行与章节卡行重叠）在全遮帧里保持有效。
  5. 数据区压暗 DATA_DIM：UI 帧的数据窗口 / 能量带 62.5 %（2）/ 50 %（1）/ 25 %（0）；文字框仍 25 %。
  6. 柱暗边（DATA_DIM != 0）：柱右侧一列与柱顶上方 2 行压到 25 %（维护帧也有）。
  7. 结案面板：rp_on（UI 帧、非媒体页、图 4）时 x 36..603 / y 112..367 压到 12.5 %，2 px 古铜边 B08040。
  rp_on 按顶层的式子由 DUT 输出给出（ui_valid && !ui_media && play_index == 3；这里没有第 5 图位）。
r2（sim/t2e21/e21d2_r1_复核.md，工具/edit_tb_e21_r2.py）：REF 的图位映射分时钟取——解行头时取该行所属页的媒体标志，
  换帧时取从这一帧起显示的页的媒体标志，其余时钟照 r1。r1 在“前台媒体页、后台普通页”（尾段第 141 帧，e21 首次出现）
  时让 REF 按图 1 的行表检查第 3 图的行，ui_err 与行长从此不同。
r3（sim/t2e21/e21d2_r2_复核.md，工具/edit_tb_e21_r3.py）：只改激励。op 11（章节卡）等到源端第 240 行才生效，
  避开帧首锁存的竞争（r2 卡 1 / 3 一次也没锁存到）；尾段加 28 帧节目行不被遮的媒体页，覆盖整个 SEG_LIST。
"""
import hashlib
import os
import re
import shutil
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(ROOT, ".."))
E20T = os.path.join(WORK, "任务11-S8-候选e20", "sim", "t2e20")
T2T = os.path.join(WORK, "清晰度方案-20261031", "T2试构建")
OUT = os.path.join(ROOT, "sim", "t2e21")
SHA = {os.path.join(E20T, "tb_e20.v"): "c11647e94d1f21af764c",
       os.path.join(T2T, "工具", "make_tb_t2.py"): "200f07a3d0815d1c7e73",
       os.path.join(T2T, "sim", "data", "osd4_stim.hex"): "751d8ab2bc10caa5cdf5"}
SEG_LIST = [(0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (1, 2), (0, 3), (1, 3), (0, 4), (0, 5),
            (2, 0), (3, 0), (4, 0), (5, 0), (6, 0), (0, 7), (7, 0), (12, 0)]


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def rep(s, a, b, what, n=1):
    if s.count(a) != n:
        sys.exit("make_tb_e21: %d matches (expected %d) for %s" % (s.count(a), n, what))
    return s.replace(a, b)


# ---------------------------------------------------------------- stimulus: T2 make_tb_t2.py + e21 tail
TAIL = r'''
# ---- e21 tail (任务11-S8-候选e21/工具/make_tb_e21.py): report page on picture 3 (rows 0 / 1 / 5 overlap the chapter
# lines), full close (18 frames), covered frames with every chapter card (fallback, s5_code), full open (18 frames)
def e21_cc(on, card, fb=0, s5=0):
    op(0x11, (on << 7) | (fb << 6) | (s5 << 4) | card)
wait_frame(141)
op(0x03, 3)
live(); energy_burst(3)
page(3, {0: (enc("破案!破案!破案!"), A_Y), 1: (enc("目标:徵 393 Hz 齿音源 案件一 案件二"), A_W),
         2: (enc("案件一 0:52 1次 完全对齐"), A_W), 3: (enc("案件二 1:10 2次"), A_W), 4: (enc("观测峰 约393.0 Hz"), A_W),
         5: (enc("讲解模式 OK 讲解模式 OK 链路正常"), A_O), 6: (enc("回顾:徵=宫x3/2(三分损一)"), A_T),
         7: (enc("按确认再次开始  18"), A_Y)}, layers=0x27, marker=20)
wait_frame(142)
live(); energy_burst(3); keepalive()
wait_frame(143)
op(0x08, 4)
op(0x0D, 1)
for n in range(144, 162):
    wait_frame(n)
    live(); energy_burst(3); keepalive()
wait_frame(162)
op(0x0D, 2)
CC = [(1, 0, 0, 1), (1, 1, 0, 1), (1, 2, 0, 0), (1, 3, 0, 0), (1, 4, 0, 1), (1, 4, 0, 3), (1, 5, 0, 3), (1, 5, 0, 2),
      (1, 6, 0, 0), (1, 6, 1, 0), (1, 2, 1, 1), (1, 7, 0, 0), (0, 0, 0, 0)]
for i, (on, card, fb, s5) in enumerate(CC):
    if i:
        wait_frame(162 + i)
    live(); energy_burst(3); keepalive()
    if 162 + i == 172:                                         # a new page on picture 1 while covered (no overlap there)
        op(0x03, 1)
        page(1, case1_rows(T), layers=0x27, marker=20)
    e21_cc(on, card, fb, s5)                                   # r3: applies at source line 240, shown from the next frame
wait_frame(175)
op(0x0D, 3)
e21_cc(0, 0)
for n in range(176, 194):
    wait_frame(n)
    live(); energy_burst(3); keepalive()
wait_frame(194)
op(0x0D, 0)
op(0x08, 0)
live(); energy_burst(3); keepalive()
# r3: media page with rows 0 / 5 only (= frame 136): the program line is not covered; 28 frames for the whole SEG_LIST
wait_frame(196)
op(0x10, 2)                                                # e24: the media tail on picture 2 (instrument card frames)
live(cfg=2); energy_burst(3)
page(None, {0: (enc("展板讲解"), A_W), 5: (enc("-/+ 换图  听 自动  确认 频谱  长按确认 返回"), A_W)}, layers=0x00, flags=0x03)
for n in range(197, 224):
    wait_frame(n)
    live(cfg=2); energy_burst(3); keepalive(0x03)
wait_frame(224)
op(0xFF)
N_FRAMES = 225
'''


def make_stim(chap):
    p = os.path.join(T2T, "工具", "make_tb_t2.py")
    s = open(p, encoding="utf-8").read()
    s = rep(s, 'SIM = os.path.join(T2, "sim")', "SIM = %r" % OUT, "SIM")
    s = rep(s, "op(0xFF)\nN_FRAMES = 142\n", "STIM_T2_END = len(out)\n" + TAIL, "end")
    # chapter glyphs (e21 C-b) for the e21 program-line rows: cell {1, 0, code, half}
    s = rep(s, "def cellify(t):\n    o = []\n    for ch in t:\n        if ord(ch) >= 0x80:\n            lib, c = CODE10[ch]\n",
            "def cellify(t):\n    o = []\n    for ch in t:\n        if ord(ch) >= 0x80:\n            lib, c = CODE10[ch] if ch in CODE10 else (0, CHAP21[ch])\n",
            "cellify")
    s = rep(s, "for _k, _t in enumerate(S7.CLIP_PLINE):\n    pl_rows[3 + _k] = _t\n",
            "for _k, _t in enumerate(S7.CLIP_PLINE):\n    pl_rows[3 + _k] = _t\nfor _r, _t in E21_PLINE.items():\n    pl_rows[_r] = _t\n",
            "pl_rows")
    s = s.replace("// Generated by 清晰度方案-20261031/T2试构建/工具/make_tb_t2.py (from 任务11-S8/工具/make_tb_osd4.py) - do not edit.",
                  "// Generated by 任务11-S8-候选e21/工具/make_tb_e21.py (T2 make_tb_t2.py, program rows 1..6 = e21, + e21 tail) - do not edit.")
    sys.path.insert(0, HERE)
    import gen_e21_cb as GC  # noqa: E402  (copy texts only)
    ns = {"__file__": p, "__name__": "__main__", "CHAP21": chap, "E21_PLINE": dict(GC.PLINE)}
    exec(compile(s, p, "exec"), ns)
    stim = open(os.path.join(OUT, "data", "osd4_stim.hex")).read().split()
    t2 = open(os.path.join(T2T, "sim", "data", "osd4_stim.hex")).read().split()
    n = ns["STIM_T2_END"]
    if stim[:n] != t2[:-1] or t2[-1] != "ff" or n != len(t2) - 1:
        sys.exit("make_tb_e21: stimulus prefix differs from the T2 stimulus")
    return ns, GC, len(stim)


# ---------------------------------------------------------------- e21 TB tables (from the copy)
def tables(ns, GC, chap):
    cellify = ns["cellify"]
    L = ["// Generated by 任务11-S8-候选e21/工具/make_tb_e21.py - do not edit. e21 TB tables: copy (gen_e21_cb CARDS / PLINE",
         "// texts, b10 charset of 任务11-S8-候选b10/生成/字集.txt, chapter glyphs of 生成/章节字.txt) and the RTL program-line ROM."]
    # chapter cards: cells {cjk, lib, code, half}, cells per line
    L += ["function [10:0] tb_cc_c; input [2:0] k; input l; input [5:0] c; begin tb_cc_c = {2'b00, 8'h20, 1'b0}; case ({k, l, c})"]
    lens = {}
    for k, lines in enumerate(GC.CARDS):
        for ln, t in enumerate(lines):
            cl = cellify(t)
            lens[(k, ln)] = len(cl)
            for i, c in enumerate(cl):
                L.append("    {3'd%d, 1'b%d, 6'd%d}: tb_cc_c = {1'b%d, 1'b%d, 8'h%02X, 1'b%d};" % ((k, ln, i) + c))
    L += ["    default: ; endcase end endfunction",
          "function integer tb_cc_n; input integer k, l; begin tb_cc_n = 0;"]
    for (k, ln), n in sorted(lens.items()):
        L.append("    if (k == %d && l == %d) tb_cc_n = %d;" % (k, ln, n))
    L.append("end endfunction")
    # program-line copy (rows 0..12) as the exec'd make_tb_t2 built it (tb_pl_c, e21 rows) -> tb_ple_c
    v = open(os.path.join(OUT, "tb_osd4_tab.vh"), encoding="utf-8").read()
    if v.count("function [10:0] tb_pl_c;") != 1:
        sys.exit("make_tb_e21: tb_pl_c")
    # segments from the copy text: row 0 = 五声上行 宫商角徵羽 (names, 2 cells each), row 1 = three space-separated parts
    def spans(t):
        o, x = [], 0
        for ch in t:
            w = 2 if ord(ch) >= 0x80 else 1
            o.append((ch, x, x + w))
            x += w
        return o
    r0 = ns["pl_rows"][0].strip()
    r1 = ns["pl_rows"][1].strip()
    sp0 = {ch: (a, b) for ch, a, b in spans(r0)}
    names = "宫商角徵羽"
    seg = {}
    for i, ch in enumerate(names):
        seg[(0, i)] = (1, sp0[ch][0], sp0[ch][1], i + 1)
    for i in range(5, 8):
        seg[(0, i)] = (1, 0, 0, 0)                         # beyond the five names: nothing lit
    parts, x = [], 0
    for w in r1.split(" "):
        n = len(cellify(w))
        parts.append((x, x + n))
        x += n + 1
    if len(parts) != 3 or x - 1 != len(cellify(r1)):
        sys.exit("make_tb_e21: row 1 parts %s" % parts)
    for i in range(8):
        a, b = parts[min(i, 2)]
        seg[(1, i)] = (1, a, b, 0)
    L += ["// program-line segment of (row, seg) from the copy: {use, lo[5:0], hi[5:0], colour[2:0]} (cells [lo, hi) lit)",
          "function [15:0] tb_sg_c; input [3:0] r; input [2:0] g; begin tb_sg_c = 16'd0; case ({r, g})"]
    for (r, g), (u, a, b, c) in sorted(seg.items()):
        L.append("    {4'd%d, 3'd%d}: tb_sg_c = {1'b%d, 6'd%d, 6'd%d, 3'd%d};" % (r, g, u, a, b, c))
    L += ["    default: ; endcase end endfunction",
          "// five-element colours (方案 §4): 宫 黄 / 商 白 / 角 青 / 徵 赤 / 羽 黑-蓝; 0 = ivory",
          "function [23:0] tb_wx; input [2:0] c; begin case (c) 3'd1: tb_wx = 24'hE8C547; 3'd2: tb_wx = 24'hF0F0F0; "
          "3'd3: tb_wx = 24'h4FC08D; 3'd4: tb_wx = 24'hE0604A; 3'd5: tb_wx = 24'h7FA7D9; default: tb_wx = 24'hF2E8D0; endcase end endfunction"]
    # RTL program-line ROM (e21) -> tb_pl2e (compared cell by cell with the copy)
    rom = open(os.path.join(ROOT, "工程A", "rtl", "s7", "s7_pline_rom.v"), encoding="utf-8").read()
    ent = re.findall(r"mem\[(\d+)\] = \{1'b([01]), 1'b([01]), 8'h([0-9A-F]{2}), 1'b([01])\};", rom)
    if len(ent) < 100:
        sys.exit("make_tb_e21: s7_pline_rom parse")
    L.append("function [10:0] tb_pl2e; input [3:0] r; input [4:0] c; begin tb_pl2e = {2'b00, 8'h20, 1'b0}; case ({r, c})")
    for a, k, lib, code, h in ent:
        L.append("    9'd%s: tb_pl2e = {1'b%s, 1'b%s, 8'h%s, 1'b%s};" % (a, k, lib, code, h))
    L.append("    default: ; endcase end endfunction")
    L.append("localparam integer TB_SEG_N = %d;" % len(SEG_LIST))
    L.append("function [6:0] tb_seg_list; input integer i; begin tb_seg_list = 7'd0; case (i)")
    for i, (r, g) in enumerate(SEG_LIST):
        L.append("    %d: tb_seg_list = {4'd%d, 3'd%d};" % (i, r, g))
    L.append("    default: ; endcase end endfunction")
    open(os.path.join(OUT, "tb_e21_tab.vh"), "w", encoding="utf-8", newline="\n").write("\n".join(L) + "\n")
    return seg, lens


# ---------------------------------------------------------------- bench
def bench():
    s = open(os.path.join(E20T, "tb_e20.v"), encoding="utf-8").read()
    s = rep(s, "// 任务11-S8 e20 tb_e20 (任务11-S8-候选e20/工具/make_tb_e20.py)",
            "// 任务11-S8 e21 tb_e21 (任务11-S8-候选e21/工具/make_tb_e21.py): tb_e20 + the e21 display (MK_N 18, chapter glyphs,\n"
            "// e21 program rows and segment highlight, chapter cards, DATA_DIM data dim, bar halo, report panel), model from the\n"
            "// copy; stimulus = the T2 stimulus + an e21 tail (full close / covered frames with every card / full open).\n"
            "// 任务11-S8 e20 tb_e20 (任务11-S8-候选e20/工具/make_tb_e20.py)", "header")
    s = rep(s, "module tb_e20;\n`include \"tb_osd4_tab.vh\"\n`include \"tb_t2_tab.vh\"\n",
            "`ifndef DDIM\n`define DDIM 2\n`endif\nmodule tb_e21;\n`include \"tb_osd4_tab.vh\"\n`include \"tb_t2_tab.vh\"\n`include \"tb_e21_tab.vh\"\n",
            "module")
    s = rep(s, "    reg  [3:0] seq_prog = 4'd0, tb_prog = 4'd0;\n",
            "    reg  [3:0] seq_prog = 4'd0, tb_prog = 4'd0;\n"
            "    reg  [2:0] seq_seg = 3'd0, tb_seg = 3'd0;          // e21: program segment (steps on media frames, SEG_LIST)\n"
            "    reg        cc_on = 1'b0, cc_fb = 1'b0;             // e21: chapter card inputs (stimulus op 11)\n"
            "    reg  [2:0] cc_card = 3'd0;\n"
            "    reg  [1:0] s5c = 2'd0;\n"
            "    wire       rp_on;\n"
            "    reg        tb_cc = 0, tb_cc_i = 0, tb_ccfb = 0, tb_ccfb_i = 0, tb_rp = 0, tb_rp_i = 0;\n"
            "    reg  [2:0] tb_ccc = 0, tb_ccc_i = 0;\n"
            "    integer    tr_clk = 0, tr_cc_clk = 0, tr_plpx = 0;     // r3 trace (info only)\n"
            "    reg  [1:0] tb_s5c = 0, tb_s5c_i = 0;\n", "inputs")
    s = rep(s, "    sonar_display6 #(.LIVE_MAX(LM), .ENERGY_MAX(EM), .TEXT_MAX(TM), .UI_MAX(UM)) dut (\n",
            "    sonar_display6 #(.LIVE_MAX(LM), .ENERGY_MAX(EM), .TEXT_MAX(TM), .UI_MAX(UM), .MK_N(18), .DATA_DIM(`DDIM)) dut (\n", "dut params")
    s = rep(s, ".mk_mode(mk_mode), .seq_prog(seq_prog), .mk_closed(d_mkc)",
            ".mk_mode(mk_mode), .seq_prog(seq_prog), .seq_seg(seq_seg), .cc_on(cc_on), .cc_card(cc_card), .cc_fb(cc_fb),\n"
            "        .s5_code(s5c), .rp_on(rp_on), .mk_closed(d_mkc)", "dut ports")
    s = rep(s, "    assign r_pic = ", "    assign rp_on = d_uiv && !d_umed && play_index == 2'd3;   // e21 top (no slot 5 here)\n    assign r_pic = ", "rp_on")
    s = rep(s, "    reg [47:0] c24 [0:6143];\n", "    reg [47:0] c24 [0:8191];                     // e21: chapter glyphs g = 256..\n", "c24")
    s = rep(s, "    reg tb_med, tb_hl, tb_wide; reg [1:0] tb_mkm, tb_mkm_i; reg [3:0] tb_mkk, tb_mkk_i; integer tb_hlc = 0;\n",
            "    reg tb_med, tb_hl, tb_wide; reg [1:0] tb_mkm, tb_mkm_i; reg [4:0] tb_mkk, tb_mkk_i; integer tb_hlc = 0;   // e21: 5 bits\n", "mkk")
    s = rep(s, "    reg [3:0] nk;\n", "    reg [4:0] nk;\n", "nk decl")
    # chapter glyphs in the A local cells
    s = rep(s, "        if (e[10]) aloc = cjka({e[9], e[7:1]}, r, c + (e[0] ? 12 : 0));\n",
            "        if (e[10] && !e[8]) aloc = cjka(256 + e[7:1], r, c + (e[0] ? 12 : 0));   // e21: chapter glyph\n"
            "        else if (e[10]) aloc = cjka({e[9], e[7:1]}, r, c + (e[0] ? 12 : 0));\n", "aloc")
    # 18-frame smoothstep (方案 §5: 18 frames, smoothstep 3t^2 - 2t^3 of 240 rows, rounded)
    s = rep(s, "        case (k) 0: ease = 0; 1: ease = 5; 2: ease = 18; 3: ease = 38; 4: ease = 62; 5: ease = 90; 6: ease = 120;\n"
               "            7: ease = 150; 8: ease = 178; 9: ease = 202; 10: ease = 222; 11: ease = 235; default: ease = 240; endcase\n",
            "        ease = (k >= 18) ? 240 : (240 * (3 * k * k * 18 - 2 * k * k * k) + 2916) / 5832;   // e21: round(240 s(k/18))\n", "ease")
    s = rep(s, "        nk = (mk_mode == 2'd0) ? 0 : (mk_mode == 2'd2) ? 12 : (mk_mode == tb_mkm) ? ((tb_mkk == 12) ? 12 : tb_mkk + 1) : (mk_mode == 2'd3) ? 0 : 1;\n",
            "        nk = (mk_mode == 2'd0) ? 0 : (mk_mode == 2'd2) ? 18 : (mk_mode == tb_mkm) ? ((tb_mkk == 18) ? 18 : tb_mkk + 1) : (mk_mode == 2'd3) ? 0 : 1;\n"
            "        tb_cc_i <= cc_on && mk_mode == 2'd2; tb_ccfb_i <= cc_fb; tb_ccc_i <= cc_card; tb_s5c_i <= s5c; tb_rp_i <= rp_on;   // e21\n"
            "        tb_seg <= seq_seg;\n", "nk")
    s = rep(s, "        pv_fs1 <= mk_mode == 2'd1 && dut.in_xfer && s_user && dut.n_mkk == 4'd12;\n"
               "        pv_fs3 <= mk_mode == 2'd3 && dut.in_xfer && s_user && dut.n_mkk == 4'd12;\n",
            "        pv_fs1 <= mk_mode == 2'd1 && dut.in_xfer && s_user && dut.n_mkk == 5'd18;\n"
            "        pv_fs3 <= mk_mode == 2'd3 && dut.in_xfer && s_user && dut.n_mkk == 5'd18;\n", "pv_fs")
    s = rep(s, "            if (d_mu) begin tb_mkm = tb_mkm_i; tb_mkk = tb_mkk_i; end\n",
            "            if (d_mu) begin tb_mkm = tb_mkm_i; tb_mkk = tb_mkk_i;\n"
            "                tb_cc = tb_cc_i; tb_ccfb = tb_ccfb_i; tb_ccc = tb_ccc_i; tb_s5c = tb_s5c_i; tb_rp = tb_rp_i; end   // e21\n", "d_mu")
    # chapter card over the covered curtain
    s = rep(s, "                n_mask_px = n_mask_px + 1; if (m_edg) n_edge_px = n_edge_px + 1;\n",
            "                // e21: chapter card (model): lines y 150..173 / 300..323, centred x0 = 320 - 6 n, cells from the copy\n"
            "                if (tb_cc && ((dut.y3 >= 150 && dut.y3 < 174) || (dut.y3 >= 300 && dut.y3 < 324))) begin\n"
            "                    c_l1 = dut.y3 >= 300; c_cd = (c_l1 && tb_ccfb) ? 7 : tb_ccc; c_ln = c_l1 && !tb_ccfb;\n"
            "                    c_n = tb_cc_n(c_cd, c_ln); c_x0 = 320 - 6 * c_n;\n"
            "                    c_show = !(c_ln && (tb_ccc == 4 || tb_ccc == 5) && tb_s5c != 2'd3);\n"
            "                    if (!c_show) n_cc_hid = n_cc_hid + 1;\n"
            "                    else if (dut.x3 >= c_x0 && dut.x3 < c_x0 + 12 * c_n) begin\n"
            "                        c_cell = (dut.x3 - c_x0) / 12; c_col = (dut.x3 - c_x0) % 12; c_gr = dut.y3 - (c_l1 ? 300 : 150);\n"
            "                        c_a = aloc(tb_cc_c(c_cd, c_ln, c_cell), c_gr, c_col);\n"
            "                        c_rgb = !c_l1 ? 24'hE0B868 : tb_ccfb ? 24'h909090 : 24'hF2E8D0;\n"
            "                        if (c_a != 0) begin\n"
            "                            exp = blend(c_rgb, exp, c_a);\n"
            "                            n_cc[c_cd * 2 + c_ln] = n_cc[c_cd * 2 + c_ln] + 1; if (c_l1 && tb_ccfb) n_cc_fb = n_cc_fb + 1;\n"
            "                            if (dut.ui3 && c_ovl(t_pic3, dut.x3, dut.y3)) n_cc_ovl = n_cc_ovl + 1;\n"
            "                        end\n"
            "                    end\n"
            "                end\n"
            "                if (tb_cc) n_cc_fr = n_cc_fr + 1;\n"
            "                n_mask_px = n_mask_px + 1; if (m_edg) n_edge_px = n_edge_px + 1;\n", "chapter")
    s = rep(s, "                if (d_md !== exp) fail(\"mask pixel\");\n",
            "                if (d_md !== exp) fail(tb_cc ? \"mask pixel (chapter frame)\" : \"mask pixel\");\n", "mask fail")
    # maintenance: bar halo
    s = rep(s, "                n_maint = n_maint + 1;\n                exp = shx(r_md, msr);                 // d19: shadow next to a visible curtain edge\n",
            "                n_maint = n_maint + 1;\n"
            "                exp = shx((h_on(0) && !(refd.on_hold && refd.lay[5]) && !(refd.fl3[2] && refd.in_plot_x && refd.rh != 0 &&\n"
            "                           (refd.y3 == 360 - refd.rh || refd.y3 == 359 - refd.rh) && refd.lay[1])) ? refd.dim : r_md, msr);   // e21: halo\n"
            "                if (h_on(0) && exp == shx(refd.dim, msr)) n_halo_m = n_halo_m + 1;\n", "maint")
    # UI frames: halo, report panel, data dim
    s = rep(s, "                m_grid = refd.grid && refd.plot_bg && m_plot_on;\n",
            "                m_grid = refd.grid && refd.plot_bg && m_plot_on;\n"
            "                m_halo = h_on(1);                                  // e21\n"
            "                m_rpin = tb_rp && refd.x3 >= 36 && refd.x3 < 604 && refd.y3 >= 112 && refd.y3 < 368;\n"
            "                m_rped = m_rpin && (refd.x3 < 38 || refd.x3 >= 602 || refd.y3 < 114 || refd.y3 >= 366);\n", "halo ui")
    s = rep(s, "                        (m_eiv && refd.lay[2]) ? 24'h707070 : m_grid ? 24'h263445 :\n"
               "                        ((refd.plot_bg && m_plot_on) || (m_enbg && refd.lay[2]) || m_hit || m_asbox || m_ambox || m_plbox) ? refd.dim : refd.d3;\n",
            "                        (m_eiv && refd.lay[2]) ? 24'h707070 : m_halo ? refd.dim : m_grid ? 24'h263445 :\n"
            "                        (m_hit || m_asbox || m_ambox || m_plbox) ? refd.dim : m_rpin ? pan8(refd.d3) :\n"
            "                        ((refd.plot_bg && m_plot_on) || (m_enbg && refd.lay[2])) ? ddim24(refd.d3) : refd.d3;\n", "lower")
    s = rep(s, "                base = m_card ? 24'h00E0A0 : m_sc ? 24'h99ABBC : m_mask ? refd.dim : lower;\n",
            "                base = m_card ? 24'h00E0A0 : m_sc ? 24'h99ABBC : m_rped ? 24'hB08040 : m_mask ? refd.dim : lower;\n"
            "                if (!m_card && !m_sc && m_rped) n_pedg = n_pedg + 1;\n"
            "                if (!m_card && !m_sc && !m_rped && !m_mask && lower == pan8(refd.d3) && m_rpin) n_pan = n_pan + 1;\n"
            "                if (m_halo && lower == refd.dim) n_halo_u = n_halo_u + 1;\n"
            "                if (!m_rpin && !m_hit && !m_asbox && !m_ambox && !m_plbox && ((refd.plot_bg && m_plot_on) || (m_enbg && refd.lay[2])) &&\n"
            "                    lower == ddim24(refd.d3) && refd.d3 != 24'd0) n_ddat = n_ddat + 1;\n", "base")
    # program line: e21 copy and segment colours
    s = rep(s, "                    m_as = tb_pl_c(tb_prog, m_cell);\n                    m_tpl = 1; m_ga = aloc(m_as, m_gr, m_col); m_tc = 24'hF2E8D0;\n",
            "                    m_as = tb_ple_c(tb_prog, m_cell);\n                    m_tpl = 1; m_ga = aloc(m_as, m_gr, m_col);\n"
            "                    m_sgr = tb_sg_c(tb_prog, tb_seg);                // e21: segment highlight (from the copy)\n"
            "                    if (m_ga != 0) tr_plpx = tr_plpx + 1;            // r3 trace\n"
            "                    if (!m_sgr[15]) m_tc = 24'hF2E8D0;\n"
            "                    else if (m_cell >= m_sgr[14:9] && m_cell < m_sgr[8:3]) m_tc = tb_wx(m_sgr[2:0]);\n"
            "                    else m_tc = 24'h5A5446;\n"
            "                    if (m_ga != 0 && m_sgr[15]) begin\n"
            "                        if (m_tc == 24'h5A5446) n_sg_dim = n_sg_dim + 1;\n"
            "                        else n_sg[tb_prog[0] * 8 + tb_seg] = n_sg[tb_prog[0] * 8 + tb_seg] + 1;\n"
            "                    end\n"
            "                    if (m_ga != 0 && m_sgr[15] && tb_seg >= 5 && tb_prog == 0) n_sg[5] = n_sg[5] + 1;   // all dimmed\n"
            "                    if (m_ga != 0 && tb_prog >= 2 && tb_prog <= 6) n_pl_e21[tb_prog] = n_pl_e21[tb_prog] + 1;\n", "pl")
    # tables: e21 program rows (copy vs RTL), chapter ROM (copy vs RTL)
    s = rep(s, "        for (ti = 0; ti < 16; ti = ti + 1) for (tc = 0; tc < 24; tc = tc + 1)\n"
               "            if (tb_pl2(ti, tc) !== tb_pl_c(ti, tc)) n_tabdiff = n_tabdiff + 1;\n",
            "        for (ti = 0; ti < 16; ti = ti + 1) for (tc = 0; tc < 24; tc = tc + 1)\n"
            "            if (tb_pl2e(ti, tc) !== tb_ple_c(ti, tc)) n_tabdiff = n_tabdiff + 1;   // e21: rows 1..6 = the e21 copy\n"
            "        #1;\n"
            "        for (ti = 0; ti < 8; ti = ti + 1) for (tj = 0; tj < 2; tj = tj + 1) for (tc = 0; tc < 64; tc = tc + 1)\n"
            "            if (dut.u_chap.mem[ti * 128 + tj * 64 + tc] !== tb_cc_c(ti, tj, tc)) begin\n"
            "                n_tabdiff = n_tabdiff + 1; if (n_tabdiff < 5) $display(\"TAB chapter ROM card %0d line %0d cell %0d\", ti, tj, tc);\n"
            "            end\n", "tabdiff")
    # segment stepping (media frames, SEG_LIST) instead of every frame
    s = rep(s, "    always @(posedge clk) if (!rst && dut.in_xfer && !s_user && dut.px == 10'd320 && dut.py == 9'd100)\n"
               "        seq_prog <= (seq_prog == 4'd12) ? 4'd0 : seq_prog + 4'd1;\n",
            "    integer sg_i = 0;\n"
            "    always @(posedge clk) if (!rst && dut.in_xfer && !s_user && dut.px == 10'd320 && dut.py == 9'd100 && dut.c_med) begin\n"
            "        sg_i = sg_i + 1; {seq_prog, seq_seg} <= tb_seg_list(sg_i % TB_SEG_N);   // e21: (row, segment) list on media frames\n"
            "        $display(\"  info r3: media frame %0d: step %0d (entry %0d -> %0d), program-line glyph px since the previous step %0d (shown row %0d seg %0d)\",\n"
            "                 frame, sg_i, (sg_i - 1) % TB_SEG_N, sg_i % TB_SEG_N, tr_plpx, tb_prog, tb_seg);\n"
            "        tr_plpx = 0;\n"
            "    end\n"
            "    always @(posedge clk) begin\n"
            "        tr_clk = tr_clk + 1;\n"
            "        if (!rst && dut.in_xfer && s_user && frame >= 160 && frame <= 178)\n"
            "            $display(\"  info r3: frame %0d flip: card shown %0d (on %0d card %0d fb %0d s5 %0d), op 11 %0d clocks before\",\n"
            "                     frame, cc_on && mk_mode == 2'd2, cc_on, cc_card, cc_fb, s5c, tr_clk - tr_cc_clk);\n"
            "    end\n", "seq step")
    # stimulus op 11: chapter card
    s = rep(s, "                8'h10: begin @(posedge clk); play_index <= stim[pc + 1]; pc = pc + 2; end   // local change (goto): no pic_change\n",
            "                8'h10: begin @(posedge clk); play_index <= stim[pc + 1]; pc = pc + 2; end   // local change (goto): no pic_change\n"
            "                8'h11: begin while (vy != 240) @(posedge clk); @(posedge clk); tr_cc_clk = tr_clk;   // r3: op 11 applies at source line 240 (e21d2_r2_复核.md)\n"
            "                       {cc_on, cc_fb} <= stim[pc + 1][7:6]; s5c <= stim[pc + 1][5:4]; cc_card <= stim[pc + 1][2:0]; pc = pc + 2; end   // e21\n",
            "op 11")
    # model helpers and counters
    s = rep(s, "    integer    nerr = 0, n_px = 0,",
            "    // ---- e21 model helpers\n"
            "    integer    c_n, c_x0, c_cell, c_col, c_gr, c_cd, n_cc_hid = 0, n_cc_fb = 0, n_cc_ovl = 0, n_cc_fr = 0, n_halo_m = 0, n_halo_u = 0,\n"
            "               n_pan = 0, n_pedg = 0, n_ddat = 0, n_sg_dim = 0, ci;\n"
            "    integer    n_cc [0:15];\n"
            "    integer    n_sg [0:15];\n"
            "    integer    n_pl_e21 [0:15];\n"
            "    initial for (ci = 0; ci < 16; ci = ci + 1) begin n_cc[ci] = 0; n_sg[ci] = 0; n_pl_e21[ci] = 0; end\n"
            "    reg        c_l1, c_ln, c_show, m_halo, m_rpin, m_rped;\n"
            "    reg [1:0]  c_a;\n"
            "    reg [23:0] c_rgb;\n"
            "    reg [15:0] m_sgr;\n"
            "    function [7:0] ddim8; input [7:0] v; ddim8 = (`DDIM == 2) ? (v >> 1) + (v >> 3) : (`DDIM == 1) ? (v >> 1) : (v >> 2); endfunction\n"
            "    function [23:0] ddim24; input [23:0] d; ddim24 = {ddim8(d[23:16]), ddim8(d[15:8]), ddim8(d[7:0])}; endfunction\n"
            "    function [23:0] pan8; input [23:0] d; pan8 = {3'b000, d[23:19], 3'b000, d[15:11], 3'b000, d[7:3]}; endfunction\n"
            "    // bar halo (方案 §1): the column right of a bar and the two rows above its top (bars of the live data, DATA_DIM != 0)\n"
            "    function h_on; input ui; integer bx, by, bh; begin\n"
            "        bx = refd.x3; by = refd.y3; bh = refd.lh;\n"
            "        h_on = `DDIM != 0 && refd.fl3[0] && (ui ? refd.lay[0] : 1'b1) && bx >= 56 && bx < 568 && bh != 0 && by < 360 &&\n"
            "               ((((bx - 56) % 8) == 6 && by >= 360 - bh) || (((bx - 56) % 8) < 6 && by < 360 - bh && by + 2 >= 360 - bh));\n"
            "    end endfunction\n"
            "    // a UI row box of the shown page covers (x, y) (coverage count of the chapter / UI overlap, same geometry as the UI model)\n"
            "    function c_ovl; input [1:0] pic; input integer x, y; integer kk, ln, w, x0; reg [28:0] rt; begin\n"
            "        c_ovl = 0;\n"
            "        for (kk = 0; kk < 8; kk = kk + 1) begin\n"
            "            rt = tb_rt(pic, kk[2:0]);\n"
            "            ln = (dut.u_len[{kk[2:0], t_us3[kk]}] > rt[6:1]) ? rt[6:1] : dut.u_len[{kk[2:0], t_us3[kk]}];\n"
            "            w = ln * (rt[0] ? 16 : 12);\n"
            "            x0 = (rt[8:7] == 2'd0) ? rt[27:18] : (rt[8:7] == 2'd1) ? rt[27:18] - w : rt[27:18] - w / 2;\n"
            "            if (rt[28] && ln != 0 && y >= rt[17:9] && y < rt[17:9] + (rt[0] ? 32 : 24) && x >= x0 && x < x0 + w) c_ovl = 1;\n"
            "        end\n"
            "    end endfunction\n"
            "    integer    nerr = 0, n_px = 0,", "helpers")
    s = rep(s, "        if (nerr == 0 && n_regerr == 0 && n_tabdiff == 0 &&",
            "        $display(\"e21 chapter px card/line: %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d %0d | %0d; fallback %0d, hidden line px %0d, over a UI row box %0d, chapter frame px %0d\",\n"
            "                 n_cc[0], n_cc[1], n_cc[2], n_cc[3], n_cc[4], n_cc[5], n_cc[6], n_cc[7], n_cc[8], n_cc[9], n_cc[10], n_cc[11], n_cc[12], n_cc[13], n_cc[14],\n"
            "                 n_cc_fb, n_cc_hid, n_cc_ovl, n_cc_fr);\n"
            "        $display(\"e21 segments lit px row 0 seg 0..5: %0d %0d %0d %0d %0d %0d, row 1 seg 0..3: %0d %0d %0d %0d; dimmed %0d; e21 rows 2..6 px %0d %0d %0d %0d %0d\",\n"
            "                 n_sg[0], n_sg[1], n_sg[2], n_sg[3], n_sg[4], n_sg[5], n_sg[8], n_sg[9], n_sg[10], n_sg[11], n_sg_dim,\n"
            "                 n_pl_e21[2], n_pl_e21[3], n_pl_e21[4], n_pl_e21[5], n_pl_e21[6]);\n"
            "        $display(\"e21 DATA_DIM %0d: data dim px %0d; halo px UI %0d maintenance %0d; report panel px %0d, edge %0d\", `DDIM, n_ddat, n_halo_u, n_halo_m, n_pan, n_pedg);\n"
            "        if (nerr == 0 && n_regerr == 0 && n_tabdiff == 0 &&\n"
            "            n_cc[0] > 0 && n_cc[1] > 0 && n_cc[2] > 0 && n_cc[3] > 0 && n_cc[4] > 0 && n_cc[5] > 0 && n_cc[6] > 0 && n_cc[7] > 0 &&\n"
            "            n_cc[8] > 0 && n_cc[9] > 0 && n_cc[10] > 0 && n_cc[11] > 0 && n_cc[12] > 0 && n_cc[13] > 0 && n_cc[14] > 0 &&\n"
            "            n_cc_fb > 0 && n_cc_hid > 0 && n_cc_ovl > 0 &&\n"
            "            n_sg[0] > 0 && n_sg[1] > 0 && n_sg[2] > 0 && n_sg[3] > 0 && n_sg[4] > 0 && n_sg[5] > 0 &&\n"
            "            n_sg[8] > 0 && n_sg[9] > 0 && n_sg[10] > 0 && n_sg[11] > 0 && n_sg_dim > 0 &&\n"
            "            (`DDIM == 0 || (n_halo_u > 0 && n_halo_m > 0)) && n_ddat > 0 && n_pan > 0 && n_pedg > 0 &&", "pass")
    # e24 (工具/edit_tb_e21_e24.py): instrument card frame model (contract geometry of edit_e24_disp.py) and coverage
    s = rep(s, "    reg        c_l1, c_ln, c_show, m_halo, m_rpin, m_rped;\n",
            "    reg        c_l1, c_ln, c_show, m_halo, m_rpin, m_rped;\n"
            "    reg        m_ic; integer m_ick; reg [1:0] tb_pic = 2'd0;   // e24\n"
            "    integer    n_ic [0:3];\n"
            "    initial for (ci = 0; ci < 4; ci = ci + 1) n_ic[ci] = 0;\n", "e24 decl")
    s = rep(s, "                m_card = refd.on_card && !tb_med;\n",
            "                m_ick = tb_prog - 3;                                // e24: instrument card frame (3 px)\n"
            "                m_ic = tb_med && tb_pic == 2'd2 && tb_prog >= 4'd3 && tb_prog <= 4'd6 &&\n"
            "                       refd.x3 >= 68 + 124 * m_ick && refd.x3 < 185 + 124 * m_ick && refd.y3 >= 249 && refd.y3 < 356 &&\n"
            "                       (refd.x3 < 71 + 124 * m_ick || refd.x3 >= 182 + 124 * m_ick || refd.y3 < 252 || refd.y3 >= 353);\n"
            "                m_card = (refd.on_card && !tb_med) || m_ic;\n"
            "                if (m_ic) n_ic[m_ick] = n_ic[m_ick] + 1;\n", "e24 frame model")
    s = rep(s, "        tb_prog <= seq_prog;\n", "        tb_prog <= seq_prog;\n        tb_pic <= play_index;   // e24 (as the DUT f_pic)\n", "e24 tb_pic")
    s = rep(s, "            n_cc_fb > 0 && n_cc_hid > 0 && n_cc_ovl > 0 &&\n",
            "            n_cc_fb > 0 && n_cc_hid > 0 && n_cc_ovl > 0 &&\n"
            "            n_ic[0] > 0 && n_ic[1] > 0 && n_ic[2] > 0 && n_ic[3] > 0 &&   // e24\n", "e24 pass")
    s = rep(s, "        $display(\"e21 DATA_DIM %0d: data dim px",
            "        $display(\"e24 instrument frame px card 0..3: %0d %0d %0d %0d\", n_ic[0], n_ic[1], n_ic[2], n_ic[3]);\n"
            "        $display(\"e21 DATA_DIM %0d: data dim px", "e24 info")
    # r2 (sim/t2e21/e21d2_r1_复核.md): REF picture = the page the row is for (row decode) / the page shown (frame flip)
    s = rep(s, "    assign r_pic = (dut.u_fmed && dut.u_fvalid) || (dut.u_bhdr && dut.u_bmed) ? 2'd1 : play_index;\n",
            "    // r2 (e21d2_r1_复核.md): the REF has no media flag; it gets picture 1 for a media page. r1 used one mapping on\n"
            "    // every clock (front OR back page media), wrong when the two pages differ: while the REF decodes a row header\n"
            "    // (C_URDEC, the row table check) it is the page the row is for (DUT r_med); on the frame flip (f_pic latch)\n"
            "    // it is the page shown from that frame (DUT n_med); every other clock keeps the r1 mapping.\n"
            "    wire [1:0] r_pic_r1 = (dut.u_fmed && dut.u_fvalid) || (dut.u_bhdr && dut.u_bmed) ? 2'd1 : play_index;\n"
            "    assign r_pic = refd.frame_flip ? ((refd.u_adopt_now ? dut.u_bmed : dut.u_fmed && dut.u_fvalid) ? 2'd1 : play_index)\n"
            "                 : (refd.cst == 4'd11) ? ((refd.r_isback ? dut.u_bmed : dut.u_fmed) ? 2'd1 : play_index) : r_pic_r1;\n"
            "    integer n_rpic_row = 0, n_rpic_flip = 0;   // r2: clocks where r_pic differs from the r1 mapping\n"
            "    always @(posedge clk) if (!rst && r_pic !== r_pic_r1) begin\n"
            "        if (refd.frame_flip) n_rpic_flip = n_rpic_flip + 1; else n_rpic_row = n_rpic_row + 1;\n"
            "        if (n_rpic_row + n_rpic_flip <= 20) $display(\"  info r2: REF picture %0d (r1 mapping %0d) at a %0s @%0t\",\n"
            "                                                       r_pic, r_pic_r1, refd.frame_flip ? \"frame flip\" : \"row decode\", $time);\n"
            "    end\n", "r2 r_pic")
    s = rep(s, "        $display(\"e21 DATA_DIM %0d: data dim px",
            "        $display(\"info e21 r2: REF picture differs from the r1 mapping on %0d row-decode clocks, %0d frame flips\", n_rpic_row, n_rpic_flip);\n"
            "        $display(\"e21 DATA_DIM %0d: data dim px", "r2 info")
    for t in ("ease = 5;", "4'd12", "tb_pl_c(", "tb_pl2("):
        if t in s:
            sys.exit("make_tb_e21: e20 text left: %s" % t)
    open(os.path.join(OUT, "tb_e21.v"), "w", encoding="utf-8", newline="\n").write(s)


RUN = r'''#!/bin/bash
# Usage (from this directory): DDIM=2 LOG=e21d2 ./run_e21.sh [compile]   (DDIM = DATA_DIM 0 / 1 / 2)
#   任务11-S8 e21 tb_e21 (../../工具/make_tb_e21.py): tb_e20 + e21 display model; DUT = ../../工程A/rtl/osd (e21)
set -e
cd "$(dirname "$0")"
IV=/d/software/iverilog/bin
A=../../工程A/rtl/osd
S3=../../../任务08-S3/工程A/rtl/osd
DDIM=${DDIM:-2}
LOG=${LOG:-e21d$DDIM}
mkdir -p ref
sed 's/^module sonar_display5 #(/module sonar_display5_ref #(/; s/^    sonar_cjk16_rom u_cjk /    sonar_cjk16_rom_s3 u_cjk /' $S3/sonar_display5.v > ref/sonar_display5_ref.v
sed 's/^module sonar_cjk16_rom (/module sonar_cjk16_rom_s3 (/' $S3/sonar_cjk16_rom.v > ref/sonar_cjk16_rom_s3.v
grep -q "^module sonar_display5_ref #(" ref/sonar_display5_ref.v && grep -q "sonar_cjk16_rom_s3 u_cjk" ref/sonar_display5_ref.v
cp $S3/a_status_codes.vh ref/a_status_codes_s3.vh
sed -i 's/`include "a_status_codes.vh"/`include "a_status_codes_s3.vh"/' ref/sonar_display5_ref.v
"$IV/iverilog" -g2012 -Wall -Wno-timescale -Wno-portbind -DDDIM=$DDIM -I . -I ref -I $A -o e21d$DDIM.vvp -s tb_e21 tb_e21.v \
  $A/sonar_display6.v $A/osd_font_rom.v $A/osd_cjk24_rom.v $A/osd_asc24_rom.v $A/osd_ban32_rom.v $A/ui_row_table.v $A/e21_chap_rom.v \
  ../../工程A/rtl/s7/s7_pline_rom.v ref/sonar_display5_ref.v ref/sonar_cjk16_rom_s3.v \
  > ${LOG}_compile.log 2>&1 || { cat ${LOG}_compile.log; exit 1; }
[ "$1" = "compile" ] && exit 0
date > ${LOG}_start.txt
"$IV/vvp" -n e21d$DDIM.vvp > $LOG.log 2>&1 || true
date > ${LOG}_done.txt
grep -v "^\[PROGRESS\]" $LOG.log | tail -20
'''


def main():
    for p, h in SHA.items():
        if not sha(p).startswith(h):
            sys.exit("make_tb_e21: %s sha %s (expected %s...)" % (p, sha(p)[:20], h))
    os.makedirs(os.path.join(OUT, "data"), exist_ok=True)
    chap = {}
    for ln in open(os.path.join(ROOT, "生成", "章节字.txt"), encoding="utf-8"):
        m = re.match(r"(\d+):([0-9A-F]{2}) (\S) U\+", ln)
        if m:
            chap[m.group(3)] = int(m.group(2), 16)
    ns, GC, nstim = make_stim(chap)
    seg, lens = tables(ns, GC, chap)
    v = open(os.path.join(OUT, "tb_osd4_tab.vh"), encoding="utf-8").read()
    v = rep(v, "function [10:0] tb_pl_c;", "function [10:0] tb_ple_c;", "tb_ple_c")
    v = v.replace("tb_pl_c = ", "tb_ple_c = ")
    open(os.path.join(OUT, "tb_osd4_tab.vh"), "w", encoding="utf-8", newline="\n").write(v)
    for f in ("cjk24.hex", "asc24.hex", "ban32.hex"):
        shutil.copyfile(os.path.join(ROOT, "sim", "data", f), os.path.join(OUT, "data", f))
    if len(open(os.path.join(OUT, "data", "cjk24.hex")).read().split()) != 8192:
        sys.exit("make_tb_e21: cjk24.hex is not 8192 rows")
    shutil.copyfile(os.path.join(E20T, "data", "ascii8x16.hex"), os.path.join(OUT, "data", "ascii8x16.hex"))
    shutil.copyfile(os.path.join(ROOT, "sim", "tb_t2_tab.vh"), os.path.join(OUT, "tb_t2_tab.vh"))
    bench()
    open(os.path.join(OUT, "run_e21.sh"), "w", encoding="utf-8", newline="\n").write(RUN)
    os.chmod(os.path.join(OUT, "run_e21.sh"), 0o755)
    print("make_tb_e21: %s; stim %d bytes; segments %s; chapter lines %s" % (OUT, nstim, sorted(seg.items())[:6], sorted(lens.items())))


if __name__ == "__main__":
    main()
