"""任务09-S6（S6-A）：调节回显与开机卡的唯一来源（文案、几何、颜色、档位表）和逐像素参考模型。

被 gen_s6.py（生成 RTL 的字库、文案 ROM 与常量）和 run_post6.py（V-A1x：RTL 输出与本模型逐像素比较）导入。
字形：GNU Unifont 18.0.01（../字体/，OFL-1.1，与 S3/S4 同一份）。
档位（下一阶段方案修订 2 §3）：
  音量 11 档 +6 … −24 dB（3 dB 一档），默认 0 dB；G = round(32768 · 10^(dB/20))，18 位，HDMI = sat24((pcm16 · G + 64) >> 7)
  屏幕亮度 100/85/70/55/40/25 %，c = 256/218/179/141/102/64；底图亮度 100/75/50/25 %，c = 256/192/128/64；
  out = (x · c + 128) >> 8（每通道），c = 256 直通
任务10-S7（实施契约-修订2 §5）：第 4 项“轮播间隔”2/3/5/8/12 s（ivl 0..4，默认 2 = 5 s），5 段，填充 = ivl + 1，
  范围文字“卷帘展开后计时”；槽重排为 0–3 项目行、4–8 数值行、9–15 开机卡（16 槽，文案 ROM 满）。
任务11-S8（S8-R，实施契约-修订2 §4）：开机卡加槽 16..19（文案 ROM 32 槽 x 64 格）：读录音阶段（cld）第 258 行
  “正在读取声音 k/4”（k = 已检查的片段数，进度格同）、第 306 行“展板 4/4 已就绪，正在检查录音”；加载结束有格式错误
  的片段时开机卡保持（cbad）：“声音 m/4  CLIPn 格式错误 xx”（m = 可用片段数，进度格同；n、xx = 第一个格式错误的片段与
  错误码）、“格式错误的片段已停用”。字形顺序：S7 的字形在前（字形号不变），S8 新增的在后。
"""
import gzip
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.normpath(os.path.join(HERE, "..", "字体", "unifont-18.0.01.hex.gz"))

# ---------------------------------------------------------------- levels
VOL_DB = [6 - 3 * i for i in range(11)]
VOL_G = [int(math.floor(32768 * 10 ** (d / 20.0) + 0.5)) for d in VOL_DB]
VOL_DEF = 2
SCR_PCT = [100, 85, 70, 55, 40, 25]
SCR_C = [256, 218, 179, 141, 102, 64]
BASE_PCT = [100, 75, 50, 25]
BASE_C = [256, 192, 128, 64]
assert VOL_G[VOL_DEF] == 32768 and all(round(p * 256 / 100) == c for p, c in zip(SCR_PCT, SCR_C))
assert all(round(p * 256 / 100) == c for p, c in zip(BASE_PCT, BASE_C))
IVL_S = [2, 3, 5, 8, 12]
IVL_DEF = 2

# ---------------------------------------------------------------- colours
BG, BRASS, TEAL, SEG_OFF = 0x0A1428, 0xC9A45C, 0x00E0A0, 0x28384F
WHITE, GREY, IVORY, BRASS_HI, ORANGE, MUTED = 0xFFFFFF, 0x9AA4B4, 0xF2E8D0, 0xE8C47A, 0xFF9000, 0x7A8496

# ---------------------------------------------------------------- dynamic cells (string ROM codes F0..FC)
DYN = {"V0": 0xF0, "V1": 0xF1, "V2": 0xF2, "S0": 0xF3, "S1": 0xF4, "S2": 0xF5, "B0": 0xF6, "B1": 0xF7, "B2": 0xF8,
       "N": 0xF9, "ES": 0xFA, "EH": 0xFB, "EL": 0xFC, "I0": 0xFD, "I1": 0xFE}
SCOPE = 38                    # cell of the echo row-2 scope text (x = 20 + 8 * 38 = 324)

# slots (16 x 64 cells): (text, x0, y0 or None, scale, main colour, alt colour); "~...~" = alt colour cells;
# echo rows are placed at run time (y = box + 2 / box + 21)
ITEMS = ["音量", "屏幕亮度", "底图亮度", "轮播间隔"]


def item_row(sel):
    """'调节  ' + items joined by one space; an item is ' name ' or '[name]' (selected, alt colour)."""
    return "调节  " + " ".join(("~[%s]~" if i == sel else " %s ") % n for i, n in enumerate(ITEMS))


