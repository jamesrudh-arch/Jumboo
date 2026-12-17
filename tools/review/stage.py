"""Stage curated assets into the review directory and write the provenance manifest.

Nothing here touches the playable project. Each staged file is copied out of a downloaded CC0
library into `asset_review/acquired/<category>/` and recorded with the exact upstream repository,
commit and path it came from, plus a sha256 so a preview can be proven to match the file.

    python3 tools/review/stage.py --dry-run
    python3 tools/review/stage.py
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, "asset_review")
ACQ = os.path.join(REVIEW, "acquired")

K = "/tmp/kenney/3d"
G = "/tmp/gltf/Models"
V = "/tmp/vam/assets/parts"
MH = "/home/user/Jumboo/asset_review/acquired/makehuman"
MHJS = "/tmp/mhjs/package/public/data"

# category, staged name, source path, source kind, licence, upstream repo, upstream path, note
SEL = [
    # ---- furniture -------------------------------------------------------------
    ("furniture", "chair_wood",      f"{K}/furniture/chair.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/furniture/chair.glb", "Kenney Furniture Kit"),
    ("furniture", "table_large",     f"{K}/furniture/table.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/furniture/table.glb", "Kenney Furniture Kit"),
    ("furniture", "lounge_sofa",     f"{K}/furniture/loungeSofa.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/furniture/loungeSofa.glb", "Kenney Furniture Kit"),
    ("furniture", "cabinet_bookshelf", f"{K}/furniture/bookcaseClosed.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/furniture/bookcaseClosed.glb", "Kenney Furniture Kit"),
    ("furniture", "kitchen_stove",   f"{K}/furniture/kitchenStove.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/furniture/kitchenStove.glb", "Kenney Furniture Kit"),

    # ---- buildings -------------------------------------------------------------
    ("buildings", "residential_house_a", f"{K}/city-suburban/building-type-a.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-suburban/building-type-a.glb", "Kenney City Kit Suburban"),
    ("buildings", "commercial_shop", f"{K}/city-commercial/building-a.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-commercial/building-a.glb", "Kenney City Kit Commercial"),
    ("buildings", "industrial_factory", f"{K}/city-industrial/building-a.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-industrial/building-a.glb", "Kenney City Kit Industrial"),
    ("buildings", "detail_awning",   f"{K}/city-commercial/detail-awning.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-commercial/detail-awning.glb", "Kenney City Kit Commercial"),

    # ---- roads / urban infrastructure -----------------------------------------
    ("roads", "road_street_cross",   f"{K}/city-roads/road-crossing.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-roads/road-crossing.glb", "Kenney City Kit Roads"),
    ("roads", "road_straight",       f"{K}/city-roads/road-straight-half.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-roads/road-straight-half.glb", "Kenney City Kit Roads"),
    ("roads", "street_light_curved",         f"{K}/city-roads/light-curved.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/city-roads/light-curved.glb", "Kenney City Kit Roads"),

    # ---- vehicles --------------------------------------------------------------
    ("vehicles", "car_sedan",        f"{K}/car/sedan.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/car/sedan.glb", "Kenney Car Kit"),
    ("vehicles", "car_van",          f"{K}/car/van.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/car/van.glb", "Kenney Car Kit"),
    ("vehicles", "truck_delivery",   f"{K}/car/truck.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/car/truck.glb", "Kenney Car Kit"),

    # ---- props / vegetation ----------------------------------------------------
    ("props", "tree_pine",           f"{K}/nature/tree_pineDefaultA.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/nature/tree_pineDefaultA.glb", "Kenney Nature Kit"),
    ("props", "crate_wooden",        f"{K}/prototype/crate.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/prototype/crate.glb", "Kenney Prototype Kit"),
    ("props", "barrel",              f"{K}/survival/barrel.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/survival/barrel.glb", "Kenney Prototype Kit"),

    # ---- weapons ---------------------------------------------------------------
    ("weapons", "blaster_a",         f"{K}/blaster/blaster-a.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/blaster/blaster-a.glb", "Kenney Blaster Kit"),
    ("weapons", "sniper_rifle",             f"{K}/weapon/sniper.glb", "glb", "CC0-1.0",
     "github.com/shorepine/kenney", "3d/weapon/sniper.glb", "Kenney Weapon Kit"),

    # ---- characters ------------------------------------------------------------
    ("characters", "human_body_base", f"{MH}/body.obj", "obj", "CC0-1.0",
     "github.com/makehumancommunity/makehuman",
     "makehuman/data/3dobjs/base.obj (group 'body')", "MakeHuman base mesh, CC0 since Sept 2020"),

    # ---- animated references (animation availability) --------------------------
    ("animation", "fox_animated",     f"{G}/Fox/glTF-Binary/Fox.glb", "glb", "CC-BY-4.0",
     "github.com/KhronosGroup/glTF-Sample-Assets", "Models/Fox/glTF-Binary/Fox.glb",
     "Khronos sample, CC BY 4.0 (PixelMannen model, @tomkranis rig/anim)"),
    ("animation", "cesium_man",       f"{G}/CesiumMan/glTF-Binary/CesiumMan.glb", "glb", "CC-BY-4.0",
     "github.com/KhronosGroup/glTF-Sample-Assets", "Models/CesiumMan/glTF-Binary/CesiumMan.glb",
     "Khronos sample, CC BY 4.0 (Cesium)"),

    # ---- clothing mesh (no texture shipped: reported as a gap) ------------------
    ("clothing", "shirt_jeans_male",  f"{V}/male_casualsuit01/male_casualsuit01.obj", "obj", "CC0-1.0",
     "github.com/ffunch/vrm-avatar-maker", "assets/parts/male_casualsuit01/*.obj",
     "derived by that repo's pipeline from MakeHuman clothes/male_casualsuit01"),
    ("clothing", "suit_tie_male",     f"{V}/male_elegantsuit01/male_elegantsuit01.obj", "obj", "CC0-1.0",
     "github.com/ffunch/vrm-avatar-maker", "assets/parts/male_elegantsuit01/*.obj",
     "derived from MakeHuman clothes/male_elegantsuit01"),
    ("clothing", "hair_bob_long",     f"{V}/bob01/bob01.obj", "obj", "CC0-1.0",
     "github.com/ffunch/vrm-avatar-maker", "assets/parts/bob01/*.obj",
     "derived from MakeHuman hair/bob01, decimated 0.5"),
]

SKINS = [
    ("skin_middleage_african_male", "middleage_african_male/textures/middleage_darkskinned_male_diffuse.png"),
    ("skin_middleage_caucasian_male", "middleage_caucasian_male/textures/" ),
    ("skin_young_asian_female", "young_asian_female/textures/"),
    ("skin_old_african_female", "old_african_female/textures/"),
]


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def git_commit(repo):
    try:
        return subprocess.run(["git", "-C", repo, "rev-parse", "HEAD"],
                              capture_output=True, text=True).stdout.strip() or None
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    entries = []
    missing = []
    for cat, name, src, kind, lic, repo, upath, note in SEL:
        if not os.path.isfile(src):
            missing.append((cat, name, src))
            continue
        dest_dir = os.path.join(ACQ, cat)
        dest = os.path.join(dest_dir, name + os.path.splitext(src)[1])
        entries.append({
            "category": cat, "name": name, "format": kind, "license": lic,
            "upstream_repo": repo, "upstream_path": upath, "upstream_commit": None,
            "note": note, "source_file": src, "staged": os.path.relpath(dest, ROOT),
            "bytes": os.path.getsize(src), "sha256": sha256(src),
        })
        if not args.dry_run:
            os.makedirs(dest_dir, exist_ok=True)
            shutil.copy2(src, dest)

    # skin textures, taken from the MakeHuman JS asset set
    skin_dir = os.path.join(ACQ, "characters", "skins")
    for name, rel in SKINS:
        d = os.path.join(MHJS, "skins", rel)
        if rel.endswith("/"):
            files = [f for f in os.listdir(d) if f.endswith(".png") and "thumb" not in f]
            if not files:
                missing.append(("characters", name, d))
                continue
            src = os.path.join(d, sorted(files)[0])
        else:
            src = d
        if not os.path.isfile(src):
            missing.append(("characters", name, src))
            continue
        dest = os.path.join(skin_dir, name + ".png")
        entries.append({
            "category": "characters/skins", "name": name, "format": "png", "license": "CC0-1.0",
            "upstream_repo": "github.com/makehumancommunity/makehuman (CC0 asset set)",
            "upstream_path": "data/skins/" + rel, "upstream_commit": None,
            "note": "MakeHuman CC0 skin set, released CC0 September 2020",
            "source_file": src, "staged": os.path.relpath(dest, ROOT),
            "bytes": os.path.getsize(src), "sha256": sha256(src),
        })
        if not args.dry_run:
            os.makedirs(skin_dir, exist_ok=True)
            shutil.copy2(src, dest)

    commits = {}
    for e in entries:
        repo = e["upstream_repo"]
        if repo not in commits:
            local = {"github.com/shorepine/kenney": "/tmp/kenney",
                     "github.com/makehumancommunity/makehuman": "/tmp/mh",
                     "github.com/KhronosGroup/glTF-Sample-Assets": "/tmp/gltf",
                     "github.com/ffunch/vrm-avatar-maker": "/tmp/vam"}.get(repo)
            commits[repo] = git_commit(local) if local else None
        e["upstream_commit"] = commits[repo]

    if not args.dry_run:
        os.makedirs(os.path.join(REVIEW, "catalogue"), exist_ok=True)
        with open(os.path.join(REVIEW, "catalogue", "manifest.json"), "w") as fh:
            json.dump({"entries": entries, "missing": missing}, fh, indent=2)

    print("staged %d assets, %d missing" % (len(entries), len(missing)))
    for m in missing:
        print("  MISSING %s" % (m,))


main()
