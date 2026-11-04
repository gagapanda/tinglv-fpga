"""任务08-S4：中文界面文案的唯一来源（gen_s4.py 由此生成 B 模板 ROM 与 A 本地字形表）。

以 S3 的文案（s3_copy.py，逐字复制自 任务08-S3/工具/s3_copy.py）为底，做下列修改，其余不变：
  字段     新增 AFA（A 回报的实际执行频率）；字段码整体由 0x02 起改为 0x03 起（0x01/0x02 为中文续格，复核 R1）
  改写     P3–P8、T7、T8：提示行写明按键（设计方案 §2.5）；G11：120 s 无操作后“按任意键继续”
  新增     H2/H3A/H3B/H4（首页模式选择）、M0/M2/M2M/M2W/M2R/M4/M5（媒体页）、T15（音色指认提示）
  A 本地   媒体行 MA_AUTO / MA_MAN（A 自己画，第 3 格为图号数字，见 MA_DIGIT）
页名“媒体展示”是媒体页（页头 MEDIA 标志）：按音高卷宗的行表定位（layout_s4.MEDIA_ROWS）。
"""
import copy
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import s3_copy as S3  # noqa: E402

FIELDS = list(S3.FIELDS) + [("AFA", 4, "num", "1500")]   # A 实际执行频率（图号音 500..1500；远程 100..1600）
FCODE = {n: 0x03 + i for i, (n, _, _, _) in enumerate(FIELDS)}
SUBS = list(S3.SUBS)
CALLS = dict(S3.CALLS)
K_ACT, K_SET, K_OBS, K_LISTEN, K_HINT, K_ASSIST, K_EXPLAIN, K_DEGR, K_RESULT, K_STATE = (
    S3.K_ACT, S3.K_SET, S3.K_OBS, S3.K_LISTEN, S3.K_HINT, S3.K_ASSIST, S3.K_EXPLAIN, S3.K_DEGR, S3.K_RESULT,
    S3.K_STATE)
CASE = S3.CASE
MEDIA = "媒体展示"

REWRITE = {
    "P3": ("按+/-调节你的声音,对准目标参考", "S4：写明按键；差 > 20 Hz"),
    "P4": ("已接近,按听切到对照混音细调", "S4：写明按键；差 <= 20 Hz"),
    "P5": ("听拍频起伏,按+/-细调,按确认提交", "S4：写明按键；对照混音中"),
    "P6": ("未匹配,按听切到对照混音再试", "S4：写明按键；第 1 次失败"),
    "P7": ("未匹配:你的声音偏高,按-调低", "S4：写明按键；第 2 次起"),
    "P8": ("未匹配:你的声音偏低,按+调高", "S4：写明按键；第 2 次起"),
    "T7": ("按+/-换候选,看谐波的位置", "S4：写明按键"),
    "T8": ("未指认正确,按听交替比对谐波", "S4：写明按键；第 1 次失败"),
    "G11": ("按任意键继续  {CD}", "S4：120 s 无操作后 15 s 倒数，闪烁；这一下按键只唤醒"),
}
TEMPLATES = []
for _t in S3.TEMPLATES:
    tid, text, where, kind, ascii_, note = _t
    if tid in REWRITE:
        text, note = REWRITE[tid]
    TEMPLATES.append((tid, text, list(where), kind, ascii_, note))
