"""任务08-S4：生成 A/B 两个工程的字库、文案 ROM、A 本地字形表、动态频率标尺与 L3 行表（由 gen_s3.py 改写）。

  python -B gen_s4.py          # 期望 RESULT: PASS

输入：s4_copy.py（文案唯一来源）、layout_s4.py（布局 L3）、../字体/unifont-18.0.01.hex.gz、
      ../../任务08-S3/生成/字集.txt（S3 的 125 字与编码：第 0 库前 125 字必须逐个相同，复核 R1）、
      ../../任务08-S2/工程B/rtl/sonar_text5.v（只取出题表模块 sonar_game5_tab，逐字复制）。
检查（任一失败即退出码 1）：L3 布局检查且非首页各页与 L2 相同；S3 字集前缀不变；字集 <= 256；Unifont 字形宽度；
  最坏字段行宽；模板 ROM 编码（中文首格后必为 0x01 / 0x02 且与字所在的库一致、无孤立续格、无未定义字段码、
  <= 2048 字节）；A 本地媒体行 14 格且第 MA_DIGIT 格为 ASCII 数字；动态标尺数字不重叠、不出屏。
编码（复核 R1）：字号 g = 0..255，库 = g >> 7，首格 = 0x80 | (g & 0x7F)，续格 = 0x01 + 库。
输出：
  ../工程A/rtl/osd/osd_font_rom.v（Unifont ASCII，与 S3 相同）、sonar_cjk16_rom.v（8192 x 8）、a_status_codes.vh、
    freq_scale.vh、ui_row_table.v
  ../工程B/rtl/sonar_text7.v（模板 ROM + 起始地址 + 出题表）、text7_ids.vh、ui_row_table.v（与 A 逐字相同）
  ../生成/cjk16.hex、ascii8x16.hex、字集.txt、编码表.md、文案表.md、字集统计.md、行表变更L2-L3.md、字形总览.png
"""
import gzip
import io
import os
import re
import sys

from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
WORK = os.path.normpath(os.path.join(ROOT, ".."))
A_OSD = os.path.join(ROOT, "工程A", "rtl", "osd")
B_RTL = os.path.join(ROOT, "工程B", "rtl")
S2_TEXT = os.path.join(WORK, "任务08-S2", "工程B", "rtl", "sonar_text5.v")
S3_CHARS = os.path.join(WORK, "任务08-S3", "生成", "字集.txt")
GEN_BY = "任务08-S4/工具/gen_s4.py"
sys.path.insert(0, HERE)
import s4_copy as S  # noqa: E402
import layout_s4 as L  # noqa: E402

FONT = os.path.join(ROOT, "字体", "unifont-18.0.01.hex.gz")
OUT = os.path.join(ROOT, "生成")
ORDER = L.ORDER
FAIL = []


def fail(msg):
    print("FAIL:", msg)
    FAIL.append(msg)


def load_unifont():
    g = {}
    with gzip.open(FONT, "rt", encoding="ascii") as f:
        for line in f:
            cp, bits = line.strip().split(":")
            g[int(cp, 16)] = bits
    return g


def glyph_rows(bits):
    w = 8 if len(bits) == 32 else 16
    step = w // 4
    return w, [int(bits[i:i + step], 16) for i in range(0, len(bits), step)]


def is_cjk(ch):
    return ord(ch) >= 0x80


def cells(t):
    return sum(2 if is_cjk(c) else 1 for c in t)


def strip_fields(t):
    return re.sub(r"\{[A-Z0-9]+\}", "", t)


