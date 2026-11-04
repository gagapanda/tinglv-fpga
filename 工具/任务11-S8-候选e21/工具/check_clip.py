#!/usr/bin/env python3
"""任务11-S8 S8-R: check CLIP1..4.WAV with the A board rule (clip_fmt.check).

Usage: python3 -B check_clip.py FILE [FILE ...]
Prints one line per file: PASS / error code and name, data length, duration, peak (dBFS).
"""
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clip_fmt as cf  # noqa: E402


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    bad = 0
    for p in argv:
        data = open(p, 'rb').read()
        code, n = cf.check(data)
        if code != cf.E_OK:
            bad += 1
            print('%-24s FAIL %02X (%s), file %d bytes' % (os.path.basename(p), code, cf.NAMES[code], len(data)))
            continue
        smp = struct.unpack_from('<%dh' % (n // 2), data, cf.HDR)
        pk = max(abs(v) for v in smp) if smp else 0
        db = 20 * math.log10(pk / 32768) if pk else float('-inf')
        print('%-24s PASS, %d bytes of data, %.3f s, peak %.1f dBFS' % (os.path.basename(p), n, n / 2 / cf.RATE, db))
    print('RESULT: %s' % ('PASS' if bad == 0 else 'FAIL (%d of %d files)' % (bad, len(argv))))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
