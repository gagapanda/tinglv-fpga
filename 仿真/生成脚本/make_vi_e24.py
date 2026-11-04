"""合并 V-I r4（e24 + b13，2026-11-02，Claude）：sim/vi_e23、sim/vi_e23_segm（make_vi_e23.py 生成，不改）-> sim/vi_e24、sim/vi_e24_segm。
测试台只加一项（判据不放松，原有检查原样）：MON3 对 e24 乐器卡选框（u_disp.on_icard，edit_e24_disp.py）的合法性——
  选框像素只许出现在媒体页、第 3 张图（f_pic 2）、节目行 3..6，且落在卡 k = 行 - 3 的 3 px 边上（外沿 x 68 + 124 k .. 185 + 124 k、
  y 249 .. 356）；否则计入 mon3（第 1057 行 mon3 == 0 的检查）。每张卡的像素数作为 info 打印（V-I 的展板 3 是否播到录音
  取决于场景，覆盖由 tb_e21 e24 的 n_ic 负责）。
  python3 -B 工具/make_vi_e24.py
"""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))


def sub(s, a, b, what):
    if s.count(a) != 1:
        sys.exit("make_vi_e24: %s: %d matches" % (what, s.count(a)))
    return s.replace(a, b)


def bench(s):
    s = sub(s, "    reg  [10:0]  al_qf [0:AL_N - 1];       // {fl3[7] (UI page), ui_on, on_card, f_med, f_pic, f_card, f_lv_cfg}\n",
            "    reg  [15:0]  al_qf [0:AL_N - 1];       // {fl3[7] (UI page), ui_on, on_card, f_med, f_pic, f_card, f_lv_cfg, on_icard, f_prog}\n"
            "    reg          al_icard;  reg [3:0] al_prog;  integer al_ick, al_icdx, n_icpx = 0;   // r4 (e24)\n"
            "    integer      n_icp [0:3];\n"
            "    initial begin n_icp[0] = 0; n_icp[1] = 0; n_icp[2] = 0; n_icp[3] = 0; end\n", "al_qf decl")
    s = sub(s, "                {al_ui3, al_uion, al_card, al_med, al_pic, al_fcard, al_lcfg} = al_qf[al_k];\n",
            "                {al_ui3, al_uion, al_card, al_med, al_pic, al_fcard, al_lcfg, al_icard, al_prog} = al_qf[al_k];\n", "al_qf read")
    s = sub(s, "            al_qf[al_k] = {u_disp.fl3[7], u_disp.t_ui && u_disp.g_a3 != 2'd0, u_disp.on_card, u_disp.f_med, u_disp.f_pic, u_disp.f_card, u_disp.f_lv_cfg};\n",
            "            al_qf[al_k] = {u_disp.fl3[7], u_disp.t_ui && u_disp.g_a3 != 2'd0, u_disp.on_card, u_disp.f_med, u_disp.f_pic, u_disp.f_card, u_disp.f_lv_cfg,\n"
            "                           u_disp.on_icard, u_disp.f_prog};\n", "al_qf write")
    s = sub(s, "                // card of this frame = candidate digit of the row-3 text shown (frame record)\n",
            "                // r4 (e24): instrument card frame only on picture 2 in the media page, program rows 3..6, card k = row - 3\n"
            "                if (al_icard) begin\n"
            "                    n_icpx = n_icpx + 1;\n"
            "                    al_ick = al_prog - 3; al_icdx = al_ax - (68 + 124 * al_ick);\n"
            "                    if (al_ick >= 0 && al_ick <= 3) n_icp[al_ick] = n_icp[al_ick] + 1;\n"
            "                    if (!al_med || al_pic != 2'd2 || al_prog < 3 || al_prog > 6 || al_icdx < 0 || al_icdx >= 117 ||\n"
            "                        al_ay < 249 || al_ay >= 356 || !(al_icdx < 3 || al_icdx >= 114 || al_ay < 252 || al_ay >= 353)) begin\n"
            "                        mon3 = mon3 + 1;\n"
            "                        if (mon3 < 10) $display(\"  MON3 instrument frame pixel at (%0d,%0d) row %0d picture %0d media %0d\", al_ax, al_ay,\n"
            "                                                al_prog, al_pic, al_med);\n"
            "                    end\n"
            "                end\n"
            "                // card of this frame = candidate digit of the row-3 text shown (frame record)\n", "icard monitor")
    s = sub(s, "        $display(\"  info S3: UI-colour pixels checked %0d,",
            "        $display(\"  info e24: instrument frame pixels %0d (card 0..3: %0d %0d %0d %0d)\", n_icpx, n_icp[0], n_icp[1], n_icp[2], n_icp[3]);\n"
            "        $display(\"  info S3: UI-colour pixels checked %0d,", "info")
    # r4b (11-02 user: 50 % brightness chosen): the display as built in the final candidate 工程A_f4d1 (DATA_DIM 1)
    s = sub(s, ".MK_N(`MKN)) u_disp (", ".MK_N(`MKN), .DATA_DIM(1)) u_disp (", "DATA_DIM 1")
    return ("// r4b (工具/make_vi_e24.py, 2026-11-02): + MON3 legality of the e24 instrument card frame (on_icard);\n"
            "// display DATA_DIM 1 (final candidate 工程A_f4d1, 50 %).\n") + s


def main():
    for src, dst in (("vi_e23", "vi_e24"), ("vi_e23_segm", "vi_e24_segm")):
        si, so = os.path.join(ROOT, "sim", src), os.path.join(ROOT, "sim", dst)
        os.makedirs(so, exist_ok=True)
        for f in ("tb_game9_tab.vh", "tb_top9_prog.vh", "ui_maxbox_l4.vh", "run_vi.sh"):
            shutil.copyfile(os.path.join(si, f), os.path.join(so, f))
        os.chmod(os.path.join(so, "run_vi.sh"), 0o755)
        t = bench(open(os.path.join(si, "tb_game_top10.v"), encoding="utf-8").read())
        open(os.path.join(so, "tb_game_top10.v"), "w", encoding="utf-8", newline="\n").write(t)
        print("make_vi_e24: wrote", so)


if __name__ == "__main__":
    main()
