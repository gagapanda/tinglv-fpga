#!/usr/bin/env python3
"""任务11-S8 清晰度方案（640×480，L1 精简 + L2 抗锯齿大字号）逐页预览（2026-10-31，Claude）。审阅稿：不碰 TF 卡、工程目录。

  python3 -B 工具/make_clarity.py
输出（本目录下）：
  预览/NN-页名.png     左：现状（S8 候选美术稿的状态模拟），右：方案（同一状态）；1:1 像素
  预览/总览.png        全部页的方案稿
  方案底图/PIC1-4.png   方案底图（显示模拟，即 SDRAM 中的 640×480）
  字形/字形样张.png     L2 字形（24 px 正文 / 32 px 横幅，2 bit 四级灰度）与现状 Unifont 的对照
  清单/BMP文字清单.md   现状底图里每一处文字（内容、字号 px@640、位置、是否在数据区 = 有频谱时被压暗）
方案规则（说明.md §3）：
  - OSD：正文 24 px（汉字 24×24、ASCII 12×24 定宽格），横幅 32 px；字形由 Noto Sans SC（SIL OFL）逐格光栅化，
    量化成 4 级（0 / 1/3 / 2/3 / 1）后与底色混合，正是 ROM 生成器的做法；行距 28 / 26 px。
  - 底图文字：最小 14 px@640，讲解正文 16–18 px，标题 22–26 px；出处、注释移到纸质说明牌。
  - 展板讲解进入时频谱默认关（B：m_spec 复位值 1 -> 0），讲解正文全亮；按确认开频谱时才压暗。
叠加（柱、能量带、刻度、选框、压暗）沿用 S5 / S8 美术稿的 S4 显示规则模拟；频谱为合成示例，不是 RTL 输出。
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(ROOT, ".."))
ART8 = os.path.join(WORK, "任务11-S8-候选", "美术稿-S8")
sys.path.insert(0, os.path.join(ART8, "工具"))
import make_art_s8 as A8  # noqa: E402

M = A8.M
L, G, S, SS = M.L, M.G, M.S, M.SS
NOTO = M.NOTO
for sub in ("预览", "方案底图", "字形", "清单"):
    os.makedirs(os.path.join(ROOT, sub), exist_ok=True)

# ------------------------------------------------------------------ 1. inventory of the current BMP text
INV = []
_text0 = A8.text


def _text_log(a, xy, s, size, fill, weight=500, anchor="la", face="sans", fit=None):
    sz = _text0(a, xy, s, size, fill, weight, anchor, face, fit)
    INV.append((CUR, s, sz, xy))
    return sz


CUR = None


def inventory():
    global CUR
    A8.text = _text_log
    for n, f in (("PIC1", A8.pic1), ("PIC2", A8.pic2), ("PIC3", A8.pic3), ("PIC4", A8.pic4)):
        CUR = n
        f()
    A8.text = _text0
    out = ["# 现状底图文字清单（由 make_art_s8.py 实际绘制调用记录，字号为 640 空间 px；PIC1 源图 2 倍、PIC3 源图 1/2）", "",
           "“数据区”= x 52–572、y 114–366：有频谱（游戏页总是有；展板讲解默认开）时 A 把这里的底图压到 25 %。", "",
           "| 图 | 文字 | 字号 px | 位置 (x, y) | 在数据区 | 屏上字高 mm（24 英寸 1080p，4:3 显示） |", "| --- | --- | --- | --- | --- | --- |"]
    small = 0
    for pic, s, sz, (x, y) in INV:
        ind = 52 <= x <= 572 and 114 <= y <= 366
        small += sz < 12
        out.append("| %s | %s | %.1f | (%d, %d) | %s | %.1f |" % (pic, s.replace("|", "\\|"), sz, x, y, "是" if ind else "",
                                                               sz * 0.2745 * 2.25))
    out += ["", "共 %d 处；小于 12 px 的 %d 处（屏上 < 7.4 mm）。" % (len(INV), small)]
    open(os.path.join(ROOT, "清单", "BMP文字清单.md"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
    return len(INV), small


# ------------------------------------------------------------------ 2. L2 glyphs: 24 px body, 32 px banner, 2-bit
_F = {}


def _font(px, w):
    k = (px, w)
    if k not in _F:
        f = ImageFont.truetype(NOTO, px)
        f.set_variation_by_axes([w])
        _F[k] = f
    return _F[k]


GCACHE = {}


def glyph(ch, cell):
    """2-bit alpha tile (0..3) of one character: CJK cell x cell, ASCII cell/2 x cell (fixed cells, like the ROM)."""
    k = (ch, cell)
    if k in GCACHE:
        return GCACHE[k]
    wide = ord(ch) > 0x7F
    w = cell if wide else cell // 2
    im = Image.new("L", (w * 4, cell * 4), 0)                       # 4x oversampled, then box-filtered
    d = ImageDraw.Draw(im)
    px = int(round(cell * (0.92 if wide else 0.86))) * 4
    d.text((w * 2, cell * 2 + (0 if wide else 2)), ch, font=_font(px, 560 if cell <= 24 else 640), fill=255, anchor="mm")
    a = np.asarray(im, dtype=np.float64).reshape(cell, 4, w, 4).mean(axis=(1, 3)) / 255.0
    q = np.clip(np.floor(a * 3 + 0.5), 0, 3).astype(np.int32)       # 4 levels
    GCACHE[k] = q
    return q


def cells(s):
    return sum(2 if ord(c) > 0x7F else 1 for c in s)


def text_w(s, cell):
    return cells(s) * cell // 2


def draw_aa(px, x, y, s, col, cell=24):
    """blend: out = bg + a/3 (fg - bg), the 2-bit renderer (shift-and-add in RTL)"""
    for ch in s:
        g = glyph(ch, cell)
        h, w = g.shape
        if ch != " ":
            reg = px[y:y + h, x:x + w]
            a = (g[:reg.shape[0], :reg.shape[1]] / 3.0)[..., None]
            px[y:y + h, x:x + w] = (reg + a * (np.array(col) - reg)).astype(np.int32)
        x += w


# ------------------------------------------------------------------ 3. new layout L4 (rows of the B row table + A local lines)
# (anchor x, top y, align L/R/C, max cells (12 px each), cell px) ; boxes are dimmed like now
R_T0L, R_T0R, R_T1L, R_T1R = (16, 50, "L", 24, 24), (632, 50, "R", 24, 24), (16, 80, "L", 26, 24), (632, 80, "R", 24, 24)
R_B0, R_B1 = (320, 428, "C", 48, 24), (320, 454, "C", 48, 24)
R_BAN_DATA, R_BAN_HOME = (320, 196, "C", 24, 32), (320, 384, "C", 24, 32)
R_E7 = (632, 392, "R", 4, 24)
L4 = {
    "首页": {4: R_B0, 5: R_B1, 6: R_BAN_HOME},
    "音高卷宗": {0: R_T0L, 1: R_T0R, 2: R_T1L, 3: R_T1R, 4: R_B0, 5: R_B1, 6: R_BAN_DATA, 7: R_E7},
    "音色卷宗": {0: R_T0L, 1: R_T0R, 2: R_T1L, 3: R_T1R, 4: R_B0, 5: R_B1, 6: R_BAN_DATA, 7: R_E7},
    "媒体": {0: R_T0L, 2: R_T1L, 3: R_T1R, 4: R_B0, 5: R_B1, 7: R_E7},
    "结案报告": {0: (200, 128, "C", 16, 32), 1: (44, 168, "L", 26, 24), 2: (44, 196, "L", 26, 24),
             3: (44, 224, "L", 26, 24), 4: (44, 252, "L", 26, 24), 5: (320, 428, "C", 48, 24), 7: R_B1},
}
COL = M.COL
IVORY = (242, 232, 208)


def row_box(rd, s):
    x, y, al, mx, cell = rd
    n = cells(s)
    assert n <= mx, (s, n, mx)
    w = n * cell // 2
    x0 = x if al == "L" else x - w if al == "R" else x - w // 2
    return x0, y, x0 + w, y + cell


def compose(bg, page, rows, st):
    """the S4 overlay model of make_art_s5.compose with the L4 rows and the L2 renderer"""
    d3 = np.asarray(bg).astype(np.int32)
    out = d3.copy()
    dim = np.zeros((480, 640), dtype=bool)
    plot_on = st.get("bars") or st.get("ref")
    if plot_on:
        dim[114:366, 52:572] = True
    if st.get("energy"):
        dim[386:424, 52:572] = True
    table = L4[page]
    boxes = []
    for r, (s, ck) in rows.items():
        x0, y0, x1, y1 = row_box(table[r], s)
        boxes.append((x0, y0, s, ck, table[r][4]))
        dim[y0 - 2:y1 + 2, x0 - 4:x1 + 4] = True
    local = []                                         # A local lines: status (header right), media line, programme / size
    a1, a2 = st.get("astat", ("链路正常", "实时"))
    sline = a1 + "  " + a2
    local.append((632 - text_w(sline, 24), 11, sline, (0x5C, 0xE0, 0x8A) if "正常" in a1 else (0xFF, 0x5A, 0x5A)))
    if st.get("mline"):
        local.append((632 - text_w(st["mline"], 24), 50, st["mline"], COL["t"]))
    if st.get("prog"):                                 # programme line + size info share the first bottom line
        s = st["prog"] + ("    " + st["zm"] if st.get("zm") else "")
        local.append((320 - text_w(s, 24) // 2, 428, s, IVORY))
    for x0, y0, s, col in local:
        dim[y0 - 2:y0 + 26, x0 - 4:x0 + text_w(s, 24) + 4] = True
    out[dim] = d3[dim] >> 2
    px = out
    if plot_on:
        for y in (120, 160, 200, 240, 280, 320, 360):
            px[y, 56:568] = (0x26, 0x34, 0x45)
    if st.get("energy"):
        for i, h in enumerate(st["energy"]):
            h30 = h - (h >> 2)
            x = 56 + 2 * i
            for y in range(420 - h30, 420):
                if (419 - y) % 4 == 3:
                    continue
                px[y, x] = (0xFF, 0xE0, 0x8A) if y == 420 - h30 else (0xC9, 0xA0, 0x50)
    if st.get("bars"):
        for i, c in enumerate(st["live"]):
            lh = 2 * (120 - min(c, 120))
            if lh == 0:
                continue
            x = 56 + 8 * i
            for y in range(360 - lh, 360):
                dy = y - (360 - lh)
                px[y, x:x + 6] = (0x6B, 0xFF, 0xD8) if dy < 2 else (0, 0xE0, 0xA0) if dy < lh // 2 else (0, 0x9B, 0x78)
            px[358 - lh:360 - lh, x:x + 6] = (255, 255, 255)
    if st.get("ref"):
        for i, c in enumerate(st["ref"]):
            rh = 2 * (120 - min(c, 120))
            if rh:
                px[359 - rh:361 - rh, 56 + 8 * i:64 + 8 * i] = M.ORANGE
    if st.get("bars"):
        cl, tx = L.scale_cells(st.get("wide", False))
        for x in tx:
            px[366:368, x - 1:x + 1] = M.MUTED
        for c, ch in cl.items():
            M.uni_draw(px, 8 * c, 368, ch, M.MUTED)
    if st.get("card"):
        x0, y0, x1, y1 = G["cards"][st["card"] - 1]
        for (a, b, c, d) in ((x0, y0, x1, y0 + 2), (x0, y1 - 2, x1, y1), (x0, y0, x0 + 2, y1), (x1 - 2, y0, x1, y1)):
            px[b:d, a:c] = M.TEAL
    for x0, y0, s, ck, cell in boxes:
        draw_aa(px, x0, y0, s, COL[ck], cell)
    for x0, y0, s, col in local:
        draw_aa(px, x0, y0, s, col, 24)
    return Image.fromarray(np.clip(px, 0, 255).astype(np.uint8))


# ------------------------------------------------------------------ 4. new base art (min 14 px, notes off-screen)
text = A8.text
HEAD, BRASS, BRASS_HI, BRASS_DIM, MUTED = A8.HEAD, A8.BRASS, A8.BRASS_HI, A8.BRASS_DIM, A8.MUTED
FAINT1, FAINT2, COPPER, PATINA, WUXING, TEAL, ORANGE = A8.FAINT1, A8.FAINT2, A8.COPPER, A8.PATINA, A8.WUXING, A8.TEAL, A8.ORANGE
BODY = (214, 220, 232)


def header(a, board, sub):
    a.rect((0, 0, 640, 46), fill=HEAD + (235,))
    a.line([(0, 46), (640, 46)], BRASS_DIM, 1)
    A8.bell_icon(a, 26, 14, 20, 22, BRASS)
    text(a, (46, 23), "听律", 22, IVORY, 700, "lm", face="serif")
    a.line([(98, 12), (98, 34)], BRASS_DIM, 1)
    text(a, (108, 23), board, 22, BRASS_HI, 650, "lm", face="serif")
    text(a, (108 + A8.width(board, 22, 650, "serif") + 16, 24), sub, 15, BRASS, 500, "lm",
         fit=420 - A8.width(board, 22, 650, "serif") - 120)


def pic1():
    a = M.Art()
    header(a, "律从何来", "一支律管，怎样算出五个音？")   # 10-31 用户采用问句
    A8.window(a, fill=(13, 24, 46), energy_box=False)
    a.line([(64, 134), (326, 134)], BRASS, 2)
    for x in (64, 326):
        a.line([(x, 128), (x, 140)], BRASS, 2)
    for i, (nm, ln, order) in enumerate(A8.PIPES):
        cx = 88 + 56 * i
        col = WUXING[nm]
        text(a, (cx, 122), A8.JIANPU[nm], 15, col, 800, "mm")
        A8.pipe(a, cx, 146, ln * 2.05)
        a.d.ellipse(S((cx - 9, 142, cx + 9, 150)), outline=col, width=S(1.4))
        text(a, (cx, 330), nm, 22, col, 700, "mm", face="serif")
        text(a, (cx, 354), "长 %d" % ln, 15, IVORY, 600, "mm")
    a.rect((344, 120, 566, 366), fill=(16, 30, 56, 200), outline=(40, 60, 92), width=1)
    a.line([(354, 128), (556, 128)], (150, 110, 60), 3)
    bx = 376
    for (bw, bh) in ((24, 30), (22, 28), (20, 26), (18, 24), (16, 22), (14, 20), (13, 18), (12, 16)):
        cx = bx + bw / 2
        a.line([(cx, 130), (cx, 136)], (130, 96, 52), 1)
        A8.bell_icon(a, cx, 140, bw, bh, PATINA)
        bx += bw + 2
    text(a, (455, 184), "曾侯乙编钟（示意）", 14, MUTED, 500, "mm")
    a.line([(354, 196), (556, 196)], BRASS_DIM, 1)
    text(a, (356, 212), "三分损益", 20, BRASS_HI, 700, "lm", face="serif")
    text(a, (356, 236), "损一：管长 ×2/3，音高 ×3/2", 15, BODY, 500, "lm", fit=204)
    text(a, (356, 256), "益一：管长 ×4/3，音高 ×3/4", 15, BODY, 500, "lm", fit=204)
    a.line([(352, 270), (558, 270)], (60, 80, 110), 1)
    cols = (372, 440, 524)
    for c, h in zip(cols, ("音", "比值", "本机 Hz")):
        text(a, (c, 281), h, 14, MUTED, 500, "mm")
    for r, (nm, ratio, th, hz) in enumerate(A8.WU):
        y = 298 + 15 * r
        text(a, (cols[0], y), nm, 15, WUXING[nm], 700, "mm", face="serif")
        text(a, (cols[1], y), ratio, 15, BRASS_HI, 500, "mm")
        text(a, (cols[2], y), str(hz), 15, IVORY, 600, "mm")
    text(a, (604, 126), "生律", 15, BRASS, 600, "mm")
    for i, nm in enumerate(("宫", "徵", "商", "羽", "角")):
        y = 150 + 46 * i
        a.d.ellipse(S((584, y - 5, 594, y + 5)), fill=WUXING[nm])
        text(a, (612, y), nm, 18, WUXING[nm], 700, "mm", face="serif")
        if i < 4:
            text(a, (604, y + 24), "损 ↓" if i % 2 == 0 else "益 ↓", 14, BRASS, 500, "mm")
    return a


def pic2():
    a = M.Art()
    header(a, "校律", "粗看频谱，细听拍")
    A8.dbfs(a)
    A8.window(a)
    text(a, (210, 150), "两个音很接近时，", 18, BODY, 500, "mm")
    text(a, (210, 176), "响度会一起一伏——这就是“拍”", 18, BODY, 500, "mm", fit=300)
    text(a, (210, 226), "拍频 = 两音频率之差", 22, BRASS_HI, 700, "mm", face="serif")
    text(a, (210, 260), "262 与 266 Hz：每秒约 4 拍", 18, IVORY, 600, "mm")
    text(a, (210, 300), "越接近，拍越慢", 18, BODY, 500, "mm")
    text(a, (210, 334), "看下方能量带，或戴耳机听", 15, MUTED, 500, "mm")
    cx, cy = 470, 270
    text(a, (cx, 140), "黄钟不能还原", 17, (200, 176, 120), 650, "mm", face="serif")

    def sp(t):
        th = math.radians(-90 + 30 * t)
        r = 40 + 2.6 * t
        return (cx + r * math.cos(th), cy + r * math.sin(th))
    a.line([sp(i / 8.0) for i in range(97)], (120, 140, 176, 200), 1.2)
    for k in range(13):
        p = sp(k)
        rr = 3.2 if k in (0, 12) else 2.0
        a.d.ellipse(S((p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr)),
                    fill=(220, 190, 120) if k == 0 else COPPER if k == 12 else (140, 156, 186))
    p0, p12 = sp(0), sp(12)
    a.line([p0, p12], COPPER + (220,), 1.6)
    text(a, (cx, cy + 82), "12 次纯五度 ≠ 7 个八度", 14, (170, 182, 204), 500, "mm", fit=200)
    text(a, (cx + 10, (p0[1] + p12[1]) / 2 + 2), "差 23.5 音分", 14, (220, 140, 110), 600, "lm")
    y = 128
    for col, lab in ((TEAL, "实时"), (ORANGE, "参考"), ((255, 255, 255), "峰值")):
        a.rect((580, y - 5, 590, y + 5), fill=col)
        text(a, (596, y), lab, 15, IVORY, 500, "lm")
        y += 26
    a.line([(582, 206), (630, 206)], BRASS_DIM, 1)
    for i, s_ in enumerate(("粗看", "频谱", "", "细听", "拍频")):
        if s_:
            text(a, (606, 228 + 22 * i), s_, 17, BRASS_HI if i < 2 else IVORY, 650, "mm", face="serif")
    A8.energy_labels(a, size=14)
    return a


def pic3():
    a = M.Art()
    A8.header(a, "同律四声", "展板 3 · 案件二", 3, small=True)
    A8.window(a)
    text(a, (312, 150), "同一音高 · 四种声型", 26, BRASS_HI, 700, "mm")
    text(a, (312, 236), "合成声：差别在谐波", 20, BODY, 600, "mm")
    text(a, (312, 272), "真实乐器：还看起音与衰减", 20, BODY, 600, "mm")
    text(a, (312, 320), "讲解时播放录音", 18, MUTED, 600, "mm")
    for k in range(4):
        x0, y0, x1, y1 = G["cards"][k]
        a.rect((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(20, 36, 62), outline=BRASS_DIM, width=2)
        text(a, (x0 + 11, y0 + 14), str(k + 1), 16, BRASS_HI, 800, "mm")
        v = A8.wave(k)
        a.line([(x0 + 10 + 40 * i / 60.0, y0 + 36 - 10 * v[i]) for i in range(61)], (170, 210, 220), 2.4)
    text(a, (606, 374), "示意", 14, MUTED, 600, "mm")
    return a


def pic4():
    a = M.Art()
    header(a, "律通天下", "多种音乐文化的音阶")
    A8.window(a, fill=(15, 28, 52))
    a.rect((36, 120, 366, 282), fill=(19, 34, 60), outline=BRASS_DIM, width=1)
    for i in range(5):
        a.line([(44, 192 + 28 * i), (358, 192 + 28 * i)], (36, 56, 88), 1)
    text(a, (50, 302), "新法密率 · 十二平均律", 18, BRASS_HI, 700, "lm", face="serif")
    text(a, (50, 326), "明 朱载堉《律学新说》（1584）", 15, BODY, 500, "lm")
    text(a, (50, 350), "半音比 = 2 的 12 次方根 ≈ 1.0595", 15, IVORY, 600, "lm")
    text(a, (472, 132), "五种音阶（音分）", 16, BRASS_HI, 650, "mm")
    y0, ppc = 350, 0.13
    xs = [398, 436, 474, 512, 550]
    for c in (0, 1200):
        a.line([(382, y0 - c * ppc), (566, y0 - c * ppc)], (60, 80, 112), 1)
    for k, ((lab, cents, cls), x) in enumerate(zip(A8.SCALES, xs)):
        text(a, (x, 150 if k % 2 == 0 else 166), lab[0], 14, IVORY, 600, "mm")       # staggered: 阿拉伯 is 3 wide
        a.line([(x, y0), (x, y0 - 1212.3 * ppc)], (70, 92, 128), 1)
        for cc in cents:
            y = y0 - cc * ppc
            a.d.ellipse(S((x - 3.2, y - 3.2, x + 3.2, y + 3.2)), fill=A8.CLS_COL[cls])
    text(a, (382, y0 + 14), "0", 14, MUTED, 500, "lm")
    text(a, (382, y0 - 1200 * ppc - 9), "1200", 14, MUTED, 500, "lm")
    text(a, (606, 128), "图例", 15, BRASS, 600, "mm")
    for i, (cls, lab) in enumerate(((0, "理论"), (1, "近似"), (2, "测音"))):
        y = 154 + 26 * i
        a.d.ellipse(S((580, y - 4, 588, y + 4)), fill=A8.CLS_COL[cls])
        text(a, (594, y), lab, 15, IVORY, 500, "lm")
    return a


# ------------------------------------------------------------------ 5. pages
def pages(cur, new):
    tgt = M.dbcodes(M.tone(393), False)
    mix = M.dbcodes(M.tone(393, rms=0.05) + M.tone(396, rms=0.05), False)
    e_mix, e_one = M.energy(True, 4.0), M.energy(False)
    hum = M.dbcodes(M.tone(389, 3, rms=0.04), False)
    sq, saw = M.dbcodes(M.tone(393, 2), True), M.dbcodes(M.tone(393, 3), True)
    P = []
    # (name, current image, new image)
    for i, (r2, prog, r3, x, zm) in enumerate((
            ("当前声音 262 Hz", "五声上行 宫商角徵羽", "观测峰 约262.0 Hz", M.tone(262), "原图 1280×960"),
            ("当前声音 双音 262+266 Hz", "拍频 262+266 Hz", "混音峰 约263.7 Hz",
             M.tone(262, rms=0.05) + M.tone(266, rms=0.05), "原图 640×480"),
            ("当前声音 393 Hz", "同律四声 徵 393 Hz", "观测峰 约393.0 Hz", M.tone(393, 2), "原图 320×240"),
            ("当前声音 330 Hz", "音阶 2/5 十二平均律", "观测峰 约330.0 Hz", M.tone(330), "原图 640×480"))):
        base = {0: ("展板讲解", "w"), 5: ("-/+ 换图  听 自动  确认 频谱  长按确认 返回", "w")}
        ml = "图%d/4 自动" % (i + 1)
        P.append(("展板%d-讲解（频谱默认关）" % (i + 1), cur["PIC%d-展板纯图" % (i + 1)],
                  compose(new[i], "媒体", base, dict(mline=ml, prog=prog, zm=zm))))
        if i == 1:
            r = dict(base)
            r[2] = (r2, "t")
            r[3] = (r3, "w")
            r[7] = ("能量", "y")
            P.append(("展板2-讲解（按确认开频谱）", cur["PIC2-展板频谱叠加"],
                      compose(new[1], "媒体", r, dict(mline=ml, prog=prog, zm=zm, bars=1, energy=e_mix,
                                                    live=M.dbcodes(x, True), wide=True))))
    P.append(("首页-选中展板讲解", cur["PIC1-游戏页"],
              compose(new[0], "首页", {6: ("按确认进入讲解", "y"), 4: (" 互动破案   [展板讲解]", "t"),
                                     5: ("-/+ 选择  确认 进入  听 现场采音", "w")}, {})))
    P.append(("首页-选中互动破案", None,
              compose(new[0], "首页", {6: ("按确认开始破案", "y"), 4: ("[互动破案]   展板讲解 ", "t"),
                                     5: ("-/+ 选择  确认 进入  听 现场采音", "w")}, {})))
    P.append(("案件一-音高卷宗", cur["PIC2-游戏页"],
              compose(new[1], "音高卷宗", {0: ("试听:对照混音", "w"), 1: ("用时 1:24", "w"),
                                       2: ("你的声音 396 Hz", "t"), 3: ("混音峰 约394.5 Hz", "w"),
                                       4: ("听拍频起伏  按+/-细调  按确认提交", "o"), 7: ("拍频", "y")},
                      dict(bars=1, ref=tgt, energy=e_mix, live=mix))))
    P.append(("案件一-通过横幅", None,
              compose(new[1], "音高卷宗", {0: ("试听:你的声音", "w"), 1: ("用时 1:31", "w"),
                                       2: ("完全对齐:徵 393 Hz", "t"), 6: ("音高对准!", "y"), 7: ("能量", "y")},
                      dict(bars=1, ref=tgt, energy=e_one, live=tgt))))
    P.append(("现场采音", cur["PIC2-现场采音"],
              compose(new[1], "音高卷宗", {0: ("现场采音", "w"), 1: ("增益 +18 dB", "w"), 2: ("目标 徵 393 Hz", "t"),
                                       3: ("基频估计 388.6 Hz", "w"), 4: ("比目标低 4.4 Hz", "o"),
                                       5: ("听 试听目标  -/+ 换目标  长按确认 返回", "w")},
                      dict(bars=1, energy=e_one, live=hum))))
    P.append(("按键弹奏-跟谱", None,
              compose(new[1], "音高卷宗", {0: ("律制:三分损益", "w"), 1: ("跟谱 5/22", "t"), 2: ("当前声音 393 Hz", "t"),
                                       3: ("观测峰 约393.0 Hz", "w"), 4: ("下一个音:低羽 S2", "y"),
                                       5: ("跟谱:茉莉花  S15 停止", "w"), 6: ("按对了", "t"), 7: ("能量", "y")},
                      dict(bars=1, energy=e_one, live=tgt))))
    P.append(("案件二-音色卷宗", cur["PIC3-游戏页"],
              compose(new[2], "音色卷宗", {0: ("试听:你的声音", "w"), 1: ("用时 0:41", "w"), 2: ("基频 徵 393 Hz", "t"),
                                       3: ("候选 3/4:方音源", "t"), 4: ("按+/-换候选  看谐波的位置", "o"),
                                       7: ("能量", "y")},
                      dict(bars=1, ref=saw, energy=e_one, live=sq, wide=True, card=3))))
    P.append(("结案报告", cur["PIC4-游戏页"],
              compose(new[3], "结案报告", {0: ("破案!", "y"), 1: ("目标:徵 393 Hz 齿音源", "w"),
                                       2: ("案件一 0:52 1次 完全对齐", "w"), 3: ("案件二 1:10 2次", "w"),
                                       4: ("观测峰 约393.0 Hz", "w"), 5: ("回顾:徵 = 宫 × 3/2（三分损一）", "t"),
                                       7: ("按确认再次开始  18", "w")}, {})))
    return P


def pair(title, a, b, path):
    W = Image.new("RGB", (640 * 2 + 30, 480 + 40), (24, 24, 28))
    d = ImageDraw.Draw(W)
    f = _font(20, 600)
    d.text((10, 8), "现状（S8 候选美术稿 + Unifont 16 px）", font=f, fill=(200, 200, 200))
    d.text((670, 8), "方案：" + title, font=f, fill=(255, 220, 140))
    if a is not None:
        W.paste(a, (0, 40))
    else:
        d.text((180, 260), "（现状无此页的模拟）", font=f, fill=(140, 140, 140))
    W.paste(b, (670, 40))
    W.save(path)


def glyph_sheet():
    W = Image.new("RGB", (1000, 300), (17, 33, 60))
    px = np.asarray(W).astype(np.int32).copy()
    M.uni_draw(px, 20, 20, "现状 Unifont 16 px：听拍频起伏,按+/-细调", (255, 255, 255))
    M.uni_draw(px, 20, 50, "现状 2 倍：音高对准!", (255, 208, 64), 2)
    draw_aa(px, 20, 110, "方案 24 px：听拍频起伏  按+/-细调  262 Hz", (255, 255, 255), 24)
    draw_aa(px, 20, 150, "方案 32 px：音高对准!  按确认进入讲解", (255, 208, 64), 32)
    im = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8))
    big = im.crop((0, 100, 500, 200)).resize((1000, 200), Image.NEAREST)
    out = Image.new("RGB", (1000, 520), (24, 24, 28))
    out.paste(im, (0, 0))
    out.paste(big, (0, 310))
    out.save(os.path.join(ROOT, "字形", "字形样张.png"))


def t0_bmp(arts):
    """T0: the cards' PIC1..4.BMP (sizes as the S8 art: 1280x960 / 640 / 320 / 640), same path as make_art_s8.main"""
    out = os.path.join(ROOT, "T0-上卡BMP")
    os.makedirs(out, exist_ok=True)
    src = [arts[0].im, arts[1].done(), A8.pic3_native(arts[2].done()), arts[3].done()]
    for i, (im, sz) in enumerate(zip(src, [(1280, 960), (640, 480), (320, 240), (640, 480)])):
        A8.save_bmp(im, os.path.join(out, "PIC%d.BMP" % (i + 1)), sz)


