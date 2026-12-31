#!/usr/bin/env python3
"""Measure every imported mesh's world-space bounds and skin groups in a GLB using Blender bpy.

This deliberately reports the glTF importer-created unweighted helper separately from weighted character
meshes. It prevents a bone-widget artifact from contaminating a character-body dimension measurement.
Run through the pinned toolchain:
  bash tools/pipeline/blender525.sh --run tools/pipeline/stage4_marcus_bounds.py -- \
    --glb game/assets/models/marcus_hero.glb --out docs/evidence/stage4-marcus/reports/body_bounds_diagnostic.json
"""
import argparse
import json
from pathlib import Path
import sys

import bpy


def measure(path: Path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(path.resolve()))
    rows = []
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        points = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
        if points:
            low = [min(point[axis] for point in points) for axis in range(3)]
            high = [max(point[axis] for point in points) for axis in range(3)]
        else:
            low, high = [0.0] * 3, [0.0] * 3
        rows.append({
            "name": obj.name,
            "vertex_count": len(obj.data.vertices),
            "vertex_group_count": len(obj.vertex_groups),
            "bounds_min_xyz_m": [round(value, 6) for value in low],
            "bounds_max_xyz_m": [round(value, 6) for value in high],
            "dimensions_xyz_m": [round(high[i] - low[i], 6) for i in range(3)],
            "imported_helper_candidate": len(obj.vertex_groups) == 0,
        })
    weighted = [row for row in rows if row["vertex_group_count"] > 0]
    helper = [row for row in rows if row["imported_helper_candidate"]]
    return {
        "asset": str(path),
        "blender": bpy.app.version_string,
        "coordinate_units": "metres (Blender scene units after glTF import)",
        "mesh_count": len(rows),
        "weighted_mesh_count": len(weighted),
        "unweighted_mesh_count": len(helper),
        "meshes": rows,
    }


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--glb", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)
    result = measure(args.glb)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("BOUNDS asset=%s blender=%s meshes=%d weighted=%d unweighted=%d" % (
        result["asset"], result["blender"], result["mesh_count"],
        result["weighted_mesh_count"], result["unweighted_mesh_count"]))
    for row in result["meshes"]:
        print("BOUNDS mesh=%s verts=%d groups=%d dims=%s min=%s max=%s" % (
            row["name"], row["vertex_count"], row["vertex_group_count"],
            row["dimensions_xyz_m"], row["bounds_min_xyz_m"], row["bounds_max_xyz_m"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
