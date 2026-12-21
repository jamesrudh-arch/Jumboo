#!/usr/bin/env python3
"""Test localized bone-heat reweighting on the phone-loop shoulder topology patch.

This is separate from candidate assembly. It re-computes Blender automatic weights on temporary copies
of body and shirt, then retains them only on a seed-face one-ring around garment faces 1073/368 and body
face 2342. Outside that topology patch, original weights are restored byte-for-byte in group/weight space.
Weights are capped at four influences and normalized. Output is a diagnostic .blend only.
"""
import bpy
import json
import os
from collections import defaultdict

SOURCE = "/tmp/marcus_corrective_v8.blend"
OUTPUT = "/tmp/marcus_v8_local_auto_weights.blend"
SEEDS = {"Human.male_casualsuit04": [1073, 368], "Human_export": [2342]}

def patch_vertices(mesh, seed_ids):
    vertex_faces = defaultdict(set)
    for poly in mesh.polygons:
        for v in poly.vertices:
            vertex_faces[v].add(poly.index)
    region = set(seed_ids)
    for face in seed_ids:
        for v in mesh.polygons[face].vertices:
            region.update(vertex_faces[v])
    vertices = {v for face in region for v in mesh.polygons[face].vertices}
    return sorted(region), sorted(vertices)

def weight_map(obj):
    names = {g.index: g.name for g in obj.vertex_groups}
    return [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-8} for v in obj.data.vertices]

def assign_all(obj, original, automatic, patch):
    for group in list(obj.vertex_groups):
        obj.vertex_groups.remove(group)
    needed = sorted({name for rows in (original, automatic) for row in rows for name in row})
    groups = {name: obj.vertex_groups.new(name=name) for name in needed}
    delta = []
    for vertex_id in range(len(obj.data.vertices)):
        source = automatic[vertex_id] if vertex_id in patch else original[vertex_id]
        rows = sorted(((name, weight) for name, weight in source.items() if weight > 1e-7),
                      key=lambda item: item[1], reverse=True)[:4]
        total = sum(weight for _, weight in rows)
        new = {name: weight / total for name, weight in rows} if total > 1e-12 else {}
        if vertex_id in patch:
            old = original[vertex_id]
            delta.append({"vertex": vertex_id, "old": old, "new": new})
        for name, weight in new.items():
            groups[name].add([vertex_id], weight, "REPLACE")
    sums = [sum(g.weight for g in v.groups) for v in obj.data.vertices]
    return {"changed_patch_vertices": len(patch), "max_influences": max(map(lambda v: len(v.groups), obj.data.vertices)),
            "normalization_max_error": max((abs(s - 1.0) for s in sums if s > 0), default=0),
            "all_vertices_weighted": all(bool(v.groups) for v in obj.data.vertices), "changes": delta}

bpy.ops.wm.open_mainfile(filepath=SOURCE)
scene = bpy.context.scene
arm = next(o for o in scene.objects if o.type == "ARMATURE")
reports = []
for name, face_ids in SEEDS.items():
    obj = next(o for o in scene.objects if o.type == "MESH" and o.name == name)
    region, patch = patch_vertices(obj.data, face_ids)
    original = weight_map(obj)
    world = obj.matrix_world.copy()
    for mod in list(obj.modifiers):
        if mod.type == "ARMATURE":
            obj.modifiers.remove(mod)
    obj.parent = None
    obj.matrix_world = world
    for group in list(obj.vertex_groups):
        obj.vertex_groups.remove(group)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    automatic = weight_map(obj)
    report = assign_all(obj, original, automatic, set(patch))
    report.update({"mesh": name, "seed_faces": face_ids, "region_faces": region, "patch_vertices": patch})
    reports.append(report)
with open(OUTPUT + ".json", "w", encoding="utf-8") as f:
    json.dump({"source": SOURCE, "output": OUTPUT, "method": "Blender bone-heat automatic weights on exact shoulder topology patch; top-4 normalized; outside patch restored", "reports": reports}, f, indent=2)
bpy.ops.wm.save_as_mainfile(filepath=OUTPUT)
print("LOCAL_AUTO_WEIGHT_RESULT", json.dumps([{k:r[k] for k in ("mesh", "seed_faces", "changed_patch_vertices", "max_influences", "normalization_max_error", "all_vertices_weighted")} for r in reports]))
