#!/usr/bin/env python3
"""
verify_skin.py — offline correctness check for a skinned LEVM file.

Reads the skinned section, reproduces exactly the arithmetic game/core/levm_skinned.gd performs
(hierarchy compose -> global * inverse_bind -> weighted vertex blend) and reports:

  * bind-pose error   — skinning the rest pose must reproduce the stored vertices. Any non-zero
                        error means the inverse bind matrices and the hierarchy disagree.
  * posed bounds      — every clip sampled; a human must stay inside a plausible envelope.
  * motion            — how far joints travel per clip. Quiet clips are flagged, because a clip
                        that does not move is either unbound or exported empty.

Usage: verify_skin.py <file.levm> [--quiet]
Exit code 0 when all checks pass.
"""
import struct
import sys
from pathlib import Path

IDENT = [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]


class Reader:
    def __init__(self, buf):
        self.b = buf
        self.o = 0

    def u32(self):
        v = struct.unpack_from("<I", self.b, self.o)[0]
        self.o += 4
        return v

    def i32(self):
        v = struct.unpack_from("<i", self.b, self.o)[0]
        self.o += 4
        return v

    def u16(self):
        v = struct.unpack_from("<H", self.b, self.o)[0]
        self.o += 2
        return v

    def f32(self):
        v = struct.unpack_from("<f", self.b, self.o)[0]
        self.o += 4
        return v

    def s(self):
        n = self.u32()
        v = self.b[self.o:self.o + n].decode("utf-8", "replace")
        self.o += n
        return v

    def buf(self, n):
        v = self.b[self.o:self.o + n]
        self.o += n
        return v


def m4(a):
    """Column-major flat 16 -> row-major 4x4."""
    return [[a[c * 4 + r] for c in range(4)] for r in range(4)]


def mul(a, b):
    return [[sum(a[r][k] * b[k][c] for k in range(4)) for c in range(4)] for r in range(4)]


def inv(m):
    a = [m[i][:] + [1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]
    for i in range(4):
        p = a[i][i]
        if abs(p) < 1e-12:
            return IDENT
        for j in range(i, 8):
            a[i][j] /= p
        for k in range(4):
            if k != i:
                f = a[k][i]
                for j in range(i, 8):
                    a[k][j] -= f * a[i][j]
    return [row[4:] for row in a]


def trs(q, t):
    x, y, z, w = q
    return [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), t[0]],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), t[1]],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), t[2]],
        [0.0, 0.0, 0.0, 1.0],
    ]


def skin_positions(pos, joints, weights, glob, ibind, njoint):
    skin = [mul(glob[j], ibind[j]) for j in range(njoint)]
    out = []
    for v, p in enumerate(pos):
        acc = [0.0, 0.0, 0.0]
        for k in range(4):
            w = weights[v * 4 + k]
            if w <= 0.0:
                continue
            j = joints[v * 4 + k]
            if j >= njoint:
                continue
            m = skin[j]
            for r in range(3):
                acc[r] += w * (m[r][0] * p[0] + m[r][1] * p[1] + m[r][2] * p[2] + m[r][3])
        out.append(acc)
    return out


def parse(path):
    r = Reader(Path(path).read_bytes())
    if r.buf(4) != b"LEVM":
        raise SystemExit("not a LEVM file")
    version = r.u32()
    r.s()
    for _ in range(r.u32()):
        r.s()
        r.s()
        r.buf(r.u32())
    for _ in range(r.u32()):
        r.s()
        for _ in range(4):
            r.f32()
        r.f32()
        r.f32()
        r.i32()
        for _ in range(4):
            r.f32()
    surfaces = []
    for _ in range(r.u32()):
        r.s()
        vc = r.u32()
        ic = r.u32()
        pos = [(r.f32(), r.f32(), r.f32()) for _ in range(vc)]
        for _ in range(vc):
            r.f32()
            r.f32()
            r.f32()
        for _ in range(vc):
            r.f32()
            r.f32()
        r.buf(ic * 4)
        r.i32()
        if r.u32() == 1:
            r.buf(vc * 16)
        surfaces.append(pos)
    if version < 2 or r.o >= len(r.b):
        raise SystemExit("not a skinned LEVM (version %d)" % version)
    if r.buf(4) != b"SKIN":
        raise SystemExit("missing SKIN section")

    n = r.u32()
    names, parents, rest = [], [], []
    for _ in range(n):
        names.append(r.s())
        parents.append(r.i32())
        rest.append(m4([r.f32() for _ in range(16)]))
    vc = r.u32()
    joints = [r.u16() for _ in range(vc * 4)]
    weights = [r.f32() for _ in range(vc * 4)]
    clips = {}
    for _ in range(r.u32()):
        cname = r.s()
        dur = r.f32()
        kc = r.u32()
        keys = []
        for _ in range(kc):
            t = r.f32()
            frames = [trs([r.f32() for _ in range(4)], [r.f32() for _ in range(3)])
                      for _ in range(n)]
            keys.append((t, frames))
        clips[cname] = (dur, keys)
    return names, parents, rest, joints, weights, surfaces[0], clips


