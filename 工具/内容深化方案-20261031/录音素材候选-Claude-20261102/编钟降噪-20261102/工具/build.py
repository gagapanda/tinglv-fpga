"""编钟-A 降噪候选（2026-11-02，Claude）。
  python3 -I build.py WORK_0to10s_24k.wav OUT_DIR MAKE_CLIP.py
WORK：prep.py 产生的 24 kHz 单声道 float（源 0–10 s，与 定稿候选/_中间/bell_a.wav 样点对齐，0.30 s 处 lag 0）。
共同链路：2 阶高通 200 Hz（沿用 编钟-A，不作为新措施）-> [新：降噪 -> 起音保留 -> (可选)高频架] -> 截 0.335 s 起 L s -> 余弦淡出 ->
make_clip.py --peak-only --peak -1（峰值归一化，不限幅，16 ms 首尾斜坡，TPDF 抖动，16-bit）。
降噪：STFT 2048 点（85 ms，11.7 Hz/bin）Hann，hop 256；噪声谱 = 源 0.00–0.345 s（击前纯底噪，击打起点 0.414 s）各帧平均功率谱，
频向 3 bin 平滑；增益 = 判决引导（decision-directed, a=0.98）Wiener 增益，频向 5 bin 平滑，过减系数 alpha，
增益下限 gmin（谱底，防"音乐噪声"）；
分音保护：击后 0.40–1.40 s 平均功率高出噪声谱 >= 6 dB 的 bin（左右各扩 1 bin）增益下限 -1 dB。
起音保留：85 ms 帧会把击打起音抹钝并在击前产生几 ms 预回声，所以在击打起点（源 0.414 s，自动检测）前后
直接用未降噪信号（-3..+25 ms），-10..-3 ms 与 +25..+60 ms 用升余弦过渡。
截取起点 0.335 s（编钟-A 是 0.30 s，实测击前 110 ms；改为约 75 ms，满足 <= 80 ms 击前）。
截取在降噪之后，截取点之前的历史让增益估计在击打前已收敛。"""
import json
import math
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
import wavio as W  # noqa: E402

N_FFT, HOP = 2048, 256
NOISE_T = (0.0, 0.345)
PROT_T = (0.40, 1.40)
CUT0 = 0.335
PROTECT_DB = 6.0
FSMOOTH = 5


def highpass2(x, sr, fc):
    w = math.tan(math.pi * fc / sr); q = 1 / math.sqrt(2)
    n = 1 / (1 + w / q + w * w)
    b0, b1, b2 = n, -2 * n, n
    a1, a2 = 2 * (w * w - 1) * n, (1 - w / q + w * w) * n
    return biquad(x, b0, b1, b2, a1, a2)


def biquad(x, b0, b1, b2, a1, a2):
    y = np.zeros_like(x); x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def high_shelf(x, sr, f0, gain_db, S=1.0):
    """RBJ cookbook high-shelf。"""
    A = 10 ** (gain_db / 40); w0 = 2 * math.pi * f0 / sr
    alpha = math.sin(w0) / 2 * math.sqrt((A + 1 / A) * (1 / S - 1) + 2)
    c = math.cos(w0); sa = 2 * math.sqrt(A) * alpha
    b0 = A * ((A + 1) + (A - 1) * c + sa); b1 = -2 * A * ((A - 1) + (A + 1) * c); b2 = A * ((A + 1) + (A - 1) * c - sa)
    a0 = (A + 1) - (A - 1) * c + sa; a1 = 2 * ((A - 1) - (A + 1) * c); a2 = (A + 1) - (A - 1) * c - sa
    return biquad(x, b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)


def shelf_response(sr, f0, gain_db, freqs, S=1.0):
    A = 10 ** (gain_db / 40); w0 = 2 * math.pi * f0 / sr
    alpha = math.sin(w0) / 2 * math.sqrt((A + 1 / A) * (1 / S - 1) + 2)
    c = math.cos(w0); sa = 2 * math.sqrt(A) * alpha
    b = [A * ((A + 1) + (A - 1) * c + sa), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - sa)]
    a = [(A + 1) - (A - 1) * c + sa, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - sa]
    z = np.exp(-1j * 2 * np.pi * np.asarray(freqs) / sr)
    h = (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)
    return 20 * np.log10(np.abs(h))


