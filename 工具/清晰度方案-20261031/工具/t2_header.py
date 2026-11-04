"""T2 页头（2026-10-31，Claude）：副标题右缘离 T2 的 A 状态底框（x 400）至少 16 px（T2试构建/说明.md 并入第 7 条）。
  python3 -B 工具/t2_header.py   -> ../T2-上卡BMP/（PIC1..4.BMP + sha256.txt）、../T2-上卡BMP/对照-页头.png
只改底图，不改 A 的 RTL。字号、文字都不变（问句仍是“一支律管，怎样算出五个音？”，15 px）：
  - 句中“，”按标点挤压收 5 px（占 2/3 格，标题排版的常规做法；收满半格时“管，怎”太挤）；
  - 副标题与板名的间距 16 -> 10 px；分隔线 x 98 -> 96、板名 x 108 -> 104（左侧整组紧 4 px）。
  - PIC3（320 源图的小页头）：T0 把副标题“展板 3 · 案件二”右对齐在 x 440，压进 T2 状态框 39 px；改成与其他页一样
    跟在板名后（间距 10 px，14 px 不变），页头下的装饰细线截止到 x 384（T0 到 x 444）。
PIC1 / 2 / 4 用同一个页头函数。不写 T0-上卡BMP/。
"""
import hashlib
import os
import sys

from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_clarity as C  # noqa: E402
import t0_question_preview as Q  # noqa: E402

A8 = C.A8
OUT = os.path.join(C.ROOT, "T2-上卡BMP")
BOX = 400            # T2 A status box left edge
GAP = 16             # required visual gap


def header(a, board, sub):
    a.rect((0, 0, 640, 46), fill=C.HEAD + (235,))
    a.line([(0, 46), (640, 46)], C.BRASS_DIM, 1)
    A8.bell_icon(a, 26, 14, 20, 22, C.BRASS)
    C.text(a, (46, 23), "听律", 22, C.IVORY, 700, "lm", face="serif")
    a.line([(96, 12), (96, 34)], C.BRASS_DIM, 1)
    C.text(a, (104, 23), board, 22, C.BRASS_HI, 650, "lm", face="serif")
    x = 104 + A8.width(board, 22, 650, "serif") + 10
    parts = sub.split("，")
    for i, p in enumerate(parts):
        s = p + ("，" if i < len(parts) - 1 else "")
        C.text(a, (x, 24), s, 15, C.BRASS, 500, "lm")
        x += A8.width(s, 15, 500) - (5 if i < len(parts) - 1 else 0)


def header_small(a, board, sub, n, small=False):
    """PIC3: make_art_s8.header(small=True) with the subtitle after the board name and the rule ending at x 384"""
    a.rect((0, 0, 640, 46), fill=C.HEAD + (235,))
    a.line([(0, 46), (640, 46)], C.BRASS_DIM, 1)
    a.line([(12, 43), (BOX - GAP, 43)], C.BRASS + (80,), 1)
    A8.bell_icon(a, 26, 14, 20, 22, C.BRASS, studs=False)
    C.text(a, (46, 23), "听律", 20, C.IVORY, 700, "lm")
    C.text(a, (98, 23), board, 20, C.BRASS_HI, 700, "lm")
    C.text(a, (98 + A8.width(board, 20, 700) + 10, 24), sub, 14, C.BRASS, 600, "lm")


def main():
    os.makedirs(OUT, exist_ok=True)
    orig, orig_s = C.header, A8.header
    old = [C.pic1(), C.pic2(), C.pic3(), C.pic4()]
    C.header, A8.header = header, header_small
    try:
        arts = [C.pic1(), C.pic2(), C.pic3(), C.pic4()]
    finally:
        C.header, A8.header = orig, orig_s
    shows = lambda xs: [A8.mean_down(xs[0].im), xs[1].done(), A8.bilinear_up(A8.pic3_native(xs[2].done())), xs[3].done()]  # noqa: E731
    o, n = shows(old), shows(arts)
    bad = 0
    sh = Image.new("RGB", (1280, 4 * 2 * 104), (40, 40, 40))
    for i in range(4):
        r0, r1 = Q.ink_right(o[i]), Q.ink_right(n[i])
        ok = r1 <= BOX - GAP
        bad += not ok
        print("PIC%d subtitle ink right: T0 x %d -> T2 x %d (box x %d, gap %d px)%s" %
              (i + 1, r0, r1, BOX, BOX - r1, "" if ok else "  FAIL"))
        for k, im in enumerate((o[i], n[i])):
            c = im.crop((0, 0, 640, 48)).resize((1280, 96), Image.NEAREST)
            d = ImageDraw.Draw(c)
            d.rectangle([(2 * BOX, 4), (1279, 91)], outline=(255, 160, 80), width=2)
            d.line([(2 * (BOX - GAP), 0), (2 * (BOX - GAP), 95)], fill=(120, 200, 255), width=1)
            sh.paste(c, (0, (2 * i + k) * 104))
    sh.save(os.path.join(OUT, "对照-页头.png"))
    src = [arts[0].im, arts[1].done(), A8.pic3_native(arts[2].done()), arts[3].done()]
    lines = []
    for i, (im, sz) in enumerate(zip(src, [(1280, 960), (640, 480), (320, 240), (640, 480)])):
        p = os.path.join(OUT, "PIC%d.BMP" % (i + 1))
        A8.save_bmp(im, p, sz)
        lines.append("%s *PIC%d.BMP" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), i + 1))
    for i, im in enumerate(n):
        im.save(os.path.join(OUT, "PIC%d-显示模拟.png" % (i + 1)))
    open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    print("RESULT:", "PASS" if bad == 0 else "FAIL")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
