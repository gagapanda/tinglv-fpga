"""合并 V-I r5（e24b + b13，2026-11-02，Claude）：sim/vi_e24、sim/vi_e24_segm（make_vi_e24.py r4b 生成，不改）-> sim/vi_e24b、
sim/vi_e24b_segm。e24b 契约（工具/edit_e24b_prog.py）：展板 3 没有 393 Hz 纯音项，只轮换录音；四段都不可用时是静音。
测试台改动（判据不放松；改动处都标 e24b）：
  1. 录音片段内容：伪随机字 -> 393 Hz 正弦（24 kHz 槽样本，幅度 12000）。展板 3 现在只放录音，B 在展板 3 的估计行要有音调
     的声源（原来估计行是在纯音项上测的；伪随机内容 B 判不出峰）。片段长度不变。
  2. MONP：展板 3 的非录音请求只能是静音（模式 0、fa / fb 0），且只在 clip_ok == 0 时（V-I 里 clip_ok 恒 1111，所以展板 3
     出现任何非录音请求都算违规）；原表里展板 3 的 393 Hz 单音项删去。
  3. 媒体页展板 3 段（原来按 S7 的“四声型 x 0.8 s 持续音”写，e21 起已不成立，见 sim/vi_e23_segm/vi_segm_复核.md）：
     - 进展板 3：第 2 行 '当前声音:393 Hz'（录音片段的标称音高），节目行 3..6、当前元素是录音（原：节目行 2）；
     - 频谱开：第 2 行在 0.3 s 内为 '当前声音:393 Hz'（原：开频谱那一刻的瞬时值；展板 3 的片段 0.1 - 0.4 s 一换，换片段
       时有 16 ms 斜坡和起播间隙，瞬时值落在间隙里没有定义）；
     - 第 3 行估计：录音时 B 显示 MP11R 的 L4 用词 '最强峰 约…'（b13 sonar_game8.v 1284-1285：m_clip -> T_MP11R；L4 映射
       s12_copy MP11RL），三处 wait_aest 的前缀由 '观测峰 约' 改为 '最强峰 约'（同样要求后跟数字）；
     - 新覆盖：媒体页展板 3 期间画出乐器卡选框（n_icpx 增加；位置合法性由 r4 的 MON3 检查）。
  python3 -B 工具/make_vi_e24b.py
"""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
T393 = "152'hE5BD93E5898DE5A3B0E99FB33A33393320487A"     # 当前声音:393 Hz
P11 = "104'hE8A782E6B58BE5B3B020E7BAA6"                  # 观测峰 约
MP11 = "104'hE69C80E5BCBAE5B3B020E7BAA6"                 # 最强峰 约
assert bytes.fromhex(MP11.split("'h")[1]).decode() == "最强峰 约"
assert bytes.fromhex(P11.split("'h")[1]).decode() == "观测峰 约"
assert bytes.fromhex(T393.split("'h")[1]).decode() == "当前声音:393 Hz"


def sub(s, a, b, what, n=1):
    if s.count(a) != n:
        sys.exit("make_vi_e24b: %s: %d matches (expected %d)" % (what, s.count(a), n))
    return s.replace(a, b)


def prog_tab(s):
    return sub(s, "        if (b == 2'd2 && m == 2'd1 && mdl == 2'd0 && fa == 11'd393 && fb == 11'd0) el_in = 1'b1;\n",
               "        if (b == 2'd2 && m == 2'd0 && mdl == 2'd0 && fa == 11'd0 && fb == 11'd0) el_in = 1'b1;   // e24b: silence (MONP: only without clips)\n",
               "el_in b3")


