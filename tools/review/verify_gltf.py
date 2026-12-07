"""Static compatibility check for staged glTF/GLB files.

This does NOT import anything into Godot — there is no Godot binary in this environment, so no
claim of Godot compatibility can be made or is made here. What it does is read the glTF container
and report the things that decide whether an import will be straightforward or will need work:

  * glTF version and whether the JSON chunk parses
  * extensions used / required (a required extension Godot lacks is a hard blocker)
  * whether buffers and images are embedded, external, or data-URIs (external files are missing
    dependencies the moment you move the .glb)
  * image MIME types — the runtime has no JPEG decoder, so JPEG textures must be converted
  * mesh compression (Draco, meshopt) which needs an importer that supports it
  * skins and animations, with animation names and durations
  * vertex attribute sets, so COLOR_0 / TANGENT surprises show up before import

    python3 tools/review/verify_gltf.py --manifest asset_review/catalogue/manifest.json \
        --out asset_review/catalogue/gltf_check.json
"""

import argparse
import base64
import json
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

RISKY_REQUIRED = {"KHR_draco_mesh_compression", "EXT_meshopt_compression",
                  "KHR_mesh_quantization", "EXT_texture_webp", "KHR_materials_pbrSpecularGlossiness"}


def read_glb(path):
    with open(path, "rb") as fh:
        blob = fh.read()
    if blob[:4] != b"glTF":
        raise ValueError("not a GLB (magic %r)" % blob[:4])
    ver, total = struct.unpack("<II", blob[4:12])
    clen, _ctype = struct.unpack("<II", blob[12:20])
    if blob[16:20] != b"JSON":
        raise ValueError("first chunk is not JSON")
    doc = json.loads(blob[20:20 + clen])
    bin_len = 0
    if len(blob) > 20 + clen + 8:
        blen, _btype = struct.unpack("<II", blob[20 + clen:28 + clen])
        bin_len = blen
    return doc, ver, total, bin_len


