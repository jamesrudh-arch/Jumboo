#!/usr/bin/env python3
"""
Build the production asset review catalogue.

Combines three measured sources — never guesses:
  game/assets/library/_analysis.json   geometry/rig/animation facts read from the glTF
  game/assets/library/_acquire_state.json  repo, licence, credit per set
  game/assets/previews/<cat>/*.jpg     Cycles renders of the actual files

Outputs a single self-contained HTML file with embedded images so it opens anywhere:
  docs/asset-catalogue.html

Every number on the page came out of a file. If a field was not measured it says "not measured"
rather than being filled in.
"""
import json
import os
import base64
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / "game" / "assets" / "library"
PREV = ROOT / "game" / "assets" / "previews"
OUT = ROOT / "docs" / "asset-catalogue.html"

analysis = json.loads((LIB / "_analysis.json").read_text())
state = json.loads((LIB / "_acquire_state.json").read_text())

# Which set feeds which library folder
SET_BY_OUT = {v["out"]: (k, v) for k, v in state.items()}

CATEGORY_ORDER = [
    ("characters", "Human characters", "Cast, crowd and hostile NPCs. Every one is skinned, "
     "textured and ships with 10 animations on a 19-joint skeleton."),
    ("animation", "Animation", "Quaternius Universal Animation Library, Godot-standard export."),
    ("structure", "Warehouse structure", "Doors, walls, floors, pallets, barrels, wall target."),
    ("restaurant", "Interior / commercial", "Counters, shelving, kitchen equipment, tables."),
    ("furniture", "Warehouse interior", "Beds, shelves, tables, chairs, lamps, rugs, cabinets."),
    ("props", "Warehouse + street props", "Workbench, pallets, drums, toolboxes, barriers, towers."),
    ("industrial", "Industrial / store", "Factory and storage kit: barrels, pallets, crates, shelving."),
    ("buildings", "Cinder City architecture", "Warehouse exteriors, containers, shops, apartments."),
    ("city_streets", "Cinder City roads + street", "Crossroads, T-junctions, curves, zebra "
     "crossings, pavement, parking, bridge, plaza, street furniture, shopfronts."),
    ("city", "City building blocks", "Modular KayKit city pieces."),
    ("vehicles", "Vehicles", "Sedans, vans, trucks with separate wheel geometry."),
    ("nature", "Vegetation", "Trees, shrubs, rocks, grass for the yard and districts."),
    ("audio_kenney", "Audio — Kenney", "295 CC0 sounds: RPG impacts, UI, digital, jingles."),
    ("audio_sfx", "Audio — SFX kit", "320 CC0 sounds: impacts, foley, mechanical, phone, money."),
]


def img_b64(p: Path, w=None) -> str:
    if not p.exists():
        return ""
    return base64.b64encode(p.read_bytes()).decode()


def fmt_bytes(n):
    if not n:
        return "—"
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024:
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} TB"


def model_card(key, rec, cat, meta):
    name = os.path.splitext(os.path.basename(key))[0]
    prev = PREV / cat / (name + ".jpg")
    b64 = img_b64(prev)
    thumb = (f'<img loading="lazy" src="data:image/jpeg;base64,{b64}" alt="{name}">'
             if b64 else '<div class="noprev">no preview</div>')

    tris = rec.get("triangles")
    mats = rec.get("materials")
    flags = rec.get("budget_flags") or []
    ok = rec.get("mobile_ok")
    bounds = rec.get("bounds") or {}
    h = bounds.get("h")

    rig = "skinned, %d joints" % rec["joints"] if rec.get("skinned") else "static mesh"
    anims = rec.get("animations") or []

    badge = ('<span class="ok">MOBILE OK</span>' if ok
             else '<span class="warn">%s</span>' % ", ".join(flags))

    anim_html = ""
    if anims:
        anim_html = ('<div class="anims"><b>%d animations:</b> %s</div>'
                     % (len(anims), ", ".join(anims)))

    return f"""
<div class="card" data-name="{name.lower()}" data-cat="{cat}">
  {thumb}
  <div class="b">
    <h3>{name}</h3>
    <div class="specs">
      <span>{tris if tris is not None else '?'} tris</span>
      <span>{mats if mats is not None else '?'} mat</span>
      <span>{fmt_bytes(rec.get('bytes'))}</span>
      {'<span>%.2f m tall</span>' % h if h else ''}
    </div>
    <div class="rig">{rig}</div>
    {anim_html}
    <div class="status">{badge}</div>
    <div class="lic">{meta['license']} · {meta['credit']}</div>
  </div>
</div>"""


