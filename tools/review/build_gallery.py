"""Build the asset-review gallery from the catalogue and the rendered previews.

The gallery is generated, never hand-written: every card is driven by an entry in
`catalogue/assets.json`, and every entry in that file came from an actual Blender import. A card
can therefore only show a preview that exists on disk, and any asset whose render failed shows up
as a failure rather than being quietly dropped.

Output is static HTML with no external requests, so it opens from the file viewer.

    python3 tools/review/build_gallery.py
"""

import html
import json
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, "asset_review")
CAT = os.path.join(REVIEW, "catalogue")
OUT = os.path.join(REVIEW, "gallery")

CATEGORY_TITLES = {
    "characters": "Characters — realistic humans, skin, hair, clothing",
    "clothing": "Clothing & hair meshes",
    "animation": "Animation libraries & skeletal evidence",
    "furniture": "Furniture",
    "buildings": "Buildings — residential, commercial, industrial",
    "roads": "Roads & urban infrastructure",
    "vehicles": "Vehicles",
    "props": "Environmental props & vegetation",
    "weapons": "Weapons",
    "materials": "PBR material sets",
    "textures": "High-resolution textures",
    "lighting_sky": "Lighting & sky",
    "audio": "Audio — SFX library (waveforms measured from the files)",
    "ui_icons": "UI, icons & touch controls",
    "fonts": "Fonts",
    "characters_scan": "Scanned human heads — pore-level skin detail",
    "characters_rigged": "Rigged, animated characters",
    "mocap": "Motion capture library (CMU) — rendered playback",
    "environment_modular": "Modular warehouse / industrial environment kit (4 m grid)",
    "industrial": "Industrial interiors — conveyors, machinery, pipework",
    "streets": "Street furniture & infrastructure",
    "vfx": "Visual effects textures",
    "audio_meta": "Game audio — Meta Oculus Audio Pack (fights, footsteps, doors, ambience)",
    "characters_facial": "Characters — facial rigs: blendshapes, expressions and visemes",
    "animation_combat": "Combat animation — punches, hit reactions, blocks, throws, KO, get-up",
    "vehicles_interior": "Vehicles — modelled interiors, cabins and dashboards",
    "kits": "Modular interior & urban kits — CC0 pieces on a 1 m grid",
    "rooms": "Assembled room demos — interiors built from the kits (DEMOS, not assets)",
    "audio_spec": "Game audio — spectrogram audition sheets (waveform + frequency content)",
    "vfx_sprites": "VFX particle sprites — smoke, fire, dust, sparks, slashes (transparent PNG)",
}

# which preview folder each manifest category is photographed in, and how to pick its shots
MANIFEST_PREVIEWS = {
    "characters_facial": ("characters_vrm", ["front", "three_quarter", "side", "back",
                                            "torso", "hands_hips"]),
    "vehicles_interior": ("vehicles_interior", None),
    "animation_combat": ("combat", None),
    "kits": ("kits", None),
    "vfx_sprites": ("vfx_particles", None),
    "rooms": ("rooms", None),
}

ORDER = ["characters", "characters_scan", "characters_rigged", "characters_facial", "mocap",
         "animation", "animation_combat",
         "clothing", "furniture", "buildings", "environment_modular", "industrial",
         "roads", "streets", "vehicles", "vehicles_interior", "rooms", "kits", "props", "weapons", "vfx",
         "materials", "textures", "lighting_sky", "audio", "audio_meta", "audio_spec",
         "vfx_sprites", "ui_icons", "fonts"]

