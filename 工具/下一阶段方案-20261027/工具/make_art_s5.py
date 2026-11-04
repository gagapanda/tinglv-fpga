"""下一阶段方案（修订 2）：正式四张 BMP 的美术稿（S5 草稿）与叠加状态预览。

  python -B make_art_s5.py

输出（都在 ../美术稿-S5/ 下，不碰 TF 卡、不碰任何工程目录）：
  底图/PIC1–4.BMP、底图/PIC1–4.png   640x480 24 位非压缩 BMP 草稿（矢量绘制，可复现）
  状态/*.png                           每张图 × {游戏页, 媒体纯图, 媒体频谱叠加}，以及 S6-A 新增的
                                       开机卡、调节回显、亮度示例
  总览-*.png                           拼版

叠加按 S4 A 显示规则用 Python 模拟（sonar_display6.v：数据区与文字行框内底图各通道右移 2 位、64 柱三段色、
网格 263445、参考 FF9000、峰值白、能量带分段、动态标尺 99ABBC、A 状态框、A 媒体行、档案卡选框）。
行位置读 任务08-S4/工具/layout_s4.py（L3）。文字用 Unifont 16 点阵（与 A 字库同源）。
频谱与能量是合成声源的示例计算（512 点周期 Hann，48 kHz / 480 样本 RMS），不是 RTL 输出，也不是实板。
S6-A 的开机卡、调节回显与亮度为设计稿，尚未实现。
字体：Noto Sans SC（SIL OFL 1.1，C:/Windows/Fonts/NotoSansSC-VF.ttf）；Unifont（GPL/OFL，见 任务08-S3/字体）。
"""
import gzip
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
PLAN = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(PLAN, ".."))
S4T = os.path.join(WORK, "任务08-S4", "工具")
sys.path.insert(0, S4T)
import layout_s4 as L  # noqa: E402
import layout_s3 as L3G  # noqa: E402

G = L3G.GEOM["L2"]
OUT = os.path.join(PLAN, "美术稿-S5")
for sub in ("底图", "状态"):
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)
NOTO = "C:/Windows/Fonts/NotoSansSC-VF.ttf"
UNI = {}
with gzip.open(os.path.join(WORK, "任务08-S3", "字体", "unifont-18.0.01.hex.gz"), "rt", encoding="ascii") as f:
    for line in f:
        cp, bits = line.strip().split(":")
        UNI[int(cp, 16)] = bits

SS = 2                                   # supersampling for the artwork
NAVY0 = (10, 20, 40)                     # 0A1428 (mask colour in RTL)
NAVY1 = (14, 28, 52)                     # 0E1C34
PANEL = (17, 33, 60)
HEAD = (7, 14, 28)
BRASS = (201, 160, 80)                   # C9A050
BRASS_HI = (255, 224, 138)               # FFE08A
BRASS_DIM = (110, 90, 52)
IVORY = (240, 233, 214)
MUTED = (153, 171, 188)                  # 99ABBC
TEAL = (0, 224, 160)
ORANGE = (255, 144, 0)
WINE = (58, 16, 32)


def font(size, weight=500):
    f = ImageFont.truetype(NOTO, size * SS)
    f.set_variation_by_axes([weight])
    return f


# ------------------------------------------------------------------ artwork helpers (2x canvas)
def S(v):
    return tuple(int(round(c * SS)) for c in v) if isinstance(v, (tuple, list)) else int(round(v * SS))


class Art:
    def __init__(self):
        self.im = Image.new("RGB", (640 * SS, 480 * SS), NAVY0)
        self.d = ImageDraw.Draw(self.im, "RGBA")
        g = np.zeros((480 * SS, 640 * SS, 3), dtype=np.float64)
        yy, xx = np.mgrid[0:480 * SS, 0:640 * SS]
        t = yy / (480.0 * SS)
        for c in range(3):
            g[..., c] = NAVY0[c] + (NAVY1[c] - NAVY0[c]) * t
        r = np.hypot((xx - 320 * SS) / (420.0 * SS), (yy - 230 * SS) / (330.0 * SS))
        g *= np.clip(1.08 - 0.28 * r ** 2, 0.72, 1.08)[..., None]
        self.im = Image.fromarray(np.clip(g, 0, 255).astype(np.uint8))
        self.d = ImageDraw.Draw(self.im, "RGBA")

    def rect(self, box, fill=None, outline=None, width=1):
        x0, y0, x1, y1 = box
        self.d.rectangle(S((x0, y0, x1 - 1.0 / SS, y1 - 1.0 / SS)), fill=fill, outline=outline, width=S(width))

    def line(self, pts, fill, width=1):
        self.d.line([S(p) for p in pts], fill=fill, width=max(1, S(width)))

    def text(self, xy, s, size, fill, weight=500, anchor="la", spacing=0):
        f = font(size, weight)
        if spacing:
            x, y = xy
            total = sum(f.getlength(ch) for ch in s) / SS + spacing * (len(s) - 1)
            if anchor[0] == "m":
                x -= total / 2
            elif anchor[0] == "r":
                x -= total
            for ch in s:
                self.d.text(S((x, y)), ch, font=f, fill=fill, anchor="l" + anchor[1])
                x += f.getlength(ch) / SS + spacing
        else:
            self.d.text(S(xy), s, font=f, fill=fill, anchor=anchor)

    def done(self):
        return self.im.resize((640, 480), Image.LANCZOS)


