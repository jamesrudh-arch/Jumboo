"""Render a waveform card for a WAV file, plus its real audio properties.

An audio asset cannot be passed through a mesh renderer, but it can still be evidenced: this reads
the file's own PCM samples, draws them to a PNG, and records the properties that matter for a game
(duration, sample rate, channels, bit depth, peak and RMS level). No analysis metadata is trusted
from the library's own catalogue — every number is measured from the file.

    python3 tools/review/render_audio.py --in FILE.wav --out DIR --name STEM
"""

import argparse
import json
import os
import struct
import wave

import numpy as np


def write_png(path, rgb):
    """Minimal PNG writer: 8-bit RGB, no external dependencies."""
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", __import__("zlib").crc32(tag + data) & 0xFFFFFFFF)

    import zlib
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--width", type=int, default=560)
    ap.add_argument("--height", type=int, default=240)
    args = ap.parse_args()

    with wave.open(args.src, "rb") as w:
        nch, sw, sr, nframes = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(nframes)

    if sw == 2:
        data = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    elif sw == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3).astype(np.int32)
        v = (b[:, 0] | (b[:, 1] << 8) | (b[:, 2] << 16))
        v = np.where(v >= 1 << 23, v - (1 << 24), v)
        data = (v.astype(np.float32) / float(1 << 23))
    elif sw == 4:
        data = np.frombuffer(raw, dtype="<i4").astype(np.float32) / 2147483648.0
    else:
        data = np.frombuffer(raw, dtype=np.uint8).astype(np.float32)
        data = (data - 128.0) / 128.0

    if nch > 1:
        data = data.reshape(-1, nch).mean(axis=1)

    duration = nframes / float(sr)
    peak = float(np.max(np.abs(data))) if data.size else 0.0
    rms = float(np.sqrt(np.mean(data ** 2))) if data.size else 0.0

    W, H = args.width, args.height
    img = np.full((H, W, 3), 16, dtype=np.uint8)
    img[:] = (14, 17, 22)
    mid = H // 2
    img[mid - 1:mid + 1, :] = (38, 44, 55)

    if data.size:
        cols = min(W, data.size)
        edges = np.linspace(0, data.size, cols + 1).astype(int)
        for x in range(cols):
            seg = data[edges[x]:max(edges[x + 1], edges[x] + 1)]
            if seg.size == 0:
                continue
            hi = int(np.max(seg) * mid)
            lo = int(np.min(seg) * mid)
            hi = max(min(hi, mid - 1), -mid + 1)
            lo = max(min(lo, mid - 1), -mid + 1)
            y0, y1 = mid - hi, mid - lo
            if y1 <= y0:
                y1 = y0 + 1
            img[y0:y1, x] = (93, 169, 255)
    # 0.5 s tick marks
    if duration > 0:
        for t in np.arange(0.5, duration, 0.5):
            x = int(t / duration * (W - 1))
            img[0:12, x] = (70, 80, 95)

    os.makedirs(args.outdir, exist_ok=True)
    png = os.path.join(args.outdir, "%s.png" % args.name)
    write_png(png, img)

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.src),
        "bytes": os.path.getsize(args.src),
        "duration_seconds": round(duration, 3),
        "sample_rate": sr,
        "channels": nch,
        "bit_depth": sw * 8,
        "peak_dbfs": round(20 * np.log10(peak) if peak > 0 else -120, 1),
        "rms_dbfs": round(20 * np.log10(rms) if rms > 0 else -120, 1),
        "note": ("Waveform drawn from the file's own PCM samples. These are measured values, not "
                 "the library's metadata."),
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("AUDIO %s %.2fs %dHz %dch %dbit peak=%.1fdBFS"
          % (args.name, duration, sr, nch, sw * 8, sidecar["peak_dbfs"]))


main()