# ---------------------------------------------------------------- 1. 行表
def row_table():
    for b in L.check():
        fail("布局 L3：%s" % b)
    rt = L.row_table_v(GEN_BY)
    for d in (A_OSD, B_RTL):
        with open(os.path.join(d, "ui_row_table.v"), "w", encoding="utf-8", newline="\n") as f:
            f.write(rt)
    with open(os.path.join(OUT, "行表变更L2-L3.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(L.changes_doc())
    rows = {(p, r): v for p in ORDER for r, v in L.L3[p].items()}
    for r, v in L.MEDIA_ROWS.items():
        rows[(S.MEDIA, r)] = v
    print("layout L3: %d rows (+%d media rows), changes vs L2 %d, checks %s" % (
        sum(len(v) for v in L.L3.values()), len(L.MEDIA_ROWS), len(L.L3_CHANGES), "PASS" if not L.check() else "FAIL"))
    return rows


# ---------------------------------------------------------------- 2. 字集
def s3_prefix():
    out = []
    for line in open(S3_CHARS, encoding="utf-8"):
        m = re.match(r"^([0-9A-F]{2}) (\S) U\+([0-9A-F]{4})", line)
        if m:
            out.append((int(m.group(1), 16), m.group(2)))
    return out


def all_texts():
    """(来源, 文本)：A 状态最前，A 本地媒体行其次（复核 R1：A 的新字先排），再子模板、行模板"""
    out = [("A:" + k, v) for k, v in S.ASTAT.items()]
    out += [("AM:" + k, v) for k, v in S.AMEDIA.items()]
    out += [("SUB:" + n, t) for n, t in S.SUBS]
    out += [("T:" + t[0], t[1]) for t in S.TEMPLATES]
    return out


def charset(font):
    pre = s3_prefix()
    chars = [c for _, c in pre]
    for i, (code, c) in enumerate(pre):
        if code != 0x80 + i:
            fail("S3 字集.txt 编码不连续：%02X %s" % (code, c))
    if len(chars) != 125:
        fail("S3 字集应为 125 字，读到 %d" % len(chars))
    uses = {}
    for src, t in all_texts():
        for ch in strip_fields(t):
            if is_cjk(ch):
                if ch not in chars:
                    chars.append(ch)
                uses.setdefault(ch, []).append(src)
            elif not (0x20 <= ord(ch) <= 0x7E):
                fail("非法字符 %r in %s" % (ch, src))
    for ch in chars:
        b = font.get(ord(ch))
        if b is None or len(b) != 64:
            fail("Unifont 中 %s U+%04X 不是 16x16" % (ch, ord(ch)))
        if 0xFF00 <= ord(ch) <= 0xFFEF or 0x3000 <= ord(ch) <= 0x303F:
            fail("全角标点 %s 应改用 ASCII" % ch)
    for c in range(0x20, 0x7F):
        if len(font.get(c, "")) != 32:
            fail("Unifont ASCII %02X 不是 8x16" % c)
    if len(chars) > 256:
        fail("字集 %d > 256" % len(chars))
    return chars, uses


def lib_code(g):
    return g >> 7, 0x80 | (g & 0x7F)


# ---------------------------------------------------------------- 3. 宽度
FW = {n: (w, kind, ex) for n, w, kind, ex in S.FIELDS}
SUBD = dict(S.SUBS)


def worst_width(text):
    w = 0
    for tok in re.split(r"(\{[A-Z0-9]+\})", text):
        if tok.startswith("{"):
            n = tok[1:-1]
            fw, kind, _ = FW[n]
            if kind == "opt":
                w += cells(SUBD[S.CALLS[n][0]])
            elif fw is None:
                w += max(cells(SUBD[s]) for s in S.CALLS[n])
            else:
                w += fw
        else:
            w += cells(tok)
    return w


def check_widths(rows):
    res = []
    for tid, text, where, kind, ascii_, note in S.TEMPLATES:
        w = worst_width(text)
        for p, r in where:
            if (p, r) not in rows:
                fail("%s 用在 %s 行 %d，但行表没有这一行" % (tid, p, r))
                continue
            mx = rows[(p, r)][3]
            if w > mx:
                fail("%s 在 %s 行 %d：最坏 %d 格 > %d" % (tid, p, r, w, mx))
            res.append((tid, p, r, w, mx, w <= mx))
    return res


# ---------------------------------------------------------------- 4. 模板 ROM（B）
def encode(text, gidx):
    out = []
    for tok in re.split(r"(\{[A-Z0-9]+\})", text):
        if tok.startswith("{"):
            out.append(S.FCODE[tok[1:-1]])
        else:
            for c in tok:
                if is_cjk(c):
                    lib, code = lib_code(gidx[c])
                    out += [code, 0x01 + lib]
                else:
                    out.append(ord(c))
    return out + [0]


def check_rom(rom, gidx):
    inv = {lib_code(g): c for c, g in gidx.items()}
    fmax = max(S.FCODE.values())
    i = 0
    while i < len(rom):
        b = rom[i]
        if b >= 0x80:
            if i + 1 >= len(rom) or rom[i + 1] not in (0x01, 0x02):
                fail("ROM %d：中文首格后不是 0x01 / 0x02" % i)
            elif (rom[i + 1] - 1, b) not in inv:
                fail("ROM %d：库 %d 首格 %02X 没有字" % (i, rom[i + 1] - 1, b))
            i += 2
            continue
        if b in (0x01, 0x02):
            fail("ROM %d：孤立的续格 %02X" % (i, b))
        if 0x03 <= b <= 0x1F and b > fmax:
            fail("ROM %d：未定义字段码 %02X" % (i, b))
        i += 1
    if len(rom) > 2048:
        fail("模板 ROM %d > 2048 字节" % len(rom))


def build_rom(gidx):
    rom, start = [], {}
    for name, text in S.SUBS:
        start[name] = len(rom)
        rom += encode(text, gidx)
    for tid, text, *_ in S.TEMPLATES:
        start[tid] = len(rom)
        rom += encode(text, gidx)
    check_rom(rom, gidx)
    return rom, start


def ident(s):
    return "T_" + re.sub(r"[^0-9A-Za-z]", "_", s).upper()


SUB_BASE = 100                   # 任务11-S8 按键弹奏页：gen_s8kp.py 设 104（模板 103 个）；其余生成器不变
ID_W = 7                         # 任务11-S8 b9：gen_s9kd.py 设 8（子模板从 128 起，sonar_text7_start 输入 8 位）；模板编号仍 7 位


def write_b(rom, start):
    depth = 1 << max(10, (len(rom) - 1).bit_length())
    aw = depth.bit_length() - 1
    v = ["`timescale 1ns/1ps", "",
         "// Generated by %s - do not edit." % GEN_BY,
         "// S4: Chinese template ROM (template engine of sonar_ui7.v). Bytes: 00 end / return,",
         "// 01 / 02 CJK second cell (library 0 / 1), 03-1F field codes, 20-7E ASCII, 80-FF CJK first cell",
         "// (code table 生成/编码表.md). Copy source: 工具/s4_copy.py; sonar_game5_tab copied verbatim from S2.",
         "// ROM: %d bytes used of %d." % (len(rom), depth), "",
         "module sonar_text7_rom (",
         "    input  wire        clk,",
         "    input  wire [10:0] addr,",
         "    output reg  [7:0]  data",
         ");",
         "    reg [7:0] mem [0:%d];" % (depth - 1),
         "    integer i;",
         "    initial begin",
         "        for (i = 0; i < %d; i = i + 1) mem[i] = 8'h00;" % depth]
    v += ["        mem[%d] = 8'h%02X;" % (i, b) for i, b in enumerate(rom)]
    v += ["    end",
          "    always @(posedge clk) data <= mem[addr[%d:0]];" % (aw - 1),
          "endmodule", "",
          "module sonar_text7_start (",
          "    input  wire [%d:0]  tid," % (ID_W - 1),
          "    output reg  [10:0] addr",
          ");",
          "    always @* case (tid)"]
    for i, t in enumerate(S.TEMPLATES):
        v.append("        %d'd%d: addr = 11'd%d;   // %s" % (ID_W, i + 1, start[t[0]], t[0]))
    for i, (name, _) in enumerate(S.SUBS):
        v.append("        %d'd%d: addr = 11'd%d;   // sub %s" % (ID_W, SUB_BASE + i, start[name], name))
    v += ["        default: addr = 11'd%d;   // empty" % (len(rom) - 1), "    endcase", "endmodule", ""]
    if len(S.TEMPLATES) >= min(SUB_BASE, 128) or SUB_BASE + len(S.SUBS) - 1 > (1 << ID_W) - 1:
        fail("模板数 %d 与子模板编号 %d.. 冲突" % (len(S.TEMPLATES), SUB_BASE))
    t5 = open(S2_TEXT, encoding="utf-8").read()
    a = t5.find("module sonar_game5_tab (")
    a = t5.rfind("\n\n", 0, a) + 2
    b = t5.find("endmodule", a) + len("endmodule\n")
    if a < 2 or b < a:
        fail("S2 sonar_text5.v 中找不到 sonar_game5_tab")
    v.append(t5[a:b])
    open(os.path.join(B_RTL, "sonar_text7.v"), "w", encoding="utf-8", newline="\n").write("\n".join(v))
    h = ["// Generated by %s - template ids (0 = empty row), sub-templates, field codes." % GEN_BY,
         "// The game must use the names, not numbers (S4: ids renumbered, field codes from 0x03)."]
    for i, t in enumerate(S.TEMPLATES):
        h.append("localparam [6:0] %-8s = 7'd%d;" % (ident(t[0]), i + 1))
    for i, (name, _) in enumerate(S.SUBS):
        h.append("localparam [%d:0] %-8s = %d'd%d;" % (ID_W - 1, "S_" + name, ID_W, SUB_BASE + i))
    for n, c in S.FCODE.items():
        h.append("localparam [7:0] %-8s = 8'h%02X;" % ("F_" + n, c))
    open(os.path.join(B_RTL, "text7_ids.vh"), "w", encoding="utf-8", newline="\n").write("\n".join(h) + "\n")
    return depth


# ---------------------------------------------------------------- A 字形 ROM / 本地字形表 / 标尺
def cjk_rom(chars, font):
    rom = [0] * 8192                     # addr = {lib, code[6:0], row[3:0], half}
    for g, ch in enumerate(chars):
        _, rows = glyph_rows(font[ord(ch)])
        for r, v in enumerate(rows):
            rom[(g << 5) | (r << 1)] = v >> 8
            rom[(g << 5) | (r << 1) | 1] = v & 0xFF
    return rom


def ascii_rom(font):
    rom = [0] * 2048
    for c in range(0x20, 0x7F):
        _, rows = glyph_rows(font[c])
        for r, v in enumerate(rows):
            rom[((c - 0x20) << 4) | r] = v
    return rom


def write_rom_v(path, name, rom, aw, comment, nbram):
    v = ["`timescale 1ns/1ps", "", "// Generated by %s - do not edit." % GEN_BY,
         "// Glyph data: subset of GNU Unifont 18.0.01 (font/plane00/wqy.hex, unifont-base.hex, spaces.hex),",
         "// converted to ROM contents; provided under the SIL Open Font License 1.1 (Unifont is dual",
         "// licensed OFL-1.1 / GPL-2.0+ with the font embedding exception). Licence texts and sources:",
         "// 任务08-S4/字体/ (copied from 任务08-S3/字体/).", comment,
         "// Initialised array + registered read with enable (no reset, own always block) -> %d x BRAM9K." % nbram,
         "module %s (" % name, "    input  wire        clk,", "    input  wire        en,",
         "    input  wire [%d:0] addr," % (aw - 1), "    output reg  [7:0]  data", ");",
         "    reg [7:0] mem [0:%d];" % (len(rom) - 1), "    integer i;", "    initial begin",
         "        for (i = 0; i < %d; i = i + 1) mem[i] = 8'h00;" % len(rom)]
    v += ["        mem[%d] = 8'h%02X;" % (i, b) for i, b in enumerate(rom) if b]
    v += ["    end", "    always @(posedge clk)", "        if (en) data <= mem[addr];", "endmodule", ""]
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(v))


def write_hex(path, rom):
    head = ("// Glyph data: subset of GNU Unifont 18.0.01, SIL Open Font License 1.1 (see ../字体/).\n"
            "// Generated by %s; one byte per line ($readmemh).\n" % GEN_BY)
    open(path, "w", encoding="utf-8", newline="\n").write(head + "".join("%02x\n" % b for b in rom))


def a_entries(t, gidx):
    ent = []
    for c in t:
        if is_cjk(c):
            lib, code = lib_code(gidx[c])
            ent += ["{1'b1, 1'b%d, 8'h%02X, 1'b0}" % (lib, code), "{1'b1, 1'b%d, 8'h%02X, 1'b1}" % (lib, code)]
        else:
            ent.append("{1'b0, 1'b0, 8'h%02X, 1'b0}" % ord(c))
    return ent


def write_a_codes(gidx):
    h = ["// Generated by %s: A local texts, one entry per 8 px cell:" % GEN_BY,
         "// {cjk (1), lib (1), code (8), half (1)}; ASCII cells have cjk = 0, lib = 0 and code = ASCII.",
         "// A status (S3 texts, library 0, codes as S3) and the A media line (S4; may use library 1)."]
    for k, t in list(S.ASTAT.items()) + list(S.AMEDIA.items()):
        ent = a_entries(t, gidx)
        h.append("// %s = %s (%d cells, %d px)" % (k, t, len(ent), 8 * len(ent)))
        h.append("localparam integer AS_%s_N = %d;" % (k, len(ent)))
        h.append("localparam [11*%d-1:0] AS_%s = {%s};" % (len(ent), k, ", ".join(ent)))
    for k, t in S.AMEDIA.items():
        if cells(t) != L.A_MEDIA_LINE["cells"]:
            fail("A 本地媒体行 %s 不是 %d 格" % (k, L.A_MEDIA_LINE["cells"]))
        cell, at = 0, None
        for c in t:
            if cell == S.MA_DIGIT:
                at = c
            cell += 2 if is_cjk(c) else 1
        if at != "1":
            fail("A 本地媒体行 %s 第 %d 格不是数字 1" % (k, S.MA_DIGIT))
    h.append("localparam integer AS_MA_DIGIT = %d;   // cell of the picture digit ('1' + picture index)" % S.MA_DIGIT)
    open(os.path.join(A_OSD, "a_status_codes.vh"), "w", encoding="utf-8", newline="\n").write("\n".join(h) + "\n")


def write_scale():
    h = ["// Generated by %s from layout_s4.py: dynamic frequency scale (复核 R6)." % GEN_BY,
         "// fs_char(wide, cl) = ASCII of 8 px cell `cl` (x >> 3) in the label band y 368-383, 8'h20 = none;",
         "// fs_tick(wide, x) = 1 on the tick columns (y 366-367). Constant tables only (no address arithmetic).",
         "function [7:0] fs_char;", "    input       wide;", "    input [6:0] cl;", "    begin",
         "        fs_char = 8'h20;", "        case ({wide, cl})"]
    ticks = {}
    for wide in (0, 1):
        cl, tx = L.scale_cells(wide)
        ticks[wide] = tx
        for c in sorted(cl):
            h.append("            {1'b%d, 7'd%d}: fs_char = 8'h%02X;   // '%s'" % (wide, c, ord(cl[c]), cl[c]))
    h += ["            default: ;", "        endcase", "    end", "endfunction",
          "function fs_tick;", "    input       wide;", "    input [9:0] x;", "    begin",
          "        fs_tick = %s;" % " ||\n                  ".join(
              "(!wide && (x == 10'd%d || x == 10'd%d))" % (t, t + 1) if w == 0 else
              "(wide && (x == 10'd%d || x == 10'd%d))" % (t, t + 1)
              for w in (0, 1) for t in ticks[w]),
          "    end", "endfunction"]
    open(os.path.join(A_OSD, "freq_scale.vh"), "w", encoding="utf-8", newline="\n").write("\n".join(h) + "\n")
    return ticks


# ---------------------------------------------------------------- 报表
def overview_png(chars, font):
    cols, z = 16, 3
    cw, ch_ = 16 * z + 8, 16 * z + 22
    img = Image.new("RGB", (cols * cw + 8, 16 * ch_ + 8), (11, 15, 26))
    d = ImageDraw.Draw(img)
    for i in range(256):
        x, y = 4 + (i % cols) * cw, 4 + (i // cols) * ch_
        lib, code = lib_code(i)
        d.text((x, y), "%d:%02X" % (lib, code), fill=(140, 150, 170) if i >= 125 else (90, 100, 120))
        if i >= len(chars):
            d.rectangle((x, y + 12, x + 16 * z - 1, y + 12 + 16 * z - 1), outline=(60, 60, 60))
            continue
        _, rows = glyph_rows(font[ord(chars[i])])
        for r, v in enumerate(rows):
            for c in range(16):
                if v & (0x8000 >> c):
                    d.rectangle((x + c * z, y + 12 + r * z, x + c * z + z - 1, y + 12 + r * z + z - 1),
                                fill=(255, 255, 255) if i >= 125 else (200, 200, 200))
    img.save(os.path.join(OUT, "字形总览.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    font = load_unifont()
    rows = row_table()
    chars, uses = charset(font)
    gidx = {c: i for i, c in enumerate(chars)}
    widths = check_widths(rows)
    rom, start = build_rom(gidx)
    depth = write_b(rom, start)
    crom = cjk_rom(chars, font)
    arom = ascii_rom(font)
    write_hex(os.path.join(OUT, "cjk16.hex"), crom)
    write_hex(os.path.join(OUT, "ascii8x16.hex"), arom)
    write_rom_v(os.path.join(A_OSD, "sonar_cjk16_rom.v"), "sonar_cjk16_rom", crom, 13,
                "// 16x16 CJK glyphs of two libraries (%d glyphs: library 0 = S3's 125 + %d, library 1 = %d); "
                "addr = {lib, code[6:0], row[3:0], half};\n// half 0 = left 8 px; bit 7 = leftmost pixel. 8192 x 8."
                % (len(chars), min(128, len(chars)) - 125, max(0, len(chars) - 128)), 8)
    s3_ascii = open(os.path.join(WORK, "任务08-S3", "工程A", "rtl", "osd", "osd_font_rom.v"), encoding="utf-8").read()
    write_rom_v(os.path.join(A_OSD, "osd_font_rom.v"), "osd_font_rom", arom, 11,
                "// 8x16 ASCII 0x20..0x7E (0x7F blank); addr = {char - 0x20 (7 bits), row (4 bits)}; bit 7 = left.\n"
                "// Same contents as the S3 osd_font_rom (checked by gen_s4.py).", 2)
    mem3 = re.findall(r"mem\[(\d+)\] = 8'h([0-9A-Fa-f]{2});", s3_ascii)
    if {int(a): int(b, 16) for a, b in mem3} != {i: b for i, b in enumerate(arom) if b}:
        fail("ASCII ROM 内容与 S3 不同")
    write_a_codes(gidx)
    ticks = write_scale()
    overview_png(chars, font)

    nlib0 = min(128, len(chars))
    with open(os.path.join(OUT, "字集.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("# S4 动态 OSD 字集：%d 字（第 0 库 %d：S3 的 125 字编码不变 + %d；第 1 库 %d）；"
                "字号 g -> 库 g>>7，首格 0x80|(g&0x7F)，续格 0x01+库；字形 GNU Unifont 18.0.01 16x16\n"
                % (len(chars), nlib0, nlib0 - 125, len(chars) - nlib0))
        for g, c in enumerate(chars):
            lib, code = lib_code(g)
            f.write("%d:%02X %s U+%04X\n" % (lib, code, c, ord(c)))
    with open(os.path.join(OUT, "编码表.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write("# S4 编码表（gen_s4.py 生成）\n\n")
        f.write("- 字符格（载荷 05 与模板 ROM）：0x20–0x7E ASCII；0x80–0xFF 中文首格，其后一格 0x01（第 0 库）或 0x02（第 1 库）；"
                "其他值为空白。A 接收端按复核 R1 的表规范化后写入 1024×9 的 UI RAM。\n")
        f.write("- 第 0 库前 125 字与 S3 逐个相同（编码 0x80–0xFC）。新字先排 A 本地媒体行，再排 B 文案。\n")
        f.write("- 字形 ROM 地址 = {库, 编码[6:0], 行[3:0], 半格}（8192 × 8）。\n\n")
        f.write("| 库 | 编码 | 字 | Unicode | 出现 | 用于 |\n| --- | --- | --- | --- | --- | --- |\n")
        for g, c in enumerate(chars):
            lib, code = lib_code(g)
            u = uses.get(c, [])
            srcs = sorted(set(s.split(":", 1)[1] for s in u))
            f.write("| %d | %02X | %s | U+%04X | %d | %s |\n" % (lib, code, c, ord(c), len(u),
                                                            " ".join(srcs) if g >= 125 else "（S3）" + " ".join(srcs)))
    with io.StringIO() as f:
        f.write("“最坏格数”按字段最宽计（%s）；“上限”是行表中该行的最大格数。\n\n"
                % "，".join("%s %s" % (n, ex) for n, w, k, ex in S.FIELDS if ex))
        f.write("| 编号 | 类别 | 中文文案（{}=运行时字段） | 位置 | 最坏格数/上限 | 说明 |\n"
                "| --- | --- | --- | --- | --- | --- |\n")
        for tid, text, where, kind, ascii_, note in S.TEMPLATES:
            w = worst_width(text)
            pos = "；".join("%s 行%d" % (p, r) for p, r in where)
            lim = "/".join(str(rows[(p, r)][3]) for p, r in where if (p, r) in rows)
            tag = "（S4 新）" if tid in S.NEW_IN_S4 else "（S4 改）" if tid in S.REWRITTEN_IN_S4 else ""
            f.write("| %s%s | %s | %s | %s | %d/%s | %s |\n" % (tid, tag, kind, text.replace("|", "\\|"), pos, w, lim, note))
        f.write("\n**子模板：** " + "；".join("%s = %s" % (n, t.strip()) for n, t in S.SUBS) + "\n\n")
        f.write("**A 自报状态：** " + "；".join("%s = %s" % (k, t) for k, t in S.ASTAT.items()) + "\n\n")
        f.write("**A 本地媒体行：** " + "；".join("%s = %s（第 %d 格为图号）" % (k, t, S.MA_DIGIT) for k, t in S.AMEDIA.items())
                + "\n")
        table = f.getvalue()
    open(os.path.join(OUT, "文案表.md"), "w", encoding="utf-8", newline="\n").write(
        "# S4 文案表（gen_s4.py 由 s4_copy.py 生成）\n\n" + table)
    with open(os.path.join(OUT, "字集统计.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write("# 字集与容量（gen_s4.py 生成）\n\n| 项 | 值 |\n| --- | --- |\n")
        f.write("| 行模板 | %d 个（S3 55 个；改写 %s；新增 %s） |\n" % (len(S.TEMPLATES), "、".join(S.REWRITTEN_IN_S4),
                                                         "、".join(S.NEW_IN_S4)))
        f.write("| 中文字集 | **%d 字**：第 0 库 %d（S3 125 + %d），第 1 库 %d；剩 %d 个字位 |\n" % (
            len(chars), nlib0, nlib0 - 125, len(chars) - nlib0, 256 - len(chars)))
        f.write("| 新字 | %s |\n" % "".join(chars[125:]))
        f.write("| 中文字形 ROM | 256 × 32 B = 8192 × 8（8 个 BRAM9K，以网表为准）；已用 %d × 32 = %d B |\n"
                % (len(chars), 32 * len(chars)))
        f.write("| ASCII 字形 ROM | 2048 × 8，与 S3 相同 |\n")
        f.write("| B 模板 ROM | %d 字节，深度 %d |\n" % (len(rom), depth))
        f.write("| 动态标尺 | 窄档刻度线 x %s；宽档 x %s |\n" % (ticks[0], ticks[1]))
        f.write("\n**最长的模板（最坏格数）：**\n\n")
        for tid, p, r, w, mx, ok in sorted(widths, key=lambda x: x[4] - x[3])[:10]:
            f.write("- %s（%s 行 %d）：%d / %d 格\n" % (tid, p, r, w, mx))
    print("glyphs %d / 256 (lib0 %d, lib1 %d, new %s); templates %d; template ROM %d bytes (depth %d)"
          % (len(chars), nlib0, len(chars) - nlib0, "".join(chars[125:]), len(S.TEMPLATES), len(rom), depth))
    print("RESULT:", "PASS" if not FAIL else "FAIL (%d)" % len(FAIL))
    sys.exit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
