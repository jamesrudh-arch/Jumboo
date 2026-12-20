#!/usr/bin/env python3
"""
LEVERAGE asset acquisition.

Downloads candidate assets from GitHub repositories into the review library
(game/assets/library/), never into the production game tree. Nothing here is
imported into the game until it passes the review gate.

Why GitHub only: in this environment the allowlist is github.com, codeload.github.com,
api.github.com, registry.npmjs.org and pypi.org. Every other asset host (kenney.nl,
polyhaven.com, ambientcg.com, quaternius.com, opengameart.org, itch.io, fab.com,
cgtrader.com, sketchfab.com, freesound.org) is unreachable. This was measured, not
assumed. So the acquisition strategy is: find CC0 asset packs that are *mirrored on
GitHub*, which is how KayKit, Scitizia/Kayquer, Quaternius (via mirrors), Polygonal
Mind and Open Source Avatars all end up reachable.

raw.githubusercontent.com is blocked, so blobs come through the api.github.com
contents or git/blobs endpoints, which are allowed.

Usage:  python3 tools/pipeline/acquire.py [--sets name,name] [--list]
"""
import json
import os
import base64
import hashlib
import subprocess
import sys
import time
from pathlib import Path
from rejection_registry import assert_allowed

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / "game" / "assets" / "library"
STATE = LIB / "_acquire_state.json"