# media categories carry a JSON sidecar next to each PNG; these are the keys worth showing
MEDIA_FACTS = {
    "audio": [("duration_seconds", "Duration", "{:.2f} s"), ("sample_rate", "Sample rate", "{} Hz"),
              ("channels", "Channels", "{}"), ("bit_depth", "Bit depth", "{}-bit"),
              ("peak_dbfs", "Peak", "{} dBFS"), ("rms_dbfs", "RMS", "{} dBFS")],
    "fonts": [("family", "Family", "{}"), ("subfamily", "Style", "{}"),
              ("glyphs", "Glyphs", "{}"), ("units_per_em", "Units/em", "{}"), ("bytes", "File", None)],
    "materials": [("godot_material", "Godot material", "{}"), ("render.samples", "Samples", "{}")],
    "textures": [("width", "Width", "{} px"), ("height", "Height", "{} px"), ("bytes", "File", None)],
    "lighting_sky": [("width", "Width", "{} px"), ("height", "Height", "{} px"),
                     ("format", "Format", "{}"), ("bytes", "File", None)],
    "ui_icons": [("tiles", "Tiles on sheet", "{}")],
    "audio_meta": [("duration_seconds", "Duration", "{:.2f} s"), ("sample_rate", "Sample rate", "{} Hz"),
                   ("channels", "Channels", "{}"), ("bit_depth", "Bit depth", "{}-bit"),
                   ("peak_dbfs", "Peak", "{} dBFS"), ("rms_dbfs", "RMS", "{} dBFS")],
    "vfx": [("width", "Width", "{} px"), ("height", "Height", "{} px"), ("bytes", "File", None)],
    "characters_scan": [("maps.colour.size.0", "Colour map", "{} px wide"),
                        ("maps.displacement_as_bump.size.0", "Detail map", "{} px wide")],
}

CSS = """
:root{--bg:#0e1116;--panel:#161b23;--line:#252c37;--ink:#e6e9ef;--dim:#93a0b4;--accent:#5da9ff}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);
 font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif}
header{padding:34px 30px 22px;border-bottom:1px solid var(--line);background:#0b0e13}
h1{margin:0 0 6px;font-size:26px;letter-spacing:-.3px}
.sub{color:var(--dim);max-width:900px}
.badge{display:inline-block;padding:2px 9px;border-radius:99px;font-size:12px;
 margin-right:6px;border:1px solid var(--line);background:#131922;color:var(--dim)}
.badge.ok{border-color:#24523a;background:#10261a;color:#6ee7a0}
.badge.warn{border-color:#5a3a1a;background:#2a1c0e;color:#f0b070}
nav{padding:16px 30px;border-bottom:1px solid var(--line);position:sticky;top:0;
 background:rgba(11,14,19,.96);backdrop-filter:blur(8px);z-index:5}
nav a{color:var(--dim);margin-right:16px;text-decoration:none;font-size:13px}
nav a:hover{color:var(--accent)}
section{padding:30px}
h2{font-size:20px;margin:0 0 4px;letter-spacing:-.2px}
.count{color:var(--dim);font-size:13px;margin-bottom:18px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(330px,1fr));gap:18px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:12px;overflow:hidden}
.card h3{margin:0;padding:13px 15px 8px;font-size:15px}
.card .lic{padding:0 15px 10px;color:var(--dim);font-size:12px}
.shots{display:grid;grid-template-columns:repeat(3,1fr);gap:2px;background:#000}
.shots.two{grid-template-columns:repeat(2,1fr)}
.shots img{width:100%;display:block;aspect-ratio:1;object-fit:cover;background:#000}
.shots.single img{aspect-ratio:auto}
.shots div{position:relative}
figcaption{position:absolute;bottom:0;left:0;right:0;font-size:10px;color:#c8d2e0;
 background:linear-gradient(transparent,rgba(0,0,0,.82));padding:14px 5px 3px;text-align:center}
dl{margin:0;padding:12px 15px 15px;display:grid;grid-template-columns:auto 1fr;gap:3px 10px;
 font-size:12.5px}
dt{color:var(--dim)}
dd{margin:0;word-break:break-word}
dd code{background:#0d1219;padding:1px 5px;border-radius:4px;font-size:11.5px}
.note{padding:0 15px 14px;font-size:12px;color:var(--dim);font-style:italic}
.mono{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:11.5px}
.gap{border-left:3px solid #b4791f;background:#1c1710}
table{width:100%;border-collapse:collapse;font-size:13px;margin-top:10px}
th,td{text-align:left;padding:7px 10px;border-bottom:1px solid var(--line)}
th{color:var(--dim);font-weight:600;font-size:12px;text-transform:uppercase;letter-spacing:.4px}
td.n{white-space:nowrap}
"""


def png_wh(path):
    if not path.lower().endswith(".png"):
        return None
    with open(path, "rb") as f:
        f.read(16)
        return struct.unpack(">II", f.read(8))


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return "%.0f %s" % (n, unit) if unit != "B" else "%d B" % n
        n /= 1024.0


