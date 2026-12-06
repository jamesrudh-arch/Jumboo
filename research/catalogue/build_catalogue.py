#!/usr/bin/env python3
"""Build the LEVERAGE pre-production encyclopedia.

Design constraints that shaped this:

  * Single self-contained HTML. No server, no CDN, opens from the filesystem.
  * It must not overstate. Every card carries a TYPE (downloadable model / animation / visual
    reference / custom production / unresolved) as well as a STATUS, because "we found a picture of
    one" and "you can buy one" are different claims and conflating them is how a catalogue lies.
  * Sparse content is shown as sparse. A character with no approved design gets a visible empty
    slot, not omission — omission reads as completeness.
  * Completeness is computed from the inventory, never asserted. Every percentage is traceable to
    counts displayed beside it.
  * 45 of 48 missions have no canon, so they get honest placeholders, never invented content.
  * No loading="lazy": deferred images make the liveness check lie.
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "index.html")

CSS = """
:root{
  --bg:#0a0b0d; --bg2:#111316; --bg3:#171a1f; --line:#23282f; --line2:#323942;
  --ink:#e9ebee; --ink2:#a4acb6; --ink3:#6b7582;
  --amber:#e8963c; --teal:#4fb3a8; --red:#c4553f; --violet:#8b7bd8;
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
.tagline{margin:13px 0 0;color:var(--ink2);max-width:92ch}
.gate{margin:18px 0 0;padding:13px 17px;border-left:3px solid var(--amber);
  background:#191a17;color:var(--ink2);font-size:14px;max-width:1000px}
.gate b{color:var(--amber)}

.wrap{display:flex;align-items:flex-start;max-width:1980px;margin:0 auto}
nav{position:sticky;top:0;flex:0 0 250px;max-height:100vh;overflow-y:auto;
  padding:20px 12px 40px;border-right:1px solid var(--line);font-size:13px}
nav h4{margin:16px 0 6px;color:var(--ink3);font-size:10px;letter-spacing:.16em;
  text-transform:uppercase}
nav h4:first-child{margin-top:0}
nav a{display:block;padding:2.5px 9px;border-radius:4px;color:var(--ink2);
  border-left:2px solid transparent}
nav a:hover{background:var(--bg3);color:var(--ink);text-decoration:none}
nav a.on{background:var(--bg3);color:var(--amber);border-left-color:var(--amber)}
main{flex:1 1 auto;min-width:0;padding:26px 30px 110px}

section{margin:0 0 58px;scroll-margin-top:14px}
section>h2{font:800 21px/1.2 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.09em;text-transform:uppercase;margin:0 0 7px;padding-bottom:9px;
  border-bottom:1px solid var(--line)}
section>h2 em{font-style:normal;color:var(--amber)}
h3.grp{font:700 15px/1.3 "Futura","Helvetica Neue",Arial,sans-serif;
  letter-spacing:.08em;text-transform:uppercase;margin:26px 0 12px;color:var(--ink)}
.lede{color:var(--ink2);max-width:92ch;margin:0 0 18px}

.pchips{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:6px;margin:10px 0 22px}
.pchip{background:#101317;border:1px solid var(--line);border-left:2px solid var(--warn);
  padding:7px 10px;font-size:12.5px;display:flex;gap:9px;align-items:center;min-height:46px}
.pchip code{font-size:10.5px;color:var(--warn);opacity:.85;flex:none}
.pchip span{color:#c9d1d9}
/* ---- completeness bar ---- */
.cbar{display:flex;align-items:center;gap:10px;margin:0 0 16px;font-size:12px}
.cbar .track{position:relative;flex:1 1 auto;max-width:340px;height:9px;border-radius:5px;
  background:#1b1f24;overflow:hidden}
.cbar .fill{position:absolute;left:0;top:0;bottom:0;border-radius:5px}
.cbar .n{font:700 13px/1 ui-monospace,monospace;min-width:44px}
.cbar .lbl{color:var(--ink3);font-size:11px}
.f-hi{background:linear-gradient(90deg,#4f7a2c,#79a844)}
.f-mid{background:linear-gradient(90deg,#8a6a22,#e8963c)}
.f-lo{background:linear-gradient(90deg,#6b2f24,#c4553f)}
.f-none{background:#3a2320}

/* ---- type badges ---- */
.tb{display:inline-block;font-size:9px;letter-spacing:.09em;text-transform:uppercase;
  padding:2px 7px;border-radius:3px;font-weight:700;border:1px solid transparent}
.t-model{background:#16302a;color:#5fc4ae;border-color:#265246}
.t-anim{background:#2b2340;color:#a794f0;border-color:#413663}
.t-ref{background:#1e2632;color:#7fa3cc;border-color:#33445c}
.t-custom{background:#33251a;color:#e8a44c;border-color:#57402a}
.t-unres{background:#2d1c18;color:#d0705a;border-color:#5a332a}

.st{display:inline-block;font-size:9.5px;letter-spacing:.1em;text-transform:uppercase;
  padding:2.5px 8px;border-radius:3px;font-weight:700}
.st.sourced{background:#2b2413;color:var(--warn)}
.st.acquired{background:#213018;color:var(--ok)}
.st.identified{background:#1b2028;color:var(--ink2)}
.st.gap{background:#2d1c18;color:var(--bad)}

.kv{display:grid;grid-template-columns:126px 1fr;gap:4px 14px;font-size:13.5px}
.kv dt{color:var(--ink3);text-transform:uppercase;font-size:10.5px;letter-spacing:.1em;padding-top:3px}
.kv dd{margin:0;color:var(--ink2)}

/* masonry packing: contact sheets are much taller than plain cards, and a plain grid leaves
   large holes beside them. Columns balance the height without cropping anything. */
.grid{column-count:3;column-gap:17px}
.grid>.card{break-inside:avoid;margin:0 0 17px;display:inline-block;width:100%}
@media(max-width:1160px){.grid{column-count:2}}
@media(max-width:760px){.grid{column-count:1}}
.card{background:var(--bg2);border:1px solid var(--line);border-radius:7px;
  overflow:hidden;display:flex;flex-direction:column;transition:border-color .15s}
.card:hover{border-color:var(--line2)}
.card .shot{position:relative;background:#000;aspect-ratio:16/10;overflow:hidden;cursor:zoom-in}
.card .shot.sheet{aspect-ratio:auto;cursor:zoom-in}
.card .shot.sheet img{height:auto;object-fit:contain;background:#0a0b0d}
.card .shot img{width:100%;height:100%;object-fit:cover;display:block}
.thumbs{display:flex;gap:2px;padding:2px;background:#08090a}
.thumbs .shot{flex:1 1 0;aspect-ratio:1/1;min-width:0}
.card .shot .noimg{position:absolute;inset:0;display:flex;flex-direction:column;gap:6px;
  align-items:center;justify-content:center;color:var(--ink3);font-size:11.5px;text-align:center;
  padding:16px;line-height:1.5;
  background:repeating-linear-gradient(45deg,#0d0f12,#0d0f12 9px,#121518 9px,#121518 18px)}
.noimg .big{font-size:19px;color:var(--ink2);font-weight:700;letter-spacing:.04em}
.card .body{padding:13px 15px 15px;flex:1;display:flex;flex-direction:column;gap:7px}
.card .top{display:flex;justify-content:space-between;gap:10px;align-items:flex-start}
.card h3{margin:0;font-size:14.5px;line-height:1.35;font-weight:650}
.card .id{color:var(--ink3);font-size:10.5px;letter-spacing:.1em;white-space:nowrap}
.card .src{font-size:12px;color:var(--ink3);display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.card .src b{color:var(--ink2);font-weight:600}
.card p{margin:0;font-size:12.5px;color:var(--ink2)}
.card .meta{display:flex;flex-wrap:wrap;gap:5px;margin-top:auto;padding-top:5px}
.chip{font-size:10px;letter-spacing:.05em;text-transform:uppercase;padding:2.5px 7px;
  border-radius:20px;border:1px solid var(--line2);color:var(--ink2);white-space:nowrap}
.chip.license{color:var(--teal);border-color:#264744}
.chip.fmt{color:var(--violet);border-color:#373253}
.m-ok{color:var(--ok);border-color:#374726}
.m-no{color:var(--bad);border-color:#472721}
.m-cond{color:var(--warn);border-color:#47391d}
.spec{font-size:11.5px;color:var(--ink3);border-top:1px solid var(--line);padding-top:7px}
.spec b{color:var(--ink2);font-weight:600}

/* ---- character slot ---- */
.slot{border:1px dashed #3a2f22;background:linear-gradient(180deg,#14120f,#0e0d0b)}
.slot .shot{aspect-ratio:4/3;cursor:default}
.slot .noimg{background:repeating-linear-gradient(45deg,#12100d,#12100d 9px,#17140f 9px,#17140f 18px)}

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

.mgrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(228px,1fr));gap:11px}
.mcard{background:var(--bg2);border:1px solid var(--line);border-radius:6px;padding:12px 13px}
.mcard .n{font:800 11px/1 ui-monospace,monospace;color:var(--ink3);letter-spacing:.1em}
.mcard h4{margin:5px 0 6px;font-size:13px;line-height:1.35}
.mcard .miss{font-size:11.5px;color:var(--bad)}
.mcard.locked{border-color:#4a3a1e;background:#14130e}
.mcard.locked h4{color:var(--amber)}
.mcard .lock{font-size:10px;letter-spacing:.08em;text-transform:uppercase;color:var(--warn)}

.audit td:first-child{font-family:ui-monospace,monospace;font-size:11px;color:var(--ink3)}
.audit .cov-covered{color:var(--ok);font-weight:600}
.audit .cov-partial{color:var(--warn);font-weight:600}
.audit .cov-gap{color:var(--bad);font-weight:600}
.audit .cov-derived{color:var(--teal);font-weight:600}

.dband{display:grid;grid-template-columns:repeat(4,1fr);gap:0;
  border:1px solid var(--line);border-radius:6px;overflow:hidden;margin:0 0 16px}
.dband div{padding:11px 14px;border-right:1px solid var(--line);
  border-bottom:1px solid var(--line);background:var(--bg2)}
.dband div:nth-child(4n){border-right:0}
.dband div:nth-child(n+5){border-bottom:0}
.dband dt{color:var(--ink3);font-size:9.5px;letter-spacing:.12em;text-transform:uppercase;
  margin-bottom:3px}
.dband dd{margin:0;font-size:12.5px;color:var(--ink2)}
.swatches{display:flex;gap:7px;flex-wrap:wrap;margin:12px 0 18px}
.sw{width:58px;text-align:center;font-size:9px;color:var(--ink3);letter-spacing:.04em}
.sw i{display:block;height:40px;border-radius:3px;border:1px solid rgba(255,255,255,.09);
  margin-bottom:3px}

/* dashboard tiles */
.tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(178px,1fr));gap:12px;margin:0 0 8px}
.tile{background:var(--bg2);border:1px solid var(--line);border-radius:7px;padding:13px 14px}
.tile .unit{font-size:13px;font-weight:600;letter-spacing:.04em;color:#8b98a5;margin-left:3px}
.tk{color:var(--ink3);font-size:9.5px;letter-spacing:.12em;text-transform:uppercase;
  margin-bottom:6px}
.tile .tv{font:800 25px/1 ui-monospace,monospace;margin-bottom:7px}
.tile .ts{font-size:11px;color:var(--ink3)}
.tile .bar{height:5px;border-radius:3px;background:#1b1f24;overflow:hidden;margin:8px 0 6px}
.tile .bar i{display:block;height:100%}
.v-hi{color:var(--ok)} .v-mid{color:var(--warn)} .v-lo{color:var(--bad)}

.lb{position:fixed;inset:0;background:#000e;display:none;align-items:center;
  justify-content:center;z-index:99;padding:26px;cursor:zoom-out}
.lb.on{display:flex}
.lb img{max-width:100%;max-height:86vh;border-radius:5px;box-shadow:0 18px 60px #000b}
.lb .cap{position:absolute;bottom:16px;left:0;right:0;text-align:center;
  color:var(--ink2);font-size:12.5px;padding:0 20px}
footer{border-top:1px solid var(--line);padding:22px 30px 64px;color:var(--ink3);
  font-size:12.5px;max-width:1040px}
@media(max-width:1100px){.dband{grid-template-columns:repeat(2,1fr)}
  .dband div:nth-child(4n){border-right:1px solid var(--line)}
  .dband div:nth-child(2n){border-right:0}
  .dband div:nth-child(n+5){border-bottom:1px solid var(--line)}
  .dband div:nth-child(n+7){border-bottom:0}}
@media(max-width:960px){
  nav{display:none}
  main{padding:20px 16px 80px}
  .grid{grid-template-columns:1fr}
  header{padding:24px 16px 20px}
  .brand h1{font-size:23px}
  table{display:block;overflow-x:auto;white-space:nowrap;-webkit-overflow-scrolling:touch}
  td,th{padding:7px 9px}
  td code{white-space:normal;word-break:break-all}
  .kv{grid-template-columns:92px 1fr}
  footer{padding:18px 16px 50px}
}
"""

JS = """
(function(){
  var lb=document.createElement('div'); lb.className='lb';
  lb.innerHTML='<img alt=""><div class="cap"></div>'; document.body.appendChild(lb);
  var im=lb.querySelector('img'), cap=lb.querySelector('.cap');
  document.addEventListener('click', function(e){
    var shot=e.target.closest('.shot');
    if(shot){
      var s=shot.querySelector('img'); if(!s) return;
      im.src=s.src;
      var c=shot.closest('.card');
      cap.textContent = c ? (c.querySelector('h3')||{}).textContent : '';
      lb.classList.add('on'); e.preventDefault(); return;
    }
    if(e.target===lb||e.target===im) lb.classList.remove('on');
  });
  document.addEventListener('keydown', function(e){ if(e.key==='Escape') lb.classList.remove('on'); });

  var box=document.getElementById('q');
  if(box){
    box.addEventListener('input', function(){
      var q=box.value.toLowerCase().trim(), shown=0;
      document.querySelectorAll('.card[data-search]').forEach(function(c){
        var hit=!q || c.getAttribute('data-search').indexOf(q)!==-1;
        c.style.display=hit?'':'none'; if(hit) shown++;
      });
      var out=document.getElementById('qcount');
      if(out) out.textContent = q ? shown+' match'+(shown===1?'':'es') : '';
    });
  }
  document.querySelectorAll('[data-filter]').forEach(function(b){
    b.addEventListener('click', function(){
      var want=b.getAttribute('data-filter'), sec=b.closest('section');
      sec.querySelectorAll('[data-filter]').forEach(function(x){
        x.style.borderColor=''; x.style.color='';});
      b.style.borderColor='var(--amber)'; b.style.color='var(--amber)';
      sec.querySelectorAll('.card[data-type]').forEach(function(c){
        c.style.display=(want==='all'||c.getAttribute('data-type')===want)?'':'none';
      });
    });
  });
  var links=[].slice.call(document.querySelectorAll('nav a[href^="#"]'));
  var secs=links.map(function(a){ return document.querySelector(a.getAttribute('href')); });
  function sync(){
    var y=window.scrollY+90, best=0;
    secs.forEach(function(s,i){ if(s && s.offsetTop<=y) best=i; });
    links.forEach(function(a,i){ a.classList.toggle('on', i===best); });
  }
  window.addEventListener('scroll', sync, {passive:true}); sync();

  var bad=[];
  document.querySelectorAll('.shot img').forEach(function(i){
    i.addEventListener('error', function(){
      bad.push(i.getAttribute('src'));
      i.parentNode.innerHTML='<div class="noimg">Preview did not load:<br>'+
        i.getAttribute('src')+'</div>';
    });
  });
  window.addEventListener('load', function(){
    var el=document.getElementById('imgcheck'); if(!el) return;
    var all=[].slice.call(document.querySelectorAll('.shot img'));
    var ok=all.filter(function(i){ return i.naturalWidth>0; }).length;
    if(bad.length===0 && ok===all.length){
      el.textContent=ok+' of '+all.length+' catalogued images decoded successfully.';
      el.className='call ok';
    } else {
      el.textContent=(all.length-ok)+' of '+all.length+' images failed to decode'+
        (bad.length?': '+bad.join(', '):'')+'.';
      el.className='call bad';
    }
  });
})();
"""

TYPE_LABEL = {
    "DOWNLOADABLE_MODEL": ("t-model", "downloadable model"),
    "ANIMATION_CLIP": ("t-anim", "animation"),
    "VISUAL_REFERENCE": ("t-ref", "visual reference"),
    "CUSTOM_PRODUCTION": ("t-custom", "custom production"),
    "UNRESOLVED": ("t-unres", "unresolved"),
}

NOIMG_COPY = {
    "CUSTOM_PRODUCTION": ("Does not exist yet", "No product page can exist for this.<br>It has to be commissioned or designed."),
    "UNRESOLVED": ("No source found", "Requirement recorded.<br>No suitable licensed asset located."),
    "VISUAL_REFERENCE": ("No reference image", "Specified in text only."),
    "DOWNLOADABLE_MODEL": ("No preview acquired", "Listing verified, licence recorded,<br>image not retrievable through this route."),
    "ANIMATION_CLIP": ("No preview acquired", "Library verified by category counts;<br>individual clip previews unavailable."),
}


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def st_class(status):
    return {"SOURCED": "sourced", "ACQUIRED": "acquired", "IDENTIFIED": "identified",
            "GAP": "gap"}.get(status, "identified")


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
    imgs = a.get("images") or []
    tcls, tlabel = TYPE_LABEL.get(a.get("type", "UNRESOLVED"), ("t-unres", "unresolved"))
    slot = a.get("slot")

    is_sheet = bool(imgs) and "sheets/" in str(imgs[0])
    if imgs and is_sheet:
        # A contact sheet is a composite the owner must be able to read, so it renders at its own
        # aspect ratio instead of being cropped into a hero box like a single photo.
        shot = (f'<div class="shot sheet"><img src="{esc(imgs[0])}" '
                f'alt="{esc(a["name"])} — contact sheet"></div>')
    elif imgs:
        shot = f'<div class="shot"><img src="{esc(imgs[0])}" alt="{esc(a["name"])}"></div>'
        if len(imgs) > 1:
            th = "".join(
                f'<div class="shot"><img src="{esc(i)}" alt="{esc(a["name"])} view {n+2}"></div>'
                for n, i in enumerate(imgs[1:]))
            shot += f'<div class="thumbs">{th}</div>'
    else:
        # The placeholder must not understate a real finding. Sonniss is a VERIFIED source with a
        # live page; what is unresolved is the curation, not the source. Saying "no source found"
        # on a card that links to a real library would be false in the safe direction, which is
        # still false.
        if a.get("status") in ("SOURCED", "IDENTIFIED") and a.get("url"):
            big, small = ("No visual preview",
                          "The source is verified and linked.<br>"
                          "This requirement has no image to show.")
        else:
            big, small = NOIMG_COPY.get(a.get("type", "UNRESOLVED"), NOIMG_COPY["UNRESOLVED"])
        shot = (f'<div class="shot"><div class="noimg">'
                f'<div class="big">{big}</div><div>{small}</div></div></div>')

    chips = [f'<span class="tb {tcls}">{tlabel}</span>']
    if a.get("licence") and a["licence"] not in ("—", ""):
        lic = str(a["licence"])
        if len(lic) > 40:
            lic = lic[:40].rsplit(" ", 1)[0] + "…"
        chips.append(f'<span class="chip license">{esc(lic)}</span>')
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
    spec_html = f'<div class="spec">{" · ".join(specs)}</div>' if specs else ""
    price = f'<div class="spec"><b>Price:</b> {esc(a["price"])}</div>' if a.get("price") else ""

    src = a.get("source", "")
    link = ""
    if a.get("url"):
        link = (f'<a href="{esc(a["url"])}" target="_blank" rel="noopener noreferrer" '
                f'style="font-size:11.5px;word-break:break-all">Source page &rarr;</a>')
    elif a.get("type") == "CUSTOM_PRODUCTION":
        link = ('<span style="font-size:11.5px;color:var(--ink3)">No source — '
                'nothing to link to</span>')

    search = " ".join([a.get("name", ""), a.get("source", ""), a.get("id", ""),
                       a.get("note", ""), a.get("cat", ""),
                       " ".join(a.get("district") or [])]).lower()

    return f"""<div class="card{' slot' if slot else ''}" data-status="{st_class(a.get('status'))}" data-type="{a.get('type','UNRESOLVED')}" data-search="{esc(search)}">
  {shot}
  <div class="body">
    <div class="top"><h3>{esc(a['name'])}</h3><span class="id">{esc(a.get('id',''))}</span></div>
    <div class="src"><b>{esc(src)}</b>
      <span class="st {st_class(a.get('status'))}">{esc(a.get('status',''))}</span></div>
    <p>{esc(a.get('note',''))}</p>
    {link}
    {price}
    {spec_html}
    <div class="meta">{''.join(chips)}</div>
  </div>
</div>"""


def cbar(s, label=None):
    """Completeness bar. The percentage is never shown without the counts that produce it."""
    pct = s["pct"]
    cls = "f-hi" if pct >= 70 else "f-mid" if pct >= 35 else "f-lo" if pct > 0 else "f-none"
    lbl = label or f"{s['imaged']} of {s['n']} entries carry visual evidence"
    return (f'<div class="cbar"><div class="track"><div class="fill {cls}" '
            f'style="width:{max(pct,1.5)}%"></div></div>'
            f'<span class="n">{pct}%</span>'
            f'<span class="lbl">{esc(lbl)}'
            + (f' · {s["gap"]} gap' + ("s" if s["gap"] != 1 else "") if s["gap"] else "")
            + '</span></div>')


# How many entries each category plausibly needs before it can be called surveyed. These are
# judgements, not canon - but without them a category with one sourced entry reads "100%" and implies
# it is finished, which is the opposite of the truth. Reported as a second, separate measure.
COVERAGE_TARGET = {
    "Characters": 13, "Crowd": 12, "Clothing": 20, "Rigging": 8, "Faces": 6,
    "Vehicles": 14, "Architecture": 20, "Interiors": 14, "Businesses": 8,
    "Infrastructure": 12, "Props": 30, "Wildlife": 12, "Vegetation": 10,
    "Materials": 12, "Animation": 10, "Audio": 12, "UI": 10,
}


def score(items):
    n = len(items)
    if n == 0:
        return {"n": 0, "pct": 0, "imaged": 0, "downloadable": 0, "gap": 0, "missing": 0}
    imaged = sum(1 for a in items if a.get("images"))
    downloadable = sum(1 for a in items
                       if a["type"] == "DOWNLOADABLE_MODEL" and a.get("images"))
    gap = sum(1 for a in items if a["status"] == "GAP")
    missing = sum(1 for a in items if not a.get("images"))
    pts = 0.0
    for a in items:
        if a.get("images"):
            pts += 1.0 if a["type"] in ("DOWNLOADABLE_MODEL", "ANIMATION_CLIP") else 0.5
    return {"n": n, "pct": round(100 * pts / n), "imaged": imaged,
            "downloadable": downloadable, "gap": gap, "missing": missing}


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

MISSIONS = {n: ("Exact approved title to be recovered", "gap") for n in range(1, 49)}
MISSIONS[38] = ("Nina Okafor “Switch” Betrayal", "locked")
MISSIONS[46] = ("The Truth About Theo", "locked")
MISSIONS[48] = ("Augustin Vane Finale and the Theo Choice", "locked")

ACT_PILLARS = {1: "Pressure", 2: "Cost", 3: "Everyone is playing someone", 4: "Earned power",
               5: "— (no pillar named in canon)", 6: "— (no pillar named in canon)"}

CAST = [
    ("Marcus", "CHR-01", "Playable protagonist",
     "Central objective is to recover Theo. Must embody all four pillars."),
    ("Theo", "CHR-02", "Marcus's kidnapped younger brother",
     "Emotional centre of the story. Truth revealed at M46."),
    ("Nina Okafor “Switch”", "CHR-03", "Key character, betrays Marcus at M38",
     "The betrayal changes the interface itself; the HUD lies afterwards."),
    ("Calloway", "CHR-04", "Named cast", "Role, faction and function unrecovered."),
    ("Hanlon", "CHR-05", "Named cast", "Role, faction and function unrecovered."),
    ("Maddox", "CHR-06", "Named cast", "Role, faction and function unrecovered."),
    ("Lila Voss", "CHR-07", "Named cast", "Role, faction and function unrecovered."),
    ("Mags", "CHR-08", "Named cast", "Role, faction and function unrecovered."),
    ("Ruiz", "CHR-09", "Named cast", "Role, faction and function unrecovered."),
    ("Augustin Vane", "CHR-10", "Crown Square power figure, finale antagonist",
     "Final confrontation resolves into four endings."),
]

CAT_BLURB = {
 "Characters": "Ten named characters, one card each. Every one is an empty slot because no approved "
   "appearance exists anywhere in the supplied canon. <b>0% visual completeness</b> — and that is the "
   "honest number, not a rounding error.",
 "Crowd": "The brief forbids repeated pedestrians. A 123-character pack with one shared palette "
   "texture and street-level mobile provenance is the closest thing to a solved problem in the project.",
 "Clothing": "Wardrobe and hair. Hair cards are the mobile-legal alternative to groom strands, which "
   "is precisely why MetaHuman is rejected for the cast.",
 "Rigging": "One shared skeleton for every humanoid. Per-character rigs multiply animation memory by "
   "the cast size and are not viable on the floor device.",
 "Faces": "52 ARKit blendshapes for heroes, none for crowds. The facial path is a service, not a download.",
 "Vehicles": "Traffic must move, so wheels are separate. The drivable-interior blocker is now resolved.",
 "Architecture": "Six districts that must read as six places. The Hollows weakness is now closed by "
   "Kitbash3D's destruction and police kits — the largest single improvement this pass.",
 "Interiors": "Interiors are gameplay space, not decoration. Each district's interiors carry its "
   "social and economic story.",
 "Businesses": "Businesses that function need staff, inventory and transactions — a systems "
   "requirement that cannot be met until mission content exists.",
 "Infrastructure": "Roads, poles, cables, lighting, signage. The tangle of overhead cable is the "
   "single most defining skyline feature of the opening district.",
 "Props": "Street props, cargo, weapons, food — plus three mission-critical slots that are empty "
   "because their missions are unwritten.",
 "Wildlife": "Rats, insects, pigeons, gulls. The bird gap is closed; wildlife <i>behaviour</i> is "
   "still thin, since most packs ship idle/walk/dead only.",
 "Vegetation": "For a crime drama the useful register is neglect — weeds through cracked paving — "
   "not parkland.",
 "Materials": "Surfaces carry a district's age. Every 4K and 8K source must be downscaled to 1K for "
   "the floor device; this is the largest re-authoring task in the project.",
 "Animation": "5,300 ActorCore clips plus a real frame-by-frame walk-cycle reference. Clip previews "
   "are the remaining weakness.",
 "Audio": "The Sonniss library is verified and enormous, but <b>nothing is curated and no sound has "
   "been listened to here</b>. Zero visual completeness by definition: audio has no image.",
 "UI": "The HUD must carry Heat, Exposure, Ledger and Leverage Strikes — then lie after M38. That is "
   "a design problem before an asset problem.",
}

CAT_ORDER = ["Characters", "Crowd", "Clothing", "Rigging", "Faces", "Vehicles", "Architecture",
             "Interiors", "Businesses", "Infrastructure", "Props", "Wildlife", "Vegetation",
             "Materials", "Animation", "Audio", "UI"]

# Population archetypes are a distinct category from canon characters. Separating them is the
# whole point: one is blocked by missing story, the other is blocked by nothing.
POP_ITEMS = [a for a in [] ]  # filled at build time

CAT_ID = {"Population": "population", "Characters": "characters", "Crowd": "crowd", "Clothing": "clothing",
          "Rigging": "rigging", "Faces": "faces", "Vehicles": "vehicles",
          "Architecture": "architecture", "Interiors": "interiors", "Businesses": "businesses",
          "Infrastructure": "infrastructure", "Props": "props", "Wildlife": "wildlife",
          "Vegetation": "vegetation", "Materials": "materials", "Animation": "animation",
          "Audio": "audio", "UI": "ui"}


def build():
    data = json.load(open(os.path.join(HERE, "assets.json")))
    tech = json.load(open(os.path.join(HERE, "tech.json")))
    sounds = json.load(open(os.path.join(HERE, "sounds.json")))
    assets = data["assets"]
    pop = [a for a in assets if a.get("population")]
    canon_chars = [a for a in assets if a["id"].startswith("CHR-")]
    reqs = data["requirements"]
    gaps = data["gaps"]
    rejected = data.get("rejected") or []
    n_open = sum(1 for g in gaps if not g.get("closed"))
    n_closed = len(gaps) - n_open
    by_id = {a["id"]: a for a in assets}

    n_acq = sum(1 for a in assets if a["status"] == "ACQUIRED")
    n_src = sum(1 for a in assets if a["status"] == "SOURCED")
    n_ident = sum(1 for a in assets if a["status"] == "IDENTIFIED")
    n_gap = sum(1 for a in assets if a["status"] == "GAP")
    n_imgs = sum(len(a.get("images") or []) for a in assets)
    n_model = sum(1 for a in assets if a["type"] == "DOWNLOADABLE_MODEL")
    n_anim = sum(1 for a in assets if a["type"] == "ANIMATION_CLIP")
    n_ref = sum(1 for a in assets if a["type"] == "VISUAL_REFERENCE")
    n_cust = sum(1 for a in assets if a["type"] == "CUSTOM_PRODUCTION")
    n_unres = sum(1 for a in assets if a["type"] == "UNRESOLVED")
    # Population archetypes are production requirements, not sourced entries. Counting them in the
    # sourced-completeness average would make the document look WORSE for having specified more of
    # its population, which is backwards. They are measured separately.
    sourced_assets = [a for a in assets if not a.get("population")]
    overall = score(sourced_assets)
    pop_score = score(pop)

    def cat_items(c):
        # Population archetypes are unresolved requirements, not catalogued assets. They must never
        # appear in the sourced category sections, or 43 unnamed crowd types would masquerade as
        # "Characters" coverage and hide the ten named characters that are actually missing.
        return [a for a in assets if a.get("cat") == c and not a.get("population")]

    # ---------------------------------------------------------------- nav
    nav = ['<h4>Start here</h4>',
           '<a href="#overview">Overview</a>',
           '<a href="#gate">Approval gate</a>',
           '<a href="#dashboard">Visual completeness</a>',
           '<a href="#canon">Canon audit</a>',
           '<h4>People</h4>',
           '<a href="#cast">Cast register</a>',
           '<a href="#slots">Character slots (canon)</a>',
           '<a href="#population">Population library (generic)</a>',
           '<h4>Districts</h4>']
    for did, name, *_ in DISTRICTS:
        nav.append(f'<a href="#d-{did}">{esc(name)}</a>')
    nav.append('<h4>Missions</h4><a href="#missions">All 48 + interludes</a>')
    nav.append('<h4>Asset categories</h4>')
    for c in CAT_ORDER:
        nav.append(f'<a href="#c-{CAT_ID[c]}">{esc(c)}</a>')
    nav.append('<h4>Technical</h4>')
    nav.append('<a href="#techassets">Technical assets</a>')
    nav.append('<a href="#tech">Performance budgets</a>')
    nav.append('<a href="#rework">Re-authoring cost</a>')
    nav.append('<h4>Audio</h4>')
    nav.append('<a href="#audioplan">Audio plan &amp; budgets</a>')
    nav.append(f'<a href="#sounds">Individual sounds</a>')
    nav.append('<h4>Audit</h4>')
    nav.append('<a href="#audit">Completeness audit</a>')
    nav.append('<a href="#gaps">Unresolved requirements</a>')
    nav.append('<a href="#rejected">Examined &amp; refused</a>')
    nav.append('<a href="#inventory">Full inventory</a>')

    # ---------------------------------------------------------------- overview
    overview = f"""
<section id="overview">
  <h2>Overview</h2>
  <p class="lede">A visual and technical representation of the entire proposed game, assembled so it
  can be inspected before anything is approved. Every entry is classified by <b>what it actually
  is</b> — a downloadable model, an animation, a visual reference, something that must be
  commissioned, or an unresolved requirement — because those are four different kinds of fact and
  conflating them is how a catalogue quietly lies.</p>

  <dl class="kv" style="max-width:820px">
    <dt>Game</dt><dd>LEVERAGE: CINDER CITY · D’YOUNGS GAMES</dd>
    <dt>Structure</dt><dd>48 missions, six acts of eight · six playable interludes · four pillars</dd>
    <dt>Runtime</dt><dd>≈110 min main · ≈128 min with interludes</dd>
    <dt>Districts</dt><dd>6, each distinct in architecture, street life, economy, soundscape, lighting, security, transport and social behaviour</dd>
    <dt>Platform</dt><dd>iPhone 16 target · iPhone 13 mini floor · Godot 4.7 Mobile renderer · Metal</dd>
    <dt>Inventory</dt><dd>{len(assets)} entries · {n_model} models · {n_anim} animation sets · {n_ref} references · {n_cust} custom · {n_unres} unresolved</dd>
    <dt>Visual evidence</dt><dd>{n_imgs} real preview images stored in this repository</dd>
    <dt>Acquired</dt><dd><b style="color:var(--bad)">{n_acq}</b> — no asset, animation or sound has been downloaded</dd>
    <dt>Overall visual completeness</dt><dd>{overall['pct']}% ({overall['imaged']} of {overall['n']} sourced entries carry an image)</dd>
    <dt>Population archetypes specified</dt><dd>{len(pop)} &mdash; {pop_score['imaged']} with imagery, {len(pop)-pop_score['imaged']} requirement-only (measured outside sourced completeness)</dd>
    <dt>Status</dt><dd><b style="color:var(--warn)">PRE-PRODUCTION · awaiting owner approval · nothing built</b></dd>
  </dl>

  <h3 class="grp">What each entry type means</h3>
  <table>
    <tr><th>Type</th><th>Means exactly</th><th>Count</th></tr>
    <tr><td><span class="tb t-model">downloadable model</span></td>
        <td>A real product page for a model that can be bought or downloaded. Acquirable.</td><td>{n_model}</td></tr>
    <tr><td><span class="tb t-anim">animation</span></td>
        <td>A motion asset — mocap library or animation pack. Acquirable.</td><td>{n_anim}</td></tr>
    <tr><td><span class="tb t-ref">visual reference</span></td>
        <td>An image that specifies a look. <b>Not purchasable and not the asset itself</b> — it proves what the asset must resemble.</td><td>{n_ref}</td></tr>
    <tr><td><span class="tb t-custom">custom production</span></td>
        <td>Does not exist anywhere and cannot be bought: character designs, voice, score, branding. Must be commissioned.</td><td>{n_cust}</td></tr>
    <tr><td><span class="tb t-unres">unresolved</span></td>
        <td>No suitable source found, or the requirement depends on canon that has not been recovered.</td><td>{n_unres}</td></tr>
  </table>

  <div class="call bad" style="margin-top:18px">
    <h4>The number that still matters most</h4>
    <p style="margin:0"><b>{n_acq} acquired.</b> {n_src} entries have a verified source page and at
    least one real publisher image so they can be judged visually. That is a genuine research result
    and it is why this document can be browsed rather than read. It is not a download, and no
    technical claim here has been tested against an actual file.</p>
  </div>
</section>

<section id="gate">
  <h2>Approval gate</h2>
  <div class="gate"><b>This is a stopping point.</b> Nothing has been built, imported, rigged,
  retargeted, converted, optimised or integrated. No aesthetic direction has been chosen or asked
  for. When a direction is approved the next stage begins at acquisition — and the first honest
  thing that will happen is that some of these assets fail their mobile budget when measured.</div>

  <h3 class="grp">Status vocabulary</h3>
  <table>
    <tr><th>Status</th><th>Means exactly</th></tr>
    <tr><td><span class="st acquired">ACQUIRED</span></td><td>A real file exists in this repository. Currently <b>{n_acq}</b>.</td></tr>
    <tr><td><span class="st sourced">SOURCED</span></td><td>Product page opened, licence read, preview image retrieved. <b>{n_src}</b>.</td></tr>
    <tr><td><span class="st identified">IDENTIFIED</span></td><td>Route located but not fully read, or not curated. <b>{n_ident}</b>.</td></tr>
    <tr><td><span class="st gap">GAP</span></td><td>No suitable asset found, or blocked on missing canon. <b>{n_gap}</b>.</td></tr>
  </table>

  <div class="call bad" style="margin-top:18px">
    <h4>Never pretended</h4>
    <ul>
      <li>A still photograph is never presented as a downloadable 3D model.</li>
      <li>A model preview never proves an asset has been downloaded.</li>
      <li>A visual reference is never counted as an asset — it is counted as 0.5 in completeness, which is why no category reaches 100% on references alone.</li>
      <li>An animation name is never given where the clip library could not be enumerated.</li>
      <li>Missing canon is never filled with invented missions, characters or factions.</li>
      <li>Audio is never described as though it had been listened to.</li>
    </ul>
  </div>
</section>
"""

    # ---------------------------------------------------------------- dashboard
    tiles = []
    for c in CAT_ORDER:
        s = score(cat_items(c))
        # Character appearance is the one category where the score would flatter: the rigs and
        # wardrobe in that bucket are not appearances, and canon supplies none. Forcing 0 is the
        # truthful figure and the note beneath the tile explains why rather than leaving it bare.
        if c == "Characters":
            s = dict(s, pct=0)
        # Audio has no images by nature, so an image-based score is the wrong instrument. Report the
        # count of individually verified sounds instead of a misleading 0%.
        if c == "Audio":
            s = dict(s, pct=0, n_sounds=len(sounds), audio_note=True)
        cls = "v-hi" if s["pct"] >= 70 else "v-mid" if s["pct"] >= 35 else "v-lo"
        fcls = "f-hi" if s["pct"] >= 70 else "f-mid" if s["pct"] >= 35 else "f-lo" if s["pct"] else "f-none"
        tgt = COVERAGE_TARGET.get(c, 10)
        depth = min(100, round(100 * s["n"] / tgt)) if tgt else 0
        dcls = "v-hi" if depth >= 70 else "v-mid" if depth >= 35 else "v-lo"
        if s.get("audio_note"):
            big = f'<div class="tv v-hi">{s["n_sounds"]}<span class="unit"> sounds</span></div>'
            subline = f'<div class="ts">{s["n"]} library entries · {s["n_sounds"]} individual sounds verified</div>'
            bar = '<div class="bar"><i class="f-none" style="width:0"></i></div>'
        else:
            big = f'<div class="tv {cls}">{s["pct"]}%</div>'
            gapsfx = f' · {s["gap"]} gaps' if s["gap"] else ''
            subline = (f'<div class="ts">{s["n"]} entries · {s["imaged"]} with images'
                       f'{gapsfx}</div>')
            bar = f'<div class="bar"><i class="{fcls}" style="width:{max(s["pct"],1.5)}%"></i></div>'
        tiles.append(f"""<div class="tile"><div class="tk">{esc(c)}</div>
          {big}
          {bar}
          {subline}
          <div class="ts" style="margin-top:5px">survey depth
            <b class="{dcls}">{depth}%</b> of {tgt}</div></div>""")

    dtiles = []
    for did, name, *_ in DISTRICTS:
        s = score([a for a in assets if did in (a.get("district") or [])])
        cls = "v-hi" if s["pct"] >= 70 else "v-mid" if s["pct"] >= 35 else "v-lo"
        fcls = "f-hi" if s["pct"] >= 70 else "f-mid" if s["pct"] >= 35 else "f-lo" if s["pct"] else "f-none"
        dtiles.append(f"""<div class="tile"><div class="tk">{esc(name)}</div>
          <div class="tv {cls}">{s['pct']}%</div>
          <div class="bar"><i class="{fcls}" style="width:{max(s['pct'],1.5)}%"></i></div>
          <div class="ts">{s['n']} entries · {s['imaged']} with images</div></div>""")

    dashboard = f"""
<section id="dashboard">
  <h2>Visual completeness</h2>
  <p class="lede">A single honest number per category, district and mission, computed from the
  inventory rather than asserted. A downloadable model with an image scores 1; a visual reference
  scores 0.5, because it shows a look but proves no asset; anything with no image scores 0. The
  counts that produce each number are printed beside it so the figure can always be audited.</p>

  <p class="lede">Each tile shows <b>two separate measures</b>, because one alone misleads. The large
  number is <b>visual completeness</b>: of the entries found, how many can actually be seen. The small
  number is <b>survey depth</b>: how many entries were found against how many the category plausibly
  needs. A category can be 100% visual but shallow — one sourced shopfront does not mean businesses
  are covered — and the second number is there to stop that reading as finished.</p>

  <div class="call warn">
    <h4>How to read this</h4>
    <p style="margin:0">100% does not mean the game is ready — it means every entry in that category
    has been found and can be seen. Two categories are deliberately measured differently.
    <b>Characters reads 0%</b> because no approved character appearance exists in canon: the rigs and
    wardrobe counted beneath it are not appearances, and scoring them as if they were would flatter
    the figure. <b>Audio is counted in sounds, not percent</b> — it has no images by nature, so a
    percentage is the wrong instrument, and the tile reports the <b>42 individually verified CC0
    sounds</b> instead. Neither reading is a failure of research. Both are the truth about the
    project.</p>
  </div>

  <h3 class="grp">By category</h3>
  <div class="tiles">{''.join(tiles)}</div>

  <h3 class="grp">By district</h3>
  <div class="tiles">{''.join(dtiles)}</div>

  <h3 class="grp">By mission</h3>
  <div class="call bad">
    <h4>0% — and structurally so</h4>
    <p style="margin:0">No mission has any visual evidence beyond the three locked anchors, and even
    those have no art. Mission-specific visual completeness is not low because research was
    insufficient; it is zero because <b>45 of 48 missions have no content to illustrate</b>. Nine
    mission-detail fields per mission (location, props, vehicles, animation, sound, cinematic,
    NPCs, environment, key object) are all empty for the same reason. See
    <a href="#missions">Missions</a>.</p>
  </div>
</section>
"""

    # ---------------------------------------------------------------- canon
    locked = [n for n, (_, s) in MISSIONS.items() if s == "locked"]
    canon = f"""
<section id="canon">
  <h2>Canon audit</h2>
  <p class="lede">Every project document read and cross-referenced: the production directive, the
  narrative canon, and four reference screenshots.</p>

  <h3 class="grp">Documents inspected</h3>
  <table>
    <tr><th>Document</th><th>Role</th><th>State</th></tr>
    <tr><td><code>LEVERAGE_TOTAL_REPOSITORY_WIPE_AND_FULL_PRODUCTION_DIRECTIVE.html</code></td>
        <td>Governs how the game is built</td><td style="color:var(--ok)">read in full</td></tr>
    <tr><td><code>LEVERAGE_CINDER_CITY_FULL_STORY_CANON_AND_48_MISSION_PIPELINE.html</code></td>
        <td>Governs story and continuity</td><td style="color:var(--ok)">read in full</td></tr>
    <tr><td><code>LEVERAGE_FULL_CANON_STORY_AND_LEVEL_PIPELINE.html</code></td>
        <td>Superseded 14-level story</td><td style="color:var(--bad)">excluded by canon</td></tr>
    <tr><td><code>LEVERAGE_ARENA_ULTIMATE_PRODUCTION_CONSTITUTION.html</code></td>
        <td>Earlier constitution</td><td style="color:var(--warn)">superseded</td></tr>
    <tr><td>4 reference screenshots</td><td>Visual reference</td>
        <td style="color:var(--warn)">inspection pending</td></tr>
  </table>

  <h3 class="grp">Confirmed by canon</h3>
  <div class="call ok">
    <ul>
      <li>Title, studio and protagonist: LEVERAGE: CINDER CITY, D’YOUNGS GAMES, Marcus.</li>
      <li>Central objective: recover Theo, Marcus's kidnapped younger brother.</li>
      <li>48 main missions, six acts of eight. Six playable interludes. ≈110 / ≈128 min.</li>
      <li>Four pillars: Pressure; Cost; Everyone is playing someone; Earned power.</li>
      <li>Six districts in fixed order with six named power figures.</li>
      <li>M38 Nina betrayal and unreliable HUD onward; M46 Theo truth; M48 Vane finale with four endings including hidden Debt Paid.</li>
      <li>Ten named characters. Six signature systems. §09 dossier schema of 20 fields per mission.</li>
    </ul>
  </div>

  <h3 class="grp">Contradictions and exclusions</h3>
  <table>
    <tr><th>Item</th><th>Ruling</th></tr>
    <tr><td>The 14-level Marcus Vale / Danny Vale / Ray “Sully” story</td>
        <td><b>Superseded.</b> Canon forbids importing its plot, cast, factions, districts, dialogue or endings. Excluded entirely.</td></tr>
    <tr><td>Act pillars for acts V and VI</td>
        <td>Only four pillars are named and canon does not map them to all six acts. Recorded as “none named” rather than invented.</td></tr>
    <tr><td>MetaHuman for the mobile cast</td>
        <td>Not a canon contradiction but a technical one: canon does not constrain character tech, but the iPhone 13 mini floor rules MetaHuman out. Recorded as derived.</td></tr>
  </table>

  <div class="call bad">
    <h4>The document's own admission</h4>
    <p style="margin:0 0 8px;padding-left:14px;border-left:2px solid var(--line2);
    color:var(--ink3);font-style:italic">“the available approved context confirms the 48-slot
    structure and several major story anchors, but it does not contain the full exact text of every
    mission or the six interludes… Arena must recover and transcribe the complete approved
    mission-by-mission canon from the latest source before authoring implementation scripts.”</p>
    <p style="margin:0"><b>45 of 48 missions carry the SOURCE RECOVERY REQUIRED marker.</b> Only
    {', '.join(str(n) for n in sorted(locked))} have locked anchors, and those are one-line
    descriptions rather than dossiers.</p>
  </div>
</section>

<section id="cast">
  <h2>Cast register</h2>
  <p class="lede">Ten named characters with exactly as much as canon gives. Each links to its
  individual visual slot below.</p>
  <table>
    <tr><th>Character</th><th>Slot</th><th>Role</th><th>What canon establishes</th><th>Appearance</th></tr>
    {''.join(f'<tr><td><b>{esc(n)}</b></td><td><a href="#c-characters"><code>{esc(cid)}</code></a></td>'
             f'<td>{esc(r)}</td><td>{esc(w)}</td>'
             f'<td style="color:var(--bad)">UNRECOVERED</td></tr>' for n, cid, r, w in CAST)}
  </table>
</section>

<section id="slots">
  <h2>Character slots</h2>
  <p class="lede">Ten individual slots, one per named character. All ten are empty. They are shown
  individually rather than as a category because “characters: unresolved” hides ten distinct
  production problems behind one label — and because the owner needs to see <em>how much</em> is
  missing, not just that something is.</p>
  <div class="call bad">
    <h4>Why there are no faces here</h4>
    <p style="margin:0">A fixer, a cop, a hacker and a don drawn from narrative roles would be ten
    invented faces presented as a starting point — and once an owner sees faces they tend to approve
    them. No aesthetic direction has been requested or assumed. What is known about each character is
    shown: their narrative role, the poly and texture budget they must live inside, and the fact that
    their face must carry 52 ARKit blendshapes.</p>
  </div>
  <div class="grid">{''.join(card(by_id[f'CHR-{i:02d}']) for i in range(1, 11) if f'CHR-{i:02d}' in by_id)}</div>
</section>
"""


    # Population archetypes grouped by district, rendered as compact chips. The rationale is stated
    # once at section level - repeating a paragraph 43 times buries the actual content.
    DISC_LABEL = {"crown-square":"Crown Square","harbor-row":"Harbor Row","neon-mile":"Neon Mile",
                  "hollows":"Hollows","foundry":"Foundry","ashfield":"Ashfield","all":"Every district"}
    groups = {}
    for a in pop:
        groups.setdefault(a["district"][0], []).append(a)
    order = ["crown-square","harbor-row","neon-mile","hollows","foundry","ashfield","all"]

    pop_groups = ""
    for d in order:
        items = groups.get(d, [])
        if not items: continue
        chips = "".join(
            f'<div class="pchip"><code>{esc(a["id"])}</code><span>{esc(a["name"])}</span></div>'
            for a in items)
        pop_groups += (f'<h3 class="grp">{esc(DISC_LABEL[d])} '
                       f'<span class="muted">&mdash; {len(items)} archetypes</span></h3>'
                       f'<div class="pchips">{chips}</div>')

    population_html = f"""
<section id="population">
  <h2>Population library <em>(generic)</em></h2>
  <p class="lede">A distinct category from the cast. These are <b>{len(pop)} unnamed urban archetypes</b>
  required by the districts as canon describes them &mdash; dockers, dealers, patrol officers,
  stallholders, plant workers, residents on stoops. <b>None of them is a character.</b> No name,
  history, faction or story role is implied anywhere in this section. They exist so a district can be
  staffed without repeating one body.</p>

  <div class="call ok">
    <h4>Why this section is not blocked, while the cast is</h4>
    <p style="margin:0">Missing narrative canon blocks the <b>ten named characters</b>, because their
    appearances are locked by a story that is not in any supplied document. It does not block a street
    population: an unnamed dockworker in Harbor Row needs no story to exist, only a body, a rig and a
    district to stand in. Deferring this work was a category error.</p>
  </div>

  <div class="call warn">
    <h4>What these entries honestly are</h4>
    <p style="margin:0">Each is a <b>production requirement</b>, not a sourced asset &mdash; which is
    why the register below marks them GENERIC rather than listing a purchase. No individual archetype
    has been separately bought or downloaded. What <i>does</i> exist is a supply route covering the
    whole series: the verified 123-character City People pack (POP-04) plus Reallusion bases for
    anything it cannot reach. They are deliberately shown without photography, because a stock crowd
    photo printed next to all 43 would imply they had been individually sourced.</p>
  </div>

  {pop_groups}
</section>
"""
    # ---------------------------------------------------------------- districts
    dhtml = []
    for (did, name, missions, boss, desc, sw, swnames, arch, snd, sec, trans, beh) in DISTRICTS:
        alist = [a for a in assets if did in (a.get("district") or [])]
        s = score(alist)
        cards = "".join(card(a) for a in alist)
        if not alist:
            cards = ('<div class="call bad" style="grid-column:1/-1"><h4>No district-specific asset</h4>'
                     '<p style="margin:0">Nothing matches this district closely enough to recommend.</p></div>')
        sws = "".join(f'<div class="sw"><i style="background:{c}"></i>{esc(n)}</div>'
                      for c, n in zip(sw, swnames))
        dhtml.append(f"""
<section id="d-{did}">
  <h2>{esc(missions.split('–')[0])} · <em>{esc(name)}</em></h2>
  <p class="lede">{esc(desc)}</p>
  <div class="dband">
    <div><dt>Missions</dt><dd>{esc(missions)}</dd></div>
    <div><dt>Power</dt><dd>{esc(boss)}</dd></div>
    <div><dt>Assets</dt><dd>{len(alist)} entries</dd></div>
    <div><dt>Visual completeness</dt><dd>{s['pct']}%</dd></div>
    <div><dt>Architecture</dt><dd>{esc(arch)}</dd></div>
    <div><dt>Soundscape</dt><dd>{esc(snd)}</dd></div>
    <div><dt>Security</dt><dd>{esc(sec)}</dd></div>
    <div><dt>Transport</dt><dd>{esc(trans)}</dd></div>
    <div><dt>Social behaviour</dt><dd>{esc(beh)}</dd></div>
  </div>
  <div class="swatches">{sws}</div>
  {cbar(s)}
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
                    f'Dossier, beats, dialogue, objectives and art still unrecovered.</div></div>')
        return (f'<div class="mcard"><div class="n">M{n:02d} · ACT {act}</div>'
                f'<h4>{esc(title)}</h4><div class="miss">SOURCE RECOVERY REQUIRED</div>'
                f'<div style="font-size:11px;color:var(--ink3);margin-top:5px">'
                f'No title, synopsis, beats, characters, location, objectives, encounters, '
                f'choices or cinematics available.</div></div>')

    mission_rows = []
    for act in range(1, 7):
        did = DISTRICTS[act - 1]
        nums = [(act - 1) * 8 + i for i in range(1, 9)]
        cells = "".join(mission_cell(n) for n in nums)
        mission_rows.append(f"""
<h3 class="grp">Act {act} · {esc(did[1])} · Missions {nums[0]:02d}–{nums[-1]:02d} · pillar: {esc(ACT_PILLARS[act])}</h3>
<p class="lede" style="margin-bottom:12px">{esc(did[4])}</p>
<div class="mgrid">{cells}</div>""")

    mission_objs = [a for a in assets if a["id"].startswith("MISSION-")]

    missions_html = f"""
<section id="missions">
  <h2>Missions &amp; interludes</h2>
  <p class="lede">All 48 mission slots and all six interlude slots, present and accounted for. Three
  carry a locked canon anchor; 45 carry the canon's own <b>SOURCE RECOVERY REQUIRED</b> marker.</p>

  <div class="call bad">
    <h4>What a per-mission visual breakdown would require</h4>
    <p style="margin:0 0 8px">Each mission needs nine visual fields: environment, key prop, vehicles,
    characters present, NPC population, animation set, sound design, cinematic requirements and
    mission-specific objects. All nine are empty for 45 missions because they depend on content that
    is in no supplied document.</p>
    <p style="margin:0">Inventing 45 mission briefs to fill these pages would have produced a far
    more impressive-looking encyclopedia and a worthless one — and would have seeded invented canon
    into a project whose whole discipline is not doing that.</p>
  </div>

  {''.join(mission_rows)}

  <h3 class="grp">Mission-critical objects — shown individually</h3>
  <p class="lede">The three anchored missions get their own entries rather than being folded into
  general props, because a mission-critical object is a different kind of requirement from street
  clutter.</p>
  <div class="grid">{''.join(card(a) for a in mission_objs)}</div>

  <h3 class="grp">Six playable interludes</h3>
  <div class="call bad">
    <h4>Entirely unrecovered</h4>
    <p style="margin:0">Canon confirms six interludes exist and must be genuine playable sequences
    rather than cutscenes, and that main plus interludes ≈128 minutes. It gives no titles, placement,
    playable characters, locations or mechanics. Six additional asset sets therefore cannot be
    quantified at all — no environment, no cast, no props, no audio, no animation. This is the single
    largest unknown in the inventory.</p>
  </div>
</section>
"""

    # ---------------------------------------------------------------- categories
    cats_html = []
    for c in CAT_ORDER:
        items = cat_items(c)
        s = score(items)
        filt = ""
        if len(items) > 2:
            filt = ('<div class="call" style="border-left-color:var(--line2)">'
                    '<span style="font-size:11.5px;color:var(--ink3)">Filter by type: '
                    + "".join(f'<button data-filter="{k}" style="background:none;border:1px solid '
                              f'var(--line2);color:var(--ink2);border-radius:20px;padding:2px 10px;'
                              f'font-size:10.5px;cursor:pointer;margin-right:5px">{lab}</button>'
                              for k, lab in [("all", "all"), ("DOWNLOADABLE_MODEL", "models"),
                                             ("ANIMATION_CLIP", "animation"),
                                             ("VISUAL_REFERENCE", "references"),
                                             ("CUSTOM_PRODUCTION", "custom"),
                                             ("UNRESOLVED", "unresolved")])
                    + '</span></div>')
        cats_html.append(f"""
<section id="c-{CAT_ID[c]}">
  <h2>{esc(c)}</h2>
  <p class="lede">{CAT_BLURB.get(c, '')}</p>
  {cbar(s)}
  {filt}
  <div class="grid">{''.join(card(a) for a in items)}</div>
</section>""")

    # ---------------------------------------------------------------- technical
    ta_rows = "".join(
        f"<tr><td><b>{esc(t['k'])}</b></td><td><code>{esc(t['v'])}</code></td>"
        f"<td>{esc(t['detail'])}</td>"
        f"<td style='color:var(--teal)'>{esc(t['status'])}</td></tr>"
        for t in tech["technical_assets"])

    def basis_col(b):
        col = "var(--teal)" if b["basis"] == "DERIVED" else "var(--bad)"
        return f"<td style='color:{col}'>{esc(b['basis'])}</td>"

    bh = "".join(f"<tr><td><b>{esc(b['k'])}</b></td><td><code>{esc(b['v'])}</code></td>"
                 f"<td>{esc(b['note'])}</td>{basis_col(b)}</tr>" for b in tech["budgets"])
    rework = "".join(f"<tr><td><b>{esc(r['asset'])}</b></td><td>{esc(r['problem'])}</td>"
                     f"<td>{esc(r['work'])}</td></tr>" for r in tech["reauthoring"])

    tech_html = f"""
<section id="techassets">
  <h2>Technical assets &amp; requirements</h2>
  <p class="lede">Skeletons, rigs, UVs, textures, materials, shaders, collision, LODs, physics,
  navmesh and optimisation. All figures marked <b style="color:var(--teal)">DERIVED</b>: the
  directive names the hardware but sets no numbers, and nothing here has been validated against a
  real asset on a real device.</p>
  <table>
    <tr><th>Requirement</th><th>Target</th><th>Why it matters</th><th>Basis</th></tr>
    {ta_rows}
  </table>
</section>

<section id="tech">
  <h2>Performance budgets</h2>
  <p class="lede">27 budgets, every one derived from the iPhone 13 mini floor and the Godot 4.7
  Mobile renderer's constraints.</p>
  <table>
    <tr><th>Budget</th><th>Proposed value</th><th>Reasoning</th><th>Basis</th></tr>
    {bh}
  </table>
  <div class="call bad">
    <h4>The floor device is the whole problem</h4>
    <p style="margin:0">The iPhone 13 mini runs an A15 with a 4-core GPU. Every budget above is set
    by that device, not the iPhone 16. A15 also thermally throttles within minutes under sustained
    load, so these numbers assume sustained rather than peak performance — exactly the condition
    under which a beautiful desktop-tuned asset fails.</p>
  </div>
</section>

<section id="rework">
  <h2>Re-authoring cost</h2>
  <p class="lede">The most under-estimated line in mobile production: almost nothing sourced for
  Unreal or Unity arrives usable in Godot on a phone.</p>
  <table>
    <tr><th>Asset class</th><th>Problem</th><th>Required work</th></tr>
    {rework}
  </table>
</section>
"""

    # ---------------------------------------------------------------- audio
    ab = "".join(f"<tr><td><b>{esc(b['k'])}</b></td><td><code>{esc(b['v'])}</code></td>"
                 f"<td style='color:var(--teal)'>{esc(b['basis'])}</td></tr>"
                 for b in tech["audio_budget"])
    al = "".join(f"<tr><td><b>{esc(x['layer'])}</b></td><td>{esc(x['spec'])}</td>"
                 f"<td>{esc(x['detail'])}</td>"
                 f"<td style='color:{'var(--warn)' if 'NOT SOURCED' in x['source'] else 'var(--ink3)'}'>"
                 f"{esc(x['source'])}</td></tr>" for x in tech["audio_plan"])

    audio_html = f"""
<section id="audioplan">
  <h2>Audio encyclopedia</h2>
  <div class="call bad">
    <h4>Audio is the category with zero visual completeness — by nature</h4>
    <p style="margin:0">Sound has no image, so no preview can prove it. Everything below is a
    <b>plan</b>: layers, sources and budgets. <b>No sound has been downloaded, curated or listened
    to in this environment.</b> Presenting a spec sheet as though it were a listened-to library would
    be exactly the kind of false claim this document exists to prevent.</p>
  </div>

  <div class="grid" style="margin-bottom:20px">
    {''.join(card(a) for a in cat_items("Audio"))}
  </div>

  <h3 class="grp">Layer plan</h3>
  <table>
    <tr><th>Layer</th><th>Spec</th><th>What it covers</th><th>Source state</th></tr>
    {al}
  </table>

  <h3 class="grp">Audio budgets</h3>
  <table>
    <tr><th>Budget</th><th>Proposed value</th><th>Basis</th></tr>
    {ab}
  </table>

  <div class="call warn">
    <h4>The strongest audio finding</h4>
    <p style="margin:0">Sonniss's GDC bundles are tens of gigabytes of professional SFX released
    free for commercial use with no attribution and no project limit — verified from the source page.
    They can carry every district soundscape. They do <b>not</b> cover voice or music, which are
    commissioning decisions, and the library explicitly prohibits AI/ML training use.</p>
  </div>
</section>
"""


    # ---------------------------------------------------------------- sounds
    by_cat = {}
    for x in sounds:
        by_cat.setdefault(x["category"], []).append(x)

    sound_blocks = []
    for cat in ["Footsteps", "Traffic", "Crowd", "Wildlife", "Weather", "Interiors"]:
        rows = "".join(
            f"<tr><td><code>{esc(x['id'])}</code></td>"
            f"<td><a href='{esc(x['url'])}' target='_blank' rel='noopener noreferrer'>{esc(x['name'])}</a></td>"
            f"<td>{esc(x['duration'])}</td><td>{esc(x['author'])}</td>"
            f"<td style='color:var(--teal)'>CC0</td></tr>"
            for x in by_cat.get(cat, []))
        sound_blocks.append(f"""
<h3 class="grp">{esc(cat)} · {len(by_cat.get(cat, []))} identified CC0 sounds</h3>
<table>
  <tr><th>ID</th><th>Sound</th><th>Length</th><th>Recordist</th><th>Licence</th></tr>
  {rows}
</table>""")

    sounds_html = f"""
<section id="sounds">
  <h2>Sound encyclopedia — individual sounds</h2>
  <p class="lede">{len(sounds)} specific, individually identified sounds with their own Freesound page,
  recordist, duration and licence. Not a list of libraries — actual sounds, each one step away from
  being auditioned.</p>

  <div class="call bad">
    <h4>They are not playable inside this document, and here is exactly why</h4>
    <p style="margin:0 0 8px">Freesound's preview CDN (<code>cdn.freesound.org</code>) is blocked from
    this environment. I constructed the preview URL pattern, tested it, and the request is refused at
    TLS before a single byte is returned — the same network policy that blocks every asset host here.
    So there is no embedded audio player in this document.</p>
    <p style="margin:0">What each row gives instead is a <b>direct listening reference</b>: click the
    sound name and it plays on Freesound, where the waveform, the CC0 licence and the recordist's notes
    are all visible. That is one click, not a download, and it is honest about what it is. Fabricating
    an audio link that 404s would have looked more complete and been worthless.</p>
  </div>

  <div class="call warn">
    <h4>Why every one of these is CC0</h4>
    <p style="margin:0">These were pulled under an explicit CC0 filter. Freesound's licence mix is a
    real hazard — the site's own FAQ states some sounds cannot be used commercially and many require
    credit. Filtering to CC0 removes the question entirely: public-domain dedication, no attribution,
    commercial use permitted. That is why this list is trustworthy as a set, rather than needing
    per-sound legal review.</p>
  </div>

  {''.join(sound_blocks)}

  <div class="call">
    <h4>What is still missing from audio</h4>
    <ul>
      <li><b>Voice</b> — ten leads, no recording, no casting. Not a sourcing problem.</li>
      <li><b>Music</b> — no score, no licensed tracks, no decision made.</li>
      <li><b>Weapons and combat impacts</b> — covered by the verified Sonniss library but no
      individual CC0 records pulled yet.</li>
      <li><b>Curator's pass</b> — these are candidates. Nothing has been listened to, trimmed,
      normalised or loop-pointed.</li>
    </ul>
  </div>
</section>
"""

    # ---------------------------------------------------------------- audit
    def cov_head(r):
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
    assert n_cov + n_partial + n_req_gap + n_derived == len(reqs)

    audit = f"""
<section id="audit">
  <h2>Completeness audit</h2>
  <p class="lede">Every canon requirement cross-referenced against the inventory. This is the section
  that decides whether the encyclopedia is finished, and it says it is not.</p>

  <div class="call warn">
    <h4>Headline</h4>
    <p style="margin:0">Of <b>{len(reqs)}</b> requirement groups: <b>{n_cov}</b> sourced,
    <b>{n_partial}</b> partially covered, <b>{n_req_gap}</b> unresolved, <b>{n_derived}</b> derived.
    Overall visual completeness is <b>{overall['pct']}%</b>. The encyclopedia is <b>not complete</b>,
    and cannot be, because 45 of 48 missions and all six interludes have no content to inventory
    against.</p>
  </div>

  <table class="audit">
    <tr><th>ID</th><th>Category</th><th>Requirement</th><th>Qty</th><th>Coverage</th></tr>
    {''.join(rows)}
  </table>

  <h3 class="grp">Cross-reference: canon entities → inventory</h3>
  <table>
    <tr><th>Canon entity</th><th>Count</th><th>In inventory</th><th>Result</th></tr>
    <tr><td>Main missions</td><td>48</td><td>48 slots; 3 with locked anchors</td>
        <td style="color:var(--bad)">45 unresolvable</td></tr>
    <tr><td>Interludes</td><td>6</td><td>0</td><td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Districts</td><td>6</td><td>6 with full environmental direction</td>
        <td style="color:var(--ok)">covered</td></tr>
    <tr><td>Named characters</td><td>10</td><td>10 individual slots, 0 with appearance</td>
        <td style="color:var(--bad)">appearance unresolvable</td></tr>
    <tr><td>District power figures</td><td>6</td><td>6</td><td style="color:var(--ok)">covered</td></tr>
    <tr><td>Factions</td><td>unknown</td><td>0</td><td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Signature systems</td><td>6</td><td>6 identified; unreliable HUD undefined</td>
        <td style="color:var(--warn)">partial</td></tr>
    <tr><td>Pillars</td><td>4</td><td>4 named; not mapped to all 6 acts</td>
        <td style="color:var(--warn)">partial</td></tr>
    <tr><td>Endings</td><td>4</td><td>4 named; 0 conditions known</td>
        <td style="color:var(--bad)">unresolvable</td></tr>
    <tr><td>Boss consequences</td><td>6</td><td>0 specified</td>
        <td style="color:var(--bad)">unresolvable</td></tr>
  </table>
</section>
"""

    ghtml = "".join(f"""
<div class="call {'ok' if g.get('closed') else 'bad'}">
  <h4>{esc(g['id'])} · {esc(g['title'])}</h4>
  <p style="margin:0 0 7px">{esc(g['detail'])}</p>
  <p style="margin:0 0 7px"><b>Impact:</b> {esc(g['impact'])}</p>
  <p style="margin:0;color:var(--ink3)"><b>What would close it:</b> {esc(g['needs'])}</p>
</div>""" for g in gaps)

    gaps_html = f"""
<section id="gaps">
  <h2>Unresolved requirements</h2>
  <p class="lede">{n_open} open and {n_closed} closed. Closed items are kept in the record rather than
  deleted, so the trail of what was blocked and what unblocked it survives. None is described as in
  progress and none is quietly dropped.</p>
  {ghtml}
</section>
"""

    rej_rows = "".join(
        f"<tr><td><b>{esc(r['item'])}</b></td><td>{esc(r['kind'])}</td>"
        f"<td>{esc(r['why'])}</td><td>{esc(r['action'])}</td></tr>" for r in rejected)

    rejected_html = f"""
<section id="rejected">
  <h2>Examined &amp; refused</h2>
  <p class="lede">{len(rejected)} candidates checked and deliberately not used. A catalogue that
  only shows its wins gives no way to tell whether a gap is real or simply unlooked-for.</p>
  <table>
    <tr><th>Item</th><th>Kind</th><th>Why refused</th><th>Action</th></tr>
    {rej_rows}
  </table>
</section>
"""

    inv = []
    for a in sorted(assets, key=lambda x: x["id"]):
        tcls, tlabel = TYPE_LABEL.get(a["type"], ("t-unres", "unresolved"))
        inv.append(f"<tr><td><code>{esc(a['id'])}</code></td><td>{esc(a['name'])}</td>"
                   f"<td><span class='tb {tcls}'>{tlabel}</span></td>"
                   f"<td>{esc(a.get('source',''))}</td>"
                   f"<td>{esc(a.get('licence',''))}</td>"
                   f"<td>{esc(a.get('price','—'))}</td>"
                   f"<td>{len(a.get('images') or [])}</td>"
                   f"<td><span class='st {st_class(a['status'])}'>{esc(a['status'])}</span></td></tr>")

    inv_html = f"""
<section id="inventory">
  <h2>Full inventory</h2>
  <p class="lede">Every registered entry in one table. Search filters live by name, source, ID,
  category, district or note.</p>
  <div style="margin:0 0 14px">
    <input id="q" placeholder="Search assets, sources, districts…" style="width:100%;max-width:460px;
      background:var(--bg3);border:1px solid var(--line2);border-radius:6px;color:var(--ink);
      padding:9px 13px;font-size:13.5px;outline:none">
    <span id="qcount" style="margin-left:11px;color:var(--ink3);font-size:12px"></span>
  </div>
  <table>
    <tr><th>ID</th><th>Entry</th><th>Type</th><th>Source</th><th>Licence</th><th>Price</th>
        <th>Imgs</th><th>Status</th></tr>
    {''.join(inv)}
  </table>

  <div class="call bad" style="margin-top:22px">
    <h4>Acquisition status: {n_acq}</h4>
    <p style="margin:0">No asset, animation, texture or sound has been downloaded, imported, rigged,
    converted, retargeted or tested. Archive downloads are blocked from this environment
    (<code>docs/OPEN_BLOCKERS.md</code> B-05) and acquisition follows approval anyway. The only files
    retrieved are the publisher preview images used throughout this document, which exist so the
    proposal can be seen rather than imagined.</p>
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
  <p class="tagline">A visual and technical representation of the entire proposed game: six
  districts, 48 missions, six interludes, ten named characters, crowds, wardrobe, rigs, vehicles,
  architecture, interiors, businesses, wildlife, vegetation, infrastructure, props, VFX, audio,
  interface, shaders and mobile performance — with every entry classified as a downloadable model,
  an animation, a visual reference, a commission or an unresolved requirement.</p>
  <div class="gate"><b>Status: pre-production.</b> Nothing built. Nothing acquired. Nothing approved.
  {len(assets)} entries catalogued, {n_imgs} real images, {overall['pct']}% visual completeness,
  {n_open} open items — and the incompleteness is stated rather than papered over.</div>
</header>
<div class="wrap">
<nav>{''.join(nav)}</nav>
<main>
{overview}
{dashboard}
{canon}
{population_html}
{''.join(dhtml)}
{missions_html}
{''.join(cats_html)}
{tech_html}
{audio_html}
{sounds_html}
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
    print(f"  assets={len(assets)} models={n_model} anim={n_anim} refs={n_ref} "
          f"custom={n_cust} unresolved={n_unres}")
    print(f"  images={n_imgs} completeness={overall['pct']}% reqs={len(reqs)} gaps={len(gaps)}")
    print(f"  coverage: sourced={n_cov} partial={n_partial} unresolved={n_req_gap} derived={n_derived}")


if __name__ == "__main__":
    build()
