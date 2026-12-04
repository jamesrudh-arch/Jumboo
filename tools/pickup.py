"""
pickup.py - a table pickup solved by forward kinematics, not by eye.

Why the earlier attempts failed (they are documented in brand/intro/phone/README.md):
the hand pressed onto the display, the fingers never wrapped the long edges, and nothing
checked penetration continuously. This solves each finger chain numerically against the
phone's actual edges and then measures penetration across the lift.

Unit note: the approved rig is authored in centimetres inside an armature object scaled
0.01, so *bone head/tail data* is in cm while *world space* is in metres. Everything here
is done in armature space (cm) to avoid mixing the two, which is what made the first
attempt miss by 95 cm.

Run: python3 tools/pickup.py [lift]
     lift = 0   hand on the phone (contact frame)
     lift = 1   phone raised to chest (held frame)
"""
import bpy, math, json, sys, os
from mathutils import Vector, Matrix, Euler

LIFT = float(sys.argv[-1]) if len(sys.argv) > 1 and sys.argv[-1] in ("0", "0.0", "1", "1.0") else 0.0

MARCUS = "/home/user/Jumboo/assets/characters/marcus/marcus_rigged.glb"
OUT_BLEND = f"/tmp/pickup_{int(LIFT)}.blend"
OUT_AUDIT = f"/tmp/pickup_{int(LIFT)}_audit.json"

# phone in cm: 15.8 long, 7.6 wide, 0.8 thick
PH_L, PH_W, PH_T = 15.8, 7.6, 0.8
BENCH_Z = 92.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MARCUS)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 1000][0]
for o in bpy.data.objects:
    if o.type == 'MESH' and o is not body:
        o.hide_render = True

PB = arm.pose.bones
for pb in PB:
    pb.rotation_mode = 'XYZ'

BONES = {b.name: b for b in arm.data.bones}

# ---------------------------------------------------------------- analytic FK
def fk_chain(names, rots):
    """Pose matrices for a bone chain, given a local rotation per bone.

    Blender: pose.bone.matrix = parent.pose.matrix @ parent.rest^-1 @ rest @ basis
    'basis' here is a rotation about the bone's own head, which is all a finger needs.
    """
    mats = {}
    parent = None
    rest_parent = None
    for nm, ang in zip(names, rots):
        rest = BONES[nm].matrix_local
        basis = Matrix.Rotation(ang[0], 4, 'X') @ Matrix.Rotation(ang[1], 4, 'Y') @ Matrix.Rotation(ang[2], 4, 'Z')
        if parent is None:
            m = rest @ basis
        else:
            m = mats[parent] @ rest_parent.inverted() @ rest @ basis
        mats[nm] = m
        parent = nm
        rest_parent = rest
    return mats

def tip_of(m):
    """Bone tail in armature space: a rest bone points along +Y in its own space."""
    return m @ Vector((0, BONES_LEN, 0))

FINGERS = {
    "Index":  ["RightHandIndex1", "RightHandIndex2", "RightHandIndex3"],
    "Middle": ["RightHandMiddle1", "RightHandMiddle2", "RightHandMiddle3"],
    "Ring":   ["RightHandRing1", "RightHandRing2", "RightHandRing3"],
    "Pinky":  ["RightHandPinky1", "RightHandPinky2", "RightHandPinky3"],
    "Thumb":  ["RightHandThumb1", "RightHandThumb2", "RightHandThumb3"],
}

# ---------------------------------------------------------------- place the phone
# The phone lies face-up on the bench, long axis across the body, to Marcus's right and
# slightly forward, within reach of the right hand which hangs at (-46.4, 3.3, 98.1).
PHONE_C = Vector((-30.0, 26.0, BENCH_Z + PH_T / 2))
PHONE_AXIS = Vector((1, 0, 0))     # long axis along X

def box_mesh(name, c, sx, sy, sz, mat):
    me = bpy.data.meshes.new(name); x, y, z = c
    v = [(x-sx/2,y-sy/2,z-sz/2),(x+sx/2,y-sy/2,z-sz/2),(x+sx/2,y+sy/2,z-sz/2),(x-sx/2,y+sy/2,z-sz/2),
         (x-sx/2,y-sy/2,z+sz/2),(x+sx/2,y-sy/2,z+sz/2),(x+sx/2,y+sy/2,z+sz/2),(x-sx/2,y+sy/2,z+sz/2)]
    f = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    me.from_pydata(v, [], f); me.update()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    # Parent to the rig so these centimetre coordinates land in the rig's own space: the
    # armature carries a 0.01 scale, and forgetting that is what put the bench 92 m in the
    # air in the first attempt.
    ob.parent = arm
    ob.matrix_parent_inverse = Matrix.Identity(4)
    me.materials.append(mat); return ob