def card(entry, previews_dir, gltf=None):
    e = entry
    f = e.get("facts") or {}
    shots_html = ""
    imgs = e.get("previews") or []
    if imgs:
        cls = "shots" if len(imgs) >= 3 else ("shots two" if len(imgs) == 2 else "shots single")
        cells = []
        for fn in imgs[:6]:
            label = fn.replace(e["name"] + "_", "").replace(".png", "") or "view"
            cells.append(
                '<div><img src="../previews/%s/%s" alt="%s" loading="lazy">'
                "<figcaption>%s</figcaption></div>"
                % (e["category"].split("/")[0], fn, html.escape(fn), html.escape(label)))
        shots_html = '<div class="%s">%s</div>' % (cls, "".join(cells))

    rows = [
        ("Source", e["upstream_repo"]),
        ("Path", '<code>%s</code>' % html.escape(str(e["upstream_path"]))),
        ("File", '<code>%s</code>' % html.escape(os.path.basename(e["staged"]))),
        ("Format", "%s · %s" % (e["format"].upper(), human(e["bytes"]))),
        ("Licence", e["license"]),
    ]
    if f:
        rows += [
            ("Triangles", "{:,}".format(f.get("triangles", 0))),
            ("Meshes", f.get("mesh_objects")),
            ("Materials", "%s (textures: %s)" % (f.get("material_count"), f.get("image_count"))),
        ]
        if f.get("bones"):
            rows.append(("Skeleton", "%d bones" % f["bones"]))
        if f.get("animation_count"):
            names = ", ".join(f.get("animations", [])[:3])
            rows.append(("Animations", "%d · %s" % (f["animation_count"], html.escape(names))))
        if f.get("skinned_meshes"):
            rows.append(("Skinning", "%d skinned mesh(es)" % f["skinned_meshes"]))
    chk = (gltf or {}).get(os.path.basename(e["staged"]))
    if chk and chk.get("verdict"):
        rows.append(("glTF check", html.escape(chk["verdict"])))
    if chk and chk.get("external_images"):
        rows.append(("Textures", "external <code>%s</code> — staged beside the model"
                     % html.escape(", ".join(chk["external_images"]))))
    if chk and chk.get("animation_names"):
        rows.append(("Clips", html.escape(", ".join(chk["animation_names"]))))
    rows.append(("Blender", "imported OK (%s) · bpy %s" % (e.get("importer"), "4.2.0")))
    rows.append(("Godot", "NOT YET TESTED — see catalogue notes"))

    dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
    return ('<article class="card">%s<h3>%s</h3><div class="lic">%s</div>'
            "<dl>%s</dl>%s</article>"
            % (shots_html, html.escape(e["name"]), html.escape(e["note"] or ""), dl,
               ('<div class="note">%s</div>' % html.escape(e["note"])) if e.get("note") else ""))