def header(a, title, sub):
    a.rect((0, 0, 640, 46), fill=HEAD + (235,))
    a.line([(0, 46), (640, 46)], BRASS_DIM, 1)
    a.line([(12, 44), (440, 44)], BRASS + (90,), 1)
    # emblem: three sound arcs
    cx, cy = 26, 23
    for i, rr in enumerate((5, 9, 13)):
        a.d.arc(S((cx - rr, cy - rr, cx + rr, cy + rr)), -50, 50, fill=BRASS if i == 0 else BRASS + (170 - 40 * i,), width=S(2))
    a.d.ellipse(S((cx - 2.5, cy - 2.5, cx + 2.5, cy + 2.5)), fill=BRASS)
    a.text((46, 23), title, 19, IVORY, 600, "lm", spacing=1)
    a.text((440, 23), sub, 10, BRASS, 500, "rm", spacing=1)


def frame_common(a, keys=True):
    # outer bezel
    a.rect((4, 50, 636, 476), outline=(36, 52, 74), width=1)
    if keys:
        x = 14
        for k in ("听", "−", "＋", "确认"):
            w = 30 if len(k) == 1 else 40
            a.rect((x, 448, x + w, 466), fill=(22, 36, 58), outline=BRASS_DIM, width=1)
            a.text((x + w / 2, 457), k, 11, IVORY, 600, "mm")
            x += w + 4
        a.text((14, 438), "B 控制台  左 → 右", 8, MUTED, 400, "lm")


def dbfs_scale(a, ticks=True, xr=38):
    a.text((xr, 104), "dBFS", 9, MUTED, 500, "rm")
    for i in range(7):
        y = 120 + 40 * i
        a.text((xr, y), "0" if i == 0 else "-%d" % (10 * i), 10, MUTED, 500, "rm")
        if ticks:
            a.line([(41, y), (50, y)], MUTED + (160,), 1)


def window(a, fill=PANEL, energy_box=True):
    a.rect((52, 114, 572, 366), fill=fill)
    # brass frame just outside the dimmed boxes (stays full brightness)
    a.rect((50, 112, 574, 368), outline=BRASS_DIM, width=1)
    if energy_box:
        a.rect((52, 386, 572, 424), fill=fill)
        a.rect((50, 384, 574, 426), outline=BRASS_DIM, width=1)
    # axis band (A draws the dynamic scale here): plain, dark
    a.rect((52, 368, 572, 384), fill=(9, 17, 33))


def stage_glow(a, cx, top, bottom, spread, alpha):
    for i in range(24):
        t = i / 23.0
        w = spread * (0.2 + 0.8 * t)
        y = top + (bottom - top) * t
        a.d.ellipse(S((cx - w, y - 3, cx + w, y + 3)), fill=(255, 236, 190, int(alpha * (1 - t * 0.6))))


