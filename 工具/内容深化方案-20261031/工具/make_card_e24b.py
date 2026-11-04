"""e24b 上卡包（2026-11-02，Claude）：= 上卡包-e24，只把 CLIP4 换成编钟降噪候选 2（用户 11-02：编钟持续沙沙声，与 e24b 一起整合）。
  python3 -B make_card_e24b.py     -> ../上卡包-e24b/（PIC1..7、CLIP1..4、sha256.txt、检查结果.txt、备选CLIP4/）
CLIP4 = 录音素材候选-Claude-20261102/编钟降噪-20261102/编钟-A-降噪2-适度加高频架.wav（处理与测量见该目录 报告.md）。
备选CLIP4/：降噪1、降噪3、原编钟-A（实板对比时改名为 CLIP4.WAV 覆盖）。其余文件与 上卡包-e24 逐字节相同（检查）。
"""
import hashlib
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.normpath(os.path.join(HERE, ".."))
REF = os.path.join(BASE, "上卡包-e24")
OUT = os.path.join(BASE, "上卡包-e24b")
DN = os.path.join(BASE, "录音素材候选-Claude-20261102", "编钟降噪-20261102")
CHECK = os.path.normpath(os.path.join(BASE, "..", "任务11-S8-候选e21", "工具", "check_clip.py"))
CLIP4 = "编钟-A-降噪2-适度加高频架.wav"
ALTS = [("编钟-A-降噪1-适度.wav", "CLIP4-降噪1-适度.WAV"), ("编钟-A-降噪3-较强加高频架.wav", "CLIP4-降噪3-较强.WAV")]
SHA_CLIP4 = "46747740d0d87e4e272f3b11213b950a27f23877e83a61961585523c533af4cc"


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def main():
    bad = []
    os.makedirs(os.path.join(OUT, "备选CLIP4"), exist_ok=True)
    names = ["PIC%d.BMP" % n for n in range(1, 8)] + ["CLIP%d.WAV" % n for n in range(1, 4)]
    for f in names:
        shutil.copyfile(os.path.join(REF, f), os.path.join(OUT, f))
    shutil.copyfile(os.path.join(DN, CLIP4), os.path.join(OUT, "CLIP4.WAV"))
    if sha(os.path.join(OUT, "CLIP4.WAV")) != SHA_CLIP4:
        bad.append("CLIP4 SHA 与降噪候选报告不符")
    for src, dst in ALTS:
        shutil.copyfile(os.path.join(DN, src), os.path.join(OUT, "备选CLIP4", dst))
    shutil.copyfile(os.path.join(REF, "CLIP4.WAV"), os.path.join(OUT, "备选CLIP4", "CLIP4-原编钟A-e24.WAV"))
    for f in names:
        if sha(os.path.join(OUT, f)) != sha(os.path.join(REF, f)):
            bad.append("%s 与 上卡包-e24 不同" % f)
    clips = [os.path.join(OUT, "CLIP%d.WAV" % n) for n in range(1, 5)] + \
            [os.path.join(OUT, "备选CLIP4", f) for f in sorted(os.listdir(os.path.join(OUT, "备选CLIP4")))]
    r = subprocess.run([sys.executable, "-I", CHECK] + clips, capture_output=True, text=True)
    if r.returncode or "RESULT: PASS" not in r.stdout:
        bad.append("CLIP 格式检查失败")
    lines = ["%s *%s" % (sha(os.path.join(OUT, f)), f) for f in ["PIC%d.BMP" % n for n in range(1, 8)] +
             ["CLIP%d.WAV" % n for n in range(1, 5)]]
    lines += ["%s *备选CLIP4/%s" % (sha(os.path.join(OUT, "备选CLIP4", f)), f) for f in sorted(os.listdir(os.path.join(OUT, "备选CLIP4")))]
    open(os.path.join(OUT, "sha256.txt"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    rep = r.stdout + "\n" + ("\n".join(bad) if bad else "PIC1..7、CLIP1..3 = 上卡包-e24；CLIP4 = 编钟降噪 2") + \
        "\nRESULT: %s\n" % ("PASS" if not bad else "FAIL")
    open(os.path.join(OUT, "检查结果.txt"), "w", encoding="utf-8", newline="\n").write(rep)
    print(rep + "\n".join(lines))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main())