ADD = [
    ("H2", "按确认进入展示", [("首页", 6)], K_ACT, "（S4 新）", "2 倍字，黄色闪烁；首页选中媒体展示时"),
    ("H3A", "[互动破案]    媒体展示 ", [("首页", 4)], K_ACT, "（S4 新）", "首页模式选择，青绿；方括号标当前选择"),
    ("H3B", " 互动破案    [媒体展示]", [("首页", 4)], K_ACT, "（S4 新）", ""),
    ("H4", "-/+ 选择模式    确认 进入", [("首页", 5)], K_ACT, "（S4 新）", "首页按键说明"),
    ("M0", "媒体展示", [(MEDIA, 0)], K_STATE, "（S4 新）", "媒体页标题"),
    ("M2", "当前声音:图号音 {AFA} Hz", [(MEDIA, 2)], K_SET, "（S4 新）", "AFA = A 回报的实际执行频率（设定值）"),
    ("M2M", "当前声音:已静音", [(MEDIA, 2)], K_LISTEN, "（S4 新）", "A 不可听且不在转场中"),
    ("M2W", "当前声音:等待交还", [(MEDIA, 2)], K_STATE, "（S4 新）", "RELEASE_LOCAL 尚未回 05"),
    ("M2R", "当前声音:维护调试中", [(MEDIA, 2)], K_STATE, "（S4 新）", "复核 R4：诊断中的远程调试，不显示图号音"),
    ("M4", "-/+ 换图    听 自动/手动", [(MEDIA, 4)], K_ACT, "（S4 新）", "媒体按键说明（上）"),
    ("M5", "确认 频谱开关    长按确认 返回", [(MEDIA, 5)], K_ACT, "（S4 新）", "媒体按键说明（下）"),
    ("T15", "选好候选后按确认指认", [("音色卷宗", 4)], K_HINT, "（S4 新）", "交替试听满一轮后、未失败时"),
]
TEMPLATES += ADD
for _tid in ("P11", "P11d", "P11e", "P11f"):           # 媒体页第 3 行沿用观测模板（复核 R2）
    for _t in TEMPLATES:
        if _t[0] == _tid:
            _t[2].append((MEDIA, 3))
for _t in TEMPLATES:
    if _t[0] == "E1":
        _t[2].append((MEDIA, 7))
NEW_IN_S3 = list(S3.NEW_IN_S3)
NEW_IN_S4 = [a[0] for a in ADD]
REWRITTEN_IN_S4 = list(REWRITE)

ASTAT = dict(S3.ASTAT)
ASTAT_X, ASTAT_Y, ASTAT_BOX = S3.ASTAT_X, S3.ASTAT_Y, S3.ASTAT_BOX
# A 本地媒体行（A 画，不经链路）；第 MA_DIGIT 格（ASCII '1'）在 A 中替换为实际图号 + 1
AMEDIA = {"MA_AUTO": "图1/4 自动轮播", "MA_MAN": "图1/4 手动换图"}
MA_DIGIT = 2

A_WHITE, A_TEAL, A_ORANGE, A_YELLOW, A_BLINK, A_GREY = (S3.A_WHITE, S3.A_TEAL, S3.A_ORANGE, S3.A_YELLOW,
                                                        S3.A_BLINK, S3.A_GREY)
a_card = S3.a_card


def case_rows(st):
    """S3 的案件页行选择，加 S4 的 T15（音色卷宗：未失败、交替满一轮）；讲解时第 4 行不出现 G11"""
    r = S3.case_rows(st)
    if st["page"] == 2 and r.get(4, (None,))[0] == "T7" and st.get("alt_seen", 0):
        r[4] = ("T15", A_YELLOW)
    return r


def home_rows(st):
    r = {}
    if st.get("home", True):
        sel = st.get("sel", 0)
        r[6] = ("H2" if sel else "H1", A_YELLOW | A_BLINK)
        r[4] = ("H3B" if sel else "H3A", A_TEAL)
        r[5] = ("H4", A_WHITE)
    if st["explain"]:
        r[7] = ("G15", A_WHITE)
    return r


def media_rows(st):
    """媒体页：st 中 spec（频谱叠加）、rel（已交还）、rdbg（远程调试中）、audible、tr、obs_ok、low"""
    r = {0: ("M0", A_WHITE), 4: ("M4", A_WHITE), 5: ("M5", A_WHITE)}
    if not st.get("spec", 1):
        return r
    if st.get("rdbg", 0):
        r[2] = ("M2R", A_ORANGE)
        return r
    if not st.get("rel", 1):
        r[2] = ("M2W", A_ORANGE)
    elif not st.get("audible", 1) and not st.get("tr", 0):
        r[2] = ("M2M", A_ORANGE)
    else:
        r[2] = ("M2", A_TEAL)
    if not st.get("audible", 1) and not st.get("tr", 0):
        r[3] = ("P11e", A_GREY)
    elif st.get("obs_ok", 0) and st.get("low", 0):
        r[3] = ("P11f", A_GREY)
    elif st.get("obs_ok", 0):
        r[3] = ("P11", A_GREY)
    else:
        r[3] = ("P11d", A_GREY)
    r[7] = ("E1", A_GREY)
    return r


report_rows = S3.report_rows