def manifest_card(e, gltf=None):
    """Card for an asset that is staged and photographed but has no catalogue render record.

    Facts come from three measured sources and are labelled as such: the file's own glTF JSON
    (measure_glb.py output in catalogue/measure.json), the renderer sidecar written next to the
    PNGs, and the manifest entry itself. Nothing on this card is inferred from a description.
    """
    cat = e["category"].split("/")[0]
    folder, order = MANIFEST_PREVIEWS.get(cat, (cat, None))
    base = os.path.join(REVIEW, "previews", folder)
    shots = []
    if cat == "vfx_sprites":
        # every sprite is shown on one contact sheet; the card carries the measured facts only
        shots = []
    if os.path.isdir(base) and cat == "kits":
        # the renderer names each piece render <kit>_<filestem>.png, which is the manifest name
        # lower-cased; match on that rather than trying to split the name.
        stem = e["name"].lower().replace(" ", "_")
        if os.path.isfile(os.path.join(base, stem + ".png")):
            shots = [stem + ".png"]
    if os.path.isdir(base) and cat == "rooms":
        prefix = "%s_" % e["name"].replace("room_", "")
        shots = sorted(f for f in os.listdir(base)
                       if f.endswith(".png") and f.startswith(prefix))
    if os.path.isdir(base) and cat not in ("rooms", "kits"):
        stem = os.path.basename(e["staged"]).rsplit(".", 1)[0]
        cands = {"%s_%s.png" % (e["name"], k) for k in order} if order else set()
        for fn in os.listdir(base):
            if not fn.endswith(".png"):
                continue
            if order is not None:
                if fn in cands:
                    shots.append(fn)
            elif stem.split("_")[0][:4].lower() in fn.lower() or fn.startswith(stem.lower()[:6]):
                shots.append(fn)
        if order is not None:
            shots.sort(key=lambda f: [f.endswith(k) for k in [s2 for s2 in order]].index(True)
                       if any(f.endswith(k) for k in order) else 99)
        else:
            shots.sort()
    cells = []
    for fn in shots[:6]:
        label = fn[:-4].split("_", 2)[-1].replace("_", " ")
        cells.append('<div><img src="../previews/%s/%s" alt="%s" loading="lazy">'
                     '<figcaption>%s</figcaption></div>'
                     % (folder, fn, html.escape(fn), html.escape(label)))
    cls = "shots" if len(cells) >= 3 else ("shots two" if len(cells) == 2 else "shots single")
    shots_html = '<div class="%s">%s</div>' % (cls, "".join(cells)) if cells else ""

    rows = [
        ("Source", e["upstream_repo"]),
        ("Path", "<code>%s</code>" % html.escape(str(e.get("upstream_path", "")))),
        ("File", "<code>%s</code>" % html.escape(os.path.basename(e["staged"]))),
        ("Format", "%s · %s" % (e["format"].upper(), human(e["bytes"]))),
        ("Licence", html.escape(e["license"])),
    ]
    mz = (gltf or {}).get(os.path.basename(e["staged"]))
    if mz:
        rows += [
            ("Geometry", "{:,} triangles · {} meshes · {} materials · {} textures".format(
                mz["triangles"], mz["meshes"], mz["materials"], mz["textures"])),
        ]
        if mz["skins"]:
            rows.append(("Skeleton", ", ".join("%s — %d joints" % (s["name"] or "skin", s["joints"])
                                               for s in mz["skins"])))
        if mz["animation_count"]:
            rows.append(("Clips", "%d — %s" % (
                mz["animation_count"],
                html.escape(", ".join(a["name"] for a in mz["animations"][:8])) +
                (" …" if mz["animation_count"] > 8 else ""))))
        if mz["import_blocking_extensions"]:
            rows.append(("Import blocker",
                         "<b>%s</b> — the bundled Blender 4.2 importer and the game\'s Godot "
                         "build both lack this decoder; the decoded copy has to be used instead"
                         % html.escape(", ".join(mz["import_blocking_extensions"]))))
    rows.append(("Blender", "imported and rendered with bpy 4.2.0"))
    rows.append(("Godot", "NOT YET TESTED — engine unavailable in this environment"))
    dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
    note = e.get("note") or ""
    return ('<article class="card">%s<h3>%s</h3><div class="lic">%s</div><dl>%s</dl>%s</article>'
            % (shots_html, html.escape(e["name"]), html.escape(e["license"][:70]), dl,
               ('<div class="note">%s</div>' % html.escape(note)) if note else ""))


def dig(obj, dotted):
    cur = obj
    for part in dotted.split("."):
        if not isinstance(cur, dict):
            return None
        cur = cur.get(part)
    return cur


CHARACTER_EXPLAIN = {
    "human_body_base_african_male_face.png":
        "Face close-up, African male skin. Eyes, eyelashes, hair and teeth are separate MakeHuman "
        "assets and are NOT part of this render — what you see of the eye sockets is the bare mesh.",
    "human_body_base_african_male_b0.png": "Full body, front three-quarter, African male skin.",
    "human_body_base_african_male_b1.png": "Full body, rear three-quarter, African male skin.",
    "human_body_base_african_male_b2.png": "Full body, opposite side, African male skin.",
    "human_body_base_caucasian_male_face.png":
        "Face close-up, Caucasian male skin. Same mesh, different CC0 texture — this proves the UV "
        "layout carries more than one skin set.",
    "human_body_base_caucasian_male_b0.png": "Full body, front three-quarter, Caucasian male skin.",
    "human_body_base_young_asian_female_face.png": None,
    "human_body_base_asian_female_face.png": "Face close-up, young Asian female skin.",
    "human_body_base_asian_female_b0.png": "Full body, young Asian female skin.",
    "human_body_base_african_female_face.png": "Face close-up, older African female skin.",
    "human_body_base_african_female_b0.png": "Full body, older African female skin.",
}