SLOTS = [(item_row(i), 20, None, 1, GREY, TEAL) for i in range(4)] + [   # 0..3: item i selected
    ("音量 {V0}{V1}{V2} dB", 20, None, 1, WHITE, GREY),                           # 4 volume (+ scope)
    ("音量 {V0}{V1}{V2} dB", 20, None, 1, WHITE, GREY),                           # 5 volume, SW3 off
    ("屏幕亮度 {S0}{S1}{S2}%", 20, None, 1, WHITE, GREY),                         # 6
    ("底图亮度 {B0}{B1}{B2}%", 20, None, 1, WHITE, GREY),                         # 7
    ("轮播间隔 {I0}{I1} s", 20, None, 1, WHITE, GREY),                             # 8 (S7)
    ("  听律  ", 256, 150, 2, IVORY, IVORY),                                       # 9 boot title (2x; S8: 作品名)
    ("双FPGA音律互动展示系统", 216, 196, 1, BRASS_HI, BRASS_HI),                   # 10 (S8: 作品名, centred)
    ("正在读取展板  {N}/4", 252, 258, 1, WHITE, WHITE),                            # 11
    ("已就绪的图数，不是字节进度", 216, 306, 1, GREY, GREY),                       # 12
    ("展板读取失败  错误 {ES}-{EH}{EL}", 228, 258, 1, ORANGE, ORANGE),             # 13
    ("请工作人员检查 TF 卡", 240, 282, 1, WHITE, WHITE),                           # 14
    ("A 音画主机  读取 TF 卡", 232, 430, 1, MUTED, MUTED),                         # 15
    ("正在读取声音  {N}/4", 252, 258, 1, WHITE, WHITE),                            # 16 S8: clip phase
    ("声音 {N}/4  CLIP{ES} 格式错误 {EH}{EL}", 212, 258, 1, ORANGE, ORANGE),       # 17 S8: clip format error
    ("展板 4/4 已就绪，正在检查录音", 204, 306, 1, GREY, GREY),                    # 18 S8
    ("格式错误的片段已停用", 240, 306, 1, WHITE, WHITE),                           # 19 S8
]
assert len(SLOTS) == 20
N_S7 = 16                                  # slots of S7 (their glyphs keep the S7 glyph ids)
SCOPES = {4: "数字增益", 5: "SW3 静音中", 6: "整幅输出", 7: "只调图片层", 8: "卷帘展开后计时"}
S_VAL0, S_BOOT0 = 4, 9                     # first value row, first boot-card slot

BOX_X0, BOX_X1 = 12, 444
ROW1_DY, ROW2_DY = 2, 21
BAR_X0, BAR_PITCH, BAR_W, BAR_DY, BAR_H = 132, 16, 12, 2, 12
PRG_X0, PRG_PITCH, PRG_W, PRG_Y0, PRG_H = 256, 32, 26, 284, 12
NSEG = {0: 11, 1: 6, 2: 4, 3: 5}


def vol_text(i):
    """3 cells, right-aligned: ' +6', '  0', ' -9', '-24'."""
    v = VOL_DB[i]
    return ("%+d" % v if v else "0").rjust(3)


def ivl_text(i):
    """2 cells: ' 2', ' 3', ' 5', ' 8', '12'."""
    return ("%d" % IVL_S[i]).rjust(2)


def box_y(ui_mode):
    return 4 if ui_mode else 44


def load_unifont():
    g = {}
    with gzip.open(FONT, "rt", encoding="ascii") as f:
        for line in f:
            cp, bits = line.strip().split(":")
            g[int(cp, 16)] = bits
    return g


def parse(text):
    """-> list of cells: (kind, value, alt) with kind 'c' (char) or 'd' (dynamic code)."""
    out = []
    alt = False
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == "~":
            alt = not alt
            i += 1
        elif ch == "{":
            j = text.index("}", i)
            out.append(("d", DYN[text[i + 1:j]], alt))
            i = j + 1
        else:
            out.append(("c", ch, alt))
            i += 1
    return out


def charset():
    """ordered glyph list: index 0 blank, then ASCII used, then CJK halves (S7 texts); then the ASCII and CJK only
    the S8 slots use (S7 glyph ids unchanged). -> (ascii S7, cjk S7, ascii S8, cjk S8)"""
    def scan(texts, asc0, cjk0):
        asc, cjk = set(), []
        for t in texts:
            for kind, v, _ in parse(t):
                if kind == "c":
                    if ord(v) < 0x80:
                        if v not in asc0:
                            asc.add(v)
                    elif v not in cjk0 and v not in cjk:
                        cjk.append(v)
        return sorted(asc), cjk
    a0, c0 = scan([s[0] for s in SLOTS[:N_S7]] + list(SCOPES.values()), set(), [])
    a0 = sorted(set(a0) | set(" 0123456789+-ABCDEF"))
    a1, c1 = scan([s[0] for s in SLOTS[N_S7:]], set(a0), c0)
    return a0, c0, a1, c1


