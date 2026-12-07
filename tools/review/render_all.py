"""Render every staged asset and merge the results into the catalogue.

Reads `asset_review/catalogue/manifest.json` (written by stage.py), imports each staged file in
Blender, photographs it from three angles, and writes `catalogue/assets.json` combining the
provenance manifest with the facts the importer actually reported.

No fact in the catalogue is typed by hand: licence and upstream come from the manifest, geometry
and texture counts come from the import, and every entry names the PNGs and JSON sidecars that
prove it.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_all.py            # everything
    "$BLENDER_PY" tools/review/render_all.py --only characters,clothing
"""

import argparse
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, "asset_review")
MANIFEST = os.path.join(REVIEW, "catalogue", "manifest.json")
CATALOGUE = os.path.join(REVIEW, "catalogue", "assets.json")
PREVIEWS = os.path.join(REVIEW, "previews")
RENDER = os.path.join(ROOT, "tools", "review", "render_asset.py")

# Assets that need a closer second pass on top of the three orbit views.
EXTRA_VIEWS = {
    "human_body_base": [("face", 12)],
    "shirt_jeans_male": [("detail", 12)],
    "suit_tie_male": [("detail", 12)],
    "hair_bob_long": [("detail", 12)],
    "commercial_shop": [("low", 4)],
    "industrial_factory": [("low", 4)],
    "residential_house_a": [("low", 6)],
    "detail_awning": [("low", 4)],
    "truck_delivery": [("front", 8)],
    "car_sedan": [("front", 8)],
    "car_van": [("front", 8)],
    "street_light_curved": [("low", 4)],
}


def render(staged, name, outdir, views, elev_list, res, samples, floor):
    cmd = [sys.executable, RENDER,
           "--in", os.path.join(ROOT, staged),
           "--out", outdir, "--name", name,
           "--views", ",".join(str(v) for v in views),
           "--elev", str(elev_list),
           "--res", str(res), "--samples", str(samples)]
    if floor:
        cmd.append("--floor")
    proc = subprocess.run(cmd, capture_output=True, text=True)
    line = [l for l in proc.stdout.splitlines() if l.startswith("RENDERED")]
    if not line:
        return None, (proc.stderr or proc.stdout).strip().splitlines()[-3:]
    return line[0], None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--res", type=int, default=560)
    ap.add_argument("--samples", type=int, default=20)
    args = ap.parse_args()

    wanted = {c.strip() for c in args.only.split(",") if c.strip()}
    manifest = json.load(open(MANIFEST))

    # load any previous catalogue so partial runs merge instead of clobbering
    catalogue = {}
    if os.path.isfile(CATALOGUE):
        for e in json.load(open(CATALOGUE)):
            catalogue[e["name"]] = e

    failures = []
    for entry in manifest["entries"]:
        cat = entry["category"].split("/")[0]
        if wanted and cat not in wanted:
            continue
        name = entry["name"]
        # textures are not meshes: they get swatch + resolution previews, not an orbit render
        if entry["format"] == "png":
            continue
        outdir = os.path.join(PREVIEWS, cat)
        os.makedirs(outdir, exist_ok=True)

        # the base mesh has no material; every other staged asset is photographed on a floor
        floor = entry["format"] != "obj"
        ok, err = render(entry["staged"], name, outdir, [35, 135, 250], 12,
                         args.res, args.samples, floor)
        if err:
            failures.append({"name": name, "error": err})
            print("FAILED %s: %s" % (name, err))
            continue

        sidecar = os.path.join(outdir, "%s.json" % name)
        facts = json.load(open(sidecar)) if os.path.isfile(sidecar) else {}

        # extra angle for the assets where one orbit view is not enough to judge them
        if name in EXTRA_VIEWS:
            for tag, elev in EXTRA_VIEWS[name]:
                render(entry["staged"], "%s_%s" % (name, tag), outdir, [12], elev,
                       args.res, args.samples, floor)

        rec = dict(entry)
        rec.update({
            "importer": facts.get("importer"),
            "bbox_min": facts.get("bbox_min"),
            "bbox_max": facts.get("bbox_max"),
            "facts": facts.get("facts"),
            "previews": sorted(f for f in os.listdir(outdir)
                               if f.startswith(name) and f.endswith(".png")),
            "sidecar": os.path.relpath(sidecar, ROOT),
            "render": {"engine": "CYCLES CPU", "samples": args.samples,
                       "resolution": args.res, "bpy": facts.get("bpy_version")},
        })
        catalogue[name] = rec
        print("OK %-26s tris=%-7s mats=%-3s imgs=%-3s bones=%-4s anims=%s"
              % (name,
                 (facts.get("facts") or {}).get("triangles"),
                 (facts.get("facts") or {}).get("material_count"),
                 (facts.get("facts") or {}).get("image_count"),
                 (facts.get("facts") or {}).get("bones"),
                 (facts.get("facts") or {}).get("animation_count")))

    rows = sorted(catalogue.values(), key=lambda r: (r["category"], r["name"]))
    with open(CATALOGUE, "w") as fh:
        json.dump(rows, fh, indent=2)
    with open(os.path.join(REVIEW, "catalogue", "render_failures.json"), "w") as fh:
        json.dump(failures, fh, indent=2)
    print("catalogue: %d assets, %d render failures" % (len(rows), len(failures)))


main()
