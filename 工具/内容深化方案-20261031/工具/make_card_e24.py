"""e24 上卡包（2026-11-02，Claude）：PIC3 加四张乐器卡（展板 3 讲解页同步选框的底图）+ 定稿录音 CLIP1..4。
  python3 -B make_card_e24.py     -> ../上卡包-e24/（PIC1..PIC7.BMP、CLIP1..4.WAV、sha256.txt、PIC3-显示模拟.png、对照-PIC3.png、检查结果.txt）
PIC3：make_card_e21 同一流程（make_clarity.pic3 + T2 页头），窗口里的正文改为两行（标题、“合成声差在谐波 · 乐器还看起音与衰减”），
  去掉“讲解时播放录音”，窗口下部画四张乐器卡（竹笛 / 二胡 / 古筝 / 编钟 + 吹管 / 拉弦 / 弹拨 / 击奏 + 线条图标）。
  卡 k 的卡面 x 71 + 124 k .. 182 + 124 k、y 252 .. 353；A 的选框画在卡面外 3 px（edit_e24_disp.py，外沿 68 + 124 k .. 185 + 124 k、
  249 .. 356）。右侧案件二的四个波形候选卡不动。
检查：原函数重渲染 PIC3 = 上卡包-e23 逐字节相同；改动像素只在窗口内（52..572 x 114..366）；乐器卡、选框外沿都不进表 1 / 表 2
  的任何 L4 行框；卡面不碰选框位置（选框位置的像素是窗口底色或卡外沿以外）。
CLIP1..4 = 录音素材候选-Claude-20261102/定稿候选/ 竹笛-A / 二胡-A / 古筝-A / 编钟-A（用户 11-02 试听确认），check_clip 判格式。
PIC1 / 2 / 4..7 = 上卡包-e23 逐字节复制。
"""
import contextlib
import hashlib
import io
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageChops

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_card_e21 as K  # noqa: E402
import make_clarity as C  # noqa: E402
import t2_header as T  # noqa: E402

A8 = C.A8
SS_S = A8.S if hasattr(A8, "S") else None
REF = os.path.normpath(os.path.join(HERE, "..", "上卡包-e23"))
OUT = os.path.normpath(os.path.join(HERE, "..", "上卡包-e24"))
CLIPS = os.path.normpath(os.path.join(HERE, "..", "录音素材候选-Claude-20261102", "定稿候选"))
CHECK = os.path.normpath(os.path.join(HERE, "..", "..", "任务11-S8-候选e21", "工具", "check_clip.py"))
INSTR = [("竹笛", "吹管"), ("二胡", "拉弦"), ("古筝", "弹拨"), ("编钟", "击奏")]
CLIP_SRC = ["竹笛-A.wav", "二胡-A.wav", "古筝-A.wav", "编钟-A.wav"]
# L4 row boxes (x0, x1, y0, y1) of picture tables 1 (media page) and 2 (case 2 on PIC3), ui_row_table.v
BOXES = {1: [(16, 304, 50, 74), (344, 632, 50, 74), (16, 328, 80, 104), (344, 632, 80, 104), (32, 608, 428, 452),
             (32, 608, 454, 478), (128, 512, 196, 228), (584, 632, 392, 416)]}
LINE = (170, 210, 220)


def card_box(k):
    return 71 + 124 * k, 252, 182 + 124 * k, 353


def frame_box(k):
    return 68 + 124 * k, 249, 185 + 124 * k, 356


def S(v):
    import make_art_s5 as M
    return M.S(v)