def denoise(x, sr, alpha, gmin_db, a_dd=0.98, protect_db=None, prot_mask=None, fsmooth=FSMOOTH):
    w = np.hanning(N_FFT)
    pad = np.concatenate([np.zeros(N_FFT), x, np.zeros(N_FFT)])
    nfr = (len(pad) - N_FFT) // HOP + 1
    X = np.array([np.fft.rfft(pad[i * HOP:i * HOP + N_FFT] * w) for i in range(nfr)])
    P = np.abs(X) ** 2
    t_c = (np.arange(nfr) * HOP + N_FFT / 2 - N_FFT) / sr       # frame centre time in x
    t_s = (np.arange(nfr) * HOP - N_FFT) / sr                   # frame start
    sel = (t_s >= NOISE_T[0]) & (t_s + N_FFT / sr <= NOISE_T[1])
    Nz = P[sel].mean(axis=0)
    Nz = np.convolve(np.r_[Nz[0], Nz, Nz[-1]], np.ones(3) / 3, mode="valid")
    # 分音保护：击后 0.40–1.40 s 平均功率高出噪声谱 >= protect_db 的 bin（钟的稳定分音），增益下限抬到 -1 dB，
    # 这些窄 bin 里的底噪被分音本身掩蔽；其余 bin 照常降噪。
    prot = np.zeros(P.shape[1], bool)
    if prot_mask is not None:
        prot = prot_mask
    elif protect_db is not None:
        f = np.fft.rfftfreq(N_FFT, 1 / sr)
        bs = (t_s >= PROT_T[0]) & (t_s + N_FFT / sr <= PROT_T[1])
        prot = (10 * np.log10(P[bs].mean(axis=0) / Nz) >= protect_db) & (f >= 150)
        prot = prot | np.r_[False, prot[:-1]] | np.r_[prot[1:], False]          # 左右各扩 1 bin（Hann 主瓣）
        denoise.protected_hz = [round(float(v), 1) for v in f[prot]]
    denoise.prot_mask = prot
    Nz = alpha * Nz
    gmin = np.where(prot, 10 ** (-1 / 20), 10 ** (gmin_db / 20))
    G = np.ones_like(P)
    prev = np.zeros(P.shape[1])
    for i in range(nfr):
        gam = P[i] / Nz
        xi = a_dd * prev + (1 - a_dd) * np.maximum(gam - 1, 0)
        xi = np.maximum(xi, 1e-4)
        g = xi / (1 + xi)
        prev = (np.maximum(g, gmin) ** 2) * gam
        if fsmooth > 1:                                   # 增益频向平滑（5 bin ≈ 59 Hz），压低孤立时频亮点（"水声"）；
            h = fsmooth // 2                              # 分音保护 bin 不参与平滑，保持原 Wiener 增益
            gsm = np.convolve(np.r_[[g[0]] * h, g, [g[-1]] * h], np.ones(fsmooth) / fsmooth, mode="valid")
            g = np.where(prot, g, gsm)
        G[i] = np.maximum(g, gmin)
    Y = X * G
    out = np.zeros(len(pad)); norm = np.zeros(len(pad))
    for i in range(nfr):
        out[i * HOP:i * HOP + N_FFT] += np.fft.irfft(Y[i], N_FFT) * w
        norm[i * HOP:i * HOP + N_FFT] += w * w
    out = out / np.maximum(norm, 1e-9)
    return out[N_FFT:N_FFT + len(x)], int(sel.sum())


def find_onset(x, sr, after=0.35, k=10.0):
    """第一个 2 ms 窗 RMS 超过噪声段（NOISE_T）RMS k 倍的时刻。"""
    nr = np.sqrt(np.mean(x[int(NOISE_T[0] * sr):int(NOISE_T[1] * sr)] ** 2))
    h = int(0.002 * sr)
    for i in range(int(after * sr), len(x) - h, h):
        if np.sqrt(np.mean(x[i:i + h] ** 2)) > k * nr:
            return i / sr
    raise SystemExit("no onset")


