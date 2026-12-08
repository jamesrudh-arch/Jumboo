#!/usr/bin/env python3
"""Repair a rig whose left/right bone frames are not mirror images of each other.

WHY THIS EXISTS (B-21)
----------------------
`soldier.glb` is bilaterally symmetric in bone POSITIONS but not in bone ORIENTATIONS. Scanning
every mirrored pair, `mixamorig:LeftShoulder` is the only bone whose rest frame is not the mirror of
its partner's. Its rest local rotation is `(0.707, 0.707, 0, 0)` - 180 deg about the (1,1,0)/sqrt2
diagonal - while `mixamorig:RightShoulder` is `(0, 0, 0.707, 0.707)` - 180 deg about Z. Those two are
not mirror images, so the left shoulder's local basis is a half-turn away from the right one's.

That is harmless on its own: the shoulder's global orientation is still the intended one, which is why
the rig renders correctly at rest. It breaks the moment a retarget copies a rotation DELTA and
re-applies it in the target's local frame, because a delta authored in one convention arrives rotated
by a half-turn in the other. The visible symptom was a left arm held permanently at +60..+75 deg while
the right arm swung correctly at -69..-62 deg.

The repair re-expresses that one bone in the rig's own conforming (right-side) convention:

    q_left' = mirror(q_right)

and carries the change through the bone's subtree, compensating each descendant's translation so that
every joint KEEPS its rest position exactly while its rest orientation becomes `D * old`, where
`D = 180 deg about world X` (derived below, not assumed).

WHY POSITIONS ARE PRESERVED
---------------------------
Mesh vertices are authored in model space and the runtime binds each bone to `inverse(rest_global)`.
If a joint's rest position moved, vertices weighted to it would be pulled away from where they were
authored. Keeping positions bit-identical means the only thing that changes is the frame convention -
exactly the thing that is wrong. The bind is therefore corrected automatically, because the runtime
recomputes it from the same rest data this script writes.

This script is IDEMPOTENT: a rig that is already symmetric is left untouched and reported as such.
It is a pre-processing step on the acquired asset, so the verified converter is not modified at all.

    python3 tools/pipeline/repair_rest_frames.py asset_review/acquired/characters_rigged/soldier.glb
"""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np

GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
CHUNK_BIN = 0x004E4942

# A mirrored pair whose rest frames differ by more than this much (in quaternion units, where 2.0 is a
# full half-turn and 0.0 is identical) is considered to be in disagreeing conventions.
SYMMETRY_TOL = 0.05
# Below this the pair is treated as already symmetric and the whole file is left alone.
IDEMPOTENT_TOL = 1e-4


# ------------------------------------------------------------------ quaternion helpers
# Standard Hamilton convention throughout. `convert_skinned.py` builds its matrices with the transpose
# of this convention, which is why an earlier analysis derived a non-existent "180 deg about local Z";
# everything here is done in plain quaternions so there is no convention to get wrong.

def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ])


def qconj(q):
    return np.array([-q[0], -q[1], -q[2], q[3]])


def qnorm(q):
    n = float(np.linalg.norm(q))
    return q / n if n > 1e-12 else np.array([0.0, 0.0, 0.0, 1.0])


def qdist(a, b):
    """Rotational distance, honouring the double cover: q and -q are the same rotation."""
    return min(float(np.linalg.norm(a - b)), float(np.linalg.norm(a + b)))


