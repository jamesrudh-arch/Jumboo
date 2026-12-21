#!/usr/bin/env python3
"""Inspect a Marcus GLB's actual skin, geometry, morph targets, materials and animation channels.

This is a structural gate, not visual approval: channel data that varies is still not proof of good
skinning, foot contact, transitions or acting. Those require the Blender/Godot renders in the Stage 4
register. The default contract is the Stage 4 user specification (68 skin joints, 77 named clips).
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import struct
import sys
from collections import Counter
from pathlib import Path

COMPONENTS = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2),
              5125: ("I", 4), 5126: ("f", 4)}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4,
          "MAT2": 4, "MAT3": 9, "MAT4": 16}


def load_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"not a GLB 2.0 file: {path}")
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if version != 2 or length != len(data):
        raise ValueError(f"invalid GLB header: version={version}, declared={length}, actual={len(data)}")
    offset, document, binary = 12, None, b""
    while offset < len(data):
        n, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset+n]
        if len(chunk) != n:
            raise ValueError("truncated GLB chunk")
        offset += n
        if kind == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif kind == 0x004E4942:
            binary = chunk
    if document is None:
        raise ValueError("GLB has no JSON chunk")
    return data, document, binary


def accessor_values(doc, binary, index):
    accessors = doc.get("accessors", [])
    views = doc.get("bufferViews", [])
    acc = accessors[index]
    if "sparse" in acc:
        raise ValueError(f"sparse accessor {index} not supported by this inventory reader")
    if "bufferView" not in acc:
        return []
    fmt, size = COMPONENTS[acc["componentType"]]
    width = WIDTHS[acc["type"]]
    view = views[acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", size * width)
    values = []
    for row in range(acc["count"]):
        pos = start + row * stride
        values.append(struct.unpack_from("<" + fmt * width, binary, pos))
    return values


def inspect(path: Path, required_joints: int, required_clips: int):
    raw, doc, binary = load_glb(path)
    nodes = doc.get("nodes", [])
    skins = doc.get("skins", [])
    joints = []
    for skin in skins:
        for node_index in skin.get("joints", []):
            joints.append(nodes[node_index].get("name", f"node_{node_index}"))
    anims = []
    for i, animation in enumerate(doc.get("animations", [])):
        channel_paths = Counter()
        sampler_records = []
        variable_samplers = 0
        keyframes = 0
        all_data_nonempty = bool(animation.get("channels"))
        for channel in animation.get("channels", []):
            target = channel.get("target", {})
            channel_paths[target.get("path", "unknown")] += 1
            sampler_index = channel.get("sampler")
            if sampler_index is None or sampler_index >= len(animation.get("samplers", [])):
                all_data_nonempty = False
                continue
            sampler = animation["samplers"][sampler_index]
            input_idx, output_idx = sampler.get("input"), sampler.get("output")
            if input_idx is None or output_idx is None:
                all_data_nonempty = False
                continue
            input_acc = doc["accessors"][input_idx]
            output_acc = doc["accessors"][output_idx]
            times = accessor_values(doc, binary, input_idx)
            outputs = accessor_values(doc, binary, output_idx)
            keyframes += len(times)
            varying = len({tuple(round(float(x), 7) for x in row) for row in outputs}) > 1
            variable_samplers += int(varying)
            if not times or not outputs or input_acc.get("count", 0) == 0 or output_acc.get("count", 0) == 0:
                all_data_nonempty = False
            sampler_records.append({
                "path": target.get("path", "unknown"),
                "node": nodes[target["node"]].get("name", f"node_{target['node']}") if "node" in target else None,
                "key_count": input_acc.get("count", 0),
                "output_count": output_acc.get("count", 0),
                "duration_seconds": round(float(times[-1][0] - times[0][0]), 5) if len(times) > 1 else 0.0,
                "varies": varying,
            })
        anims.append({
            "name": animation.get("name", f"animation_{i}"),
            "channels": len(animation.get("channels", [])),
            "samplers": len(animation.get("samplers", [])),
            "keyframes_across_channels": keyframes,
            "varying_samplers": variable_samplers,
            "structurally_nonempty": all_data_nonempty,
            "channel_paths": dict(sorted(channel_paths.items())),
            "sampler_details": sampler_records,
        })
    names = [a["name"] for a in anims]
    meshes = doc.get("meshes", [])
    vertices = triangles = primitive_count = morph_count = 0
    morph_names = []
    for mesh in meshes:
        if mesh.get("extras", {}).get("targetNames"):
            morph_names.extend(mesh["extras"]["targetNames"])
        for primitive in mesh.get("primitives", []):
            primitive_count += 1
            pos = primitive.get("attributes", {}).get("POSITION")
            if pos is not None:
                vertices += doc["accessors"][pos].get("count", 0)
            if "indices" in primitive:
                triangles += doc["accessors"][primitive["indices"]].get("count", 0) // 3
            morph_count = max(morph_count, len(primitive.get("targets", [])))
    material_names = [m.get("name", f"material_{i}") for i, m in enumerate(doc.get("materials", []))]
    image_formats = [im.get("mimeType", Path(im.get("uri", "")).suffix.lstrip(".")) for im in doc.get("images", [])]
    names_unique = len(names) == len(set(names))
    dynamic_clip_count = sum(a["varying_samplers"] > 0 for a in anims)
    joints_unique = len(joints) == len(set(joints))
    result = {
        "asset": str(path), "sha256": hashlib.sha256(raw).hexdigest(), "file_bytes": len(raw),
        "asset_version": doc.get("asset", {}).get("version"),
        "node_count": len(nodes), "skin_count": len(skins), "skin_joint_count": len(joints),
        "joint_names": joints, "joint_names_unique": joints_unique,
        "mesh_count": len(meshes), "primitive_count": primitive_count,
        "position_accessor_vertices_sum": vertices, "indexed_triangle_sum": triangles,
        "material_count": len(material_names), "material_names": material_names,
        "image_count": len(image_formats), "image_mime_types": image_formats,
        "morph_target_count_max_per_primitive": morph_count, "morph_target_names": morph_names,
        "animation_count": len(anims), "animation_names_unique": names_unique,
        "dynamic_animation_count": dynamic_clip_count,
        "animations_structurally_nonempty": sum(a["structurally_nonempty"] for a in anims),
        "animations_with_time_varying_channel_data": dynamic_clip_count,
        "static_pose_entries_not_counted_as_clips": len(anims) - dynamic_clip_count,
        "animations": anims,
        "stage4_contract": {
            "required_skin_joints": required_joints,
            "required_unique_named_dynamic_clips": required_clips,
            "joint_count_pass": len(joints) == required_joints and joints_unique,
            "clip_count_pass": dynamic_clip_count == required_clips and names_unique,
            "every_dynamic_clip_has_nonempty_channels": all(
                a["structurally_nonempty"] for a in anims if a["varying_samplers"] > 0),
            "static_pose_entries_not_counted": True,
            "visual_verification_required": True,
        },
    }
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--glb", type=Path, required=True)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--required-joints", type=int, default=68)
    parser.add_argument("--required-clips", type=int, default=77)
    args = parser.parse_args()
    result = inspect(args.glb, args.required_joints, args.required_clips)
    text = json.dumps(result, indent=2)
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(text + "\n")
    print("MARCUS INVENTORY joints=%d/%d dynamic_clips=%d/%d named_entries=%d structural=%d varying_samplers=%d" % (
        result["skin_joint_count"], args.required_joints, result["dynamic_animation_count"], args.required_clips,
        result["animation_count"], result["animations_structurally_nonempty"],
        result["animations_with_time_varying_channel_data"]))
    checks = result["stage4_contract"]
    failures = [name for name, ok in checks.items() if name != "visual_verification_required" and not ok]
    print("MARCUS INVENTORY RESULT " + ("PASS" if not failures else "FAIL " + ",".join(failures)))
    return 1 if failures else 0

if __name__ == "__main__":
    raise SystemExit(main())