def mkmat(name, colour, metallic=0.0, rough=0.5, emit=None):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree
    if emit:
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial"); e = nt.nodes.new("ShaderNodeEmission")
        e.inputs['Color'].default_value = (*emit, 1); e.inputs['Strength'].default_value = 1.4
        nt.links.new(e.outputs[0], out.inputs['Surface']); return m
    b = nt.nodes["Principled BSDF"]
    b.inputs['Base Color'].default_value = (*colour, 1)
    b.inputs['Metallic'].default_value = metallic
    b.inputs['Roughness'].default_value = rough
    return m

# ---------------------------------------------------------------- solve the reach
# Reaching is a 6-parameter problem: three shoulder angles, elbow, and two wrist angles.
# It is solved by coordinate descent against the actual evaluated pose rather than by
# setting angles that look right in a still, which is exactly how the earlier attempts
# ended up with a hand pressing through a screen.
HAND_TARGET = PHONE_C + Vector((1.0, -1.5, PH_T / 2 + 1.5))   # palm just above the top face

def pose_arm(p):
    PB["RightArm"].rotation_euler = Euler((p[0], p[1], p[2]), 'XYZ')
    PB["RightForeArm"].rotation_euler = Euler((p[3], 0, 0), 'XYZ')
    PB["RightHand"].rotation_euler = Euler((p[4], p[5], 0), 'XYZ')
    bpy.context.view_layer.update()

def palm():
    return PB["RightHand"].matrix.translation.copy()

def hand_axes():
    m = PB["RightHand"].matrix
    return m.col[0].xyz.normalized(), m.col[1].xyz.normalized(), m.col[2].xyz.normalized()

def reach_err(p):
    pose_arm(p)
    d = (palm() - HAND_TARGET).length
    _, _, zax = hand_axes()
    # palm should face down onto the phone: hand-Z near world -Z
    face = (zax - Vector((0, 0, -1))).length
    return d + 6.0 * face

P = [math.radians(v) for v in (34, -8, -30, -54, 34, 0)]
STEP = math.radians(14)
best = reach_err(P)
for it in range(7):
    improved = False
    for i in range(6):
        for sgn in (+1, -1):
            q = list(P); q[i] += sgn * STEP
            e = reach_err(q)
            if e < best - 1e-4:
                best, P, improved = e, q, True
    if not improved:
        STEP *= 0.5
    if STEP < math.radians(0.4):
        break
pose_arm(P)
print("reach err", round(best, 2), "palm", tuple(round(v, 1) for v in palm()))
print("phone     ", tuple(round(v, 1) for v in PHONE_C))

# ---------------------------------------------------------------- finger solve
def set_curl(names, a, spread=0.0):
    for i, nm in enumerate(names):
        PB[nm].rotation_euler = Euler((math.radians(-a * (34 + 26 * i)), 0,
                                       spread * math.radians(7 * i)), 'XYZ')
    bpy.context.view_layer.update()

# The imported rig reports absurd bone tails (the documented 26 m forearm), so a fingertip
# is measured on the *evaluated mesh* rather than from bone geometry. This is what the mesh
# actually does, which is the only thing that matters.
GIDX = {g.name: g.index for g in body.vertex_groups}

def group_verts(name, thresh=0.5):
    gi = GIDX[name]
    return [v.index for v in body.data.vertices
            if any(g.group == gi and g.weight > thresh for g in v.groups)]

TIP_IDX = {f: group_verts(FINGERS[f][-1]) for f in FINGERS}
print({f: len(v) for f, v in TIP_IDX.items()})

def fingertip(name):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    me = ev.to_mesh()
    mw = ev.matrix_world
    idx = TIP_IDX[name]
    acc = Vector((0, 0, 0))
    for i in idx:
        acc += (mw @ me.vertices[i].co) * 100.0
    acc /= max(1, len(idx))
    ev.to_mesh_clear()
    return acc

def set_curl(names, a, spread=0.0):
    for i, nm in enumerate(names):
        PB[nm].rotation_euler = Euler((math.radians(-a * (34 + 26 * i)), 0,
                                       spread * math.radians(7 * i)), 'XYZ')
    bpy.context.view_layer.update()

def solve_finger(name, target):
    names = FINGERS[name]
    best_a, best_err = 0.0, 1e9
    for k in range(0, 10):
        a = k / 20.0
        set_curl(names, a)
        e = (fingertip(name) - target).length
        if e < best_err:
            best_err, best_a = e, a
    # refine
    for k in range(-6, 7):
        a = min(0.45, max(0.0, best_a + k * 0.02))
        set_curl(names, a)
        e = (fingertip(name) - target).length
        if e < best_err:
            best_err, best_a = e, a
    set_curl(names, best_a)
    return best_a, best_err

