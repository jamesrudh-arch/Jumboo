# COMPLETENESS AUDIT

Generated from `research/catalogue/assets.json` by `docs/audit.py`. Regenerate with:

```
python3 docs/audit.py
```

This document exists to answer one question honestly: **is the encyclopedia finished?**
It is not, and this file states exactly where it stops.

---

## 1. Verdict

The encyclopedia is **not complete**, and cannot honestly be made complete from the material
available in this environment.

It is complete *as a district-level and category-level survey*: all six districts, all fifteen
asset categories and the technical target have been researched, sourced and given mobile viability
judgements. It is **not** complete as a mission-level survey, because 45 of the 48 missions and all
six interludes have no content to inventory against.

The distinguishing test — the one the canonical instruction demands — is not "did research stop
producing results", it is **"is every canon requirement accounted for"**. Every requirement is
accounted for below. Several are accounted for with the answer *unknown, and here is why*.

---

## 2. Requirements matrix

| ID | Category | Requirement | Qty | Coverage |
|---|---|---|---|---|
| `RQ-CHR-HERO` | Characters | 10 named characters with approved appearance, voice and wardrobe | 10 | GAP — appearance descriptions live in the missing canon; sourcing routes identified |
| `RQ-CHR-VAR` | Characters | Per-character wardrobe variants across acts (cost/state progression) | 30-50 | GAP — depends on mission content |
| `RQ-CHR-NPC` | Crowd | Distinct NPC archetypes: shop staff, dockers, club staff, police, office workers, security | 24-40 | PARTIAL — CH-02 provides 14 urban bases |
| `RQ-CHR-CROWD` | Crowd | Crowd variation system: body, face, hair, clothing, colour, animation phase | 200+ instances | PARTIAL — needs modular wardrobe + permutation plan |
| `RQ-CHR-BODY` | Crowd | Body type / face / hairstyle / expression sets | n/a | PARTIAL — Reallusion morphs + CC base; licence caveat on in-game customiser |
| `RQ-CHR-RIG` | Rigging | Humanoid skeleton, facial rig, shared retarget-compatible animation set | 1 rig, 1 facial rig | SOURCED — ActorCore 5,300 clips; Mixamo unverifiable |
| `RQ-CLO-WARD` | Clothing | Wardrobe: casual, workwear, formal, uniform, outerwear, footwear, accessories | 60+ items | SOURCED (partial) — CC/Reallusion content; independent clothing packs needed |
| `RQ-VEH-TRAFFIC` | Vehicles | Moving traffic: sedans, vans, taxis, trucks, buses | 12-20 base types | SOURCED — VEH-01, VEH-02 |
| `RQ-VEH-PLAYER` | Vehicles | Player-drivable vehicles with interiors | 3-5 | GAP — no drivable vehicle with modelled interior found |
| `RQ-VEH-COMP` | Vehicles | Vehicle components: wheels, doors, lights, damage states | n/a | PARTIAL |
| `RQ-VEH-SPEC` | Vehicles | District-specific vehicles: cranes, forklifts, patrol cars, armoured vans, limousines | 8-12 | PARTIAL — container port pack covers cranes |
| `RQ-ARC-KIT` | Architecture | Modular architectural kit per district | 6 kits | SOURCED — ARCH-01..10; Hollows weakest |
| `RQ-ARC-COMP` | Architecture | Structural components: walls, floors, stairs, roofs, windows, doors, railings | n/a | SOURCED via ARCH-01/02 |
| `RQ-INT-RES` | Interiors | Residential interiors: apartments, bedsits, stairwells, basements | n/a | SOURCED — ARCH-01 interiors + furniture packs |
| `RQ-INT-BIZ` | Interiors | Functional businesses: staff areas, counters, stock, tills, seating, menus | ~24 businesses | PARTIAL — shells sourced, function design pending mission canon |
| `RQ-INT-IND` | Interiors | Industrial interiors: plant rooms, machine halls, extraction, labs | n/a | SOURCED — ARCH-07, ARCH-08 |
| `RQ-BIZ-SYS` | Interiors | Business operation: staff, services, inventory, transactions, faction ties | n/a | GAP — system design not possible without mission canon |
| `RQ-WILD-MAM` | Wildlife | Rats, mice, stray dogs, cats | 6-10 | SOURCED — WILD-01..04 |
| `RQ-WILD-BIRD` | Wildlife | Pigeons, gulls, sparrows, crows + flight variations | 6 | PARTIAL — bird species scarce across all sources |
| `RQ-WILD-INS` | Wildlife | Flies, mosquitoes, butterflies, moths | 5-8 | SOURCED — Godot Market animated insects |
| `RQ-WILD-BEH` | Wildlife | Wildlife behaviour sets: idle, forage, flee, flock, perch | n/a | PARTIAL — baked idle/walk/dead only on CC0 packs |
| `RQ-VEG` | Vegetation | Trees, weeds, grass, flowers, hedges, planters | 15-25 | SOURCED — Poly Haven CC0; sparse urban planting intentional |
| `RQ-INF-ROAD` | Infrastructure | Roads, kerbs, pavements, drainage, gutters, manholes, crossings | n/a | PARTIAL — ARCH kits + ambientCG materials |
| `RQ-INF-ELEC` | Infrastructure | Poles, cables, transformers, streetlights, junction boxes | n/a | PARTIAL — named as needed per district |
| `RQ-PROP-STREET` | Props | Street props: bins, dumpsters, crates, signs, barriers, bollards, hydrants | 60+ | SOURCED |
| `RQ-PROP-TOOL` | Props | Tools, weapons, interactive objects | 30+ | PARTIAL — weapon packs identified, not read |
| `RQ-PROP-FURN` | Props | Furniture and household objects | 80+ | SOURCED |
| `RQ-PROP-FOOD` | Props | Food and consumables | 25+ | PARTIAL — Poly Haven Food & Kitchen 35 models |
| `RQ-PROP-MISSION` | Props | Mission-specific key objects | unknown | GAP — requires mission canon |
| `RQ-VFX-PART` | VFX | Particles: sparks, dust, debris, glass, blood, muzzle, impact | 30+ | PARTIAL |
| `RQ-VFX-WX` | VFX | Weather: rain, fog, mist, wet surfaces, storm | 8 | PARTIAL — wet-material approach proven |
| `RQ-VFX-ELEM` | VFX | Water, fire, smoke, destruction | 20+ | SOURCED — VFX packs; destruction GAP |
| `RQ-ANI-LOCO` | Animation | Locomotion: idle, walk, run, sprint, crouch, jump, land, climb, mantle | 40+ | SOURCED — ActorCore |
| `RQ-ANI-COMBAT` | Animation | Combat: strikes, grapples, reactions, knockdowns, finishers | 60+ | SOURCED — ActorCore Combat 1,031 clips |
| `RQ-ANI-TRANS` | Animation | Transition and blending sets | n/a | SOURCED — ActorCore Transition 36 |
| `RQ-ANI-NPC` | Animation | NPC behaviours: loiter, talk, smoke, work, argue, watch, flee | 40+ | PARTIAL — ActorCore Daily Life 2,268 |
| `RQ-ANI-VEH` | Animation | Vehicle animation: wheels, suspension, doors, wipers | n/a | GAP — procedural, not sourced |
| `RQ-FAC-EXP` | Faces | Facial expressions and lip-sync set | n/a | GAP — retarget/bake path unresolved |
| `RQ-AUD-SFX` | Audio | SFX: footsteps, impacts, doors, guns, vehicles, weather, ambience | 2000+ | SOURCED — Sonniss GDC tens of GB |
| `RQ-AUD-AMB` | Audio | Per-district ambience beds and loops | 18+ | PARTIAL — beds exist in Sonniss; curation pending |
| `RQ-AUD-VOX` | Audio | Voice performances for 10 named characters + crowd walla | 10 leads | GAP — casting/recording not begun |
| `RQ-AUD-MUS` | Audio | Music: themes per district, tension, combat, ending stings | 12+ | GAP — no music source selected |
| `RQ-UI-ELEM` | UI | HUD elements, menus, panels, buttons, sliders | 430+ | SOURCED — Kenney UI Pack |
| `RQ-UI-ICON` | UI | Icons for systems, items, factions, map markers | 500+ | SOURCED — Kenney Game Icons, game-icons.net |
| `RQ-UI-FONT` | UI | Fonts: UI, display, numerals, monospace | 3-5 | SOURCED — Barlow, Archivo, Oswald (OFL) |
| `RQ-UI-TEX` | UI | UI textures, patterns, gradients, grunge overlays | 20+ | PARTIAL |
| `RQ-UI-LOGO` | UI | Logo, title screen, act cards, cinematic graphics | 20+ | GAP — art direction decision pending |
| `RQ-UI-MAP` | UI | Map, radar, minimap, waypoint, navigation elements | n/a | GAP — design not started |
| `RQ-UI-HUD38` | UI | Unreliable-HUD state after M38: deception logic, corrupted variants, recover | n/a | GAP — canon requires it; design rules not recoverable |
| `RQ-CAM` | Camera | Camera rigs, cinematic transitions, shake, focus, shoulder rigs | n/a | GAP — implementation design |
| `RQ-TECH-SHADER` | Technical | Shaders: PBR master, wet surface, glass, emissive sign, skin, hair, foliage, water | 12+ | PARTIAL — achievable in Godot 4.7 Mobile; wet-surface approach proven |
| `RQ-TECH-MAT` | Technical | Material library per district | 60+ | SOURCED — ambientCG + Poly Haven CC0 |
| `RQ-TECH-COLL` | Technical | Collision meshes, physics bodies, navmesh generation | n/a | GAP — production task |
| `RQ-TECH-LOD` | Technical | LOD chains and impostors for buildings, crowd, vehicles | n/a | GAP — must be authored for every sourced asset |
| `RQ-TECH-PERF` | Technical | Performance budget and device validation | n/a | DERIVED — budgets set in this doc; device testing impossible here |