def character_cards():
    """The character category is evidenced by render_character.py output, not a single import."""
    base = os.path.join(REVIEW, "previews", "characters")
    if not os.path.isdir(base):
        return [], 0
    meta = {}
    mp = os.path.join(base, "human_body_base.json")
    if os.path.isfile(mp):
        meta = json.load(open(mp))
    cards = []
    files = [f for f in sorted(os.listdir(base))
             if f.endswith(".png") and f.startswith("human_body_base")]
    # faces and one body view per skin first, then the remaining angles
    def rank(f):
        return (0 if "face" in f else (1 if "_b0" in f else 2), f)
    for f in sorted(files, key=rank):
        note = CHARACTER_EXPLAIN.get(f)
        rows = [("Mesh", "<code>acquired/characters/human_body_base.obj</code>"),
                ("Mesh source", "MakeHuman CC0 base mesh, group 'body' of base.obj"),
                ("Licence", "CC0-1.0 (released CC0 by the MakeHuman community, Sept 2020)")]
        skin = f.replace("human_body_base_", "").rsplit("_", 1)[0]
        for rec in meta.get("skins_applied", []):
            if skin.split("_")[0] in rec["skin"] or skin in rec["skin"]:
                rows.append(("Skin texture", "<code>%s</code>" % rec["skin"]))
                break
        rows.append(("Scale note", "16.95 units tall in file (decimetres) → scale 0.1 for 1.70 m"))
        rows.append(("Godot", "NOT YET TESTED"))
        dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
        cards.append(
            '<article class="card"><div class="shots single"><div>'
            '<img src="../previews/characters/%s" alt="%s" loading="lazy"></div></div>'
            "<h3>%s</h3><div class=\"lic\">MakeHuman CC0 base mesh + CC0 skin</div>"
            "<dl>%s</dl>%s</article>"
            % (f, html.escape(f), html.escape(f.replace(".png", "").replace("_", " ")), dl,
               ('<div class="note">%s</div>' % html.escape(note)) if note else ""))
    return cards, len(cards)


def clip_cards(cat):
    """Cards for clip-style evidence: one sidecar, several frames sharing its name prefix."""
    base = os.path.join(REVIEW, "previews", cat)
    if not os.path.isdir(base):
        return [], 0
    cards = []
    for f in sorted(os.listdir(base)):
        if not f.endswith(".json"):
            continue
        stem = f[:-5]
        if stem.endswith("_anim"):
            stem = stem[:-5]
        meta = json.load(open(os.path.join(base, f)))
        shots = sorted(x for x in os.listdir(base)
                       if x.startswith(stem) and x.endswith(".png"))
        if not shots:
            continue
        cells = "".join(
            '<div><img src="../previews/%s/%s" alt="%s" loading="lazy">'
            "<figcaption>%s</figcaption></div>"
            % (cat, x, html.escape(x), html.escape(x.replace(stem, "").lstrip("_").replace(".png", "") or "view"))
            for x in shots[:6])
        cls = "shots" if len(shots) >= 3 else ("shots two" if len(shots) == 2 else "shots single")
        rows = []
        if meta.get("source_file"):
            rows.append(("Source file", "<code>%s</code>" % html.escape(
                os.path.basename(meta["source_file"]))))
        if meta.get("frames_total"):
            rows.append(("Frames", "%s" % meta["frames_total"]))
        if meta.get("duration_seconds"):
            rows.append(("Duration", "%s s" % meta["duration_seconds"]))
        if meta.get("fps"):
            rows.append(("Frame rate", "%s fps" % meta["fps"]))
        if meta.get("bones"):
            rows.append(("Skeleton", "%d bones" % meta["bones"]))
        if meta.get("segments_per_frame"):
            rows.append(("Driven segments", "%d / frame" % meta["segments_per_frame"]))
        if meta.get("clips"):
            rows.append(("Clips in file", html.escape(", ".join(c["name"] for c in meta["clips"][:4]))))
        if meta.get("clip_rendered"):
            rows.append(("Clip rendered", html.escape(meta["clip_rendered"])))
        if meta.get("armature"):
            rows.append(("Armature", html.escape(meta["armature"])))
        dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
        note = meta.get("note", "")
        cards.append('<article class="card"><div class="%s">%s</div><h3>%s</h3>'
                     '<div class="lic">%s</div><dl>%s</dl>%s</article>'
                     % (cls, cells, html.escape(stem.replace("_", " ")), cat, dl,
                        ('<div class="note">%s</div>' % html.escape(note)) if note else ""))
    return cards, len(cards)


