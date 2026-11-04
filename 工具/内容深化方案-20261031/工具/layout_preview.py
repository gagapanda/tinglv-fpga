"""内容深化方案 §10 版式预览（11-01，Claude）：结案页 R-a / R-b、展板 3 的 P3-a / P3-b。
  python3 -B layout_preview.py   -> ../预览/版式-*.png
结案行按方案改短后的写法（字号不变、24 px），行框按新行表画（满格框虚线），压暗沿用 25 %。
  现状：  PIC4（音阶图在右上） + L4 结案行（x 44 起，40 格）
  R-a：   PIC4 重排：上半报告区 x 36..604（全宽）、五种音阶图压成下方 y 300..366 的横条（展板 4 讲解共用）
  R-b：   专用结案背景（第 5 图位）：报告区全宽 + 卷宗印章装饰；PIC4 原样留给展板 4
  P3-a：  PIC3 仍 320 源图（放大演示保留）：大块乐器卡 + 大号乐器名，线宽 >= 2 px@320，说明交给 OSD
  P3-b：  PIC3 改 640 原尺寸（同一画面，640 直接画）；放大演示移到歌曲图（示意，不在此出）
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "..", "预览")
sys.path.insert(0, os.path.join(WORK, "清晰度方案-20261031", "工具"))
import make_clarity as C  # noqa: E402

A8, M, text = C.A8, C.M, C.text
REPORT_OLD = {0: ("破案!", "y"), 1: ("目标(设定):徵 393 Hz  齿音源", "w"), 2: ("案件一 用时 0:52 尝试 1 次 完全对齐", "w"),
              3: ("案件二 用时 1:10 尝试 2 次", "w"), 4: ("设定差 0 Hz  观测峰 约393.0 Hz", "w"), 6: ("回顾:徵 = 宫 × 3/2（三分损一）", "t"),
              7: ("按确认再次开始  18", "w")}
REPORT_NEW = {0: ("破案!", "y"), 1: ("目标(设定) 徵 393 Hz  齿音源", "w"), 2: ("案件一  0:52  1 次  完全对齐", "w"),
              3: ("案件二  1:10  2 次", "w"), 4: ("设定差 0 Hz  观测峰 约393.0 Hz", "w"), 6: ("回顾:徵 = 宫 × 3/2（三分损一）", "t"),
              7: ("按确认再次开始  18", "w")}


def scale_strip(a, y_top, y_bot, x0=52, x1=588):
    """five scales as horizontal dot rows (cents 0..1200 along x), compact for the bottom strip"""
    text(a, (x0, y_top - 10), "五种音阶（音分 0–1200）", 14, C.BRASS_HI, 650, "lm")
    rows = len(A8.SCALES)
    h = (y_bot - y_top) / rows                     # 12 px per row: labels 12 px
    lx = x0 + 70
    for k, (lab, cents, cls) in enumerate(A8.SCALES):
        y = y_top + h * (k + 0.5)
        text(a, (x0, y), lab[0], 12, C.IVORY, 600, "lm")
        a.line([(lx, y), (x1, y)], (60, 80, 112), 1)
        for cc in cents:
            x = lx + (x1 - lx) * cc / 1200
            a.d.ellipse(M.S((x - 3, y - 3, x + 3, y + 3)), fill=A8.CLS_COL[cls])


def pic4_ra():
    a = M.Art()
    C.header(a, "律通天下", "多种音乐文化的音阶")
    A8.window(a, fill=(15, 28, 52))
    a.rect((36, 120, 604, 290), fill=(19, 34, 60), outline=C.BRASS_DIM, width=1)
    for i in range(5):
        a.line([(44, 192 + 28 * i), (596, 192 + 28 * i)], (36, 56, 88), 1)
    scale_strip(a, 304, 364)
    return a


def pic_report_rb():
    a = M.Art()
    C.header(a, "结案", "声波侦探 · 案卷")
    A8.window(a, fill=(16, 26, 44))
    a.rect((36, 120, 604, 366), fill=(22, 34, 56), outline=C.BRASS_DIM, width=1)
    for i in range(5):
        a.line([(44, 192 + 28 * i), (596, 192 + 28 * i)], (40, 58, 88), 1)
    a.d.ellipse(M.S((520, 300, 590, 360)), outline=(150, 70, 50), width=M.S(2.5))      # seal ring
    text(a, (555, 330), "结", 30, (170, 80, 60), 700, "mm", face="serif")
    return a


def cards_right(a, big):
    """the four candidate cards in the case-2 column (A card box x 576..636, y 118 + 62 k, 58 high): number + wave;
    big = numbers 28 px and waves 3 px (readable after the 320 -> 640 upscale)"""
    for k in range(4):
        x0, y0, x1, y1 = C.G["cards"][k]
        a.rect((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(20, 36, 62), outline=C.BRASS if big else C.BRASS_DIM, width=2)
        text(a, (x0 + 15, y0 + 18), str(k + 1), 28 if big else 16, C.BRASS_HI, 800, "mm")
        v = A8.wave(k)
        a.line([(x0 + 10 + 40 * i / 60.0, y0 + 42 - 9 * v[i]) for i in range(61)], (170, 210, 220), 3.2 if big else 2.4)


def pic3_new():
    a = M.Art()
    A8.header(a, "同律四声", "展板 3 · 案件二", 3, small=True)
    A8.window(a)
    text(a, (312, 160), "同一音高", 34, C.BRASS_HI, 700, "mm")
    text(a, (312, 204), "四种声音", 34, C.BRASS_HI, 700, "mm")
    text(a, (312, 262), "差别在谐波", 26, C.BODY, 650, "mm")
    text(a, (312, 300), "以及起音、衰减", 26, C.BODY, 650, "mm")
    cards_right(a, True)
    return a


def panel(bg, box=(36, 112, 604, 368)):
    """R-c: A draws the report panel on the report page: inside the box the base picture >> 3 (12.5 %), 2 px brass edge"""
    a = np.asarray(bg).astype(np.int32).copy()
    x0, y0, x1, y1 = box
    a[y0:y1, x0:x1] = a[y0:y1, x0:x1] >> 3
    for (p, q, r, t) in ((x0, y0, x1, y0 + 2), (x0, y1 - 2, x1, y1), (x0, y0, x0 + 2, y1), (x1 - 2, y0, x1, y1)):
        a[q:t, p:r] = (150, 118, 64)
    return Image.fromarray(a.astype(np.uint8))


def compose_report(bg, rows, box):
    im = C.compose(bg, "结案报告", {k: v for k, v in rows.items() if k in C.L4["结案报告"]}, {})
    if box:
        d = ImageDraw.Draw(im)
        d.rectangle(box, outline=(255, 120, 80), width=1)
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    old4 = C.pic4().done()
    ra = pic4_ra().done()
    rb = pic_report_rb().done()
    # the e20 L4 table of the report page (ui_row_table.v pic 3): rows 1..5 L 44 / 40 cells, rows 6 / 7 C 320 / 48 cells
    C.L4["结案报告"] = {0: (200, 128, "C", 16, 32), 1: (44, 168, "L", 40, 24), 2: (44, 196, "L", 40, 24), 3: (44, 224, "L", 40, 24),
                      4: (44, 252, "L", 40, 24), 5: (44, 280, "L", 40, 24), 6: (320, 428, "C", 48, 24), 7: (320, 454, "C", 48, 24)}
    shots = [("结案-现状", compose_report(old4, REPORT_OLD, (36, 120, 366, 282))),
             ("结案-R-a", compose_report(ra, REPORT_NEW, (36, 120, 604, 290))),
             ("结案-R-b", compose_report(rb, REPORT_NEW, (36, 120, 604, 366))),
             ("结案-R-c（A 画面板，PIC4 不变）", compose_report(panel(old4), REPORT_NEW, None)),
             ("展板4-R-a（讲解共用）", C.compose(ra, "媒体", {0: ("展板讲解", "w"), 5: ("-/+:换图 听:轮播 确认:频谱 长按确认:返回", "w")},
                                            dict(mline="图4/4 自动", prog="音阶 2/5 十二平均律")))]
    p3_old = A8.bilinear_up(A8.pic3_native(C.pic3().done()))
    p3a = A8.bilinear_up(A8.pic3_native(pic3_new().done()))
    p3b = pic3_new().done()
    base = {0: ("展板讲解", "w"), 5: ("-/+:换图 听:轮播 确认:频谱 长按确认:返回", "w")}
    for t, im in (("展板3-现状（320 放大）", p3_old), ("展板3-P3-a（320 放大，大字）", p3a), ("展板3-P3-b（640 原尺寸）", p3b)):
        shots.append((t, C.compose(im, "媒体", base, dict(mline="图3/4 自动", prog="同律四声 二胡 · 拉弦"))))
    sq, saw = M.dbcodes(M.tone(393, 2), True), M.dbcodes(M.tone(393, 3), True)
    case2 = {0: ("试听:你的声音", "w"), 1: ("用时 0:41", "w"), 2: ("基频 徵 393 Hz", "t"), 3: ("候选 3/4:方音源", "t"),
             4: ("按+/-换候选  看谐波的位置", "o"), 7: ("能量", "y")}
    shots.append(("案件二-P3-a（同一底图）", C.compose(p3a, "音色卷宗", case2,
                                               dict(bars=1, ref=saw, energy=M.energy(False), live=sq, wide=True, card=3))))
    sh = Image.new("RGB", (4 * 650, 3 * 520), (24, 24, 28))
    d = ImageDraw.Draw(sh)
    for i, (t, im) in enumerate(shots):
        im.save(os.path.join(OUT, "版式-%s.png" % t))
        x, y = (i % 4) * 650, (i // 4) * 520
        d.text((x + 6, y + 6), t, font=C._font(20, 600), fill=(255, 220, 140))
        sh.paste(im, (x + 5, y + 36))
    sh.save(os.path.join(OUT, "版式-总览.png"))
    zoom = Image.new("RGB", (3 * 610, 330), (24, 24, 28))
    for i, im in enumerate((p3_old, p3a, p3b)):
        zoom.paste(im.crop((40, 140, 340, 340)).resize((600, 400), Image.BILINEAR).crop((0, 0, 600, 320)), (i * 610, 5))
    zoom.save(os.path.join(OUT, "版式-展板3-局部放大（现状 P3-a P3-b）.png"))
    print("layout preview:", len(shots))


if __name__ == "__main__":
    main()
