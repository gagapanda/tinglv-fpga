"""共用 WAV 读写与谱测量（编钟降噪 2026-11-02，Claude）。只用 numpy。"""
import hashlib
import struct
import wave

import numpy as np


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def read_any(p):
    """返回 (mono float64, sr)。支持 16-bit PCM 与 32/64-bit float（含 WAVE_FORMAT_EXTENSIBLE）。"""
    b = open(p, "rb").read()
    i, tag, data = 12, None, None
    while i + 8 <= len(b):
        cid, sz = b[i:i + 4], struct.unpack("<I", b[i + 4:i + 8])[0]
        if cid == b"fmt ":
            tag, ch, sr, _, _, bits = struct.unpack("<HHIIHH", b[i + 8:i + 24])
            if tag == 0xFFFE:
                tag = struct.unpack("<H", b[i + 32:i + 34])[0]
        if cid == b"data":
            data = b[i + 8:i + 8 + sz]
            break
        i += 8 + sz + (sz & 1)
    if tag == 3:
        x = np.frombuffer(data, dtype="<f4" if bits == 32 else "<f8").astype(np.float64)
    elif tag == 1 and bits == 16:
        x = np.frombuffer(data[:len(data) // 2 * 2], dtype="<i2").astype(np.float64) / 32768.0
    else:
        raise SystemExit("unsupported wav %s" % p)
    x = x[:len(x) // ch * ch]
    return x.reshape(-1, ch).mean(axis=1), sr


def write_f32(p, x, sr):
    x = np.asarray(x, dtype="<f4")
    hdr = (b"RIFF" + struct.pack("<I", 36 + 4 * len(x)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 3, 1, sr, 4 * sr, 4, 32) +
           b"data" + struct.pack("<I", 4 * len(x)))
    open(p, "wb").write(hdr + x.tobytes())


def write_i16(p, x, sr):
    pcm = np.clip(np.round(np.asarray(x) * 32767), -32768, 32767).astype("<i2")
    w = wave.open(p, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(pcm.tobytes()); w.close()


def db(v):
    return 20 * np.log10(np.maximum(v, 1e-12))


def band_rms(x, sr, f1, f2, n=4096):
    """x 段内 f1..f2 Hz 的带内 RMS（Hann 加窗帧平均功率谱积分，Parseval 归一化到时域 RMS）。"""
    if len(x) < n:
        n = 1 << int(np.log2(len(x)))
    w = np.hanning(n)
    hop = n // 2
    P = []
    for s in range(0, len(x) - n + 1, hop):
        X = np.fft.rfft(x[s:s + n] * w)
        P.append(np.abs(X) ** 2)
    P = np.mean(P, axis=0)
    f = np.fft.rfftfreq(n, 1 / sr)
    m = (f >= f1) & (f < f2)
    # 单边谱：sum|X|^2 * 2 / (N * sum w^2) ≈ mean(x^2)
    return float(np.sqrt(2 * P[m].sum() / (n * (w ** 2).sum())))


def main_peak(x, sr, t0=0.1, fmin=100, fmax=3200):
    seg = x[int(t0 * sr):]
    n = 1 << int(np.ceil(np.log2(len(seg)))) * 1
    S = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n * 4))
    f = np.fft.rfftfreq(n * 4, 1 / sr)
    m = (f >= fmin) & (f <= fmax)
    k = np.argmax(S * m)
    # 抛物线插值
    a, b_, c = np.log(S[k - 1:k + 2] + 1e-20)
    d = 0.5 * (a - c) / (a - 2 * b_ + c)
    fk = f[k] + d * (f[1] - f[0])
    return float(fk), S, f


def comp_level(S, f, fc, tol=4.0, ref=None):
    m = (f > fc - tol) & (f < fc + tol)
    return float(db(S[m].max() / (ref if ref else 1.0)))