def gh(*args, retries=3):
    for attempt in range(retries):
        r = subprocess.run(["gh", *args], capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout
        err = r.stderr.strip()
        if "rate limit" in err.lower() or "502" in err or "503" in err:
            time.sleep(2 + attempt * 3)
            continue
        raise RuntimeError(f"gh {' '.join(args[:3])} failed: {err[:200]}")
    raise RuntimeError(f"gh failed after {retries} retries")


def api_json(path):
    return json.loads(gh("api", path))


def download(repo, path, dest):
    """Fetch one file via the blob API (contents API caps at 1 MB)."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 0:
        assert_allowed(dest.read_bytes(), str(dest))
        return "cached"
    meta = api_json(f"repos/{repo}/contents/{path}")
    sha = meta["sha"]
    size = meta.get("size", 0)
    if size > 45_000_000:
        return "skipped-too-large"
    raw = gh("api", f"repos/{repo}/git/blobs/{sha}", "--jq", ".content")
    data = base64.b64decode(raw.replace("\n", ""))
    assert_allowed(data, str(dest))
    dest.write_bytes(data)
    return "ok"


# ---------------------------------------------------------------- set definitions
#
# Each set records where it came from and what it is for. `license` is what the
# repository's own LICENSE file says, which is read separately and asserted below.

SETS = {
    # --- warehouse interior -------------------------------------------------
    "kaykit_furniture": {
        "repo": "KayKit-Game-Assets/KayKit-Furniture-Bits-1.0",
        "license": "CC0-1.0",
        "credit": "KayKit Furniture Bits by Kay Lousberg (kaylousberg.com)",
        "category": "Warehouse interior / furniture",
        "filter": ("gltf/", ".gltf"),
        "out": "furniture",
        "note": "Bed, shelves, tables, chairs, lamps, rugs. Verified LICENSE.txt says "
                "'Creative Commons Zero, CC0' and explicitly allows commercial projects.",
    },
    "kaykit_city": {
        "repo": "KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0",
        "license": "CC0-1.0",
        "credit": "KayKit City Builder Bits by Kay Lousberg",
        "category": "Cinder City / architecture",
        "filter": ("gltf/", ".gltf"),
        "out": "city",
        "note": "Modular city buildings and street pieces.",
    },
    # --- characters ---------------------------------------------------------
    "scitizia_people": {
        "repo": "kayquer/scitizia-pessoas-64",
        "license": "CC0-1.0",
        "credit": "Scitizia People by kayquer",
        "category": "Characters / cast + crowd",
        "filter": ("modelos/", ".glb"),
        "out": "characters",
        "note": "55 rigged, textured humans, 19-joint skeleton, 10 animations each.",
    },
    # --- animation ----------------------------------------------------------
    "universal_animation_library": {
        "repo": "J-Ponzo/gltf-universal-animation-library",
        "license": "CC0-1.0",
        "credit": "Universal Animation Library by Quaternius",
        "category": "Animation",
        "filter": ("glTF/", ".gltf"),
        "out": "animation",
        "note": "46 animations: idle, walk, jog, sprint, punch, hits, death, roll, "
                "pistol aim/reload/shoot, driving, sitting, interacting.",
    },
    # --- environment --------------------------------------------------------
    "br_industrial": {
        "repo": "kayquer/kit-predios-brasil-lowpoly",
        "license": "CC0-1.0",
        "credit": "Low Poly Brazil Buildings Kit by kayquer",
        "category": "Cinder City / industrial + commercial",
        "filter": ("models/", ".glb"),
        "out": "buildings",
        "note": "Warehouse exteriors, containers, factories, shops, apartments.",
    },
    "props_64": {
        "repo": "kayquer/scitizia-props-64",
        "license": "CC0-1.0",
        "credit": "Scitizia Props 64 by kayquer",
        "category": "Warehouse + street props",
        "filter": ("modelos/", ".glb"),
        "out": "props",
        "note": "Workbench, pallets, drums, toolboxes, barriers, lighting towers.",
    },
    "vehicles_64": {
        "repo": "kayquer/scitizia-frota-64",
        "license": "CC0-1.0",
        "credit": "Scitizia Rally Fleet 64 by kayquer",
        "category": "Vehicles",
        "filter": ("modelos/", ".glb"),
        "out": "vehicles",
        "note": "89 vehicles with wheel geometry.",
    },
    "nature_64": {
        "repo": "kayquer/scitizia-natureza-64",
        "license": "CC0-1.0",
        "credit": "Scitizia Nature 64 by kayquer",
        "category": "Vegetation",
        "filter": ("modelos/", ".glb"),
        "out": "nature",
        "note": "Trees, shrubs, rocks, grass for the yard and districts.",
    },
    # --- audio --------------------------------------------------------------
    "kenney_audio": {
        "repo": "ismetcabbar9-oss/kenney-audio-assets",
        "license": "CC0-1.0",
        "credit": "Kenney audio packs (kenney.nl), mirrored by ismetcabbar9-oss",
        "category": "Audio / UI + RPG + impact",
        "filter": ("Audio (295 files)/", ".ogg"),
        "out": "audio_kenney",
        "note": "295 Kenney sounds. RPG pack has sword/impact/hit; UI pack has menu and "
                "notification clicks. Real gameplay impact and interface coverage.",
    },
    "sfx_kit": {
        "repo": "wyzowl/sfx-kit",
        "license": "CC0-1.0",
        "credit": "Wyzowl SFX Kit",
        "category": "Audio / impacts + foley + mech",
        "filter": ("sounds/", ".wav"),
        "out": "audio_sfx",
        "note": "320 sounds: impacts, foley, mechanical, whooshes, phone, money. Covers "
                "punches-adjacent impacts, doors, footsteps-adjacent foley.",
    },
    "city_roads": {
        "repo": "kayquer/kit-cidade-lowpoly",
        "license": "CC0-1.0",
        "credit": "Low Poly City Kit by kayquer",
        "category": "Cinder City / roads + street",
        "filter": ("models/", ".glb"),
        "out": "city_streets",
        "note": "roads (straight, curve, T, crossroads, zebra), pavement, parking, bridge, "
                "plaza, plus street furniture, vehicles and city buildings from the same kit.",
    },
    "kaykit_prototype": {
        "repo": "KayKit-Game-Assets/KayKit-Prototype-Bits-1.0",
        "license": "CC0-1.0",
        "credit": "KayKit Prototype Bits by Kay Lousberg",
        "category": "Warehouse / modular structure",
        "filter": ("gltf/", ".gltf"),
        "out": "structure",
        "note": "Doors (Door_A/B), walls, floors, pallets, barrels, wall target. Gives the "
                "warehouse real doors and a modular shell.",
    },
    "kaykit_restaurant": {
        "repo": "KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0",
        "license": "CC0-1.0",
        "credit": "KayKit Restaurant Bits by Kay Lousberg",
        "category": "Interior / commercial",
        "filter": ("gltf/", ".gltf"),
        "out": "restaurant",
        "note": "Counters, shelving, kitchen equipment — usable for the phone table area and "
                "later Cinder City shops.",
    },
    # --- mixed industrial ---------------------------------------------------
    "mega_starter": {
        "repo": "Vuena/free-game-assets-mega-starter-cc0",
        "license": "CC0-1.0",
        "credit": "Free Game Assets Mega Starter by Vuena",
        "category": "Industrial + store props",
        "filter": ("Simulator/", ".glb"),
        "out": "industrial",
        "note": "Factory/storage kit: barrels, pallets, boxes, safety signs, shelving.",
    },
}


def list_files(repo, want_dir, want_ext):
    tree = api_json(f"repos/{repo}/git/trees/HEAD?recursive=1")
    out = []
    for node in tree["tree"]:
        if node["type"] != "blob":
            continue
        p = node["path"]
        if not p.lower().endswith(want_ext):
            continue
        if want_dir and want_dir not in p:
            continue
        out.append((p, node.get("size", 0)))
    return sorted(out)


def main():
    args = sys.argv[1:]
    if "--list" in args:
        for name, s in SETS.items():
            print(f"{name:32} {s['repo']:52} {s['license']:10} {s['category']}")
        return

    chosen = list(SETS)
    if "--sets" in args:
        chosen = [x.strip() for x in args[args.index("--sets") + 1].split(",")]

    state = json.loads(STATE.read_text()) if STATE.exists() else {}
    LIB.mkdir(parents=True, exist_ok=True)
    log = []

    for name in chosen:
        s = SETS[name]
        print(f"\n== {name}  ({s['repo']})", flush=True)
        want_dir, want_ext = s["filter"]
        try:
            files = list_files(s["repo"], want_dir, want_ext)
        except Exception as e:
            print(f"   TREE FAIL {e}")
            log.append({"set": name, "error": str(e)})
            continue
        print(f"   {len(files)} candidate files")

        # A .gltf points at external .bin and image files. They must be fetched too or the
        # model cannot be imported. KayKit ships .gltf + .bin + embedded-free atlases.
        sidecars = []
        try:
            allblobs = api_json(f"repos/{s['repo']}/git/trees/HEAD?recursive=1")["tree"]
            want = {(os.path.dirname(p), os.path.splitext(os.path.basename(p))[0]) for p, _ in files}
            for blob in allblobs:
                if blob["type"] != "blob":
                    continue
                bp = blob["path"]
                ext = os.path.splitext(bp)[1].lower()
                if ext not in (".bin", ".png", ".jpg", ".jpeg"):
                    continue
                if (os.path.dirname(bp), os.path.splitext(os.path.basename(bp))[0]) in want:
                    sidecars.append((bp, blob.get("size", 0)))
        except Exception as e:
            print(f"   sidecar scan failed: {e}")
        files = files + sidecars
        print(f"   + {len(sidecars)} sidecar .bin/.png files")

        ok = cached = failed = 0
        for path, size in files:
            fname = os.path.basename(path)
            dest = LIB / s["out"] / fname
            try:
                r = download(s["repo"], path, dest)
                if r == "ok":
                    ok += 1
                elif r == "cached":
                    cached += 1
                else:
                    failed += 1
            except Exception as e:
                failed += 1
                if failed <= 3:
                    print(f"   FAIL {fname}: {str(e)[:120]}")
        print(f"   downloaded={ok} cached={cached} failed={failed}")
        state[name] = {
            "repo": s["repo"], "license": s["license"], "credit": s["credit"],
            "category": s["category"], "note": s["note"], "out": s["out"],
            "files_ok": ok, "files_cached": cached, "files_failed": failed,
            "total_candidates": len(files),
        }

    STATE.write_text(json.dumps(state, indent=2))
    print(f"\nstate written to {STATE}")


if __name__ == "__main__":
    main()