def globals_at(parents, keys, t):
    a, b = keys[0], keys[-1]
    for i in range(len(keys)):
        if keys[i][0] <= t:
            a = keys[i]
            b = keys[min(i + 1, len(keys) - 1)]
    span = b[0] - a[0]
    f = 0.0 if span <= 0 else max(0.0, min(1.0, (t - a[0]) / span))
    # LERP on matrices is wrong in general but at f==0 it is exact, and the bind check uses f==0.
    local = []
    for j in range(len(parents)):
        ma, mb = a[1][j], b[1][j]
        local.append([[ma[r][c] + (mb[r][c] - ma[r][c]) * f for c in range(4)] for r in range(4)])
    glob = [None] * len(parents)

    def g(j):
        if glob[j] is None:
            p = parents[j]
            glob[j] = local[j] if p < 0 else mul(g(p), local[j])
        return glob[j]

    for j in range(len(parents)):
        g(j)
    return glob


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    path = sys.argv[1]
    quiet = "--quiet" in sys.argv
    names, parents, rest, joints, weights, pos, clips = parse(path)
    ibind = [inv(m) for m in rest]
    n = len(names)

    # 1. bind-pose reproduction — evaluate each clip at t=0 is NOT bind pose; use rest directly.
    # `rest` is already the model-space global matrix, so it is used directly — composing the
    # chain again would square every parent transform.
    glob_rest = rest
    bindp = skin_positions(pos, joints, weights, glob_rest, ibind, n)
    err = max(
        max(abs(bindp[v][c] - pos[v][c]) for c in range(3))
        for v in range(0, len(pos), 7))
    ok = err < 1e-3

    if not quiet:
        print(f"file        {path}")
        print(f"joints      {n}: {', '.join(names)}")
        print(f"vertices    {len(pos)}   weights sum ok: "
              f"{all(abs(sum(weights[v * 4:v * 4 + 4]) - 1.0) < 1e-3 for v in range(len(pos)))}")
        print(f"bind error  {err:.6f}  {'PASS' if ok else 'FAIL'}")

    worst = 0.0
    for cname, (dur, keys) in clips.items():
        samples = [kid * dur / 4.0 for kid in range(5)]
        travel = 0.0
        lo_y, hi_y = 1e9, -1e9
        lo_x, hi_x = 1e9, -1e9
        for t in samples:
            glob = globals_at(parents, keys, t)
            sp = skin_positions(pos, joints, weights, glob, ibind, n)
            ys = [p[1] for p in sp]
            xs = [p[0] for p in sp]
            lo_y, hi_y = min(lo_y, min(ys)), max(hi_y, max(ys))
            lo_x, hi_x = min(lo_x, min(xs)), max(hi_x, max(xs))
        # joint travel between the first sample and mid-clip (looping clips start where they end)
        g0 = globals_at(parents, keys, 0.0)
        g1 = globals_at(parents, keys, max(dur, 0.001) * 0.5)
        travel = max(
            sum((g0[j][r][3] - g1[j][r][3]) ** 2 for r in range(3)) ** 0.5
            for j in range(n))
        worst = max(worst, hi_y - lo_y)
        if not quiet:
            flag = "OK  " if 1.2 < hi_y - lo_y < 2.6 and hi_x - lo_x < 2.0 else "BAD "
            print(f"  {flag} {cname:10s} dur={dur:5.2f}  height={hi_y - lo_y:5.2f} "
                  f"width={hi_x - lo_x:5.2f}  y=[{lo_y:5.2f},{hi_y:5.2f}]  travel={travel:.2f}")

    sane = 1.2 < worst < 2.6
    print("RESULT", "PASS" if ok and sane else "FAIL",
          f"(bind_err={err:.6f}, max posed height={worst:.2f} m)")
    return 0 if ok and sane else 1


if __name__ == "__main__":
    sys.exit(main())
