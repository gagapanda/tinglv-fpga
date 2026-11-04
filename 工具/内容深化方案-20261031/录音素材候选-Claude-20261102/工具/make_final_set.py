"""四件中国乐器定稿候选（2026-11-02，Claude）：合并 Claude 与 Codex 两套候选，统一电平口径，生成试听合辑。
  python3 -I make_final_set.py      -> ../定稿候选/（候选 WAV、仅电脑试听合辑、清单.json）
只读：中间解码/（Claude 已解码的源）、../录音素材补查-Codex-20261102/试听候选/（Codex 成品）。
电平：全部 make_clip.py --peak-only --peak -1（峰值归一化到 -1 dBFS，不压缩、不限幅）。理由：A 板录音路径输出约 clip16 / 2 x 表增益
（录音表最大 +6 dB = 文件本身电平），峰值 -1 dBFS 是不削波前提下能给的最大响度。
处理（全部离线，写进清单）：
  竹笛-A   Codex 成品原样（xserra 162092 HQ 预览 21.32 s 起 4.96 s，asetrate 23724 降约 20 音分）
  二胡-A   Berklee BISA "Shaanxi Banzi (G)" 乐句收尾 G4：17.32 s 起 2.10 s，asetrate 23751（降约 18 音分，原段揉弦中位约 +18 c）
  二胡-B   Codex 成品原样（irzirgpznj 477169 CC0 练习录音 1.10 s，升约 9 音分）
  古筝-A   Pufermufin 396868 CC0：24.13 s 起 2.20 s（拨弦前有静音），不移调
  编钟-A   耳聆网 36379 CC BY 3.0 CN：第一击 0.30 s 起 5.0 s，2 阶高通 200 Hz（底噪 <300 Hz 部分，基音 392.7 不受影响），
           3.0 s 起 2.0 s 余弦淡出（底噪随钟声一起收），不移调
  编钟-B   Codex 成品原样（wizonce9 仿曾侯乙编钟采样 g1 前 5.5 s，许可表述不一致）
"""
import hashlib
import json
import math
import os
import struct
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.normpath(os.path.join(HERE, ".."))
CX = os.path.normpath(os.path.join(BASE, "..", "录音素材补查-Codex-20261102", "试听候选"))
MAKE = os.path.normpath(os.path.join(BASE, "..", "..", "任务11-S8-候选e21", "工具", "make_clip.py"))
OUT = os.path.join(BASE, "定稿候选")
TMP = os.path.join(OUT, "_中间")


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def ffmpeg():
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def read_any(p):
    b = open(p, "rb").read()
    i = 12
    while i < len(b):
        cid, sz = b[i:i + 4], struct.unpack("<I", b[i + 4:i + 8])[0]
        if cid == b"fmt ":
            tag, ch, sr, _, _, bits = struct.unpack("<HHIIHH", b[i + 8:i + 24])
        if cid == b"data":
            data = b[i + 8:i + 8 + sz]
            break
        i += 8 + sz + (sz & 1)
    if tag == 3:
        x = np.frombuffer(data, dtype="<f4" if bits == 32 else "<f8").astype(np.float64)
    else:
        x = np.frombuffer(data, dtype="<i2").astype(np.float64) / 32768.0
    return x.reshape(-1, ch).mean(axis=1), sr


def write_f32(p, x, sr):
    x = np.asarray(x, dtype="<f4")
    hdr = (b"RIFF" + struct.pack("<I", 36 + 4 * len(x)) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 3, 1, sr, 4 * sr, 4, 32) +
           b"data" + struct.pack("<I", 4 * len(x)))
    open(p, "wb").write(hdr + x.tobytes())


def to24k(src, start, length, dst, rate=None):
    """cut at the source rate, mono, 24 kHz; optional asetrate pitch shift (as Codex make_candidates.py)"""
    cmd = [ffmpeg(), "-nostdin", "-y", "-v", "error", "-ss", "%.3f" % start, "-i", src, "-t", "%.3f" % length, "-ac", "1",
           "-ar", "24000", "-c:a", "pcm_f32le", dst]
    subprocess.run(cmd, check=True)
    if rate:
        sh = dst[:-4] + "-shift.wav"
        subprocess.run([ffmpeg(), "-nostdin", "-y", "-v", "error", "-i", dst, "-af", "asetrate=%d,aresample=24000" % rate,
                        "-c:a", "pcm_f32le", sh], check=True)
        return sh
    return dst


def highpass2(x, sr, fc):
    w = math.tan(math.pi * fc / sr); q = 1 / math.sqrt(2)
    n = 1 / (1 + w / q + w * w)
    b0, b1, b2 = n, -2 * n, n
    a1, a2 = 2 * (w * w - 1) * n, (1 - w / q + w * w) * n
    y = np.zeros_like(x); x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def make_clip(src, dst):
    r = subprocess.run([sys.executable, "-I", MAKE, src, dst, "--peak-only", "--peak", "-1"], capture_output=True, text=True)
    if r.returncode:
        sys.exit("make_clip failed: %s %s" % (r.stdout, r.stderr))
    return r.stdout.strip()


