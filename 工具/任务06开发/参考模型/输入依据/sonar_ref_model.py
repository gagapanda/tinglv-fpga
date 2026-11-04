"""Sonar Detective task-06 reference model (numpy only, no RTL code shared).

  python sonar_ref_model.py            -> vectors/*.txt, model_report.txt

Two models of the board-B analysis chain defined in 任务06接口规格.md:
  float  : float64 FIR + numpy FFT, the mathematical definition (V1.1 section 3)
  fixed  : the planned fixed-point datapath (18-bit FIR coefficients, 18-bit decimator
           output, 18-bit window, 24-bit radix-2 FFT with a 1/2 shift per stage and
           round-half-up, power = re^2 + im^2, dB code via integer log2 + LUT)
The fixed model is what the RTL must match bit for bit at the stated interfaces
(decimator output, power per bin, dB code, bars, energy points); the float model gives
the accuracy reference for the error limits.

Input to both: the int16 PCM stream board A sends, with per-block (64 samples) epoch
and non-stationary flags as in link protocol V2 (draft).
"""
import json
import math
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "vectors")

FS_IN = 48000
DECIM = 6
FS = FS_IN // DECIM                 # 8000
NFFT = 512
HOP = 256                           # decimated samples = 32 ms
BLOCK = 64
E_WIN = 480                         # energy window, input samples (10 ms)

# ---------------------------------------------------------------- decimation FIR
FIR_LEN = 131                       # odd -> integer group delay 65 input samples
F_PASS, F_STOP = 3200.0, 4800.0
KAISER_BETA = 7.0


def design_fir():
    n = np.arange(FIR_LEN) - (FIR_LEN - 1) / 2
    fc = (F_PASS + F_STOP) / 2 / FS_IN          # cut-off, cycles/sample
    h = 2 * fc * np.sinc(2 * fc * n) * np.kaiser(FIR_LEN, KAISER_BETA)
    return h / h.sum()                          # unity DC gain


H_FLOAT = design_fir()
COEF_BITS = 18                                  # signed, Q1.17
H_INT = np.round(H_FLOAT * (1 << (COEF_BITS - 1))).astype(np.int64)


def fir_response(h, scale=1.0):
    f = np.linspace(0, FS_IN / 2, 4801)
    w = np.exp(-2j * np.pi * np.outer(f / FS_IN, np.arange(len(h))))
    return f, 20 * np.log10(np.abs(w @ (h / scale)) + 1e-30)