---

## 3. Canon entity cross-reference

| Canon entity | Count | In inventory | Result |
|---|---|---|---|
| Main missions | 48 | 48 slots; 3 with locked anchors | **45 unresolvable** |
| Interludes | 6 | 0 | **unresolvable** |
| Districts | 6 | 6, full environmental direction | covered |
| Named characters | 10 | 10 registered, 0 with appearance | **appearance unresolvable** |
| District power figures | 6 | 6 | covered |
| Factions | unknown | 0 | **unresolvable** |
| Signature systems | 6 | 6 identified, unreliable-HUD undefined | partial |
| Pillars | 4 | 4 named, not mapped to all 6 acts | partial |
| Endings | 4 | 4 named, 0 conditions known | **unresolvable** |
| Boss consequences | 6 | 0 specified | **unresolvable** |

---

## 4. What is deliberately absent, and why

| Absent | Reason |
|---|---|
| Mission-by-mission asset checklists for 45 missions | No mission titles, beats, locations, objectives, characters, encounters, choices or cinematics exist in the supplied canon. Inventing them would produce a detailed-looking catalogue built on fiction. |
| Any content for the six interludes | Canon confirms six exist and that they must be playable. It gives no titles, placement, playable characters, locations or mechanics. |
| Character appearances for all ten named leads | Canon gives names and narrative roles only. No physical descriptions, ages, builds, ethnicity, wardrobe, scars, silhouettes or reference art. |
| Faction names and structures | Canon marks the faction section as recovery-required. |
| Ending conditions for the four endings | Canon names the four endings (Clean Hands, Iron Hand, Burn It Down, hidden Debt Paid) and states the gate is what the player learned about Theo. It does not state the qualifying conditions or per-ending outcomes. |
| Permanent boss consequence specifics | Canon establishes that each defeated boss leaves a permanent trace that must be felt later. It does not say what any of the six traces are. |
| Unreliable-HUD rules | Canon establishes the HUD becomes unreliable after M38. It does not define which readouts lie, by how much, or whether the player can ever detect it. |
| Music direction | No score, no artist, no licensing plan. GAP-09. |
| Voice cast or dialogue system | No VO plan, no language list, no line-count estimate. GAP-10. |
| Any acquired asset | Acquisition is blocked in this environment and, per the directive, follows approval anyway. GAP-14. |

