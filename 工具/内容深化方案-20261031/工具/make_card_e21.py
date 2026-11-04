"""e21 交付上卡包（图片部分）与素材检查（2026-11-01，Claude；用户 11-01：交付只含 640 原尺寸与 1280 缩小，320 移出）。
  python3 -B make_card_e21.py          -> ../上卡包-e21/（PIC1..PIC7.BMP、sha256.txt、显示模拟 PNG、检查结果.txt）
  python3 -B make_card_e21.py --check DIR   只检查一个目录（例如准备拷进卡的根目录）
来源：
  PIC1 / PIC2 / PIC4 = 清晰度方案-20261031/T2b-上卡BMP（逐字节复制并核 sha256；PIC2 是 §10.3 的拍频改句）；
  PIC3 = 同一张展板 3 画面（t2_header.py 的 T2 页头）直接存 640x480，不再走 320（原 P3-b）；
  PIC5 / PIC6 = 预览/歌曲图/BMP 的 640 版（草稿美术，用户实屏选 640）；
  PIC7 = 结案图（R-b：layout_preview.pic_report_rb，页头换成 T2 页头），640x480。
检查（交付范围）：PIC1 必须 1280x960，PIC2..PIC7 必须 640x480；24 位、无压缩、文件大小 = 54 + 行字节 x 行数；
  任何 320x240 或其他尺寸都判 FAIL。录音文件不在本包（沿用现有卡上的录音，真实乐器素材另出）。
"""
import hashlib
import os
import shutil
import struct
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.normpath(os.path.join(HERE, "..", ".."))
CLR = os.path.join(WORK, "清晰度方案-20261031")
sys.path.insert(0, os.path.join(CLR, "工具"))
sys.path.insert(0, HERE)
OUT = os.path.join(HERE, "..", "上卡包-e21")
SIZES = {1: (1280, 960)}
SIZES.update({n: (640, 480) for n in range(2, 8)})


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def bmp_info(p):
    b = open(p, "rb").read(54)
    if len(b) < 54 or b[:2] != b"BM":
        return None
    off, dib = struct.unpack("<II", b[10:18])
    w, h, planes, bpp, comp = struct.unpack("<iiHHI", b[18:34])
    return dict(off=off, dib=dib, w=w, h=abs(h), planes=planes, bpp=bpp, comp=comp, size=os.path.getsize(p))


def check(d):
    bad = []
    for n in range(1, 8):
        p = os.path.join(d, "PIC%d.BMP" % n)
        if not os.path.exists(p):
            bad.append("PIC%d.BMP 缺" % n)
            continue
        i = bmp_info(p)
        w, h = SIZES[n]
        if i is None:
            bad.append("PIC%d.BMP 不是 BMP" % n)
            continue
        row = (w * 3 + 3) // 4 * 4
        ok = (i["w"], i["h"]) == (w, h) and i["bpp"] == 24 and i["comp"] == 0 and i["planes"] == 1 and i["size"] == i["off"] + row * h
        print("PIC%d.BMP %dx%d %d bit, %d bytes: %s (交付要求 %dx%d)" % (n, i["w"], i["h"], i["bpp"], i["size"], "OK" if ok else "FAIL", w, h))
        if not ok:
            bad.append("PIC%d.BMP %dx%d %d bit（应 %dx%d 24 bit）" % (n, i["w"], i["h"], i["bpp"], w, h))
    extra = sorted(f for f in os.listdir(d) if f.upper().startswith("PIC") and f.upper().endswith(".BMP")
                   and f.upper() not in {"PIC%d.BMP" % n for n in range(1, 8)})
    if extra:
        bad.append("多余的图片文件 %s（交付只读 PIC1..PIC7）" % extra)
    print("\n".join(bad) if bad else "交付范围检查：PIC1 1280x960，PIC2..PIC7 640x480，无 320")
    print("CHECK:", "PASS" if not bad else "FAIL")
    return bad


def build():
    import make_clarity as C
    import t2_header as T
    import layout_preview as LP
    A8 = C.A8
    os.makedirs(OUT, exist_ok=True)
    src_t2b = os.path.join(CLR, "T2b-上卡BMP")
    want = {l.split()[1].lstrip("*"): l.split()[0] for l in open(os.path.join(src_t2b, "sha256.txt"), encoding="utf-8") if l.strip()}
    for n in (1, 2, 4):
        f = "PIC%d.BMP" % n
        shutil.copyfile(os.path.join(src_t2b, f), os.path.join(OUT, f))
        if sha(os.path.join(OUT, f)) != want[f]:
            sys.exit("make_card_e21: %s 与 T2b 的 sha256 不符" % f)
    orig, orig_s = C.header, A8.header
    C.header, A8.header = T.header, T.header_small
    try:
        p3 = C.pic3().done()
        p7 = LP.pic_report_rb().done()
    finally:
        C.header, A8.header = orig, orig_s
    A8.save_bmp(p3, os.path.join(OUT, "PIC3.BMP"), (640, 480))
    A8.save_bmp(p7, os.path.join(OUT, "PIC7.BMP"), (640, 480))
    p3.save(os.path.join(OUT, "PIC3-显示模拟.png"))
    p7.save(os.path.join(OUT, "PIC7-显示模拟.png"))
    song = os.path.join(HERE, "..", "预览", "歌曲图", "BMP")
    for n, nm in ((5, "茉莉花"), (6, "友谊地久天长")):
        shutil.copyfile(os.path.join(song, "PIC%d-%s-640.BMP" % (n, nm)), os.path.join(OUT, "PIC%d.BMP" % n))
    lines = ["%s *PIC%d.BMP" % (sha(os.path.join(OUT, "PIC%d.BMP" % n)), n) for n in range(1, 8)]
    open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print("\n".join(lines))


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--check":
        return 1 if check(sys.argv[2]) else 0
    build()
    import io
    import contextlib
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        bad = check(OUT)
    print(buf.getvalue(), end="")
    open(os.path.join(OUT, "检查结果.txt"), "w", encoding="utf-8", newline="\n").write(buf.getvalue())
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
