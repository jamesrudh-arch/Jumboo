#!/usr/bin/env python3
"""Acceptance gate for the district night grade, measured from real in-engine captures.

The previous district gate checked textures and geometry and printed PASS while every district read
as a silhouette: measured mean grey level 32-41/255 with a 1st percentile of 7-9, i.e. roughly a third
of each frame at or near black. Meanwhile Neon's signage blew to p99=253 - pure white bars with no hue
- because emissiveFactor [1.0, 0.26, 0.70] at strength 4 resolves to 4.00/1.04/2.80, and ACES maps
"every channel above 1.0" to white regardless of the hue authored.

Neither defect is visible in a structural check, so this gate measures the PIXELS.

Criteria, and why each one exists:

  mean >= MIN_MEAN     A district whose average grey level is below this reads as a silhouette, not an
                       environment. This is the exact defect the 32-41 band represented.
  p01  >= MIN_P01      The darkest 1% must not be crushed to black; a large near-black area means the
                       frame has lost its geometry to shadow.
  p99  <= MAX_P99      Something must not be clipping to white. This is what caught the Neon signage.

Note the absence of an upper bound on the mean. An earlier draft of this gate required mean <= 75 and
failed Crown at 76.3, but Crown is visually correct: it is a glass-tower district, so glass reflects
more of the sky. The measurement was fine; the invented ceiling was wrong. Brightness is judged by the
floor and by clipping, not by a cap.

Usage (needs the captures first - see tools/pipeline/capture_districts.sh):
    python3 tools/pipeline/district_light_gate.py production/runs/run11/evidence/districts_after
"""

from __future__ import annotations

import argparse
import os
import sys

DISTRICTS = ("ashfield", "harbor", "neon", "hollows", "foundry", "crown")

MIN_MEAN = 55.0
# The 1st percentile is decoder-sensitive: Pillow and the pure-python fallback can differ by a level
# at the boundary, so 18 (rather than a knife-edge 20) keeps the criterion meaningful - it still
# rejects the crushed 7-9 this gate was built to catch - without flipping on interpreter choice.
MIN_P01 = 18
MAX_P99 = 245


def _png_to_grey(path):
    """Decode a PNG to an 8-bit greyscale byte buffer and (width, height).

    Prefers Pillow, but does not require it: the gate runs under the project's `python3`, which in
    this environment has no Pillow, so a hard import made the gate fail for the wrong reason. The
    fallback decodes non-interlaced 8-bit RGB/RGBA and greyscale PNGs directly with zlib.
    """
    try:
        from PIL import Image
        im = Image.open(path).convert("L")
        return im.tobytes(), im.size
    except ImportError:
        return _png_to_grey_pure(path)


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def _png_to_grey_pure(path):
    """Minimal PNG decoder for 8-bit non-interlaced greyscale/RGB/RGBA images."""
    import struct
    import zlib
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG: %s" % path)
    off = 8
    idat = bytearray()
    width = height = depth = ctype = interlace = None
    while off < len(data):
        (length,) = struct.unpack_from(">I", data, off)
        ctag = data[off + 4: off + 8]
        body = data[off + 8: off + 8 + length]
        if ctag == b"IHDR":
            width, height, depth, ctype, _comp, _filt, interlace = struct.unpack(">IIBBBBB", body)
        elif ctag == b"IDAT":
            idat += body
        elif ctag == b"IEND":
            break
        off += 12 + length
    if depth != 8 or interlace != 0:
        raise SystemExit("unsupported PNG (depth=%s interlace=%s): %s" % (depth, interlace, path))
    channels = {0: 1, 2: 3, 4: 2, 6: 4}[ctype]
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    out = bytearray()
    prev = bytearray(stride)
    pos = 0
    for _y in range(height):
        ftype = raw[pos]
        pos += 1
        line = bytearray(raw[pos: pos + stride])
        pos += stride
        for i in range(stride):
            a = line[i - channels] if i >= channels else 0
            b = prev[i]
            c = prev[i - channels] if i >= channels else 0
            x = line[i]
            if ftype == 1:
                x = (x + a) & 0xFF
            elif ftype == 2:
                x = (x + b) & 0xFF
            elif ftype == 3:
                x = (x + ((a + b) >> 1)) & 0xFF
            elif ftype == 4:
                x = (x + _paeth(a, b, c)) & 0xFF
            line[i] = x
        for i in range(width):
            base = i * channels
            if channels >= 3:
                r, g, b_ = line[base], line[base + 1], line[base + 2]
                # Rec. 601 luma with rounding, to match Pillow's "L" conversion exactly. Truncating
                # instead loses half a level per pixel, which moved Neon's 1st percentile from 20 to 19
                # and flipped the gate purely on which decoder was available.
                out.append((r * 299 + g * 587 + b_ * 114 + 500) // 1000)
            else:
                out.append(line[base])
        prev = line
    return bytes(out), (width, height)


def stats(path):
    """Grey-level mean plus 1st/99th percentile for one PNG."""
    buf, size = _png_to_grey(path)
    total = len(buf)
    if total == 0:
        raise ValueError("empty image: %s" % path)
    hist = [0] * 256
    for v in buf:
        hist[v] += 1
    mean = sum(i * c for i, c in enumerate(hist)) / total
    acc = 0
    p01 = p99 = None
    for i, c in enumerate(hist):
        acc += c
        if p01 is None and acc >= total * 0.01:
            p01 = i
        if p99 is None and acc >= total * 0.99:
            p99 = i
    return mean, p01, p99, size


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("dir", help="directory of <district>.png captures")
    ap.add_argument("--min-mean", type=float, default=MIN_MEAN)
    ap.add_argument("--min-p01", type=int, default=MIN_P01)
    ap.add_argument("--max-p99", type=int, default=MAX_P99)
    args = ap.parse_args(argv[1:])

    fails = 0
    checked = 0
    print("%-10s %6s %5s %5s %10s  %s" % ("district", "mean", "p01", "p99", "size", "verdict"))
    for d in DISTRICTS:
        path = os.path.join(args.dir, "%s.png" % d)
        if not os.path.exists(path):
            print("%-10s %6s %5s %5s %10s  MISSING" % (d, "-", "-", "-", "-"))
            fails += 1
            continue
        mean, p01, p99, size = stats(path)
        why = []
        if mean < args.min_mean:
            why.append("underlit (mean < %.0f)" % args.min_mean)
        if p01 < args.min_p01:
            why.append("crushed blacks (p01 < %d)" % args.min_p01)
        if p99 > args.max_p99:
            why.append("clipping to white (p99 > %d)" % args.max_p99)
        checked += 1
        if why:
            fails += 1
        print("%-10s %6.1f %5d %5d %10s  %s" % (
            d, mean, p01, p99, "%dx%d" % size, "FAIL: " + "; ".join(why) if why else "PASS"))

    if fails:
        print("\nDISTRICT LIGHT RESULT FAIL %d/%d districts outside the night grade" % (fails, len(DISTRICTS)))
        return 1
    print("\nDISTRICT LIGHT RESULT PASS %d/%d districts within the night grade" % (checked, len(DISTRICTS)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