def bench(s):
    s = sub(s, "    initial for (ck = 0; ck < 4 * SLOT; ck = ck + 1) cmem[ck] = {ck[15:0] * 16'd40503 + 16'd17, ck[15:0] * 16'd29 ^ 16'h8001};\n",
            "    // e24b: clip content = a 393 Hz sine (24 kHz slot samples, amplitude 12000): board 3 plays only clips now\n"
            "    integer cs0, cs1, cjj;\n"
            "    initial for (ck = 0; ck < 4 * SLOT; ck = ck + 1) begin\n"
            "        cjj = 2 * (ck % SLOT);\n"
            "        cs0 = $rtoi(12000.0 * $sin(6.283185307179586 * 393.0 * cjj / 24000.0));\n"
            "        cs1 = $rtoi(12000.0 * $sin(6.283185307179586 * 393.0 * (cjj + 1) / 24000.0));\n"
            "        cmem[ck] = {cs1[15:0], cs0[15:0]};\n"
            "    end\n", "cmem")
    s = sub(s, "                     : !el_in(u_ctl.u_prog.cb, rq_mode, rq_model, rq_fa, rq_fb)) || !rq_hard) begin\n",
            "                     : (!el_in(u_ctl.u_prog.cb, rq_mode, rq_model, rq_fa, rq_fb) || (u_ctl.u_prog.cb == 2'd2 && clip_ok != 4'd0))) || !rq_hard) begin   // e24b\n",
            "monp")
    s = sub(s, "        // S7: to board 3 (393 Hz, four models x 0.8 s, no rest) for the A SW3 / colour bar checks\n",
            "        // e24b: to board 3 (recording clips only, 393 Hz sine content in this bench) for the A SW3 / colour bar checks\n"
            "        icv = n_icpx;\n", "b3 comment")
    s = sub(s, "        wait_arow(2, cv(%s), 600); check(ok && seq_prog == 4'd2, \"S7 A media board 3: row 2 M2S '当前声音:393 Hz' (A's executed programme element), programme line row 2\");\n" % T393,
            "        wait_arow(2, cv(%s), 600); check(ok && seq_prog >= 4'd3 && seq_prog <= 4'd6 && u_ctl.u_prog.isclip, \"e24b A media board 3: row 2 '当前声音:393 Hz' (a recording), programme row 3..6, clip element\");\n" % T393,
            "b3 entry")
    s = sub(s, "        check(ok && u_b.u_game.m_spec && a_row(2) == cv(%s),\n"
               "              \"b11 media KEY1 short: spectrum on (row 7 beat energy), row 2 kept '当前声音:393 Hz'\");\n" % T393,
            "        c0 = ok; wait_arow(2, cv(%s), 300);\n"
            "        check(c0 && ok && u_b.u_game.m_spec, \"b11 media KEY1 short: spectrum on (row 7 beat energy), row 2 '当前声音:393 Hz' within 0.3 s (e24b)\");\n" % T393,
            "spec row2")
    s = sub(s, "wait_aest(3, cv(%s), 9, 600); check(ok, \"S7 A media board 3: row 3 wide-range estimate of the actual source (real analyser)\");" % P11,
            "wait_aest(3, cv(%s), 9, 600); check(ok, \"e24b A media board 3: row 3 '最强峰 约' estimate of the recording (real analyser)\");" % MP11,
            "b3 est")
    s = sub(s, "sw3a = 1'b1; wait_aest(3, cv(%s), 9, 600); check(ok, \"S4 media A SW3 on: row 3 estimate again (real A gate re-apply)\");" % P11,
            "sw3a = 1'b1; wait_aest(3, cv(%s), 9, 600); check(ok, \"S4 media A SW3 on: row 3 recording estimate again (real A gate re-apply)\");" % MP11,
            "sw3 est")
    s = sub(s, "wait_aest(3, cv(%s), 9, 800); check(ok && ui_media, \"S4 media after the colour bar: page back, row 3 estimate again\");\n" % P11,
            "wait_aest(3, cv(%s), 9, 800); check(ok && ui_media, \"S4 media after the colour bar: page back, row 3 recording estimate again\");\n"
            "        check(n_icpx > icv, \"e24 media board 3: the instrument card frame drawn while recordings play (MON3: position)\");\n" % MP11,
            "bar est")
    s = sub(s, "    integer      n_icp [0:3];\n", "    integer      n_icp [0:3];\n    integer      icv = 0;   // e24b\n", "icv decl")
    return ("// r5 (工具/make_vi_e24b.py, 2026-11-02): e24b board 3 = recordings only (393 Hz sine clip content, MONP without the\n"
            "// pure-tone item, board-3 media checks on clips, frame coverage).\n") + s


def main():
    for src, dst in (("vi_e24", "vi_e24b"), ("vi_e24_segm", "vi_e24b_segm")):
        si, so = os.path.join(ROOT, "sim", src), os.path.join(ROOT, "sim", dst)
        os.makedirs(so, exist_ok=True)
        for f in ("tb_game9_tab.vh", "ui_maxbox_l4.vh", "run_vi.sh"):
            shutil.copyfile(os.path.join(si, f), os.path.join(so, f))
        os.chmod(os.path.join(so, "run_vi.sh"), 0o755)
        p = prog_tab(open(os.path.join(si, "tb_top9_prog.vh"), encoding="utf-8").read())
        open(os.path.join(so, "tb_top9_prog.vh"), "w", encoding="utf-8", newline="\n").write(p)
        t = bench(open(os.path.join(si, "tb_game_top10.v"), encoding="utf-8").read())
        open(os.path.join(so, "tb_game_top10.v"), "w", encoding="utf-8", newline="\n").write(t)
        print("make_vi_e24b: wrote", so)


if __name__ == "__main__":
    main()