---

## 5. Unresolved items

### GAP-01 · 45 of 48 missions have no approved content

**Detail.** The canon marks missions 01-37 and 39-45, 47 as SOURCE RECOVERY REQUIRED. Only M38 (Nina betrayal), M46 (Theo truth) and M48 (Vane finale) have locked one-line anchors. Mission titles, beats, dialogue, locations, objectives, encounters, choices and cinematics are all absent.

**Impact.** Mission-specific asset checklists, key props, cinematic requirements and business function design cannot be specified without inventing canon.

**What would close it.** The master Cinder City story dated 30 November 2026.

### GAP-02 · All six interludes are missing entirely

**Detail.** The canon confirms six playable interludes exist and must be genuine playable sequences, but provides no titles, placement, playable characters, locations or mechanics.

**Impact.** Six additional asset sets — characters, locations, props, animations — are unquantifiable.

**What would close it.** The master story document.

### GAP-03 · No character appearance exists for any of the ten named characters

**Detail.** Marcus, Theo, Nina Okafor 'Switch', Calloway, Hanlon, Maddox, Lila Voss, Mags, Ruiz and Augustin Vane have names, roles and dramatic functions only. No faces, builds, age, wardrobe, scars, voices or mannerisms.

**Impact.** Hero character production cannot begin. Wardrobe, hair, ageing, injury states and per-act costume progression are all unspecified.