def main():
    n, small = inventory()
    cur = {}
    for f in os.listdir(os.path.join(ART8, "状态")):
        cur[f[:-4]] = Image.open(os.path.join(ART8, "状态", f)).convert("RGB")
    arts = [pic1(), pic2(), pic3(), pic4()]
    new = [A8.mean_down(arts[0].im), arts[1].done(), A8.bilinear_up(A8.pic3_native(arts[2].done())), arts[3].done()]
    for i, im in enumerate(new):
        im.save(os.path.join(ROOT, "方案底图", "PIC%d.png" % (i + 1)))
    P = pages(cur, new)
    for k, (t, a, b) in enumerate(P):
        pair(t, a, b, os.path.join(ROOT, "预览", "%02d-%s.png" % (k + 1, t)))
    cols = 3
    rows = (len(P) + cols - 1) // cols
    sh = Image.new("RGB", (cols * 650, rows * 520), (24, 24, 28))
    d = ImageDraw.Draw(sh)
    for k, (t, a, b) in enumerate(P):
        x, y = (k % cols) * 650, (k // cols) * 520
        d.text((x + 6, y + 8), "%02d %s" % (k + 1, t), font=_font(20, 600), fill=(255, 220, 140))
        sh.paste(b, (x, y + 36))
    sh.save(os.path.join(ROOT, "预览", "总览.png"))
    glyph_sheet()
    t0_bmp(arts)
    print("CLARITY PREVIEW: %d pages; current BMP text items %d (%d below 12 px)" % (len(P), n, small))


if __name__ == "__main__":
    main()
