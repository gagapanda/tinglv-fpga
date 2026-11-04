#!/usr/bin/env python3
"""任务11-S8 S8-R: convert a recording to the A board clip format (实施契约-修订2 §4).

Usage: python3 -B make_clip.py IN.wav OUT.wav [--start S] [--len S] [--rms DBFS | --peak-only] [--peak DBFS] [--trim DB]
  IN         PCM WAV (8 / 16 / 24 / 32-bit integer or 32-bit float, any rate, any channel count)
  --start    seconds to skip (default 0)
  --len      seconds to keep, at most 6 (default 6)
  --rms      target RMS of the loudest 0.4 s window (default -17.1 dBFS, see below)
  --peak     peak ceiling (default -1 dBFS); with --peak-only the peak is normalised to it (the d17 behaviour,
             whose default was -3 dBFS: pass --peak-only --peak -3 to reproduce it)
  --trim     extra gain in dB after the listening test (default 0; the peak ceiling still applies)
Steps: mix to mono -> resample to 24 kHz (windowed-sinc, cut-off 0.45 x 24 kHz) -> cut -> 16 ms fade in / out ->
level -> 16-bit with TPDF dither -> canonical 44-byte header. The result is checked with check_clip's rule before it
is written. Other formats (MP3, FLAC ...) must be exported to WAV first (Audacity etc.).
Level (成品提升评审 §3.4; O1 与交付门槛复核 “录音 RMS 对齐保留峰值余量”): the synthesised single voices are 0.07 FS
RMS at full level (任务07准备/工具/gen_synth_tables.py R_SINGLE) and A plays a clip at about clip16 / 2 (sonar_synth.v:
pcm = (clip16 * 4 * G + 2^19) >>> 20, G = 131071 at full level), so a clip whose loudest 0.4 s (about one 0.45 s
programme note) has RMS 0.14 FS = -17.1 dBFS sounds as loud as a synthesised note. The gain is the smaller of the RMS
gain and the peak-ceiling gain: no limiter or compression, so a very peaky recording ends up quieter than the target
and the shortfall is printed (choose another excerpt, or accept it after listening).
"""
import argparse
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clip_fmt as cf  # noqa: E402


def read_wav(p):
    d = open(p, 'rb').read()
    if d[0:4] != b'RIFF' or d[8:12] != b'WAVE':
        raise SystemExit('%s: not a RIFF/WAVE file' % p)
    pos, fmt, data = 12, None, None
    while pos + 8 <= len(d):
        cid, size = d[pos:pos + 4], struct.unpack_from('<I', d, pos + 4)[0]
        body = d[pos + 8:pos + 8 + size]
        if cid == b'fmt ':
            fmt = body
        elif cid == b'data':
            data = body
        pos += 8 + size + (size & 1)
    if fmt is None or data is None:
        raise SystemExit('%s: no fmt / data chunk' % p)
    tag, ch, rate, _, align, bits = struct.unpack_from('<HHIIHH', fmt, 0)
    if tag == 0xFFFE and len(fmt) >= 26:
        tag = struct.unpack_from('<H', fmt, 24)[0]
    n = len(data) // align
    raw = data[:n * align]
    if tag == 3 and bits == 32:
        x = np.frombuffer(raw, '<f4').astype(np.float64)
    elif tag == 1 and bits == 8:
        x = (np.frombuffer(raw, np.uint8).astype(np.float64) - 128) / 128
    elif tag == 1 and bits == 16:
        x = np.frombuffer(raw, '<i2').astype(np.float64) / 32768
    elif tag == 1 and bits == 24:
        b = np.frombuffer(raw, np.uint8).reshape(-1, 3).astype(np.int32)
        v = b[:, 0] | (b[:, 1] << 8) | (b[:, 2] << 16)
        v = np.where(v >= 1 << 23, v - (1 << 24), v)
        x = v.astype(np.float64) / (1 << 23)
    elif tag == 1 and bits == 32:
        x = np.frombuffer(raw, '<i4').astype(np.float64) / (1 << 31)
    else:
        raise SystemExit('%s: unsupported format tag %d, %d bit' % (p, tag, bits))
    return x.reshape(-1, ch).mean(axis=1), rate


