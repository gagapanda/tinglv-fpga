"""任务11-S8 b13 示范 / 屏上跟谱的扩展谱（2026-11-01，Claude；实施契约-e21b13 §3.1，方案 §2）。b13 的唯一谱源。
**来源已锁定（Codex 双源复核 内容深化方案-20261031/曲谱/双源核对-Codex-20261101.md）：** 完整双源交叉核对并记录异文，
采用明确版本（两源之间有版本异文，不是完全一致）：
  - 茉莉花：中文维基《茉莉花 (民歌)》固定修订 oldid=95093678 的谱例（C 调 2/2，14 小节；本地存档 2026-10-30，
    与该修订逐字符一致），70 项（67 音 + 3 休止），112 个八分单位。交叉谱：Chinese Folk Songs Project（K. Friesen Wiens），
    异文在维基第 6、8、14 小节（节奏 / 休止），不混用。
  - 友谊地久天长：The Session #12441 的 **setting 52860**（D 调 4/4，弱起 + 16 小节；本地存档 2026-10-30），59 项，
    128 个八分单位。交叉谱：Horetzky《60 National Airs》No.31（Mutopia，Public Domain），有音高 / 节奏异文，不混用。
    此前的“七个设定逐小节取多数”只是探索历史，不再作定稿依据（它与 52860 逐小节相同，见 s13_tunes_lock_check.py）。
锁定前的试用稿保留为 s13_tunes_trial_r1.py（sha256 b81014da…），kd_tunes.vh 的 129 条数据由它生成。
键位 S1..S12 = 5̣ 6̣ 1 2 3 5 6 1̇ 2̇ 3̇ 5̇ 6̇。时值单位 = 八分音符（代码里沿用名字 half_beats / 半拍，1..15）。
速度（项目自定，不是谱面标注）：每首自己的“每八分拍点数”（拍点 0.1 s）：茉莉花 4（0.4 s / 八分，四分音符 = 75）、
友谊地久天长 3（0.3 s / 八分，四分音符 = 100）。逻辑谱长 44.8 s / 38.4 s，不含启动、暂停、跟谱等待。
小节：每项带“小节起点”标记；屏上进度 = 第几组 / 组数。友谊地久天长的弱起并入第 1 组（首组 10 个八分单位，末组 6 个），
所以显示 16 组，不是 16 个等长小节。事件上限 127（kd_len 7 位）。
"""
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "内容深化方案-20261031", "工具")))
import tune_map_r4 as R4  # noqa: E402

TRIAL = False                             # 来源已锁定（Codex 双源复核 2026-11-01）
AULD_SETTING = "52860"                     # The Session #12441 setting
KEY_ST = R4.KEY_ST
TPH = {"茉莉花": 4, "友谊地久天长": 3}      # 每半拍拍点数


def bars():
    """{name: [[(semitones | None, half_beats), ...] per bar]}，第 1 小节含弱起"""
    moli = R4.lily_moli()                               # zhwiki oldid 95093678 (local archive)
    auld = [b for sid, _key, b in R4.abc_settings() if sid == AULD_SETTING]
    assert len(auld) == 1, "setting %s not in the archive" % AULD_SETTING
    auld = [list(x) for x in auld[0]]
    auld = [auld[0] + auld[1]] + auld[2:]                # pickup (bar 0) joins bar 1
    return {"茉莉花": moli, "友谊地久天长": auld}


def flat(name):
    """[(key 0..11 | None, half_beats, bar_start)]"""
    out = []
    for b in bars()[name]:
        for j, (p, d) in enumerate(b):
            hb = int(round(d))
            assert abs(hb - d) < 1e-9 and 1 <= hb <= 15, (name, p, d)
            assert p is None or p in KEY_ST, (name, p)
            out.append((None if p is None else KEY_ST.index(p), hb, j == 0))
    return out


SONGS = ["茉莉花", "友谊地久天长"]
for _n in SONGS:
    _f = flat(_n)
    assert 1 <= len(_f) <= 127 and _f[0][0] is not None and _f[0][2], _n      # 7-bit index, first entry a note, bar 1
    assert len(bars()[_n]) <= 31, _n                                       # {RCNT} 5 bits

if __name__ == "__main__":
    for _n in SONGS:
        _f = flat(_n)
        print("%s: %d entries (%d notes, %d rests), %d bars, %d half-beats, %d ticks / half-beat = %.1f s"
              % (_n, len(_f), sum(1 for k, _, _ in _f if k is not None), sum(1 for k, _, _ in _f if k is None),
                 len(bars()[_n]), sum(h for _, h, _ in _f), TPH[_n], sum(h for _, h, _ in _f) * TPH[_n] / 10.0))