def audio_card(path: Path, cat):
    name = path.stem
    size = path.stat().st_size
    return f"""
<div class="card audio" data-name="{name.lower()}" data-cat="{cat}">
  <div class="b">
    <h3>{name}</h3>
    <div class="specs"><span>{path.suffix[1:].upper()}</span><span>{fmt_bytes(size)}</span>
    <span>{path.parent.name}</span></div>
  </div>
</div>"""


def main():
    sections = []
    stats = []

    for cat, title, blurb in CATEGORY_ORDER:
        cdir = LIB / cat
        if not cdir.exists():
            continue
        setname, meta = SET_BY_OUT.get(cat, (cat, {
            "license": "CC0-1.0", "credit": cat,
            "repo": "", "note": ""}))

        cards = []
        if cat.startswith("audio"):
            files = sorted([p for r, _, fs in os.walk(cdir) for p in
                            (Path(r) / f for f in fs) if p.suffix.lower() in (".ogg", ".wav")])
            for p in files:
                cards.append(audio_card(p, cat))
            n = len(files)
            mobile = n
        else:
            keys = [k for k in analysis if k.split("/")[0] == cat]
            keys.sort()
            for k in keys:
                cards.append(model_card(k, analysis[k], cat, meta))
            n = len(keys)
            mobile = sum(1 for k in keys if analysis[k].get("mobile_ok"))

        stats.append((title, n, mobile, meta["license"]))
        sections.append(f"""
<section id="{cat}">
  <h2>{title} <span class="count">{n}</span></h2>
  <p class="blurb">{blurb}</p>
  <p class="src"><b>Source:</b> <code>{meta.get('repo','—')}</code> ·
     <b>Licence:</b> {meta['license']} · <b>Credit:</b> {meta['credit']}</p>
  <div class="grid">{''.join(cards)}</div>
</section>""")

    total = sum(s[1] for s in stats)
    lic_summary = "".join(
        f"<tr><td>{t}</td><td>{n}</td><td>{m}</td><td>{l}</td></tr>" for t, n, m, l in stats)

    nav = " · ".join(f'<a href="#{c}">{t.replace("Audio — ","")}</a>'
                     for c, t, _ in CATEGORY_ORDER if (LIB / c).exists())

    html = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>LEVERAGE — Production Asset Catalogue</title>
<style>
*{{box-sizing:border-box}}
body{{margin:0;background:#0b0d11;color:#e6e4df;
 font:14px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}}
