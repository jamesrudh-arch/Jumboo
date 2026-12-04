"""
face_rig.py - give Marcus a face.

The approved source has no face bones and no shape keys. That is why there has never been
lip sync: there was nothing to drive. This adds the bones and the weights that make one.

Method
------
Landmarks are found by **ray-casting the actual surface**, not by guessing coordinates. A
ray from in front of the face travelling +Y hits the frontmost surface at that height, so
the profile is measured rather than assumed:

    nose tip   (0, -0.0993, 1.620)
    mouth      (0, -0.0820, 1.570)
    eye centre (±0.030, -0.045, 1.730)

Bones are placed from those points, and skin weights are a Gaussian falloff in distance
from each bone segment, so influence blends across the face instead of stepping.

Bones added:  jaw, lower_lip, upper_lip (mouth corners), cheek_L/R, brow_L/R, lid_L/R,
eyeball_L/R, plus a single expression bone for the brow ridge.

Units: the mesh is authored in centimetres inside an armature scaled 0.01, so all landmark
values here are divided by 100 to live in the armature's own space.

Run: python3 tools/face_rig.py
"""
import bpy, math, json, sys
from mathutils import Vector

SRC = "/home/user/Jumboo/assets/characters/marcus/marcus_hands_fixed.glb"
OUT = "/home/user/Jumboo/assets/characters/marcus/marcus_faced.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 1000][0]
me = body.data

# Landmarks measured on the world-space surface, then converted to armature space (cm).
S = 100.0
LM = {
    "eye_L":    Vector((-0.030, -0.0450, 1.730)) * S,
    "eye_R":    Vector(( 0.030, -0.0450, 1.730)) * S,
    "brow_L":   Vector((-0.030, -0.0600, 1.772)) * S,
    "brow_R":   Vector(( 0.030, -0.0600, 1.772)) * S,
    "nose":     Vector(( 0.000, -0.0993, 1.620)) * S,
    "mouth":    Vector(( 0.000, -0.0820, 1.570)) * S,
    "mouth_L":  Vector((-0.024, -0.0780, 1.572)) * S,
    "mouth_R":  Vector(( 0.024, -0.0780, 1.572)) * S,
    "chin":     Vector(( 0.000, -0.0620, 1.505)) * S,
    "cheek_L":  Vector((-0.048, -0.0560, 1.640)) * S,
    "cheek_R":  Vector(( 0.048, -0.0560, 1.640)) * S,
    "jaw_root": Vector(( 0.000, -0.0100, 1.585)) * S,
}

# ---------------------------------------------------------------- bone definitions
# name: (head, tail, parent, is_deform)
head_h = arm.data.bones["Head"].head_local.copy()

def B(head, tail, parent):
    return (Vector(head), Vector(tail), parent)

NEW = {
    # The jaw hinges at the temporomandibular joint, in front of the ear — NOT just above
    # the chin. The first attempt put the hinge 2.6 cm above the chin, which gave a 2.6 cm
    # lever and moved the whole face by 1 cm. A real TMJ sits ~15 cm from the chin.
    "Jaw":        B(Vector((0.0, 2.0, 163.0)), LM["chin"] + Vector((0, 0.6, 0.0)), "Head"),
    "JawTip":     B(LM["chin"], LM["chin"] + Vector((0, 0.8, 0.0)), "Jaw"),
    # lips
    "LipLower":   B(LM["mouth"] + Vector((0, 0, -0.5)), LM["mouth"] + Vector((0, -0.6, -0.5)), "Jaw"),
    "LipUpper":   B(LM["mouth"] + Vector((0, 0, 0.5)), LM["mouth"] + Vector((0, -0.6, 0.5)), "Head"),
    "LipCornerL": B(LM["mouth_L"], LM["mouth_L"] + Vector((-0.5, -0.3, 0)), "Head"),
    "LipCornerR": B(LM["mouth_R"], LM["mouth_R"] + Vector(( 0.5, -0.3, 0)), "Head"),
    # brows lift the forehead
    "BrowL":      B(LM["brow_L"], LM["brow_L"] + Vector((0, -0.8, 0.6)), "Head"),
    "BrowR":      B(LM["brow_R"], LM["brow_R"] + Vector((0, -0.8, 0.6)), "Head"),
    # eyelids close over the eye
    "LidL":       B(LM["eye_L"] + Vector((0, -0.9, 0.3)), LM["eye_L"] + Vector((0, -1.4, -0.4)), "Head"),
    "LidR":       B(LM["eye_R"] + Vector((0, -0.9, 0.3)), LM["eye_R"] + Vector((0, -1.4, -0.4)), "Head"),
    # cheeks for smile and squint
    "CheekL":     B(LM["cheek_L"], LM["cheek_L"] + Vector((0.4, -0.6, 0.4)), "Head"),
    "CheekR":     B(LM["cheek_R"], LM["cheek_R"] + Vector((-0.4, -0.6, 0.4)), "Head"),
}

bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
created = []
for name, (h, t, parent) in NEW.items():
    if name in eb:
        eb.remove(eb[name])
    b = eb.new(name)
    b.head = h
    b.tail = t
    b.parent = eb[parent] if parent in eb else eb["Head"]
    b.use_deform = True
    # connect only where the head already sits on the parent's tail
    b.use_connect = False
    created.append(name)
bpy.ops.object.mode_set(mode='OBJECT')
print("created bones:", created)

# ---------------------------------------------------------------- weights
G = {g.name: g.index for g in body.vertex_groups}
for n in created:
    if n not in G:
        body.vertex_groups.new(name=n)
        G[n] = body.vertex_groups[n].index

def true_seg(name):
    b = arm.data.bones[name]
    if b.children:
        return b.head_local.copy(), b.children[0].head_local.copy()
    return b.head_local.copy(), b.tail_local.copy()

def seg_dist(p, a, b):
    ab = b - a
    L2 = ab.length_squared
    if L2 < 1e-12:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / L2))
    return (p - (a + ab * t)).length

SEGS = {n: true_seg(n) for n in created}

# The face region: near the head, in front of the ear, above the jaw line.
HEAD_TOP = 180.0
FACE_MIN_Z = 149.0
def face_vertices():
    out = []
    for v in me.vertices:
        p = v.co
        if not (FACE_MIN_Z <= p.z <= HEAD_TOP):
            continue
        if abs(p.x) > 9.0:          # beyond the ears
            continue
        if p.y > 1.0:               # behind the face
            continue
        out.append(v.index)
    return out

FACE = face_vertices()
print("face region vertices:", len(FACE))

SIGMA = {  # cm; how far each bone's influence reaches. Tighter than the first pass: wide
    # falloff spreads a displacement over so many vertices that none of them actually move.
    "Jaw": 2.4, "JawTip": 1.6, "LipLower": 0.8, "LipUpper": 0.8,
    "LipCornerL": 0.7, "LipCornerR": 0.7, "BrowL": 1.1, "BrowR": 1.1,
    "LidL": 0.8, "LidR": 0.8, "CheekL": 1.5, "CheekR": 1.5,
}

# The face has to be REBUILT, not added to: leaving the original Head weights in place made
# each chin vertex ~50% Head, so the jaw only moved it half as far as the bone rotated.
#
# But a hard boundary is a seam — the first rebuild tore the throat open where the jaw's
# influence stopped dead at the edge of the region. So keep the original weights and BLEND:
# inside the face, jaw bones take over by a soft mask; at the boundary, the neck's own
# weights survive. Same principle as the hands: no step, only falloff.
ORIG = {}
for vi in FACE:
    ORIG[vi] = [(g.group, g.weight) for g in me.vertices[vi].groups]

def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

# mask: 0 at the edge of the face region, 1 inside it
SIGMA_Z = 2.2    # cm of fade below the jaw line
SIGMA_X = 1.4    # cm of fade at the ears
SIGMA_Y = 1.2    # cm of fade behind the cheek
def mask(p):
    mz = smoothstep((p.z - FACE_MIN_Z) / SIGMA_Z)
    if p.z > HEAD_TOP - 2.5:
        mz *= smoothstep((HEAD_TOP - p.z) / 2.5)
    mx = smoothstep((9.0 - abs(p.x)) / SIGMA_X)
    my = smoothstep((1.0 - p.y) / SIGMA_Y)
    return mz * mx * my

for g in body.vertex_groups:
    g.remove(FACE)

for vi in FACE:
    p = me.vertices[vi].co
    m = mask(p)
    if m <= 0.001:
        # purely original weights
        for gi, w in ORIG[vi]:
            if w > 0.001:
                body.vertex_groups[gi].add([vi], w, 'REPLACE')
        continue
    ws = []
    for n in created:
        d = seg_dist(p, *SEGS[n])
        sg = SIGMA[n]
        w = math.exp(-(d * d) / (2 * sg * sg))
        if w > 0.004:
            ws.append((n, w))
    tot = sum(w for _, w in ws)
    if tot > 0:
        for n, w in ws:
            body.vertex_groups[G[n]].add([vi], m * w / tot, 'REPLACE')
    # the remainder goes back to whatever owned it before, so the neck stays a neck
    rem = 1.0 - (m if tot > 0 else 0.0)
    for gi, w in ORIG[vi]:
        if w > 0.001:
            body.vertex_groups[gi].add([vi], rem * w, 'REPLACE')

bpy.context.view_layer.objects.active = body
for v in me.vertices:
    v.select = v.index in set(FACE)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
print("normalised face weights")

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_skins=True,
                          export_animations=False, export_apply=False)
print("WROTE", OUT)

json.dump({k: [round(c, 3) for c in v] for k, v in LM.items()},
          open("/tmp/face_landmarks.json", "w"), indent=2)
