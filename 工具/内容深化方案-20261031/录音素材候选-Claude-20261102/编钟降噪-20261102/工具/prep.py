"""解码源 -> 24 kHz 单声道 float 工作文件（0–10.0 s，含击前 0.38 s 纯底噪），与 make_final_set.py 同一 ffmpeg 重采样路径。
  python3 -I prep.py SOURCE.wav OUT.wav REF_bell_a.wav
并用互相关核对与 定稿候选/_中间/bell_a.wav（0.30 s 起）的样点对齐。"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
import wavio as W  # noqa: E402
import imageio_ffmpeg  # noqa: E402

src, out, ref = sys.argv[1:4]
subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-nostdin", "-y", "-v", "error", "-ss", "0.000", "-i", src, "-t", "10.000",
                "-ac", "1", "-ar", "24000", "-c:a", "pcm_f32le", out], check=True)
x, sr = W.read_any(out)
r, _ = W.read_any(ref)
k0 = int(0.30 * sr)
best = None
for lag in range(-48, 49):
    a = x[k0 + lag:k0 + lag + len(r)]
    if len(a) < len(r):
        continue
    e = np.sqrt(np.mean((a - r) ** 2)) / np.sqrt(np.mean(r ** 2))
    if best is None or e < best[1]:
        best = (lag, e)
print("work %s: %d samples @ %d; align vs bell_a: lag %+d samples, rel. diff %.2e" % (out, len(x), sr, best[0], best[1]))