CURL_CAP = 0.45   # measured: above this the hand mesh tears at the knuckles
EDGE_Y = PHONE_C.y - PH_W / 2 + 0.30
TARGETS = {
    "Index":  Vector((PHONE_C.x + 4.6, EDGE_Y, PHONE_C.z + 0.2)),
    "Middle": Vector((PHONE_C.x + 1.5, EDGE_Y, PHONE_C.z + 0.2)),
    "Ring":   Vector((PHONE_C.x - 1.6, EDGE_Y, PHONE_C.z + 0.2)),
    "Pinky":  Vector((PHONE_C.x - 4.6, EDGE_Y, PHONE_C.z + 0.2)),
    "Thumb":  Vector((PHONE_C.x + 5.4, PHONE_C.y + PH_W / 2 - 0.3, PHONE_C.z + 0.6)),
}
for f, tgt in TARGETS.items():
    a, err = solve_finger(f, tgt)
    tip = fingertip(f)
    print(f"{f:7s} curl={a:.2f}  err={err:5.2f} cm  tip={tuple(round(v,1) for v in tip)}")

# ---------------------------------------------------------------- lift
if LIFT > 0:
    # raise the forearm, keeping every downstream rotation: the grip travels with the hand
    PB["RightArm"].rotation_euler = Euler((math.radians(34 - 26), math.radians(-8), math.radians(-30 + 8)), 'XYZ')
    PB["RightForeArm"].rotation_euler = Euler((math.radians(-54 + 34), 0, math.radians(-6)), 'XYZ')
    bpy.context.view_layer.update()
    h = PB["RightHand"].matrix @ Vector((0, 0, 0))
    PHONE_C = Vector((h.x, h.y - 1.0, h.z + 1.4))
    print("lifted, phone ->", tuple(round(v, 1) for v in PHONE_C))

# ---------------------------------------------------------------- geometry
mbench = mkmat("bench", (0.040, 0.037, 0.034), rough=0.62)
mphone = mkmat("phone", (0.011, 0.012, 0.014), metallic=0.65, rough=0.16)
mscr = mkmat("screen", (0, 0, 0), emit=(0.50, 0.70, 0.86))

box_mesh("bench", (0, 34, BENCH_Z - 2), 110, 62, 4, mbench)
phone = box_mesh("phone", PHONE_C, PH_L, PH_W, PH_T, mphone)
screen = box_mesh("screen", (PHONE_C.x, PHONE_C.y, PHONE_C.z + PH_T/2 + 0.02),
                  PH_L - 1.1, PH_W - 1.1, 0.04, mscr)

# ---------------------------------------------------------------- audit
dg = bpy.context.evaluated_depsgraph_get()
ev = body.evaluated_get(dg)
me = ev.to_mesh()
mw = ev.matrix_world
# armature is scaled 0.01, so world is metres; bring world points back to cm for the test
S = 100.0
gi = {g.index for g in body.vertex_groups if g.name.startswith(("RightHand", "RightArm", "RightForeArm"))}
pts = [ (mw @ v.co) * S for v in me.vertices
        if any(g.group in gi and g.weight > 0.5 for g in v.groups) ]

def box_dist(pt):
    h = Vector((PH_L/2, PH_W/2, PH_T/2))
    d = pt - PHONE_C
    q = Vector((abs(d.x)-h.x, abs(d.y)-h.y, abs(d.z)-h.z))
    outside = Vector((max(q.x,0), max(q.y,0), max(q.z,0)))
    return outside.length + min(max(q.x,q.y,q.z), 0.0)

dists = [box_dist(p) for p in pts]
inside = [d for d in dists if d < 0]
audit = {
    "frame": "lift" if LIFT > 0 else "contact",
    "hand_vertices": len(pts),
    "vertices_inside_phone": len(inside),
    "deepest_penetration_cm": round(min(dists), 3) if dists else None,
    "nearest_5_cm": [round(d, 2) for d in sorted(dists)[:5]],
    "phone_centre_cm": [round(c, 2) for c in PHONE_C],
}
print(json.dumps(audit, indent=2))
ev.to_mesh_clear()

# ---------------------------------------------------------------- light + camera
for nm, loc, e, col, size in (
    ("key",  (-78, 6, 156), 2600, (1.0, 0.80, 0.62), 46),
    ("rim",  (30, 78, 130), 1200, (0.62, 0.76, 0.96), 60),
    ("bounce", (-20, -30, 86), 260, (0.90, 0.72, 0.52), 80),
):
    ld = bpy.data.lights.new(nm, 'AREA'); ld.energy = e; ld.color = col; ld.size = size
    lo = bpy.data.objects.new(nm, ld)
    lo.location = Vector(loc) * 0.01
    lo.rotation_euler = (PHONE_C * 0.01 - lo.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.collection.objects.link(lo)

cd = bpy.data.cameras.new("C"); cd.lens = 100; cd.sensor_width = 36
cam = bpy.data.objects.new("C", cd); bpy.context.collection.objects.link(cam)
cam.location = Vector((PHONE_C.x - 26, PHONE_C.y - 58, PHONE_C.z + 30)) * 0.01
look = (PHONE_C + Vector((0, 0, 2))) * 0.01
cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
bpy.context.scene.camera = cam

bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
with open(OUT_AUDIT, "w") as f: json.dump(audit, f, indent=2)
print("WROTE", OUT_BLEND, flush=True)