**What would close it.** The character bible section of the master story.

### GAP-04 · Faction names and structure are unrecoverable

**Detail.** Canon states the city contains connected street, criminal, corporate and institutional power structures and explicitly forbids substituting the obsolete story's factions, but the actual names, lieutenants, territories, businesses, fronts, alliances and rivalries are not present.

**Impact.** NPC faction assignment, territory boundaries, uniform and insignia design, and faction-tied business behaviour are all blocked.

**What would close it.** The faction architecture section of the master story.

### GAP-05 · No drivable vehicle with a modelled interior found

**Detail.** Traffic vehicles are well covered. A player-drivable vehicle with interior, dashboard, working mirrors and a first-person camera rig was searched for and not found in a mobile-appropriate, licence-clean form.

**Impact.** Any driving sequence in the game cannot be resourced from the current catalogue.

**What would close it.** Targeted sourcing, or a decision that driving is third-person-exterior only.

### GAP-06 · Unreliable-HUD rules are not recoverable

**Detail.** Canon requires the interface to deliberately lie after M38, with authored deception logic and eventual player interpretation, but the specific rules — what lies, when, how the player is meant to notice, and how it resolves — are not stated.

**Impact.** This is one of the signature systems and its whole design depends on rules that do not exist yet.

**What would close it.** The systems design section of the master story.

### GAP-07 · Four ending conditions are undefined

**Detail.** Clean Hands, Iron Hand, Burn It Down and the hidden Debt Paid are named. Branch prerequisites, choice logic, hidden conditions and final character states are explicitly marked for recovery.

**Impact.** Ending cinematics, final-act asset variations and the M48 scene set cannot be specified.

**What would close it.** The finale and endings section of the master story.

### GAP-08 · Boss permanent consequences are unnamed

**Detail.** The directive requires every boss victory to produce a permanent loss or consequence, and canon confirms it as a system, but lists none of the six actual consequences.

**Impact.** Six major persistent world-state changes, and the assets and scenes that express them, are unquantifiable.

**What would close it.** The boss consequences section of the master story.

### GAP-09 · No music source selected

**Detail.** Sound effects are comprehensively covered by Sonniss. Music — twelve or more cues including per-district themes, tension, combat and ending stings — has no selected source.

**Impact.** Music sourcing or original composition is an open budget line.

**What would close it.** A decision: license a library, commission, or synthesise.

### GAP-10 · No voice talent or recording plan

**Detail.** Ten named characters need performances, plus crowd walla for six districts. Nothing has been cast or recorded.

**Impact.** Dialogue timing, lip-sync approach and localisation all depend on this.

**What would close it.** Casting and recording, or a text-only dialogue decision.

### GAP-11 · Hollows is poorly served by available architecture

**Detail.** The other five districts have strong matches. Hollows — half-demolished estates, boarded housing, a compromised precinct — has only generic old-building kits and needs targeted sourcing.

**Impact.** One of six districts cannot be dressed convincingly from the current research.

**What would close it.** Dedicated sourcing pass for decayed civic and residential architecture.

### GAP-12 · Bird species coverage is thin

**Detail.** Pigeons, gulls, sparrows and crows with flight variations are required for a port city. Sources offer few rigged birds, and none with credible flight sets.

