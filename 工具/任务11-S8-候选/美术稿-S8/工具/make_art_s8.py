"""任务11-S8：正式四图（听律主题）的可审阅稿与叠加状态预览。不碰 TF 卡、不碰任何工程目录。

  python3 -B make_art_s8.py

输出（../ 即 美术稿-S8/）：
  底图/PIC1.BMP 1280x960（展板 1 律从何来：细线、小字多 -> 2x2 均值缩小）
  底图/PIC2.BMP  640x480（展板 2 校律）
  底图/PIC3.BMP  320x240（展板 3 同律四声：大色块、大字 -> 双线性放大）
  底图/PIC4.BMP  640x480（展板 4 律通天下）
  底图/备选640/PIC1.BMP、PIC3.BMP   同内容的 640x480 版（= 显示模拟，回退或对比用）
  显示模拟/PIC1-4.png               按 RTL 缩放模型（与 任务11-S8/工具/gen_scale8.py 相同的公式）逐像素算出的
                                   SDRAM 640x480 图，即屏上实际底图（不含 OSD）
  状态/*.png、总览-*.png             游戏页 / 展板纯图 / 展板频谱叠加（PIC2 另有现场采音页，PIC4 另有“结案回顾”候选行）

叠加沿用 下一阶段方案-20261027/工具/make_art_s5.py 的 S4 显示规则模拟（数据区与行框底图 >> 2、柱、参考、能量带、
A 状态框、A 媒体行），另加 S7 节目行（R 632 / y 94）与 d18 缩放信息行（右端 x 508 / y 52，候选，未构建）。
行表：任务08-S4/工具/layout_s4.py（与 任务11-S8/工具/layout_s4.py 逐字节相同）。频谱与能量为合成示例，非实板。
文案与数值来源：产品整体设计-修订1 §2.1–2.4、实施契约-修订2 §6、任务11-S8/生成/节目表.md。出处行待 Codex 最终核对。
字体：Noto Sans SC / Noto Serif SC（SIL OFL 1.1）；OSD 模拟用 Unifont（与 A 字库同源）。
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(ART, "..", ".."))
sys.path.insert(0, os.path.join(WORK, "下一阶段方案-20261027", "工具"))
import make_art_s5 as M  # noqa: E402

L, G, S, SS = M.L, M.G, M.S, M.SS
NAVY0, PANEL, HEAD = M.NAVY0, M.PANEL, M.HEAD
BRASS, BRASS_HI, BRASS_DIM, IVORY, MUTED = M.BRASS, M.BRASS_HI, M.BRASS_DIM, M.IVORY, M.MUTED
TEAL, ORANGE = M.TEAL, M.ORANGE
PATINA = (62, 112, 100)                  # bronze green (bells)
PATINA_HI = (120, 170, 150)
COPPER = (214, 120, 84)                  # 测音平均（PIC4）
FAINT1, FAINT2 = (120, 140, 170), (96, 114, 142)
SERIF = "C:/Windows/Fonts/NotoSerifSC-VF.ttf"
for sub in ("底图", os.path.join("底图", "备选640"), "显示模拟", "状态"):
    os.makedirs(os.path.join(ART, sub), exist_ok=True)


def serif(size, weight=600):
    f = ImageFont.truetype(SERIF, int(round(size * SS)))
    f.set_variation_by_axes([weight])
    return f


def width(s, size, weight=500, face="sans"):
    f = serif(size, weight) if face == "serif" else M.font(size, weight)
    return f.getlength(s) / SS


def text(a, xy, s, size, fill, weight=500, anchor="la", face="sans", fit=None):
    """fit = max width (px, 640 space): shrink the size until it fits."""
    if fit:
        while size > 6 and width(s, size, weight, face) > fit:
            size -= 0.5
    if face == "serif":
        a.d.text(S(xy), s, font=serif(size, weight), fill=fill, anchor=anchor)
    else:
        a.d.text(S(xy), s, font=M.font(size, weight), fill=fill, anchor=anchor)
    return size


# ------------------------------------------------------------------ common furniture
def bell_icon(a, cx, top, w, h, fill, outline=None, studs=True):
    """甬钟 silhouette: handle, trapezoid body, concave mouth."""
    a.rect((cx - w * 0.07, top - h * 0.28, cx + w * 0.07, top + 1), fill=fill)
    a.d.ellipse(S((cx - w * 0.14, top - h * 0.18, cx + w * 0.14, top - h * 0.08)), outline=fill, width=max(1, S(1)))
    pts = [(cx - w * 0.31, top), (cx + w * 0.31, top), (cx + w * 0.5, top + h)]
    for i in range(1, 12):
        t = i / 12.0
        pts.append((cx + w * 0.5 - w * t, top + h - h * 0.16 * math.sin(math.pi * t)))
    pts.append((cx - w * 0.5, top + h))
    a.d.polygon([S(p) for p in pts], fill=fill, outline=outline)
    if studs and w >= 14:
        hi = tuple(min(255, c + 45) for c in fill[:3])
        a.line([(cx - w * 0.36, top + h * 0.52), (cx + w * 0.36, top + h * 0.52)], hi + (160,), 0.8)
        for row in range(3):
            for side in (-1, 1):
                for k in range(2):
                    x = cx + side * (w * 0.16 + k * w * 0.12)
                    y = top + h * (0.14 + 0.12 * row)
                    r = max(0.6, w * 0.025)
                    a.d.ellipse(S((x - r, y - r, x + r, y + r)), fill=hi)


def header(a, board, sub, n, small=False):
    a.rect((0, 0, 640, 46), fill=HEAD + (235,))
    a.line([(0, 46), (640, 46)], BRASS_DIM, 1)
    a.line([(12, 43), (444, 43)], BRASS + (80,), 1)
    bell_icon(a, 26, 14, 20, 22, BRASS, studs=not small)
    if small:                              # PIC3 (320 source): one big sans line, no thin strokes
        text(a, (46, 23), "听律", 20, IVORY, 700, "lm")
        text(a, (98, 23), board, 20, BRASS_HI, 700, "lm")
        text(a, (440, 23), sub, 14, BRASS, 600, "rm")
        return
    text(a, (46, 23), "听律", 21, IVORY, 700, "lm", face="serif")
    a.line([(96, 13), (96, 33)], BRASS_DIM, 1)
    text(a, (106, 23), board, 19, BRASS_HI, 600, "lm", face="serif")
    text(a, (440, 17), sub, 11, BRASS, 500, "rm")
    text(a, (440, 32), "展板 %d / 4" % n, 9, MUTED, 400, "rm")


def window(a, fill=PANEL, energy_box=True):
    a.rect((52, 114, 572, 366), fill=fill)
    a.rect((50, 112, 574, 368), outline=BRASS_DIM, width=1)
    if energy_box:
        a.rect((52, 386, 572, 424), fill=fill)
        a.rect((50, 384, 574, 426), outline=BRASS_DIM, width=1)
    a.rect((52, 368, 572, 384), fill=(9, 17, 33))


def dbfs(a, xr=38, ticks=True):
    text(a, (xr, 104), "dBFS", 9, MUTED, 500, "rm")
    for i in range(7):
        y = 120 + 40 * i
        text(a, (xr, y), "0" if i == 0 else "-%d" % (10 * i), 10, MUTED, 500, "rm")
        if ticks:
            a.line([(41, y), (50, y)], MUTED + (160,), 1)


def energy_labels(a, size=9):
    text(a, (38, 398), "能量", size, MUTED, 500, "rm")


# ------------------------------------------------------------------ PIC1 律从何来（1280x960 source）
PIPES = [("宫", 81, 1), ("商", 72, 3), ("角", 64, 5), ("徵", 54, 2), ("羽", 48, 4)]   # (name, length, 生律次序)
WU = [("宫", "1/1", "262", 262), ("商", "9/8", "294.75", 295), ("角", "81/64", "331.59", 332),
      ("徵", "3/2", "393", 393), ("羽", "27/16", "442.13", 442)]


def pipe(a, cx, top, length, w=18):
    for i in range(int(w * SS)):
        t = (i + 0.5) / (w * SS)
        k = 0.35 + 0.65 * math.sin(math.pi * t) ** 0.7
        col = (int(70 + 150 * k), int(48 + 120 * k), int(22 + 70 * k))
        x = cx - w / 2 + i / SS
        a.d.line([S((x, top)), S((x, top + length))], fill=col, width=1)
    a.d.ellipse(S((cx - w / 2, top - 3, cx + w / 2, top + 3)), fill=(40, 26, 12), outline=BRASS_HI)
    for j in range(1, int(length // 38) + 1):
        y = top + 38 * j - 8
        if y < top + length - 6:
            a.line([(cx - w / 2, y), (cx + w / 2, y)], (90, 60, 26), 1)
            a.line([(cx - w / 2, y + 1), (cx + w / 2, y + 1)], (236, 200, 130, 140), 0.6)


# 五声标识色（只用于主题讲解层，不进数据区语义）：参考传统五行对应并作显示调整（宫土黄、商金白、角木青、徵火赤、羽水黑；
# 黑在深底上改用玄紫）。避开实时 00E0A0、参考 FF9000、峰值白和能量金的含义；出处待核（说明 §5）。
WUXING = {"宫": (226, 186, 92), "商": (200, 208, 218), "角": (96, 152, 216), "徵": (214, 84, 62), "羽": (156, 124, 210)}
JIANPU = {"宫": "1", "商": "2", "角": "3", "徵": "5", "羽": "6"}


def pic1():
    a = M.Art()
    header(a, "律从何来", "五个音，怎样从一支律管算出来？", 1)
    window(a, fill=(13, 24, 46), energy_box=False)
    # left: five pipes in pitch order; above each hook its 简谱 degree, below the name in its colour and the length
    a.line([(64, 134), (326, 134)], BRASS, 2)
    for x in (64, 326):
        a.line([(x, 128), (x, 140)], BRASS, 2)
    k = 2.15
    for i, (nm, ln, order) in enumerate(PIPES):
        cx = 88 + 56 * i
        col = WUXING[nm]
        text(a, (cx, 123), JIANPU[nm], 11, col, 800, "mm")
        a.line([(cx, 134), (cx, 144)], BRASS_DIM, 1)
        pipe(a, cx, 146, ln * k)
        a.d.ellipse(S((cx - 9, 146 - 4, cx + 9, 146 + 4)), outline=col, width=S(1.4))
        text(a, (cx, 336), nm, 17, col, 700, "mm", face="serif")
        text(a, (cx, 356), "长 %d" % ln, 10, IVORY, 600, "mm")
    # right: 曾侯乙编钟 rack (top), rule and table (bottom)
    a.rect((344, 120, 566, 366), fill=(16, 30, 56, 200), outline=(40, 60, 92), width=1)
    a.line([(354, 130), (556, 130)], (150, 110, 60), 3)
    a.line([(354, 136), (556, 136)], (110, 80, 44), 1.5)
    for x in (356, 554):
        a.line([(x, 126), (x, 200)], (130, 96, 52), 3)
    bx = 372
    for j, (bw, bh) in enumerate(((26, 34), (24, 32), (22, 29), (20, 27), (18, 24), (16, 22), (14, 19), (12, 17))):
        cx = bx + bw / 2
        a.line([(cx, 136), (cx, 146)], (130, 96, 52), 1)
        bell_icon(a, cx, 152, bw, bh, PATINA, outline=None)
        bx += bw + 3
    text(a, (455, 199), "曾侯乙编钟（示意剪影）", 9, MUTED, 400, "mm")
    text(a, (455, 210), "中心音区十二个半音齐备", 8, MUTED, 400, "mm")
    a.line([(354, 217), (556, 217)], BRASS_DIM, 1)
    text(a, (356, 228), "三分损益", 13, BRASS_HI, 700, "lm", face="serif")
    text(a, (440, 228), "管长与音高（理想化示意）", 9, MUTED, 400, "lm", fit=118)
    text(a, (356, 246), "三分损一：管长 × 2/3，音高 × 3/2", 10, IVORY, 500, "lm", fit=200)
    text(a, (356, 262), "三分益一：管长 × 4/3，音高 × 3/4", 10, IVORY, 500, "lm", fit=200)
    cols = (364, 404, 470, 534)
    for c, h in zip(cols, ("音", "理论比值", "理论值 Hz", "本机 Hz")):
        text(a, (c, 280), h, 9, MUTED, 500, "mm")
    a.line([(352, 287), (558, 287)], (60, 80, 110), 1)
    for r, (nm, ratio, th, hz) in enumerate(WU):
        y = 296 + 12 * r
        text(a, (cols[0], y), nm, 10, WUXING[nm], 700, "mm", face="serif")
        text(a, (cols[1], y), ratio, 10, BRASS_HI, 500, "mm")
        text(a, (cols[2], y), th, 10, IVORY, 400, "mm")
        text(a, (cols[3], y), str(hz), 10, IVORY, 600, "mm")
    text(a, (455, 359), "本展台取宫 = 262 Hz，先按理论比值计算再取整", 8, MUTED, 400, "mm", fit=206)
    # rail: generation order (not pitch order): coloured dots and the step between them, no numbers
    text(a, (604, 124), "生律次序", 9, BRASS, 600, "mm")
    seq = (("宫", "81"), ("徵", "54"), ("商", "72"), ("羽", "48"), ("角", "64"))
    for i, (nm, ln) in enumerate(seq):
        y = 144 + 42 * i
        a.d.ellipse(S((590, y - 4, 598, y + 4)), fill=WUXING[nm])
        text(a, (606, y), nm, 12, WUXING[nm], 700, "lm", face="serif")
        text(a, (604, y + 13), "管长 " + ln, 8, MUTED, 400, "mm")
        if i < 4:
            text(a, (604, y + 27), "损一 ↓" if i % 2 == 0 else "益一 ↓", 8, BRASS, 500, "mm")
    text(a, (604, 342), "配色参考传统", 7, MUTED, 400, "mm", fit=58)
    text(a, (604, 352), "对应并作显示", 7, MUTED, 400, "mm", fit=58)
    text(a, (604, 362), "调整", 7, MUTED, 400, "mm")
    # rail below the window, between media row 7 (574..638 x 396..412) and HOME row 7 (568..632 x 452..468):
    # the invitation to the microphone page
    text(a, (604, 421), "换你来", 11, BRASS_HI, 700, "mm", face="serif")
    text(a, (604, 435), "首页按 听", 8, IVORY, 500, "mm")
    text(a, (604, 446), "唱一个长音", 8, IVORY, 500, "mm")
    # bottom-left: sources of the numbers and the order
    text(a, (14, 440), "律数与生律次序：《史记·律书》", 8, MUTED, 400, "lm", fit=142)
    text(a, (14, 456), "另：《管子·地员》先益后损，徵 108 羽 96", 8, MUTED, 400, "lm", fit=142)
    return a


# ------------------------------------------------------------------ PIC2 校律（640x480）
def pic2():
    a = M.Art()
    header(a, "校律", "粗看频谱 · 细听拍频", 2)
    dbfs(a)
    window(a)
    text(a, (312, 146), "粗看频谱，细听拍", 20, FAINT1, 600, "mm", face="serif")
    text(a, (66, 250), "两个近频音叠加，响度周期起伏，这就是“拍”", 13, FAINT2, 400, "lm", fit=340)
    text(a, (66, 274), "拍频 = 两音频率之差：262 + 266 Hz，约每秒 4 拍", 13, FAINT2, 400, "lm", fit=340)
    text(a, (66, 298), "两音越接近，拍越慢；理想同频时不再有周期性的拍", 13, FAINT2, 400, "lm", fit=340)
    text(a, (66, 330), "看下方能量带的起伏，或戴耳机细听", 11, FAINT2, 400, "lm")
    # 黄钟不能还原：twelve pure fifths folded into one octave never close the circle
    # (each step one pure fifth folded into the octave = 1/12 turn; the radius grows with the accumulated
    # excess over equal fifths, exaggerated, so after twelve steps the spiral misses its start)
    cx, cy = 494, 304
    text(a, (cx, 226), "黄钟不能还原", 11, (150, 130, 96), 600, "mm", face="serif")

    def sp(t):
        th = math.radians(-90 + 30 * t)
        r = 28 + 1.9 * t
        return (cx + r * math.cos(th), cy + r * math.sin(th))

    curve = [sp(i / 8.0) for i in range(12 * 8 + 1)]
    a.line(curve, (100, 118, 150, 170), 0.9)
    for kk in range(13):
        p = sp(kk)
        rr = 2.4 if kk in (0, 12) else 1.5
        col = (200, 170, 110) if kk == 0 else COPPER if kk == 12 else (130, 146, 176)
        a.d.ellipse(S((p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr)), fill=col)
    p0, p12 = sp(0), sp(12)
    a.line([p0, p12], COPPER + (200,), 1.2)
    text(a, (cx, p0[1] + 10), "黄钟", 8, (170, 150, 110), 500, "mm")
    text(a, (cx - 6, p12[1] - 1), "第 12 次", 8, (190, 120, 96), 500, "rm")
    text(a, (cx + 6, (p0[1] + p12[1]) / 2), "差 23.46 音分", 8, (190, 120, 96), 500, "lm")
    text(a, (cx, 350), "十二次纯五度比七个八度高 23.46 音分", 8, (120, 132, 156), 400, "mm", fit=150)
    text(a, (cx, 361), "约 3.6 Hz，本机以 262 / 266 Hz 示范", 8, (120, 132, 156), 400, "mm", fit=150)
    # rail
    y = 124
    for col, lab in ((TEAL, "实时"), (ORANGE, "参考"), ((255, 255, 255), "峰值")):
        a.rect((582, y - 4, 590, y + 4), fill=col)
        text(a, (596, y), lab, 10, IVORY, 500, "lm")
        y += 20
    a.line([(582, 190), (630, 190)], BRASS_DIM, 1)
    for i, s_ in enumerate(("粗看", "频谱", "", "细听", "拍频")):
        if s_:
            text(a, (606, 208 + 17 * i), s_, 12, BRASS_HI if i < 2 else IVORY, 600, "mm", face="serif")
    a.line([(582, 300), (630, 300)], BRASS_DIM, 1)
    text(a, (606, 316), "拍频", 9, MUTED, 500, "mm")
    text(a, (606, 330), "= 频率差", 9, MUTED, 500, "mm")
    energy_labels(a)
    return a


# ------------------------------------------------------------------ PIC3 同律四声（320x240 source）
def wave(model, n=60):
    out = []
    for i in range(n + 1):
        ph = 2 * math.pi * i / n
        if model == 0:
            v = math.sin(ph)
        elif model == 1:
            v = 2 / math.pi * math.asin(math.sin(ph))
        elif model == 2:
            v = 1.0 if math.sin(ph) >= 0 else -1.0
        else:
            v = 1 - 2 * ((i / n + 0.5) % 1.0)
        out.append(v)
    return out


def pic3():
    a = M.Art()
    header(a, "同律四声", "展板 3 · 案件二", 3, small=True)
    window(a)
    text(a, (312, 150), "同一音高 · 四种声型", 26, FAINT1, 700, "mm")
    text(a, (312, 252), "合成声：差别在谐波", 20, FAINT2, 600, "mm")
    text(a, (312, 288), "真实乐器：还看起音与衰减", 20, FAINT2, 600, "mm")
    text(a, (312, 330), "展板讲解时播放真实乐器录音", 16, FAINT2, 600, "mm")
    for k in range(4):
        x0, y0, x1, y1 = G["cards"][k]
        a.rect((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(20, 36, 62), outline=BRASS_DIM, width=2)
        text(a, (x0 + 11, y0 + 14), str(k + 1), 16, BRASS_HI, 800, "mm")
        v = wave(k)
        pts = [(x0 + 10 + 40 * i / 60.0, y0 + 36 - 10 * v[i]) for i in range(61)]
        a.line(pts, (170, 210, 220), 2.4)
    text(a, (606, 374), "示意", 14, MUTED, 600, "mm")
    return a


DIG = {"0": "111101101101111", "1": "010110010010111", "2": "111001111100111", "3": "111001111001111",
       "4": "101101111001001", "5": "111100111001111", "6": "111100111101111", "-": "000000111000000",
       "d": "001001111101111", "B": "110101110101110"}


def pic3_native(im640):
    """640 artwork -> 320 source (2x2 mean), then crisp 1-px furniture drawn at 320."""
    a = np.asarray(im640).astype(np.int32)
    s = ((a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2] + 2) >> 2)
    s = s.astype(np.uint8).copy()

    def hline(y, x0, x1, c):
        s[y, x0:x1 + 1] = c

    def vline(x, y0, y1, c):
        s[y0:y1 + 1, x] = c

    for (x0, y0, x1, y1) in ((25, 56, 287, 184), (25, 192, 287, 213)):
        hline(y0, x0, x1, BRASS_DIM); hline(y1, x0, x1, BRASS_DIM)
        vline(x0, y0, y1, BRASS_DIM); vline(x1, y0, y1, BRASS_DIM)

    def glyphs(xr, yc, txt):
        x = xr - 4 * len(txt) + 1
        for ch in txt:
            g = DIG[ch]
            for r in range(5):
                for c in range(3):
                    if g[3 * r + c] == "1":
                        s[yc - 2 + r, x + c] = MUTED
            x += 4

    glyphs(19, 52, "dB")
    for i in range(7):
        y = 60 + 20 * i
        glyphs(19, y, "0" if i == 0 else "-%d" % (10 * i))
        hline(y, 20, 24, MUTED)
    return Image.fromarray(s)


# ------------------------------------------------------------------ PIC4 律通天下（640x480）
SCALES = [  # (two-line label, cents (from the theory / source), class: 0 theory, 1 textbook approx., 2 measured mean)
    (("中国", "五声"), [0, 203.9, 407.8, 702.0, 905.9, 1200], 0),
    (("十二", "平均律"), [0, 200, 400, 500, 700, 900, 1100, 1200], 0),
    (("日本", "都节"), [0, 100, 500, 700, 800, 1200], 1),
    (("印尼", "slendro"), [0, 232.8, 471.6, 717.1, 960.7, 1212.3], 2),
    (("阿拉伯", "Rast"), [0, 200, 350, 500, 700, 900, 1050, 1200], 1),
]
CLS_COL = {0: BRASS_HI, 1: IVORY, 2: COPPER}


def pic4():
    a = M.Art()
    header(a, "律通天下", "新法密率 · 多种音乐文化的音阶", 4)
    window(a, fill=(15, 28, 52))
    # left top: quiet record sheet behind report rows 1-5 (x 40-360, y 134-230; candidate row 6 y 234-250)
    a.rect((38, 128, 366, 254), fill=(19, 34, 60), outline=BRASS_DIM, width=1)
    for i in range(7):
        a.line([(44, 150 + 20 * i - (2 if i == 6 else 0)), (358, 150 + 20 * i - (2 if i == 6 else 0))], (36, 56, 88), 1)
    # left bottom: 朱载堉
    text(a, (52, 274), "新法密率", 17, BRASS_HI, 700, "lm", face="serif")
    text(a, (136, 276), "十二平均律", 11, IVORY, 500, "lm", face="serif")
    text(a, (232, 276), "2 的 12 次方根 ≈ 1.059 463 094 359", 11, IVORY, 600, "lm", fit=134)
    body = ["明代朱载堉在《律学新说》（1584）中创立“新法密率”，",
            "以 2 的 12 次方根精确计算十二平均律。",
            "国务院新闻办公室网站《中国关键词：五音十二律》",
            "（2024）称其为世界律学史上的首创。"]
    for i, ln in enumerate(body):
        text(a, (52, 298 + 15 * i), ln, 10, IVORY if i < 2 else MUTED, 400, "lm", fit=310)
    text(a, (52, 358), "角 332 Hz 对平均律大三度 330 Hz：差 2 Hz，同时响约每秒 2 拍", 9, BRASS_HI, 500, "lm",
         fit=312)
    # right: cents ladders
    text(a, (474, 126), "音阶示范（单位：音分，宫 = 262 Hz）", 9, BRASS_HI, 600, "mm", fit=186)
    y0, ppc = 312, 0.112
    xs = [398, 436, 474, 512, 550]
    for c in (0, 1200):
        y = y0 - c * ppc
        a.line([(382, y), (566, y)], (60, 80, 112), 1)
    for (lab, cents, cls), x in zip(SCALES, xs):
        text(a, (x, 142), lab[0], 9, IVORY, 600, "mm")
        text(a, (x, 153), lab[1], 8 if len(lab[1]) > 4 else 9, IVORY, 600, "mm")
        a.line([(x, y0), (x, y0 - 1212.3 * ppc)], (70, 92, 128), 1)
        for cc in cents:
            y = y0 - cc * ppc
            a.d.ellipse(S((x - 2.6, y - 2.6, x + 2.6, y + 2.6)), fill=CLS_COL[cls])
    text(a, (xs[3] + 6, y0 - 1212.3 * ppc - 6), "1212", 7, COPPER, 600, "lm")
    text(a, (xs[4] - 5, y0 - 350 * ppc), "350", 7, IVORY, 500, "rm")
    text(a, (382, y0 + 8), "0", 7, MUTED, 400, "lm")
    text(a, (382, y0 - 1200 * ppc - 7), "1200（八度）", 7, MUTED, 400, "lm")
    note = ["slendro：Gadjah Mada 大学 28 套甘美兰测音的平均音程",
            "（Polansky 等整理），移调到宫 = 262 Hz 示范；",
            "不是某套乐器的实测频率，各套甘美兰调音不同"]
    for i, ln in enumerate(note):
        text(a, (380, 330 + 11 * i), ln, 8, MUTED, 400, "lm", fit=190)
    # rail: legend
    text(a, (606, 126), "图例", 9, BRASS, 600, "mm")
    for i, (cls, lab) in enumerate(((0, "理论值"), (1, "教材近似"), (2, "测音平均"))):
        y = 146 + 22 * i
        a.d.ellipse(S((581, y - 3, 587, y + 3)), fill=CLS_COL[cls])
        text(a, (591, y), lab, 9, IVORY, 500, "lm", fit=44)
    a.line([(582, 212), (630, 212)], BRASS_DIM, 1)
    for i, s_ in enumerate(("八度", "= 1200", "音分", "", "半音", "= 100")):
        if s_:
            text(a, (606, 228 + 14 * i), s_, 9, MUTED, 500, "mm")
    return a


# ------------------------------------------------------------------ RTL scaling model (gen_scale8.py)
def mean_down(img):
    a = np.asarray(img).astype(np.int32)
    return Image.fromarray(((a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2] + 2) >> 2).astype(np.uint8))


def bilinear_up(img):
    s = np.asarray(img).astype(np.int32)
    h, w = s.shape[:2]
    out = np.zeros((2 * h, 2 * w, 3), dtype=np.int32)
    yn = np.minimum(np.arange(h) + 1, h - 1)
    xn = np.minimum(np.arange(w) + 1, w - 1)
    for i in (0, 1):
        for j in (0, 1):
            y1 = yn if i else np.arange(h)
            x1 = xn if j else np.arange(w)
            out[i::2, j::2] = (s + s[y1][:, np.arange(w)] + s[:, x1] + s[y1][:, x1] + 2) >> 2
    return Image.fromarray(out.astype(np.uint8))


# ------------------------------------------------------------------ S7 / S8 additions to the S4 overlay model
def s8_extra(img, prog=None, zm=None, review=None):
    px = np.asarray(img).astype(np.int32).copy()
    if prog:
        n = M.uni_cells(prog)
        x0 = 632 - 8 * n
        px[92:110, x0 - 4:632] >>= 2
        M.uni_draw(px, x0, 94, prog, (255, 255, 255))
    if zm:                                 # d18 candidate: right end x 508, box x0 - 4 .. 511 / y 50..67
        n = M.uni_cells(zm)
        x0 = 508 - 8 * n
        px[50:68, x0 - 4:512] >>= 2
        M.uni_draw(px, x0, 52, zm, (144, 144, 144))
    if review:                             # closing-review candidate (report row 6 at 40 / 234), not built
        n = M.uni_cells(review)
        px[234:250, 40:40 + 8 * n] >>= 2
        M.uni_draw(px, 40, 234, review, (0, 224, 160))
    return Image.fromarray(np.clip(px, 0, 255).astype(np.uint8))


def states(disp):
    tgt = M.dbcodes(M.tone(393), False)
    mix = M.dbcodes(M.tone(393, rms=0.05) + M.tone(396, rms=0.05), False)
    e_mix, e_one = M.energy(True, 4.0), M.energy(False)
    hum = M.dbcodes(M.tone(389, 3, rms=0.04), False)
    sq, saw = M.dbcodes(M.tone(393, 2), True), M.dbcodes(M.tone(393, 3), True)
    st = {}
    st["PIC1-游戏页"] = M.compose(disp[0], "首页", {6: ("按确认进入讲解", "y"), 4: ("[互动破案]    展板讲解 ", "t"),
                                                5: ("-/+ 选择模式  确认 进入  听 现场采音", "w")}, {})
    st["PIC2-游戏页"] = M.compose(disp[1], "音高卷宗", {0: ("试听:对照混音(目标+你的)", "w"), 1: ("用时 1:24", "w"),
                                                  2: ("你的声音(设定) 396 Hz", "t"), 3: ("混音谱峰 394.5 Hz(估计)", "w"),
                                                  4: ("听拍频起伏,按+/-细调,按确认提交", "o"), 7: ("拍频能量", "y")},
                                 dict(bars=1, ref=tgt, energy=e_mix, live=mix))
    st["PIC2-现场采音"] = M.compose(disp[1], "音高卷宗", {0: ("现场采音", "w"), 1: ("增益 +18 dB", "w"),
                                                   2: ("目标 徵 393 Hz", "t"), 3: ("基频估计 388.6 Hz(估计)", "w"),
                                                   4: ("比目标低 4.4 Hz", "o"),
                                                   5: ("听 试听目标  -/+ 换目标  长按确认 返回", "w")},
                                  dict(bars=1, energy=e_one, live=hum))
    st["PIC3-游戏页"] = M.compose(disp[2], "音色卷宗", {0: ("试听:你的声音", "w"), 1: ("用时 0:41", "w"),
                                                  2: ("基频 徵 393 Hz(案件一)", "t"), 3: ("候选 3/4:方音源(方波)", "t"),
                                                  4: ("按+/-换候选,看谐波的位置", "o"), 7: ("短时能量", "y")},
                                 dict(bars=1, ref=saw, energy=e_one, live=sq, wide=True, card=3))
    rep = {0: ("破案!", "y"), 1: ("目标(设定):徵 393 Hz  齿音源(锯齿)", "w"),
           2: ("案件一 用时 0:52 尝试 1 次 完全对齐", "w"), 3: ("案件二 用时 1:10 尝试 2 次", "w"),
           4: ("设定差 0 Hz  观测峰 393.0 Hz(估计)", "w"), 7: ("按确认再次开始  18", "w")}
    st["PIC4-游戏页"] = M.compose(disp[3], "结案报告", rep, {})
    st["PIC4-游戏页+回顾行候选"] = s8_extra(M.compose(disp[3], "结案报告", rep, {}), review="回顾:徵 3/2 三分损一")
    media = [("当前声音:262 Hz", "五声上行 宫商角徵羽", "观测峰 262.0 Hz(估计)", M.tone(262), "原图1280x960 均值缩小"),
             ("当前声音:双音 262+266 Hz", "拍频 262+266 Hz 约4拍/秒", "混音谱峰 263.7 Hz(估计)",
              M.tone(262, rms=0.05) + M.tone(266, rms=0.05), "原图640x480 原尺寸"),
             ("当前声音:393 Hz", "同律四声 徵 393 Hz", "观测峰 393.0 Hz(估计)", M.tone(393, 2), "原图320x240 双线性放大"),
             ("当前声音:330 Hz", "音阶 2/5 十二平均律", "观测峰 330.0 Hz(估计)", M.tone(330), "原图640x480 原尺寸")]
    for i, (r2, prog, r3, x, zm) in enumerate(media):
        base = {0: ("展板讲解", "w"), 2: (r2, "t"), 4: ("-/+ 换图    听 自动/手动", "w"),
                5: ("确认 频谱开关    长按确认 返回", "w")}
        ml = "图%d/4 自动轮播" % (i + 1)
        st["PIC%d-展板纯图" % (i + 1)] = s8_extra(M.compose(disp[i], None, base, dict(media=1, mline=ml)), prog, zm)
        r = dict(base)
        r[3] = (r3, "w")
        r[7] = ("短时能量", "y")
        st["PIC%d-展板频谱叠加" % (i + 1)] = s8_extra(
            M.compose(disp[i], None, r, dict(media=1, mline=ml, bars=1, energy=e_mix if i == 1 else e_one,
                                              live=M.dbcodes(x, True), wide=True)), prog, zm)
    return st


def save_bmp(img, path, size):
    assert img.size == size and img.mode == "RGB"
    img.save(path, format="BMP")
    w, h = size
    assert os.path.getsize(path) == 54 + ((w * 3 + 3) // 4) * 4 * h, path


def main():
    arts = [pic1(), pic2(), pic3(), pic4()]
    src = [arts[0].im,                                   # 1280 x 960: the supersampled canvas itself
           arts[1].done(),
           pic3_native(arts[2].done()),                  # 320 x 240
           arts[3].done()]
    sizes = [(1280, 960), (640, 480), (320, 240), (640, 480)]
    for i in range(4):
        save_bmp(src[i], os.path.join(ART, "底图", "PIC%d.BMP" % (i + 1)), sizes[i])
        src[i].save(os.path.join(ART, "底图", "PIC%d-源图.png" % (i + 1)))
    disp = [mean_down(src[0]), src[1], bilinear_up(src[2]), src[3]]
    for i in range(4):
        assert disp[i].size == (640, 480)
        disp[i].save(os.path.join(ART, "显示模拟", "PIC%d.png" % (i + 1)))
    save_bmp(disp[0], os.path.join(ART, "底图", "备选640", "PIC1.BMP"), (640, 480))
    save_bmp(disp[2], os.path.join(ART, "底图", "备选640", "PIC3.BMP"), (640, 480))
    st = states(disp)
    for k, v in st.items():
        v.save(os.path.join(ART, "状态", k + ".png"))
    names = ["展板 1 律从何来 / 首页（源 1280x960，均值缩小）", "展板 2 校律 / 案件一 / 现场采音（源 640x480）",
             "展板 3 同律四声 / 案件二（源 320x240，双线性放大）", "展板 4 律通天下 / 结案报告（源 640x480）"]
    for i in range(4):
        n = "PIC%d" % (i + 1)
        items = [("显示模拟（屏上底图）", disp[i])] + [(k.split("-", 1)[1], st[k]) for k in st if k.startswith(n + "-")]
        M.sheet(items, 2 if len(items) <= 4 else 3, "%s %s：叠加按 S4 显示规则用 Python 模拟，数据为合成示例，非实板" % (n, names[i]),
                os.path.join(ART, "总览-%s.png" % n))
    print("ART PASS: PIC1 1280x960, PIC2 640x480, PIC3 320x240, PIC4 640x480 (24-bit BMP); "
          "%d state frames; display = RTL scaling model" % len(st))


if __name__ == "__main__":
    main()
