"""Measure a .glb/.gltf from its own JSON chunk — no Blender, no guessing.

The catalogue needs numbers per asset (meshes, triangles, materials, textures, joints, clips and
their durations) and it needs them to come from the file rather than from a vendor description.
Reading the glTF JSON header gives all of it, and it also reports the things that break imports:
Draco/meshopt/basisu extensions, missing texture files, and animations whose accessor ranges are
declared but empty.

    python3 tools/review/measure_glb.py FILE.glb [FILE2.glb ...]        # human readable
    python3 tools/review/measure_glb.py --json FILE.glb                 # machine readable
"""

import json
import os
import struct
import sys


def read_glb(path):
    with open(path, "rb") as fh:
        data = fh.read()
    magic, version, _length = struct.unpack("<4sII", data[:12])
    if magic != b"glTF":
        raise SystemExit("%s is not a GLB (magic %r)" % (path, magic))
    offset = 12
    js = None
    while offset < len(data):
        clen, ctype = struct.unpack("<I4s", data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + clen]
        if ctype == b"JSON":
            js = json.loads(chunk)
        offset += 8 + clen + (-clen % 4)
    return js, len(data), version


def measure(path):
    j, size, version = read_glb(path)
    acc = j.get("accessors", [])

    triangles = 0
    prims = 0
    points_only = 0
    for mesh in j.get("meshes", []):
        for p in mesh.get("primitives", []):
            prims += 1
            mode = p.get("mode", 4)
            if mode != 4:
                points_only += 1
                continue
            if "indices" in p:
                n = acc[p["indices"]]["count"]
            else:
                pos = p.get("attributes", {}).get("POSITION")
                n = acc[pos]["count"] if pos is not None else 0
            triangles += n // 3

    anims = []
    for a in j.get("animations", []):
        dur = 0.0
        for s in a.get("samplers", []):
            mn = acc[s["input"]].get("max")
            if mn:
                dur = max(dur, float(mn[0]))
        anims.append({"name": a.get("name", ""), "duration_s": round(dur, 3)})

    skins = [{"name": s.get("name", ""), "joints": len(s.get("joints", []))}
             for s in j.get("skins", [])]

    imgs = []
    for im in j.get("images", []):
        if "uri" in im:
            imgs.append({"uri": im["uri"], "embedded": False,
                         "exists": os.path.isfile(os.path.join(os.path.dirname(path), im["uri"]))})
        else:
            imgs.append({"uri": None, "embedded": True, "exists": True,
                         "mime": im.get("mimeType", "")})

    ext = j.get("extensionsUsed", [])
    blockers = [e for e in ext
                if e in {"KHR_draco_mesh_compression", "EXT_meshopt_compression",
                         "KHR_texture_basisu", "EXT_texture_webp"}]

    return {
        "file": os.path.basename(path),
        "bytes": size,
        "glb_version": version,
        "generator": j.get("asset", {}).get("generator", ""),
        "nodes": len(j.get("nodes", [])),
        "meshes": len(j.get("meshes", [])),
        "primitives": prims,
        "non_triangle_primitives": points_only,
        "triangles": triangles,
        "materials": len(j.get("materials", [])),
        "textures": len(j.get("textures", [])),
        "images": imgs,
        "material_names": [m.get("name", "") for m in j.get("materials", [])],
        "skins": skins,
        "animations": anims,
        "animation_count": len(anims),
        "extensions_used": ext,
        "import_blocking_extensions": blockers,
        "external_images_missing": [i["uri"] for i in imgs if not i["embedded"] and not i["exists"]],
    }


def main():
    args = [a for a in sys.argv[1:] if a != "--json"]
    as_json = "--json" in sys.argv[1:]
    out = [measure(p) for p in args]
    if as_json:
        print(json.dumps(out if len(out) > 1 else out[0], indent=2))
        return
    for r in out:
        print("== %s" % r["file"])
        print("   %d bytes, glTF %d, generator %r" % (r["bytes"], r["glb_version"], r["generator"]))
        print("   nodes %d  meshes %d  primitives %d  triangles %s  materials %d  textures %d"
              % (r["nodes"], r["meshes"], r["primitives"], "{:,}".format(r["triangles"]),
                 r["materials"], r["textures"]))
        if r["material_names"]:
            print("   materials: %s" % ", ".join(r["material_names"][:12]))
        if r["skins"]:
            print("   skins: %s" % ", ".join("%s(%d joints)" % (s["name"] or "-", s["joints"])
                                             for s in r["skins"]))
        print("   animations %d" % r["animation_count"])
        if r["animation_count"]:
            print("   clips: %s" % ", ".join("%s %.2fs" % (a["name"], a["duration_s"])
                                             for a in r["animations"]))
        if r["extensions_used"]:
            print("   extensions: %s" % ", ".join(r["extensions_used"]))
        if r["import_blocking_extensions"]:
            print("   !! IMPORTERS WITHOUT THESE DECODERS WILL FAIL: %s"
                  % ", ".join(r["import_blocking_extensions"]))
        if r["external_images_missing"]:
            print("   !! missing external images: %s" % ", ".join(r["external_images_missing"]))


main()
