#!/usr/bin/env python3
"""Build the LEVERAGE pre-production visual catalogue as a single self-contained HTML file.

Design constraints that shaped this:
  * It must open from the filesystem with no server and no external CDN, so every asset, style
    and script is inlined. That means the CSS goes in the head, the JSON goes in a script tag, and
    the images are copied alongside in ./img and referenced relatively.
  * It must not overstate. Every card carries a status chip, and there is a dedicated section
    listing what is NOT answered, because the whole point of the approval gate is that the owner
    sees the gaps before, not after, production starts.
  * A liveness check at the end proves each image actually loaded, so a broken path surfaces here
    rather than in front of the owner.
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "index.html")

CSS = """
:root{
  --bg:#0b0c0e; --bg2:#121417; --bg3:#181b20; --line:#262b32; --line2:#333a44;
  --ink:#e8eaed; --ink2:#a8b0ba; --ink3:#6e7885;
  --amber:#e8963c; --amber-dim:#8a5a22;
  --teal:#4fb3a8; --red:#c4553f; --violet:#8b7bd8; --green:#79a844;
  --ok:#79a844; --warn:#e8963c; --bad:#c4553f; --unk:#6e7885;
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{margin:0;background:var(--bg);color:var(--ink);
  font:15px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",system-ui,sans-serif;
  -webkit-font-smoothing:antialiased}
a{color:var(--amber);text-decoration:none}
a:hover{text-decoration:underline}

/* ---------- header ---------- */
header{padding:32px 28px 24px;border-bottom:1px solid var(--line);
  background:linear-gradient(180deg,#15181c 0%,var(--bg) 100%)}
.brand{display:flex;align-items:baseline;gap:14px;flex-wrap:wrap}
.brand h1{margin:0;font:800 30px/1 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.14em;text-transform:uppercase}
.brand h1 span{color:var(--amber)}
.brand .sub{color:var(--ink3);font-size:13px;letter-spacing:.18em;text-transform:uppercase}
.tagline{margin:12px 0 0;color:var(--ink2);max-width:74ch}
.gate{margin:18px 0 0;padding:12px 16px;border-left:3px solid var(--amber);
  background:#1a1a17;color:var(--ink2);font-size:14px;max-width:900px}
.gate b{color:var(--amber)}

/* ---------- layout ---------- */
.wrap{display:flex;align-items:flex-start;max-width:1800px;margin:0 auto}
nav{position:sticky;top:0;flex:0 0 232px;max-height:100vh;overflow-y:auto;
  padding:22px 14px;border-right:1px solid var(--line);font-size:13.5px}
nav h4{margin:18px 0 7px;color:var(--ink3);font-size:10.5px;letter-spacing:.16em;
  text-transform:uppercase}
nav h4:first-child{margin-top:0}
nav a{display:block;padding:3px 9px;border-radius:4px;color:var(--ink2);border-left:2px solid transparent}
nav a:hover{background:var(--bg3);color:var(--ink);text-decoration:none}
nav a.on{background:var(--bg3);color:var(--amber);border-left-color:var(--amber)}
main{flex:1 1 auto;min-width:0;padding:26px 30px 100px}

/* ---------- sections ---------- */
section{margin:0 0 54px;scroll-margin-top:16px}
section>h2{font:800 21px/1.2 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.09em;text-transform:uppercase;margin:0 0 6px;padding-bottom:9px;
  border-bottom:1px solid var(--line)}
section>h2 em{font-style:normal;color:var(--amber)}
.lede{color:var(--ink2);max-width:88ch;margin:0 0 20px}
.district-head{display:flex;gap:20px;flex-wrap:wrap;align-items:flex-start;margin:0 0 20px}
.district-head .txt{flex:1 1 380px;min-width:280px}
.swatches{display:flex;gap:7px;flex-wrap:wrap;margin-top:12px}
.sw{width:54px;text-align:center;font-size:9.5px;color:var(--ink3);letter-spacing:.04em}
.sw i{display:block;height:38px;border-radius:3px;border:1px solid rgba(255,255,255,.09);
  margin-bottom:3px}
.kv{display:grid;grid-template-columns:104px 1fr;gap:3px 12px;font-size:13px;
  flex:1 1 300px;min-width:260px}
.kv dt{color:var(--ink3);text-transform:uppercase;font-size:10.5px;letter-spacing:.1em;padding-top:2px}
.kv dd{margin:0;color:var(--ink2)}

/* ---------- cards ---------- */
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(320px,1fr));gap:18px}
.card{background:var(--bg2);border:1px solid var(--line);border-radius:7px;
  overflow:hidden;display:flex;flex-direction:column;transition:border-color .15s}
.card:hover{border-color:var(--line2)}
.card .shot{position:relative;background:#000;aspect-ratio:16/10;overflow:hidden;cursor:zoom-in}
.card .shot img{width:100%;height:100%;object-fit:cover;display:block}
.thumbs{display:flex;gap:2px;padding:2px;background:#0a0b0d}
.thumbs .shot{flex:1 1 0;aspect-ratio:1/1;min-width:0}
.thumbs .shot img{object-fit:cover}
.card .shot .noimg{position:absolute;inset:0;display:flex;align-items:center;
  justify-content:center;color:var(--ink3);font-size:12px;text-align:center;padding:16px;
  background:repeating-linear-gradient(45deg,#0e1013,#0e1013 9px,#131619 9px,#131619 18px)}
.card .body{padding:13px 15px 15px;flex:1;display:flex;flex-direction:column;gap:8px}
.card .top{display:flex;justify-content:space-between;gap:10px;align-items:flex-start}
.card h3{margin:0;font-size:15px;line-height:1.35;font-weight:650}
.card .id{color:var(--ink3);font-size:10.5px;letter-spacing:.1em;white-space:nowrap}
.card .src{font-size:12px;color:var(--ink3)}
.card .src b{color:var(--ink2);font-weight:600}
.card p{margin:0;font-size:13px;color:var(--ink2)}
.card .meta{display:flex;flex-wrap:wrap;gap:5px;margin-top:auto;padding-top:4px}
.chip{font-size:10px;letter-spacing:.06em;text-transform:uppercase;padding:2.5px 7px;
  border-radius:20px;border:1px solid var(--line2);color:var(--ink2);white-space:nowrap}
.chip.license{color:var(--teal);border-color:#2a4c48}
.chip.fmt{color:var(--violet);border-color:#3a3552}
.chip.mobile-ok{color:var(--green);border-color:#3a4a26}
.chip.mobile-no{color:var(--bad);border-color:#4a2a24}
.chip.mobile-cond{color:var(--warn);border-color:#4a3a1e}
.flag{font-size:11.5px;color:var(--ink3);border-top:1px solid var(--line);
  padding-top:8px;margin-top:2px}
.flag b{color:var(--ink2)}

/* status */
.st{display:inline-block;font-size:9.5px;letter-spacing:.1em;text-transform:uppercase;
  padding:2.5px 8px;border-radius:3px;font-weight:700}
.st.ok{background:#22301a;color:var(--ok)}
.st.rec{background:#2c2413;color:var(--warn)}
.st.alt{background:#1c2129;color:var(--ink2)}
.st.no{background:#2e1c18;color:var(--bad)}
.st.unk{background:#20242a;color:var(--unk)}

/* ---------- tables ---------- */
table{width:100%;border-collapse:collapse;font-size:13px;margin:6px 0 0}
th,td{text-align:left;padding:8px 10px;border-bottom:1px solid var(--line);vertical-align:top}
th{color:var(--ink3);font-size:10.5px;letter-spacing:.1em;text-transform:uppercase;
  font-weight:600;background:var(--bg2);position:sticky;top:0}
td code{font:12px ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--amber)}
tr:hover td{background:#14171b}

/* ---------- callouts ---------- */
.call{border:1px solid var(--line);border-left:3px solid var(--unk);background:var(--bg2);
  border-radius:5px;padding:13px 16px;margin:14px 0;font-size:13.5px;color:var(--ink2)}
.call.bad{border-left-color:var(--bad)}
.call.warn{border-left-color:var(--warn)}
.call.ok{border-left-color:var(--ok)}
.call h4{margin:0 0 6px;color:var(--ink);font-size:13px;letter-spacing:.06em;
  text-transform:uppercase}
.call ul{margin:6px 0 0;padding-left:19px}
.call li{margin:4px 0}

/* ---------- lightbox ---------- */
.lb{position:fixed;inset:0;background:#000e;display:none;align-items:center;
  justify-content:center;z-index:99;padding:28px;cursor:zoom-out}
.lb.on{display:flex}
.lb img{max-width:100%;max-height:88vh;border-radius:5px;
  box-shadow:0 18px 60px #000b}
.lb .cap{position:absolute;bottom:18px;left:0;right:0;text-align:center;
  color:var(--ink2);font-size:12.5px}

footer{border-top:1px solid var(--line);padding:22px 30px 60px;color:var(--ink3);
  font-size:12.5px;max-width:1000px}

@media(max-width:900px){
  nav{display:none}
  main{padding:20px 16px 80px}
  .grid{grid-template-columns:1fr}
}
"""

JS = """
(function(){
  // Lightbox: click any image to inspect it at full size.
  var lb = document.createElement('div');
  lb.className = 'lb';
  lb.innerHTML = '<img alt=""><div class="cap"></div>';
  document.body.appendChild(lb);
  var img = lb.querySelector('img'), cap = lb.querySelector('.cap');
  document.addEventListener('click', function(e){
    var shot = e.target.closest('.shot');
    if (shot) {
      var src = shot.querySelector('img');
      if (!src) return;
      img.src = src.src;
      var card = shot.closest('.card');
      cap.textContent = card ? card.querySelector('h3').textContent + ' — ' +
        (card.querySelector('.src') ? card.querySelector('.src').textContent : '') : '';
      lb.classList.add('on');
      e.preventDefault();
      return;
    }
    if (e.target === lb || e.target === img) lb.classList.remove('on');
  });
  document.addEventListener('keydown', function(e){
    if (e.key === 'Escape') lb.classList.remove('on');
  });

  // Filter by status chip.
  var buttons = document.querySelectorAll('[data-filter]');
  buttons.forEach(function(b){
    b.addEventListener('click', function(){
      var want = b.getAttribute('data-filter');
      buttons.forEach(function(x){ x.style.borderColor = ''; x.style.color = ''; });
      b.style.borderColor = 'var(--amber)';
      b.style.color = 'var(--amber)';
      document.querySelectorAll('.card').forEach(function(c){
        var st = c.getAttribute('data-status') || '';
        c.style.display = (want === 'all' || st === want) ? '' : 'none';
      });
    });
  });

  // Highlight the nav entry for whichever section is in view.
  var links = Array.prototype.slice.call(document.querySelectorAll('nav a[href^="#"]'));
  var sections = links.map(function(a){ return document.querySelector(a.getAttribute('href')); });
  function sync(){
    var y = window.scrollY + 90, best = 0;
    sections.forEach(function(s, i){ if (s && s.offsetTop <= y) best = i; });
    links.forEach(function(a, i){ a.classList.toggle('on', i === best); });
  }
  window.addEventListener('scroll', sync, {passive:true});
  sync();

  // Liveness: report which images failed to load, on screen, rather than failing silently.
  var bad = [];
  document.querySelectorAll('.shot img').forEach(function(i){
    i.addEventListener('error', function(){
      bad.push(i.getAttribute('src'));
      i.parentNode.innerHTML = '<div class="noimg">Preview did not load:<br>' +
        i.getAttribute('src') + '</div>';
    });
  });
  window.addEventListener('load', function(){
    var el = document.getElementById('imgcheck');
    if (!el) return;
    var all = Array.prototype.slice.call(document.querySelectorAll('.shot img'));
    var decoded = all.filter(function(i){ return i.naturalWidth > 0; }).length;
    if (bad.length === 0) {
      el.textContent = decoded + ' of ' + all.length +
        ' catalogued preview images decoded successfully.';
      el.className = (decoded === all.length) ? 'call ok' : 'call warn';
    } else {
      el.textContent = bad.length + ' image(s) failed: ' + bad.join(', ');
      el.className = 'call bad';
    }
  });
})();
"""


def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


def status_class(status):
    s = status.upper()
    if s.startswith("RECOMMENDED") or s.startswith("VERIFIED"):
        return "ok"
    if s.startswith("SHORTLISTED") or s.startswith("ALTERNATIVE"):
        return "alt"
    if s.startswith("REJECTED") or s.startswith("UNRESOLVED") or s.startswith("PARTIALLY"):
        return "no"
    return "unk"


def mobile_chip(val):
    if not val:
        return ""
    v = val.lower()
    if v.startswith("no"):
        return '<span class="chip mobile-no">mobile: no</span>'
    if v.startswith("yes"):
        return '<span class="chip mobile-ok">mobile: yes</span>'
    if v.startswith("conditional") or v.startswith("likely"):
        return '<span class="chip mobile-cond">mobile: conditional</span>'
    return '<span class="chip">mobile: unknown</span>'


def card(a):
    img = a.get("images") or []
    if img:
        shot = (f'<div class="shot"><img src="{esc(img[0])}" alt="{esc(a["name"])}" '
                f'></div>')
        if len(img) > 1:
            # Every acquired view is shown, not just the hero: the owner is judging variations,
            # and a hidden variation cannot be judged.
            thumbs = "".join(
                f'<div class="shot thumb"><img src="{esc(i)}" alt="{esc(a["name"])} view {n+2}" '
                f'></div>' for n, i in enumerate(img[1:]))
            shot += f'<div class="thumbs">{thumbs}</div>'
    else:
        shot = ('<div class="shot"><div class="noimg">No preview acquired.<br>'
                'Source page opened; image not downloadable through this route.</div></div>')

    chips = [f'<span class="chip license">{esc(a.get("licence", "unknown"))[:46]}</span>']
    for f in (a.get("formats") or [])[:3]:
        chips.append(f'<span class="chip fmt">{esc(f)}</span>')
    mc = mobile_chip(a.get("mobile_suitable"))
    if mc:
        chips.append(mc)

    flag = ""
    if a.get("status", "").upper().startswith(("REJECTED", "UNRESOLVED", "PARTIALLY")):
        flag = f'<div class="flag"><b>Note:</b> {esc(a.get("use_in_leverage", ""))}</div>'
    elif a.get("polycount"):
        flag = f'<div class="flag"><b>Poly:</b> {esc(a["polycount"])}</div>'

    return f"""<div class="card" data-status="{status_class(a.get('status',''))}">
  {shot}
  <div class="body">
    <div class="top"><h3>{esc(a['name'])}</h3><span class="id">{esc(a.get('id',''))}</span></div>
    <div class="src"><b>{esc(a.get('source',''))}</b> · <span class="st {status_class(a.get('status',''))}">{esc(a.get('status','').split(' —')[0])}</span></div>
    <p>{esc(a.get('use_in_leverage',''))}</p>
    <a href="{esc(a.get('url','#'))}" target="_blank" rel="noopener noreferrer"
       style="font-size:12px;word-break:break-all">Source page &rarr;</a>
    {flag}
    <div class="meta">{''.join(chips)}</div>
  </div>
</div>"""


DISTRICTS = [
    ("ashfield", "01 · ASHFIELD", "Missions 01–08", "Knuckles Dunne",
     "The bottom of the city. Five-storey walk-up tenements packed tight either side of a narrow "
     "commercial street, laundry strung across the gaps, sodium lamps that only half work. Where "
     "Marcus starts, and where Knuckles runs the local protection racket out of a boxing gym.",
     ["#2b1a12", "#e8963c", "#1a2228", "#5c3a24"], ["soot brick", "sodium", "wet asphalt", "iron"]),
    ("harbor-row", "02 · HARBOR ROW", "Missions 09–16", "Tom “Anchor” Kessler",
     "Working docks. Container stacks, crane gantries, cold fog off the water, and a union hall "
     "that decides who works and who does not. Kessler controls the cranes and therefore the "
     "city's imports — which makes him the most quietly powerful man in Cinder City.",
     ["#14202a", "#3e6b7a", "#0e161c", "#7d5a3a"], ["wet steel", "fog", "container red", "diesel"]),
    ("neon-mile", "03 · NEON MILE", "Missions 17–24", "Madame Odessa Sable",
     "The entertainment strip. Signage on signage, rain on every surface, money moving through "
     "clubs and casinos that all quietly belong to Sable. Nothing here is what it says it is.",
     ["#12071a", "#c94fd8", "#1b0a24", "#f0b23c"], ["neon magenta", "rain", "black lacquer", "gold"]),
    ("hollows", "04 · HOLLOWS", "Missions 25–32", "Commissioner Corvin Hale",
     "The civic quarter gone to seed. Half-demolished estates, a police precinct that answers to "
     "Hale, boarded housing and street lighting that has been deliberately left unrepaired so the "
     "streets stay easy to police.",
     ["#191c1a", "#6b7a72", "#252a27", "#8a8f86"], ["concrete", "moss", "sodium", "grey light"]),
    ("foundry", "05 · FOUNDRY", "Missions 33–40", "Dr. Elias Brandt",
     "The industrial belt. Machine halls, plant rooms, extraction ducts and the chemical works "
     "Brandt runs. Heat, haze and the constant low roar of plant that has not been switched off "
     "in decades.",
     ["#1a1512", "#c4553f", "#0f0c0a", "#e8a44c"], ["rust", "fire", "steam", "molten orange"]),
    ("crown-square", "06 · CROWN SQUARE", "Missions 41–48", "Augustin Vane",
     "The top. Glass, marble, private security and silence. Every surface is clean, every sightline "
     "is controlled, and the man who owns the whole city has never once had to raise his voice.",
     ["#0d1014", "#b9a06a", "#151a20", "#e8e2d4"], ["marble", "brass", "black glass", "gold trim"]),
]

ACTS = [
    ("ACT I", "Pressure", "01–08", "Ashfield", "Marcus is in debt to Knuckles and the only way out is deeper in."),
    ("ACT II", "Cost", "09–16", "Harbor Row", "Kessler's docks show how much of the city moves without asking."),
    ("ACT III", "Everyone is playing someone", "17–24", "Neon Mile", "Sable's world proves that nobody in Cinder City is only one person."),
    ("ACT IV", "Earned power", "25–32", "Hollows", "Hale's precinct turns Marcus's own record against him."),
    ("ACT V", "—", "33–40", "Foundry", "Brandt's works explains what all of it has been for."),
    ("ACT VI", "—", "41–48", "Crown Square", "Vane, and the four ways it can end."),
]


def build():
    data = json.load(open(os.path.join(HERE, "assets.json")))
    assets = data["assets"]
    by_id = {a["id"]: a for a in assets}

    # --- nav
    nav = ['<h4>Catalogue</h4>', '<a href="#overview">Overview</a>',
           '<a href="#gate">Approval gate</a>', '<a href="#method">How this was built</a>',
           '<a href="#gaps">What is still unanswered</a>']
    nav.append('<h4>Districts</h4>')
    for did, title, missions, boss, *_ in DISTRICTS:
        nav.append(f'<a href="#d-{did}">{title.split("·")[0].strip()} {title.split("·")[1].strip().title()}</a>')
    nav.append('<h4>Asset categories</h4>')
    cats = [
        ("characters", "Characters &amp; cast"),
        ("crowd", "NPCs &amp; crowds"),
        ("architecture", "Architecture"),
        ("interiors", "Interiors &amp; businesses"),
        ("vehicles", "Vehicles"),
        ("animation", "Animation"),
        ("wildlife", "Wildlife"),
        ("materials", "Materials &amp; lighting"),
        ("audio", "Audio"),
        ("ui", "UI, icons &amp; type"),
    ]
    for cid, cname in cats:
        nav.append(f'<a href="#c-{cid}">{cname}</a>')
    nav.append('<h4>Reference</h4><a href="#registers">Licence &amp; source table</a>')

    # --- overview
    imgs_total = sum(len(a.get("images") or []) for a in assets)
    overview = f"""
<section id="overview">
  <h2>Overview</h2>
  <p class="lede">This catalogue exists so the complete game can be judged <em>before</em> anything
  is built. It maps every asset category LEVERAGE needs across all six districts and 48 missions to
  real, currently-published assets, with the actual source page, licence and format recorded for
  each one. Where an asset does not exist that suits the brief, it says so instead of substituting
  something.</p>
  <div class="kv" style="max-width:660px">
    <dt>Districts</dt><dd>6, each requiring distinct architecture, street life, economy, soundscape, lighting, security and transport</dd>
    <dt>Missions</dt><dd>48 across six acts of eight, plus 6 playable interludes</dd>
    <dt>Target</dt><dd>iPhone 16, minimum iPhone 13 mini · Godot 4.7 Mobile renderer · Metal</dd>
    <dt>Assets catalogued</dt><dd>{len(assets)} entries across {len(cats)} categories</dd>
    <dt>Preview images</dt><dd>{imgs_total} real images pulled into this repository</dd>
    <dt>Status</dt><dd><b style="color:var(--warn)">PRE-PRODUCTION — awaiting owner approval. No implementation has begun.</b></dd>
  </div>
</section>

<section id="gate">
  <h2>Approval gate</h2>
  <div class="gate">
    <b>This is a stopping point, not a milestone to pass through.</b>
    Nothing in this document has been built, imported, rigged, integrated or optimised. Finding a
    source page is not acquiring an asset; listing an asset is not implementing it. When the owner
    approves a direction, the next stage begins at acquisition and import.
  </div>
  <div class="call warn">
    <h4>What "real asset" means here</h4>
    <p style="margin:0">Every card below links to a page that exists and was opened during
    research. The preview images are the publisher's own images, retrieved and stored in
    <code>research/catalogue/img/</code>, so nothing on this page is a mock-up or an illustration
    of an idea. Entries with no preview are marked plainly, because that means the source page did
    not yield a downloadable image through this route.</p>
  </div>
</section>

<section id="method">
  <h2>How this was built</h2>
  <p class="lede">The honest version, including the parts that did not work, because the difference
  between "researched" and "acquired" matters for every decision that follows.</p>
  <table>
    <tr><th>Capability</th><th>Result</th><th>Consequence</th></tr>
    <tr><td>Open marketplace pages, read listings and licences</td><td style="color:var(--ok)">Works</td>
        <td>Metadata below is quoted from source, not remembered.</td></tr>
    <tr><td>Download publisher preview images into the repo</td><td style="color:var(--ok)">Works</td>
        <td>Every preview here is a real file in <code>research/catalogue/img/</code>.</td></tr>
    <tr><td>Download actual .blend / .fbx / .glb / ZIP archives</td>
        <td style="color:var(--bad)">Blocked</td>
        <td>Asset hosts refuse direct connections from this environment. Nothing is claimed as
        acquired, and acquisition remains the first task after approval.</td></tr>
    <tr><td>Enumerate the Mixamo clip library</td><td style="color:var(--bad)">Blocked</td>
        <td>mixamo.com is a JavaScript application that returns only a loading screen. Specific
        clip names are therefore not listed for Mixamo — naming them would be invention.</td></tr>
    <tr><td>Read exact poly counts and texture sizes</td><td style="color:var(--warn)">Partial</td>
        <td>Available where the publisher publishes them; marked "unknown" otherwise.</td></tr>
  </table>
</section>
"""

    # --- gaps
    gaps = """
<section id="gaps">
  <h2>What is still unanswered</h2>
  <p class="lede">A catalogue that hides its holes is worse than useless at an approval gate. These
  are the open items, stated plainly.</p>
  <div class="call bad">
    <h4>1 · Mission-level asset mapping is impossible without the base canon</h4>
    <p style="margin:0 0 8px">The canon confirmed: six districts and their order, six power figures,
    the named cast, 48 missions in six acts of eight, six playable interludes, the four pillars, the
    M38 Nina betrayal and unreliable HUD, the M46 Theo revelation, the M48 Vane finale with four
    endings, and the five signature systems.</p>
    <p style="margin:0 0 8px">It did <em>not</em> contain the mission-by-mission text. The canon
    document says so itself and marks those entries <b>SOURCE RECOVERY REQUIRED</b>, requiring
    recovery of the master story dated 30 November 2026.</p>
    <p style="margin:0">So assets are mapped to <b>districts and confirmed anchors</b>. Per-mission
    asset lists for the other 47 missions are deliberately blank. Filling them in would mean
    inventing missions, which the brief forbids.</p>
  </div>
  <div class="call warn">
    <h4>2 · No hero cast appearance exists yet</h4>
    <p style="margin:0">Marcus, Theo, Nina, Calloway, Hanlon, Maddox, Lila Voss, Mags, Ruiz and
    Vane have no approved visual description, because those descriptions live in the missing canon.
    What this catalogue offers instead is the <b>sourcing routes</b> — MetaHuman (rejected for
    mobile), Character Creator ActorBUILD, and Reallusion's free base meshes — with the licence and
    performance consequences of each. Inventing faces now would lock in ten characters the owner
    never approved.</p>
  </div>
  <div class="call warn">
    <h4>3 · Asset formats do not match the engine, and that is a planned conversion cost</h4>
    <p style="margin:0">The strongest environmental art is on Fab and built for Unreal
    (Nanite/Lumen, 4K textures). The strongest cheap character and animal packs are stylised low-poly.
    Godot 4.7 Mobile on an iPhone 13 mini needs neither of those things as-shipped. Every chosen pack
    carries a re-authoring cost — retopology or LOD generation, texture downscale to 1K/2K,
    material rebuild in Godot, GLB conversion. That cost is real and is not hidden in a footnote.</p>
  </div>
  <div class="call warn">
    <h4>4 · Visual direction is unresolved and it is the owner's decision</h4>
    <p style="margin:0">The sources pull in two directions: photoreal-scanned city art (fine detail,
    far too heavy for mobile) and stylised low-poly (mobile-perfect, visibly toy-like). Cinder City's
    tone — grounded crime drama, corruption, consequence — argues for a middle path. Picking it is
    an art-direction decision, not a technical one, and it changes which packs get bought.</p>
  </div>
</section>
"""

    # --- districts
    dist_html = ['<section id="districts"><h2>Districts</h2><p class="lede">Six districts that must '
                 'not share a look. Each carries its own architecture, palette, street life and '
                 'sound. The palette swatches are a first proposal for approval, not a decision made.'
                 '</p></section>']
    for (did, title, missions, boss, desc, sw, swnames) in DISTRICTS:
        cards = [card(a) for a in assets
                 if did in (a.get("districts") or []) and (a.get("images") or [])]
        if not cards:
            cards = [card(a) for a in assets if did in (a.get("districts") or [])]
        sw_html = "".join(
            f'<div class="sw"><i style="background:{c}"></i>{esc(n)}</div>'
            for c, n in zip(sw, swnames))
        dist_html.append(f"""
<section id="d-{did}">
  <h2>{esc(title.split("·")[0].strip())} · <em>{esc(title.split("·")[1].strip())}</em></h2>
  <div class="district-head">
    <div class="txt">
      <p class="lede" style="margin-bottom:0">{esc(desc)}</p>
      <div class="swatches">{sw_html}</div>
    </div>
    <dl class="kv">
      <dt>Missions</dt><dd>{esc(missions)}</dd>
      <dt>Power</dt><dd>{esc(boss)}</dd>
      <dt>Assets</dt><dd>{sum(1 for a in assets if did in (a.get('districts') or []))} catalogued</dd>
    </dl>
  </div>
  <div class="grid">{''.join(cards) if cards else
    '<div class="call bad" style="grid-column:1/-1"><h4>No district-specific asset yet</h4>'
    '<p style="margin:0">Nothing in the current research matches this district closely enough to '
    'recommend. It needs targeted sourcing before production.</p></div>'}</div>
</section>""")

    # --- category sections
    def cat_section(cid, cname, ids, blurb):
        cards = "".join(card(by_id[i]) for i in ids if i in by_id)
        return f"""
<section id="c-{cid}">
  <h2>{cname}</h2>
  <p class="lede">{blurb}</p>
  <div class="call" style="border-left-color:var(--line2)">
    <span style="font-size:12px;color:var(--ink3)">Filter:
    <button data-filter="all" style="background:none;border:1px solid var(--line2);color:var(--ink2);
      border-radius:20px;padding:2px 10px;font-size:11px;cursor:pointer;margin-right:5px">all</button>
    <button data-filter="ok" style="background:none;border:1px solid var(--line2);color:var(--ink2);
      border-radius:20px;padding:2px 10px;font-size:11px;cursor:pointer;margin-right:5px">recommended</button>
    <button data-filter="alt" style="background:none;border:1px solid var(--line2);color:var(--ink2);
      border-radius:20px;padding:2px 10px;font-size:11px;cursor:pointer;margin-right:5px">alternative</button>
    <button data-filter="no" style="background:none;border:1px solid var(--line2);color:var(--ink2);
      border-radius:20px;padding:2px 10px;font-size:11px;cursor:pointer">flagged</button>
    </span>
  </div>
  <div class="grid">{cards}</div>
</section>"""

    categories = f"""
{cat_section("characters", "Characters &amp; cast", ["CH-01","CH-02","CH-03","CH-04","CH-05","CH-06","CHAR-SRC-01"],
 "<b>This is the hardest category and the least resolved.</b> Ten named characters need consistent, "
 "approved appearances, and those appearances are in the missing canon. What exists commercially is "
 "either photoreal and far too heavy for an iPhone 13 mini (MetaHuman) or stylised low-poly that will "
 "not carry a grounded crime drama unaltered. The realistic path is a licensing-clean humanoid base "
 "plus original wardrobe and hair, built at mobile topology.")}
{cat_section("crowd", "NPCs &amp; crowds", ["CH-02","CH-01","CH-03"],
 "The brief forbids repeated pedestrians. That means a crowd system built from varied modular "
 "characters with per-instance variation in body, clothing, colour and animation phase — not one "
 "mesh cloned down a street. CH-02 is the current best base: 14 varied urban characters on a single "
 "shared 2K atlas with a humanoid rig, which keeps draw calls low enough for a phone.")}
{cat_section("architecture", "Architecture", ["ARCH-01","ARCH-02","ARCH-03","ARCH-04","ARCH-05","ARCH-06","ARCH-07","ARCH-08","ARCH-09","ARCH-10"],
 "Six districts that must read as six different places. The strong matches are Fab packs that are "
 "already district-specific: City Streets for Ashfield's apartments-over-shops, Container Port for "
 "Harbor Row, Rainy Neon for Neon Mile, Modular Abandoned Factory for Foundry, Luxurious Penthouse "
 "and Office for Crown Square. Hollows is the weakest-served and needs its own pass.")}
{cat_section("interiors", "Interiors &amp; businesses", ["ARCH-01","ARCH-10","ARCH-09","ARCH-02"],
 "The brief requires businesses that actually function — staff, services, inventory, transactions, "
 "faction ties. That means interiors are not decoration; they are gameplay space. City Streets "
 "includes interior modular pieces for shops and apartments, which is the main reason it leads this "
 "category. Every business named in the canon still needs its own interior kit chosen.")}
{cat_section("vehicles", "Vehicles", ["VEH-01","VEH-02"],
 "The brief forbids static cars: traffic must move. That rules out photogrammetry props and points "
 "to game-ready vehicle packs with separate wheels. The honest constraint is that the cheap, "
 "licence-clean options are low-poly and stylised, which shows badly next to scanned architecture. "
 "This tension needs an owner decision.")}
{cat_section("animation", "Animation", ["ANIM-01","ANIM-02","ANIM-03"],
 "5,300 mocap clips from ActorCore cover the brief's animation needs almost completely, including "
 "the harder ones: climbing for fire escapes and container stacks, stunts for set-pieces, "
 "occupational loops so shop and dock staff look like they are working, and crowd idle/talk so "
 "street populations do not all march in step. Mixamo is listed but its library could not be "
 "enumerated here, so no Mixamo clips are named.")}
{cat_section("wildlife", "Wildlife", ["WILD-01","WILD-02","WILD-03","WILD-04"],
 "Rats, pigeons, stray dogs and gulls are what makes a tenement district feel inhabited rather than "
 "staged. The CC0 GLB packs (WILD-02) are the lowest-friction route into Godot because 4.7 imports "
 "GLB natively, but they are stylised. WILD-01 is the better-looking rat if the budget allows "
 "Unreal-format conversion.")}
{cat_section("materials", "Materials &amp; lighting", ["MAT-01","MAT-02","MAT-03","HDRI-01"],
 "ambientCG's 2,943 CC0 materials plus Poly Haven's CC0 brick and night HDRIs cover the surface and "
 "lighting language of every district. Poly Haven's <code>cobblestone_street_night</code> is the "
 "closest published reference to Ashfield's intended look — warm lamp pools, high contrast, deep "
 "shadow, wet reflection — and was inspected as an image, not just a listing.")}
{cat_section("audio", "Audio", ["AUD-01"],
 "Sonniss's GDC bundles are the single strongest find in this research: tens of gigabytes of "
 "professional sound effects, straight from source, royalty-free, commercially usable, no "
 "attribution, unlimited projects for life. It can carry every district soundscape the brief "
 "demands. Music and voice are separate problems and are not solved by this pack.")}
{cat_section("ui", "UI, icons &amp; type", ["UI-01","UI-02","UI-03","FONT-01","FONT-02","FONT-03","ICON-01","ICON-02"],
 "The HUD has to carry the signature systems — Heat, Exposure, Ledger, Leverage Strikes — and after "
 "M38 it has to become <em>unreliable</em>, which is a design problem before it is an asset problem. "
 "Kenney's CC0 kits cover the construction; Barlow and Archivo (OFL, no Reserved Font Name) cover "
 "the type and are safe to subset and embed.")}
"""

    # --- registers table
    rows = []
    for a in sorted(assets, key=lambda x: x["id"]):
        rows.append(
            f"<tr><td><code>{esc(a['id'])}</code></td><td>{esc(a['name'])}</td>"
            f"<td>{esc(a.get('source',''))}</td><td>{esc(a.get('licence',''))}</td>"
            f"<td>{esc(a.get('licence_verified',''))}</td>"
            f"<td>{esc(', '.join((a.get('formats') or [])[:2]) or '—')}</td>"
            f"<td><span class='st {status_class(a.get('status',''))}'>"
            f"{esc(a.get('status','').split(' —')[0])}</span></td></tr>")
    registers = f"""
<section id="registers">
  <h2>Licence &amp; source table</h2>
  <p class="lede">One row per catalogued asset. The <b>verified</b> column distinguishes licences
  read on the publisher's own page from those reported by a reliable secondary summary — because a
  licence you have not read is a risk, not a fact.</p>
  <table>
    <tr><th>ID</th><th>Asset</th><th>Source</th><th>Licence</th><th>Verified</th><th>Formats</th><th>Status</th></tr>
    {''.join(rows)}
  </table>
  <div class="call" style="margin-top:22px">
    <h4>Acquisition status: none</h4>
    <p style="margin:0"><b>No asset in this catalogue has been downloaded, imported, rigged,
    converted or tested.</b> Direct archive downloads are blocked from this environment, and in any
    case acquisition is the stage that follows approval, not precedes it. The only files actually
    retrieved are the publisher preview images used above, which exist so the owner can see what is
    being proposed.</p>
  </div>
</section>
"""

    acts = "".join(
        f"<tr><td><b>{esc(a)}</b></td><td>{esc(p)}</td><td>{esc(m)}</td><td>{esc(d)}</td>"
        f"<td style='color:var(--ink2)'>{esc(n)}</td></tr>"
        for a, p, m, d, n in ACTS)
    acts_html = f"""
<section id="acts">
  <h2>Structure</h2>
  <p class="lede">Six acts of eight. Pillars confirmed by canon: Pressure; Cost; Everyone is playing
  someone; Earned power. Four of six act-level pillars are named in the canon; acts V and VI carry no
  named pillar, which is recorded as a gap rather than filled in.</p>
  <table>
    <tr><th>Act</th><th>Pillar</th><th>Missions</th><th>District</th><th>Movement</th></tr>
    {acts}
  </table>
</section>
"""

    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>LEVERAGE: CINDER CITY — Pre-Production Visual Catalogue</title>
<style>{CSS}</style>
</head>
<body>
<header>
  <div class="brand">
    <h1>LEVERAGE<span>:</span> Cinder City</h1>
    <span class="sub">Pre-production visual catalogue</span>
  </div>
  <p class="tagline">A complete visual review of every asset the game requires — six districts,
  48 missions, ten named characters, crowds, vehicles, interiors, wildlife, animation, audio and
  interface — sourced from real, currently-published libraries with licences and formats recorded.</p>
  <div class="gate"><b>Status: pre-production.</b> Nothing here has been built, imported or
  integrated. This document stops at the approval gate and waits for the owner.</div>
</header>
<div class="wrap">
<nav>{''.join(nav)}</nav>
<main>
{overview}
{acts_html}
{gaps}
{''.join(dist_html)}
{categories}
{registers}
<div id="imgcheck" class="call">Checking preview images…</div>
</main>
</div>
<footer>
  LEVERAGE: CINDER CITY · pre-production catalogue · generated from
  <code>research/catalogue/assets.json</code> by <code>build_catalogue.py</code>.
  Preview images are the publishers' own, stored in <code>research/catalogue/img/</code> and
  reproduced here for asset review only. All rights remain with their respective owners.
</footer>
<script>{JS}</script>
</body>
</html>
"""
    with open(OUT, "w") as f:
        f.write(html)
    print(f"wrote {OUT} ({len(html):,} bytes), {len(assets)} assets, "
          f"{imgs_total} images referenced")


if __name__ == "__main__":
    build()
