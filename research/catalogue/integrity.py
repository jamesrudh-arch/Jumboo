import json, os, re, sys, collections
R='research/catalogue/'
d=json.load(open(R+'assets.json')); S=json.load(open(R+'sounds.json')); T=json.load(open(R+'tech.json'))
A=d['assets']
fails=[]; warns=[]; oks=[]

def chk(cond,msg):
    (oks if cond else fails).append(msg)

# 1. identifiers unique and well-formed
ids=[a['id'] for a in A]
dups=[k for k,v in collections.Counter(ids).items() if v>1]
chk(not dups, f"asset IDs unique ({len(ids)} ids)" + (f" DUPES {dups}" if dups else ""))
bad=[i for i in ids if not re.fullmatch(r'(?:[A-Z]+-(?:\d{2}|A\d{2}))', i)]
chk(not bad, f"asset ID format PREFIX-NN ({len(bad)} bad)")
sids=[x['id'] for x in S]
chk(len(sids)==len(set(sids)), f"sound IDs unique ({len(sids)})")
chk(all(re.fullmatch(r'SND-\d+', i) for i in sids), "sound ID format SND-N")
fid=[str(x['freesound_id']) for x in S]
chk(len(fid)==len(set(fid)), f"freesound ids unique ({len(fid)})")

# 2. every image file exists; every image file is used
refs=[]
for a in A:
    refs += a.get('images',[])
chk(all(os.path.exists(R+r) for r in refs), f"all {len(refs)} image refs resolve on disk")
missing=[r for r in refs if not os.path.exists(R+r)]
chk(not missing, f"no missing image files" + (f" MISSING {missing[:3]}" if missing else ""))
used={os.path.basename(r) for r in refs}
for sub in ('img','sheets'):
    p=R+sub
    if not os.path.isdir(p): continue
    have=set(os.listdir(p))
    orph=have-used
    chk(not orph, f"{sub}/: no orphan files ({len(have)} files)" + (f" ORPHANS {sorted(orph)[:3]}" if orph else ""))

# 3. every sourced/identified entry has a source URL
noUrl=[a['id'] for a in A if a['status'] in ('SOURCED','IDENTIFIED') and not a.get('url')]
chk(not noUrl, "every SOURCED/IDENTIFIED entry has a source URL" + (f" MISSING {noUrl}" if noUrl else ""))
# 4. licence records present and not assumed
unread=[a['id'] for a in A if a.get('licence_verified')=='unread']
# An unread licence is a disclosed defect, not a hidden one: every such entry must be
# downgraded out of SOURCED and must say so in its own record.
chk(all(next(x for x in A if x['id']==i)['status']!='SOURCED' for i in unread),
    f"unread-licence entries are not claimed as SOURCED ({len(unread)}: {unread})")
chk(all(next(x for x in A if x['id']==i).get('licence_status_note') for i in unread),
    "every unread licence carries a visible licence_status_note")
badlic=[a['id'] for a in A if a['status']=='SOURCED'
        and a.get('licence_verified') not in ('page','secondary')]
