#!/usr/bin/env python3
"""Track exact and nearest torso/sleeve boundary correspondences through all phone frames.

Diagnostic only. Exact coordinate pairs are measured as such; nearest-neighbor distances are explicitly
candidate correspondences and must not be read as a proven sewn seam. Run with Blender 5.2.5:
  blender525.sh --run tools/pipeline/stage4_marcus_seam_deformation_72.py --asset FILE --out JSON
"""
import argparse, json, math, os, sys
from collections import defaultdict
import bpy
from mathutils import Vector

TORSO = 1
SLEEVES = {2: "positive-x", 3: "negative-x"}
CLIP = "ual2_Idle_TalkingPhone_Loop"


def parse_args():
    av = sys.argv[1:]
    if av and av[0] == "--":
        av = av[1:]
    p = argparse.ArgumentParser()
    p.add_argument("--asset", required=True)
    p.add_argument("--out", required=True)
    return p.parse_args(av)


def boundary_groups(mesh):
    edge_faces = defaultdict(int)
    for poly in mesh.polygons:
        ids = list(poly.vertices)
        for i, u in enumerate(ids):
            edge_faces[tuple(sorted((u, ids[(i + 1) % len(ids)])))] += 1
    adj = defaultdict(set)
    for (u, v), incidence in edge_faces.items():
        if incidence == 1:
            adj[u].add(v)
            adj[v].add(u)
    unseen = set(adj)
    groups = []
    while unseen:
        todo = [next(iter(unseen))]
        verts = set(todo)
        unseen.difference_update(verts)
        while todo:
            u = todo.pop()
            for v in adj[u]:
                if v in unseen:
                    unseen.remove(v)
                    verts.add(v)
                    todo.append(v)
        edges = [e for e, n in edge_faces.items() if n == 1 and e[0] in verts and e[1] in verts]
        groups.append({"vertices": sorted(verts), "edges": edges})
    groups.sort(key=lambda g: len(g["edges"]), reverse=True)
    return groups


def weight_map(obj, vertex):
    names = {g.index: g.name for g in obj.vertex_groups}
    return {names[g.group]: float(g.weight) for g in obj.data.vertices[vertex].groups}


def quant(v):
    return [round(float(x), 8) for x in v]


def pct(values, p):
    x = sorted(values)
    return round(float(x[min(len(x)-1, int((len(x)-1)*p))]), 8) if x else None


def main():
    a = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if a.asset.lower().endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
    scene = bpy.context.scene
    obj = bpy.data.objects.get("Human.male_casualsuit04")
    arm = next((o for o in scene.objects if o.type == "ARMATURE"), None)
    if obj is None or arm is None:
        raise RuntimeError("required garment mesh or armature missing")
    action = next((x for x in bpy.data.actions if CLIP in x.name), None)
    if action is None:
        raise RuntimeError("phone action missing")
    groups = boundary_groups(obj.data)
    if max([TORSO, *SLEEVES]) >= len(groups):
        raise RuntimeError(f"expected torso/sleeve boundary groups 1,2,3; found {len(groups)}")
    torso_ids = groups[TORSO]["vertices"]
    local = [v.co.copy() for v in obj.data.vertices]
    report = {"asset": os.path.abspath(a.asset), "blender": bpy.app.version_string,
              "clip": action.name, "frame_range": list(action.frame_range),
              "interpretation": "Exact pairs are equal-rest-position boundary vertices. Other nearest distances are candidates, not confirmed seam correspondence.",
              "mesh": obj.name, "boundary_groups": [{"id": i, "vertices": len(g["vertices"]), "edges": len(g["edges"])} for i,g in enumerate(groups)], "sides": []}
    for gid, side in SLEEVES.items():
        sleeve_ids = groups[gid]["vertices"]
        exact = []
        used = set()
        for sv in sleeve_ids:
            d, tv = min(((local[sv] - local[t]).length, t) for t in torso_ids if t not in used)
            if d <= 1e-5:
                used.add(tv)
                wa, wb = weight_map(obj, sv), weight_map(obj, tv)
                l1 = sum(abs(wa.get(k, 0.0) - wb.get(k, 0.0)) for k in set(wa) | set(wb))
                exact.append({"sleeve_vertex": sv, "torso_vertex": tv, "rest_distance_m": float(d), "weight_l1": l1})
        candidates = []
        for sv in sleeve_ids:
            d, tv = min(((local[sv] - local[t]).length, t) for t in torso_ids)
            candidates.append({"sleeve_vertex": sv, "nearest_torso_vertex": tv, "rest_distance_m": float(d)})
        side_report = {"side": side, "sleeve_boundary_vertices": len(sleeve_ids), "torso_boundary_vertices": len(torso_ids),
                       "exact_rest_pairs": len(exact), "exact_pair_records": exact,
                       "nearest_candidate_distance_summary_m": {"min": pct([x["rest_distance_m"] for x in candidates],0),
                         "p50": pct([x["rest_distance_m"] for x in candidates],.5),
                         "p90": pct([x["rest_distance_m"] for x in candidates],.9),
                         "max": pct([x["rest_distance_m"] for x in candidates],1)},
                       "nearest_candidate_counts_within_m": {str(t): sum(x["rest_distance_m"] <= t for x in candidates) for t in (.001,.01,.025,.05,.1)},
                       "poses": []}
        report["sides"].append(side_report)
    arm.animation_data_create()
    for track in arm.animation_data.nla_tracks:
        track.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1,0,0,0)
        pb.location = (0,0,0)
        pb.scale = (1,1,1)
    arm.animation_data.action = action
    if action.slots:
        arm.animation_data.action_slot = action.slots[0]
    for frame in range(int(action.frame_range[0]), int(action.frame_range[1]) + 1):
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        ev = obj.evaluated_get(dg)
        me = ev.to_mesh()
        points = [ev.matrix_world @ v.co for v in me.vertices]
        for s in report["sides"]:
            pairs = next(x["exact_pair_records"] for x in report["sides"] if x["side"] == s["side"])
            distances = [(points[x["sleeve_vertex"]] - points[x["torso_vertex"]]).length for x in pairs]
            s["poses"].append({"frame": frame, "exact_pair_gap_m": {"max": max(distances, default=None), "p50": pct(distances,.5), "p95": pct(distances,.95)},
                               "exact_pairs_over_1mm": sum(d > .001 for d in distances), "exact_pairs_over_1cm": sum(d > .01 for d in distances)})
        ev.to_mesh_clear()
    for s in report["sides"]:
        rows = s["poses"]
        s["all_frames_exact_pair_gap_max_m"] = max((x["exact_pair_gap_m"]["max"] or 0 for x in rows), default=0)
        s["frames_with_pair_over_1mm"] = [x["frame"] for x in rows if x["exact_pairs_over_1mm"]]
        s["frames_with_pair_over_1cm"] = [x["frame"] for x in rows if x["exact_pairs_over_1cm"]]
    out = os.path.abspath(a.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as f:
        json.dump(report, f, indent=2)
    print("SEAM DEFORMATION 72", out)
    for s in report["sides"]:
        print(s["side"], "exact", s["exact_rest_pairs"], "/", s["sleeve_boundary_vertices"],
              "nearest", s["nearest_candidate_distance_summary_m"],
              "max exact pair animated gap", s["all_frames_exact_pair_gap_max_m"],
              "frames over 1mm", s["frames_with_pair_over_1mm"])


if __name__ == "__main__":
    main()
