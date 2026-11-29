"""
fix_hand_weights.py - repair Marcus's hands.

Two defects measured on the approved source:

1. RIGHT hand, joints tear. 6,291 of the hand's vertices are weighted to a single bone with
   no falloff. A hard boundary between a 100%-bone-A vertex and a 100%-bone-B vertex is a
   seam: rotate the joint and the edge across it stretches without limit (measured 3.43x).
   The fix is not more curl or a cleverer pose — it is smooth weights across every joint.

2. LEFT hand, no finger weights at all. All fifteen LeftHand* bones exist and nothing is
   weighted to them, so the left hand is a rigid slab. Fixed by mirroring the repaired
   right-hand weights onto the left.

Weights only. The mesh, the rig and the appearance are untouched, which matters: the
approved appearance is not ours to change.

Run: python3 tools/fix_hand_weights.py [--out PATH]
"""
import bpy, math, sys, json
from mathutils import Vector

SRC = "/home/user/Jumboo/assets/characters/marcus/marcus_rigged.glb"
OUT = "/home/user/Jumboo/assets/characters/marcus/marcus_hands_fixed.glb"
for i, a in enumerate(sys.argv):
    if a == "--out":
        OUT = sys.argv[i + 1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 1000][0]

G = {g.name: g.index for g in body.vertex_groups}
me = body.data

RIGHT = [n for n in G if n.startswith("RightHand") or n == "RightForeArm"]
LEFT = [n for n in G if n.startswith("LeftHand") or n == "LeftForeArm"]


# ------------------------------------------------------------------ measurement
def hand_edges(is_hand):
    hv = {v.index for v in me.vertices if is_hand(v)}
    e = [(x.vertices[0], x.vertices[1]) for x in me.edges
         if x.vertices[0] in hv and x.vertices[1] in hv]
    rest = []
    for a, b in e:
        d = (me.vertices[a].co - me.vertices[b].co).length
        rest.append(d)
    return e, rest


def in_group(v, names, thresh=0.1):
    gi = {G[n] for n in names if n in G}
    return any(g.group in gi and g.weight > thresh for g in v.groups)


def measure(curl=1.0):
    """Worst edge stretch in the hand at a given finger curl."""
    PB = arm.pose.bones
    for pb in PB:
        pb.rotation_mode = 'XYZ'
    for side in ("Right", "Left"):
        for f in ("Index", "Middle", "Ring", "Pinky"):
            for i, s in enumerate(("1", "2", "3")):
                nm = f"{side}Hand{f}{s}"
                if nm in PB:
                    PB[nm].rotation_euler = (math.radians(-curl * (34 + 26 * i)), 0, 0)
        for i, s in enumerate(("1", "2", "3")):
            nm = f"{side}HandThumb{s}"
            if nm in PB:
                PB[nm].rotation_euler = (math.radians(-curl * 30), 0, 0)
    bpy.context.view_layer.update()

    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    m2 = ev.to_mesh()
    out = {}
    for side, names in (("R", RIGHT), ("L", LEFT)):
        e, rest = hand_edges(lambda v: in_group(v, names))
        rs = []
        for (a, b), r0 in zip(e, rest):
            if r0 < 1e-9:
                continue
            rs.append((m2.vertices[a].co - m2.vertices[b].co).length / r0)
        rs.sort()
        out[side] = dict(
            edges=len(rs),
            worst=round(rs[-1], 2) if rs else None,
            over15=sum(1 for r in rs if r > 1.5),
            over20=sum(1 for r in rs if r > 2.0),
            pct_damaged=round(100 * sum(1 for r in rs if r > 1.5) / max(1, len(rs)), 2),
        )
    ev.to_mesh_clear()
    # reset
    for pb in arm.pose.bones:
        pb.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()
    return out


before = measure(1.0)
print("BEFORE:", json.dumps(before))

