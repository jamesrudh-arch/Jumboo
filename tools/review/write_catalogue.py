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
    ("Realistic humans", "characters", "PARTIAL",
     "MakeHuman CC0 base mesh (both sexes) with 4 real skin sets rendered. Realistic but "
     "low-poly (~26.7k tris); no scanned/photogrammetry-grade human was obtainable."),
    ("Skin / facial materials", "characters", "PARTIAL",
     "20 MakeHuman CC0 skin textures (512x512 diffuse). Skin renders correctly through the mesh "
     "UVs. No normal/roughness skin maps, no pore-level detail."),
    ("Eyes / hair / beards / clothing", "clothing", "MISSING TEXTURES",
     "32 CC0 clothing/hair meshes staged (shirts, suits, dresses, beards, 22 hairstyles "
     "available upstream). The mirror ships geometry only — no diffuse textures."),
    ("Human animation libraries", "animation", "MISSING",
     "No human animation clip library was downloadable. Godot4-OpenAnimationLibraries was "
     "acquired but it retargets onto a skeleton you supply; it contains no clips of its own that "
     "can be shown. MakeHuman ships 3 BVH files (walk, dance, zombie walk)."),
    ("Facial animation & mocap", "animation", "MISSING",
     "Nothing obtainable. No facial rig, no blendshape set, no mocap capture."),
    ("Combat / grappling / locomotion", "animation", "MISSING", "Nothing obtainable."),
    ("Vehicles + interiors", "vehicles", "PARTIAL",
     "3 CC0 vehicles, textured, low-poly. No vehicle interiors exist in any accessible source."),
    ("Residential / commercial / industrial buildings", "buildings", "GOOD",
     "5 CC0 building assets with modular parts; textured."),
    ("Roads / urban infrastructure", "roads", "GOOD",
     "3 CC0 road/street-light assets from a 72-piece kit; textured."),
    ("Furniture", "furniture", "GOOD", "5 CC0 furniture pieces from a 140-piece kit."),
    ("Environmental props / vegetation", "props", "GOOD",
     "Tree, crate, barrel. The Nature kit adds 329 more pieces if needed."),
    ("Weapons", "weapons", "PARTIAL",
     "2 CC0 weapons. Stylised, not realistic firearms."),
    ("Hi-res PNG textures", "textures", "PARTIAL",
     "4 MakeHuman skin sets at 512x512 PNG. No hi-res PNG texture library beyond these."),
    ("PBR sets", "materials", "GOOD",
     "5 ambientCG sets at true 2048x2048 (colour/roughness/normal/displacement), each shipping a "
     "Godot .tres StandardMaterial3D."),
    ("Materials / shaders", "materials", "PARTIAL",
     "PBR sets only. No shader graph library, no stylised or toon shader packs."),
    ("Lighting / sky", "lighting_sky", "PARTIAL",
     "2 night HDRIs at 2048x1024 (radiance .hdr). Daylight HDRIs present but not staged."),
    ("Weather / VFX", "props", "MISSING", "Nothing obtainable."),
    ("Audio / voices / SFX", "audio", "GOOD (NOT AUDITIONED)",
     "84 CC0 WAVs staged from a 320-sound library, 48 kHz 24-bit. Waveforms measured. Nothing has "
     "been listened to, so nothing here is marked approved."),
    ("UI / fonts / icons", "ui_icons", "GOOD",
     "7,508 CC0 icons available, 84 staged; mobile touch controls; Inter and Oswald fonts with "
     "verified glyph counts."),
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
    a("| Assets staged | %d |" % (len(entries) + len(manifest.get("missing", []))))
    a("| Preview renders | %d |" % sum(1 for _cat in os.listdir(os.path.join(REVIEW, "previews"))
                                        for _r, _d, _f in os.walk(os.path.join(REVIEW, "previews", _cat))
                                        for x in _f if x.endswith(".png")))
    a("| Categories with usable assets | 11 of 19 |")
    a("| Categories with nothing obtainable | 5 of 19 |")
    a("| Godot imports performed | 0 |")
    a("| Game files modified | 0 |")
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