# ------------------------------------------------------------------ the four pictures
def pic1():
    a = Art()
    header(a, "声波侦探 · 声音鉴定台", "MIDNIGHT HALL")
    frame_common(a)
    dbfs_scale(a, ticks=False)
    window(a, fill=(13, 24, 46), energy_box=False)
    # proscenium: concentric arches, curtains, spotlights, stage floor
    for i in range(6):
        k = 1 + i * 0.075
        a.d.arc(S((312 - 250 * k + 8, 136 - 70 * k + 70, 312 + 250 * k + 8, 136 + 300 * k)), 180, 360,
                fill=BRASS + (120 - 16 * i,), width=S(1.2))
    for side in (0, 1):
        for j in range(7):
            x0 = 52 + j * 9 if side == 0 else 572 - (j + 1) * 9
            shade = 40 + (j % 2) * 18
            a.rect((x0, 114, x0 + 9, 366), fill=(shade + 18, 10, 26, 235 - j * 22))
    a.rect((52, 114, 572, 126), fill=(70, 18, 36, 230))
    for j in range(26):
        a.d.pieslice(S((52 + j * 20, 118, 72 + j * 20, 134)), 0, 180, fill=(70, 18, 36, 230))
    for cx, spread in ((170, 70), (450, 70)):
        poly = [S((cx - 4, 126)), S((cx + 4, 126)), S((312 + (cx - 312) * 0.25 + spread, 352)), S((312 + (cx - 312) * 0.25 - spread, 352))]
        a.d.polygon(poly, fill=(255, 236, 190, 20))
    a.d.ellipse(S((150, 330, 474, 372)), fill=(255, 226, 160, 26))
    a.d.ellipse(S((210, 338, 414, 362)), fill=(255, 226, 160, 30))
    a.text((312, 178), "声波侦探", 46, IVORY, 800, "mm", spacing=10)
    a.text((312, 226), "午夜音乐厅", 17, BRASS_HI, 500, "mm", spacing=8)
    a.line([(222, 248), (402, 248)], BRASS + (150,), 1)
    a.text((312, 270), "今夜的声音设定被改动了", 14, IVORY + (230,), 400, "mm", spacing=2)
    a.text((312, 292), "听线索，看证据，把它还原。", 14, MUTED, 400, "mm", spacing=2)
    # three steps on the stage floor (inside the window; the axis band y 366-386 stays empty for A's scale)
    for i, s in enumerate(("01  听线索", "02  看证据", "03  还原设定")):
        x = 176 + 136 * i
        a.text((x, 322), s, 12, BRASS_HI if i == 0 else IVORY, 600, "mm", spacing=1)
        if i < 2:
            a.text((x + 68, 322), "›", 13, BRASS, 500, "mm")
    # right rail: signal chain
    a.text((606, 124), "信号链", 10, BRASS, 600, "mm")
    for i, (t1, t2) in enumerate((("A", "合成"), ("SPI", "链路"), ("B", "FFT"), ("A", "显示"))):
        y = 150 + 56 * i
        a.rect((582, y, 630, y + 34), fill=(18, 32, 56), outline=BRASS_DIM, width=1)
        a.text((606, y + 11), t1, 10, BRASS_HI, 700, "mm")
        a.text((606, y + 25), t2, 9, IVORY, 500, "mm")
        if i < 3:
            a.text((606, y + 45), "↓", 10, MUTED, 500, "mm")
    return a.done()


def side_legend_pitch(a):
    y = 124
    for col, lab in ((TEAL, "实时"), (ORANGE, "参考"), ((255, 255, 255), "峰值")):
        a.rect((582, y - 4, 590, y + 4), fill=col)
        a.text((596, y), lab, 10, IVORY, 500, "lm")
        y += 20
    a.line([(582, 190), (630, 190)], BRASS_DIM, 1)
    for i, s in enumerate(("粗看", "频谱", "", "细听", "拍频")):
        if s:
            a.text((606, 206 + 16 * i), s, 11, BRASS_HI if i < 2 else IVORY, 600, "mm", spacing=1)
    a.line([(582, 292), (630, 292)], BRASS_DIM, 1)
    a.text((606, 306), "格宽", 9, MUTED, 500, "mm")
    a.text((606, 320), "15.6 Hz", 9, MUTED, 500, "mm")
    a.text((606, 340), "512 点", 9, MUTED, 500, "mm")
    a.text((606, 354), "Hann", 9, MUTED, 500, "mm")


def energy_labels(a):
    a.text((38, 398), "能量", 9, MUTED, 500, "rm")
    a.text((38, 412), "2.56s", 8, MUTED, 400, "rm")


def pic2():
    a = Art()
    header(a, "卷宗一 · 声音的高度", "CASE 01 · PITCH")
    frame_common(a)
    dbfs_scale(a)
    window(a)
    # faint caption watermark (non data shape) inside the window
    a.text((312, 196), "音高 = 每秒振动的次数", 22, (120, 140, 170), 500, "mm", spacing=4)
    a.text((312, 236), "两个近频音叠加，响度会起伏 —— 拍频", 14, (96, 114, 142), 400, "mm", spacing=2)
    a.text((312, 262), "起伏的快慢 = 两音频率之差", 14, (96, 114, 142), 400, "mm", spacing=2)
    a.text((560, 352), "01", 30, (30, 50, 82), 800, "rm")
    side_legend_pitch(a)
    energy_labels(a)
    return a.done()


