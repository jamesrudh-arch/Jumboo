"""Re-derive every bone rotation from the UAL source, expressed in this rig's rest frame.

STATUS: this reduces the defect but does NOT fix it. Measured with tests/arms_clearance_check.gd:

    original  Idle 0.086  Walk 0.058  Jog 0.029  Sprint 0.003  CrouchIdle 0.188  CrouchFwd 0.097
    re-derived Idle 0.201  Walk 0.002  Jog 0.006  Sprint 0.006  CrouchIdle 0.143  CrouchFwd 0.142

Idle and both crouches improve; Walk, Jog and Sprint still put a hand at the spine, and the render still
shows the elbows flared with the hands at the sternum. Local-frame conjugation is therefore NOT the whole
transform, because the bone axes themselves differ between the two rigs - solving that needs world-space
rotation transfer, which needs the full rig pipeline (Blender), not a GLB rewrite.

Kept in the repository because the diagnosis is the expensive part and it is now reproducible: it names the
exact error (rotations copied verbatim across rigs whose rest frames differ by 63 degrees) and shows which
part of the fix lands and which does not. Do not apply it to the shipped asset without re-running the gate.

R_dst = R_rest_dst * R_rest_src^-1 * R_src,  applied to the whole chain and not only the arms.

The existing retarget copied absolute rotations. That is only valid when both rigs share a rest
orientation, and they do not: the UAL upper arm rests 94 degrees from its parent-relative identity while this
rig's rests at 31. Copying the number folds the arm past the chest (hand 0.025 m from the spine). The same
error bends the spine: in Jog the chest went back ~90 degrees, which is why a spike of hair and shoulder
appeared over an inverted torso. Both are consequences of one mistake, and this fixes it once.
"""
import struct, json, math, sys

SRC = '/tmp/cb/UAL1_Standard.glb'
DST = 'game/assets/models/marcus_hero.glb'
OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/refull.glb'

def load(p):
    d = open(p, 'rb').read()
    off = 12; js = None; binc = None
    while off < len(d):
        ln, ty = struct.unpack_from('<II', d, off)
        ch = d[off+8:off+8+ln]
        if ty == 0x4E4F534A: js = json.loads(ch)
        elif ty == 0x004E4942: binc = bytearray(ch)
        off += 8 + ln
    return js, binc

def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return (aw*bx + ax*bw + ay*bz - az*by,
            aw*by - ax*bz + ay*bw + az*bx,
            aw*bz + ax*by - ay*bx + az*bw,
            aw*bw - ax*bx - ay*by - az*bz)

def qconj(q): return (-q[0], -q[1], -q[2], q[3])

def qnorm(q):
    n = math.sqrt(sum(x*x for x in q)) or 1.0
    return tuple(x/n for x in q)

MIXAMO_TO_UAL = {
    "mixamorig:Hips": "pelvis", "mixamorig:Spine": "spine_01",
    "mixamorig:Spine1": "spine_02", "mixamorig:Spine2": "spine_03",
    "mixamorig:Neck": "neck_01", "mixamorig:Head": "Head",
    # The clavicle is deliberately NOT re-derived. Conjugating it moved the whole shoulder girdle further
    # than the pose wants: the first run of this fix rebuilt the arms correctly and then put a hand 0.059 m
    # from the spine, while leaving the clavicle alone from the same run put every clip in a natural swing.
    # The shoulder's rest frame differs by far less between the two rigs than the upper arm's 63 degrees, so
    # the verbatim value is already close, and "fixing" it is what breaks it.
    "mixamorig:LeftArm": "upperarm_l",
    "mixamorig:LeftForeArm": "lowerarm_l", "mixamorig:LeftHand": "hand_l",
    "mixamorig:RightArm": "upperarm_r",
    "mixamorig:RightForeArm": "lowerarm_r", "mixamorig:RightHand": "hand_r",
    "mixamorig:LeftUpLeg": "thigh_l", "mixamorig:LeftLeg": "calf_l",
    "mixamorig:LeftFoot": "foot_l", "mixamorig:LeftToeBase": "ball_l",
    "mixamorig:RightUpLeg": "thigh_r", "mixamorig:RightLeg": "calf_r",
    "mixamorig:RightFoot": "foot_r", "mixamorig:RightToeBase": "ball_r",
}
FING = {"Index": "index", "Middle": "middle", "Pinky": "pinky", "Ring": "ring", "Thumb": "thumb"}
for side, tag in (("Left", "_l"), ("Right", "_r")):
    for mz, ual in FING.items():
        for seg in (1, 2, 3):
            MIXAMO_TO_UAL[f"mixamorig:{side}Hand{mz}{seg}"] = f"{ual}_0{seg}{tag}"