def resample(x, r_in, r_out):
    if r_in == r_out:
        return x.copy()
    fc = 0.45 * min(r_in, r_out)                 # cut-off (Hz)
    half = 32                                    # taps each side, in output-rate samples at the lower rate
    n_out = int(len(x) * r_out / r_in)
    t = np.arange(n_out) * (r_in / r_out)        # input-sample positions
    w = half * r_in / min(r_in, r_out)
    y = np.zeros(n_out)
    for k0 in range(0, n_out, 4096):
        tt = t[k0:k0 + 4096]
        base = np.floor(tt).astype(np.int64)
        span = np.arange(-int(w), int(w) + 1)
        idx = base[:, None] + span[None, :]
        d = tt[:, None] - idx
        h = 2 * fc / r_in * np.sinc(2 * fc / r_in * d) * np.where(np.abs(d) < w, 0.5 + 0.5 * np.cos(np.pi * d / w), 0)
        valid = (idx >= 0) & (idx < len(x))
        y[k0:k0 + 4096] = (np.where(valid, x[np.clip(idx, 0, len(x) - 1)], 0) * h).sum(axis=1)
    return y


def main():
    ap = argparse.ArgumentParser(description='convert to the A board clip format')
    ap.add_argument('inp')
    ap.add_argument('out')
    ap.add_argument('--start', type=float, default=0.0)
    ap.add_argument('--len', type=float, default=6.0)
    ap.add_argument('--rms', type=float, default=-17.1)
    ap.add_argument('--peak', type=float, default=-1.0)
    ap.add_argument('--peak-only', action='store_true')
    ap.add_argument('--trim', type=float, default=0.0)
    a = ap.parse_args()
    if not 0 < a.len <= 6.0:
        raise SystemExit('--len must be in (0, 6]')
    x, r = read_wav(a.inp)
    y = resample(x, r, cf.RATE)
    s0 = int(round(a.start * cf.RATE))
    y = y[s0:s0 + int(a.len * cf.RATE)]
    if len(y) < 2:
        raise SystemExit('nothing left after --start / --len')
    nf = min(len(y) // 2, int(0.016 * cf.RATE))
    ramp = 0.5 - 0.5 * np.cos(np.pi * np.arange(nf) / nf)
    y[:nf] *= ramp
    y[len(y) - nf:] *= ramp[::-1]
    pk = np.max(np.abs(y))
    if pk == 0:
        raise SystemExit('silent input')
    w = min(len(y), int(0.4 * cf.RATE))                  # loudest 0.4 s window, 10 ms hop
    c2 = np.concatenate(([0.0], np.cumsum(y * y)))
    starts = np.arange(0, len(y) - w + 1, max(1, int(0.01 * cf.RATE)))
    rms_in = np.sqrt(np.max(c2[starts + w] - c2[starts]) / w)
    g_peak = 10 ** (a.peak / 20) / pk
    if a.peak_only:
        g, why = g_peak, 'peak normalised'
    else:
        g_rms = 10 ** ((a.rms + a.trim) / 20) / rms_in
        g, why = (g_rms, 'RMS target') if g_rms <= g_peak else (g_peak, 'peak ceiling (%.1f dB short of the RMS target)'
                                                                 % (20 * np.log10(g_rms / g_peak)))
    y *= g
    rnd = np.random.default_rng(1)
    q = np.round(y * 32767 + rnd.random(len(y)) - rnd.random(len(y)))
    q = np.clip(q, -32768, 32767).astype('<i2')
    body = q.tobytes()
    out = cf.header(len(body)) + body
    code, n = cf.check(out)
    if code != cf.E_OK:
        raise SystemExit('internal: result fails the A rule (%02X)' % code)
    open(a.out, 'wb').write(out)
    qf = q.astype(np.float64) / 32768
    c2 = np.concatenate(([0.0], np.cumsum(qf * qf)))
    rms_out = np.sqrt(np.max(c2[starts + w] - c2[starts]) / w)
    print('%s: %d samples (%.3f s) at %d Hz from %s (%d Hz); level by %s: loudest-0.4 s RMS %.1f dBFS, peak %.1f dBFS'
          % (a.out, len(q), len(q) / cf.RATE, cf.RATE, a.inp, r, why, 20 * np.log10(rms_out),
             20 * np.log10(np.max(np.abs(qf)))))


if __name__ == '__main__':
    main()