def check(path):
    out = {"file": os.path.relpath(path, ROOT), "bytes": os.path.getsize(path)}
    try:
        doc, ver, total, bin_len = read_glb(path)
    except Exception as exc:
        out["error"] = str(exc)
        return out

    out["gltf_version"] = ver
    out["declared_length_matches"] = (total == os.path.getsize(path))
    out["embedded_bin_bytes"] = bin_len
    out["extensions_used"] = doc.get("extensionsUsed", [])
    req = doc.get("extensionsRequired", [])
    out["extensions_required"] = req
    out["blocking_extensions"] = [e for e in req if e in RISKY_REQUIRED]

    buffers = doc.get("buffers", [])
    out["external_buffers"] = [b.get("uri") for b in buffers
                               if b.get("uri") and not b["uri"].startswith("data:")]

    images = doc.get("images", [])
    mimes, external_images, data_uris = [], [], 0
    for im in images:
        uri = im.get("uri", "")
        if uri.startswith("data:"):
            data_uris += 1
            mimes.append(uri[5:uri.index(";")] if ";" in uri else "unknown")
        elif uri:
            external_images.append(uri)
            ext = os.path.splitext(uri)[1].lower()
            mimes.append({"": "unknown"}.get(ext, ext.lstrip(".")))
        else:
            mimes.append(im.get("mimeType", "bufferView"))
    out["image_count"] = len(images)
    out["image_mime_types"] = sorted(set(mimes))
    out["external_images"] = external_images
    out["data_uri_images"] = data_uris
    out["images_need_jpeg_conversion"] = any("jpeg" in m or "jpg" in m for m in mimes)

    out["mesh_count"] = len(doc.get("meshes", []))
    out["material_count"] = len(doc.get("materials", []))
    attrs = set()
    prim_modes = set()
    for m in doc.get("meshes", []):
        for p in m.get("primitives", []):
            attrs.update(p.get("attributes", {}).keys())
            prim_modes.add(p.get("mode", 4))
    out["vertex_attributes"] = sorted(attrs)
    out["primitive_modes"] = sorted(prim_modes)
    out["has_color0"] = "COLOR_0" in attrs

    skins = doc.get("skins", [])
    out["skin_count"] = len(skins)
    out["joint_counts"] = [len(s.get("joints", [])) for s in skins]
    anims = doc.get("animations", [])
    out["animation_count"] = len(anims)
    out["animation_names"] = [a.get("name", "") for a in anims]
    if anims:
        # duration = max input accessor max
        acc = doc.get("accessors", [])
        dur = 0.0
        for a in anims:
            for s in a.get("samplers", []):
                m = acc[s["input"]].get("max")
                if m:
                    dur = max(dur, float(m[0]))
        out["animation_max_seconds"] = round(dur, 3)

    out["nodes"] = len(doc.get("nodes", []))
    out["generator"] = doc.get("asset", {}).get("generator")

    # a short, honest verdict
    issues = []
    if out["blocking_extensions"]:
        issues.append("requires %s" % ", ".join(out["blocking_extensions"]))
    if out["external_buffers"]:
        issues.append("references external buffers %s" % out["external_buffers"])
    if out["external_images"]:
        issues.append("references %d external image file(s)" % len(out["external_images"]))
    if out["images_need_jpeg_conversion"]:
        issues.append("contains JPEG textures (needs PNG conversion for this runtime)")
    # --- mobile cost estimates (geometry/draw-call budget, NOT a frame-rate measurement) ----
    # draw calls ~= one per primitive per material slot; texture memory assumes RGBA8 on upload
    draw_calls = sum(len(m.get("primitives", [])) for m in doc.get("meshes", []))
    out["estimated_draw_calls"] = draw_calls
    tex_bytes = 0
    for im in images:
        w = hh = None
        for bv_id in [im.get("bufferView")]:
            pass
        # size is unknown without decoding; report count and MIME instead of inventing bytes
    out["texture_count"] = len(images)
    out["mobile_notes"] = []
    if out.get("triangles_estimate", 0) > 60000:
        out["mobile_notes"].append("high triangle count for a mobile budget")
    if any("ktx2" in m or "basisu" in m for m in mimes):
        out["mobile_notes"].append("KHR_texture_basisu textures need a compressor toolchain")
    if any("webp" in m for m in mimes):
        out["mobile_notes"].append("WebP textures are not loadable without a converter")
    if draw_calls > 12:
        out["mobile_notes"].append("many primitives -> many draw calls")

    triangle_total = 0
    acc = doc.get("accessors", [])
    for m in doc.get("meshes", []):
        for pr in m.get("primitives", []):
            i = pr.get("indices")
            if i is not None and i < len(acc):
                triangle_total += acc[i]["count"] // 3
    out["triangles"] = triangle_total
    if triangle_total > 60000:
        out["mobile_notes"].append("over 60k triangles in one file")

    out["import_notes"] = issues
    out["verdict"] = ("self-contained, extension-clean" if not issues else "; ".join(issues))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default=os.path.join(ROOT, "asset_review", "catalogue",
                                                       "manifest.json"))
    ap.add_argument("--out", default=os.path.join(ROOT, "asset_review", "catalogue",
                                                  "gltf_check.json"))
    args = ap.parse_args()

    manifest = json.load(open(args.manifest))
    results = []
    for e in manifest["entries"]:
        if e["format"] not in ("glb", "gltf"):
            continue
        results.append(check(os.path.join(ROOT, e["staged"])))

    with open(args.out, "w") as fh:
        json.dump(results, fh, indent=2)

    clean = sum(1 for r in results if r.get("verdict") == "self-contained, extension-clean")
    print("checked %d glTF files: %d self-contained, %d with notes"
          % (len(results), clean, len(results) - clean))
    for r in results:
        if r.get("verdict") != "self-contained, extension-clean":
            print("  %-30s %s" % (os.path.basename(r["file"]), r.get("verdict")))


main()