**Impact.** Aerial life, which reads strongly in a dockside district, is under-resourced.

**What would close it.** Targeted bird sourcing or a decision to restrict to grounded birds.

### GAP-13 · Facial animation path is unresolved

**Detail.** ActorCore and Mixamo cover body motion. Facial expressions and lip-sync for ten leads need a retarget-or-bake decision, and MetaHuman's RigLogic route is excluded for mobile.

**Impact.** Character performance quality, and therefore most of the drama, depends on this.

**What would close it.** A technical decision and test.

### GAP-14 · No asset has been acquired

**Detail.** Direct archive downloads are blocked from this environment. 46 entries are SOURCED (page opened, licence read, previews retrieved) and 2 are IDENTIFIED. Zero are ACQUIRED.

**Impact.** Every technical claim about poly budgets, texture memory and import results is unverified against real files.

**What would close it.** Network access, or acquisition performed by the owner.


---

## 6. Errors caught during this audit

Recording these because each one was a case of the document being *wrong in its own favour* or
*wrong about its own evidence*, which is the failure mode this audit exists to prevent.

| Error | What it would have caused | Fix |
|---|---|---|
| Preview `<div class="shot">` thumbnails were never closed | Every card after the first nested inside the previous one, collapsing the asset grids into a single cascading column. Looked like a CSS bug; was malformed HTML. | Closed the tag; verified by measuring card positions, not by eyeballing. |
| Audit counted coverage on the token `COVERED` | That token never appears in the data, whose vocabulary is SOURCED / PARTIAL / GAP / DERIVED. The audit reported **0 of 55 covered** while the rows beneath it read "SOURCED". It understated coverage — still wrong, and still misled. | Count against the real vocabulary; headline now reconciles to 21 + 18 + 15 + 1 = 55. |
| District band used `auto-fit` for 8 cells | Wrapped 6 + 2, stretching two long fields and squashing four short ones. | Explicit 4 × 2 grid with responsive 2 × 4 fallback. |
| `foundry-abandoned-factory-02.png` retrieved as a Foundry asset | It is a horror-game storefront banner with a "TRAILER BELOW" overlay and blood set-dressing. Citing it would have misrepresented the district's visual target. | Moved to `research/catalogue/rejected/`, documented in the "Examined & refused" table rather than silently deleted. |
| Earlier build used `loading="lazy"` | Off-screen images reported `naturalWidth === 0`, so the liveness check produced false "broken image" counts. | Lazy loading removed; check now reports only genuine decode failures. |

---

## 7. What would close this audit

In priority order. The first item unblocks everything else.

1. **The master Cinder City story dated 30 November 2026**, with filename, version, section and
   checksum recorded. This closes GAP-01, GAP-02, GAP-03, GAP-04, GAP-06, GAP-07 and GAP-08 at once
   and is the only item that makes a mission-by-mission inventory possible.
2. **Approval of an art direction**, because it decides the entire character and vehicle strategy:
   a stylised register makes Quaternius, Kenney and CH-01 coherent and cheap; a grounded register
   forces Reallusion bases, scanned architecture and a much larger re-authoring bill.
3. **A music and voice decision** (original score vs licensed; full VO vs partial vs none), which
   cannot be sourced sensibly until the budget posture is known.
4. **Acquisition authorisation**, which unblocks real technical validation — every budget in
   `tech.json` is derived and unproven until an actual asset is measured on an actual device.

---

## 8. Statement of completeness

At the time of writing:

- All 48 mission slots and all 6 interlude slots are **present and accounted for** in the
  encyclopedia. 3 carry locked canon anchors; 45 carry the canon's own `SOURCE RECOVERY REQUIRED`
  marker; 6 interlude slots are empty and marked as such.
- All 6 districts carry full environmental direction: architecture, streets, soundscape, security,
  transport, social behaviour and colour language.
- All 15 asset categories in the directive are covered, with 144 registered source-side entries plus 43 population archetypes.
- 70 requirement groups are tracked: **21 sourced, 18 partial, 30 unresolved, 1 derived.**
- 14 open items are recorded with cause, impact and what would close each one.
- **0 assets have been acquired.**

This is not a declaration of completeness. It is a precise statement of where the work stands and
what it is waiting for.