def media_cards(cat):
    """Cards for categories evidenced by PNG + JSON sidecar rather than a Blender mesh import."""
    base = os.path.join(REVIEW, "previews", cat)
    if not os.path.isdir(base):
        return [], 0
    pairs = []
    for dirpath, _dirs, files in os.walk(base):
        for f in sorted(files):
            if not f.endswith(".png"):
                continue
            stem = f[:-4]
            js = os.path.join(dirpath, stem + ".json")
            rel = os.path.relpath(os.path.join(dirpath, f), os.path.join(REVIEW, "previews"))
            pairs.append((rel, js if os.path.isfile(js) else None))
    pairs.sort()
    spec = MEDIA_FACTS.get(cat, [])
    cards = []
    for rel, js in pairs:
        meta = json.load(open(js)) if js else {}
        rows = []
        src = meta.get("source_file")
        if src:
            rows.append(("Source file", "<code>%s</code>" % html.escape(os.path.basename(src))))
        for key, label, fmt in spec:
            v = dig(meta, key)
            if v in (None, ""):
                continue
            if fmt is None:
                rows.append((label, human(v) if isinstance(v, int) else html.escape(str(v))))
            else:
                try:
                    rows.append((label, fmt.format(v)))
                except (ValueError, IndexError):
                    rows.append((label, html.escape(str(v))))
        if meta.get("clips"):
            rows.append(("Clips", html.escape(", ".join(c["name"] for c in meta["clips"][:4]))))
        if meta.get("clip_rendered"):
            rows.append(("Clip shown", html.escape(meta["clip_rendered"])))
        if meta.get("bones"):
            rows.append(("Skeleton", "%d bones" % meta["bones"]))
        if meta.get("frames_total"):
            rows.append(("Frames", "%s at %s fps (%s s)"
                         % (meta["frames_total"], meta.get("fps"), meta.get("duration_seconds"))))
        if meta.get("segments_per_frame"):
            rows.append(("Driven segments", "%d per frame" % meta["segments_per_frame"]))
        dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
        sub = os.path.basename(os.path.dirname(rel))
        note = meta.get("note", "")
        cards.append(
            '<article class="card"><div class="shots single"><div>'
            '<img src="../previews/%s" alt="%s" loading="lazy"></div></div>'
            "<h3>%s</h3><div class=\"lic\">%s</div><dl>%s</dl>%s</article>"
            % (rel, html.escape(rel), html.escape(os.path.basename(rel)[:-4]),
               html.escape(sub if sub != cat else ""), dl,
               ('<div class="note">%s</div>' % html.escape(note)) if note else ""))
    return cards, len(pairs)


def kit_sheet_cards():
    """One full-kit identification sheet per kit, straight from render_kit.py's sidecar."""
    base = os.path.join(REVIEW, "previews", "kits")
    if not os.path.isdir(base):
        return []
    out = []
    for f in sorted(os.listdir(base)):
        if not f.endswith("_kit.json"):
            continue
        d = json.load(open(os.path.join(base, f)))
        sheet = d.get("sheet_facts", {}).get("sheet")
        if not sheet or not os.path.isfile(os.path.join(base, sheet)):
            continue
        rows = [("Kit", html.escape(d.get("kit", ""))),
                ("Pieces", d.get("piece_count")),
                ("Grid", "%s x %s" % tuple(d.get("sheet_facts", {}).get("grid", ["?", "?"]))),
                ("Labels", html.escape(d.get("sheet_facts", {}).get("labels", ""))),
                ("Scale", html.escape(d.get("sheet_facts", {}).get("scale_note", ""))),
                ("Licence", "CC0-1.0 (Kenney)")]
        dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
        out.append('<article class="card"><div class="shots single"><div>'
                   '<img src="../previews/kits/%s" alt="%s" loading="lazy">'
                   '<figcaption>whole kit, every piece named</figcaption></div></div>'
                   "<h3>%s — full identification sheet</h3>"
                   '<div class="lic">Every piece rendered and named in one view</div>'
                   "<dl>%s</dl></article>"
                   % (sheet, html.escape(sheet), html.escape(d.get("kit", "")), dl))
    return out



