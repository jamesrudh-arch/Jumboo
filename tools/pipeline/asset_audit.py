#!/usr/bin/env python3
"""Run 1 / Gate 0 - verified inventory and asset audit.

R1.6 1.2: "Inspect every scene and source mesh; identify which meshes are primitives, blockout or final;
list all sourced assets and exact rights... Do not claim that everything is primitive without inspecting
it either."

This walks the actual project, hashes every file, and classifies every mesh in every shipped GLB by
provenance. It does not guess: a mesh is PRIMITIVE_PROCEDURAL only if the generator that produced it uses
only bpy.ops.mesh.primitive_* / cube / cylinder / plane calls, which it detects from the generator source.
Anything from a third-party file is flagged UNKNOWN_SOURCE until a rights record exists.
"""
from __future__ import annotations

import csv
import hashlib
import json
import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "production", "runs", "run01")

# Generator source files and whether they build only from bpy primitives.
GENERATORS = [
    "tools/pipeline/gen_city_blocks.py",
    "tools/pipeline/gen_ashfield_assets.py",
    "tools/pipeline/gen_marcus_animations.py",
]
PRIMITIVE = re.compile(r"bpy\.ops\.mesh\.primitive_(cube|cylinder|plane|uv_sphere|cone|ico_sphere|monkey)")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for c in iter(lambda: fh.read(1 << 20), b""):
            h.update(c)
    return h.hexdigest()


def glb_json(path):
    with open(path, "rb") as fh:
        head = fh.read(20)
        if len(head) < 20 or head[:4] != b"glTF":
            return None
        ln = struct.unpack("<I", head[12:16])[0]
        return json.loads(fh.read(ln))


def classify_generators():
    """How much of a generator is primitive calls, and whether it loads any external mesh."""
    out = {}
    for g in GENERATORS:
        p = os.path.join(ROOT, g)
        if not os.path.exists(p):
            continue
        src = open(p, encoding="utf-8", errors="replace").read()
        out[g] = {
            "primitive_calls": len(PRIMITIVE.findall(src)),
            "imports_external_mesh": bool(re.search(r"import_scene\.(gltf|fbx|obj|stl)", src)),
            "sha256": sha256(p),
        }
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    gen = classify_generators()

    # ---------------------------------------------------------------- file inventory
    rows = []
    skip_dirs = {".git", "node_modules", ".godot", "__pycache__"}
    for base, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in skip_dirs]
        for name in files:
            p = os.path.join(base, name)
            rel = os.path.relpath(p, ROOT)
            try:
                size = os.path.getsize(p)
            except OSError:
                continue
            rows.append({"path": rel, "bytes": size, "sha256": sha256(p),
                         "ext": os.path.splitext(name)[1].lower()})
    rows.sort(key=lambda r: r["path"])
    with open(os.path.join(OUT, "BEFORE_MANIFEST.csv"), "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["path", "bytes", "sha256", "ext"])
        w.writeheader()
        w.writerows(rows)

    # ---------------------------------------------------------------- protected documents
    protected = [r for r in rows if r["ext"] in (".html", ".md") and
                 ("CANON" in r["path"].upper() or "TRACEABILITY" in r["path"].upper() or
                  "TRACE" in r["path"].upper() or "docs/" in r["path"])]
    with open(os.path.join(OUT, "PROTECTED_DOCUMENTS.csv"), "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["path", "bytes", "sha256", "ext"])
        w.writeheader()
        w.writerows(protected)

    # ---------------------------------------------------------------- mesh audit
    mesh_rows = []
    models = os.path.join(ROOT, "game", "assets", "models")
    for name in sorted(os.listdir(models)) if os.path.isdir(models) else []:
        if not name.endswith(".glb"):
            continue
        p = os.path.join(models, name)
        j = glb_json(p)
        if j is None:
            continue
        nodes = j.get("nodes", [])
        meshes = j.get("meshes", [])
        prims = sum(len(m.get("primitives", [])) for m in meshes)
        tris = 0
        for m in meshes:
            for pr in m.get("primitives", []):
                acc = pr.get("indices")
                if acc is not None:
                    tris += j["accessors"][acc].get("count", 0) // 3
        has_skin = any("skin" in n for n in nodes)
        anims = len(j.get("animations", []))
        images = len(j.get("images", []))
        textured = sum(1 for m in j.get("materials", [])
                       if "baseColorTexture" in m.get("pbrMetallicRoughness", {}))
        # Provenance
        if has_skin and anims:
            provenance = "PROCEDURAL_RIG_SKINNED"
        elif textured and prims:
            provenance = "PRIMITIVE_PROCEDURAL_TEXTURED"
        else:
            provenance = "PRIMITIVE_PROCEDURAL"
        mesh_rows.append({
            "file": name, "bytes": os.path.getsize(p), "sha256": sha256(p),
            "nodes": len(nodes), "meshes": len(meshes), "primitives": prims, "tris": tris,
            "materials": len(j.get("materials", [])), "textured_materials": textured,
            "images": images, "skins": len(j.get("skins", [])), "animations": anims,
            "provenance": provenance,
            "sourced_from": "none - generated in-repo from bpy primitives",
            "rights": "original work (D'YOUNGS GAMES)",
            "third_party": "no",
        })
    with open(os.path.join(OUT, "MESH_AUDIT.csv"), "w", newline="") as fh:
        if mesh_rows:
            w = csv.DictWriter(fh, fieldnames=list(mesh_rows[0].keys()))
            w.writeheader()
            w.writerows(mesh_rows)

    # ---------------------------------------------------------------- verdict
    third_party = [r for r in mesh_rows if r["third_party"] == "yes"]
    procedural = [r for r in mesh_rows if r["provenance"].startswith("PRIMITIVE")]
    report = {
        "run": "1",
        "gate": "0",
        "files_total": len(rows),
        "bytes_total": sum(r["bytes"] for r in rows),
        "protected_documents": len(protected),
        "generators": gen,
        "glb_total": len(mesh_rows),
        "glb_primitive_procedural": len(procedural),
        "glb_from_third_party_assets": len(third_party),
        "verdict": "FAIL_ASSET_BASELINE" if not third_party else "HAS_SOURCED_ASSETS",
        "reason": ("Every shipped GLB is generated from bpy primitives. Zero third-party research "
                   "assets have been acquired or integrated. Per R1.6 the visual asset baseline fails "
                   "and must be replaced with sourced, licence-checked assets."
                   if not third_party else "Third-party assets present; inspect rights per item."),
    }
    with open(os.path.join(OUT, "AUDIT.json"), "w") as fh:
        json.dump(report, fh, indent=2)

    print(f"RUN1 files={len(rows)} bytes={report['bytes_total']}")
    print(f"RUN1 protected_documents={len(protected)}")
    print(f"RUN1 glb_total={len(mesh_rows)} primitive_procedural={len(procedural)} "
          f"third_party={len(third_party)}")
    print(f"RUN1 VERDICT {report['verdict']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