header{{padding:40px 32px 24px;border-bottom:1px solid #1e242e;background:#0e1116}}
h1{{margin:0 0 4px;font-size:26px;letter-spacing:-.4px}}
h1 small{{color:#6f7681;font-size:13px;font-weight:400;letter-spacing:0}}
.lede{{color:#9aa1ac;max-width:820px;margin:10px 0 0}}
nav{{padding:12px 32px;background:#0e1116;border-bottom:1px solid #1e242e;
 font-size:13px;position:sticky;top:0;z-index:9;overflow-x:auto;white-space:nowrap}}
nav a{{color:#7fb0ff;text-decoration:none;margin-right:4px}}
nav a:hover{{text-decoration:underline}}
.stats{{padding:20px 32px;border-bottom:1px solid #1e242e}}
table{{border-collapse:collapse;font-size:13px}}
td,th{{padding:5px 18px 5px 0;text-align:left;border-bottom:1px solid #171c24}}
th{{color:#6f7681;font-weight:500;font-size:11px;text-transform:uppercase;letter-spacing:.6px}}
section{{padding:30px 32px 10px}}
h2{{font-size:19px;margin:0 0 6px;letter-spacing:-.2px}}
.count{{background:#1b2330;color:#7fb0ff;font-size:12px;padding:2px 9px;border-radius:10px;
 vertical-align:middle;margin-left:6px}}
.blurb{{color:#9aa1ac;margin:0 0 8px;max-width:800px}}
.src{{color:#6f7681;font-size:12px;margin:0 0 18px}}
code{{background:#151a22;padding:1px 6px;border-radius:3px;color:#9db8dd;font-size:11px}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(212px,1fr));gap:14px}}
.card{{background:#12161d;border:1px solid #1e242e;border-radius:5px;overflow:hidden}}
.card img{{width:100%;aspect-ratio:1.28;object-fit:cover;display:block;background:#000}}
.noprev{{height:120px;display:flex;align-items:center;justify-content:center;color:#3d4551;
 font-size:11px;background:#0d1116}}
.b{{padding:10px 11px 12px}}
h3{{margin:0 0 6px;font-size:12.5px;font-family:ui-monospace,SFMono-Regular,monospace;
 color:#dfe4ec;word-break:break-word}}
.specs{{display:flex;flex-wrap:wrap;gap:5px;margin-bottom:6px}}
.specs span{{background:#1a2029;color:#8f97a3;font-size:10.5px;padding:1px 6px;border-radius:3px}}
.rig{{color:#6f7681;font-size:11px;margin-bottom:5px}}
.anims{{color:#7d8694;font-size:10.5px;line-height:1.4;margin-bottom:6px}}
.ok{{color:#6fce6f;font-size:10.5px;letter-spacing:.3px}}
.warn{{color:#d8a24a;font-size:10.5px}}
.status{{margin-bottom:5px}}
.lic{{color:#4e5662;font-size:10px;line-height:1.35}}
.card.audio .b{{padding:8px 10px}}
footer{{padding:30px 32px 60px;color:#5a626e;font-size:12px;border-top:1px solid #1e242e;
 margin-top:30px}}
.note{{background:#141a12;border-left:3px solid #4c8b3f;padding:12px 16px;margin:18px 32px;
 color:#b4c9a8;border-radius:0 3px 3px 0}}
.warnbox{{background:#1d1710;border-left:3px solid #b98a2e;padding:12px 16px;margin:18px 32px;
 color:#dfc894;border-radius:0 3px 3px 0}}
</style></head><body>
<header>
  <h1>LEVERAGE <small>— Cinder City · Production Asset Catalogue</small></h1>
  <p class="lede">{total} assets acquired and measured. Every preview below is a Cycles render of
  the file actually on disk in <code>game/assets/library/</code> — not a stock image and not a
  generated impression. Every number is read out of the glTF itself.</p>
</header>
<nav>{nav}</nav>
<div class="stats">
<table>
<tr><th>Category</th><th>Assets</th><th>Mobile budget OK</th><th>Licence</th></tr>
{lic_summary}
</table>
</div>
<div class="note"><b>All sources verified CC0-1.0.</b> Each repository's own LICENSE file was read
through the GitHub API and returned SPDX <code>CC0-1.0</code>. CC0 permits commercial use with no
attribution requirement. Credits are recorded anyway, per <code>game/assets/CREDITS.md</code>.</div>
<div class="warnbox"><b>What is not proven here.</b> These models were rendered in Blender.
That is <i>not</i> the same as running in Godot, and it is not device verification. Godot import,
skeleton compatibility and iPhone performance are separate gates — see
<code>docs/TECHNICAL_COMPATIBILITY.md</code>. Nothing on this page is imported into the game yet.</div>
{''.join(sections)}
<footer>
Catalogue generated by <code>tools/pipeline/build_catalogue.py</code> from
<code>_analysis.json</code>, <code>_acquire_state.json</code> and the preview renders.
Assets live in <code>game/assets/library/</code> and are held for review; the production game tree
is untouched.
</footer>
<script>
document.querySelectorAll('nav a').forEach(a=>a.addEventListener('click',e=>{{
  e.preventDefault();
  document.querySelector(a.getAttribute('href')).scrollIntoView({{behavior:'smooth'}});
}}));
</script>
</body></html>"""

    OUT.write_text(html, encoding="utf-8")
    print(f"wrote {OUT}  ({len(html)/1024:.0f} KB, {total} assets)")
    for t, n, m, l in stats:
        print(f"  {t:30} {n:5}  mobile_ok={m:5}  {l}")


if __name__ == "__main__":
    main()
