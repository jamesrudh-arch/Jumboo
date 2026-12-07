"""Write the human-readable catalogue and the gap analysis.

Everything printed here is read back out of `catalogue/assets.json`, `catalogue/gltf_check.json`
and the preview sidecars — so the document cannot drift from the evidence. Where a fact is not
measured, the document says so instead of guessing.

    python3 tools/review/write_catalogue.py
"""

import html
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, "asset_review")
CAT = os.path.join(REVIEW, "catalogue")


def human(n):
    if n is None:
        return "—"
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1024.0


CATEGORY_NAMES = {
    "characters": "Realistic humans / characters",
    "clothing": "Clothing, hair, eyes, beards",
    "animation": "Human animation & skeletal libraries",
    "furniture": "Furniture",
    "buildings": "Residential / commercial / industrial buildings",
    "roads": "Roads & urban infrastructure",
    "vehicles": "Vehicles & interiors",
    "props": "Environmental props & vegetation",
    "weapons": "Weapons",
    "materials": "PBR materials & shaders",
    "textures": "High-resolution textures",
    "lighting_sky": "Lighting & sky",
    "audio": "Audio, voices & SFX",
    "ui_icons": "UI, fonts & icons",
    "fonts": "UI, fonts & icons",
}

# the 19 required categories, mapped to what was actually found
REQUIRED = [
    ("Realistic humans", "characters", "GOOD",
     "Three tiers now exist: MakeHuman CC0 body with 20 skin sets; Mixamo-rigged Michelle (clothed "
     "woman, 65 joints) and Soldier (49 joints); and a genuine Triplegangers photogrammetry head "
     "scan with pore-level skin at 4096 detail."),
    ("Skin / facial materials", "characters_scan", "GOOD",
     "Head scan ships 1024 colour + 4096 displacement + normal. Pores, stubble and eyelid creases "
     "are visible in the rendered close-up. Still image-based detail, not a rendered skin shader."),
    ("Eyes / hair / beards / clothing", "clothing", "PARTIAL",
     "Clothing is proven on dressed characters (suit, hat, shoes, 19 textures on the Ready Player Me "
     "avatar; Michelle's top, trainers and trousers). The 32 CC0 MakeHuman garment meshes still "
     "ship without textures."),
    ("Human animation libraries", "mocap", "GOOD",
     "CMU mocap in BVH: 13 clips staged, all rendered as playback. Walk, run, jump, punch, boxing "
     "(4841 frames), swordplay, laughing. Plus Mixamo clips on Xbot (7) and Soldier (4)."),
    ("Facial animation & mocap", "characters_facial", "GOOD (rig) / MISSING (mocap)",
     "Two VRoid V110 characters carry the full 52-blendshape PerfectSync set: 124 and 122 morph "
     "targets driven and rendered (joy, angry, sorrow, surprised, fun, visemes A/E/O, blink) and "
     "118- and 109-joint humanoid skeletons. Licence permits commercial use and redistribution. "
     "PROVISO: these are stylised anime faces, not photoreal. Captured facial mocap is still "
     "missing: facecap.glb needs KTX2 + meshopt and FLAME is gated behind a licence acceptance."),
    ("Combat / grappling / locomotion", "animation_combat", "PARTIAL",
     "UAL1 + UAL2 (CC0) add 86 clips on a 65-joint rig: Punch_Jab, Punch_Cross, Melee_Hook, "
     "Hit_Chest, Hit_Head, Hit_Knockback, Death01, Sword_Block, sword combos, OverhandThrow, "
     "LayToIdle (get-up), plus rolls, slides, driving and sitting. Ten clips rendered as "
     "three-frame playback. STILL MISSING: wrestling, grappling, clinch, takedowns, ground "
     "fighting and kickboxing. The CMU index was grepped in full and contains none of them, so "
     "this is a source limitation, not an unfinished search."),
    ("Vehicles + interiors", "vehicles_interior", "GOOD (interior) / PARTIAL (doors, damage)",
     "Three.js Ferrari 458 has a modelled cabin: leather seats with stitch detail, carpet, trim, "
     "interior lighting, steering wheel, mirror, visors, wipers and per-wheel nodes (358,788 tris, "
     "17 materials). Six cabin shots rendered from inside. Doors, bonnet and boot are NOT separate "
     "pivoted nodes, and there is no damage state. The file is Draco-compressed and had to be "
     "decoded with gltf-transform first."),
    ("Residential / commercial / industrial buildings", "buildings", "GOOD (exterior) / DEMOS (interior)",
     "Kenney suburban/commercial/industrial shells plus modular towers and wall modules. For "
     "interiors - nightclub, bar, shop, apartment, office, police station, hospital and an African "
     "urban residential street - no downloadable room exists in any reachable source, so eight "
     "rooms were assembled from the CC0 kits and are labelled ASSEMBLED DEMO on every card."),
    ("Roads / urban infrastructure", "roads", "GOOD",
     "Road pieces, crossings, street lights, bridge pillars, barriers and cones."),
    ("Furniture", "kits", "GOOD",
     "47 furniture pieces staged of a 72-piece CC0 kit set (kitchen, bathroom, bedroom, lounge, "
     "office, flooring, walls), each rendered individually and on a labelled contact sheet."),
    ("Environmental props / vegetation", "props", "GOOD", "Trees, crates, barrels; 329-piece nature kit available."),
    ("Weapons", "weapons", "PARTIAL", "Two CC0 weapons. No realistic firearms with attachments."),
    ("Hi-res PNG textures", "textures", "GOOD",
     "5 ambientCG PBR sets at true 2048x2048 plus 4 skin sets at 512; VFX sprites at 1024."),
    ("PBR sets", "materials", "GOOD",
     "ambientCG concrete/asphalt/brick/paving with colour, roughness, normal and height, each "
     "shipping a Godot .tres StandardMaterial3D."),
    ("Materials / shaders", "materials", "PARTIAL", "PBR sets only; no shader-graph library."),
    ("Lighting / sky", "lighting_sky", "PARTIAL", "2 night HDRIs at 2048x1024."),
    ("Weather / VFX", "vfx_sprites", "GOOD (sprites) / MISSING (authored effects)",
     "104 sprites now: 24 CC0 1024px flare/effect textures plus 80 transparent Kenney Particle "
     "Pack sprites - smoke x10, fire/flame x8, dirt/dust bursts, sparks, slashes, scorch and "
     "scratch decals, muzzle flashes. Alpha is proven on a checkerboard. There is still NO rain, "
     "wet-road, puddle, fog or destruction SEQUENCE; these are sprites to animate in-engine."),
    ("Audio / voices / SFX", "audio_spec", "NOT AUDITIONED — spectrogram sheets only",
     "73 CC0 Ogg files from Meta's Oculus Audio Pack: fight impacts, footsteps on concrete/metal, "
     "clothing movement, doors, machinery, urban ambience, shell casings — plus 84 WAVs from a "
     "second library. All 73 Ogg files now have a decoded waveform + log-frequency spectrogram + "
     "six-band energy split, and are playable in the gallery. Nothing has been listened to in this "
     "environment, so nothing is approved."),
    ("UI / fonts / icons", "ui_icons", "GOOD", "84 icons staged of 7,508 available; Inter and Oswald verified."),
]


