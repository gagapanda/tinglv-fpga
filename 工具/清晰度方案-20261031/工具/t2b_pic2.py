"""T2b（2026-11-01，Claude；内容深化方案 §10.3）：PIC2 校律底图的拍频例句不再绑定具体数字。
  python3 -B 工具/t2b_pic2.py   -> ../T2b-上卡BMP/（PIC1..4.BMP + sha256.txt + 显示模拟 + 对照-页头.png + 对照-PIC2.png）
原因：按键页的第 5 图位未载入（或 P2d 安全回退）时显示 PIC2；PIC2 原写“262 与 266 Hz：每秒约 4 拍”，而按键页
两律对照是随键变化的（如 332 / 330 每秒 2 拍），两者同屏会矛盾。具体数字只由 B 的动态第 0 行给出。
改法：只把这一句换成通用规则“差几赫兹，每秒就拍几下”（与上一行“拍频 = 两音频率之差”、下一行“越接近，拍越慢”
连读）；字号、颜色、位置不变。页头仍用 t2_header.py 的 T2 页头。
不改 make_clarity.py / t2_header.py，不写 T0-上卡BMP/、T2-上卡BMP/。检查：PIC1 / 3 / 4 与 T2-上卡BMP 逐字节相同。
"""
import hashlib
import os
import sys

from PIL import Image, ImageChops

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_clarity as C  # noqa: E402
import t2_header as T  # noqa: E402

OLD = "262 与 266 Hz：每秒约 4 拍"
NEW = "差几赫兹，每秒就拍几下"
OUT = os.path.join(C.ROOT, "T2b-上卡BMP")
REF = os.path.join(C.ROOT, "T2-上卡BMP")


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def main():
    hit = [0]
    orig = C.text

    def text(a, pos, s, *k, **kw):
        if s == OLD:
            hit[0] += 1
            s = NEW
        return orig(a, pos, s, *k, **kw)
    C.text, T.OUT = text, OUT
    try:
        r = T.main()
    finally:
        C.text = orig
    bad = []
    if hit[0] == 0:
        bad.append("PIC2 的例句没找到（make_clarity.py 变了？）")
    for i in (1, 3, 4):
        if sha(os.path.join(OUT, "PIC%d.BMP" % i)) != sha(os.path.join(REF, "PIC%d.BMP" % i)):
            bad.append("PIC%d 与 T2-上卡BMP 不同" % i)
    if sha(os.path.join(OUT, "PIC2.BMP")) == sha(os.path.join(REF, "PIC2.BMP")):
        bad.append("PIC2 没变")
    a = Image.open(os.path.join(REF, "PIC2-显示模拟.png")).convert("RGB")
    b = Image.open(os.path.join(OUT, "PIC2-显示模拟.png")).convert("RGB")
    box = ImageChops.difference(a, b).getbbox()
    print("PIC2 changed pixels in box %s (expected: only around the line at y 260, x < 420)" % (box,))
    if box is None or box[1] < 240 or box[3] > 280 or box[2] > 420:
        bad.append("PIC2 改动范围 %s 超出例句一行" % (box,))
    sh = Image.new("RGB", (640, 2 * 480 + 8), (40, 40, 40))
    sh.paste(a, (0, 0))
    sh.paste(b, (0, 488))
    sh.save(os.path.join(OUT, "对照-PIC2.png"))
    print("\n".join(bad) if bad else "PIC1 / 3 / 4 = T2-上卡BMP byte for byte; PIC2 differs only in the example line")
    ok = r == 0 and not bad
    print("T2b RESULT:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
