#!/usr/bin/env python3
"""R4 曲谱 → 12 键映射（2026-11-01，Claude；契约 §3.1）。只做“已存谱源 → 键位”的映射与逐小节异文统计，
不做双源核谱，也不生成最终曲表（s13_tunes.py 等核谱完成后再生成）。

  python3 -B tune_map_r4.py   -> ../曲谱/键位映射-R4.md（覆盖写）

谱源：任务11-S8-候选b12/实物稿-按键/谱源/（2026-10-30 下载，未改动）
  茉莉花：zhwiki 谱例（LilyPond \\relative c'，C 大调 2/2，14 小节）
  友谊地久天长：The Session #12441 的 7 个用户设定（abc，L = 1/8）。按“小节 1 的首音 = 主音 1”换成简谱度数，
                与调号无关；每小节取各设定中出现最多的写法（并列时取在前的设定），异文全部列出。
键位 S1..S12 = 5̣ 6̣ 1 2 3 5 6 1̇ 2̇ 3̇ 5̇ 6̇（相对主音的半音 -5 -3 0 2 4 7 9 12 14 16 19 21）。
时值单位：半拍（茉莉花 = 八分音符；友谊地久天长 = abc 的 1/8）。
"""
import collections
import os
import re
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.normpath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(WORK, "任务11-S8-候选b12", "实物稿-按键", "谱源")
OUT = os.path.join(HERE, "..", "曲谱", "键位映射-R4.md")
KEY_ST = [-5, -3, 0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
KEY_NAME = ["5̣", "6̣", "1", "2", "3", "5", "6", "1̇", "2̇", "3̇", "5̇", "6̇"]
DEG = {0: "1", 1: "♯1", 2: "2", 3: "♭3", 4: "3", 5: "4", 6: "♯4", 7: "5", 8: "♭6", 9: "6", 10: "♭7", 11: "7"}
STEP = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def jp(st):
    """semitones from the tonic -> jianpu text (dots for octaves)"""
    o, r = divmod(st, 12)
    d = DEG.get(r, "?%d" % r)
    return d + ("̇" * o if o > 0 else "̣" * (-o))


# ---------------------------------------------------------------- 茉莉花 (LilyPond relative)
def lily_moli():
    s = open(os.path.join(SRC, "茉莉花-zhwiki-score.ly.txt"), encoding="utf-8").read()
    body = s.split("\\time 2/2", 1)[1].split("}", 1)[0]
    body = re.sub(chr(92) * 2 + "bar" + chr(92) + "s*\"[^\"]*\"", "", body)   # the bar command (".|") is not a note
    prev, dur, bars, cur = 60, 2, [], []          # c' = C4 = MIDI 60; durations in eighths
    for tok in re.findall(r"[a-gr][',]*\d*\.?|\|", body):
        if tok == "|":
            bars.append(cur)
            cur = []
            continue
        m = re.match(r"([a-gr])([',]*)(\d*)(\.?)", tok)
        n, oct_, d, dot = m.groups()
        if d:
            dur = 8 // int(d)
            if dot:
                dur = dur * 3 // 2
        elif dot:
            raise SystemExit("dot without a duration: " + tok)
        if n == "r":
            cur.append((None, dur))
            continue
        # relative: nearest pitch class to prev, then octave marks
        pc = STEP[n]
        cand = [12 * k + pc for k in range(2, 9)]
        p = min(cand, key=lambda x: (abs(x - prev), x))
        p += 12 * (oct_.count("'") - oct_.count(","))
        cur.append((p - 60, dur))
        prev = p
    if cur:
        bars.append(cur)
    return [b for b in bars if b]


# ---------------------------------------------------------------- 友谊地久天长 (abc settings)
KEYSIG = {"Gmajor": {"f": 1}, "Cmajor": {}, "Dmajor": {"f": 1, "c": 1}, "Gminor": {"b": -1, "e": -1}}


def abc_settings():
    s = open(os.path.join(SRC, "友谊地久天长-thesession-12441.abc.txt"), encoding="utf-8").read()
    out = []
    for m in re.finditer(r"--- setting (\d+)\s+key (\w+)[^\n]*\n([^\n]+)", s):
        sid, key, body = m.group(1), m.group(2), m.group(3)
        body = re.sub(r'"[^"]*"', "", body)
        body = re.sub(r"%\d+", "", body).replace("!", "").replace("$", "")
        sig = KEYSIG[key]
        bars, cur = [], []
        toks = re.findall(r"[_^=]?[A-Ga-g][,']*\d*(?:/\d*)?|z\d*|[<>]|\|\||\|:|:\||\|", body)
        i = 0
        notes = []                                 # (midi or None, dur) with bar marks
        for t in toks:
            if t in ("|", "||", "|:", ":|"):
                notes.append("|")
                continue
            if t in "<>":
                notes.append(t)
                continue
            m2 = re.match(r"([_^=]?)([A-Ga-gz])([,']*)(\d*)(/?\d*)", t)
            acc, n, om, d, fr = m2.groups()
            dur = float(d) if d else 1.0
            if fr:
                dur /= float(fr[1:] or 2)
            if n == "z":
                notes.append([None, dur])
                continue
            base = 60 if n.isupper() else 72
            p = base + STEP[n.lower()] + 12 * (om.count("'") - om.count(","))
            p += {"^": 1, "_": -1, "=": 0}.get(acc, sig.get(n.lower(), 0)) if acc or n.lower() in sig else 0
            notes.append([p, dur])
        # broken rhythm
        for k, t in enumerate(notes):
            if t in ("<", ">"):
                a = next(x for x in reversed(notes[:k]) if isinstance(x, list))
                b = next(x for x in notes[k + 1:] if isinstance(x, list))
                if t == ">":
                    a[1] *= 1.5
                    b[1] *= 0.5
                else:
                    a[1] *= 0.5
                    b[1] *= 1.5
        for t in notes:
            if t == "|":
                if cur:
                    bars.append(cur)
                cur = []
            elif isinstance(t, list):
                cur.append(tuple(t))
        if cur:
            bars.append(cur)
        # merge a short bar with the next short one when they make a full 4/4 bar (anacrusis after ||);
        # the first bar is the opening pickup and stays alone
        mb = [bars[0]]
        for b in bars[1:]:
            last = mb[-1]
            if len(mb) > 1 and sum(x[1] for x in last) < 8 and sum(x[1] for x in last) + sum(x[1] for x in b) == 8:
                mb[-1] = last + b
            else:
                mb.append(b)
        tonic = mb[1][0][0]                         # bar 1 starts on the tonic
        out.append((sid, key, [[(None if p is None else p - tonic, d) for p, d in b] for b in mb]))
    return out


def bar_text(b):
    return " ".join(("0" if p is None else jp(p)) + ("" if d == 1 else "×%g" % d) for p, d in b)


def key_of(p):
    return None if p is None else (KEY_ST.index(p) if p in KEY_ST else -1)


def check(events):
    """events [(semitones|None, half-beats)] -> (n_events, half-beats, outside keys, off-grid, lowest, highest)"""
    out = [(p, d) for p, d in events if p is not None and p not in KEY_ST]
    grid = [(p, d) for p, d in events if abs(d - round(d)) > 1e-9 or not 1 <= round(d) <= 15]
    ps = [p for p, _ in events if p is not None]
    return len(events), sum(d for _, d in events), out, grid, min(ps), max(ps)


def main():
    L = ["# R4 曲谱 → 12 键映射（%s 生成，Claude）" % os.path.basename(__file__), "",
         "- **范围：** 只记录已存谱源到 12 键的映射，以及友谊地久天长各设定的逐小节异文；",
         "  - **双源核谱另记**，见 `双源核对-待核.md`；",
         "  - **最终曲表不在这里生成**，等核谱完成后由 `s13_tunes.py` 统一生成。",
         "- **键位：** S1..S12 = 5̣ 6̣ 1 2 3 5 6 1̇ 2̇ 3̇ 5̇ 6̇。",
         "- **时值单位：** 半拍。", ""]
    # 茉莉花
    mb = lily_moli()
    ev = [x for b in mb for x in b]
    n, hb, out, grid, lo, hi = check(ev)
    L += ["## 茉莉花（zhwiki 谱例，C 大调 2/2，%d 小节）" % len(mb), "",
          "| 小节 | 简谱（×n = n 个半拍，缺省 1） | 半拍 |", "| --- | --- | --- |"]
    for i, b in enumerate(mb, 1):
        L.append("| %d | %s | %g |" % (i, bar_text(b), sum(d for _, d in b)))
    L += ["", "- 事件 %d（含休止 %d），共 %g 半拍；音域 %s – %s。" % (n, sum(1 for p, _ in ev if p is None), hb, jp(lo), jp(hi)),
          "- 键位外音：%s。" % ("无" if not out else "、".join("%s×%g" % (jp(p), d) for p, d in out)),
          "- 半拍网格外 / 超 15 半拍：%s。" % ("无" if not grid else str(grid)),
          "- 连线 a( c) 等按“每个音各按一次”处理，与现卡相同。", ""]
    bad = bool(out or grid) or any(sum(d for _, d in b) != 8 for b in mb)
    if any(sum(d for _, d in b) != 8 for b in mb):
        L.append("- **注意：** 有小节不足 / 超过 8 个半拍：%s" % [i + 1 for i, b in enumerate(mb) if sum(d for _, d in b) != 8])
    # 友谊地久天长
    st = abc_settings()
    nb = max(len(b) for _, _, b in st)
    L += ["## 友谊地久天长（The Session #12441，%d 个设定，逐小节取多数）" % len(st), "",
          "设定：" + "；".join("%s（%s，%d 段）" % (sid, key, len(b)) for sid, key, b in st) + "。小节 0 = 开头弱起。", "",
          "| 小节 | 多数写法 | 票数 | 异文（设定：写法） |", "| --- | --- | --- | --- |"]
    chosen = []
    for i in range(nb):
        votes = collections.OrderedDict()
        for sid, key, b in st:
            if i < len(b):
                votes.setdefault(tuple(b[i]), []).append(sid)
        best = max(votes.items(), key=lambda kv: len(kv[1]))
        chosen.append(list(best[0]))
        alt = "；".join("%s：%s" % ("/".join(v), bar_text(k)) for k, v in votes.items() if k != best[0])
        L.append("| %d | %s | %d / %d | %s |" % (i, bar_text(best[0]), len(best[1]), sum(len(v) for v in votes.values()), alt or "—"))
    ev = [x for b in chosen for x in b]
    n, hb, out, grid, lo, hi = check(ev)
    L += ["", "- 多数写法合计：事件 %d，%g 半拍；音域 %s – %s。" % (n, hb, jp(lo), jp(hi)),
          "- 键位外音：%s。" % ("无" if not out else "、".join("%s×%g" % (jp(p), d) for p, d in out)),
          "- 半拍网格外（如 B>A 的附点切分）：%s。" % ("无" if not grid else "、".join("%s×%g" % ("0" if p is None else jp(p), d) for p, d in grid)),
          "- 只有多数写法进入后续核对；异文里出现的键位外音（如 7̣、♭3、♯4）只作记录，不进曲表。", ""]
    bad = bad or bool(out or grid)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(L) + "\n")
    print("\n".join(L))
    print("RESULT: %s" % ("CHECK (see notes)" if bad else "PASS"))


if __name__ == "__main__":
    main()