def icon(a, k, x0, y0):
    cx = x0 + 55
    if k == 0:      # 竹笛: tube with holes and a tassel
        a.rect((x0 + 12, y0 + 24, x0 + 99, y0 + 32), fill=(150, 120, 70), outline=(200, 170, 110), width=1)
        for hx in (30, 50, 58, 66, 74, 82, 90):
            a.d.ellipse(S((x0 + hx - 2.2, y0 + 26, x0 + hx + 2.2, y0 + 30)), fill=(40, 30, 20))
        a.line([(x0 + 14, y0 + 32), (x0 + 12, y0 + 46)], (190, 60, 50), 2)
    elif k == 1:    # 二胡: neck, pegs, resonator, bow
        a.line([(cx, y0 + 6), (cx, y0 + 46)], (200, 170, 110), 2.4)
        a.line([(cx - 6, y0 + 11), (cx, y0 + 11)], (200, 170, 110), 2)
        a.line([(cx - 6, y0 + 17), (cx, y0 + 17)], (200, 170, 110), 2)
        a.rect((cx - 8, y0 + 38, cx + 8, y0 + 52), fill=(110, 70, 40), outline=(200, 170, 110), width=1)
        a.line([(x0 + 18, y0 + 44), (x0 + 96, y0 + 30)], LINE, 1.6)
    elif k == 2:    # 古筝: long sound board with strings and bridges
        pts = [(x0 + 10, y0 + 40), (x0 + 100, y0 + 22), (x0 + 101, y0 + 31), (x0 + 12, y0 + 50)]
        a.d.polygon([S(p) for p in pts], fill=(120, 80, 45), outline=(200, 170, 110))
        for i in range(5):
            t = 0.2 + 0.15 * i
            a.line([(x0 + 14, y0 + 41.5 + 1.5 * i), (x0 + 98, y0 + 23.5 + 1.5 * i)], LINE + (200,), 0.8)
            bx = x0 + 30 + 60 * t
            a.line([(bx, y0 + 38 - 12 * t + 1.5 * i - 2), (bx, y0 + 38 - 12 * t + 1.5 * i + 2)], (230, 220, 200), 1.2)
    else:           # 编钟: bell with a handle and bosses
        a.line([(cx, y0 + 6), (cx, y0 + 14)], (120, 160, 140), 3)
        pts = [(cx - 13, y0 + 14), (cx + 13, y0 + 14), (cx + 19, y0 + 46), (cx, y0 + 41), (cx - 19, y0 + 46)]
        a.d.polygon([S(p) for p in pts], fill=(70, 110, 95), outline=(140, 190, 165))
        for r in range(2):
            for c in range(3):
                bx, by = cx - 8 + 8 * c, y0 + 20 + 8 * r
                a.d.ellipse(S((bx - 1.6, by - 1.6, bx + 1.6, by + 1.6)), fill=(170, 210, 185))