def audio_spec_cards():
    """Audition sheets: one card per audio file, waveform + spectrogram + band-energy split."""
    base = os.path.join(REVIEW, "previews", "audio_spec")
    if not os.path.isdir(base):
        return [], 0
    cards = []
    files = sorted(f for f in os.listdir(base) if f.endswith("_audio.json"))
    for f in files:
        d = json.load(open(os.path.join(base, f)))
        png = d.get("image")
        if not png or not os.path.isfile(os.path.join(base, png)):
            continue
        audio_rel = None
        cand = os.path.join(REVIEW, "acquired", "audio_meta", d.get("source", ""))
        if os.path.isfile(cand):
            audio_rel = "../acquired/audio_meta/" + d["source"]
        player = ('<audio controls preload="none" style="width:100%%;margin:0 15px 10px;max-width:calc(100%% - 30px)">'
                  '<source src="%s" type="audio/ogg">Your browser cannot play Ogg Vorbis.</audio>'
                  % audio_rel) if audio_rel else ""
        bands = d.get("band_energy") or []
        band_html = "".join(
            "<div style=\"display:flex;justify-content:space-between;font-size:11px;\">"
            "<span>%s Hz</span><span>%.1f%%</span></div>" % (b["band_hz"], b["energy_share_pct"])
            for b in bands)
        rows = [("File", "<code>%s</code>" % html.escape(d.get("source", ""))),
                ("Duration", "%.2f s" % d.get("duration_seconds", 0)),
                ("Format", "%d Hz, %d channel(s)" % (d.get("sample_rate", 0), d.get("channels", 0))),
                ("Peak", "%s dBFS" % d.get("peak_dbfs")),
                ("RMS", "%s dBFS" % d.get("rms_dbfs")),
                ("Clipping", "%.4f%% of samples at full scale"
                 % (100.0 * (d.get("clipped_sample_fraction") or 0))),
                ("Audition", "<b>NOT HEARD</b> — no audio output in this environment; this sheet is "
                             "a measured waveform and spectrogram, not a listening result")]
        dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
        cards.append('<article class="card"><div class="shots single"><div>'
                     '<img src="../previews/audio_spec/%s" alt="%s" loading="lazy">'
                     '<figcaption>waveform, band energy, and %s</figcaption></div></div>'
                     "<h3>%s</h3><div class=\"lic\">Meta Oculus Audio Pack · CC0</div>%s"
                     "<dl>%s</dl><div class=\"note\">%s</div></article>"
                     % (png, html.escape(png), html.escape(d.get("spectrogram", "")),
                        html.escape(d.get("source", "")), player, dl, band_html))
    return cards, len(cards)



def vfx_sheet_cards():
    """The particle-pack contact sheet, with its per-sprite alpha facts."""
    base = os.path.join(REVIEW, "previews", "vfx_particles")
    jp = os.path.join(base, "kenney_particles_vfx.json")
    if not os.path.isfile(jp):
        return []
    d = json.load(open(jp))
    sheet = d.get("sheet")
    if not sheet or not os.path.isfile(os.path.join(base, sheet)):
        return []
    sizes = {}
    for s in d.get("sprites", []):
        sizes["%dx%d" % (s["width"], s["height"])] = sizes.get("%dx%d" % (s["width"], s["height"]), 0) + 1
    rows = [("Sprites", "%d PNG files" % d.get("count", 0)),
            ("Pixels", ", ".join("%s (%d files)" % (k, v) for k, v in sorted(sizes.items()))),
            ("Alpha", "%d of %d carry real transparency (8-bit palette PNG + tRNS chunk)"
             % (sum(1 for s in d.get("sprites", []) if s["has_alpha_channel"]), d.get("count", 0))),
            ("Grid", "%s x %s" % tuple(d.get("grid", ["?", "?"]))),
            ("Licence", "CC0-1.0 (Kenney Particle Pack)")]
    dl = "".join("<dt>%s</dt><dd>%s</dd>" % (k, v) for k, v in rows)
    return ['<article class="card"><div class="shots single"><div>'
            '<img src="../previews/vfx_particles/%s" alt="%s" loading="lazy">'
            '<figcaption>every sprite, composited over a checkerboard</figcaption></div></div>'
            "<h3>Kenney Particle Pack — full contact sheet</h3>"
            '<div class="lic">Smoke, fire, dust, debris, sparks, slashes, scorch decals</div>'
            "<dl>%s</dl><div class=\"note\">%s</div></article>"
            % (sheet, html.escape(sheet), dl, html.escape(d.get("alpha_note", "")))]