# ---------------------------------------------------------------- window / twiddles
WIN_FLOAT = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(NFFT) / NFFT)   # periodic Hann
WIN_SUM = WIN_FLOAT.sum()                                          # 256
WIN_BITS = 18                                                      # unsigned Q0.18 (1.0 -> 2^18-1)
WIN_INT = np.minimum(np.round(WIN_FLOAT * (1 << WIN_BITS)), (1 << WIN_BITS) - 1).astype(np.int64)
TW_BITS = 18                                                       # signed Q1.17
TW_RE = np.round(np.cos(2 * np.pi * np.arange(NFFT // 2) / NFFT) * ((1 << 17) - 1)).astype(np.int64)
TW_IM = np.round(-np.sin(2 * np.pi * np.arange(NFFT // 2) / NFFT) * ((1 << 17) - 1)).astype(np.int64)
DATA_BITS = 24

# ---------------------------------------------------------------- ranges / display
NARROW_K0 = 12                       # k12..k75, one bin per bar
WIDE_GROUP = 4                       # k0..k255, 4 bins per bar, MAX_POWER
DB_FLOOR = -60.0
DB_CODE_STEP = 0.5                   # dB code: 0 = 0 dBFS, n = -0.5*n dBFS, 255 = <= -127.5
REF_FRAMES_MIN = 8


def round_shift(x, s):
    """Arithmetic shift right by s with round-half-up (add 2^(s-1) then floor)."""
    if s <= 0:
        return x << (-s)
    return (x + (1 << (s - 1))) >> s


def sat(x, bits):
    lo, hi = -(1 << (bits - 1)), (1 << (bits - 1)) - 1
    return max(lo, min(hi, x))


# ---------------------------------------------------------------- stream helpers
class Stream:
    """int16 samples with per-block metadata: epoch (int), nonstat (bool)."""

    def __init__(self, x, epoch, nonstat):
        self.x = np.asarray(x, dtype=np.int64)
        self.epoch = list(epoch)
        self.nonstat = list(nonstat)
        assert len(self.x) == BLOCK * len(self.epoch) == BLOCK * len(self.nonstat)

    def sample_ok(self):
        """per input sample: (epoch, block stationary)"""
        ep = np.repeat(self.epoch, BLOCK)
        st = ~np.repeat(np.array(self.nonstat, dtype=bool), BLOCK)
        return ep, st


def window_valid(ep, st, lo, hi):
    """samples lo..hi inclusive all stationary and one epoch"""
    if lo < 0:
        return False
    return bool(st[lo:hi + 1].all() and (ep[lo:hi + 1] == ep[lo]).all())


# ---------------------------------------------------------------- decimator
def decimate_float(x):
    """y[d] = sum_i h[i] * x[6d - i] / 32768, defined for 6d >= FIR_LEN-1."""
    xs = x / 32768.0
    nd = len(x) // DECIM
    y = np.full(nd, np.nan)
    for d in range(nd):
        n = DECIM * d
        if n - (FIR_LEN - 1) >= 0:
            y[d] = np.dot(H_FLOAT, xs[n - np.arange(FIR_LEN)])
    return y


DEC_BITS = 18                        # decimator output, signed Q1.17


def decimate_fixed(x):
    """accumulate int16 * Q1.17 (Q1.32 sum, 38-bit accumulator), round to Q1.17, saturate"""
    nd = len(x) // DECIM
    y = np.zeros(nd, dtype=np.int64)
    ok = np.zeros(nd, dtype=bool)
    for d in range(nd):
        n = DECIM * d
        if n - (FIR_LEN - 1) >= 0:
            acc = int(np.dot(H_INT, x[n - np.arange(FIR_LEN)]))       # Q1.15 * Q1.17 = Q2.32
            y[d] = sat(round_shift(acc, 15 + 17 - 17), DEC_BITS)      # -> Q1.17
            ok[d] = True
    return y, ok


# ---------------------------------------------------------------- FFT
def fft_fixed(xw):
    """512-point radix-2 DIT, complex 24-bit data, input real Q1.23 (xw, int).
    Each stage: butterfly a +/- b*W with b*W rounded back to 24-bit, then >>1 with
    round-half-up (overall 1/512). Returns (re, im) int arrays = X/512 in Q1.23."""
    n = NFFT
    bits = 9
    idx = np.array([int("{:09b}".format(i)[::-1], 2) for i in range(n)])
    re = [int(v) for v in np.asarray(xw)[idx]]
    im = [0] * n
    half = 1
    while half < n:
        step = n // (2 * half)
        for start in range(0, n, 2 * half):
            for j in range(half):
                wr, wi = int(TW_RE[j * step]), int(TW_IM[j * step])
                a, b = start + j, start + j + half
                br = round_shift(re[b] * wr - im[b] * wi, 17)
                bi = round_shift(re[b] * wi + im[b] * wr, 17)
                ar, ai = re[a], im[a]
                re[a] = sat(round_shift(ar + br, 1), DATA_BITS)
                im[a] = sat(round_shift(ai + bi, 1), DATA_BITS)
                re[b] = sat(round_shift(ar - br, 1), DATA_BITS)
                im[b] = sat(round_shift(ai - bi, 1), DATA_BITS)
        half *= 2
    return np.array(re, dtype=np.int64), np.array(im, dtype=np.int64)


# p[k] = a[k]^2, a[k] = 2|X[k]|/sum(w) (DC: |X|/sum(w)), x in FS units. With the fixed FFT
# giving Xs = X/512 in Q1.23 (and the window Q0.18 applied to Q1.17 data -> Q1.23):
# a = 2 * 512 * |Xs| / 256 / 2^23 = 4 |Xs| / 2^23, so p = 16 * P / 2^46, P = re^2 + im^2.
def power_float(y_win):
    X = np.fft.fft(y_win * WIN_FLOAT)[:NFFT // 2]
    a = 2 * np.abs(X) / WIN_SUM
    a[0] = np.abs(X[0]) / WIN_SUM
    return a ** 2


def db_code_from_power(p):
    """dB code for linear p (FS-referenced power): code = round(-2 * 10log10(p)), 0..255."""
    with np.errstate(divide="ignore"):
        db = 10 * np.log10(np.maximum(p, 1e-30))
    return np.clip(np.round(-db / DB_CODE_STEP), 0, 255).astype(np.int64)


# integer dB code from P (fixed model): 10log10(16 P / 2^46) = 10log10(P) - 126.43 dB.
# HW: e = msb index of P, m = next 8 bits -> log2(P) ~ e + LUT8[m]/256;
# code = round(2 * (126.4296 - 3.0103 * log2(P))) clipped to 0..255; P = 0 -> 255.
LOG2_LUT = np.array([round(256 * math.log2(1 + m / 256 + 1 / 512)) for m in range(256)], dtype=np.int64)
DB_OFFSET_X2 = round(2 * 10 * math.log10(2 ** 46 / 16) * 256)          # Q8 in half-dB units
K_X2 = round(2 * 10 * math.log10(2) * 256)                              # 6.0206 * 256


def db_code_fixed(P):
    out = []
    for v in P:
        v = int(v)
        if v <= 0:
            out.append(255)
            continue
        e = v.bit_length() - 1
        m = ((v << 8) >> e) & 0xFF if e < 8 else (v >> (e - 8)) & 0xFF
        log2_q8 = (e << 8) + int(LOG2_LUT[m])                           # log2(P) * 256
        code_q8 = DB_OFFSET_X2 - ((K_X2 * log2_q8) >> 8)
        code = (code_q8 + 128) >> 8
        out.append(max(0, min(255, code)))
    return np.array(out, dtype=np.int64)


def bars(pk, rng):
    """64 bars from 256 per-bin values (linear power or P); MAX over groups."""
    if rng == "narrow":
        return pk[NARROW_K0:NARROW_K0 + 64]
    return pk.reshape(64, WIDE_GROUP).max(axis=1)


# ---------------------------------------------------------------- analysis of a stream
def analyse(stream, rng):
    x = stream.x
    ep, st = stream.sample_ok()
    yf = decimate_float(x)
    yi, yok = decimate_fixed(x)
    frames = []
    nd = len(yi)
    for s in range(0, nd - NFFT + 1, HOP):
        d_lo, d_hi = s, s + NFFT - 1
        in_lo, in_hi = DECIM * d_lo - (FIR_LEN - 1), DECIM * d_hi
        valid = bool(yok[d_lo]) and window_valid(ep, st, in_lo, in_hi)
        pf = power_float(yf[d_lo:d_hi + 1]) if yok[d_lo] else np.zeros(NFFT // 2)
        xw = [round_shift(int(yi[d]) * int(WIN_INT[d - d_lo]), 12) for d in range(d_lo, d_hi + 1)]  # Q1.17*Q0.18 -> Q1.23
        xw = [sat(v, DATA_BITS) for v in xw]
        re, im = fft_fixed(xw)
        P = (re * re + im * im)[:NFFT // 2]                         # bins k0..k255
        P_dc_fix = P.copy()
        P_dc_fix[0] = P[0] // 4                                     # DC: a = |X|/sum(w), not 2|X|/sum(w)
        code_f = db_code_from_power(bars(pf, rng))
        code_i = db_code_fixed(bars(P_dc_fix, rng))
        peak_k_i = int(np.argmax(P_dc_fix[NARROW_K0:NARROW_K0 + 64]) + NARROW_K0) if rng == "narrow" \
            else int(np.argmax(P_dc_fix[1:]) + 1)
        frames.append(dict(start_dec=d_lo, in_first=in_lo, in_last=in_hi, valid=valid,
                           epoch=int(ep[in_hi]), code_float=code_f.tolist(), code_fixed=code_i.tolist(),
                           peak_k=peak_k_i, P=P_dc_fix, pf=pf))
    return yf, yi, yok, frames


def energy(stream):
    x = stream.x
    ep, st = stream.sample_ok()
    pts = []
    for q in range(len(x) // E_WIN):
        lo, hi = q * E_WIN, q * E_WIN + E_WIN - 1
        seg = x[lo:hi + 1]
        ss = int(np.dot(seg, seg))                                  # <= 480 * 2^30, 39 bits
        ms_float = ss / E_WIN / 2 ** 30
        rms_q15 = min(32767, int(math.isqrt(ss // E_WIN)))          # floor(sqrt(mean(x^2))) in Q1.15
        pts.append(dict(index=q, first=lo, valid=window_valid(ep, st, lo, hi), epoch=int(ep[lo]),
                        sumsq=ss, rms_q15=rms_q15, rms_float=math.sqrt(ms_float)))
    return pts


def reference(frames, rng, nmin=REF_FRAMES_MIN):
    """V1.1: average linear p per bin over valid frames, then group MAX, then dB.
    fixed: sum P over frames (P < 2^46, 128 frames -> 53-bit accumulator), divide by n."""
    use = [f for f in frames if f["valid"]]
    if len(use) < nmin:
        return None
    n = len(use)
    acc = sum(f["P"] for f in use)
    Pavg = acc // n
    pavg = sum(f["pf"] for f in use) / n
    return dict(n=n, code_fixed=db_code_fixed(bars(Pavg, rng)).tolist(),
                code_float=db_code_from_power(bars(pavg, rng)).tolist())


# ---------------------------------------------------------------- test sources (A side)
AMP_SINGLE = 0.07                    # RMS, FS units
AMP_PAIR = 0.05
HARM_MAX_HZ = 3200.0                 # A synthesis cap = trusted FIR passband


def model_wave(kind, f0, n, rms, phase=0.0, t0=0):
    t = (np.arange(n) + t0) / FS_IN
    if kind == "sine":
        hs = [(1, 1.0)]
    else:
        hs = []
        k = 1
        while k * f0 <= HARM_MAX_HZ:
            if kind == "triangle" and k % 2:
                hs.append((k, (-1) ** ((k - 1) // 2) / k ** 2))
            elif kind == "square" and k % 2:
                hs.append((k, 1.0 / k))
            elif kind == "saw":
                hs.append((k, (-1) ** (k + 1) / k))
            k += 1
    w = sum(a * np.sin(2 * np.pi * k * f0 * t + k * phase) for k, a in hs)
    norm = math.sqrt(sum(a * a for _, a in hs) / 2)
    return w / norm * rms, hs


def to_int16(v):
    return np.clip(np.round(v * 32768), -32768, 32767).astype(np.int64)


def case_streams():
    cases = {}
    nblk = 240                                   # 0.32 s per case
    n = nblk * BLOCK
    # 1. non-integer-bin sine (narrow range): 523 Hz = bin 33.47; also on-bin 500 Hz = bin 32
    for name, f in (("sine523", 523.0), ("sine500", 500.0)):
        v, _ = model_wave("sine", f, n, AMP_SINGLE)
        cases[name] = dict(stream=Stream(to_int16(v), [1] * nblk, [False] * nblk), rng="narrow",
                           note="sine %.0f Hz, 0.07 FS RMS" % f, f=[f])
    # 2. four synthetic sources at 523 Hz (wide range)
    for kind in ("sine", "triangle", "square", "saw"):
        v, hs = model_wave(kind, 523.0, n, AMP_SINGLE)
        cases["wide_" + kind] = dict(stream=Stream(to_int16(v), [1] * nblk, [False] * nblk), rng="wide",
                                     note="%s 523 Hz band-limited to %.0f Hz (%d harmonics), 0.07 FS RMS"
                                          % (kind, HARM_MAX_HZ, len(hs)), f=[k * 523.0 for k, _ in hs])
    # 3. two-tone beats 440 + 443 Hz (3 Hz) and 440 + 460 Hz (20 Hz), 0.05 FS RMS each
    for name, f2 in (("beat3", 443.0), ("beat20", 460.0)):
        v1, _ = model_wave("sine", 440.0, n, AMP_PAIR)
        v2, _ = model_wave("sine", f2, n, AMP_PAIR)
        cases[name] = dict(stream=Stream(to_int16(v1 + v2), [1] * nblk, [False] * nblk), rng="narrow",
                           note="440 Hz + %.0f Hz, 0.05 FS RMS each" % f2, f=[440.0, f2])
    # 4. silence
    cases["silence"] = dict(stream=Stream(np.zeros(n, dtype=np.int64), [1] * nblk, [False] * nblk),
                            rng="narrow", note="all-zero samples", f=[])
    # 5. source switch: 440 sine -> 523 square at block 120, A marks blocks 119..121
    #    non-stationary (ramp) and increments the epoch at block 120
    v1, _ = model_wave("sine", 440.0, n, AMP_SINGLE)
    v2, _ = model_wave("square", 523.0, n, AMP_SINGLE)
    g = np.ones(n)
    s0, s1 = 119 * BLOCK, 122 * BLOCK
    ramp = np.clip((np.arange(n) - s0) / (s1 - s0), 0, 1)
    v = v1 * (1 - ramp) + v2 * ramp
    ep = [1] * 120 + [2] * 120
    ns = [False] * nblk
    for b in (119, 120, 121):
        ns[b] = True
    cases["switch"] = dict(stream=Stream(to_int16(v), ep, ns), rng="wide",
                           note="sine 440 -> square 523, 3-block ramp at blocks 119-121 (non-stationary),"
                                " epoch 1 -> 2 at block 120", f=[440.0, 523.0])
    return cases


# ---------------------------------------------------------------- run
def main():
    os.makedirs(OUT, exist_ok=True)
    rep = []
    # FIR report
    f, mag = fir_response(H_INT.astype(float), 1 << 17)
    pb = mag[f <= F_PASS]
    sb = mag[f >= F_STOP]
    rep.append("decimation FIR: %d taps, Kaiser beta %.1f, coefficients %d-bit (sum %d, 2^17 = %d)"
               % (FIR_LEN, KAISER_BETA, COEF_BITS, int(H_INT.sum()), 1 << 17))
    rep.append("  passband 0-%.0f Hz ripple %+.4f/%+.4f dB; stopband >= %.0f Hz attenuation %.1f dB; "
               "at 3600 Hz %.2f dB, 4000 Hz %.2f dB"
               % (F_PASS, pb.max(), pb.min(), F_STOP, -sb.max(),
                  mag[np.argmin(abs(f - 3600))], mag[np.argmin(abs(f - 4000))]))
    rep.append("  group delay %d input samples (%.3f ms); FIR history %d input samples (%.2f blocks)"
               % ((FIR_LEN - 1) // 2, (FIR_LEN - 1) / 2 / FS_IN * 1000, FIR_LEN, FIR_LEN / BLOCK))
    with open(os.path.join(OUT, "fir_coef_q17.txt"), "w") as fh:
        fh.write("# %d taps, signed Q1.17, symmetric, h[i] for i = 0..%d\n" % (FIR_LEN, FIR_LEN - 1))
        for c in H_INT:
            fh.write("%d\n" % c)
    with open(os.path.join(OUT, "window_q18.txt"), "w") as fh:
        fh.write("# periodic Hann, 512 points, unsigned Q0.18 (min(round(w*2^18), 2^18-1))\n")
        for c in WIN_INT:
            fh.write("%d\n" % c)
    with open(os.path.join(OUT, "twiddle_q17.txt"), "w") as fh:
        fh.write("# W^j = exp(-2 pi i j / 512), j = 0..255: re im, signed Q1.17 (scale 2^17-1)\n")
        for a, b in zip(TW_RE, TW_IM):
            fh.write("%d %d\n" % (a, b))
    with open(os.path.join(OUT, "log2_lut.txt"), "w") as fh:
        fh.write("# LOG2_LUT[m] = round(256*log2(1 + m/256 + 1/512)), m = 0..255; DB_OFFSET_X2 = %d, K_X2 = %d\n"
                 % (DB_OFFSET_X2, K_X2))
        for c in LOG2_LUT:
            fh.write("%d\n" % c)

    summary = {}
    worst = dict(bar_hi=0.0, bar_lo=0.0, dec=0.0, energy=0)
    for name, c in case_streams().items():
        st = c["stream"]
        yf, yi, yok, frames = analyse(st, c["rng"])
        pts = energy(st)
        ref = reference(frames, c["rng"])
        # ---- vectors
        with open(os.path.join(OUT, name + "_pcm.txt"), "w") as fh:
            fh.write("# %s\n# per line: block epoch nonstat then 64 int16 samples\n" % c["note"])
            for b in range(len(st.epoch)):
                seg = st.x[b * BLOCK:(b + 1) * BLOCK]
                fh.write("%d %d %d %s\n" % (b, st.epoch[b], int(st.nonstat[b]), " ".join(str(int(v)) for v in seg)))
        with open(os.path.join(OUT, name + "_dec.txt"), "w") as fh:
            fh.write("# decimated output, signed Q1.17, d (input index 6d) value; only defined d\n")
            for d in range(len(yi)):
                if yok[d]:
                    fh.write("%d %d\n" % (d, int(yi[d])))
        with open(os.path.join(OUT, name + "_bars.txt"), "w") as fh:
            fh.write("# range %s; per frame: start_dec in_first in_last valid epoch peak_k, then 64 dB codes"
                     " (0.5 dB/step below 0 dBFS, fixed model = required RTL output)\n" % c["rng"])
            for fr in frames:
                fh.write("%d %d %d %d %d %d %s\n" % (fr["start_dec"], fr["in_first"], fr["in_last"], int(fr["valid"]),
                                                    fr["epoch"], fr["peak_k"], " ".join(map(str, fr["code_fixed"]))))
        with open(os.path.join(OUT, name + "_energy.txt"), "w") as fh:
            fh.write("# per 480-sample point: index first valid epoch sumsq rms_q15\n")
            for p in pts:
                fh.write("%d %d %d %d %d %d\n" % (p["index"], p["first"], int(p["valid"]), p["epoch"], p["sumsq"], p["rms_q15"]))
        if ref:
            with open(os.path.join(OUT, name + "_ref.txt"), "w") as fh:
                fh.write("# reference: %d valid frames, linear average then group MAX then dB code\n%s\n"
                         % (ref["n"], " ".join(map(str, ref["code_fixed"]))))
        # ---- accuracy of the fixed model vs float definition
        dmax = 0.0
        for d in range(len(yi)):
            if yok[d]:
                dmax = max(dmax, abs(yi[d] / 2 ** 17 - yf[d]) * 2 ** 17)
        worst["dec"] = max(worst["dec"], dmax)
        hi = lo = 0.0
        for fr in frames:
            if not fr["valid"]:
                continue
            for cf, ci in zip(fr["code_float"], fr["code_fixed"]):
                dd = abs(cf - ci) * DB_CODE_STEP
                if cf * DB_CODE_STEP <= 50:
                    hi = max(hi, dd)
                elif cf * DB_CODE_STEP <= 60:
                    lo = max(lo, dd)
        worst["bar_hi"] = max(worst["bar_hi"], hi)
        worst["bar_lo"] = max(worst["bar_lo"], lo)
        ed = max(abs(p["rms_q15"] - p["rms_float"] * 32768) for p in pts)
        worst["energy"] = max(worst["energy"], ed)
        # ---- per-case facts
        vf = [fr for fr in frames if fr["valid"]]
        top = None
        if vf:
            fr = vf[len(vf) // 2]
            codes = fr["code_fixed"]
            order = np.argsort(codes)[:6]
            top = [(int(i), -codes[i] * DB_CODE_STEP) for i in order]
        rep.append("")
        rep.append("[%s] %s, range %s" % (name, c["note"], c["rng"]))
        rep.append("  frames %d (valid %d), energy points %d (valid %d), reference %s"
                   % (len(frames), len(vf), len(pts), sum(p["valid"] for p in pts),
                      "%d frames" % ref["n"] if ref else "not captured (< %d valid frames)" % REF_FRAMES_MIN))
        if top:
            rep.append("  middle valid frame, 6 highest bars (bar, dBFS): %s; peak bin k=%d (%.3f Hz)"
                       % (", ".join("%d:%.1f" % t for t in top), fr["peak_k"], fr["peak_k"] * FS / NFFT))
        rep.append("  fixed vs float: decimator max |err| %.2f LSB(Q1.17); bar code max diff %.1f dB (>-50 dBFS), %.1f dB (-50..-60)"
                   % (dmax, hi, lo))
        er = [p["rms_q15"] for p in pts if p["valid"]]
        if er:
            rep.append("  energy rms_q15 valid range %d..%d (float rms %.4f..%.4f FS)"
                       % (min(er), max(er), min(p["rms_float"] for p in pts if p["valid"]),
                          max(p["rms_float"] for p in pts if p["valid"])))
        inv = [fr for fr in frames if not fr["valid"]]
        if name == "switch":
            rep.append("  invalid frames (input range overlapping blocks 119-121 or crossing the epoch change): %s"
                       % [(fr["in_first"] // BLOCK, fr["in_last"] // BLOCK) for fr in inv])
            rep.append("  invalid energy points: %s" % [p["index"] for p in pts if not p["valid"]])
        summary[name] = dict(note=c["note"], rng=c["rng"], frames=len(frames), valid_frames=len(vf),
                             energy_points=len(pts), valid_points=sum(p["valid"] for p in pts),
                             ref_frames=ref["n"] if ref else 0)

    rep.append("")
    rep.append("WORST CASE fixed vs float over all cases: decimator %.2f LSB, bars %.1f dB (> -50 dBFS), %.1f dB (-50..-60 dBFS),"
               " energy rms %.2f LSB(Q1.15)" % (worst["dec"], worst["bar_hi"], worst["bar_lo"], worst["energy"]))
    # theory reference values
    a = AMP_SINGLE * math.sqrt(2)
    rep.append("theory: 0.07 FS RMS sine peak amplitude %.4f FS = %.2f dBFS; Hann scalloping up to -1.42 dB"
               " -> on-bin bar %.2f dBFS, half-bin worst %.2f dBFS" % (a, 20 * math.log10(a), 20 * math.log10(a),
                                                                     20 * math.log10(a) - 1.42))
    rep.append("theory: 16-bit quantisation noise per bin (white, Hann, 512) ~ %.1f dBFS"
               % (20 * math.log10(2 * (2 ** -15 / math.sqrt(12)) * math.sqrt(192) / 256)))
    with open(os.path.join(HERE, "model_report.txt"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(rep) + "\n")
    with open(os.path.join(OUT, "cases.json"), "w") as fh:
        json.dump(summary, fh, indent=1)
    print("\n".join(rep))


if __name__ == "__main__":
    main()