def card_icon(a, x0, y0, model):
    pts = []
    for i in range(41):
        t = i / 40.0
        ph = 2 * math.pi * t
        if model == 0:
            v = math.sin(ph)
        elif model == 1:
            v = 2 / math.pi * math.asin(math.sin(ph))
        elif model == 2:
            v = sum(math.sin((2 * n + 1) * ph) / (2 * n + 1) for n in range(5)) * 4 / math.pi * 0.85
        else:
            v = -sum((-1) ** n * math.sin((n + 1) * ph) / (n + 1) for n in range(6)) * 0.62
        pts.append((x0 + 6 + 38 * t, y0 + 33 - 8 * v))
    a.line(pts, (150, 190, 200), 1.2)


def pic3():
    a = Art()
    header(a, "卷宗二 · 声音的指纹", "CASE 02 · TIMBRE")
    frame_common(a)
    dbfs_scale(a)
    window(a)
    a.text((312, 196), "同一基频，不同的谐波配方", 22, (120, 140, 170), 500, "mm", spacing=4)
    a.text((312, 236), "谐波：基频整数倍上的成分", 14, (96, 114, 142), 400, "mm", spacing=2)
    a.text((312, 262), "看它们的位置与强弱，辨认声源模型", 14, (96, 114, 142), 400, "mm", spacing=2)
    a.text((560, 352), "02", 30, (30, 50, 82), 800, "rm")
    a.text((606, 106), "候选档案", 9, BRASS, 600, "mm")
    for k, (name, rule) in enumerate((("正弦", "只有基频"), ("三角", "奇次 1/n²"), ("方波", "奇次 1/n"), ("锯齿", "整数次 1/n"))):
        x0, y0, x1, y1 = G["cards"][k]
        a.rect((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(20, 36, 62), outline=BRASS_DIM, width=1)
        a.text((x0 + 8, y0 + 12), str(k + 1), 10, BRASS_HI, 700, "lm")
        a.text((x1 - 7, y0 + 12), name, 10, IVORY, 600, "rm")
        card_icon(a, x0 + 3, y0 + 6, k)
    a.text((606, 372), "图标为示意", 8, MUTED, 400, "mm")
    energy_labels(a)
    return a.done()


def pic4():
    a = Art()
    header(a, "结案报告 · 午夜音乐厅", "CASE CLOSED")
    frame_common(a)
    dbfs_scale(a, ticks=False, xr=33)
    window(a, fill=(15, 28, 52))
    # record sheet behind rows 1-5 (x 40-360, y 134-230)
    a.rect((38, 128, 366, 240), fill=(19, 34, 60), outline=BRASS_DIM, width=1)
    for i in range(6):
        a.line([(44, 150 + 20 * i), (358, 150 + 20 * i)], (40, 60, 92), 1)
    a.text((44, 252), "鉴定记录", 10, BRASS, 600, "lm", spacing=2)
    a.text((360, 252), "数值由本局实际运行写入", 8, MUTED, 400, "rm")
    # empty seal ring (only the dynamic “破案!” states a result)
    a.d.ellipse(S((398, 60, 452, 114)), outline=BRASS + (160,), width=S(1.5))
    a.d.ellipse(S((404, 66, 446, 108)), outline=BRASS + (90,), width=S(1))
    a.text((425, 87), "结案", 11, BRASS + (170,), 600, "mm", spacing=2)
    # evidence cards: text only (no waveform graphics inside the spectrum window)
    a.text((470, 136), "证据归档", 11, BRASS_HI, 600, "mm", spacing=3)
    cards = (("音高", "看基频的位置"), ("拍频", "看能量的起伏"), ("音色", "看谐波的配方"))
    for i, (t, s) in enumerate(cards):
        y = 150 + 58 * i
        a.rect((384, y, 558, y + 48), fill=(19, 34, 60), outline=BRASS_DIM, width=1)
        a.text((396, y + 16), t, 13, IVORY, 700, "lm", spacing=2)
        a.text((450, y + 16), s, 11, IVORY, 400, "lm")
    a.text((396, 150 + 58 * 0 + 35), "频率 = 每秒振动次数", 8, MUTED, 400, "lm")
    a.text((396, 150 + 58 * 1 + 35), "起伏快慢 = 两音频率差", 8, MUTED, 400, "lm")
    a.text((396, 150 + 58 * 2 + 35), "正弦/三角/方波/锯齿四种模型", 8, MUTED, 400, "lm")
    a.text((312, 346), "判定依据：设定参数  ｜  观测：实际 PCM 频谱（估计）", 10, IVORY, 500, "mm", spacing=1)
    a.text((312, 405), "48 kHz · 16 bit  →  SPI 1.5625 MHz  →  FFT 512 点 · Hann  →  64 柱 + 能量 10 ms", 9, MUTED, 400, "mm")
    a.text((606, 140), "两块", 10, BRASS, 600, "mm")
    a.text((606, 156), "EG4S20", 9, IVORY, 500, "mm")
    a.text((606, 190), "A", 12, BRASS_HI, 700, "mm")
    a.text((606, 206), "音画主机", 8, IVORY, 400, "mm")
    a.text((606, 240), "B", 12, BRASS_HI, 700, "mm")
    a.text((606, 256), "分析控制台", 8, IVORY, 400, "mm")
    return a.done()


# ------------------------------------------------------------------ S4 overlay model
def uni_cells(s):
    return sum(1 if len(UNI.get(ord(c), UNI[63])) == 32 else 2 for c in s)


def uni_draw(px, x, y, s, col, scale=1):
    for ch in s:
        bits = UNI.get(ord(ch), UNI[63])
        w = 8 if len(bits) == 32 else 16
        for r in range(16):
            v = int(bits[r * w // 4:(r + 1) * w // 4], 16)
            for c in range(w):
                if (v >> (w - 1 - c)) & 1:
                    for dy in range(scale):
                        for dx in range(scale):
                            xx, yy = x + c * scale + dx, y + r * scale + dy
                            if 0 <= xx < 640 and 0 <= yy < 480:
                                px[yy, xx] = col
        x += w * scale


def row_box(rdef, s):
    anchor, y, al, mx, x2 = rdef
    sc = 2 if x2 == 2 else 1
    n = uni_cells(s)
    assert n <= mx, (s, mx)
    w = 8 * n * sc
    x0 = anchor if al == "L" else anchor - w if al == "R" else anchor - w // 2
    return x0, y, x0 + w, y + 16 * sc, sc


W_ = (255, 255, 255)
COL = dict(w=W_, t=(0, 224, 160), o=(255, 144, 0), y=(255, 208, 64), g=(144, 144, 144))


def dbcodes(x, wide):
    n = len(x)
    w = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(n) / n)
    a = 2 * np.abs(np.fft.rfft(x * w)) / w.sum()
    p = a[:256] ** 2
    p = p.reshape(64, 4).max(axis=1) if wide else p[12:76]
    code = np.rint(-10 * np.log10(np.maximum(p, 1e-14)) * 2)
    return [int(c) if c <= 120 else 255 for c in code]


def tone(f, model=0, rms=0.07, n=512, fs=8000.0):
    t = np.arange(n) / fs
    ks = np.arange(1, min(16, int(3200 / f)) + 1)
    if model == 0:
        ks, amp = np.array([1]), np.array([1.0])
    elif model in (1, 2):
        ks = ks[ks % 2 == 1]
        amp = 1 / ks.astype(float) ** (2 if model == 1 else 1)
    else:
        amp = 1 / ks.astype(float)
    amp = amp * math.sqrt(2) * rms / math.sqrt(np.sum(amp * amp))
    return np.sum(amp[:, None] * np.sin(2 * np.pi * ks[:, None] * f * t + 0.3 * ks[:, None]), axis=0)


def energy(mix, df=3.0):
    t = np.arange(256 * 480) / 48000.0
    if mix:
        x = math.sqrt(2) * 0.05 * (np.sin(2 * np.pi * 440 * t) + np.sin(2 * np.pi * (440 + df) * t))
    else:
        x = math.sqrt(2) * 0.07 * np.sin(2 * np.pi * 500 * t)
    rms = np.sqrt(np.mean(x.reshape(256, 480) ** 2, axis=1))
    return [min(40, int(r * 32768) >> 7) for r in rms]


def compose(bg, page, rows, st):
    """bg: PIL 640x480 (after the background gain); rows: {row: (text, colour key)};
    st: layers (bars, ref, energy, hold), live, ref, energy, wide, media, astat, card, adj, screen."""
    d3 = np.asarray(bg).astype(np.int32)
    out = d3.copy()
    dim = np.zeros((480, 640), dtype=bool)
    plot_on = st.get("bars") or st.get("ref")
    if plot_on:
        dim[114:366, 52:572] = True
    if st.get("energy"):
        dim[386:424, 52:572] = True
    table = L.MEDIA_ROWS if st.get("media") else L.L3[page]
    boxes = []
    for r, (s, ck) in rows.items():
        x0, y0, x1, y1, sc = row_box(table[r], s)
        boxes.append((x0, y0, x1, y1, s, ck, sc))
        dim[y0:y1, x0:x1] = True
    ab = G["astat_box"]
    dim[ab[1]:ab[3], ab[0]:ab[2]] = True
    if st.get("media"):
        mb = L.A_MEDIA_BOX
        dim[mb[1]:mb[3], mb[0]:mb[2]] = True
    out[dim] = d3[dim] >> 2
    if st.get("adj"):
        out[4:44, 12:444] = (10, 20, 40)
    px = out
    if plot_on:
        for y in (120, 160, 200, 240, 280, 320, 360):
            px[y, 56:568] = (0x26, 0x34, 0x45)
    # energy band
    if st.get("energy"):
        for i, h in enumerate(st["energy"]):
            h30 = h - (h >> 2)
            x = 56 + 2 * i
            for y in range(420 - h30, 420):
                if (419 - y) % 4 == 3:
                    continue
                px[y, x] = (0xFF, 0xE0, 0x8A) if y == 420 - h30 else (0xC9, 0xA0, 0x50)
    # bars, reference, hold
    if st.get("bars"):
        for i, c in enumerate(st["live"]):
            lh = 2 * (120 - min(c, 120))
            if lh == 0:
                continue
            x = 56 + 8 * i
            for y in range(360 - lh, 360):
                dy = y - (360 - lh)
                col = (0x6B, 0xFF, 0xD8) if dy < 2 else (0, 0xE0, 0xA0) if dy < lh // 2 else (0, 0x9B, 0x78)
                px[y, x:x + 6] = col
            px[358 - lh:360 - lh, x:x + 6] = W_
    if st.get("ref"):
        for i, c in enumerate(st["ref"]):
            rh = 2 * (120 - min(c, 120))
            if rh:
                x = 56 + 8 * i
                px[359 - rh:361 - rh, x:x + 8] = ORANGE
    # dynamic scale (A): only when live bars shown and valid
    if st.get("bars"):
        cells, tx = L.scale_cells(st.get("wide", False))
        for x in tx:
            px[366:368, x - 1:x + 1] = MUTED
        for c, ch in cells.items():
            uni_draw(px, 8 * c, 368, ch, MUTED)
    # candidate card frame
    if st.get("card"):
        x0, y0, x1, y1 = G["cards"][st["card"] - 1]
        px[y0:y0 + 2, x0:x1] = TEAL
        px[y1 - 2:y1, x0:x1] = TEAL
        px[y0:y1, x0:x0 + 2] = TEAL
        px[y0:y1, x1 - 2:x1] = TEAL
    # text rows
    for x0, y0, x1, y1, s, ck, sc in boxes:
        uni_draw(px, x0, y0, s, COL[ck], sc)
    # A status
    a1, a2 = st.get("astat", ("链路:正常", "频谱:实时"))
    uni_draw(px, 456, 8, a1, (0x5C, 0xE0, 0x8A) if "正常" in a1 else (0xFF, 0x5A, 0x5A))
    uni_draw(px, 456, 24, a2, W_)
    if st.get("media"):
        s = st["mline"]
        uni_draw(px, 632 - 8 * uni_cells(s), 52, s, TEAL)
    if st.get("adj"):
        draw_adjust(px, st["adj"])
    img = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8))
    if st.get("screen", 256) != 256:
        img = gain(img, st["screen"])
    return img