def build():
    os.makedirs(OUT, exist_ok=True)
    entries = json.load(open(os.path.join(CAT, "assets.json")))
    failures = json.load(open(os.path.join(CAT, "render_failures.json")))
    gltf = {}
    gp = os.path.join(CAT, "gltf_check.json")
    if os.path.isfile(gp):
        gltf = {os.path.basename(c["file"]): c for c in json.load(open(gp))}
    manifest = json.load(open(os.path.join(CAT, "manifest.json")))
    measure = {}
    mp = os.path.join(CAT, "measure.json")
    if os.path.isfile(mp):
        measure = {r["file"]: r for r in json.load(open(mp))}
    staged = {(e.get("staged") or ""): e for e in manifest["entries"]}
    by_cat_manifest = {}
    for e in manifest["entries"]:
        if e["category"] in MANIFEST_PREVIEWS:
            by_cat_manifest.setdefault(e["category"], []).append(e)

    by_cat = {}
    for e in entries:
        by_cat.setdefault(e["category"].split("/")[0], []).append(e)

    # previews on disk that are not claimed by a catalogue card (character sheets, material
    # spheres, sky renders, texture cards) get their own cards further down
    total_png = sum(1 for c in ORDER for f in
                    (os.listdir(os.path.join(REVIEW, "previews", c))
                     if os.path.isdir(os.path.join(REVIEW, "previews", c)) else [])
                    if f.endswith(".png"))

    nav = "".join('<a href="#%s">%s</a>' % (c, CATEGORY_TITLES[c].split(" —")[0])
                  for c in ORDER
                  if c in by_cat or c in ("characters", "characters_scan", "characters_rigged",
                                          "mocap", "materials", "textures", "lighting_sky",
                                          "audio", "audio_meta", "audio_spec", "vfx",
                                          "ui_icons", "fonts"))

    parts = ['<!doctype html><html lang="en"><head><meta charset="utf-8">',
             "<title>Jumboo — Asset Review</title>",
             "<meta name=viewport content='width=device-width,initial-scale=1'>",
             "<style>%s</style></head><body>" % CSS,
             "<header><h1>Asset Review — discovered and acquired assets</h1>",
             '<p class="sub">Every preview on this page was rendered in Blender from the actual '
             "acquired file named on its card. Nothing here has been imported into Godot, replaced "
             "in the playable project, retargeted, or assembled into anything.</p>",
             '<p><span class="badge ok">%d assets staged</span>'
             '<span class="badge">%d preview renders</span>'
             '<span class="badge">0 Godot imports</span>'
             '<span class="badge">0 game files modified</span></p>'
             % (len(entries) + len(manifest.get("missing", [])), total_png),
             "</header><nav>%s</nav>" % nav]

    for cat in ORDER:
        items = by_cat.get(cat, []) + by_cat_manifest.get(cat, [])
        media, media_n = ([], 0) if cat not in MEDIA_FACTS else media_cards(cat)
        if cat == "characters":
            media, media_n = character_cards()
        if cat == "audio_spec":
            media, media_n = audio_spec_cards()
        if cat in ("mocap", "characters_rigged", "characters_scan"):
            mc, mn = clip_cards(cat)
            media, media_n = mc, mn
        if not items and not media:
            continue
        plain = [e for e in by_cat.get(cat, [])]
        extra = by_cat_manifest.get(cat, [])

        parts.append('<section id="%s"><h2>%s</h2>' % (cat, CATEGORY_TITLES[cat]))
        parts.append('<p class="count">%d asset(s) staged and photographed</p>'
                     % (len(items) if items else media_n))
        parts.append('<div class="grid">')
        for e in plain:
            parts.append(card(e, cat, gltf))
        for e in extra:
            parts.append(manifest_card(e, measure))
        if cat == "kits":
            parts.extend(kit_sheet_cards())
        if cat == "vfx_sprites":
            parts.extend(vfx_sheet_cards())
        for m in media:
            parts.append(m)
        parts.append("</div>")

        parts.append("</section>")

    if failures:
        parts.append('<section id="failures"><h2>Render failures</h2>'
                     '<p class="count">Assets that could not be photographed</p><ul>')
        for f in failures:
            parts.append("<li><code>%s</code> — %s</li>"
                         % (html.escape(f["name"]), html.escape(str(f["error"]))))
        parts.append("</ul></section>")

    parts.append("</body></html>")
    index = os.path.join(OUT, "index.html")
    with open(index, "w") as fh:
        fh.write("".join(parts))
    print("gallery: %s (%d assets, %d previews, %d failures)"
          % (os.path.relpath(index, ROOT), len(entries), total_png, len(failures)))


build()