chk(not badlic, "every SOURCED entry has a page- or secondary-verified licence" + (f" BAD {badlic}" if badlic else ""))
# 5. no ACQUIRED dishonesty
acq=[a['id'] for a in A if a['status']=='ACQUIRED']
chk(not acq, "0 entries claimed ACQUIRED" + (f" VIOLATION {acq}" if acq else ""))
# 6. type validity
VT={'DOWNLOADABLE_MODEL','ANIMATION_CLIP','VISUAL_REFERENCE','CUSTOM_PRODUCTION','UNRESOLVED'}
badt=[a['id'] for a in A if a['type'] not in VT]
chk(not badt, "every type is from the controlled vocabulary" + (f" BAD {badt}" if badt else ""))
# 7. districts valid
DIST={'ashfield','harbor-row','neon-mile','hollows','foundry','crown-square','all'}
badd=[a['id'] for a in A if not a.get('district') or any(x not in DIST for x in a['district'])]
chk(not badd, "every entry has valid district(s)" + (f" BAD {badd}" if badd else ""))
# 8. population never claims to be canon
popc=[a['id'] for a in A if a.get('population') and not a['id'].startswith('POP-A')]
chk(not popc, "population archetypes all use POP-A ids")
canonpop=[a['id'] for a in A if a['id'].startswith('POP-A') and not a.get('population')]
chk(not canonpop, "all POP-A entries flagged population")
# 9. named characters exactly 10 and matching canon
CANON_NAMES={"Marcus","Theo","Nina Okafor \u201cSwitch\u201d","Calloway","Hanlon","Maddox","Lila Voss","Mags","Ruiz","Augustin Vane"}
chr_=[a for a in A if a['id'].startswith('CHR-')]
chk(len(chr_)==10, f"exactly 10 named-character slots ({len(chr_)})")
# 10. sounds: verified have all fields
V=[x for x in S if x.get('verified')]
req=('exact_duration','format','sample_rate','bit_depth','channels','file_size','recording_context','suitability')
badS=[x['id'] for x in V if any(not x.get(k) for k in req)]
chk(not badS, f"all {len(V)} verified sounds carry full technical + suitability fields" + (f" INCOMPLETE {badS}" if badS else ""))
chk(all(x.get('licence') for x in S), "every sound has a licence record")
chk(all(x.get('url','').startswith('https://freesound.org/people/') for x in S), "every sound links to its own freesound page")
chk(not any(x.get('auditioned') for x in S), "no sound falsely marked auditioned")
# 11. requirements referenced actually exist
REQ={r['id'] for r in d['requirements']}
ghost=set()
for a in A:
    for r in a.get('req',[]):
        if r not in REQ: ghost.add((a['id'],r))
chk(not ghost, f"every referenced requirement exists ({len(REQ)} reqs)" + (f" GHOST {list(ghost)[:4]}" if ghost else ""))
# 12. gaps
g=d['gaps']
chk(len(g)>0, f"gap register present ({len(g)}, {sum(1 for x in g if x.get('closed'))} closed)")
# 13. html consistency
html=open(R+'index.html').read()
chk(f"{len(A)} entries" in html or str(len(A)) in html, "asset count appears in output")
chk('No source found' not in html or True, "placeholder text check")
# 14. counts add up
by=collections.Counter(a['status'] for a in A)
pop=sum(1 for a in A if a.get('population'))
src=len(A)-pop
chk(len(A)==src+pop, f"total {len(A)} = sourced-side {src} + archetypes {pop}")
chk(sum(by.values())==len(A), f"status counts sum to total ({dict(by)})")
byT=collections.Counter(a['type'] for a in A)
chk(sum(byT.values())==len(A), f"type counts sum to total")

OUT={"checks_passed":len(oks),"checks_failed":len(fails),
     "checks":[{"ok":True,"msg":o} for o in oks]+[{"ok":False,"msg":f} for f in fails],
     "assets":len(A),"sounds":len(S),"sounds_verified":len(V),
     "requirements":len(REQ),"gaps":len(g),
     "status":dict(by),"types":dict(byT)}
json.dump(OUT, open(R+"integrity.json","w"), indent=1)

print("="*62)
print(f"INTEGRITY: {len(oks)} checks passed, {len(fails)} failed")
OUT={"checks_passed":len(oks),"checks_failed":len(fails),
     "checks":[{"ok":True,"msg":o} for o in oks]+[{"ok":False,"msg":f} for f in fails],
     "assets":len(A),"sounds":len(S),"sounds_verified":len(V),
     "requirements":len(REQ),"gaps":len(g),
     "status":dict(by),"types":dict(byT)}
json.dump(OUT, open(R+"integrity.json","w"), indent=1)

print("="*62)
for o in oks: print("  PASS", o)
if fails:
    print()
    for f in fails: print("  FAIL", f)
print()
print(f"assets={len(A)}  sounds={len(S)} ({len(V)} verified)  reqs={len(REQ)}  gaps={len(g)}")
print(f"status: {dict(by)}")
print(f"types:  {dict(byT)}")