def gain(img, c):
    a = np.asarray(img).astype(np.int32)
    return Image.fromarray(((a * c + 128) >> 8).astype(np.uint8))


def draw_adjust(px, adj):
    sel, vol_db, scr, bgp = adj
    px[4:5, 12:444] = BRASS
    px[43:44, 12:444] = BRASS
    items = (("音量", 0), ("屏幕亮度", 1), ("底图亮度", 2))
    x = 16
    uni_draw(px, x, 8, "调节", BRASS_HI)
    x += 8 * 6
    for name, k in items:
        s = "[%s]" % name if k == sel else " %s " % name
        uni_draw(px, x, 8, s, TEAL if k == sel else (150, 150, 150))
        x += 8 * (uni_cells(s) + 1)
    if sel == 0:
        line, segs, val = "音量 %+d dB" % vol_db if vol_db else "音量 0 dB", 11, (vol_db + 24) // 3 + 1
    elif sel == 1:
        line, segs, val = "屏幕亮度 %d%%" % scr, 6, [100, 85, 70, 55, 40, 25].index(scr) and 6 - [100, 85, 70, 55, 40, 25].index(scr) or 6
    else:
        line, segs, val = "底图亮度 %d%%" % bgp, 4, 4 - [100, 75, 50, 25].index(bgp)
    uni_draw(px, 16, 24, line, W_)
    x0 = 16 + 8 * 14
    for i in range(segs):
        col = TEAL if i < val else (40, 56, 80)
        px[27:37, x0 + 12 * i:x0 + 12 * i + 9] = col
    note = "数字增益" if sel == 0 else "整幅输出" if sel == 1 else "只调图片层"
    uni_draw(px, x0 + 12 * segs + 8, 24, note, (150, 150, 150))


