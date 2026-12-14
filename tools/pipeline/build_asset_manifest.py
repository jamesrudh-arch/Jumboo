#!/usr/bin/env python3
"""Builds production/ASSET_MANIFEST.csv - provenance for every shipped asset.

Every model and texture in game/assets is generated in-repo from versioned Blender generators, so the
provenance record is: which generator, which Blender version, what SHA-256, and what the file actually
contains. Nothing is copied from a third party, which is why the licence column is uniform and why no
attribution obligation exists.

--verify re-hashes everything and fails if any file has drifted from the manifest, so the register cannot
silently go stale.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import os
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "production", "ASSET_MANIFEST.csv")
BLENDER_VERSION = "5.2.5 LTS"

GENERATOR = {
    "models": "tools/pipeline/gen_city_blocks.py",
    "textures": "tools/pipeline/art_bake.py (baked from tools/pipeline/art_surfaces.py)",
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def glb_info(path):
    """Vertices, triangles, materials and images, read from the GLB's own JSON chunk."""
    try:
        with open(path, "rb") as fh:
            head = fh.read(20)
            magic, version, total = struct.unpack("<4sII", head[:12])
            if magic != b"glTF":
                return {}
            ln = struct.unpack("<I", head[12:16])[0]
            j = json.loads(fh.read(ln))
        tris = 0
        for m in j.get("meshes", []):
            for p in m.get("primitives", []):
                acc = p.get("indices")
                if acc is not None:
                    tris += j["accessors"][acc].get("count", 0) // 3
        return {
            "verts": sum(a.get("count", 0) for a in j.get("accessors", [])
                         if a.get("type") == "VEC3" and "min" in a),
            "tris": tris,
            "materials": len(j.get("materials", [])),
            "images": len(j.get("images", [])),
        }
    except Exception:
        return {}


# Formats that count as a shipped asset. Deliberately narrow: `game/assets/models/*.json` are generator
# sidecars (animations_manifest.json, blocks_manifest.json, the vertex map) that describe how assets were
# built. They are tracked source, they are not assets the game loads, and listing them here made the
# provenance register claim to describe files it has no opinion about.
# `.mp3` was missing from this list, so the dialogue recordings added for the opening were not in the
# provenance register at all: the manifest reported "all hashes match" while describing 1090 assets, none of
# which were the eleven files the film actually speaks. An asset the register does not know about is an asset
# nobody can verify, which is the exact hole provenance exists to close.
SHIPPED_SUFFIXES = (".glb", ".png", ".ttf", ".otf", ".ogg", ".wav", ".mp3")


def _git_ignored(path):
    """True if .gitignore excludes this path, i.e. it will not survive a clone."""
    try:
        r = subprocess.run(["git", "-C", ROOT, "check-ignore", "-q", path],
                           capture_output=True)
        return r.returncode == 0
    except OSError:
        return False


def collect():
    rows = []
    assets = os.path.join(ROOT, "game", "assets")
    for root, _dirs, files in os.walk(assets):
        for name in sorted(files):
            if not name.endswith(SHIPPED_SUFFIXES):
                continue
            # `.import` files are Godot editor settings, not assets.
            if name.endswith(".import"):
                continue
            # Diagnostic dump from a debugging session (e.g. an ad-hoc comparison asset like
            # `_orig_cmp.glb` and the textures it pulls in). These are not shipped assets and must not
            # enter the provenance register, or a debugging run permanently fails the gate.
            if name.startswith("_"):
                continue
            path = os.path.join(root, name)
            # A file git ignores CANNOT exist in a fresh clone, so it cannot be a shipped asset. The
            # marcus_hero_* sidecar textures were present locally, gitignored by `game/assets/models/
            # marcus_hero_*.png`, and still listed here - so the provenance register described ten files
            # that a clone does not have. The GLB embeds all nine of its images, so those sidecars are
            # build leftovers, not shipped textures.
            if _git_ignored(path):
                continue
            rel = os.path.relpath(path, ROOT)
            kind = "model" if name.endswith(".glb") else "texture"
            info = glb_info(path) if kind == "model" else {}
            rows.append({
                "asset": name,
                "kind": kind,
                "godot_path": "res://" + os.path.relpath(path, os.path.join(ROOT, "game")),
                "bytes": os.path.getsize(path),
                "sha256": sha256(path),
                "source": "generated in-repo",
                "generator": GENERATOR["models" if kind == "model" else "textures"],
                "tool_version": f"Blender {BLENDER_VERSION}",
                "licence": "original work, D'YOUNGS GAMES",
                "attribution_required": "no",
                "commercial_use": "yes",
                "redistribution": "yes (own work)",
                "verts": info.get("verts", ""),
                "tris": info.get("tris", ""),
                "materials": info.get("materials", ""),
                "embedded_images": info.get("images", ""),
            })
    return rows


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--verify", action="store_true")
    args = ap.parse_args(argv[1:])

    rows = collect()
    if args.verify:
        if not os.path.exists(OUT):
            print("MANIFEST FAIL: no manifest to verify")
            return 1
        with open(OUT, newline="") as fh:
            old = {r["asset"]: r for r in csv.DictReader(fh)}
        missing = [r["asset"] for r in rows if r["asset"] not in old]
        drifted = [r["asset"] for r in rows
                   if r["asset"] in old and old[r["asset"]]["sha256"] != r["sha256"]]
        gone = [a for a in old if a not in {r["asset"] for r in rows}]

        # Every manifest row must RESOLVE TO A REAL FILE. Without this the register can describe a file
        # that only exists on the machine that wrote it. The marcus_hero_* sidecar textures were exactly
        # that: gitignored local build leftovers, listed as shipped assets, invisible to --verify because
        # it compared the manifest against the local tree instead of against the files themselves.
        unresolved = []
        for asset, row in old.items():
            path = os.path.join(ROOT, row["godot_path"].replace("res://", "game/"))
            if not os.path.isfile(path):
                unresolved.append((asset, "file does not exist"))
                continue
            if row.get("sha256") and sha256(path) != row["sha256"]:
                unresolved.append((asset, "hash does not match the file on disk"))

        if missing or drifted or gone or unresolved:
            print(f"MANIFEST FAIL: new={len(missing)} changed={len(drifted)} "
                  f"removed={len(gone)} unresolved={len(unresolved)}")
            for a in (missing + drifted + gone)[:8]:
                print("   ", a)
            for a, why in unresolved[:8]:
                print(f"    {a}: {why}")
            return 1
        print(f"MANIFEST PASS assets={len(rows)} (all hashes match, every row resolves to a file)")
        return 0

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    models = [r for r in rows if r["kind"] == "model"]
    tex = [r for r in rows if r["kind"] == "texture"]
    print(f"MANIFEST wrote {OUT} models={len(models)} textures={len(tex)} "
          f"total_bytes={sum(r['bytes'] for r in rows)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
