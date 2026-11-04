"""任务11-S8 b12：L4 模板（s12_copy.py）追加进 B 的模板 ROM，并生成 B 的两张行表（2026-10-31，Claude）。
  python3 -B gen_b12.py        # 期望 RESULT: PASS（本树须是 b11 的 sonar_text7.v；只运行一次）
  - 模板 ROM = b11 的 ROM（逐字节作前缀，起始地址与编号逐项不变）+ 10 个 L4 模板（编号 116..125）。
    r2（10-31 20:4x）：b11 ROM 的最后一个字节（地址 2664 = 0）既是 KF6D 的结束符，也是“空”条目；r1 取前缀时只取到
    [:empty]，丢了这个 0，KF6D 读进了 P11L（V-T12 r1 #430/431/860/861）。r2 前缀取到 [:empty + 1]，并检查每个模板
    起点前一字节是 0（每个模板都以 0 结束）。
  - 字集不变（L4 文案不得引入新字：A e20 的 24 px 字形 ROM 按 249 字生成）。
  - 行表：ui_row_table.v = A e20 的 L4 行表逐字节复制（A、B 同一生成器的同一输出）；ui_row_table_l3.v = b11 的 L3 行表
    改名（内容不变）。两张表的 present / x2 必须逐项相同（sonar_ui7 只按 A_CAP bit5 选 maxc）。
  - 宽度：全部模板对 L3 检查（gen_s4.check_widths）；L4 模式下实际会发的模板（L4_MAP 换掉的旧模板除外，加上 L4 模板）
    对 L4 的 maxc 检查；全部模板 <= 40 格（B 行缓冲）。
  - 用词（清晰度方案 §8.2）：L4 模式下会发的模板里，“约”“估计”只出现在带数值字段的模板中；峰类用“约”，基频用“估计”。
"""
import os
import re
import shutil
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_s7 as G7  # noqa: E402
import gen_s8rv as GR  # noqa: E402
import s12_copy as S  # noqa: E402
import layout_s4 as LY  # noqa: E402

G = G7.G
GEN_BY = "任务11-S8-候选b12/工具/gen_b12.py"
ROOT = os.path.normpath(os.path.join(HERE, ".."))
B_RTL = os.path.join(ROOT, "工程B", "rtl")
E20_TABLE = os.path.normpath(os.path.join(ROOT, "..", "任务11-S8-候选e20", "工程A", "rtl", "osd", "ui_row_table.v"))
VALUE = re.compile(r"\{(PEAK|SPEAK|AFA|AFB|TGT|USER|DIFF|SDIFF)\}")


def parse_table(path):
    s = open(path, encoding="utf-8").read()
    t = {}
    for m in re.finditer(r"5'd(\d+): begin present = 1'b(\d); anchor = 10'd(\d+); y = 9'd(\d+); align = 2'd(\d); "
                         r"maxc = 6'd(\d+); x2 = 1'b(\d); end", s):
        k = int(m.group(1))
        t[(k >> 3, k & 7)] = (int(m.group(2)), int(m.group(6)), int(m.group(7)))
    return t


def charset_idx():
    gidx = {}
    for ln in open(os.path.join(ROOT, "生成", "字集.txt"), encoding="utf-8"):
        if ln.startswith("#") or not ln.strip():
            continue
        p = ln.split()
        lib, code = p[0].split(":")
        gidx[p[1]] = int(lib) * 128 + (int(code, 16) & 0x7F)
    return gidx


def old_tables():
    v = open(os.path.join(B_RTL, "sonar_text7.v"), encoding="utf-8").read()
    st = {m.group(4): int(m.group(2)) for m in re.finditer(r"8'd(\d+): addr = 12'd(\d+);   // (sub )?(\S+)", v)}
    empty = int(re.search(r"default: addr = 12'd(\d+);   // empty", v).group(1))
    ids = open(os.path.join(B_RTL, "text7_ids.vh"), encoding="utf-8").read()
    idl = dict(re.findall(r"localparam \[\d+:0\] (\w+)\s+= \d+'d(\d+);", ids))
    return st, empty, idl