def boot_card(n, err=None):
    a = Art()
    a.rect((0, 0, 640, 480), fill=NAVY0)
    im = a.done()
    px = np.asarray(im).astype(np.int32).copy()
    t1 = "声波侦探"
    uni_draw(px, 320 - 8 * uni_cells(t1), 150, t1, IVORY, 2)
    t2 = "午夜音乐厅"
    uni_draw(px, 320 - 4 * uni_cells(t2), 196, t2, BRASS_HI)
    if err is None:
        t3 = "正在读取展板  %d/4" % n
        uni_draw(px, 320 - 4 * uni_cells(t3), 258, t3, W_)
        for i in range(4):
            x = 248 + 38 * i
            px[284:294, x:x + 30] = TEAL if i < n else (40, 56, 80)
        t4 = "已就绪的图数，不是字节进度"
        uni_draw(px, 320 - 4 * uni_cells(t4), 306, t4, (150, 150, 150))
    else:
        t3 = "展板读取失败  错误 %s" % err
        uni_draw(px, 320 - 4 * uni_cells(t3), 258, t3, ORANGE)
        t4 = "请工作人员检查 TF 卡"
        uni_draw(px, 320 - 4 * uni_cells(t4), 282, t4, W_)
    t5 = "A 音画主机 · 读取 TF 卡"
    uni_draw(px, 320 - 4 * uni_cells(t5), 430, t5, MUTED)
    px[6:42, 452:632] = (px[6:42, 452:632] >> 2)
    uni_draw(px, 456, 8, "链路:正常", (0x5C, 0xE0, 0x8A))
    uni_draw(px, 456, 24, "频谱:无数据", W_)
    return Image.fromarray(px.astype(np.uint8))


