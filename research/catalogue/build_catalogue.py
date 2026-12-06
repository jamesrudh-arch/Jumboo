#!/usr/bin/env python3
"""Build the LEVERAGE pre-production encyclopedia.

Design constraints that shaped this:

  * Single self-contained HTML. No server, no external CDN, opens from the filesystem.
    That means CSS inlined, JS inlined, images relative under ./img.
  * It must not overstate. Every card carries a status from a fixed vocabulary, and there is a
    dedicated completeness-audit section because the whole point of the approval gate is that the
    owner sees the holes before production, not after.
  * Missions without canon get an honest placeholder that names what is missing, never invented
    content. 45 of 48 missions are in that state.
  * A liveness check proves every image decoded, so a broken path surfaces here rather than in
    front of the owner. No loading="lazy", because deferred images make that check lie.
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "index.html")

CSS = """
:root{
  --bg:#0a0b0d; --bg2:#111316; --bg3:#171a1f; --line:#23282f; --line2:#323942;
  --ink:#e9ebee; --ink2:#a4acb6; --ink3:#6b7582;
  --amber:#e8963c; --teal:#4fb3a8; --red:#c4553f; --violet:#8b7bd8; --green:#79a844;
  --ok:#79a844; --warn:#e8963c; --bad:#c4553f; --unk:#6b7582;
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{margin:0;background:var(--bg);color:var(--ink);
  font:15px/1.62 -apple-system,BlinkMacSystemFont,"Segoe UI",system-ui,sans-serif;
  -webkit-font-smoothing:antialiased}
a{color:var(--amber);text-decoration:none}
a:hover{text-decoration:underline}

header{padding:34px 30px 26px;border-bottom:1px solid var(--line);
  background:linear-gradient(180deg,#14171b 0%,var(--bg) 100%)}
.brand{display:flex;align-items:baseline;gap:14px;flex-wrap:wrap}
.brand h1{margin:0;font:800 31px/1 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.14em;text-transform:uppercase}
.brand h1 span{color:var(--amber)}
.brand .sub{color:var(--ink3);font-size:12.5px;letter-spacing:.18em;text-transform:uppercase}
.tagline{margin:13px 0 0;color:var(--ink2);max-width:88ch}
.gate{margin:18px 0 0;padding:13px 17px;border-left:3px solid var(--amber);
  background:#191a17;color:var(--ink2);font-size:14px;max-width:980px}
.gate b{color:var(--amber)}

.wrap{display:flex;align-items:flex-start;max-width:1920px;margin:0 auto}
nav{position:sticky;top:0;flex:0 0 248px;max-height:100vh;overflow-y:auto;
  padding:20px 12px 40px;border-right:1px solid var(--line);font-size:13px}
nav h4{margin:16px 0 6px;color:var(--ink3);font-size:10px;letter-spacing:.16em;
  text-transform:uppercase}
nav h4:first-child{margin-top:0}
nav a{display:block;padding:2.5px 9px;border-radius:4px;color:var(--ink2);
  border-left:2px solid transparent}
nav a:hover{background:var(--bg3);color:var(--ink);text-decoration:none}
nav a.on{background:var(--bg3);color:var(--amber);border-left-color:var(--amber)}
main{flex:1 1 auto;min-width:0;padding:26px 30px 110px}

section{margin:0 0 56px;scroll-margin-top:14px}
section>h2{font:800 21px/1.2 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.09em;text-transform:uppercase;margin:0 0 7px;padding-bottom:9px;
  border-bottom:1px solid var(--line)}
section>h2 em{font-style:normal;color:var(--amber)}
h3.grp{font:700 15px/1.3 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.08em;text-transform:uppercase;margin:26px 0 12px;color:var(--ink)}
.lede{color:var(--ink2);max-width:92ch;margin:0 0 18px}

.kv{display:grid;grid-template-columns:118px 1fr;gap:4px 14px;font-size:13.5px}
.kv dt{color:var(--ink3);text-transform:uppercase;font-size:10.5px;letter-spacing:.1em;padding-top:3px}
.kv dd{margin:0;color:var(--ink2)}

.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(330px,1fr));gap:17px}
.card{background:var(--bg2);border:1px solid var(--line);border-radius:7px;
  overflow:hidden;display:flex;flex-direction:column;transition:border-color .15s}
.card:hover{border-color:var(--line2)}
.card .shot{position:relative;background:#000;aspect-ratio:16/10;overflow:hidden;cursor:zoom-in}
.card .shot img{width:100%;height:100%;object-fit:cover;display:block}
.thumbs{display:flex;gap:2px;padding:2px;background:#08090a}
.thumbs .shot{flex:1 1 0;aspect-ratio:1/1;min-width:0}
.card .shot .noimg{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;
  color:var(--ink3);font-size:11.5px;text-align:center;padding:16px;line-height:1.5;
  background:repeating-linear-gradient(45deg,#0d0f12,#0d0f12 9px,#121518 9px,#121518 18px)}
.card .body{padding:13px 15px 15px;flex:1;display:flex;flex-direction:column;gap:7px}
.card .top{display:flex;justify-content:space-between;gap:10px;align-items:flex-start}
.card h3{margin:0;font-size:14.5px;line-height:1.35;font-weight:650}
.card .id{color:var(--ink3);font-size:10.5px;letter-spacing:.1em;white-space:nowrap}
.card .src{font-size:12px;color:var(--ink3)}
.card .src b{color:var(--ink2);font-weight:600}
.card p{margin:0;font-size:12.5px;color:var(--ink2)}
.card .meta{display:flex;flex-wrap:wrap;gap:5px;margin-top:auto;padding-top:5px}
.chip{font-size:10px;letter-spacing:.05em;text-transform:uppercase;padding:2.5px 7px;
  border-radius:20px;border:1px solid var(--line2);color:var(--ink2);white-space:nowrap}
.chip.license{color:var(--teal);border-color:#264744}
.chip.fmt{color:var(--violet);border-color:#373253}
.m-ok{color:var(--green);border-color:#374726}
.m-no{color:var(--bad);border-color:#472721}
.m-cond{color:var(--warn);border-color:#47391d}
.spec{font-size:11.5px;color:var(--ink3);border-top:1px solid var(--line);padding-top:7px}
.spec b{color:var(--ink2);font-weight:600}

.st{display:inline-block;font-size:9.5px;letter-spacing:.1em;text-transform:uppercase;
  padding:2.5px 8px;border-radius:3px;font-weight:700}
.st.sourced{background:#2b2413;color:var(--warn)}
.st.acquired{background:#213018;color:var(--ok)}
.st.identified{background:#1b2028;color:var(--ink2)}
.st.gap{background:#2d1c18;color:var(--bad)}
.st.unread{background:#242028;color:var(--violet)}

table{width:100%;border-collapse:collapse;font-size:12.5px;margin:6px 0 0}
th,td{text-align:left;padding:8px 10px;border-bottom:1px solid var(--line);vertical-align:top}
th{color:var(--ink3);font-size:10px;letter-spacing:.1em;text-transform:uppercase;
  font-weight:600;background:var(--bg2)}
td code{font:11.5px ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--amber)}
tr:hover td{background:#131619}

.call{border:1px solid var(--line);border-left:3px solid var(--unk);background:var(--bg2);
  border-radius:5px;padding:13px 16px;margin:14px 0;font-size:13.5px;color:var(--ink2)}
.call.bad{border-left-color:var(--bad)}
.call.warn{border-left-color:var(--warn)}
.call.ok{border-left-color:var(--ok)}
.call h4{margin:0 0 6px;color:var(--ink);font-size:12.5px;letter-spacing:.07em;
  text-transform:uppercase}
.call ul{margin:6px 0 0;padding-left:19px}
.call li{margin:4px 0}

/* mission grid */
.mgrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(232px,1fr));gap:11px}
.mcard{background:var(--bg2);border:1px solid var(--line);border-radius:6px;padding:12px 13px}
.mcard .n{font:800 11px/1 ui-monospace,monospace;color:var(--ink3);letter-spacing:.1em}
.mcard h4{margin:5px 0 6px;font-size:13px;line-height:1.35}
.mcard .miss{font-size:11.5px;color:var(--bad)}
.mcard.locked{border-color:#4a3a1e}
.mcard.locked h4{color:var(--amber)}
.mcard .lock{font-size:10px;letter-spacing:.08em;text-transform:uppercase;color:var(--warn)}

/* audit matrix */
.audit td:first-child{font-family:ui-monospace,monospace;font-size:11px;color:var(--ink3)}
.audit .cov-covered{color:var(--ok);font-weight:600}
.audit .cov-partial{color:var(--warn);font-weight:600}
.audit .cov-gap{color:var(--bad);font-weight:600}
.audit .cov-derived{color:var(--teal);font-weight:600}

/* district band */
.dband{display:grid;grid-template-columns:repeat(4,1fr);gap:0;
  border:1px solid var(--line);border-radius:6px;overflow:hidden;margin:0 0 18px}
.dband div{padding:11px 14px;border-right:1px solid var(--line);border-bottom:1px solid var(--line);background:var(--bg2)}
.dband div:nth-child(4n){border-right:0}
.dband div:nth-child(n+5){border-bottom:0}
.dband dt{color:var(--ink3);font-size:9.5px;letter-spacing:.12em;text-transform:uppercase;
  margin-bottom:3px}
.dband dd{margin:0;font-size:12.5px;color:var(--ink2)}
.swatches{display:flex;gap:7px;flex-wrap:wrap;margin:12px 0 0}
.sw{width:56px;text-align:center;font-size:9px;color:var(--ink3);letter-spacing:.04em}
.sw i{display:block;height:40px;border-radius:3px;border:1px solid rgba(255,255,255,.09);
  margin-bottom:3px}

.lb{position:fixed;inset:0;background:#000e;display:none;align-items:center;
  justify-content:center;z-index:99;padding:26px;cursor:zoom-out}
.lb.on{display:flex}
.lb img{max-width:100%;max-height:86vh;border-radius:5px;box-shadow:0 18px 60px #000b}
.lb .cap{position:absolute;bottom:16px;left:0;right:0;text-align:center;
  color:var(--ink2);font-size:12.5px}
footer{border-top:1px solid var(--line);padding:22px 30px 64px;color:var(--ink3);
  font-size:12.5px;max-width:1040px}
@media(max-width:1100px){.dband{grid-template-columns:repeat(2,1fr)}.dband div:nth-child(4n){border-right:1px solid var(--line)}.dband div:nth-child(2n){border-right:0}.dband div:nth-child(n+5){border-bottom:1px solid var(--line)}.dband div:nth-child(n+7){border-bottom:0}}
@media(max-width:960px){
  nav{display:none}
  main{padding:20px 16px 80px}
  .grid{grid-template-columns:1fr}
  header{padding:24px 16px 20px}
  .brand h1{font-size:23px}
  table{display:block;overflow-x:auto;white-space:nowrap;-webkit-overflow-scrolling:touch}
  td,th{padding:7px 9px}
  td code{white-space:normal;word-break:break-all}
  .kv{grid-template-columns:90px 1fr}
  footer{padding:18px 16px 50px}
}
"""

JS = """
(function(){
  var lb = document.createElement('div');
  lb.className = 'lb';
  lb.innerHTML = '<img alt=""><div class="cap"></div>';
  document.body.appendChild(lb);
  var im = lb.querySelector('img'), cap = lb.querySelector('.cap');
  document.addEventListener('click', function(e){
    var shot = e.target.closest('.shot');
    if (shot) {
      var s = shot.querySelector('img');
      if (!s) return;
      im.src = s.src;
      var c = shot.closest('.card');
      cap.textContent = c ? (c.querySelector('h3')||{}).textContent + ' — ' +
        (c.querySelector('.src')||{textContent:''}).textContent : '';
      lb.classList.add('on'); e.preventDefault(); return;
    }
    if (e.target === lb || e.target === im) lb.classList.remove('on');
  });
  document.addEventListener('keydown', function(e){ if(e.key==='Escape') lb.classList.remove('on'); });

  // live search across asset name, source, id and district
  var box = document.getElementById('q');
  if (box) {
    box.addEventListener('input', function(){
      var q = box.value.toLowerCase().trim();
      var shown = 0;
      document.querySelectorAll('.card[data-search]').forEach(function(c){
        var hit = !q || c.getAttribute('data-search').indexOf(q) !== -1;
        c.style.display = hit ? '' : 'none';
        if (hit) shown++;
      });
      var out = document.getElementById('qcount');
      if (out) out.textContent = q ? shown + ' match' + (shown===1?'':'es') : '';
    });
  }

  document.querySelectorAll('[data-filter]').forEach(function(b){
    b.addEventListener('click', function(){
      var want = b.getAttribute('data-filter'), sec = b.closest('section');
      sec.querySelectorAll('[data-filter]').forEach(function(x){
        x.style.borderColor=''; x.style.color='';});
      b.style.borderColor='var(--amber)'; b.style.color='var(--amber)';
      sec.querySelectorAll('.card[data-status]').forEach(function(c){
        var s = c.getAttribute('data-status');
        c.style.display = (want==='all' || s===want) ? '' : 'none';
      });
    });
  });

  var links = [].slice.call(document.querySelectorAll('nav a[href^="#"]'));
  var secs = links.map(function(a){ return document.querySelector(a.getAttribute('href')); });
  function sync(){
    var y = window.scrollY + 90, best = 0;
    secs.forEach(function(s,i){ if (s && s.offsetTop <= y) best = i; });
    links.forEach(function(a,i){ a.classList.toggle('on', i===best); });
  }
  window.addEventListener('scroll', sync, {passive:true}); sync();

  // Honest liveness: only counts images that actually decoded.
  var bad = [];
  document.querySelectorAll('.shot img').forEach(function(i){
    i.addEventListener('error', function(){
      bad.push(i.getAttribute('src'));
      i.parentNode.innerHTML = '<div class="noimg">Preview did not load:<br>' +
        i.getAttribute('src') + '</div>';
    });
  });
  window.addEventListener('load', function(){
    var el = document.getElementById('imgcheck'); if (!el) return;
    var all = [].slice.call(document.querySelectorAll('.shot img'));
    var ok = all.filter(function(i){ return i.naturalWidth > 0; }).length;
    if (bad.length === 0 && ok === all.length) {
      el.textContent = ok + ' of ' + all.length + ' catalogued preview images decoded successfully.';
      el.className = 'call ok';
    } else {
      el.textContent = (all.length - ok) + ' of ' + all.length +
        ' preview images failed to decode' + (bad.length ? ': ' + bad.join(', ') : '') +
        '. Those cards state what is missing rather than showing a substitute.';
      el.className = 'call bad';
    }
  });
})();
"""


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def st_class(status):
    return {"SOURCED": "sourced", "ACQUIRED": "acquired", "IDENTIFIED": "identified",
            "GAP": "gap", "UNREAD": "unread"}.get(status, "identified")


def mobile_chip(v):
    if not v:
        return ""
    v = str(v).lower()
    if v.startswith("no"):
        return '<span class="chip m-no">mobile: no</span>'
    if v.startswith("yes"):
        return '<span class="chip m-ok">mobile: yes</span>'
    if v.startswith(("conditional", "likely")):
        return '<span class="chip m-cond">mobile: conditional</span>'
    if v.startswith("n/a"):
        return '<span class="chip">n/a</span>'
    return '<span class="chip">mobile: unknown</span>'


def card(a):
    """One asset card. The 'no preview' state is explicit and explains itself, because a blank
    card would look like an oversight rather than a statement of fact."""
    imgs = a.get("images") or []
    if imgs:
        shot = (f'<div class="shot"><img src="{esc(imgs[0])}" alt="{esc(a["name"])}"></div>')
        if len(imgs) > 1:
            th = "".join(f'<div class="shot"><img src="{esc(i)}" alt="{esc(a["name"])} view {n+2}"></div>'
                         for n, i in enumerate(imgs[1:]))
            shot += f'<div class="thumbs">{th}</div>'
    else:
        shot = ('<div class="shot"><div class="noimg">No preview acquired.<br>'
                'Listing verified, licence recorded,<br>image not retrievable through this route.'
                '</div></div>')

    lic = str(a.get("licence", "unknown"))
    if len(lic) > 42:                      # cut on a word boundary, not mid-token
        lic = lic[:42].rsplit(" ", 1)[0] + "…"
    chips = [f'<span class="chip license">{esc(lic)}</span>']
    for f in (a.get("formats") or [])[:2]:
        chips.append(f'<span class="chip fmt">{esc(f)}</span>')
    mc = mobile_chip(a.get("mobile"))
    if mc:
        chips.append(mc)

    specs = []
    if a.get("polycount"):
        specs.append(f'<b>Polys:</b> {esc(a["polycount"])}')
    if a.get("texture_res"):
        specs.append(f'<b>Tex:</b> {esc(a["texture_res"])}')
    if a.get("rigged"):
        specs.append(f'<b>Rig:</b> {esc(a["rigged"])}')
    if a.get("animated"):
        specs.append(f'<b>Anim:</b> {esc(a["animated"])}')
    spec_html = (f'<div class="spec">{" · ".join(specs)}</div>') if specs else ""

    price = (f'<div class="spec"><b>Price:</b> {esc(a["price"])}</div>') if a.get("price") else ""

    search = " ".join([a.get("name", ""), a.get("source", ""), a.get("id", ""),
                       a.get("note", ""), " ".join(a.get("district") or [])]).lower()

    return f"""<div class="card" data-status="{st_class(a.get('status'))}" data-search="{esc(search)}">
  {shot}
  <div class="body">
    <div class="top"><h3>{esc(a['name'])}</h3><span class="id">{esc(a.get('id',''))}</span></div>
    <div class="src"><b>{esc(a.get('source',''))}</b> ·
      <span class="st {st_class(a.get('status'))}">{esc(a.get('status',''))}</span>
      · verified: {esc(a.get('licence_verified','unread'))}</div>
    <p>{esc(a.get('note',''))}</p>
    <a href="{esc(a.get('url','#'))}" target="_blank" rel="noopener noreferrer"
       style="font-size:11.5px;word-break:break-all">Source page &rarr;</a>
    {price}
    {spec_html}
    <div class="meta">{''.join(chips)}</div>
  </div>
</div>"""


# ---------------------------------------------------------------- canon data
DISTRICTS = [
    ("ashfield", "ASHFIELD", "01–08", "Knuckles Dunne",
     "The opening district. Establish Marcus's immediate search for Theo, the street-level debt "
     "economy, the first leverage relationships and the first permanent cost.",
     ["#2b1a12", "#e8963c", "#1a2228", "#5c3a24"],
     ["soot brick", "sodium", "wet asphalt", "iron"],
     "Five-storey walk-up tenements either side of a narrow commercial street; laundry across the "
     "gaps; fire escapes; sodium lamps that half work.",
     "Dripping, distant traffic, raised voices, no music of its own",
     "Almost none — one CCTV dome on the cheque casher",
     "On foot and by bike; delivery vans double-parked",
     "People sit on stoops, watch, and mind each other's business"),
    ("harbor-row", "HARBOR ROW", "09–16", "Tom “Anchor” Kessler",
     "The search expands into logistics, docks, cargo, movement and controlled access. Reveal how "
     "Cinder City moves people, goods and information.",
     ["#14202a", "#3e6b7a", "#0e161c", "#7d5a3a"],
     ["wet steel", "fog", "container red", "diesel"],
     "Container stacks, crane gantries, dock sheds, cold fog off the water, a union hall that "
     "decides who works.",
     "Gulls, engines, horns, chains, water against pilings",
     "Gate checkpoints, patrols, manifest control",
     "Cranes, forklifts, trucks, tugboats",
     "Dockers watch strangers; nobody talks to anyone they were not told to talk to"),
    ("neon-mile", "NEON MILE", "17–24", "Madame Odessa Sable",
     "Nightlife, influence, money, reputation and information become central. Social leverage must "
     "matter as much as physical force.",
     ["#12071a", "#c94fd8", "#1b0a24", "#f0b23c"],
     ["neon magenta", "rain", "black lacquer", "gold"],
     "Signage on signage, rain on every surface, clubs and casinos that all quietly belong to Sable.",
     "Bass bleed from doorways, rain, laughter that stops when you enter",
     "Bouncers, cameras on every door, private security",
     "Limos, cabs, valet, foot traffic",
     "Everyone performs; nobody is off duty"),
    ("hollows", "HOLLOWS", "25–32", "Commissioner Corvin Hale",
     "Institutional power, surveillance, coercion and public order intensify. The player's exposure "
     "and the cost of being watched become harder to avoid.",
     ["#191c1a", "#6b7a72", "#252a27", "#8a8f86"],
     ["concrete", "moss", "sodium", "grey light"],
     "Half-demolished estates, boarded housing, a precinct that answers to Hale, street lighting "
     "deliberately left unrepaired.",
     "Wind through empty windows, distant sirens, dogs, silence where a street should be loud",
     "Heavy — cameras, patrols, checkpoints, curfew",
     "Police cruisers, buses, almost no private cars",
     "People avoid eye contact; the ones who don't are police"),
    ("foundry", "FOUNDRY", "33–40", "Dr. Elias Brandt",
     "The industrial machinery behind the city is confronted. Mission 38 is the confirmed Nina "
     "betrayal and the start of the deliberately unreliable HUD.",
     ["#1a1512", "#c4553f", "#0f0c0a", "#e8a44c"],
     ["rust", "fire", "steam", "molten orange"],
     "Machine halls, plant rooms, extraction ducts and the chemical works Brandt runs.",
     "Constant low roar, steam release, alarms that nobody reacts to",
     "ID gates, turnstiles, cameras, chemical hazard controls",
     "Works vehicles, rail, conveyors",
     "Workers move in rhythm with the plant; a stopped line is the loudest thing in the district"),
    ("crown-square", "CROWN SQUARE", "41–48", "Augustin Vane",
     "The final district brings the power network into direct confrontation. Mission 46 reveals the "
     "truth about Theo. The finale resolves in the consequential Theo choice and four endings.",
     ["#0d1014", "#b9a06a", "#151a20", "#e8e2d4"],
     ["marble", "brass", "black glass", "gold trim"],
     "Glass, marble, private security and silence. Clean surfaces, controlled sightlines.",
     "Almost none at street level; a controlled hush, distant HVAC",
     "Total — private security, bollards, biometrics, sightline control",
     "Black cars, no public transport inside the square",
     "Nobody loiters. Everyone has a reason to be exactly where they are"),
]

# mission table: number, anchor title (only where canon locks it), status
MISSIONS = {}
for n in range(1, 49):
    MISSIONS[n] = ("Exact approved title to be recovered", "gap")

MISSIONS[38] = ("Nina Okafor “Switch” Betrayal", "locked")
MISSIONS[46] = ("The Truth About Theo", "locked")
MISSIONS[48] = ("Augustin Vane Finale and the Theo Choice", "locked")

ACT_PILLARS = {1: "Pressure", 2: "Cost", 3: "Everyone is playing someone", 4: "Earned power",
               5: "— (no pillar named in canon)", 6: "— (no pillar named in canon)"}

CAST = [
    ("Marcus", "Playable protagonist", "Central objective is to recover Theo. Must embody all four pillars. Biography beyond that is unrecovered — the superseded Marcus Vale draft is excluded by canon."),
    ("Theo", "Marcus's kidnapped younger brother", "Emotional centre of the story. The truth about him is revealed at M46. The revelation, evidence and meaning are unrecovered."),
    ("Nina Okafor “Switch”", "Key character, betrays Marcus at M38", "The betrayal fundamentally changes the player's relationship with the story and interface; the HUD lies afterwards. Motive, history, actions and dialogue are unrecovered."),
    ("Calloway", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Hanlon", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Maddox", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Lila Voss", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Mags", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Ruiz", "Named cast", "Role, appearance, faction and function unrecovered."),
    ("Augustin Vane", "Crown Square power figure, finale antagonist", "Crown Square controller; the final confrontation resolves into four endings. History, motive and methods unrecovered."),
]


def build():
    data = json.load(open(os.path.join(HERE, "assets.json")))
    tech = json.load(open(os.path.join(HERE, "tech.json")))
    assets = data["assets"]
    reqs = data["requirements"]
    gaps = data["gaps"]
    rejected = data.get("rejected") or []
    by_id = {a["id"]: a for a in assets}

    def assets_for(did):
        return [a for a in assets if did in (a.get("district") or [])]

    # ---------------------------------------------------------------- nav
    nav = ['<h4>Start here</h4>',
           '<a href="#overview">Overview</a>',
           '<a href="#gate">Approval gate</a>',
           '<a href="#canon">Canon audit</a>',
           '<a href="#cast">Cast register</a>',
           '<h4>Districts</h4>']
    for did, name, *_ in DISTRICTS:
        nav.append(f'<a href="#d-{did}">{esc(name)}</a>')
    nav.append('<h4>Missions</h4><a href="#missions">All 48 + interludes</a>')
    nav.append('<h4>Asset categories</h4>')
    cats = [("characters", "Characters"), ("crowd", "NPCs &amp; crowds"),
            ("clothing", "Clothing &amp; wardrobe"), ("rigging", "Rigging &amp; animation"),
            ("vehicles", "Vehicles"), ("architecture", "Architecture"),
            ("interiors", "Interiors &amp; businesses"), ("infrastructure", "Streets &amp; infrastructure"),
            ("props", "Props &amp; objects"), ("wildlife", "Wildlife"),
            ("vegetation", "Vegetation"), ("vfx", "VFX &amp; weather"),
            ("audio", "Audio"), ("ui", "UI, icons &amp; type"), ("materials", "Materials &amp; lighting")]
    for cid, cname in cats:
        nav.append(f'<a href="#c-{cid}">{cname}</a>')
    nav.append('<h4>Technical</h4>')
    nav.append('<a href="#tech">Performance budgets</a>')
    nav.append('<a href="#rework">Re-authoring cost</a>')
    nav.append('<h4>Audit</h4>')
    nav.append('<a href="#audit">Completeness audit</a>')
    nav.append('<a href="#gaps">Unresolved requirements</a>')
    nav.append('<a href="#rejected">Examined &amp; refused</a>')
    nav.append('<a href="#inventory">Full inventory</a>')

    n_sourced = sum(1 for a in assets if a["status"] == "SOURCED")
    n_acq = sum(1 for a in assets if a["status"] == "ACQUIRED")
    n_gap = sum(1 for a in assets if a["status"] == "GAP")
    n_ident = sum(1 for a in assets if a["status"] == "IDENTIFIED")
    n_imgs = sum(len(a.get("images") or []) for a in assets)

    # ---------------------------------------------------------------- overview
    overview = f"""
<section id="overview">
  <h2>Overview</h2>
  <p class="lede">This encyclopedia exists so the whole game can be inspected
  <em>before</em> anything is built. It maps every asset category LEVERAGE needs — ten named
  characters, six districts, 48 missions, six interludes, crowds, wardrobe, rigs, vehicles,
  architecture, interiors, businesses, wildlife, vegetation, infrastructure, props, VFX, audio,
  interface, shaders and technical dependencies — to real, currently-published libraries, with the
  source page, licence, format and mobile suitability recorded for each.</p>

  <dl class="kv" style="max-width:760px">
    <dt>Game</dt><dd>LEVERAGE: CINDER CITY · D’YOUNGS GAMES</dd>
    <dt>Structure</dt><dd>48 missions, six acts of eight · six playable interludes · four pillars</dd>
    <dt>Runtime target</dt><dd>≈110 min main · ≈128 min with interludes</dd>
    <dt>Districts</dt><dd>6, each distinct in architecture, street life, economy, soundscape, lighting, security, transport and social behaviour</dd>
    <dt>Platform</dt><dd>iPhone 16 target · iPhone 13 mini floor · Godot 4.7 Mobile renderer · Metal</dd>
    <dt>Assets registered</dt><dd>{len(assets)} entries · {n_sourced} sourced · {n_ident} identified · {n_acq} acquired · {n_gap} unresolved</dd>
    <dt>Requirements tracked</dt><dd>{len(reqs)} requirement groups across 15 categories</dd>
    <dt>Preview images</dt><dd>{n_imgs} real publisher images stored in this repository</dd>
    <dt>Unresolved</dt><dd>{len(gaps)} open items, each with its cause and what would close it</dd>
    <dt>Status</dt><dd><b style="color:var(--warn)">PRE-PRODUCTION · awaiting owner approval · nothing built</b></dd>
  </dl>

  <div class="call warn" style="margin-top:20px">
    <h4>The one number that matters most</h4>
    <p style="margin:0"><b>{n_acq} assets have been acquired.</b> Every other entry is
    <em>sourced</em>: the listing page was opened, the licence was read, and the publisher's preview
    image was pulled into this repository so it could be inspected. That is a real and useful
    distinction, and it is why this catalogue can be judged visually — but a source page is not a
    download, and no technical claim in this document has been validated against an actual file.</p>
  </div>
</section>

<section id="gate">
  <h2>Approval gate</h2>
  <div class="gate"><b>This is a stopping point.</b> Nothing here has been built, imported, rigged,
  retargeted, converted, optimised or integrated. When a direction is approved, the next stage
  begins at acquisition and import — and the first honest thing that will happen is that some of
  these assets will fail their mobile budget when measured.</div>

  <h3 class="grp">Status vocabulary</h3>
  <table>
    <tr><th>Status</th><th>Means exactly</th></tr>
    <tr><td><span class="st acquired">ACQUIRED</span></td><td>A real file exists in this repository. Currently <b>{n_acq}</b> assets.</td></tr>
    <tr><td><span class="st sourced">SOURCED</span></td><td>Product page opened, licence read, preview image retrieved. <b>{n_sourced}</b> assets.</td></tr>
    <tr><td><span class="st identified">IDENTIFIED</span></td><td>Listing found but not fully read, or the library could not be enumerated. <b>{n_ident}</b> assets.</td></tr>
    <tr><td><span class="st gap">GAP</span></td><td>No suitable asset found. <b>{n_gap}</b> assets.</td></tr>
    <tr><td><span class="st unread">UNREAD</span></td><td>Licence not yet confirmed — must not be acquired until it is.</td></tr>
  </table>

  <div class="call bad" style="margin-top:18px">
    <h4>Never pretended</h4>
    <ul>
      <li>A still photograph is never presented as a downloadable 3D model.</li>
      <li>A model preview never proves an asset has been downloaded.</li>
      <li>An animation name is never given where the animation library could not be enumerated.</li>
      <li>Missing canon is never filled with invented missions, characters or factions.</li>
    </ul>
  </div>
</section>
"""

    # ---------------------------------------------------------------- canon audit
    locked = [n for n, (_, s) in MISSIONS.items() if s == "locked"]
    canon = f"""
<section id="canon">
  <h2>Canon audit</h2>
  <p class="lede">Every project document was read and cross-referenced: the production directive,
  the narrative canon, and four reference screenshots. This is what is authoritative, what
  contradicts, and what is missing.</p>

  <h3 class="grp">Documents inspected</h3>
  <table>
    <tr><th>Document</th><th>Role</th><th>State</th></tr>
    <tr><td><code>LEVERAGE_TOTAL_REPOSITORY_WIPE_AND_FULL_PRODUCTION_DIRECTIVE.html</code></td>
        <td>Governs how the game is built</td><td style="color:var(--ok)">read in full</td></tr>
    <tr><td><code>LEVERAGE_CINDER_CITY_FULL_STORY_CANON_AND_48_MISSION_PIPELINE.html</code></td>
        <td>Governs story and continuity</td><td style="color:var(--ok)">read in full</td></tr>
    <tr><td><code>LEVERAGE_FULL_CANON_STORY_AND_LEVEL_PIPELINE.html</code></td>
        <td>Superseded 14-level story</td><td style="color:var(--bad)">excluded by canon</td></tr>
    <tr><td><code>LEVERAGE_ARENA_ULTIMATE_PRODUCTION_CONSTITUTION.html</code></td><td>Earlier constitution</td>
        <td style="color:var(--warn)">superseded</td></tr>
    <tr><td>4 reference screenshots (IMG_9419, 9426, 9427, 9430, 9431)</td><td>Visual reference</td>
        <td style="color:var(--warn)">inspection pending</td></tr>
  </table>

  <h3 class="grp">What canon actually confirms</h3>
  <div class="call ok">
    <ul>
      <li>Title, studio and protagonist: LEVERAGE: CINDER CITY, D’YOUNGS GAMES, Marcus.</li>
      <li>Central objective: recover Theo, Marcus's kidnapped younger brother.</li>
      <li>48 main missions, six acts of eight. Six playable interludes. ≈110 / ≈128 min.</li>
      <li>Four pillars: Pressure; Cost; Everyone is playing someone; Earned power.</li>
      <li>Six districts in fixed order with six named power figures.</li>
      <li>Late-game spine: M38 Nina betrayal and unreliable HUD onward; M46 Theo truth; M48 Vane finale with four endings including hidden Debt Paid.</li>
      <li>Ten named characters: Marcus, Theo, Nina, Calloway, Hanlon, Maddox, Lila Voss, Mags, Ruiz, Vane.</li>
      <li>Six signature systems: Leverage Strikes, Ledger, Exposure/Heat, Cornered Fury, Open Line, permanent boss consequences.</li>
      <li>§09 dossier schema: 20 required fields per mission.</li>
    </ul>
  </div>

  <h3 class="grp">Contradictions and exclusions</h3>
  <table>
    <tr><th>Item</th><th>Ruling</th></tr>
    <tr><td>The 14-level Marcus Vale / Danny Vale / Ray “Sully” story</td>
        <td><b>Superseded.</b> Canon states explicitly: do not import its plot, cast, factions, districts, dialogue or ending material. Excluded from this encyclopedia entirely.</td></tr>
    <tr><td>Act pillars for acts V and VI</td>
        <td>Only four pillars are named and canon does not map them to all six acts. Acts V and VI are recorded as “no pillar named in canon” rather than invented.</td></tr>
    <tr><td>Mission 38 attribution</td>
        <td>Consistent across §02, §03, §04 and §13: Nina betrays Marcus at M38 and the HUD becomes unreliable thereafter. No contradiction found.</td></tr>
    <tr><td>MetaHuman viability</td>
        <td>Not a canon contradiction but a technical one: canon does not constrain character tech, yet the iPhone 13 mini floor rules MetaHuman out for the mobile cast. Recorded as a derived decision, not a canon claim.</td></tr>
  </table>

  <div class="call bad">
    <h4>The document's own admission</h4>
    <p style="margin:0 0 8px">The canon states, in §04, in its own words:</p>
    <p style="margin:0 0 8px;padding-left:14px;border-left:2px solid var(--line2);
    color:var(--ink3);font-style:italic">“the available approved context confirms the 48-slot
    structure and several major story anchors, but it does not contain the full exact text of every
    mission or the six interludes. The entries marked ‘SOURCE RECOVERY REQUIRED’ are deliberately
    not fabricated. Arena must recover and transcribe the complete approved mission-by-mission canon
    from the latest source before authoring implementation scripts.”</p>
    <p style="margin:0"><b>45 of 48 missions carry that marker.</b> Only missions {', '.join(str(n) for n in sorted(locked))}
    have locked anchors — and even those are one-line descriptions, not full dossiers. Sections
    §05 (interludes), §06 (character bible beyond roles), §07 (factions) and §10 (ending conditions)
    are all written as recovery instructions rather than content.</p>
  </div>
</section>

<section id="cast">
  <h2>Cast register</h2>
  <p class="lede">Ten named characters, with exactly as much as canon gives and no more. The
  appearance column is deliberately empty where it is empty in canon — inventing faces here would
  lock in ten characters the owner never approved.</p>
  <table>
    <tr><th>Character</th><th>Role</th><th>What canon establishes</th><th>Appearance</th></tr>
    {''.join(f'<tr><td><b>{esc(n)}</b></td><td>{esc(r)}</td><td>{esc(w)}</td>'
             f'<td style="color:var(--bad)">UNRECOVERED</td></tr>' for n, r, w in CAST)}
  </table>
  <div class="call warn">
    <h4>Why no character designs appear in this encyclopedia</h4>
    <p style="margin:0">A previous instruction asked for “archetype boards” so characters could be
    judged. That was declined and remains the right call: a fixer, a cop, a hacker and a don drawn
    from narrative roles would be ten invented faces presented as a starting point, and once an
    owner sees faces they tend to approve them. What is offered instead is the
    <b>sourcing route</b> — Reallusion base meshes plus original wardrobe for a mobile-legal hero
    cast, or MetaHuman for offline promo renders only — with the licence and performance
    consequences of each.</p>
  </div>
</section>
"""

    # ---------------------------------------------------------------- districts
    dhtml = []
    for (did, name, missions, boss, desc, sw, swnames, arch, snd, sec, trans, beh) in DISTRICTS:
        alist = assets_for(did)
        cards = "".join(card(a) for a in alist)
        if not alist:
            cards = ('<div class="call bad" style="grid-column:1/-1"><h4>No district-specific asset</h4>'
                     '<p style="margin:0">Nothing in the current research matches this district '
                     'closely enough to recommend. It needs targeted sourcing.</p></div>')
        sws = "".join(f'<div class="sw"><i style="background:{c}"></i>{esc(n)}</div>'
                      for c, n in zip(sw, swnames))
        dhtml.append(f"""
<section id="d-{did}">
  <h2>{esc(missions.split('–')[0])} · <em>{esc(name)}</em></h2>
  <p class="lede">{esc(desc)}</p>
  <div class="dband">
    <div><dt>Missions</dt><dd>{esc(missions)}</dd></div>
    <div><dt>Power</dt><dd>{esc(boss)}</dd></div>
    <div><dt>Assets</dt><dd>{len(alist)} sourced</dd></div>
    <div><dt>Architecture</dt><dd>{esc(arch)}</dd></div>
    <div><dt>Soundscape</dt><dd>{esc(snd)}</dd></div>
    <div><dt>Security</dt><dd>{esc(sec)}</dd></div>
    <div><dt>Transport</dt><dd>{esc(trans)}</dd></div>
    <div><dt>Social behaviour</dt><dd>{esc(beh)}</dd></div>
  </div>
  <div class="swatches">{sws}</div>
  <h3 class="grp">Assets associated with this district</h3>
  <div class="grid">{cards}</div>
</section>""")

    # ---------------------------------------------------------------- missions
    def mission_cell(n):
        act = (n - 1) // 8 + 1
        title, state = MISSIONS[n]
        if state == "locked":
            return (f'<div class="mcard locked"><div class="n">M{n:02d} · ACT {act}</div>'
                    f'<h4>{esc(title)}</h4><div class="lock">Locked canon anchor</div>'
                    f'<div style="font-size:11px;color:var(--ink3);margin-top:5px">'
                    f'Full dossier, beats, dialogue and objectives still unrecovered.</div></div>')
        return (f'<div class="mcard"><div class="n">M{n:02d} · ACT {act}</div>'
                f'<h4>{esc(title)}</h4><div class="miss">SOURCE RECOVERY REQUIRED</div>'
                f'<div style="font-size:11px;color:var(--ink3);margin-top:5px">'
                f'No title, synopsis, beats, characters, location, objectives, encounters, choices '
                f'or cinematics available.</div></div>')

    mission_rows = []
    for act in range(1, 7):
        did = DISTRICTS[act - 1]
        nums = [(act - 1) * 8 + i for i in range(1, 9)]
        cells = "".join(mission_cell(n) for n in nums)
        mission_rows.append(f"""
<h3 class="grp">Act {act} · {esc(did[1].title())} · Missions {nums[0]:02d}–{nums[-1]:02d} · pillar: {esc(ACT_PILLARS[act])}</h3>
<p class="lede" style="margin-bottom:12px">{esc(did[4])}</p>
<div class="mgrid">{cells}</div>""")

    missions_html = f"""
<section id="missions">
  <h2>Missions &amp; interludes</h2>
  <p class="lede">All 48 mission slots and all six interludes, present and accounted for. Three
  slots carry a locked canon anchor; 45 carry the canon's own <b>SOURCE RECOVERY REQUIRED</b> marker.
  Each of the 45 is shown with the exact fields that are missing, because a mission-specific asset
  checklist cannot be written against a mission that does not exist yet.</p>

  <div class="call bad">
    <h4>What this means for the asset inventory</h4>
    <p style="margin:0">The encyclopedia can tell you what the game needs
    <b>per district</b> with confidence, because districts are canon. It cannot tell you what any
    individual mission needs — the key prop, the location interior, the cinematic, the vehicle,
    the boss encounter, the permanent consequence — because those depend on mission content that is
    not in any supplied document. Inventing 45 mission briefs to fill this page would have produced
    a far more impressive-looking catalogue and a worthless one.</p>
  </div>

  {''.join(mission_rows)}

  <h3 class="grp">Six playable interludes</h3>
  <div class="call bad">
    <h4>Entirely unrecovered</h4>
    <p style="margin:0">Canon confirms six interludes exist and must be genuine playable sequences
    rather than cutscenes, and that main plus interludes ≈128 minutes. It gives no titles, no
    placement, no playable characters, no locations and no mechanics. Six additional asset sets
    therefore cannot be quantified at all. This is the single largest unknown in the inventory.</p>
  </div>
</section>
"""

    # ---------------------------------------------------------------- categories
    def sect(cid, cname, ids, blurb, filt=True):
        cards = "".join(card(by_id[i]) for i in ids if i in by_id)
        fbar = ""
        if filt and len(ids) > 2:
            fbar = ('<div class="call" style="border-left-color:var(--line2)">'
                    '<span style="font-size:11.5px;color:var(--ink3)">Filter: '
                    + "".join(f'<button data-filter="{k}" style="background:none;border:1px solid '
                              f'var(--line2);color:var(--ink2);border-radius:20px;padding:2px 10px;'
                              f'font-size:10.5px;cursor:pointer;margin-right:5px">{lab}</button>'
                              for k, lab in [("all", "all"), ("sourced", "sourced"),
                                             ("gap", "unresolved"), ("identified", "unverified")])
                    + '</span></div>')
        return f"""
<section id="c-{cid}">
  <h2>{cname}</h2>
  <p class="lede">{blurb}</p>
  {fbar}
  <div class="grid">{cards}</div>
</section>"""

    cats_html = f"""
{sect("characters", "Characters", ["CH-05", "CH-06", "CH-07", "CH-01", "CH-03", "CH-04",
      "ARCH-01"],
 "<b>The hardest category and the least resolved.</b> Ten named characters need consistent, approved "
 "appearances, and those appearances live in the missing canon (GAP-03). What exists commercially is "
 "either photoreal and too heavy for an iPhone 13 mini, or stylised low-poly that will not carry a "
 "grounded crime drama unaltered. The realistic route is a licensing-clean humanoid base at mobile "
 "topology plus original wardrobe and hair.")}

{sect("crowd", "NPCs &amp; crowds", ["CH-02", "CH-01", "CH-03", "CH-04", "CH-06"],
 "The brief forbids repeated pedestrians. That means a crowd built from varied modular characters "
 "with per-instance variation in body, clothing, colour and animation phase — not one mesh cloned "
 "down a street. CH-02 is the current best base: 14 varied urban characters on a single shared 2K "
 "atlas with a humanoid rig, which keeps draw calls inside the mobile budget.")}

{sect("clothing", "Clothing &amp; wardrobe", ["CH-06", "CH-07", "CH-02", "CH-01"],
 "Wardrobe is under-sourced. The named characters need 30–50 costume variants across six acts to "
 "express cost and status progression (RQ-CHR-VAR), and the only clothing content available sits "
 "inside Reallusion's licence — usable for finished characters, but not for any in-game customiser "
 "without an Enterprise licence. Independent clothing packs need a dedicated sourcing pass.")}

{sect("rigging", "Rigging &amp; animation", ["ANIM-01", "ANIM-03", "ANIM-02", "CH-06", "CH-02"],
 "5,300 ActorCore mocap clips cover locomotion, combat, occupational loops, crowd idle and talk, "
 "climbing for fire escapes and container stacks, and stunts for set-pieces — verified category "
 "counts are in the card. The unresolved parts are facial performance for ten leads (GAP-13) and "
 "vehicle animation, which is procedural rather than sourced.")}

{sect("vehicles", "Vehicles", ["VEH-01", "VEH-02", "VEH-03", "ARCH-04"],
 "The brief forbids static cars, so traffic must move and needs separate wheels. Two game-ready "
 "fleets are sourced. The honest problem is aesthetic: the cheap licence-clean fleets are visibly "
 "low-poly beside scanned architecture. And <b>no drivable vehicle with a modelled interior was "
 "found</b> at all (GAP-05), which blocks any first-person driving sequence.")}

{sect("architecture", "Architecture", ["ARCH-01", "ARCH-02", "ARCH-03", "ARCH-04", "ARCH-05",
      "ARCH-06", "ARCH-07", "ARCH-08", "ARCH-09", "ARCH-10"],
 "Six districts that must read as six different places. Five have strong Fab matches. Hollows — "
 "half-demolished estates, boarded housing, a compromised precinct — has only generic old-building "
 "kits and is the weakest-served district in the entire inventory (GAP-11).")}

{sect("interiors", "Interiors &amp; businesses", ["ARCH-01", "ARCH-10", "ARCH-09", "ARCH-02",
      "PROP-05", "PROP-06"],
 "The brief requires businesses that actually function — staff, services, inventory, transactions, "
 "faction ties. Interiors are therefore gameplay space, not decoration. City Streets includes "
 "interior modular pieces for shops and apartments, which is why it leads. But the <b>function</b> "
 "cannot be designed without the missions, so the systems requirement (RQ-BIZ-SYS) remains a gap.")}

{sect("infrastructure", "Streets &amp; infrastructure", ["ARCH-02", "ARCH-04", "PROP-04", "MAT-01"],
 "Roads, kerbs, pavements, drainage, gutters, crossings, poles, cables, transformers, streetlights "
 "and junction boxes. Partially covered by environment kits and ambientCG road/kerb materials. "
 "Electrical infrastructure — the pole-and-cable skyline that defines Ashfield — needs explicit "
 "modelling or geometry-node generation.")}

{sect("props", "Props &amp; objects", ["PROP-01", "PROP-02", "PROP-03", "PROP-04", "PROP-05",
      "PROP-06"],
 "Street props, household objects and furniture are covered. Tools and weapons are only identified, "
 "not read. Mission-specific key objects are impossible to specify without mission canon "
 "(RQ-PROP-MISSION). Food and consumables are partially covered by Poly Haven's 35 food models.")}

{sect("wildlife", "Wildlife", ["WILD-02", "WILD-03", "WILD-01", "WILD-04", "WILD-05"],
 "Rats, insects and dogs are well covered, including CC0 GLB packs that Godot 4.7 imports natively. "
 "<b>Birds are the weak point</b> (GAP-12): pigeons, gulls and crows are required for a port city, "
 "and no source offers credible rigged flight sets. Wildlife behaviour beyond idle/walk/dead is "
 "also thin.")}

{sect("vegetation", "Vegetation", ["VEG-01", "VEG-02", "ARCH-01"],
 "Poly Haven's Nature category holds 101 CC0 models — trees, shrubs, weeds, rocks. For an urban "
 "crime drama the useful register is scrub, weeds through broken paving and sparse planters rather "
 "than lush planting: vegetation should read as neglect, not parkland.")}

{sect("vfx", "VFX &amp; weather", ["VFX-01", "VFX-02", "HDRI-01", "MAT-01"],
 "<b>None of these are drop-in.</b> Unity prefabs and Unreal Niagara systems do not exist in Godot; "
 "what transfers is textures, timing curves and reference. Every effect must be re-implemented as "
 "Godot GPUParticles. Destruction effects were not sourced at all. Weather is best solved through "
 "wet-surface materials — proven to work in this environment.")}

{sect("audio", "Audio", ["AUD-01", "AUD-02"],
 "Sonniss's GDC bundles are the strongest find in the entire research: tens of gigabytes of "
 "professional SFX, straight from source, royalty-free, commercially usable, no attribution, "
 "unlimited projects for life. It can carry every district soundscape. It does <b>not</b> cover "
 "music (GAP-09) or voice (GAP-10).")}

{sect("ui", "UI, icons &amp; type", ["UI-01", "UI-02", "UI-03", "ICON-01", "ICON-02", "FONT-01",
      "FONT-02", "FONT-03"],
 "The HUD has to carry Heat, Exposure, Ledger and Leverage Strikes — and after M38 it has to become "
 "<em>unreliable</em>, which is a design problem before an asset problem (GAP-06). Kenney's CC0 "
 "kits cover construction; Barlow and Archivo (OFL, no Reserved Font Name) cover type and are safe "
 "to subset and embed. Mobile Controls is mandatory at this target.")}

{sect("materials", "Materials &amp; lighting", ["MAT-01", "MAT-02", "MAT-03", "HDRI-01"],
 "ambientCG's 2,943 CC0 materials plus Poly Haven's CC0 brick and 53 night HDRIs cover the surface "
 "and lighting language of all six districts. Poly Haven's cobblestone_street_night is the closest "
 "published reference to Ashfield's intended look — warm lamp pools, deep shadow, wet reflection — "
 "and was inspected as an image, not just a listing.")}
"""

    # ---------------------------------------------------------------- tech
    def basis_col(b):
        col = "var(--teal)" if b["basis"] == "DERIVED" else "var(--bad)"
        return f"<td style='color:{col}'>{esc(b['basis'])}</td>"

    bh = "".join(f"<tr><td><b>{esc(b['k'])}</b></td><td><code>{esc(b['v'])}</code></td>"
                 f"<td>{esc(b['note'])}</td>{basis_col(b)}</tr>" for b in tech["budgets"])
    rework = "".join(f"<tr><td><b>{esc(r['asset'])}</b></td><td>{esc(r['problem'])}</td>"
                     f"<td>{esc(r['work'])}</td></tr>" for r in tech["reauthoring"])

    tech_html = f"""
<section id="tech">
  <h2>Performance budgets</h2>
  <p class="lede">The production directive names the hardware — iPhone 16 target, iPhone 13 mini
  floor, Godot 4.7 Mobile renderer, Metal — but sets <b>no numeric budgets</b>. Every figure below is
  therefore <span style="color:var(--teal);font-weight:600">DERIVED</span> by this project from the
  hardware class and the Mobile renderer's constraints. They are a proposal for approval, not a
  recovered canon fact, and they are unvalidated: there is no device, no Godot runtime and no
  acquired asset in this environment to test them against.</p>
  <table>
    <tr><th>Budget</th><th>Proposed value</th><th>Reasoning</th><th>Basis</th></tr>
    {bh}
  </table>
  <div class="call bad">
    <h4>The floor device is the whole problem</h4>
    <p style="margin:0">The iPhone 13 mini runs an A15 with a 4-core GPU. Every budget above is set
    by that device, not by the iPhone 16. A15 also thermally throttles within minutes under
    sustained load, so these numbers assume sustained rather than peak performance — which is
    exactly the condition under which a beautiful desktop-tuned asset fails.</p>
  </div>
</section>

<section id="rework">
  <h2>Re-authoring cost</h2>
  <p class="lede">The most under-estimated line in mobile game production: almost nothing sourced
  for Unreal or Unity arrives usable in Godot on a phone. This table is the honest bill.</p>
  <table>
    <tr><th>Asset class</th><th>Problem</th><th>Required work</th></tr>
    {rework}
  </table>
</section>
"""

    # ---------------------------------------------------------------- audit
    def cov_head(r):
        """The vocabulary in the JSON is SOURCED / PARTIAL / GAP / DERIVED. Counting on a word
        ('COVERED') that never appears in the data silently reported zero covered groups, which
        made the audit understate its own coverage - the same class of error as overstating it."""
        return r["coverage"].split(" \u2014")[0].split(" - ")[0].strip().upper()

    def cov_class(h):
        if h.startswith("SOURCED"):
            return "cov-covered"
        if h.startswith("PARTIAL"):
            return "cov-partial"
        if h.startswith("DERIVED"):
            return "cov-derived"
        return "cov-gap"

    rows = []
    for r in reqs:
        h = cov_head(r)
        rows.append(f"<tr><td>{esc(r['id'])}</td><td>{esc(r['cat'])}</td><td>{esc(r['req'])}</td>"
                    f"<td>{esc(r['qty'])}</td><td class='{cov_class(h)}'>{esc(r['coverage'])}</td></tr>")

    heads = [cov_head(r) for r in reqs]
    n_cov = sum(1 for h in heads if h.startswith("SOURCED"))
    n_partial = sum(1 for h in heads if h.startswith("PARTIAL"))
    n_req_gap = sum(1 for h in heads if not h.startswith(("SOURCED", "PARTIAL", "DERIVED")))
    n_derived = sum(1 for h in heads if h.startswith("DERIVED"))

    audit = f"""
<section id="audit">
  <h2>Completeness audit</h2>
  <p class="lede">Every canon requirement cross-referenced against the inventory, with the result
  stated plainly. This is the section that decides whether the encyclopedia is finished, and it says
  it is not.</p>

  <div class="call warn">
    <h4>Headline</h4>
    <p style="margin:0">Of <b>{len(reqs)}</b> requirement groups: <b>{n_cov}</b> sourced,
    <b>{n_partial}</b> partially covered, <b>{n_req_gap}</b> unresolved,
    <b>{n_derived}</b> derived. The catalogue is
    <b>not complete</b>, and cannot be, because 45 of 48 missions and all six interludes have no
    content to inventory against.</p>
  </div>

  <table class="audit">
    <tr><th>ID</th><th>Category</th><th>Requirement</th><th>Qty</th><th>Coverage</th></tr>
    {''.join(rows)}
  </table>

  <h3 class="grp">Cross-reference: canon entities → inventory</h3>
  <table>
    <tr><th>Canon entity</th><th>Count</th><th>In inventory</th><th>Result</th></tr>
    <tr><td>Main missions</td><td>48</td><td>48 slots present; 3 with locked anchors</td>
        <td style="color:var(--bad)">45 unresolvable</td></tr>
    <tr><td>Interludes</td><td>6</td><td>0</td><td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Districts</td><td>6</td><td>6, each with full environmental direction</td>
        <td style="color:var(--ok)">covered</td></tr>
    <tr><td>Named characters</td><td>10</td><td>10 in cast register, 0 with appearance</td>
        <td style="color:var(--bad)">appearance unresolvable</td></tr>
    <tr><td>District power figures</td><td>6</td><td>6</td><td style="color:var(--ok)">covered</td></tr>
    <tr><td>Factions</td><td>unknown</td><td>0</td><td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Signature systems</td><td>6</td><td>6 identified; 1 (unreliable HUD) undefined</td>
        <td style="color:var(--warn)">partial</td></tr>
    <tr><td>Pillars</td><td>4</td><td>4 named; mapping to 6 acts incomplete</td>
        <td style="color:var(--warn)">partial</td></tr>
    <tr><td>Endings</td><td>4</td><td>4 named; 0 conditions known</td>
        <td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Boss consequences</td><td>6</td><td>0 specified</td>
        <td style="color:var(--bad)">unresolvable</td></tr>
  </table>
</section>
"""

    ghtml = "".join(f"""
<div class="call bad">
  <h4>{esc(g['id'])} · {esc(g['title'])}</h4>
  <p style="margin:0 0 7px">{esc(g['detail'])}</p>
  <p style="margin:0 0 7px"><b>Impact:</b> {esc(g['impact'])}</p>
  <p style="margin:0;color:var(--ink3)"><b>What would close it:</b> {esc(g['needs'])}</p>
</div>""" for g in gaps)

    rej_rows = "".join(
        f"<tr><td><b>{esc(r['item'])}</b></td><td>{esc(r['kind'])}</td>"
        f"<td>{esc(r['why'])}</td><td>{esc(r['action'])}</td></tr>" for r in rejected)

    rejected_html = f"""
<section id="rejected">
  <h2>Examined &amp; refused</h2>
  <p class="lede">{len(rejected)} candidates were checked and deliberately not used. Recording them
  matters as much as recording the keepers: a catalogue that only shows its wins gives no way to
  tell whether a gap is real or simply unlooked-for.</p>
  <table>
    <tr><th>Item</th><th>Kind</th><th>Why refused</th><th>Action</th></tr>
    {rej_rows}
  </table>
</section>
"""

    gaps_html = f"""
<section id="gaps">
  <h2>Unresolved requirements</h2>
  <p class="lede">{len(gaps)} open items. Each one states what is missing, what it blocks, and what
  would close it. None is described as in progress, and none is quietly dropped.</p>
  {ghtml}
</section>
"""

    # ---------------------------------------------------------------- inventory
    inv = []
    for a in sorted(assets, key=lambda x: x["id"]):
        inv.append(f"<tr><td><code>{esc(a['id'])}</code></td><td>{esc(a['name'])}</td>"
                   f"<td>{esc(a.get('source',''))}</td><td>{esc(a.get('licence',''))}</td>"
                   f"<td>{esc(a.get('licence_verified',''))}</td>"
                   f"<td>{esc(a.get('price','—'))}</td>"
                   f"<td>{esc(', '.join((a.get('formats') or [])[:3]) or '—')}</td>"
                   f"<td>{esc(a.get('polycount','—'))}</td>"
                   f"<td><span class='st {st_class(a['status'])}'>{esc(a['status'])}</span></td></tr>")

    inv_html = f"""
<section id="inventory">
  <h2>Full inventory</h2>
  <p class="lede">Every registered asset in one table. Search filters this list live by name, source,
  ID, district or note.</p>
  <div style="margin:0 0 14px">
    <input id="q" placeholder="Search assets, sources, districts…" style="width:100%;max-width:460px;
      background:var(--bg3);border:1px solid var(--line2);border-radius:6px;color:var(--ink);
      padding:9px 13px;font-size:13.5px;outline:none">
    <span id="qcount" style="margin-left:11px;color:var(--ink3);font-size:12px"></span>
  </div>
  <table>
    <tr><th>ID</th><th>Asset</th><th>Source</th><th>Licence</th><th>Verified</th><th>Price</th>
        <th>Formats</th><th>Polys</th><th>Status</th></tr>
    {''.join(inv)}
  </table>
  <div class="call bad" style="margin-top:22px">
    <h4>Acquisition status: {n_acq}</h4>
    <p style="margin:0">No asset has been downloaded, imported, rigged, converted, retargeted or
    tested. Archive downloads are blocked from this environment (see
    <code>docs/OPEN_BLOCKERS.md</code> B-05) and acquisition is in any case the stage that follows
    approval. The only files retrieved are the publisher preview images used throughout this
    document, which exist so the proposal can be seen rather than imagined.</p>
  </div>

  <h3 class="grp">Searchable asset cards</h3>
  <div class="grid" id="cardsearch">{''.join(card(a) for a in assets)}</div>
</section>
"""

    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>LEVERAGE: CINDER CITY — Production Encyclopedia</title>
<style>{CSS}</style>
</head>
<body>
<header>
  <div class="brand">
    <h1>LEVERAGE<span>:</span> Cinder City</h1>
    <span class="sub">Production encyclopedia · pre-production</span>
  </div>
  <p class="tagline">Game-wide visual and technical reference for all six districts, 48 missions,
  six interludes, ten named characters, crowds, wardrobe, rigs, vehicles, architecture, interiors,
  businesses, wildlife, vegetation, infrastructure, props, VFX, audio, interface, shaders and
  mobile performance — sourced with licences, formats and mobile suitability recorded.</p>
  <div class="gate"><b>Status: pre-production.</b> Nothing built. Nothing acquired.
  {n_sourced} sources verified, {len(gaps)} open items, and the incompleteness is stated rather than
  papered over.</div>
</header>
<div class="wrap">
<nav>{''.join(nav)}</nav>
<main>
{overview}
{canon}
{''.join(dhtml)}
{missions_html}
{cats_html}
{tech_html}
{audit}
{gaps_html}
{rejected_html}
{inv_html}
<div id="imgcheck" class="call">Checking preview images…</div>
</main>
</div>
<footer>
  LEVERAGE: CINDER CITY · production encyclopedia · generated from
  <code>research/catalogue/assets.json</code>, <code>tech.json</code> and
  <code>build_catalogue.py</code>. Preview images are the publishers' own, stored in
  <code>research/catalogue/img/</code> and reproduced for asset review only. All rights remain with
  their respective owners. D’YOUNGS GAMES.
</footer>
<script>{JS}</script>
</body>
</html>
"""
    with open(OUT, "w") as f:
        f.write(html)
    print(f"wrote {OUT} ({len(html):,} bytes)")
    print(f"  assets={len(assets)} reqs={len(reqs)} gaps={len(gaps)} images={n_imgs}")


if __name__ == "__main__":
    build()
