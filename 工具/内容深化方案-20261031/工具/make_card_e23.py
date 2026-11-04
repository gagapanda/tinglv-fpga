"""e23 上卡包（2026-11-02，Claude）：dBFS 纵轴单位移出第 2 行压暗框（方案 §10.4；实屏 11-02 仍可见被盖）。
  python3 -B make_card_e23.py     -> ../上卡包-e23/（PIC1..PIC7.BMP、sha256.txt、对照-dBFS.png、检查结果.txt）
原来：make_art_s8.dbfs() 把 "dBFS"（9 px）画在 (38, 104) 右对齐，落在表 1（PIC2 / 按键页）第 2 行框 y 80..104 及压暗边里。
现在：同一函数把单位画在纵轴刻度下方 (38, 376)、14 px（数据区外，-60 与“能量”之间；左侧 x < 48 在 A 的频率刻度带之外），
      刻度数字和刻线不变。用 dbfs() 的只有 PIC2（make_clarity.pic2，经 T2 页头 + T2b 例句）和 PIC5 / PIC6（make_song_bg）。
做法（不写任何旧目录）：
  1. 原函数照原流程重渲染 PIC2 / PIC5 / PIC6 到临时目录，必须与 上卡包-e21 逐字节相同（证明流程可复现）；
  2. 换 dbfs 后再渲染一次，改动像素只许在旧标签框 (0..44, 92..116) 与新标签框 (0..44, 364..388) 内；
  3. 新标签像素不进表 1 任何 L4 行框（sim/vi_e23/ui_maxbox_l4.vh 同源：ui_row_table.v）；
  4. PIC1 / 3 / 4 / 7 从 上卡包-e21 逐字节复制；make_card_e21.check() 判交付范围。
"""
import contextlib
import hashlib
import io
import os
import shutil
import sys
import tempfile

from PIL import Image, ImageChops

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_card_e21 as K  # noqa: E402  (sets up the paths of 清晰度方案 / 美术稿)
import make_song_bg as MS  # noqa: E402
import make_clarity as C  # noqa: E402
import t2_header as T  # noqa: E402

A8 = C.A8
assert MS.A8 is A8
OUT = os.path.normpath(os.path.join(HERE, "..", "上卡包-e23"))
REF = os.path.normpath(os.path.join(HERE, "..", "上卡包-e21"))
OLD_BOX = (0, 92, 45, 117)
NEW_BOX = (0, 364, 45, 389)
# L4 row boxes of picture table 1 (PIC2 and the keypad page): ui_row_table.v via make_vi_e23.maxbox (x0, x1, y0, y1)
T1_BOXES = [(16, 304, 50, 74), (344, 632, 50, 74), (16, 328, 80, 104), (344, 632, 80, 104), (32, 608, 428, 452),
            (32, 608, 454, 478), (128, 512, 196, 228), (584, 632, 392, 416)]


def dbfs_new(a, xr=38, ticks=True):
    A8.text(a, (xr, 376), "dBFS", 14, A8.MUTED, 500, "rm")
    for i in range(7):
        y = 120 + 40 * i
        A8.text(a, (xr, y), "0" if i == 0 else "-%d" % (10 * i), 10, A8.MUTED, 500, "rm")
        if ticks:
            a.line([(41, y), (50, y)], A8.MUTED + (160,), 1)


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def render(tmp):
    """PIC2 as t2b_pic2.py (T2 header + the T2b example line), PIC5 / 6 as make_song_bg.py (640 native)."""
    import t2b_pic2 as TB
    hit = [0]
    orig = C.text

    def text(a, pos, s, *k, **kw):
        if s == TB.OLD:
            hit[0] += 1
            s = TB.NEW
        return orig(a, pos, s, *k, **kw)
    out0 = T.OUT
    C.text, T.OUT = text, tmp
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            r = T.main()
    finally:
        C.text, T.OUT = orig, out0
    assert r == 0 and hit[0] >= 1, "T2 / T2b render"   # the example line is drawn twice (BMP and the display simulation)
    for kind in (0, 1):
        A8.save_bmp(MS.song(kind, False).done(), os.path.join(tmp, "PIC%d.BMP" % (5 + kind)), (640, 480))
    return {n: os.path.join(tmp, "PIC%d.BMP" % n) for n in (2, 5, 6)}