# ------------------------------------------------------------------ states
def states(pics):
    e_mix, e_one = energy(True), energy(False)
    tgt = dbcodes(tone(440), False)
    mix = dbcodes((tone(440, rms=0.05) + tone(443, rms=0.05)), False)
    saw = dbcodes(tone(440, 3), True)
    sq = dbcodes(tone(440, 2), True)
    media_f = (500, 750, 1000, 1500)
    S_ = {}
    S_["PIC1-游戏页"] = compose(pics[0], "首页", {6: ("按确认开始破案", "y"), 4: ("[互动破案]    媒体展示 ", "t"),
                                                5: ("-/+ 选择模式    确认 进入", "w")}, {})
    S_["PIC2-游戏页"] = compose(pics[1], "音高卷宗", {0: ("试听:对照混音(目标+你的)", "w"), 1: ("用时 1:24", "w"),
                                                  2: ("你的声音(设定) 443 Hz", "t"), 3: ("混音谱峰 437.5 Hz(估计)", "w"),
                                                  4: ("听拍频起伏,按+/-细调,按确认提交", "o"), 7: ("拍频能量", "y")},
                               dict(bars=1, ref=tgt, energy=e_mix, live=mix))
    S_["PIC3-游戏页"] = compose(pics[2], "音色卷宗", {0: ("试听:你的声音", "w"), 1: ("用时 0:41", "w"),
                                                  2: ("基频 440 Hz(案件一目标)", "t"), 3: ("候选 3/4:方音源(方波)", "t"),
                                                  4: ("按+/-换候选,看谐波的位置", "o"), 7: ("短时能量", "y")},
                               dict(bars=1, ref=saw, energy=e_one, live=sq, wide=True, card=3))
    S_["PIC4-游戏页"] = compose(pics[3], "结案报告", {0: ("破案!", "y"), 1: ("目标(设定):440 Hz  齿音源(锯齿)", "w"),
                                                  2: ("案件一 用时 0:52 尝试 1 次 完全对齐", "w"),
                                                  3: ("案件二 用时 1:10 尝试 2 次", "w"),
                                                  4: ("设定差 0 Hz  观测峰 440.0 Hz(估计)", "w"),
                                                  7: ("按确认再次开始  18", "w")}, {})
    for i in range(4):
        f = media_f[i]
        base = {0: ("媒体展示", "w"), 2: ("当前声音:图号音 %d Hz" % f, "t"),
                4: ("-/+ 换图    听 自动/手动", "w"), 5: ("确认 频谱开关    长按确认 返回", "w")}
        ml = "图%d/4 自动轮播" % (i + 1)
        S_["PIC%d-媒体纯图" % (i + 1)] = compose(pics[i], None, base, dict(media=1, mline=ml))
        r = dict(base)
        r[3] = ("观测峰 %.1f Hz(估计)" % f, "w")
        r[7] = ("短时能量", "y")
        S_["PIC%d-媒体频谱叠加" % (i + 1)] = compose(pics[i], None, r, dict(media=1, mline=ml, bars=1, energy=e_one,
                                                                       live=dbcodes(tone(f), True), wide=True))
    # S6-A designs (not implemented)
    S_["S6A-开机卡-读取中"] = boot_card(2)
    S_["S6A-开机卡-读取失败"] = boot_card(1, "3-21")
    S_["S6A-调节回显-音量"] = compose(pics[1], "音高卷宗", {0: ("试听:你的声音", "w"), 1: ("用时 0:18", "w"),
                                                       2: ("你的声音(设定) 497 Hz", "t"), 3: ("观测峰 496.8 Hz(估计)", "w"),
                                                       4: ("按+/-调节你的声音,对准目标参考", "o"), 7: ("短时能量", "y")},
                                   dict(bars=1, ref=tgt, energy=e_one, live=dbcodes(tone(497), False), adj=(0, -6, 100, 100)))
    bg50 = gain(pics[0], 128)
    S_["S6A-底图亮度50-媒体纯图"] = compose(bg50, None, {0: ("媒体展示", "w"), 2: ("当前声音:图号音 500 Hz", "t"),
                                                    4: ("-/+ 换图    听 自动/手动", "w"),
                                                    5: ("确认 频谱开关    长按确认 返回", "w")},
                                       dict(media=1, mline="图1/4 自动轮播", adj=(2, 0, 100, 50)))
    S_["S6A-屏幕亮度55-游戏页"] = compose(pics[1], "音高卷宗", {0: ("试听:对照混音(目标+你的)", "w"), 1: ("用时 1:24", "w"),
                                                         2: ("你的声音(设定) 443 Hz", "t"),
                                                         3: ("混音谱峰 437.5 Hz(估计)", "w"),
                                                         4: ("听拍频起伏,按+/-细调,按确认提交", "o"), 7: ("拍频能量", "y")},
                                     dict(bars=1, ref=tgt, energy=e_mix, live=mix, adj=(1, 0, 55, 100), screen=141))
    return S_


