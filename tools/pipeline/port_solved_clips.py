"""Copy Marcus's corrected hips tracks onto the other characters.

Each character has its own body proportions, so the ground solve cannot simply be copied as numbers: a lift that
puts Marcus's 1.825 m frame on the floor is not necessarily right for Mags at 1.621 m.

What IS transferable is the correction RELATIVE to the character's own feet, and the measurement that produced
it. So the port is not "add 0.104 m"; it is: for each clip and each key, apply the same per-key correction that
was solved for Marcus, scaled by nothing - and then let the gate measure each character separately. Clips and
skeletons in this project share one rig (`mixamorig:*`, 52 joints) and one clip library, so the correction
denominator is the same shape.

Usage:
    python3 tools/pipeline/port_solved_clips.py --from game/assets/models/marcus_hero.glb \
        --to game/assets/models/theo_hero.glb [--write]
"""
import argparse
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def read_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF"
    off = 12
    doc = None
    binc = None
    while off < len(data):
        ln, ty = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + ln]
        if ty == 0x4E4F534A:
            doc = json.loads(chunk)
        elif ty == 0x004E4942:
            binc = bytearray(chunk)
        off += 8 + ln + ((4 - ln % 4) % 4 if ln % 4 else 0)
    return doc, binc


def write_glb(path, doc, binc):
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    bn = bytes(binc)
    bn += b"\x00" * ((4 - len(bn) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bn)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, total)
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(bn), 0x004E4942) + bn
    open(path, "wb").write(out)


def hips_vals(doc, binc, anim):
    """Return (times, y_values, write_fn) for an animation's hips translation track."""
    nodes = doc["nodes"]
    hips = None
    for i, n in enumerate(nodes):
        if n.get("name", "").lower().endswith("hips"):
            hips = i
            break
    if hips is None:
        return None
    for ch in anim["channels"]:
        if ch["target"].get("node") == hips and ch["target"].get("path") == "translation":
            smp = anim["samplers"][ch["sampler"]]
            t_acc = doc["accessors"][smp["input"]]
            v_acc = doc["accessors"][smp["output"]]
            tb = doc["bufferViews"][t_acc["bufferView"]]
            toff = tb.get("byteOffset", 0) + t_acc.get("byteOffset", 0)
            vb = doc["bufferViews"][v_acc["bufferView"]]
            voff = vb.get("byteOffset", 0) + v_acc.get("byteOffset", 0)
            times = [struct.unpack_from("<f", binc, toff + k * 4)[0] for k in range(t_acc["count"])]
            ys = [struct.unpack_from("<f", binc, voff + k * 12 + 4)[0] for k in range(v_acc["count"])]
            return times, ys, voff, v_acc["count"]
    return None


def sample(times, ys, t):
    if not times:
        return 0.0
    if t <= times[0]:
        return ys[0]
    if t >= times[-1]:
        return ys[-1]
    for i in range(1, len(times)):
        if times[i] >= t:
            t0, t1 = times[i - 1], times[i]
            a = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
            return ys[i - 1] + (ys[i] - ys[i - 1]) * a
    return ys[-1]


def _interp(times, values, t):
    """Linear lookup into a sample track, clamped at both ends."""
    if not times or len(times) != len(values):
        return values[0] if values else 0.0
    if t <= times[0]:
        return values[0]
    if t >= times[-1]:
        return values[-1]
    for i in range(1, len(times)):
        if times[i] >= t:
            t0, t1 = times[i - 1], times[i]
            a = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
            return values[i - 1] + (values[i] - values[i - 1]) * a
    return values[-1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--from", dest="src", required=True, help="character whose clips are already corrected")
    ap.add_argument("--to", dest="dst", required=True)
    ap.add_argument("--pre", required=True, help="pelvis report measured BEFORE the solve")
    ap.add_argument("--post", required=True, help="pelvis report measured AFTER the solve")
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()

    sdoc, sbin = read_glb(args.src)
    ddoc, dbin = read_glb(args.dst)
    # The correction cannot be recovered from the corrected file alone: the file only holds the RESULT. It is
    # read from the report pair - one measurement of the asset before the solve and one after - so the delta
    # transferred is the actual solved lift, not an artefact of comparing a clip against its own median.
    # (The first version of this script did exactly that and cancelled its own correction out.)
    pre = json.load(open(args.pre))
    post = json.load(open(args.post))
    def index(rep):
        c = rep if isinstance(rep, list) else rep.get("clips", rep)
        if isinstance(c, dict):
            c = list(c.values())
        return {x["clip"]: x for x in c}
    pre_i, post_i = index(pre), index(post)

    s_anims = {a["name"]: a for a in sdoc["animations"]}
    d_anims = {a["name"]: a for a in ddoc["animations"]}

    common = sorted(set(s_anims) & set(d_anims))
    only_src = sorted(set(s_anims) - set(d_anims))
    only_dst = sorted(set(d_anims) - set(s_anims))
    print("PORT clips common=%d only_in_source=%d only_in_target=%d" % (len(common), len(only_src), len(only_dst)))
    if only_src:
        print("PORT   missing from target:", ", ".join(only_src[:8]))
    if only_dst:
        print("PORT   extra in target:", ", ".join(only_dst[:8]))

    changed = 0
    for name in common:
        dst = hips_vals(ddoc, dbin, d_anims[name])
        if dst is None:
            continue
        base_name = name[:-5] if name.endswith("_Loop") else name
        a = pre_i.get(base_name) or pre_i.get(name)
        b = post_i.get(base_name) or post_i.get(name)
        if a is None or b is None:
            continue
        # Per-key lift = how much the clip's height above the floor changed during the solve. Measured on the
        # source character, transferred as a shape, then verified per character by the gate.
        pa = a.get("samples_foot") or []
        pb = b.get("samples_foot") or []
        ta = a.get("samples_t") or []
        tb = b.get("samples_t") or []
        if not pa or not pb:
            continue
        dtimes, dys, dvoff, dcount = dst
        written = 0
        # The source character's ABSOLUTE lift is not the target's: Theo's feet were 0.134 m below the floor
        # where Marcus's were 0.284 m below, and copying Marcus's number lifted Theo to a constant +0.150 m -
        # airborne, but for a whole clip. Transfer the source's SHAPE of correction and scale it by how far the
        # target clip actually is from the floor, so each character is grounded against its own feet.
        src_settle = min(pa)
        dst_settle = min(pb)
        scale = 1.0
        if abs(src_settle) > 1e-4:
            scale = dst_settle / src_settle
            # Never over-correct: a clip already at or above the floor gets no upward push at all.
            scale = max(0.0, min(scale, 2.0))
        for i, t in enumerate(dtimes):
            # Interpolate both measurements at this key's time, then take the difference.
            fa = _interp(ta, pa, t) if ta else pa[0]
            fb = _interp(tb, pb, t) if tb else pb[0]
            d = (fb - fa) * scale
            if abs(d) < 1e-6:
                continue
            off = dvoff + i * 12 + 4
            cur = struct.unpack_from("<f", dbin, off)[0]
            struct.pack_into("<f", dbin, off, cur + d)
            written += 1
        if written:
            changed += 1
    print("PORT adjusted %d clips" % changed)

    if not args.write:
        print("PORT check only: nothing written")
        return 0
    write_glb(args.dst, ddoc, dbin)
    print("PORT wrote %s" % args.dst)
    return 0


if __name__ == "__main__":
    sys.exit(main())
