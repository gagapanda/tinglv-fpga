#!/usr/bin/env python3
"""e21 歌曲背景（第 5 图位 PIC5 茉莉花 / PIC6 友谊地久天长）草稿与清晰度对照（2026-11-01，Claude）。审阅稿：不碰 TF 卡、工程目录。
用户 11-01：两张歌曲背景用 320 源先看预览和实屏清晰度，不只按速度定稿；正式素材的装载时间另行复测。

  python3 -B 工具/make_song_bg.py      (from 内容深化方案-20261031/)
输出 ../预览/歌曲图/：
  <曲>-对照.png        同一张图的三种做法（屏上 640x480 的实际像素）：A 640 原尺寸；B 320 源（按 320 设计：大字、粗线，
                       细框与 dB 刻度在 320 上逐像素画）经 RTL 2 倍双线性放大；C 640 原稿 2x2 均值缩成 320 再放大（最差）
  <曲>-局部.png        标题与图案两处 3 倍放大（最近邻），A / B / C 并排
  <曲>-按键页-640.png / -320.png   按键弹奏页叠加（柱、能量带、行框压暗 62.5 %，L4 行位置，合成频谱）
  总览.png
  BMP/PIC5-茉莉花-320.BMP、PIC5-茉莉花-640.BMP、PIC6-友谊地久天长-320.BMP、PIC6-友谊地久天长-640.BMP（+ sha256.txt）
版式：与校律图（PIC2，T2 页头）相同的页头、dB 刻度、数据窗口与能量带框（按键页在其上画柱和能量带）；曲目识别放在
  页头板名、窗口内的大图案（叠柱时压暗到 62.5 % 仍可辨）、右侧栏（柱色图例之下）。不写拍数、音高等数字
  （曲谱映射、乐器名、实测音高都还未完成）。文字最小 16 px@640（320 源时为 8 px）。
"""
import hashlib
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(ROOT, ".."))
sys.path.insert(0, os.path.join(WORK, "清晰度方案-20261031", "工具"))
import make_clarity as C  # noqa: E402
import t2_header as T  # noqa: E402

A8, M = C.A8, C.M
S = M.S
OUT = os.path.join(ROOT, "预览", "歌曲图")
os.makedirs(os.path.join(OUT, "BMP"), exist_ok=True)
WX = {"宫": (0xE8, 0xC5, 0x47), "商": (0xF0, 0xF0, 0xF0), "角": (0x4F, 0xC0, 0x8D), "徵": (0xE0, 0x60, 0x4A),
      "羽": (0x7F, 0xA7, 0xD9)}                                # the display's five-element colours (e21 P1)


def legend(a, small):
    y = 128
    for col, lab in ((C.TEAL, "实时"), (C.ORANGE, "参考"), ((255, 255, 255), "峰值")):
        a.rect((580, y - 6, 592, y + 6), fill=col)
        C.text(a, (598, y), lab, 16, C.IVORY, 600 if small else 500, "lm")
        y += 26
    a.line([(582, 206), (630, 206)], C.BRASS_DIM, 2 if small else 1)


def flower(a, cx, cy, r, rot, col=(250, 248, 238), core=(236, 200, 96)):
    for k in range(5):
        th = math.radians(rot + 72 * k)
        px, py = cx + 0.62 * r * math.cos(th), cy + 0.62 * r * math.sin(th)
        a.d.ellipse(S((px - 0.52 * r, py - 0.52 * r, px + 0.52 * r, py + 0.52 * r)), fill=col + (235,),
                    outline=(200, 205, 190, 255), width=S(1))
    a.d.ellipse(S((cx - 0.26 * r, cy - 0.26 * r, cx + 0.26 * r, cy + 0.26 * r)), fill=core + (255,))


def leaf(a, x0, y0, x1, y1, w, col=(70, 150, 96)):
    """a pointed leaf from (x0, y0) to (x1, y1), half width w"""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    nx, ny = -dy / L, dx / L
    pts = []
    for i in range(21):
        t = i / 20.0
        b = math.sin(math.pi * t) * w
        pts.append((x0 + dx * t + nx * b, y0 + dy * t + ny * b))
    for i in range(20, -1, -1):
        t = i / 20.0
        b = math.sin(math.pi * t) * w
        pts.append((x0 + dx * t - nx * b, y0 + dy * t - ny * b))
    a.d.polygon([S(p) for p in pts], fill=col + (230,))
    a.line([(x0, y0), (x1, y1)], (40, 100, 64, 255), 1)


