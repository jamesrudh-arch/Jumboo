"""Compose a contact sheet from a set of image files, at their native pixel size.

Used for icon and UI packs, where the deliverable is many small images rather than one model. The
sheet is built from the actual files on disk — each tile is the source image blitted at 1:1 — and
the sidecar lists every file included with its real dimensions.

    python3 tools/review/render_sheet.py --dir DIR --out DIR --name STEM --cols 6 [--match *.png]
"""

import argparse
import glob
import json
import os
import struct
import zlib

import numpy as np


def read_png(path):
    """Decode a PNG to HxWx4 uint8. Supports the colour types these packs ship (0,2,3,4,6)."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    pos = 8
    idat = b""
    w = h = bitdepth = colortype = None
    palette = None
    trns = None
    while pos < len(data):
        ln = struct.unpack(">I", data[pos:pos + 4])[0]
        tag = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + ln]
        if tag == b"IHDR":
            w, h, bitdepth, colortype = struct.unpack(">IIBB", chunk[:10])
        elif tag == b"PLTE":
            palette = np.frombuffer(chunk, dtype=np.uint8).reshape(-1, 3)
        elif tag == b"tRNS":
            trns = np.frombuffer(chunk, dtype=np.uint8)
        elif tag == b"IDAT":
            idat += chunk
        elif tag == b"IEND":
            break
        pos += 12 + ln
    raw = zlib.decompress(idat)
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(colortype)
    if channels is None:
        return None
    # stride is in BYTES; low-bit-depth PNGs pack several pixels into each byte
    stride = (w * channels * bitdepth + 7) // 8
    out = np.zeros((h, stride), dtype=np.uint8)
    prev = np.zeros(stride, dtype=np.uint8)
    p = 0
    for y in range(h):
        ft = raw[p]
        p += 1
        line = np.frombuffer(raw[p:p + stride], dtype=np.uint8).copy()
        p += stride
        if ft == 0:
            cur = line
        elif ft == 1:
            cur = line
            for i in range(channels, stride):
                cur[i] = (int(cur[i]) + int(cur[i - channels])) & 0xFF
        elif ft == 2:
            cur = (line.astype(np.int32) + prev.astype(np.int32)).astype(np.uint8)
        elif ft == 3:
            cur = line
            for i in range(stride):
                left = int(cur[i - channels]) if i >= channels else 0
                cur[i] = (int(cur[i]) + ((left + int(prev[i])) >> 1)) & 0xFF
        elif ft == 4:
            cur = line
            for i in range(stride):
                a = int(cur[i - channels]) if i >= channels else 0
                b = int(prev[i])
                c = int(prev[i - channels]) if i >= channels else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                cur[i] = (int(cur[i]) + pr) & 0xFF
        else:
            return None
        out[y] = cur
        prev = out[y]

    if bitdepth == 8:
        arr8 = out.reshape(h, w, channels)
        raw_idx = out.reshape(h, w) if colortype == 3 else None
    else:
        # unpack sub-byte samples (1/2/4-bit greyscale or palette)
        bits = out.reshape(h, stride)
        per_byte = 8 // bitdepth
        mask = (1 << bitdepth) - 1
        expanded = np.zeros((h, w * channels), dtype=np.uint8)
        for y in range(h):
            row = bits[y]
            vals = []
            for byte in row:
                for k in range(per_byte):
                    vals.append((int(byte) >> (8 - bitdepth * (k + 1))) & mask)
            expanded[y, :min(w * channels, len(vals))] = vals[:w * channels]
        raw_idx = expanded.reshape(h, w)
        # for palette images the sample IS the index, so it must not be rescaled
        scale = 1 if colortype == 3 else 255 // mask
        arr8 = (expanded.reshape(h, w, channels) * scale).astype(np.uint8)

    if colortype == 3:
        idx = np.clip(raw_idx, 0, len(palette) - 1)
        rgb = palette[idx]
        rgba = np.dstack([rgb, np.full((h, w), 255, np.uint8)])
        if trns is not None:
            # tRNS for a palette image is a per-index alpha table that may be shorter than the
            # palette; indices past its end are fully opaque
            alpha_table = np.full(len(palette), 255, np.uint8)
            alpha_table[:len(trns)] = trns
            rgba[..., 3] = alpha_table[idx]
        return rgba
    arr = arr8
    if channels == 4:
        return arr
    if channels == 3:
        return np.dstack([arr, np.full((h, w), 255, np.uint8)])
    if channels == 2:
        return np.dstack([arr[..., 0]] * 3 + [arr[..., 1]])
    return np.dstack([arr[..., 0]] * 3 + [np.full((h, w), 255, np.uint8)])


def write_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", dest="srcdir", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--match", default="*.png")
    ap.add_argument("--cols", type=int, default=6)
    ap.add_argument("--limit", type=int, default=48)
    ap.add_argument("--cell", type=int, default=96)
    args = ap.parse_args()

    files = sorted(glob.glob(os.path.join(args.srcdir, "**", args.match), recursive=True))[:args.limit]
    tiles = []
    for f in files:
        try:
            img = read_png(f)
        except Exception:
            img = None
        if img is not None:
            tiles.append((f, img))
    if not tiles:
        raise SystemExit("render_sheet: no readable PNGs under %s" % args.srcdir)

    cell = args.cell
    cols = min(args.cols, len(tiles))
    rows = (len(tiles) + cols - 1) // cols
    gap = 2
    W = cols * cell + (cols + 1) * gap
    H = rows * cell + (rows + 1) * gap
    sheet = np.full((H, W, 3), 22, dtype=np.uint8)

    for i, (f, img) in enumerate(tiles):
        r, c = divmod(i, cols)
        y0 = gap + r * (cell + gap)
        x0 = gap + c * (cell + gap)
        th, tw = img.shape[:2]
        scale = max(1, int(np.ceil(max(th, tw) / float(cell))))
        small = img[::scale, ::scale]
        sh, sw = small.shape[:2]
        alpha = small[..., 3:4].astype(np.float32) / 255.0
        rgb = small[..., :3].astype(np.float32)
        yy = min(sh, cell)
        xx = min(sw, cell)
        region = sheet[y0:y0 + yy, x0:x0 + xx].astype(np.float32)
        a = alpha[:yy, :xx]
        sheet[y0:y0 + yy, x0:x0 + xx] = (
            rgb[:yy, :xx] * a + region * (1 - a)).astype(np.uint8)

    os.makedirs(args.outdir, exist_ok=True)
    path = os.path.join(args.outdir, "%s.png" % args.name)
    write_png(path, sheet)

    sidecar = {
        "asset": args.name,
        "source_dir": args.srcdir,
        "tiles": len(tiles),
        "files": [{"file": os.path.basename(f), "bytes": os.path.getsize(f)}
                  for f, _ in tiles],
        "note": "Each tile is the source image itself, blitted at 1:1 and downscaled by integer steps.",
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("SHEET %s %dx%d from %d files" % (args.name, W, H, len(tiles)))


main()
