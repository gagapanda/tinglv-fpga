"""任务11-S8 b9 示范 / 屏上跟谱（评估-示范跟谱与仿真提速-20261030.md §3 做法 A）：s8kp_copy + 新模板 / 子模板 / 字段。

编号：模板 1..127（7 位，游戏行编号不变）；子模板移出模板编号空间，从 128 起（8 位，sonar_text7_start / sonar_ui7 的
调用编号加宽；ROM 字节与各条目起始地址不变，只是子模板编号平移）。
页面仍是 G_KEY（音高卷宗行表），只在 A_CAP bit4（A 字库含本页新字）时启用；否则与 b8 完全相同。
  行 0  律制：自由弹奏时 KP0P / KP0E（不变）；示范 / 跟谱中 KD0P / KD0E（不写“自由弹奏”）；对照 KP0C（不变）
  行 1  KD1D 示范进度 / KD1F 跟谱进度（行 1 只有 12 格）
  行 4  KD4S 曲目（自由弹奏） / KF4N 跟谱：下一个音（KP4M 都优先）
  行 5  KP5（自由弹奏，不变） / KD5D 示范中 / KD5F 跟谱中（带曲名）
  行 6  KD6 自由弹奏时的 S14 / S15 说明；跟谱中 KF6R / KF6W；跟谱完成 KF6D（保持到下一次 S14 / S15 / S16）（行 6 为 20 格）
跟谱只判断按键顺序（按键判定），与现场采音页的“实测判定”（麦克风）用词分开，不判节奏、不用观测峰。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s8kp_copy import *  # noqa: F401,F403,E402
import s8kp_copy as KP  # noqa: E402
import s7_copy as S7  # noqa: E402
import s9_tunes as TU  # noqa: E402

PAGE = KP.PAGE
SUB_BASE = 128
ID_W = 8
NAMES = {(5, -1): "低徵", (6, -1): "低羽", (1, 0): "宫", (2, 0): "商", (3, 0): "角", (5, 0): "徵", (6, 0): "羽",
         (1, 1): "高宫", (2, 1): "高商", (3, 1): "高角", (5, 1): "高徵", (6, 1): "高羽"}
KD_SUBS = [("SG%d" % i, n) for i, (n, _) in enumerate(TU.SONGS)] + \
          [("KN%d" % i, "%s S%d" % (NAMES[d], i + 1)) for i, d in enumerate(KP.KP_DEG)]
SUBS = list(KP.SUBS) + KD_SUBS
NEW_SUBS = list(KP.NEW_SUBS)                       # rv 的子模板（gen_s8kp 的排序用）
FIELDS = list(KP.FIELDS) + [("SONG", None, "call", None), ("KNAME", None, "call", None)]
FCODE = {n: 0x03 + i for i, (n, _, _, _) in enumerate(FIELDS)}
assert max(FCODE.values()) <= 0x1F and all(FCODE[n] == c for n, c in KP.FCODE.items())
CALLS = dict(KP.CALLS)
CALLS["SONG"] = [n for n, _ in KD_SUBS[:len(TU.SONGS)]]
CALLS["KNAME"] = [n for n, _ in KD_SUBS[len(TU.SONGS):]]

TEMPLATES = copy.deepcopy(KP.TEMPLATES)
ADDKD = [
    ("KD0P", "律制:三分损益", [(PAGE, 0)], S7.K_STATE, "（S8 b9 新）", "示范 / 跟谱中的律制行（三分损益）"),
    ("KD0E", "律制:十二平均律", [(PAGE, 0)], S7.K_STATE, "（S8 b9 新）", "示范 / 跟谱中的律制行（十二平均律）"),
    ("KD1D", "示范 {RCNT}/{CD}", [(PAGE, 1)], S7.K_STATE, "（S8 b9 新）", "示范进度：RCNT = 正在发的第几个音，CD = 音数"),
    ("KD1F", "跟谱 {RCNT}/{CD}", [(PAGE, 1)], S7.K_STATE, "（S8 b9 新）", "跟谱进度：RCNT = 该按的第几个音，CD = 音数"),
    ("KD4S", "曲目:{SONG}  S16 换曲", [(PAGE, 4)], S7.K_SET, "（S8 b9 新）", "自由弹奏时：示范 / 跟谱用的曲子"),
    ("KF4N", "下一个音:{KNAME}", [(PAGE, 4)], S7.K_HINT, "（S8 b9 新）", "跟谱：该按的音（律名 + 键号）"),
    ("KD5D", "示范:{SONG}  S14 停止  S13 换律制", [(PAGE, 5)], S7.K_ACT, "（S8 b9 新）", "示范中（音键不发声）"),
    ("KD5F", "跟谱:{SONG}  S15 停止", [(PAGE, 5)], S7.K_ACT, "（S8 b9 新）", "跟谱中"),
    ("KD6", "S14 示范 S15 跟谱", [(PAGE, 6)], S7.K_ACT, "（S8 b9 新）", "自由弹奏时的示范 / 跟谱入口"),
    ("KF6R", "按键判定:按对了", [(PAGE, 6)], S7.K_RESULT, "（S8 b9 新）", "跟谱：按下的键是该按的音（只看键，不用麦克风）"),
    ("KF6W", "按错了 应按{KNAME}", [(PAGE, 6)], S7.K_RESULT, "（S8 b9 新）", "跟谱：按下的键不是该按的音"),
    ("KF6D", "跟谱完成 按错{TRY1}次", [(PAGE, 6)], S7.K_RESULT, "（S8 b9 新）", "跟谱弹完：按错次数（0..99+）"),
]
TEMPLATES += ADDKD
KD_TEMPLATES = [a[0] for a in ADDKD]
NEW_TEMPLATES = list(KP.NEW_TEMPLATES)             # KP 的模板（gen_s8kp 的排序用）
NEW_IN_S8 = list(KP.NEW_IN_S8) + KD_TEMPLATES
assert len(TEMPLATES) <= 127 and SUB_BASE + len(SUBS) - 1 <= 255
