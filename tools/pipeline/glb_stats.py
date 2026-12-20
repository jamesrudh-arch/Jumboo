#!/usr/bin/env python3
"""Report the real geometry budget of every shipped GLB, so asset claims can be checked against bytes.

Written because "the district exists" and "the district is production architecture" are different claims
and file size does not distinguish them. A one-plane road and a modelled street can be similar sizes. This
prints vertex and triangle counts, the vertex/triangle ratio (2.0 means every triangle is disconnected -
typical of generated boxes, and impossible for a welded, shaded surface), the axis-aligned bounds, whether
materials are double sided, and how many textures are embedded.

Usage:  python3 tools/pipeline/glb_stats.py [glob ...]
"""
import json
import struct
import sys
import glob
import os


def read_glb(path):
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:4] != b"glTF":
        raise ValueError("not a GLB: " + path)
    json_len = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + json_len]), len(data)


def stats(path):
    doc, size = read_glb(path)
    accessors = doc.get("accessors", [])
    verts = tris = 0
    lo = [1e30] * 3
    hi = [-1e30] * 3
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            pos_ref = prim.get("attributes", {}).get("POSITION")
            if pos_ref is None:
                continue
            pos = accessors[pos_ref]
            verts += pos.get("count", 0)
            if "indices" in prim:
                tris += accessors[prim["indices"]].get("count", 0) // 3
            for i in range(3):
                if "min" in pos and "max" in pos:
                    lo[i] = min(lo[i], pos["min"][i])
                    hi[i] = max(hi[i], pos["max"][i])
    materials = doc.get("materials", [])
    double_sided = sum(1 for m in materials if m.get("doubleSided", False))
    images = len(doc.get("images", []))
    ratio = (verts / tris) if tris else float("inf")
    return {
        "name": os.path.basename(path),
        "bytes": size,
        "verts": verts,
        "tris": tris,
        "ratio": ratio,
        "size": [round(hi[i] - lo[i], 2) for i in range(3)],
        "materials": len(materials),
        "double_sided": double_sided,
        "images": images,
        "skins": len(doc.get("skins", [])),
        "anims": len(doc.get("animations", [])),
    }


def main(argv):
    patterns = argv[1:] or ["game/assets/models/*.glb"]
    paths = []
    for p in patterns:
        paths.extend(sorted(glob.glob(p)))
    if not paths:
        print("no GLB matched")
        return 2
    rows = [stats(p) for p in paths]
    print("%-34s %9s %7s %7s %6s %-22s %4s %3s %3s %3s %3s" % (
        "asset", "bytes", "verts", "tris", "v/t", "extent x/y/z (m)", "mat", "2s", "img", "sk", "anm"))
    for r in rows:
        print("%-34s %9d %7d %7d %6.2f %-22s %4d %3d %3d %3d %3d" % (
            r["name"], r["bytes"], r["verts"], r["tris"], r["ratio"],
            "/".join(str(v) for v in r["size"]), r["materials"],
            r["double_sided"], r["images"], r["skins"], r["anims"]))
    flag = [r for r in rows if r["tris"] < 100 and not r["skins"]]
    if flag:
        print("\nUnder 100 triangles (blockout, not production geometry):")
        for r in flag:
            print("  - %s : %d triangles, extent %s m" % (r["name"], r["tris"], r["size"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
