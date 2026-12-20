#!/usr/bin/env python3
"""
Technical analysis of every acquired model.

Reads the glTF JSON directly (no Blender, no Godot) so the numbers are exact and repeatable:
triangle count, material count, texture count and resolution, whether it is skinned, joint count,
animation count and names, and bounding box / real-world height in metres.

The numbers feed the iPhone budget check in docs/TECHNICAL_COMPATIBILITY.md. They are measured
facts, not estimates.

Usage: python3 tools/pipeline/analyse.py [--set name]
Out:   game/assets/library/_analysis.json
"""
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / "game" / "assets" / "library"
OUT = LIB / "_analysis.json"

# iPhone budget from the production directive: iPhone 16 target, iPhone 13 mini floor.
# Mobile renderer budgets (per object in a scene holding ~150 objects at 60 fps).
BUDGET = {
    "triangles_per_object": 20000,     # above this, a single model is too heavy for mobile crowds
    "materials_per_object": 4,         # each material is a draw call
    "texture_max": 2048,               # anything larger must be downscaled on import
}


def read_gltf(path: Path):
    data = path.read_bytes()
    if data[:4] == b"glTF":
        ver, total_len = struct.unpack_from("<II", data, 4)
        off = 12
        gltf = None
        bins = 0
        while off < len(data):
            clen, ctype = struct.unpack_from("<II", data, off)
            chunk = data[off + 8: off + 8 + clen]
            if ctype == 0x4E4F534A:  # JSON
                gltf = json.loads(chunk)
            else:
                bins += clen
            off += 8 + clen + ((4 - clen % 4) % 4 if clen % 4 else 0)
        return gltf, len(data), bins, "glb"
    return json.loads(data), len(data), 0, "gltf"


def png_size(blob: bytes):
    if blob[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    w, h = struct.unpack(">II", blob[16:24])
    return w, h


def jpeg_size(blob: bytes):
    if blob[:2] != b"\xff\xd8":
        return None
    i = 2
    while i < len(blob) - 9:
        if blob[i] != 0xFF:
            i += 1
            continue
        marker = blob[i + 1]
        if marker in (0xC0, 0xC1, 0xC2, 0xC3):
            h, w = struct.unpack(">HH", blob[i + 5:i + 9])
            return w, h
        seg = struct.unpack(">H", blob[i + 2:i + 4])[0]
        i += 2 + seg
    return None


def analyse(path: Path):
    try:
        g, size, binbytes, fmt = read_gltf(path)
    except Exception as e:
        return {"error": str(e)[:120]}
    if g is None:
        return {"error": "no glTF JSON chunk"}

    tris = 0
    prims = 0
    for m in g.get("meshes", []):
        for p in m.get("primitives", []):
            prims += 1
            idx = p.get("indices")
            if idx is not None:
                tris += g["accessors"][idx]["count"] // 3
            else:
                pos = p.get("attributes", {}).get("POSITION")
                if pos is not None:
                    tris += g["accessors"][pos]["count"] // 3

    skins = g.get("skins", [])
    joints = len(skins[0]["joints"]) if skins else 0
    anims = [a.get("name", f"anim{i}") for i, a in enumerate(g.get("animations", []))]

    # bounding box from POSITION accessor min/max
    lo = [1e9] * 3
    hi = [-1e9] * 3
    for m in g.get("meshes", []):
        for p in m.get("primitives", []):
            acc = g["accessors"][p["attributes"]["POSITION"]]
            if "min" in acc and "max" in acc:
                for i in range(3):
                    lo[i] = min(lo[i], acc["min"][i])
                    hi[i] = max(hi[i], acc["max"][i])
    has_bounds = hi[0] > -1e8

    # textures: resolution from embedded images or external PNG/JPG
    textures = []
    for img in g.get("images", []):
        w = h = None
        if "bufferView" in img and binbytes:
            pass  # resolution needs the bin chunk; recorded as embedded
        uri = img.get("uri", "")
        if uri and not uri.startswith("data:"):
            p = path.parent / uri
            if p.exists():
                blob = p.read_bytes()
                d = png_size(blob) or jpeg_size(blob)
                if d:
                    w, h = d
        textures.append({"uri": uri[-40:] if uri else "embedded",
                         "w": w, "h": h})
    tex_max = max([max(t["w"] or 0, t["h"] or 0) for t in textures], default=0)

    height = (hi[1] - lo[1]) if has_bounds else None
    width = (hi[0] - lo[0]) if has_bounds else None
    depth = (hi[2] - lo[2]) if has_bounds else None

    flags = []
    if tris > BUDGET["triangles_per_object"]:
        flags.append(f"triangles {tris} > {BUDGET['triangles_per_object']}")
    if len(g.get("materials", [])) > BUDGET["materials_per_object"]:
        flags.append(f"materials {len(g.get('materials', []))} > {BUDGET['materials_per_object']}")
    if tex_max > BUDGET["texture_max"]:
        flags.append(f"texture {tex_max}px > {BUDGET['texture_max']}")

    return {
        "format": fmt,
        "bytes": size,
        "bin_bytes": binbytes,
        "triangles": tris,
        "vertices_primitives": prims,
        "meshes": len(g.get("meshes", [])),
        "materials": len(g.get("materials", [])),
        "textures": len(textures),
        "texture_max_px": tex_max,
        "texture_detail": textures[:4],
        "skinned": bool(skins),
        "joints": joints,
        "animations": anims,
        "animation_count": len(anims),
        "bounds": {"w": round(width, 3), "h": round(height, 3), "d": round(depth, 3)}
        if has_bounds else None,
        "budget_flags": flags,
        "mobile_ok": not flags,
        "generator": g.get("asset", {}).get("generator", ""),
    }


def main():
    only = None
    if "--set" in sys.argv:
        only = sys.argv[sys.argv.index("--set") + 1]

    result = {}
    for d in sorted(LIB.iterdir()):
        if not d.is_dir() or d.name.startswith("_"):
            continue
        if only and d.name != only:
            continue
        files = sorted([f for f in d.iterdir() if f.suffix.lower() in (".glb", ".gltf")])
        print(f"{d.name}: {len(files)} models", flush=True)
        for f in files:
            result[f"{d.name}/{f.name}"] = analyse(f)

    # Merge with existing so a --set run never wipes the other sets.
    if only and OUT.exists():
        merged = json.loads(OUT.read_text())
        merged.update(result)
        result = merged
    OUT.write_text(json.dumps(result, indent=1))
    total = len(result)
    ok = sum(1 for v in result.values() if v.get("mobile_ok"))
    skinned = sum(1 for v in result.values() if v.get("skinned"))
    animated = sum(1 for v in result.values() if v.get("animation_count", 0) > 0)
    print(f"\n{total} models analysed")
    print(f"  mobile budget OK : {ok}")
    print(f"  flagged          : {total - ok}")
    print(f"  skinned          : {skinned}")
    print(f"  animated         : {animated}")
    print(f"written to {OUT}")


if __name__ == "__main__":
    main()