def main():
    os.makedirs(TMP, exist_ok=True)
    items = []
    dec = os.path.join(BASE, "中间解码")
    # 二胡-A
    s = to24k(os.path.join(dec, "erhu_berklee_loops12.wav"), 17.32, 2.10, os.path.join(TMP, "erhu_a.wav"), 23751)
    items.append(("二胡-A", s, dict(source="Berklee BISA Chinese Erhu loops 12 'Shaanxi Banzi (G)' (page player stream, AAC)",
                                    start_s=17.32, len_s=2.10, asetrate=23751, pitch="offline -18 cent")))
    # 古筝-A
    s = to24k(os.path.join(dec, "guzheng_396868_20to32s.wav"), 4.13, 2.20, os.path.join(TMP, "guzheng_a.wav"))
    items.append(("古筝-A", s, dict(source="Freesound 396868 Pufermufin CC0 (HQ preview mp3)", start_s=24.13, len_s=2.20, pitch="none")))
    # 编钟-A
    s = to24k(os.path.join(dec, "bianzhong_ear0_36379.wav"), 0.30, 5.00, os.path.join(TMP, "bell_a.wav"))
    x, sr = read_any(s)
    x = highpass2(x, sr, 200.0)
    t = np.arange(len(x)) / sr
    fade = np.where(t < 3.0, 1.0, 0.5 * (1 + np.cos(np.pi * np.clip((t - 3.0) / 2.0, 0, 1))))
    write_f32(os.path.join(TMP, "bell_a_proc.wav"), x * fade, sr)
    items.append(("编钟-A", os.path.join(TMP, "bell_a_proc.wav"),
                  dict(source="ear0 soundid 36379 jiaoying CC BY 3.0 CN (page preview mp3)", start_s=0.30, len_s=5.0,
                       pitch="none", filter="2nd-order high-pass 200 Hz", fade="cosine 3.0..5.0 s")))
    rows = []
    for name, src, meta in items:
        dst = os.path.join(OUT, "%s.wav" % name)
        meta["make_clip"] = make_clip(src, dst)
        meta["sha256"] = sha(dst)
        rows.append((name, dst, meta))
    for name, f, note in (("竹笛-A", "竹笛-G4-离线校准-待试听.wav", "Codex 成品原样（xserra 162092 CC BY 4.0，离线降约 20 音分）"),
                          ("二胡-B", "二胡-G4-离线校准-待试听.wav", "Codex 成品原样（irzirgpznj 477169 CC0，离线升约 9 音分）"),
                          ("编钟-B", "编钟-仿曾侯乙编钟采样-许可待确认.wav", "Codex 成品原样（wizonce9 仿曾侯乙编钟采样，许可表述不一致）")):
        dst = os.path.join(OUT, "%s.wav" % name)
        open(dst, "wb").write(open(os.path.join(CX, f), "rb").read())
        rows.append((name, dst, dict(source=note, from_file=f, sha256=sha(dst))))
    # strongest spectral peak 100..3200 Hz (what B's wide-range estimate would tend to pick) per clip
    for name, dst, meta in rows:
        x, sr = read_any(dst)
        env = np.array([np.sqrt(np.mean(x[i:i + 1200] ** 2)) for i in range(0, len(x) - 1200, 240)])
        k = int(np.argmax(env)) * 240
        seg = x[k:k + 8192] if len(x) - k >= 8192 else x[-8192:]
        S = np.abs(np.fft.rfft(seg * np.hanning(len(seg))))
        f = np.fft.rfftfreq(len(seg), 1 / sr)
        m = (f >= 100) & (f <= 3200)
        meta["strongest_peak_hz"] = round(float(f[m][np.argmax(S[m])]), 1)
        meta["peak_392_rel_db"] = round(20 * math.log10(S[(f > 380) & (f < 405)].max() / S[m].max()), 1)
    # listening compilation (computer only): order 竹笛 / 二胡-A / 二胡-B / 古筝 / 编钟-A / 编钟-B, 0.8 s gaps
    order = ["竹笛-A", "二胡-A", "二胡-B", "古筝-A", "编钟-A", "编钟-B"]
    gap = np.zeros(int(0.8 * 24000))
    parts = []
    for n in order:
        x, _ = read_any(os.path.join(OUT, n + ".wav"))
        parts += [x, gap]
    comp = np.concatenate(parts)
    pcm = np.clip(np.round(comp * 32767), -32768, 32767).astype("<i2")
    p = os.path.join(OUT, "仅电脑试听-定稿候选合辑-不可上卡.wav")
    w = wave.open(p, "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000); w.writeframes(pcm.tobytes()); w.close()
    json.dump({n: m for n, _, m in rows}, open(os.path.join(OUT, "清单.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for n, d, m in rows:
        print("%-6s %s  strongest %s Hz (392 peak %+.1f dB)  %s" % (n, m["sha256"][:12], m["strongest_peak_hz"], m["peak_392_rel_db"],
                                                                     m.get("make_clip", m["source"])[:110]))
    print("compilation:", p, "%.1f s" % (len(comp) / 24000))


if __name__ == "__main__":
    main()
