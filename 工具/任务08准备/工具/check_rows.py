"""任务08准备：OSD 行表（A 侧坐标契约）与最坏情况校验。

行表 = 每页每行 (anchor_x, y, 对齐 L/R/C, 最大格数, 倍数)。A 的像素起点按 02 第 3.4 节：
  L: x0 = anchor_x            R: x0 = anchor_x - 8*len*s            C: x0 = anchor_x - 4*len*s
校验：
  1. 每行"最大框"（按最大格数）在 0..640 x 0..480 内，且与同页其他行、A 状态区互不重叠；
  2. 每行所有可能内容（取最坏字段：1000 Hz、-459 Hz、99:59+、99+ 次、标志组合）的实际格数
     不超过最大格数；
  3. 按真实点阵（中文 SimSun 16 px 点阵，ASCII Consolas 8x16）渲染最坏内容，输出 PNG 供目视检查。
输出：../布局稿/行表校验.md、../布局稿/行表最坏-<页>.png。用法：python -B check_rows.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "布局稿")
FZ = ImageFont.truetype("C:/Windows/Fonts/simsun.ttc", 16)
FA = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 14)

ASTAT = (452, 8, 632, 42)          # A 自报状态区（两行），所有页
# 页: 行号 -> (anchor_x, y, 对齐, 最大格数, 倍数, [最坏内容...])
CASE_COMMON = {
    0: (16, 52, "L", 30, 1, ["试听:对照(目标+你的混音谱)", "试听:交替(候选)", "试听:目标声音"]),
    1: (632, 52, "R", 12, 1, ["用时 99:59+"]),
    4: (320, 446, "C", 40, 1, ["未匹配,切到对照继续尝试", "已接近,切到对照试听细调", "按任一键继续  10",
                               "记录无效,重新播放目标", "正在记录目标频谱 3", "参数参考(未实测)",
                               "未指认正确,再看谐波的位置", "按住 2 秒放弃"]),
    5: (320, 464, "C", 40, 1, ["侦探助手:目标 659 Hz  差 -459 Hz", "目标 659 Hz  差 -459 Hz",
                               "侦探助手:方音源(方波)"]),
    6: (320, 180, "C", 20, 2, ["破案!", "指认正确!"]),
}
PAGES = {
    "首页": {
        6: (320, 396, "C", 20, 2, ["按确认开始破案"]),
        7: (632, 452, "R", 8, 1, ["讲解"]),
    },
    "音高卷宗": {**CASE_COMMON, **{
        2: (16, 72, "L", 26, 1, ["你的声音(设定)1000 Hz", "完全对齐", "差 1 Hz,判定通过"]),
        3: (632, 72, "R", 26, 1, ["混音谱峰 1171.9 Hz(估计)", "目标峰 1171.9 Hz(估计)", "观测峰 1171.9 Hz(估计)"]),
    }},
    "音色卷宗": {**CASE_COMMON, **{
        2: (16, 72, "L", 24, 1, ["基频 659 Hz(同案件一)"]),
        3: (632, 72, "R", 24, 1, ["候选 4/4:齿音源(锯齿)", "候选 2/4:柔音源(三角)"]),
    }},
    "结案报告": {
        0: (320, 92, "C", 20, 2, ["破案!"]),
        1: (40, 134, "L", 40, 1, ["目标:659 Hz  齿音源(锯齿)"]),
        2: (40, 154, "L", 40, 1, ["案件一 用时 99:59+ 尝试 99+ 次 完全对齐", "案件一 用时 99:59+ 尝试 99+ 次 差 1 Hz"]),
        3: (40, 174, "L", 40, 1, ["案件二 用时 99:59+ 尝试 99+ 次"]),
        4: (40, 194, "L", 40, 1, ["设定差 -459 Hz  混音谱峰 1171.9 Hz(估计)", "设定差 0 Hz  观测峰 缺测"]),
        5: (40, 214, "L", 40, 1, ["辅助完成  参数参考(未实测)  讲解"]),
        7: (320, 446, "C", 40, 1, ["按确认重新开始  20"]),
    },
}


def cells(t):
    return sum(2 if ord(c) >= 0x80 else 1 for c in t)


def x0(anchor, align, n, s):
    return anchor if align == "L" else anchor - 8 * n * s if align == "R" else anchor - 4 * n * s


def box(r):
    ax, y, al, mx, s, _ = r
    a = x0(ax, al, mx, s)
    return (a, y, a + 8 * mx * s, y + 16 * s)


def overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def draw_text(d, x, y, t, s, col):
    for ch in t:
        if ord(ch) >= 0x80:
            g = Image.new("L", (16, 16), 0)
            ImageDraw.Draw(g).text((0, 0), ch, fill=255, font=FZ)
            w = 16
        else:
            g = Image.new("L", (8, 16), 0)
            ImageDraw.Draw(g).text((0, 2), ch, fill=255, font=FA)
            g = g.point(lambda v: 255 if v >= 110 else 0)
            w = 8
        if s == 2:
            g = g.resize((w * 2, 32), Image.NEAREST)
        d.bitmap((x, y), g, fill=col)
        x += w * s


def main():
    os.makedirs(OUT, exist_ok=True)
    lines = ["# OSD 行表与最坏情况校验（check_rows.py 生成）", "",
             "坐标契约：A 按 图号+行号 查本表；像素起点 L: x0=anchor，R: x0=anchor−8·len·s，C: x0=anchor−4·len·s"
             "（s=2 为 2 倍字）。最大框按最大格数计算。", ""]
    bad = 0
    for page, rows in PAGES.items():
        lines += ["## " + page, "", "| 行 | anchor_x | y | 对齐 | 最大格数 | 倍数 | 最大框 x | 最坏内容（格数） | 结论 |",
                  "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
        img = Image.new("RGB", (640, 480), (11, 15, 26))
        d = ImageDraw.Draw(img)
        d.rectangle(ASTAT, outline=(255, 122, 224))
        for k, r in sorted(rows.items()):
            b = box(r)
            ok = b[0] >= 0 and b[2] <= 640 and b[1] >= 0 and b[3] <= 480
            why = []
            if not ok:
                why.append("出屏")
            for k2, r2 in rows.items():
                if k2 != k and overlap(b, box(r2)):
                    ok = False
                    why.append("与行%d重叠" % k2)
            if overlap(b, ASTAT):
                ok = False
                why.append("与A状态区重叠")
            if r[3] * r[4] > 40:
                ok = False
                why.append("最大格数超过行缓冲 40 格")
            worst = max(r[5], key=cells)
            for t in r[5]:
                if cells(t) > r[3]:
                    ok = False
                    why.append("“%s”%d格超限" % (t, cells(t)))
            bad += 0 if ok else 1
            lines.append("| %d | %d | %d | %s | %d | %d | %d–%d | %s（%d） | %s |"
                         % (k, r[0], r[1], r[2], r[3], r[4], b[0], b[2], worst, cells(worst),
                            "通过" if ok else "；".join(why)))
            d.rectangle((b[0], b[1], b[2] - 1, b[3] - 1), outline=(56, 216, 240))
            n = cells(worst)
            draw_text(d, x0(r[0], r[2], n, r[4]), r[1], worst, r[4], (255, 255, 255))
        img.save(os.path.join(OUT, "行表最坏-%s.png" % page))
        lines.append("")
    lines.append("**结果：%s**（%d 行有问题）" % ("全部通过" if bad == 0 else "有问题", bad))
    open(os.path.join(OUT, "行表校验.md"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print("rows with problems:", bad)


if __name__ == "__main__":
    main()