# ------------------------------------------------------------------ selection
def select_hand(names, pad=1):
    """Select a hand's vertices plus one ring of neighbours, so the wrist blends too."""
    sel = {v.index for v in me.vertices if in_group(v, names, 0.1)}
    if pad:
        adj = {i: set() for i in sel}
        for e in me.edges:
            a, b = e.vertices
            if a in sel:
                adj[a].add(b)
            if b in sel:
                adj[b].add(a)
        for i in list(sel):
            sel |= adj[i]
    return sel


def smooth(names, factor=0.5, repeat=8):
    """Blender's own weight smoothing over the hand. This is the standard fix for hard
    weight boundaries and it respects the existing group structure instead of inventing one."""
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    sel = select_hand(names, pad=1)
    for v in me.vertices:
        v.select = v.index in sel
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.object.vertex_group_smooth(group_select_mode='ALL', factor=factor, repeat=repeat)
    bpy.ops.object.mode_set(mode='OBJECT')


# ------------------------------------------------------------------ right hand
smooth(RIGHT, factor=0.55, repeat=10)
mid = measure(1.0)
print("RIGHT SMOOTHED:", json.dumps(mid["R"]))

# more passes if it is still tearing
for k in range(3):
    if mid["R"]["pct_damaged"] <= 0.05:
        break
    smooth(RIGHT, factor=0.6, repeat=8)
    mid = measure(1.0)
    print(f"RIGHT PASS {k+2}:", json.dumps(mid["R"]))

# ------------------------------------------------------------------ left hand by mirror
# The mesh is symmetric in X. For each left-hand vertex, find the nearest right-hand vertex
# with mirrored X and copy its six strongest weights, remapped Right* -> Left*.
right_sel = select_hand(RIGHT, pad=0)
rverts = {i: me.vertices[i].co.copy() for i in right_sel}
# spatial hash for speed
CELL = 0.01
grid = {}
for i, co in rverts.items():
    key = (round(co.x / CELL), round(co.y / CELL), round(co.z / CELL))
    grid.setdefault(key, []).append(i)


def nearest_mirror(co):
    target = Vector((-co.x, co.y, co.z))
    kx, ky, kz = round(target.x / CELL), round(target.y / CELL), round(target.z / CELL)
    best, bd = None, 1e9
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for i in grid.get((kx + dx, ky + dy, kz + dz), ()):
                    d = (rverts[i] - target).length_squared
                    if d < bd:
                        bd, best = d, i
    return best, math.sqrt(bd) if best is not None else None


left_sel = select_hand(LEFT, pad=0)
print("left verts to weight:", len(left_sel))
mapped, missed = 0, 0
# make sure every left group exists
for n in LEFT:
    if n not in G:
        body.vertex_groups.new(name=n)
        G[n] = body.vertex_groups[n].index

for vi in left_sel:
    src, dist = nearest_mirror(me.vertices[vi].co)
    if src is None or dist > 0.006:      # 6 mm: beyond that the mirror is not the same point
        missed += 1
        continue
    ws = [(g.group, g.weight) for g in me.vertices[src].groups if g.weight > 0.001]
    if not ws:
        missed += 1
        continue
    for gname, gi in list(G.items()):
        if gname.startswith("Right") and gname in gname:
            pass
    # clear existing on this vertex
    for g in body.vertex_groups:
        try:
            g.remove([vi])
        except RuntimeError:
            pass
    for gi, w in ws:
        name = body.vertex_groups[gi].name
        if not name.startswith("Right"):
            continue
        ln = "Left" + name[len("Right"):]
        if ln in G:
            body.vertex_groups[ln].add([vi], w, 'REPLACE')
    mapped += 1
print(f"mirrored {mapped} left-hand vertices, {missed} unmatched")

mid = measure(1.0)
print("AFTER:", json.dumps(mid))

# ------------------------------------------------------------------ normalise
# The source had 4,152 non-normalised weight errors per the project's own validator run.
bpy.context.view_layer.objects.active = body
bpy.ops.object.mode_set(mode='OBJECT')
body.select_set(True)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
print("normalised all weights")

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB',
                          export_skins=True, export_animations=False,
                          export_apply=False)
print("WROTE", OUT)
with open("/tmp/hand_fix_audit.json", "w") as f:
    json.dump({"before": before, "after": mid}, f, indent=2)
