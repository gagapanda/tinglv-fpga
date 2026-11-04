"""任务11-S8 S8-R clip format (实施契约-修订2 §4): the canonical 44-byte WAV subset accepted by board A.

Shared by make_clip.py / check_clip.py and the RTL test vectors; the error codes are the ones the A board shows on
the boot card. The rule is defined byte by byte, in file order, exactly as clip_ingest.v checks it:
  bytes 0..39  each byte must equal the canonical header (4..7, the RIFF size, are not checked); the first byte
               that differs, or is missing because the file ends, fails with the code of its field;
  bytes 40..43 data length n (a file ending inside it: E_LEN); n must be even, 2..288000 (E_LEN);
  then         the file must hold 44 + n bytes (E_SHORT); bytes after them are ignored.
"""
import struct

RATE = 24000
MAX_BYTES = 288000          # 6 s x 24000 x 2 B
HDR = 44

E_OK = 0x00
E_RIFF = 0x51               # bytes 0..3 != 'RIFF'
E_WAVE = 0x52               # bytes 8..11 != 'WAVE'
E_FMT = 0x53                # bytes 12..15 != 'fmt ' or fmt size (16..19) != 16
E_PCM = 0x54                # format tag (20..21) != 1
E_CHAN = 0x55               # channels (22..23) != 1
E_RATE = 0x56               # sample rate (24..27) != 24000
E_BRATE = 0x57              # byte rate (28..31) != 48000
E_ALIGN = 0x58              # block align (32..33) != 2
E_BITS = 0x59               # bits per sample (34..35) != 16
E_DATA = 0x5A               # bytes 36..39 != 'data'
E_LEN = 0x5B                # data length (40..43): 0, odd or > 288000, or the file ends inside it
E_SHORT = 0x5C              # file shorter than 44 + data length
# RTL only (not a property of the file)
E_OVF = 0x5D                # clip_ingest write queue overflow (never expected)
E_FILE = 0x5E               # SD / FAT32 error while reading the clip
NAMES = {E_OK: 'PASS', E_RIFF: 'RIFF', E_WAVE: 'WAVE', E_FMT: 'fmt', E_PCM: 'not PCM', E_CHAN: 'not mono',
         E_RATE: 'rate', E_BRATE: 'byte rate', E_ALIGN: 'block align', E_BITS: 'not 16 bit', E_DATA: 'data id',
         E_LEN: 'data length', E_SHORT: 'truncated', E_OVF: 'queue overflow', E_FILE: 'SD/FAT32 error'}


def header(nbytes):
    return (b'RIFF' + struct.pack('<I', 36 + nbytes) + b'WAVE' + b'fmt ' +
            struct.pack('<IHHIIHH', 16, 1, 1, RATE, 2 * RATE, 2, 16) + b'data' + struct.pack('<I', nbytes))


CANON = header(0)


def field(off):
    """error code of header byte `off` (0..43)"""
    for lim, code in ((4, E_RIFF), (8, None), (12, E_WAVE), (20, E_FMT), (22, E_PCM), (24, E_CHAN), (28, E_RATE),
                      (32, E_BRATE), (34, E_ALIGN), (36, E_BITS), (40, E_DATA), (44, E_LEN)):
        if off < lim:
            return code
    raise ValueError(off)


def check(data):
    """The A rule (module docstring). Returns (code, data length n; 0 if the header failed before byte 44)."""
    for off in range(40):
        if 4 <= off < 8:
            if off >= len(data):
                return E_WAVE, 0            # a file ending in the RIFF size: the next checked field is missing
            continue
        if off >= len(data) or data[off] != CANON[off]:
            return field(off), 0
    if len(data) < HDR:
        return E_LEN, 0
    n = struct.unpack_from('<I', data, 40)[0]
    if n == 0 or n & 1 or n > MAX_BYTES:
        return E_LEN, n
    if len(data) < HDR + n:
        return E_SHORT, n
    return E_OK, n
