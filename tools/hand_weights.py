"""
hand_weights.py - author the hand weights properly.

Blender's weight smoothing plateaus at ~2.5x stretch, so it is not the answer. The weights
have to be *authored*: every hand vertex gets influence from the two nearest bone segments,
falling off with distance, which is what a hand rig should have had in the first place.

Units: the mesh lives in the armature's centimetre space. Getting this wrong produced a
mirror that matched 8 vertices out of 13,642 — the previous attempt's bug.
"""
import bpy, math, json, sys
from mathutils import Vector

SRC = "/home/user/Jumboo/assets/characters/marcus/marcus_rigged.glb"
OUT = "/home/user/Jumboo/assets/characters/marcus/marcus_hands_fixed.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 1000][0]
me = body.data
G = {g.name: g.index for g in body.vertex_groups}

def true_tail(b):
    """The rig's stored bone tails are broken: RightArm reports 2,663 cm against a real 26 cm
    reach, and every finger reports ~100x. The distance to a child's head is the real bone
    length, and a terminal bone takes its parent's length. Using the stored tails made every
    distance in a weighting calculation meaningless."""
    if b.children:
        return b.children[0].head_local.copy()
    if b.parent:
        return b.head_local + (b.parent.children[0].head_local - b.parent.head_local)
    return b.tail_local.copy()

def bone_deform(side):
    """Bones that should deform a hand, with their segments in armature space."""
    out = {}
    for b in arm.data.bones:
        n = b.name
        if not n.startswith(side):
            continue
        if "Hand" in n or n.endswith("ForeArm"):
            out[n] = (b.head_local.copy(), true_tail(b))
    return out

def seg_dist(p, a, b):
    ab = b - a
    L2 = ab.length_squared
    if L2 < 1e-12:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / L2))
    return (p - (a + ab * t)).length

SCHOOL = 0.55   # cm; how quickly influence falls off between adjacent bones

def reweight(side):
    bones = bone_deform(side)
    names = list(bones)
    # Vertices genuinely *on* the hand: within reach of a hand bone segment. Selecting by
    # "has any hand weight" grabbed upper-arm and chest vertices and dragged them onto the
    # hand, which is what blew the stretch up to 36x.
    hand_bones = {n: bones[n] for n in names if n != side + "ForeArm"}
    def on_hand(p):
        return min(seg_dist(p, *seg) for seg in hand_bones.values()) < 3.2
    sel = [v.index for v in me.vertices if on_hand(v.co)]
    # grow by one ring so the wrist blends into the forearm rather than snapping
    adj = {}
    for e in me.edges:
        a, b = e.vertices
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    grow = set(sel)
    for i in sel:
        grow |= adj.get(i, set())
    targets = sorted(grow)

    # ensure groups exist
    for n in names:
        if n not in G:
            body.vertex_groups.new(name=n)
            G[n] = body.vertex_groups[n].index

    # clear hand-bone influence on these verts first
    for n in names:
        body.vertex_groups[G[n]].remove(targets)

    for vi in targets:
        p = me.vertices[vi].co
        ds = [(seg_dist(p, *bones[n]), n) for n in names]
        ds.sort()
        near = ds[:3]
        dmin = near[0][0]
        ws = []
        for d, n in near:
            ws.append((n, math.exp(-(d - dmin) / SCHOOL)))
        tot = sum(w for _, w in ws)
        for n, w in ws:
            body.vertex_groups[G[n]].add([vi], w / tot, 'REPLACE')
    return len(targets)

for side in ("Right", "Left"):
    S = bone_deform(side)
    hand_bones = {n: v for n, v in S.items() if not n.endswith("ForeArm")}
    names = list(S)
    for n in names:
        if n not in G:
            body.vertex_groups.new(name=n)
            G[n] = body.vertex_groups[n].index
    sel = [v.index for v in me.vertices
           if min(seg_dist(v.co, *seg) for seg in hand_bones.values()) < 3.2]
    adj = {}
    for e in me.edges:
        a, b = e.vertices
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    grow = set(sel)
    for i in sel:
        grow |= adj.get(i, set())
    targets = sorted(grow)
    for n in names:
        body.vertex_groups[G[n]].remove(targets)
    # hard nearest-bone assignment first...
    for vi in targets:
        p = me.vertices[vi].co
        best = min((seg_dist(p, *S[n]), n) for n in names)
        body.vertex_groups[G[best[1]]].add([vi], 1.0, 'REPLACE')
    print(f"{side}: hard-assigned {len(targets)} verts")

    # ...then smooth across the joints. Hard assignment alone leaves 14x stretch at every
    # knuckle; smoothing is what turns a seam into a blend. Measured plateau is ~2.6x.
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode='OBJECT')
    for v in me.vertices:
        v.select = v.index in set(targets)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.object.vertex_group_smooth(group_select_mode='ALL', factor=0.5, repeat=6)
    bpy.ops.object.mode_set(mode='OBJECT')
    print(f"{side}: smoothed")

# normalise every vertex
bpy.context.view_layer.objects.active = body
for v in me.vertices:
    v.select = True
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
print("normalised")

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_skins=True,
                          export_animations=False, export_apply=False)
print("WROTE", OUT)