def main():
    bad = []
    t_old, t_new = tempfile.mkdtemp(prefix="e23_old_"), tempfile.mkdtemp(prefix="e23_new_")
    old = render(t_old)
    for n, p in old.items():
        if sha(p) != sha(os.path.join(REF, "PIC%d.BMP" % n)):
            bad.append("PIC%d：原函数重渲染与 上卡包-e21 不同（流程不可复现）" % n)
    orig = A8.dbfs
    A8.dbfs = dbfs_new
    try:
        new = render(t_new)
    finally:
        A8.dbfs = orig
    os.makedirs(OUT, exist_ok=True)
    sheet = Image.new("RGB", (3 * 2 * 140 + 50, 2 * 400 + 10), (40, 40, 40))
    for j, n in enumerate((2, 5, 6)):
        a = Image.open(old[n]).convert("RGB")
        b = Image.open(new[n]).convert("RGB")
        diff = ImageChops.difference(a, b)
        for name, box in (("old", OLD_BOX), ("new", NEW_BOX)):
            pass
        # every changed pixel must lie in one of the two label boxes
        m = diff.convert("L").point(lambda v: 255 if v else 0)
        outside = m.copy()
        for x0, y0, x1, y1 in (OLD_BOX, NEW_BOX):
            outside.paste(0, (x0, y0, x1, y1))
        if outside.getbbox() is not None:
            bad.append("PIC%d：标签框外有像素变化 %s" % (n, outside.getbbox()))
        if m.crop(NEW_BOX).getbbox() is None or m.crop(OLD_BOX).getbbox() is None:
            bad.append("PIC%d：旧标签没去掉或新标签没画上" % n)
        # the new label's ink must stay out of every table-1 row box
        nb = m.crop(NEW_BOX).getbbox()
        if nb:
            x0, y0, x1, y1 = nb[0] + NEW_BOX[0], nb[1] + NEW_BOX[1], nb[2] + NEW_BOX[0], nb[3] + NEW_BOX[1]
            for bx0, bx1, by0, by1 in T1_BOXES:
                if x0 < bx1 and bx0 < x1 and y0 < by1 and by0 < y1:
                    bad.append("PIC%d：新标签 (%d..%d, %d..%d) 进了行框 %s" % (n, x0, x1, y0, y1, (bx0, bx1, by0, by1)))
            print("PIC%d: new label ink x %d..%d, y %d..%d (14 px); changed pixels only in the two label boxes" % (n, x0, x1, y0, y1))
        shutil.copyfile(new[n], os.path.join(OUT, "PIC%d.BMP" % n))
        for i, im in enumerate((a, b)):
            for k, (x0, y0) in enumerate(((0, 80), (0, 340))):
                c = im.crop((x0, y0, x0 + 140, y0 + 60)).resize((280, 120), Image.NEAREST)
                sheet.paste(c, (j * 290 + 5, i * 405 + k * 130 + 5))
    sheet.save(os.path.join(OUT, "对照-dBFS.png"))
    for n in (1, 3, 4, 7):
        shutil.copyfile(os.path.join(REF, "PIC%d.BMP" % n), os.path.join(OUT, "PIC%d.BMP" % n))
        if sha(os.path.join(OUT, "PIC%d.BMP" % n)) != sha(os.path.join(REF, "PIC%d.BMP" % n)):
            bad.append("PIC%d 复制不一致" % n)
    lines = ["%s *PIC%d.BMP" % (sha(os.path.join(OUT, "PIC%d.BMP" % n)), n) for n in range(1, 8)]
    open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        cb = K.check(OUT)
    bad += cb
    rep = buf.getvalue() + ("\n".join(bad) if bad else "PIC2 / 5 / 6：只有 dBFS 标签移动；PIC1 / 3 / 4 / 7 = 上卡包-e21") + "\n"
    rep += "RESULT: %s\n" % ("PASS" if not bad else "FAIL")
    open(os.path.join(OUT, "检查结果.txt"), "w", encoding="utf-8", newline="\n").write(rep)
    print(rep + "\n".join(lines))
    shutil.rmtree(t_old, ignore_errors=True)
    shutil.rmtree(t_new, ignore_errors=True)
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main())
