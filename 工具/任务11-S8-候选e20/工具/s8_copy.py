"""任务11-S8 S8-M：B 现场采音页与首页入口的文案（在 s7_copy.py 之上追加模板；gen_s8m.py 只生成 B 的模板 ROM）。

依据：实施契约-修订2 §2.2–2.5（采音页、实测判定、入口只在 A 报告 S7 字集时显示）。
  字集     不加字：新模板只用 S7 字集里的字（S7 的 RESERVE 已收），gen_s8m 检查字集与 S7 逐字相同，所以 A 不改字库
  模板号   追加在 S7 的 81 个之后（S7 模板号不变）；模板 ROM <= 2048 字节
  入口     首页第 5 行 H4M（代 H4，只在 a_cap bit0 时）：听键进入现场采音；首页两项选择（H3AN / H3BN）不变
  页面     用音高卷宗的行表（图 2 = 案件一的画面，窄档谱、目标柱），页头不带 MEDIA 标志
录音  媒体页第 3 行 MP11R（S8-R，字节 22 = 录音片段时）
字段：PEAK = 基频估计 / 最强峰（0.1 Hz），SPEAK = |估计 - 目标|（0.1 Hz），CD = 增益 dB（0..48），TGT / LNAME = 目标律
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from s7_copy import *  # noqa: F401,F403,E402
import s7_copy as S7  # noqa: E402

PAGE = S7.CASE[0]                                    # 音高卷宗的行表
TEMPLATES = copy.deepcopy(S7.TEMPLATES)
ADD8 = [
    ("H4M", "-/+ 选择模式  确认 进入  听 现场采音", [("首页", 5)], S7.K_ACT, "（S8 新，代 H4）", "A 有 S7 字集时；听键进入采音页"),
    ("MC0", "现场采音", [(PAGE, 0)], S7.K_STATE, "（S8 新）", "采音页标题"),
    ("MC1", "增益 +{CD} dB", [(PAGE, 1)], S7.K_STATE, "（S8 新）", "AGC 当前增益 0..48 dB"),
    ("MC2", "目标 {LNAME} {TGT} Hz", [(PAGE, 2)], S7.K_SET, "（S8 新）", "目标律（7 个律名）"),
    ("MC3", "基频估计 {PEAK} Hz(估计)", [(PAGE, 3)], S7.K_OBS, "（S8 新）", "最近一个 mic_ok 帧的估计"),
    ("MC3N", "未检测到稳定音高", [(PAGE, 3)], S7.K_OBS, "（S8 新）", "帧不满足 mic_ok"),
    ("MC3F", "麦克风无信号", [(PAGE, 3)], S7.K_OBS, "（S8 新）", "模块故障（SD 0.5 s 全 0 / 全 1）"),
    ("MC4L", "比目标低 {SPEAK} Hz", [(PAGE, 4)], S7.K_HINT, "（S8 新）", "估计 < 目标"),
    ("MC4H", "比目标高 {SPEAK} Hz", [(PAGE, 4)], S7.K_HINT, "（S8 新）", "估计 >= 目标"),
    ("MC4P", "请对着麦克风吹奏或哼唱", [(PAGE, 4)], S7.K_HINT, "（S8 新）", "实测中、尚无估计"),
    ("MC4A", "正在试听目标", [(PAGE, 4)], S7.K_LISTEN, "（S8 新）", "A 播放目标律"),
    ("MC4I", "确认 开始/停止实测校律", [(PAGE, 4)], S7.K_ACT, "（S8 新）", "未在实测、没有估计"),
    ("MC5", "听 试听目标  -/+ 换目标  长按确认 返回", [(PAGE, 5)], S7.K_ACT, "（S8 新）", "采音页按键"),
    ("MC6S", "实测判定 校准成功", [(PAGE, 6)], S7.K_RESULT, "（S8 新）", "连续有效帧在目标 +-3 Hz 内 >= 1 s"),
    ("MC6F", "实测判定 再试一次", [(PAGE, 6)], S7.K_RESULT, "（S8 新）", "20 s 未成功"),
    ("MP11R", "最强峰 {PEAK} Hz(估计)", [(S7.MEDIA, 3)], S7.K_OBS, "（S8 新）",
     "S8-R：媒体页 A 播放录音片段（字节 22 = 0x80|n）时；不采参考、不用于判定"),
]
TEMPLATES += ADD8
NEW_IN_S8 = [a[0] for a in ADD8]
REPLACES = dict(S7.REPLACES)
REPLACES["H4M"] = "H4"