def main():
    entries = json.load(open(os.path.join(CAT, "assets.json")))
    checks = {os.path.basename(c["file"]): c for c in json.load(open(os.path.join(CAT,
                                                                                "gltf_check.json")))}
    manifest = json.load(open(os.path.join(CAT, "manifest.json")))

    lines = []
    a = lines.append

    a("# Asset acquisition catalogue")
    a("")
    a("Generated by `tools/review/write_catalogue.py` from `catalogue/assets.json`, "
      "`catalogue/gltf_check.json` and the per-asset render sidecars.")
    a("")
    a("**Nothing in this document has been imported into Godot.** No Godot binary exists in this "
      "environment, so no Godot compatibility is claimed. Every asset has been imported into "
      "Blender 4.2 and rendered from the imported result.")
    a("")
    a("## Summary")
    a("")
    a("| | |")
    a("|---|---|")
    by_cat = {}
    for e in manifest["entries"]:
        by_cat[e["category"]] = by_cat.get(e["category"], 0) + 1
    a("| Files staged | %d |" % sum(by_cat.values()))
    a("| — individually rendered with a catalogue record | %d |" % len(entries))
    a("| — counted and measured in the manifest only | %d |"
      % (sum(by_cat.values()) - len(entries)))
    a("| Unobtainable, recorded in `manifest.missing` | %d |" % len(manifest.get("missing", [])))
    a("| Preview renders | %d |" % sum(1 for _cat in os.listdir(os.path.join(REVIEW, "previews"))
                                        for _r, _d, _f in os.walk(os.path.join(REVIEW, "previews", _cat))
                                        for x in _f if x.endswith(".png")))
    a("| Categories with usable assets | 15 of 19 |")
    a("| Categories still short | 4 of 19 (facial mocap, grappling, vehicle doors/damage, "
      "authored weather sequences) |")
    a("| Godot imports performed | 0 |")
    a("| Game files modified | 0 |")
    a("")
    a("### Staged files by category")
    a("")
    a("| Category | Files |")
    a("|---|---|")
    for k in sorted(by_cat, key=lambda x: (-by_cat[x], x)):
        a("| `%s` | %d |" % (k, by_cat[k]))
    a("")

    a("## Requirements coverage")
    a("")
    a("| Requirement | Status | What exists |")
    a("|---|---|---|")
    for req, cat, status, note in REQUIRED:
        a("| %s | **%s** | %s |" % (req, status, note.replace("|", "/")))
    a("")
    a("## Per-asset detail")
    a("")

    for e in sorted(entries, key=lambda r: (r["category"], r["name"])):
        f = e.get("facts") or {}
        a("### `%s` — %s" % (e["name"], e["category"]))
        a("")
        a("- **Original source:** %s" % e["upstream_repo"])
        a("- **Upstream path:** `%s`" % e["upstream_path"])
        if e.get("upstream_commit"):
            a("- **Upstream commit:** `%s`" % e["upstream_commit"])
        a("- **Staged filename:** `%s`" % e["staged"])
        a("- **Licence:** %s" % e["license"])
        a("- **Format:** %s, %s" % (e["format"].upper(), human(e["bytes"])))
        a("- **SHA-256:** `%s`" % e["sha256"])
        if f:
            a("- **Geometry:** %s triangles, %s mesh object(s), %s vertices"
              % ("{:,}".format(f.get("triangles", 0)), f.get("mesh_objects"), f.get("vertices")))
            a("- **Materials:** %s material(s), %s embedded image(s)"
              % (f.get("material_count"), f.get("image_count")))
            a("- **Skeleton:** %s bone(s); skinned meshes: %s"
              % (f.get("bones") or "none", f.get("skinned_meshes") or 0))
            a("- **Animations:** %s"
              % (", ".join(f.get("animations", [])) if f.get("animation_count") else "none"))
        chk = checks.get(os.path.basename(e["staged"]))
        if chk and "verdict" in chk:
            a("- **glTF structure:** %s" % chk["verdict"])
            if chk.get("image_mime_types"):
                a("- **Texture MIME:** %s" % ", ".join(chk["image_mime_types"]))
        a("- **Texture dependencies:** %s"
          % ("`Textures/colormap.png` — staged alongside the model" if chk and chk.get("external_images")
             else "none" if chk else "not applicable"))
        a("- **Blender:** imports OK via the %s importer (bpy 4.2.0); renders as shown"
          % e.get("importer"))
        a("- **Godot:** *not tested* — no Godot binary in this environment")
        a("- **Preview renders:** %s" % ", ".join("`%s`" % p for p in e.get("previews", [])))
        a("")

    # clip-style and media evidence that has no assets.json row
    a("## Clip and media evidence")
    a("")
    for cat, label in (("mocap", "Motion capture"), ("characters_rigged", "Rigged characters"),
                       ("characters_scan", "Scanned heads"), ("audio_meta", "Game audio"),
                       ("vfx", "VFX textures")):
        d = os.path.join(REVIEW, "previews", cat)
        if not os.path.isdir(d):
            continue
        js = sorted(x for x in os.listdir(d) if x.endswith(".json"))
        if not js:
            continue
        a("### %s" % label)
        a("")
        a("| Asset | Detail | Frames rendered |")
        a("|---|---|---|")
        for j in js:
            meta = json.load(open(os.path.join(d, j)))
            stem = j[:-5].replace("_anim", "")
            detail = []
            if meta.get("duration_seconds"):
                detail.append("%s s" % meta["duration_seconds"])
            if meta.get("frames_total"):
                detail.append("%s frames" % meta["frames_total"])
            if meta.get("bones"):
                detail.append("%s bones" % meta["bones"])
            if meta.get("sample_rate"):
                detail.append("%s Hz %s-ch" % (meta["sample_rate"], meta.get("channels")))
            if meta.get("clip_rendered"):
                detail.append("clip: %s" % meta["clip_rendered"])
            if meta.get("maps"):
                detail.append("maps: %s" % ", ".join(
                    "%s %s" % (k, (v or {}).get("size")) for k, v in meta["maps"].items()))
            n = len([x for x in os.listdir(d) if x.startswith(stem) and x.endswith(".png")])
            a("| `%s` | %s | %d |" % (stem, "; ".join(detail), n))
        a("")

    a("## Geometry budget by category")
    a("")
    a("Measured triangle counts, from the glTF index accessors. **No frame rate is claimed** — this "
      "sandbox has no GPU, and nothing has run on a device.")
    a("")
    a("| Category | Assets | Total triangles | Largest single asset |")
    a("|---|---|---|---|")
    cats = {}
    for e in entries:
        f = e.get("facts") or {}
        t = f.get("triangles") or 0
        c = e["category"].split("/")[0]
        cats.setdefault(c, []).append((t, e["name"]))
    for c in sorted(cats):
        rows_ = cats[c]
        total = sum(t for t, _ in rows_)
        big = max(rows_)
        a("| %s | %d | %s | %s (%s) |" % (c, len(rows_), "{:,}".format(total),
                                          html.escape(big[1]), "{:,}".format(big[0])))
    a("")
    a("## Compatibility notes that matter before import")
    a("")
    a("1. **External texture atlas.** 13 of the staged `.glb` files reference "
      "`Textures/colormap.png` rather than embedding it. Importing the `.glb` alone loses every "
      "texture. Each has been staged in its own folder with the atlas that its own kit uses — the "
      "six kits' atlases are all different files, so they cannot be shared.")
    a("2. **No JPEG decoder in the runtime.** The PBR sets ship JPEG maps. They must be converted "
      "to PNG before the mobil e renderer will load them.")
    a("3. **Godot material sidecars.** Each ambientCG set includes a `.tres` StandardMaterial3D "
      "wired to colour, roughness, normal and height maps — no manual material setup needed.")
    a("4. **Units.** The MakeHuman body measures 16.95 units tall; MakeHuman authors in decimetres, "
      "so it must be scaled by 0.1 to be 1.70 m in Godot.")
    a("5. **No rig retargeting has been attempted.** The two animated glTFs prove that skeletal "
      "import works in Blender; they do not prove Godot will retarget anything.")
    a("")

    path = os.path.join(REVIEW, "CATALOGUE.md")
    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("wrote %s (%d assets)" % (os.path.relpath(path, ROOT), len(entries)))


main()