def keep_attack(orig, proc, sr, t_on, pre=(0.010, 0.003), post=(0.025, 0.060)):
    t = np.arange(len(orig)) / sr - t_on
    m = np.zeros(len(orig))
    up = (t >= -pre[0]) & (t < -pre[1])
    m[up] = 0.5 - 0.5 * np.cos(np.pi * (t[up] + pre[0]) / (pre[0] - pre[1]))
    m[(t >= -pre[1]) & (t < post[0])] = 1.0
    dn = (t >= post[0]) & (t < post[1])
    m[dn] = 0.5 + 0.5 * np.cos(np.pi * (t[dn] - post[0]) / (post[1] - post[0]))
    return proc + m * (orig - proc)


def fade(x, sr, t0, t1):
    t = np.arange(len(x)) / sr
    return x * np.where(t < t0, 1.0, 0.5 * (1 + np.cos(np.pi * np.clip((t - t0) / (t1 - t0), 0, 1))))


CANDS = [
    # name, alpha, gmin_db, shelf(f0, dB) or None, length, fade（三者均开分音保护 PROTECT_DB）
    ("编钟-A-降噪1-适度", 1.0, -12.0, None, 5.0, (3.0, 5.0)),
    ("编钟-A-降噪2-适度加高频架", 1.0, -12.0, (3000.0, -8.0), 5.0, (3.0, 5.0)),
    ("编钟-A-降噪3-较强加高频架", 1.5, -15.0, (3000.0, -8.0), 5.0, (3.0, 5.0)),
]


def main():
    work, out_dir, make = sys.argv[1:4]
    x, sr = W.read_any(work)
    tmp = os.path.join(out_dir, "_中间")
    os.makedirs(tmp, exist_ok=True)
    hp = highpass2(x, sr, 200.0)
    t_on = find_onset(hp, sr)
    print("strike onset in source: %.3f s -> pre-roll in clip %.0f ms" % (t_on, (t_on - CUT0) * 1000))
    meta = {}
    for name, alpha, gmin_db, shelf, L, fd in CANDS:
        y, nfrm = denoise(hp, sr, alpha, gmin_db, 0.98, PROTECT_DB)
        y = keep_attack(hp, y, sr, t_on)
        if shelf:
            y = high_shelf(y, sr, shelf[0], shelf[1])
        k0 = int(round(CUT0 * sr))
        y = fade(y[k0:k0 + int(L * sr)], sr, *fd)
        f32 = os.path.join(tmp, name + "-pre_make_clip.wav")
        W.write_f32(f32, y, sr)
        dst = os.path.join(out_dir, name + ".wav")
        r = subprocess.run([sys.executable, "-I", make, f32, dst, "--peak-only", "--peak", "-1"], capture_output=True, text=True)
        if r.returncode:
            sys.exit("make_clip failed: %s %s" % (r.stdout, r.stderr))
        meta[name] = dict(source="ear0 soundid 36379 jiaoying CC BY 3.0 CN (page preview mp3, decoded; work file = src 0-10 s @24 kHz)",
                          highpass="2nd-order 200 Hz (unchanged from 编钟-A)",
                          denoise=dict(method="STFT decision-directed Wiener", n_fft=N_FFT, hop=HOP, window="hann",
                                       noise_profile_s=list(NOISE_T), noise_frames=nfrm, alpha=alpha, dd_a=0.98, gain_floor_db=gmin_db, gain_freq_smooth_bins=FSMOOTH,
                                       partial_protect=dict(window_s=list(PROT_T), threshold_db=PROTECT_DB, floor_db=-1.0,
                                                            bins_hz=denoise.protected_hz)),
                          attack_keep=dict(onset_src_s=round(t_on, 3), unprocessed_from_ms=-3, to_ms=25,
                                           ramps_ms=[[-10, -3], [25, 60]]),
                          high_shelf=(dict(type="RBJ high-shelf S=1", f0_hz=shelf[0], gain_db=shelf[1],
                                           response_db={str(f): round(float(v), 2) for f, v in
                                                        zip((392.7, 1289, 2051, 3000, 5000, 8000),
                                                            shelf_response(sr, shelf[0], shelf[1], (392.7, 1289, 2051, 3000, 5000, 8000)))})
                                      if shelf else None),
                          cut=dict(start_s=CUT0, len_s=L), fade=dict(type="cosine", t0=fd[0], t1=fd[1]),
                          make_clip=r.stdout.strip(), sha256=W.sha(dst))
        print(name, meta[name]["sha256"][:16], r.stdout.strip()[-60:])
    json.dump(meta, open(os.path.join(out_dir, "清单.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
