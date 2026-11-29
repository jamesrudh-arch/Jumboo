"""test_hand_deform.py - does the hand hold together when the fingers close?"""
import bpy, math, json, sys
from mathutils import Vector

PATH = sys.argv[-1] if sys.argv[-1].endswith(".glb") else "/home/user/Jumboo/assets/characters/marcus/marcus_hands_fixed.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=PATH)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 1000][0]
me = body.data
G = {g.name: g.index for g in body.vertex_groups}
for pb in arm.pose.bones:
    pb.rotation_mode = 'XYZ'

def side_edges(side):
    gi = {G[n] for n in G if n.startswith(side + "Hand") or n == side + "ForeArm"}
    hv = {v.index for v in me.vertices if any(g.group in gi and g.weight > 0.1 for g in v.groups)}
    e = [(x.vertices[0], x.vertices[1]) for x in me.edges if x.vertices[0] in hv and x.vertices[1] in hv]
    rest = [max(1e-9, (me.vertices[a].co - me.vertices[b].co).length) for a, b in e]
    return e, rest

SE = {s: side_edges(s) for s in ("Right", "Left")}

def curl_all(c):
    for side in ("Right", "Left"):
        for f in ("Index", "Middle", "Ring", "Pinky"):
            for i, s in enumerate(("1", "2", "3")):
                nm = f"{side}Hand{f}{s}"
                if nm in arm.pose.bones:
                    arm.pose.bones[nm].rotation_euler = (math.radians(-c * (34 + 26 * i)), 0, 0)
        for i, s in enumerate(("1", "2", "3")):
            nm = f"{side}HandThumb{s}"
            if nm in arm.pose.bones:
                arm.pose.bones[nm].rotation_euler = (math.radians(-c * 30), 0, 0)
    bpy.context.view_layer.update()

rows = []
for c in (0.4, 0.6, 0.8, 1.0):
    curl_all(c)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg); m2 = ev.to_mesh()
    row = {"curl": c}
    for s in ("Right", "Left"):
        e, rest = SE[s]
        rs = sorted((m2.vertices[a].co - m2.vertices[b].co).length / r
                    for (a, b), r in zip(e, rest) if r > 1e-8)
        # An empty edge set is NOT a pass. A file with no deforming weights reports zero
        # stretch and looks perfect, which is precisely how a rigless mesh slips through.
        row[s] = dict(edges=len(rs),
                      worst=round(rs[-1], 2) if rs else None,
                      over15=sum(1 for x in rs if x > 1.5),
                      pct=round(100 * sum(1 for x in rs if x > 1.5) / len(rs), 2) if rs else None,
                      verdict="NO SKIN WEIGHTS" if len(rs) < 100 else "ok")
    ev.to_mesh_clear()
    rows.append(row); print(json.dumps(row))
json.dump(rows, open("/tmp/hand_deform_audit.json", "w"), indent=2)