def main():
    GR.use(S)
    G.GEN_BY = GEN_BY
    G7.G.GEN_BY = GEN_BY
    G.SUB_BASE = S.SUB_BASE
    G.ID_W = S.ID_W
    gidx = charset_idx()
    if len(gidx) != 249:
        G.fail("字集 %d 字（应 249）" % len(gidx))
    for tid, text, *_ in S.TEMPLATES:
        for ch in G.strip_fields(text):
            if G.is_cjk(ch) and ch not in gidx:
                G.fail("%s 用了字集外的字 %s" % (tid, ch))
    # ---- widths
    rows = G.row_table()
    G.check_widths(rows)
    l4 = parse_table(E20_TABLE)
    l3 = parse_table(os.path.join(B_RTL, "ui_row_table.v"))
    if len(l4) != len(l3) or set(l4) != set(l3):
        G.fail("行表条目数 L3 %d / L4 %d" % (len(l3), len(l4)))
    for k in l3:
        if l3[k][0] != l4.get(k, (None,))[0] or l3[k][2] != l4.get(k, (None, None, None))[2]:
            G.fail("L3 / L4 行表 present / x2 不同：图 %d 行 %d" % k)
    pic = {p: i for i, p in enumerate(LY.ORDER)}
    pic["媒体展示"] = 1
    replaced = {k for k in S.L4_MAP}
    l4w = []
    for tid, text, where, *_ in S.TEMPLATES:
        w = G.worst_width(text)
        if w > 40:
            G.fail("%s 最坏 %d 格 > 40（B 行缓冲）" % (tid, w))
        if tid in replaced:
            continue
        for pg, r in where:
            if pg not in pic:
                G.fail("%s 的页 %s 不在行表中" % (tid, pg))
                continue
            mx = l4[(pic[pg], r)][1]
            if w > mx:
                G.fail("L4：%s 在 %s 行 %d 最坏 %d 格 > %d" % (tid, pg, r, w, mx))
            if tid in S.L4_TEMPLATES:
                l4w.append((tid, pg, r, w, mx))
        # §8.2 wording in L4 mode
        if ("约" in text or "估计" in text) and not VALUE.search(text):
            G.fail("§8.2：%s 无数值字段却写“约 / 估计”：%s" % (tid, text))
        if "约" in text and "估计" in text:
            G.fail("§8.2：%s 同时写“约”和“估计”：%s" % (tid, text))
        if "{PEAK}" in text and "估计" in text and not text.startswith("基频估计"):
            G.fail("§8.2：%s 峰类在 L4 应写“约”：%s" % (tid, text))
    # ---- ROM: b11 ROM as prefix, L4 templates appended
    st_old, empty, id_old = old_tables()
    old_rom = GR.deployed_rom()[:empty + 1]          # r2: keep the 0 at `empty` (KF6D's terminator, the empty entry)
    if old_rom[-1] != 0:
        G.fail("b11 ROM 的空条目 %d 不是 0" % empty)
    start = dict(st_old)
    rom = list(old_rom)
    for tid, text, *_ in S.TEMPLATES:
        if tid in S.L4_TEMPLATES:
            start[tid] = len(rom)
            rom += G.encode(text, gidx)
    names = [t[0] for t in S.TEMPLATES] + [n for n, _ in S.SUBS]
    miss = [n for n in names if n not in start]
    if miss:
        G.fail("起始地址缺 %s" % miss[:5])
    if [t[0] for t in S.TEMPLATES][-len(S.L4_TEMPLATES):] != S.L4_TEMPLATES:
        G.fail("L4 模板不在模板表末尾（旧模板编号会变）")
    if len(rom) > GR.ROM_MAX:
        G.fail("模板 ROM %d > %d" % (len(rom), GR.ROM_MAX))
    if G.FAIL:
        print("\n".join(G.FAIL))
        print("RESULT: FAIL")
        return 1
    depth = G7.write_b(rom, start)
    p = os.path.join(B_RTL, "sonar_text7.v")
    v = open(p, encoding="utf-8").read()
    v = v.replace("Copy source: 工具/s7_copy.py;",
                  "Copy source: 工具/s12_copy.py (S7 + S8-M + 结案回顾 + 按键弹奏页 + 示范 / 跟谱 + b12 L4; sub-templates from 128);")
    for a, b in (("module sonar_text7_rom (\n    input  wire        clk,\n    input  wire [10:0] addr,",
                  "module sonar_text7_rom (\n    input  wire        clk,\n    input  wire [11:0] addr,"),
                 ("    input  wire [7:0]  tid,\n    output reg  [10:0] addr", "    input  wire [7:0]  tid,\n    output reg  [11:0] addr")):
        if v.count(a) == 1:
            v = v.replace(a, b)
        elif v.count(b) != 1:
            G.fail("sonar_text7.v 端口替换失败")
    v = re.sub(r"addr = 11'd(\d+);", r"addr = 12'd\1;", v)
    open(p, "w", encoding="utf-8", newline="\n").write(v)
    new_rom = GR.deployed_rom()
    st_new, empty_new, id_new = old_tables()
    ends = sorted(set(start.values()) | {len(rom)})
    bad_end = [a for a in ends if a > 0 and rom[a - 1] != 0]
    if bad_end:
        G.fail("r2：模板起点 %s 前一字节不是 0（上一模板没有结束符）" % bad_end[:5])
    if new_rom[:empty + 1] != old_rom:
        G.fail("旧 ROM 部分变了")
    bad = [n for n, a in st_old.items() if st_new.get(n) != a]
    if bad:
        G.fail("旧条目起始地址变了：%s" % bad[:5])
    bad = [n for n, i in id_old.items() if id_new.get(n) != i]
    if bad:
        G.fail("旧编号变了：%s" % bad[:5])
    for n in S.L4_TEMPLATES:
        if "T_" + n.upper() not in id_new and "T_" + n not in id_new:
            G.fail("text7_ids.vh 没有 T_%s" % n)
    # ---- row tables: L4 copied from A e20 (identical bytes), L3 renamed
    l3src = open(os.path.join(B_RTL, "ui_row_table.v"), encoding="utf-8").read()
    if "module ui_row_table_l3" not in l3src:
        if l3src.count("module ui_row_table (") != 1:
            G.fail("b11 ui_row_table.v 模块名")
        l3v = l3src.replace("module ui_row_table (", "module ui_row_table_l3 (")
        l3v = l3v.replace("- do not edit.\n", "- do not edit.\n// b12 (工具/gen_b12.py): the b11 L3 table renamed ui_row_table_l3 (content unchanged); "
                          "sonar_ui7 takes its maxc when A_CAP bit5 = 0.\n", 1)
        open(os.path.join(B_RTL, "ui_row_table_l3.v"), "w", encoding="utf-8", newline="\n").write(l3v)
    shutil.copyfile(E20_TABLE, os.path.join(B_RTL, "ui_row_table.v"))
    if open(E20_TABLE, "rb").read() != open(os.path.join(B_RTL, "ui_row_table.v"), "rb").read():
        G.fail("L4 行表复制后不同")
    for tid, pg, r, w, mx in l4w:
        print("%-6s %s 行 %d：最坏 %d / %d 格（L4）" % (tid, pg, r, w, mx))
    print("templates %d (L4 %s = ids %s); ROM %d bytes (b11 %d), depth %d"
          % (len(S.TEMPLATES), ",".join(S.L4_TEMPLATES),
             ",".join(id_new.get("T_" + n.upper(), id_new.get("T_" + n, "?")) for n in S.L4_TEMPLATES), len(rom), empty, depth))
    if G.FAIL:
        print("\n".join(G.FAIL))
        print("RESULT: FAIL")
        return 1
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
