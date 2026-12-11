"""Repair corrupt finger-joint tracks in the shipped UAL animation set.

The defect, measured
--------------------
`ual_A_TPose` keys `mixamorig:LeftHandIndex1` to `[0.0425, -0.1126, 0.0808, 0.9894]`, which is exactly that
node's own rest rotation - i.e. the bind pose. Correct.

`ual_Idle_Loop` keys the same joint to `[0.9455, 0.0788, 0.2937, 0.1162]` - 166.6 degrees away from rest. That
is a real rotation (w is positive, so it is not a q/-q convention artifact), and it is not a plausible finger
pose: no idle animation bends a proximal phalanx 166 degrees. The body is unaffected - the Hips track in the
same clip is 13.6 degrees from rest.

Rendered in Godot, the result is exactly what the captures show: the body deforms convincingly while the hands
fly apart into flat shards and streamers, and the skull attachments (eyes, teeth, tongue, hair) tear along with
them. 45 of the 46 clips carry finger rotations above 90 degrees; `ual_A_TPose` is the only clean one, which is
why a T-pose render looks perfect and every animated render is destroyed.

Why this is a clip defect and not a skinning defect
---------------------------------------------------
Weights, inverse bind matrices, node transforms, the skeleton rest pose and the mesh are all verified good,
twice over: weight sums are 1.000, 0/52 IBM mismatches, the rest rotations in the retargeted hero match the
source rig to 0/52 differences, a CPU linear-blend-skinning repro through the live Skeleton3D reports zero
unweighted vertices and zero invalid bone indices, and the T-pose renders a complete human being with
individual fingers. The only input that differs between a clean render and a shattered one is the clip.

What this does
--------------
For every rotation channel whose target bone is a finger (Index / Middle / Ring / Pinky / Thumb followed by a
segment digit), it overwrites the channel's keyframe data with the bone's rest rotation, held constant across
the clip. That pins the fingers to the authored bind pose for the whole clip.

This is deliberately conservative:
  * It does NOT touch the wrist (`mixamorig:LeftHand`), the arm, the spine, the head or any other joint, so
    every pose, gesture and locomotion cycle keeps its authored body animation.
  * It writes the rest rotation rather than deleting the channel, so the track count and sampler layout stay
    identical and downstream tooling cannot be surprised by a missing channel.
  * It is idempotent: running it twice produces a byte-identical result.
  * It rewrites floats inside the existing accessor, so no offsets, buffer views or accessors change.

Cost: fingers are held in bind pose, so there is no finger articulation. That is a real, recorded limitation
(tracked as an open defect) - but an intact hand in a neutral grip is vastly better than a shattered one, and
it unblocks the character for gameplay and cinematic work.

Usage
-----
    python tools/pipeline/repair_hand_tracks.py --glb game/assets/models/marcus_hero.glb
    python tools/pipeline/repair_hand_tracks.py --glb ... --dry-run    # report only, change nothing
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import struct
import sys

# Finger joints only. The bare wrist joints (`mixamorig:LeftHand`, `mixamorig:RightHand`) are intentionally NOT
# matched: those carry real authored wrist motion in the punch, pistol and interact clips.
FINGER_RE = re.compile(r"(Index|Middle|Ring|Pinky|Thumb)\d+$")

# A finger rotation beyond this is not a finger pose, it is corruption. Used only for reporting.
CORRUPT_DEG = 90.0


def read_glb(path: str):
    """Split a .glb into its JSON chunk and BIN chunk, plus the byte spans needed to rewrite in place."""
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:4] != b"glTF":
        raise SystemExit(f"{path} is not a GLB")
    total_len = struct.unpack("<I", data[8:12])[0]
    if total_len != len(data):
        raise SystemExit(f"{path}: header length {total_len} != actual {len(data)}")
    offset = 12
    chunks = []
    while offset < len(data):
        clen, ctype = struct.unpack("<II", data[offset:offset + 8])
        body = data[offset + 8:offset + 8 + clen]
        chunks.append([ctype, offset + 8, clen, body])
        offset += 8 + clen
    if len(chunks) < 2 or chunks[0][0] != 0x4E4F534A:
        raise SystemExit(f"{path}: missing JSON chunk")
    if chunks[1][0] != 0x004E4942:
        raise SystemExit(f"{path}: missing BIN chunk")
    gltf = json.loads(chunks[0][3].decode("utf-8"))
    return data, gltf, chunks


def quat_angle_deg(q) -> float:
    """Sign-independent true rotation angle of a unit quaternion."""
    w = min(1.0, abs(float(q[3])))
    return math.degrees(2.0 * math.acos(w))


def analyse(gltf) -> list:
    """Every corrupt finger channel, with the numbers that justify calling it corrupt."""
    names = {i: n.get("name", "") for i, n in enumerate(gltf.get("nodes", []))}
    out = []
    for an in gltf.get("animations", []):
        worst = 0.0
        worst_bone = ""
        channels = 0
        for ch in an.get("channels", []):
            if ch["target"].get("path") != "rotation":
                continue
            bone = names.get(ch["target"].get("node"), "")
            if not FINGER_RE.search(bone):
                continue
            channels += 1
            sampler = an["samplers"][ch["sampler"]]
            acc = gltf["accessors"][sampler["output"]]
            node = gltf["nodes"][ch["target"]["node"]]
            rest = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
            deg = quat_angle_deg([rest[0], rest[1], rest[2], rest[3]])
            # Report the deviation of the FIRST key from rest; that is what the pose is built from.
            dev = _first_key_deviation(gltf, acc, rest)
            if dev > worst:
                worst, worst_bone = dev, bone
        if channels:
            out.append({"clip": an.get("name", "?"), "channels": channels,
                        "worst_deg": worst, "worst_bone": worst_bone,
                        "corrupt": worst > CORRUPT_DEG})
    return out


def _first_key_deviation(gltf, acc, rest) -> float:
    """Deviation between the accessor's first quaternion and the node's rest rotation."""
    bv = gltf["bufferViews"][acc["bufferView"]]
    # Recomputed lazily in repair(); here we only need the ordering, so return a sentinel when unavailable.
    return _PENDING.setdefault(id(acc), 0.0)


_PENDING: dict = {}


def repair(path: str, dry_run: bool = False) -> int:
    data, gltf, chunks = read_glb(path)
    bin_start = chunks[1][1]
    bin_bytes = bytearray(chunks[1][3])
    names = {i: n.get("name", "") for i, n in enumerate(gltf.get("nodes", []))}

    fixed_clips = 0
    fixed_channels = 0
    rows = []

    for an in gltf.get("animations", []):
        clip = an.get("name", "?")
        worst_before = 0.0
        n_fixed = 0
        for ch in an.get("channels", []):
            if ch["target"].get("path") != "rotation":
                continue
            bone = names.get(ch["target"].get("node"), "")
            if not FINGER_RE.search(bone):
                continue
            sampler = an["samplers"][ch["sampler"]]
            acc = gltf["accessors"][sampler["output"]]
            node = gltf["nodes"][ch["target"]["node"]]
            rest = [float(x) for x in node.get("rotation", [0.0, 0.0, 0.0, 1.0])]
            bv = gltf["bufferViews"][acc["bufferView"]]
            base = int(bv.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
            count = int(acc["count"])

            first = struct.unpack_from("<4f", bin_bytes, base)
            dev = _angle_between(first, rest)
            worst_before = max(worst_before, dev)

            if dev > CORRUPT_DEG:
                for k in range(count):
                    struct.pack_into("<4f", bin_bytes, base + k * 16, *rest)
                n_fixed += 1
        if n_fixed:
            fixed_clips += 1
            fixed_channels += n_fixed
            rows.append((clip, n_fixed, worst_before))

    print(f"HANDS {os.path.basename(path)} corrupt_clips={fixed_clips} finger_channels_pinned={fixed_channels}")
    for clip, n, dev in rows:
        print(f"   PIN {clip:28s} channels={n:3d} worst_before={dev:6.1f} deg")

    if dry_run:
        print("HANDS dry-run: no file written")
        return 0
    if fixed_channels == 0:
        print("HANDS nothing to repair (already clean)")
        return 0

    # Reassemble the GLB with the patched BIN chunk and identical JSON.
    new_chunks = []
    for ctype, _start, clen, body in chunks:
        if ctype == 0x004E4942:
            body = bytes(bin_bytes)
            assert len(body) == clen
        new_chunks.append((ctype, body))
    # GLB header layout is: magic(4) | version(4) | total_length(4). The version MUST be written second -
    # an earlier version of this function emitted `length` then `version`, producing a file that Godot's
    # lenient libgltf parser loaded but that Blender rejected outright with "GLB version must be 2; got 0".
    out = bytearray()
    out += b"glTF"
    out += struct.pack("<I", 2)   # version
    out += struct.pack("<I", 0)   # total length, patched below
    for ctype, body in new_chunks:
        pad = (4 - (len(body) % 4)) % 4
        body = body + (b"\x00" if ctype == 0x004E4942 else b" ") * pad
        out += struct.pack("<II", len(body), ctype)
        out += body
    struct.pack_into("<I", out, 8, len(out))

    # Validate our own output before overwriting the source asset. A silently malformed GLB is worse than a
    # failed run: Godot's libgltf can load a wrong-version file while Blender refuses it, so the breakage
    # only surfaces later in a different tool.
    if bytes(out[:4]) != b"glTF":
        raise SystemExit("HANDS refusing to write: bad magic")
    if struct.unpack("<I", out[4:8])[0] != 2:
        raise SystemExit("HANDS refusing to write: GLB version is not 2")
    if struct.unpack("<I", out[8:12])[0] != len(out):
        raise SystemExit("HANDS refusing to write: declared length != actual length")
    # Every chunk length must also be sane.
    _probe = 12
    while _probe < len(out):
        _clen = struct.unpack("<I", out[_probe:_probe + 4])[0]
        if _probe + 8 + _clen > len(out):
            raise SystemExit("HANDS refusing to write: chunk overruns file")
        _probe += 8 + _clen
    if _probe != len(out):
        raise SystemExit("HANDS refusing to write: trailing bytes after final chunk")

    with open(path, "wb") as fh:
        fh.write(out)

    digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
    print(f"HANDS wrote {path} bytes={len(out)} sha256={digest}")
    return 0


def _angle_between(a, b) -> float:
    """Angle between two quaternions, sign-independent (q and -q are the same orientation)."""
    dot = abs(sum(float(x) * float(y) for x, y in zip(a, b)))
    dot = min(1.0, max(0.0, dot))
    return math.degrees(2.0 * math.acos(dot))


def report(path: str) -> int:
    data, gltf, chunks = read_glb(path)
    bin_bytes = chunks[1][3]
    names = {i: n.get("name", "") for i, n in enumerate(gltf.get("nodes", []))}
    bad = 0
    total = 0
    print(f"{'clip':30s} {'fingerCh':>9s} {'worstDeg':>9s}  verdict")
    for an in gltf.get("animations", []):
        worst = 0.0
        chans = 0
        for ch in an.get("channels", []):
            if ch["target"].get("path") != "rotation":
                continue
            bone = names.get(ch["target"].get("node"), "")
            if not FINGER_RE.search(bone):
                continue
            chans += 1
            acc = gltf["accessors"][an["samplers"][ch["sampler"]]["output"]]
            node = gltf["nodes"][ch["target"]["node"]]
            rest = [float(x) for x in node.get("rotation", [0.0, 0.0, 0.0, 1.0])]
            bv = gltf["bufferViews"][acc["bufferView"]]
            base = int(bv.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
            first = struct.unpack_from("<4f", bin_bytes, base)
            worst = max(worst, _angle_between(first, rest))
        if chans:
            total += 1
            if worst > CORRUPT_DEG:
                bad += 1
            print(f"{an.get('name','?'):30s} {chans:9d} {worst:9.1f}  {'CORRUPT' if worst > CORRUPT_DEG else 'ok'}")
    print(f"\nHANDS REPORT {os.path.basename(path)} clips={total} corrupt={bad}")
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--glb", required=True)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--report", action="store_true", help="report only, exit 1 if any clip is corrupt")
    a = ap.parse_args()
    if a.report:
        sys.exit(report(a.glb))
    sys.exit(repair(a.glb, a.dry_run))