def pic3_e24():
    a = C.M.Art() if hasattr(C, "M") else A8.M.Art()
    A8.header(a, "同律四声", "展板 3 · 案件二", 3, small=True)
    A8.window(a)
    C.text(a, (312, 150), "同一音高 · 四种声型", 26, C.BRASS_HI, 700, "mm")
    C.text(a, (312, 214), "合成声：差别在谐波 · 真乐器：还看起音与衰减", 18, C.BODY, 600, "mm", fit=500)
    for k, (nm, kind) in enumerate(INSTR):
        x0, y0, x1, y1 = card_box(k)
        a.rect((x0, y0, x1, y1), fill=(20, 36, 62), outline=C.BRASS_DIM, width=2)
        icon(a, k, x0, y0)
        C.text(a, ((x0 + x1) / 2, y0 + 72), nm, 22, C.BRASS_HI, 700, "mm")
        C.text(a, ((x0 + x1) / 2, y0 + 92), kind, 14, C.MUTED, 600, "mm")
    for k in range(4):                                       # case 2 waveform candidates (unchanged)
        x0, y0, x1, y1 = C.G["cards"][k]
        a.rect((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(20, 36, 62), outline=C.BRASS_DIM, width=2)
        C.text(a, (x0 + 11, y0 + 14), str(k + 1), 16, C.BRASS_HI, 800, "mm")
        v = A8.wave(k)
        a.line([(x0 + 10 + 40 * i / 60.0, y0 + 36 - 10 * v[i]) for i in range(61)], (170, 210, 220), 2.4)
    C.text(a, (606, 374), "示意", 14, C.MUTED, 600, "mm")
    return a


def render(fn):
    orig, orig_s = C.header, A8.header
    C.header, A8.header = T.header, T.header_small
    try:
        return fn().done()
    finally:
        C.header, A8.header = orig, orig_s


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def main():
    bad = []
    os.makedirs(OUT, exist_ok=True)
    old = render(C.pic3)
    tmp = os.path.join(OUT, "_old_PIC3.BMP")
    A8.save_bmp(old, tmp, (640, 480))
    if sha(tmp) != sha(os.path.join(REF, "PIC3.BMP")):
        bad.append("原函数重渲染 PIC3 与 上卡包-e23 不同（流程不可复现）")
    os.remove(tmp)
    new = render(pic3_e24)
    A8.save_bmp(new, os.path.join(OUT, "PIC3.BMP"), (640, 480))
    new.save(os.path.join(OUT, "PIC3-显示模拟.png"))
    d = ImageChops.difference(old.convert("RGB"), new.convert("RGB")).getbbox()
    print("PIC3 changed box", d)
    if d is None or d[0] < 52 or d[1] < 114 or d[2] > 572 or d[3] > 366:
        bad.append("PIC3 改动范围 %s 超出窗口 52..572 x 114..366" % (d,))
    for k in range(4):
        for name, (x0, y0, x1, y1) in (("卡", card_box(k)), ("选框", frame_box(k))):
            for bx0, bx1, by0, by1 in BOXES[1]:
                if x0 < bx1 and bx0 < x1 and y0 < by1 and by0 < y1:
                    bad.append("%s %d %s 进了行框 %s" % (name, k, (x0, y0, x1, y1), (bx0, bx1, by0, by1)))
    sh = Image.new("RGB", (1290, 480), (40, 40, 40))
    sh.paste(old.convert("RGB"), (0, 0))
    sim = new.convert("RGB").copy()
    from PIL import ImageDraw
    dr = ImageDraw.Draw(sim)
    x0, y0, x1, y1 = frame_box(3)                          # what A draws while CLIP4 plays (3 px, 00E0A0)
    for i in range(3):
        dr.rectangle([x0 + i, y0 + i, x1 - 1 - i, y1 - 1 - i], outline=(0, 224, 160))
    sh.paste(sim, (650, 0))
    sh.save(os.path.join(OUT, "对照-PIC3.png"))
    for n in (1, 2, 4, 5, 6, 7):
        shutil.copyfile(os.path.join(REF, "PIC%d.BMP" % n), os.path.join(OUT, "PIC%d.BMP" % n))
    for i, f in enumerate(CLIP_SRC):
        shutil.copyfile(os.path.join(CLIPS, f), os.path.join(OUT, "CLIP%d.WAV" % (i + 1)))
    r = subprocess.run([sys.executable, "-I", CHECK] + [os.path.join(OUT, "CLIP%d.WAV" % (i + 1)) for i in range(4)],
                       capture_output=True, text=True)
    print(r.stdout.strip())
    if r.returncode or "RESULT: PASS" not in r.stdout:
        bad.append("CLIP 格式检查失败")
    lines = ["%s *PIC%d.BMP" % (sha(os.path.join(OUT, "PIC%d.BMP" % n)), n) for n in range(1, 8)]
    lines += ["%s *CLIP%d.WAV" % (sha(os.path.join(OUT, "CLIP%d.WAV" % n)), n) for n in range(1, 5)]
    open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        cb = K.check(OUT)
    bad += [b for b in cb if "多余" not in b or "CLIP" not in b]
    rep = buf.getvalue() + r.stdout + "\n" + ("\n".join(bad) if bad else
          "PIC3：只改窗口内（乐器卡），卡与选框不进行框；PIC1/2/4..7 = 上卡包-e23；CLIP1..4 = 定稿候选 A") + "\n"
    rep += "RESULT: %s\n" % ("PASS" if not bad else "FAIL")
    open(os.path.join(OUT, "检查结果.txt"), "w", encoding="utf-8", newline="\n").write(rep)
    print(rep + "\n".join(lines))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main())