class Font:
    def __init__(self):
        uf = load_unifont()
        a0, c0, a1, c1 = charset()
        self.asc, self.cjk = a0 + a1, c0 + c1
        self.rows = [[0] * 16]               # glyph id -> 16 rows of 8 bits
        self.gid = {}
        for group, wide in ((a0, False), (c0, True), (a1, False), (c1, True)):
            for ch in group:
                bits = uf[ord(ch)]
                assert len(bits) == (64 if wide else 32), ch
                self.gid[ch] = len(self.rows)
                if wide:
                    w = [int(bits[4 * r:4 * r + 4], 16) for r in range(16)]
                    self.rows.append([v >> 8 for v in w])
                    self.rows.append([v & 0xFF for v in w])
                else:
                    self.rows.append([int(bits[2 * r:2 * r + 2], 16) for r in range(16)])
        assert len(self.rows) <= 0xF0, len(self.rows)

    def cells(self, text):
        """-> list of (code, alt): code = glyph id or dynamic code."""
        out = []
        for kind, v, alt in parse(text):
            if kind == "d":
                out.append((v, alt))
            elif ord(v) < 0x80:
                out.append((self.gid[v], alt))
            else:
                g = self.gid[v]
                out.append((g, alt))
                out.append((g + 1, alt))
        return out

    def slot_cells(self, s):
        c = self.cells(SLOTS[s][0])
        if s in SCOPES:
            assert len(c) <= SCOPE
            c = c + [(0, False)] * (SCOPE - len(c)) + [(g, True) for g, _ in self.cells(SCOPES[s])]
        assert len(c) <= 64
        return c

    def text_rom(self):
        """2048 x 9: {alt, code} (S8: 32 slots)"""
        rom = [0] * 2048
        for s in range(len(SLOTS)):
            for i, (g, alt) in enumerate(self.slot_cells(s)):
                rom[s * 64 + i] = (int(alt) << 8) | g
        return rom

    def dyn(self, code, p):
        """glyph id of a dynamic cell for the frame parameters p."""
        d = lambda ch: self.gid[ch]
        if code in (0xF0, 0xF1, 0xF2):
            return d(vol_text(p["vol"])[code - 0xF0])
        if code in (0xF3, 0xF4, 0xF5):
            return d(("%3d" % SCR_PCT[p["scr"]])[code - 0xF3])
        if code in (0xF6, 0xF7, 0xF8):
            return d(("%3d" % BASE_PCT[p["base"]])[code - 0xF6])
        if code == 0xF9:
            return d(str(p["n"]))
        if code == 0xFA:
            return d(str(p["estage"]))
        if code == 0xFB:
            return d("%X" % (p["edet"] >> 4))
        if code == 0xFC:
            return d("%X" % (p["edet"] & 15))
        if code in (0xFD, 0xFE):
            return d(ivl_text(p["ivl"])[code - 0xFD])
        return 0


def scale(rgb, c):
    out = 0
    for sh in (16, 8, 0):
        x = (rgb >> sh) & 0xFF
        out |= (((x * c + 128) >> 8) & 0xFF) << sh
    return out


def render(font, frame_in, p):
    """frame_in: list of 480 rows of 640 ints (display6 output). p: frame parameters
    (adj, item, vol, scr, base, ivl, mute, ui, boot, fail, n, estage, edet; S8 cld, cbad). Returns the s6_post
    output frame."""
    rom = font.text_rom()
    lines = []                                       # (slot, x0, y0, scale)
    cbad, cld = p.get("cbad", 0), p.get("cld", 0)
    if p["boot"]:
        l3, l4 = (17, 19) if cbad else (16, 18) if cld else (11, 12)
        for s in ((9, 10, 13, 14, 15) if p["fail"] else (9, 10, l3, l4, 15)):
            lines.append((s, SLOTS[s][1], SLOTS[s][2], SLOTS[s][3]))
    yb = box_y(p["ui"] or p["boot"])
    if p["adj"]:
        r2 = 4 + (1 if p["mute"] else 0) if p["item"] == 0 else 5 + p["item"]
        lines.append((p["item"], 20, yb + ROW1_DY, 1))
        lines.append((r2, 20, yb + ROW2_DY, 1))
    out = []
    for y in range(480):
        row = list(frame_in[y]) if not p["boot"] else [BG] * 640
        if p["boot"] and not p["fail"]:
            if PRG_Y0 <= y < PRG_Y0 + PRG_H:
                for i in range(4):
                    for x in range(PRG_X0 + PRG_PITCH * i, PRG_X0 + PRG_PITCH * i + PRG_W):
                        row[x] = TEAL if i < p["n"] else SEG_OFF
        if p["adj"] and yb <= y < yb + 40:
            for x in range(BOX_X0, BOX_X1):
                row[x] = BRASS if (y == yb or y == yb + 39) else BG
            by = yb + ROW2_DY + BAR_DY
            if by <= y < by + BAR_H:
                n = NSEG[p["item"]]
                fill = n - [p["vol"], p["scr"], p["base"], 4 - p["ivl"]][p["item"]]
                for i in range(n):
                    for x in range(BAR_X0 + BAR_PITCH * i, BAR_X0 + BAR_PITCH * i + BAR_W):
                        row[x] = TEAL if i < fill else SEG_OFF
        for s, x0, y0, sc in lines:
            if y0 <= y < y0 + 16 * sc:
                gr = (y - y0) // sc
                cells = 64 if sc == 1 else 8
                for x in range(x0, min(640, x0 + 8 * sc * cells)):
                    cell = (x - x0) // (8 * sc)
                    q = rom[s * 64 + cell]
                    code, alt = q & 0xFF, q >> 8
                    g = font.dyn(code, p) if code >= 0xF0 else code
                    col = ((x - x0) // sc) & 7
                    if (font.rows[g][gr] >> (7 - col)) & 1:
                        row[x] = SLOTS[s][5] if alt else SLOTS[s][4]
        out.append([scale(v, SCR_C[p["scr"]]) for v in row])
    return out