def jasmine(a):
    """window: a jasmine sprig across the right half (the song name is in the header: bars cover the lower left)"""
    stem = [(300 + 240 * t, 352 - 210 * t - 40 * math.sin(math.pi * t)) for t in [i / 40.0 for i in range(41)]]
    a.line(stem, (64, 120, 80, 255), 4)
    for t, side, ln in ((0.18, 1, 46), (0.32, -1, 52), (0.5, 1, 50), (0.66, -1, 44), (0.82, 1, 38)):
        x, y = stem[int(t * 40)]
        ang = math.radians(-35 if side > 0 else 125)
        leaf(a, x, y, x + ln * math.cos(ang), y - ln * math.sin(ang) * side * side, 11)
    for (t, dx, dy, r, rot) in ((0.12, -6, -26, 22, 10), (0.38, 18, 8, 26, 40), (0.58, -22, -30, 24, 70),
                                (0.78, 20, 10, 20, 15), (0.95, -4, -24, 18, 50)):
        x, y = stem[int(t * 40)]
        flower(a, x + dx, y + dy, r, rot)
    for (x, y) in ((486, 150), (528, 196), (402, 182)):          # buds
        a.d.ellipse(S((x - 7, y - 10, x + 7, y + 10)), fill=(246, 244, 232, 230), outline=(190, 196, 180, 255), width=S(1))


def thistle(a):
    """window: a thistle (Scotland) on the right half (the song name is in the header)"""
    a.line([(470, 352), (468, 250), (462, 196)], (70, 128, 84, 255), 5)
    a.line([(468, 290), (520, 226)], (70, 128, 84, 255), 4)
    for (x0, y0, x1, y1, w) in ((468, 330, 410, 300, 12), (468, 318, 528, 296, 12), (468, 276, 420, 246, 10)):
        leaf(a, x0, y0, x1, y1, w, col=(74, 138, 92))
        for k in range(1, 5):                                     # spines
            t = k / 5.0
            px, py = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            a.line([(px, py), (px + 6 * math.cos(1.0 + k), py - 9)], (150, 190, 150, 255), 1)
    for (cx, cy, r) in ((462, 176, 30), (520, 212, 22)):
        a.d.ellipse(S((cx - r, cy, cx + r, cy + 1.5 * r)), fill=(84, 140, 96, 240))     # bracts (bulb)
        for k in range(7):                                        # bract scales
            x = cx - r + (k + 0.5) * (2 * r / 7.0)
            a.line([(x, cy + 0.5 * r), (x + 3, cy + 1.2 * r)], (150, 196, 150, 255), 1)
        for k in range(15):                                       # purple florets
            th = math.radians(200 + 140 * k / 14.0)
            a.line([(cx, cy + 4), (cx + 1.25 * r * math.cos(th), cy + 1.25 * r * math.sin(th))],
                   (176, 108, 200, 255), 4)
    for (y, col) in ((252, (150, 40, 60)), (264, (40, 70, 130)), (276, (34, 110, 70)), (288, (150, 40, 60))):
        a.rect((580, y, 632, y + 8), fill=col + (220,))          # tartan-like bands (right column)
    for x in (590, 606, 622):
        a.rect((x, 252, x + 3, 296), fill=(240, 220, 160, 140))


def wuxing_col(a, small):
    y = 226
    for k in ("宫", "商", "角", "徵", "羽"):
        C.text(a, (606, y), k, 18, WX[k], 700 if small else 650, "mm", face="sans" if small else "serif")
        y += 24


def song(kind, small):
    a = M.Art()
    if small:                                            # T2 small header, subtitle 16 px bold (14 px blurs at 320)
        board = "茉莉花" if kind == 0 else "友谊地久天长"
        a.rect((0, 0, 640, 46), fill=C.HEAD + (235,))
        a.line([(0, 46), (640, 46)], C.BRASS_DIM, 1)
        a.line([(12, 43), (T.BOX - T.GAP, 43)], C.BRASS + (80,), 1)
        A8.bell_icon(a, 26, 14, 20, 22, C.BRASS, studs=False)
        C.text(a, (46, 23), "听律", 20, C.IVORY, 700, "lm")
        C.text(a, (98, 23), board, 20, C.BRASS_HI, 700, "lm")
        C.text(a, (98 + A8.width(board, 20, 700) + 10, 24), "中国民歌" if kind == 0 else "苏格兰民歌", 16, C.BRASS, 700, "lm")
    else:
        T.header(a, "茉莉花" if kind == 0 else "友谊地久天长", "中国民歌 · 按键弹奏" if kind == 0 else "苏格兰民歌 · 按键弹奏")
    A8.dbfs(a)
    A8.window(a, fill=(14, 30, 50) if kind == 0 else (24, 24, 44))
    legend(a, small)
    if kind == 0:
        jasmine(a)
        wuxing_col(a, small)
    else:
        thistle(a)
    A8.energy_labels(a, size=16 if small else 14)
    return a