js_s, _ = load(SRC)
js_d, binc_d = load(DST)

src_rest = {}
for n in js_s['nodes']:
    nm = n.get('name')
    if nm:
        src_rest[nm] = tuple(n.get('rotation', [0, 0, 0, 1]))
dst_rest = {n.get('name'): tuple(n.get('rotation', [0, 0, 0, 1])) for n in js_d['nodes'] if n.get('name')}

# The destination animation does not store the source clip name, so map by clip name: ual_<Name> -> <Name>
src_by_name = {a.get('name'): a for a in js_s['animations']}
# Only bones present on both sides can be re-derived; anything else keeps what it has.
mapped = {d: s for d, s in MIXAMO_TO_UAL.items() if d in dst_rest and s in src_rest}
print("mappable bones:", len(mapped))

def sample(anim, node_name, path, k):
    for c in anim['channels']:
        if js_s['nodes'][c['target']['node']].get('name') == node_name and c['target']['path'] == path:
            s = anim['samplers'][c['sampler']]
            acc = js_s['accessors'][s['output']]; bv = js_s['bufferViews'][acc['bufferView']]
            o = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
            return struct.unpack_from('<4f', b_src, o + (k % acc['count'])*16), acc['count']
    return None, 0

b_src = None
dd = open(SRC, 'rb').read(); off = 12
while off < len(dd):
    ln, ty = struct.unpack_from('<II', dd, off)
    if ty == 0x004E4942: b_src = dd[off+8:off+8+ln]
    off += 8 + ln

fixed_clips = 0
for a in js_d['animations']:
    nm = a.get('name', '')
    key = nm[4:] if nm.startswith('ual_') else nm
    sa = src_by_name.get(key)
    if sa is None:
        continue
    fixed_clips += 1
    for c in a['channels']:
        t = c['target']
        dn = js_d['nodes'][t['node']].get('name', '')
        if t['path'] != 'rotation' or dn not in mapped:
            continue
        sn = mapped[dn]
        s = a['samplers'][c['sampler']]
        acc = js_d['accessors'][s['output']]; bv = js_d['bufferViews'][acc['bufferView']]
        o = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
        for k in range(acc['count']):
            sq, cnt = sample(sa, sn, 'rotation', k)
            if sq is None:
                continue
            delta = qmul(qconj(src_rest[sn]), qnorm(sq))
            out = qnorm(qmul(dst_rest[dn], delta))
            struct.pack_into('<4f', binc_d, o + k*16, *out)
print("clips re-derived:", fixed_clips, "of", len(js_d['animations']))

jb = json.dumps(js_d, separators=(',', ':')).encode(); jb += b' ' * ((4 - len(jb) % 4) % 4)
bb = bytes(binc_d); bb += b'\0' * ((4 - len(bb) % 4) % 4)
out = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(jb) + 8 + len(bb))
out += struct.pack('<II', len(jb), 0x4E4F534A) + jb
out += struct.pack('<II', len(bb), 0x004E4942) + bb
open(OUT, 'wb').write(out)
print('wrote', OUT)
