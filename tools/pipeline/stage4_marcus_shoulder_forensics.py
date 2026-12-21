#!/usr/bin/env python3
"""Exact shoulder/sleeve triangle and pose-chain forensic for Marcus's phone loop.

Run under Blender 5.2.5:
  blender525.sh --run tools/pipeline/stage4_marcus_shoulder_forensics.py -- \
    --asset PATH --out PATH [--clip ual2_Idle_TalkingPhone_Loop]

Captures bind and animated triangles, connected edge/face rings, all 72 frame metrics,
per-vertex transforms and weights, and rest-vs-pose shoulder/spine bone matrices.
Diagnostic only: this script does not edit geometry or weights.
"""
import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Vector

DEFAULT_FACES = {
    "Human.male_casualsuit04": [1073, 368],
    "Human_export": [2342],
}
BONES = [
    "mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm",
    "mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm",
    "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:Spine3", "mixamorig:Neck",
]


def arguments():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--asset", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--clip", default="ual2_Idle_TalkingPhone_Loop")
    return ap.parse_args(argv)


def open_asset(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.lower().endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))


def evaluated_world(obj, depsgraph):
    ev = obj.evaluated_get(depsgraph)
    mesh = ev.to_mesh()
    points = [ev.matrix_world @ v.co for v in mesh.vertices]
    ev.to_mesh_clear()
    return points


def norm(v):
    return [round(float(x), 7) for x in v]


def vlen(v):
    return float(v.length)


def tri_area(points, ids):
    a, b, c = (points[i] for i in ids)
    return float((b - a).cross(c - a).length * 0.5)


def face_normal(points, ids):
    a, b, c = (points[i] for i in ids)
    n = (b - a).cross(c - a)
    return n.normalized() if n.length > 1e-12 else Vector((0, 0, 0))


def vertex_weights(obj, index):
    names = {g.index: g.name for g in obj.vertex_groups}
    return sorted(
        [[round(g.weight, 7), names.get(g.group, "<missing>")] for g in obj.data.vertices[index].groups],
        reverse=True,
    )


def matrix_record(matrix):
    return [[round(float(v), 8) for v in row] for row in matrix]


def bone_state(arm, name):
    rest = arm.data.bones.get(name)
    pose = arm.pose.bones.get(name)
    if rest is None or pose is None:
        return None
    return {
        "rest_matrix_armature": matrix_record(rest.matrix_local),
        "pose_matrix_armature": matrix_record(pose.matrix),
        "matrix_basis": matrix_record(pose.matrix_basis),
        "rest_head_armature": norm(rest.head_local),
        "rest_tail_armature": norm(rest.tail_local),
        "pose_head_world": norm(arm.matrix_world @ pose.head),
        "pose_tail_world": norm(arm.matrix_world @ pose.tail),
        "pose_head_armature": norm(pose.head),
        "pose_tail_armature": norm(pose.tail),
    }


def build_topology(obj, face_ids):
    mesh = obj.data
    edge_to_faces = {}
    vertex_to_faces = [[] for _ in mesh.vertices]
    for poly in mesh.polygons:
        ids = list(poly.vertices)
        for v in ids:
            vertex_to_faces[v].append(poly.index)
        for i, v in enumerate(ids):
            edge = tuple(sorted((v, ids[(i + 1) % len(ids)])))
            edge_to_faces.setdefault(edge, []).append(poly.index)
    result = {}
    for fid in face_ids:
        if fid < 0 or fid >= len(mesh.polygons):
            result[str(fid)] = {"error": f"face index out of range; mesh has {len(mesh.polygons)} faces"}
            continue
        poly = mesh.polygons[fid]
        ids = list(poly.vertices)
        edges = [tuple(sorted((v, ids[(i + 1) % len(ids)]))) for i, v in enumerate(ids)]
        edge_neighbors = sorted({f for edge in edges for f in edge_to_faces.get(edge, []) if f != fid})
        vertex_neighbors = sorted({f for v in ids for f in vertex_to_faces[v] if f != fid})
        ring_vertices = sorted({v for f in [fid] + edge_neighbors for v in mesh.polygons[f].vertices})
        result[str(fid)] = {
            "polygon_vertices": ids,
            "polygon_edges": [list(e) for e in edges],
            "edge_connected_faces": edge_neighbors,
            "vertex_connected_faces": vertex_neighbors,
            "one_edge_ring_vertices": ring_vertices,
            "one_edge_ring_faces": sorted({fid, *edge_neighbors}),
        }
    return result