def sheet(items, cols, title, path):
    W, H, pad, top = 640, 480, 16, 28
    rows = (len(items) + cols - 1) // cols
    im = Image.new("RGB", (cols * (W + pad) + pad, rows * (H + top + pad) + pad + 30), (24, 24, 28))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(NOTO, 18)
    f.set_variation_by_axes([600])
    d.text((pad, 6), title, font=f, fill=(235, 235, 235))
    for i, (name, img) in enumerate(items):
        x = pad + (i % cols) * (W + pad)
        y = 36 + (i // cols) * (H + top + pad)
        d.text((x, y), name, font=f, fill=(220, 220, 220))
        im.paste(img, (x, y + top))
    im.save(path)


def main():
    pics = [pic1(), pic2(), pic3(), pic4()]
    for i, p in enumerate(pics):
        p.save(os.path.join(OUT, "底图", "PIC%d.png" % (i + 1)))
        p.save(os.path.join(OUT, "底图", "PIC%d.BMP" % (i + 1)), format="BMP")
    st = states(pics)
    for k, v in st.items():
        v.save(os.path.join(OUT, "状态", k + ".png"))
    for i in range(4):
        n = "PIC%d" % (i + 1)
        sheet([("底图 " + n, pics[i]), ("游戏页", st[n + "-游戏页"]), ("媒体纯图", st[n + "-媒体纯图"]),
               ("媒体频谱叠加", st[n + "-媒体频谱叠加"])], 2,
              "%s：底图与三种状态（叠加按 S4 显示规则用 Python 模拟，数据为合成示例，非实板）" % n,
              os.path.join(OUT, "总览-%s.png" % n))
    sheet([(k.replace("S6A-", ""), st[k]) for k in st if k.startswith("S6A")], 3,
          "S6-A 新增（设计稿，尚未实现）：开机卡、调节回显、亮度示例", os.path.join(OUT, "总览-S6A.png"))
    # BMP format check
    for i in range(4):
        b = Image.open(os.path.join(OUT, "底图", "PIC%d.BMP" % (i + 1)))
        assert b.size == (640, 480) and b.mode == "RGB"
        assert os.path.getsize(os.path.join(OUT, "底图", "PIC%d.BMP" % (i + 1))) == 921654
    print("ART PASS: 4 BMP 640x480x24 (921654 bytes each), %d state frames" % len(st))


if __name__ == "__main__":
    main()