def views(kind):
    big = song(kind, False).done()                       # A: 640 native
    s320 = A8.pic3_native(song(kind, True).done())       # B: the 320 source (crisp 1-px furniture at 320)
    worst = A8.pic3_native(big)                          # C: the 640 artwork averaged down
    return big, s320, A8.bilinear_up(s320), A8.bilinear_up(worst)


def label(im, s):
    im = im.copy()
    d = ImageDraw.Draw(im)
    d.rectangle([(0, 456), (639, 479)], fill=(0, 0, 0))
    d.text((6, 458), s, font=C._font(16, 600), fill=(255, 220, 140))
    return im


def keypad(bg):
    tgt = M.dbcodes(M.tone(393), False)
    st = dict(bars=1, energy=M.energy(False), live=tgt)
    rows = {0: ("律制:三分损益", "w"), 1: ("跟谱 5/22", "t"), 2: ("当前声音 393 Hz", "t"), 3: ("观测峰 约393.0 Hz", "w"),
            4: ("下一个音:低羽 S2", "y"), 5: ("跟谱  S15 停止", "w"), 7: ("能量", "y")}
    im = C.compose(bg, "音高卷宗", rows, st)
    # e21 DATA_DIM 2: the data area at 62.5 % instead of C.compose's 25 % (redo the dim for the window and energy band)
    a = np.asarray(bg).astype(np.int32)
    o = np.asarray(im).astype(np.int32).copy()
    for (y0, y1, x0, x1) in ((114, 366, 52, 572), (386, 424, 52, 572)):
        reg = o[y0:y1, x0:x1]
        dim25 = a[y0:y1, x0:x1] >> 2
        same = np.all(reg == dim25, axis=2)
        d62 = (a[y0:y1, x0:x1] >> 1) + (a[y0:y1, x0:x1] >> 3)
        reg[same] = d62[same]
    return Image.fromarray(np.clip(o, 0, 255).astype(np.uint8))


def main():
    names = ("茉莉花", "友谊地久天长")
    sheet = Image.new("RGB", (3 * 650, 2 * 2 * 500), (24, 24, 28))
    lines = []
    for kind in (0, 1):
        big, s320, b_up, c_up = views(kind)
        n = names[kind]
        trip = [label(big, "A 640 原尺寸"), label(b_up, "B 320 源（按 320 设计）经 2 倍双线性"),
                label(c_up, "C 640 稿均值缩成 320 再放大（最差）")]
        row = Image.new("RGB", (3 * 650, 480), (24, 24, 28))
        for i, im in enumerate(trip):
            row.paste(im, (i * 650, 0))
        row.save(os.path.join(OUT, "%s-对照.png" % n))
        crops = [(56, 270, 296, 360), (380, 130, 576, 330)]
        z = Image.new("RGB", (3 * (3 * 240 + 10), 3 * 90 + 3 * 200 + 20), (24, 24, 28))
        for i, im in enumerate((big, b_up, c_up)):
            for j, (x0, y0, x1, y1) in enumerate(crops):
                c = im.crop((x0, y0, x1, y1))
                c = c.resize((3 * (x1 - x0), 3 * (y1 - y0)), Image.NEAREST)
                z.paste(c, (i * (3 * 240 + 10), 0 if j == 0 else 3 * 90 + 10))
        z.save(os.path.join(OUT, "%s-局部.png" % n))
        k640, k320 = keypad(big), keypad(b_up)
        k640.save(os.path.join(OUT, "%s-按键页-640.png" % n))
        k320.save(os.path.join(OUT, "%s-按键页-320.png" % n))
        for i, im in enumerate((big, b_up, c_up)):
            sheet.paste(im, (i * 650, kind * 1000))
        sheet.paste(k640, (0, kind * 1000 + 500))
        sheet.paste(k320, (650, kind * 1000 + 500))
        pic = "PIC%d" % (5 + kind)
        for im, sz, tag in ((s320, (320, 240), "320"), (big, (640, 480), "640")):
            p = os.path.join(OUT, "BMP", "%s-%s-%s.BMP" % (pic, n, tag))
            A8.save_bmp(im, p, sz)
            lines.append("%s *%s" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.basename(p)))
    sheet.save(os.path.join(OUT, "总览.png"))
    open(os.path.join(OUT, "BMP", "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    print("SONG BG DRAFT: written to", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