def main():
    args = arguments()
    open_asset(args.asset)
    scene = bpy.context.scene
    arm = next((o for o in scene.objects if o.type == "ARMATURE"), None)
    if arm is None:
        raise RuntimeError("asset has no armature")
    meshes = {o.name: o for o in scene.objects if o.type == "MESH"}
    selected = {name: ids for name, ids in DEFAULT_FACES.items() if name in meshes}
    if set(selected) != set(DEFAULT_FACES):
        raise RuntimeError(f"required meshes missing: {set(DEFAULT_FACES) - set(selected)}; found {list(meshes)}")
    act = next((a for a in bpy.data.actions if args.clip in a.name), None)
    if act is None:
        raise RuntimeError(f"phone action missing: {args.clip}")
    arm.animation_data_create()
    for track in arm.animation_data.nla_tracks:
        track.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    f0, f1 = act.frame_range
    frames = list(range(int(round(f0)), int(round(f1)) + 1))
    if len(frames) != 72:
        print(f"WARNING expected 72 integer frames, got {len(frames)} from {f0}-{f1}")

    scene.frame_set(0)
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    rest_world = {name: evaluated_world(meshes[name], depsgraph) for name in selected}
    # Mesh local data/object transforms are frozen separately from skinned world coordinates.
    rest_data = {name: [v.co.copy() for v in meshes[name].data.vertices] for name in selected}
    rest_armature = arm.matrix_world.copy()
    rest_obj_matrices = {name: meshes[name].matrix_world.copy() for name in selected}
    rest_bones = {name: bone_state(arm, name) for name in BONES}
    topology = {name: build_topology(meshes[name], face_ids) for name, face_ids in selected.items()}
    region_face_ids = {}
    face_vertex_sets = {}
    for name, seed_faces in selected.items():
        region = set()
        for fid in seed_faces:
            data = topology[name][str(fid)]
            region.update(data.get("vertex_connected_faces", []))
            region.add(fid)
        region_face_ids[name] = sorted(region)
        face_vertex_sets[name] = sorted({v for fid in region for v in meshes[name].data.polygons[fid].vertices})

    arm.animation_data.action = act
    if act.slots:
        arm.animation_data.action_slot = act.slots[0]
    frame_rows = []
    face_series = {name: {str(fid): [] for fid in ids} for name, ids in region_face_ids.items()}
    vertex_series = {name: {str(v): [] for v in vids} for name, vids in face_vertex_sets.items()}
    bone_series = {name: [] for name in BONES}
    for frame in frames:
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        depsgraph = bpy.context.evaluated_depsgraph_get()
        for bone_name in BONES:
            bone_series[bone_name].append({"frame": frame, "state": bone_state(arm, bone_name)})
        for mesh_name, face_ids in region_face_ids.items():
            obj = meshes[mesh_name]
            pose_world = evaluated_world(obj, depsgraph)
            inv_arm = arm.matrix_world.inverted()
            inv_obj = obj.matrix_world.inverted()
            for face_id in face_ids:
                key = str(face_id)
                poly = obj.data.polygons[face_id]
                ids = list(poly.vertices)
                edges = [tuple(sorted((v, ids[(i + 1) % len(ids)]))) for i, v in enumerate(ids)]
                base_points = rest_world[mesh_name]
                area0 = tri_area(base_points, ids[:3])
                area1 = tri_area(pose_world, ids[:3])
                normal0 = face_normal(base_points, ids[:3])
                normal1 = face_normal(pose_world, ids[:3])
                dot = max(-1.0, min(1.0, float(normal0.dot(normal1))))
                edge_rows = []
                for a, b in edges:
                    l0 = vlen(base_points[b] - base_points[a])
                    l1 = vlen(pose_world[b] - pose_world[a])
                    edge_rows.append({"vertices": [a, b], "rest_m": round(l0, 8), "pose_m": round(l1, 8),
                                      "ratio": round(l1 / l0, 7) if l0 > 1e-12 else None})
                face_series[mesh_name][key].append({
                    "frame": frame,
                    "rest_area_m2": round(area0, 10),
                    "pose_area_m2": round(area1, 10),
                    "area_ratio": round(area1 / area0, 8) if area0 > 1e-12 else None,
                    "normal_dot_rest": round(dot, 8),
                    "normal_angle_deg": round(math.degrees(math.acos(dot)), 5),
                    "normal_flipped": dot < 0,
                    "rest_centroid_world": norm(sum((base_points[v] for v in ids[:3]), Vector()) / 3),
                    "pose_centroid_world": norm(sum((pose_world[v] for v in ids[:3]), Vector()) / 3),
                })
            for vertex_id in face_vertex_sets[mesh_name]:
                local = rest_data[mesh_name][vertex_id]
                rest_obj_world = rest_obj_matrices[mesh_name] @ local
                pose_obj_local = inv_obj @ pose_world[vertex_id]
                pose_arm_space = inv_arm @ pose_world[vertex_id]
                vertex_series[mesh_name][str(vertex_id)].append({
                    "frame": frame,
                    "rest_object_local": norm(local),
                    "pose_object_local": norm(pose_obj_local),
                    "rest_armature_space": norm(rest_armature.inverted() @ rest_obj_world),
                    "pose_armature_space": norm(pose_arm_space),
                    "rest_world": norm(rest_obj_world),
                    "pose_world": norm(pose_world[vertex_id]),
                    "weights": vertex_weights(obj, vertex_id),
                })
        frame_rows.append({"frame": frame,
                           "bones": {name: bone_state(arm, name) for name in BONES}})

    result = {
        "asset": os.path.abspath(args.asset),
        "blender_version": bpy.app.version_string,
        "clip": act.name,
        "frame_range": [f0, f1],
        "frame_count": len(frames),
        "armature": arm.name,
        "rest_armature_world": matrix_record(rest_armature),
        "rest_mesh_object_world": {k: matrix_record(v) for k, v in rest_obj_matrices.items()},
        "rest_bones": rest_bones,
        "topology": topology,
        "one_vertex_ring_face_ids": region_face_ids,
        "face_series_all_72_frames": face_series,
        "one_ring_vertex_series_all_72_frames": vertex_series,
        "bone_series_all_72_frames": bone_series,
    }
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2)
    print(f"SHOULDER FORENSIC RESULT {args.out} frames={len(frames)} blender={bpy.app.version_string}")
    for mesh_name, ids in selected.items():
        for fid in ids:
            rows = face_series[mesh_name][str(fid)]
            worst = max(rows, key=lambda row: max(row["area_ratio"], 1 / max(row["area_ratio"], 1e-12)))
            start = rows[0]
            print("FACE", mesh_name, fid, "vertices", topology[mesh_name][str(fid)]["polygon_vertices"],
                  "rest_area", start["rest_area_m2"], "frame0_area", start["pose_area_m2"],
                  "frame0_ratio", start["area_ratio"], "worst_frame", worst["frame"],
                  "worst_ratio", worst["area_ratio"], "normal_frame0_deg", start["normal_angle_deg"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
