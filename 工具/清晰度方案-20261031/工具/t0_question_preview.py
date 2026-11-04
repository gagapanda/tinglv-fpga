"""T0 开场问句预览（2026-10-31，Claude；用户 10-31：按推荐恢复问句到 T0 预览，供确认）。
  python3 -B 工具/t0_question_preview.py   -> T0-问句预览/
只换 PIC1 页头副标题，其余与 T0 相同。不写 T0-上卡BMP/（已上卡、已记 SHA 的文件不动）。
输出：
  PIC1-问句-显示模拟.png   640×480（SDRAM 中的样子，1280 源图均值缩小）
  对照-陈述句vs问句.png     页头局部 2 倍放大，上：现 T0，下：问句；红线 = A 状态底框左缘（d18 x 456 / T2 x 400）
  PIC1.BMP                  候选上卡文件 1280×960（确认后才复制到卡上；SHA 见 sha256.txt）
"""
import hashlib
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_clarity as C  # noqa: E402

A8 = C.A8
OUT = os.path.join(C.ROOT, "T0-问句预览")
Q = "一支律管，怎样算出五个音？"


def build(sub):
    orig = C.header

    def hdr(a, board, s):
        orig(a, board, sub if board == "律从何来" else s)
    C.header = hdr
    try:
        art = C.pic1()
    finally:
        C.header = orig
    return art


def ink_right(im640):
    """rightmost subtitle ink column in the header band (y 14..34, x 200..460), brighter than the header fill"""
    a = np.asarray(im640).astype(int)
    band = a[14:34, 200:460]
    bg = np.median(band.reshape(-1, 3), axis=0)
    diff = np.abs(band - bg).sum(axis=2) > 60
    cols = np.nonzero(diff.any(axis=0))[0]
    return 200 + int(cols.max()) if len(cols) else -1


def main():
    os.makedirs(OUT, exist_ok=True)
    cur = A8.mean_down(build("一支律管，算出五个音").im)
    new_art = build(Q)
    new = A8.mean_down(new_art.im)
    new.save(os.path.join(OUT, "PIC1-问句-显示模拟.png"))
    crops = []
    for im in (cur, new):
        c = im.crop((0, 0, 640, 48)).resize((1280, 96), Image.NEAREST)
        d = ImageDraw.Draw(c)
        for x, col in ((456, (255, 80, 80)), (400, (255, 160, 80))):
            d.line([(2 * x, 0), (2 * x, 95)], fill=col, width=1)
        crops.append(c)
    sh = Image.new("RGB", (1280, 2 * 96 + 8), (40, 40, 40))
    sh.paste(crops[0], (0, 0))
    sh.paste(crops[1], (0, 104))
    sh.save(os.path.join(OUT, "对照-陈述句vs问句.png"))
    A8.save_bmp(new_art.im, os.path.join(OUT, "PIC1.BMP"), (1280, 960))
    h = hashlib.sha256(open(os.path.join(OUT, "PIC1.BMP"), "rb").read()).hexdigest()
    with open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8") as f:
        f.write("%s *PIC1.BMP\n" % h)
    print("subtitle ink right edge: statement x %d, question x %d (A status box: d18 x 456, T2 x 400)" %
          (ink_right(cur), ink_right(new)))
    print("PIC1.BMP", h)


if __name__ == "__main__":
    main()