def q_to_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def q_from_mat(m):
    t = m[0, 0] + m[1, 1] + m[2, 2]
    if t > 0.0:
        s = math.sqrt(t + 1.0) * 2.0
        return np.array([(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s,
                         (m[1, 0] - m[0, 1]) / s, 0.25 * s])
    if m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1.0 + m[0, 0] - m[1, 1] - m[2, 2]) * 2.0
        return np.array([0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s,
                         (m[2, 1] - m[1, 2]) / s])
    if m[1, 1] > m[2, 2]:
        s = math.sqrt(1.0 + m[1, 1] - m[0, 0] - m[2, 2]) * 2.0
        return np.array([(m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s,
                         (m[0, 2] - m[2, 0]) / s])
    s = math.sqrt(1.0 + m[2, 2] - m[0, 0] - m[1, 1]) * 2.0
    return np.array([(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s,
                     (m[1, 0] - m[0, 1]) / s])


def mirror_q(q):
    """Reflect a rotation through the sagittal (YZ) plane: the left/right mirror for a rig whose
    symmetry plane is X=0."""
    return np.array([q[0], -q[1], -q[2], q[3]])


def mirror_v(v):
    return np.array([-v[0], v[1], v[2]])


# ------------------------------------------------------------------ GLB container

def read_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 20:
        raise SystemExit(f"{path}: too short to be a GLB")
    magic, version, total = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC:
        raise SystemExit(f"{path}: not a GLB (magic {magic:#x})")
    off = 12
    js = None
    bin_chunk = b""
    while off + 8 <= len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        chunk = data[off:off + clen]
        off += clen
        if ctype == CHUNK_JSON:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == CHUNK_BIN:
            bin_chunk = chunk
    if js is None:
        raise SystemExit(f"{path}: no JSON chunk")
    return js, bin_chunk


def write_glb(path: Path, js: dict, bin_chunk: bytes) -> None:
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    # Chunk lengths must be 4-byte aligned; JSON pads with spaces, BIN with zeros.
    jb += b" " * ((4 - len(jb) % 4) % 4)
    bin_padded = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    total = 12 + 8 + len(jb) + (8 + len(bin_padded) if bin_padded else 0)
    out = bytearray()
    out += struct.pack("<III", GLB_MAGIC, 2, total)
    out += struct.pack("<II", len(jb), CHUNK_JSON)
    out += jb
    if bin_padded:
        out += struct.pack("<II", len(bin_padded), CHUNK_BIN)
        out += bin_padded
    path.write_bytes(bytes(out))


# ------------------------------------------------------------------ rig helpers

def joint_setup(js: dict):
    skin = js["skins"][0]
    joints = skin["joints"]
    parent_of_node = {}
    for i, node in enumerate(js["nodes"]):
        for c in node.get("children", []):
            parent_of_node[c] = i
    slot = {n: i for i, n in enumerate(joints)}
    names = [str(js["nodes"][n].get("name", "")) for n in joints]
    parents = [slot.get(parent_of_node.get(n, -1), -1) for n in joints]
    quats, trans = {}, {}
    for ji, ni in enumerate(joints):
        node = js["nodes"][ni]
        if "matrix" in node:
            raise SystemExit("node uses a `matrix`; this script only supports TRS nodes")
        r = node.get("rotation") or [0.0, 0.0, 0.0, 1.0]
        quats[ji] = qnorm(np.array(r, dtype=float))
        trans[ji] = np.array(node.get("translation") or [0.0, 0.0, 0.0], dtype=float)
    return skin, joints, names, parents, quats, trans


def recompute(quats, trans, parents):
    gq, gp = {}, {}
    for j in range(len(parents)):
        p = parents[j]
        if p < 0:
            gq[j] = quats[j]
            gp[j] = trans[j].copy()
        else:
            gq[j] = qmul(gq[p], quats[j])
            gp[j] = gp[p] + q_to_mat(gq[p]) @ trans[j]
    return gq, gp


def subtree_of(root: int, parents):
    kids = {}
    for j, p in enumerate(parents):
        kids.setdefault(p, []).append(j)
    out, stack = [], [root]
    while stack:
        x = stack.pop()
        out.append(x)
        stack.extend(kids.get(x, []))
    return out


def mirrored_partner_name(name: str) -> str:
    tmp = name.replace("Left", "\x00L\x00").replace("Right", "Left").replace("\x00L\x00", "Right")
    return tmp


def find_asymmetric_roots(names, parents, gq):
    """Return the slot indices of bones whose rest frame disagrees with their mirror partner's, after
    collapsing those that merely inherit the disagreement from an ancestor."""
    by_name = {n: j for j, n in enumerate(names)}
    raw = []
    for j, n in enumerate(names):
        if "Left" not in n:
            continue
        partner = mirrored_partner_name(n)
        if partner not in by_name:
            continue
        jr = by_name[partner]
        d = qdist(gq[j], mirror_q(gq[jr]))
        if d > SYMMETRY_TOL:
            raw.append((j, jr, d))
    bad = {j for j, _, _ in raw}
    # A bone that is bad only because its parent is bad is not an independent defect.
    roots = []
    for j, jr, d in raw:
        p = parents[j]
        if p in bad:
            continue
        roots.append((j, jr, d))
    return raw, roots


# ------------------------------------------------------------------ the repair

def repair(path: Path) -> int:
    js, bin_chunk = read_glb(path)
    skin, joints, names, parents, quats, trans = joint_setup(js)
    gq, gp = recompute(quats, trans, parents)

    raw, roots = find_asymmetric_roots(names, parents, gq)
    print(f"{path.name}: {len(names)} joints, {len(raw)} asymmetrically-framed bone(s)")
    if not raw:
        print("  already symmetric - nothing to do (idempotent no-op)")
        return 0
    if all(d <= IDEMPOTENT_TOL for _, _, d in raw):
        print("  within tolerance - nothing to do")
        return 0
    if len(roots) != 1:
        print(f"  REFUSING: {len(roots)} independent asymmetric roots "
              f"({[names[j] for j, _, _ in roots]}). This script repairs exactly one; a rig with "
              f"several needs a different treatment.")
        return 2

    root, mirror_root, measured = roots[0]
    par = parents[root]
    par_m = parents[mirror_root]
    print(f"  root of asymmetry : {names[root]}  (mirror partner {names[mirror_root]}, "
          f"separation {measured:.3f})")
    print(f"  parents           : {names[par] if par >= 0 else 'none'} / "
          f"{names[par_m] if par_m >= 0 else 'none'}")
    if par != par_m or par < 0:
        print("  REFUSING: the pair does not share one parent, so mirroring the local frame is not "
              "well defined for this rig.")
        return 2

    sub = subtree_of(root, parents)
    sub_names = [names[j] for j in sub]
    leaks = [n for n in sub_names if mirrored_partner_name(n) in sub_names
             and "Right" in n]
    if leaks:
        print(f"  REFUSING: the subtree crosses to the right side ({leaks[:4]}).")
        return 2

    # ---- derive the correction, do not assume it ----
    q_old = quats[root].copy()
    q_new = mirror_q(quats[mirror_root])          # the rig's own conforming convention
    g_old = gq[root]
    g_new = qmul(gq[par], q_new)
    D = qnorm(qmul(g_new, qconj(g_old)))
    angle = math.degrees(2.0 * math.acos(min(1.0, abs(float(D[3])))))
    axis = D[:3] / max(1e-12, float(np.linalg.norm(D[:3])))
    print(f"  derived correction: {angle:.4f} deg about world {np.round(axis, 4)}")

    # ---- apply ----
    new_quats = {k: v.copy() for k, v in quats.items()}
    new_trans = {k: v.copy() for k, v in trans.items()}
    new_quats[root] = q_new
    M = q_to_mat(D)
    for j in sub:
        if j == root:
            continue
        p = parents[j]
        gp_old = q_to_mat(gq[p])                  # the parent's ORIGINAL global rotation
        new_trans[j] = np.linalg.inv(gp_old) @ np.linalg.inv(M) @ gp_old @ trans[j]

    gq2, gp2 = recompute(new_quats, new_trans, parents)

    # ---- verify, and refuse to write anything if any invariant fails ----
    worst_pos = max(float(np.linalg.norm(gp2[j] - gp[j])) for j in sub)
    worst_ori = max(qdist(gq2[j], qmul(D, gq[j])) for j in sub)
    outside = [j for j in range(len(parents)) if j not in sub]
    worst_out_p = max(float(np.linalg.norm(gp2[j] - gp[j])) for j in outside)
    worst_out_o = max(qdist(gq2[j], gq[j]) for j in outside)
    after_raw, after_roots = find_asymmetric_roots(names, parents, gq2)

    print(f"  verify: subtree position drift   {worst_pos:.2e}  (must be 0)")
    print(f"  verify: subtree orientation      {worst_ori:.2e}  (must be 0 = exactly D * old)")
    print(f"  verify: outside subtree drift    pos {worst_out_p:.2e}  ori {worst_out_o:.2e}  (must be 0)")
    print(f"  verify: asymmetric bones remaining {len(after_raw)}  (must be 0)")
    if (worst_pos > 1e-5 or worst_ori > 1e-6 or worst_out_p > 1e-6 or worst_out_o > 1e-6
            or after_raw):
        print("  REFUSING: an invariant failed; file left unmodified.")
        return 3

    # ---- write node TRS back ----
    for j in sub:
        node = js["nodes"][joints[j]]
        q = new_quats[j]
        node["rotation"] = [float(q[0]), float(q[1]), float(q[2]), float(q[3])]
        t = new_trans[j]
        node["translation"] = [float(t[0]), float(t[1]), float(t[2])]

    # ---- keep inverseBindMatrices consistent with the new rest ----
    # The runtime this pipeline targets recomputes the bind from rest and never reads these, but
    # leaving them stale would make the GLB self-inconsistent for any other consumer.
    if "inverseBindMatrices" in skin:
        acc = js["accessors"][skin["inverseBindMatrices"]]
        bv = js["bufferViews"][acc["bufferView"]]
        base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        n = acc["count"]
        buf = bytearray(bin_chunk)
        for j in range(n):
            g = np.eye(4)
            g[:3, :3] = q_to_mat(gq2[j])
            g[:3, 3] = gp2[j]
            ibm = np.linalg.inv(g).T          # glTF stores column-major
            struct.pack_into("<16f", buf, base + j * 64, *[float(v) for v in ibm.reshape(-1)])
        bin_chunk = bytes(buf)
        print(f"  inverseBindMatrices: rewrote {n} matrices to match the new rest")

    write_glb(path, js, bin_chunk)
    print(f"  WROTE {path}")
    return 0


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 1
    rc = 0
    for arg in argv[1:]:
        p = Path(arg)
        if not p.exists():
            print(f"{p}: not found")
            rc = max(rc, 1)
            continue
        rc = max(rc, repair(p))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv))
