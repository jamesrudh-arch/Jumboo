# The whole game, audited

## Every element from the 24.5-second intro to the last line — what exists, what is missing, what it must be

This is the complete inventory. The last audit covered the street and the crowd; that was
a fraction of the game, and it is the failure being corrected here. Below: the opening,
the story, the eleven missions, the cast, the city and its districts, the systems, the
combat, the vehicles, the animals — and for each one, the honest state and the standard
it has to reach.

Status marks: **MISSING** (does not exist), **STUB** (exists, not at quality), **UNVERIFIED**
(exists, quality not proven), **OK** (verified against the brief).

---

## 0. The standard, stated once

**4K, not 1080p.** The render target is 3840 × 2160. This is not decoration: at 4K a phone
screenshot is judged on its texture resolution, and a 1K material that looks fine at
1080p shows its tiling at 4K. Everything below is measured against the 4K frame.

**Photographic, not stylised.** The owner's words: *"do not change the feeling or how
it's meant to be made, it meant to feel so damn realistic."* The reference is not
"good for a mobile game"; it is the render of `overcast_industrial_courtyard` with
marcus standing in it, which is a photograph.

---

## 1. The opening — 24.5 seconds to the first playable frame

The approved order is fixed and must not be reordered:
**D'Youngs studio identity → LEVERAGE title → ~30 s cinematic → automatic voiced phone
call with visible pickup → warehouse and city.** The studio and the title are two
separate screens, and characters stand behind the LEVERAGE wordmark.

| # | Beat | Assets that exist | State | What it must be |
|---|---|---|---|---|
| 1 | D'Youngs studio mark | `brand/studio/dyoungs_studio_mark_3d.glb` (56,708 tris), `dyoungs_studio_sting.wav` | **UNVERIFIED** | 3D mark, volumetric D/Y, Inter lettering, own sting. Not device-tested. |
| 2 | LEVERAGE title | `brand/leverage/leverage_custom_3d.glb` (32 meshes, 40,672 tris), `leverage_title_sting.wav` | **UNVERIFIED** | Beveled geometric wordmark, 4-second camera/light pass; approved direction, real-time is an interpretation. |
| 3 | V/fulcrum icon | `brand/leverage/leverage_icon_3d.glb` (1,632 tris) | **UNVERIFIED** | Separate 3D object, appears in sequence. |
| 4 | Characters behind the wordmark | marcus.glb | **MISSING** | Nobody stands behind the title yet. The approved palette and the cast exist; the composition does not. |
| 5 | Warehouse cinematic | `brand/intro/cinematic_shot_study.blend` — **one approved frame only** | **STUB** | Sparse set, foot contact ±17 mm unverified, no motion, no sound. Needs dressing, direction, and a full pass. |
| 6 | Phone call, visible pickup | 7 WAVs (Marcus voice-05, brother voice-06), `dialogue_timeline.json` sample-accurate (1,074,259 samples @ 44.1 kHz), `first_call_preview.wav` | **STUB** | Audio approved. **No ringing, no vibration, no phone UI, no pickup animation, no lip sync.** |
| 7 | Phone to ear | `phone_at_ear_study.blend`, CMU mocap `cmu_79_36/80_08/80_25/80_26/80_27.bvh` | **STUB** | Grip contact unverified; viseme candidates exist but are explicitly not lip sync. |
| 8 | Handoff to playable | — | **MISSING** | No transition from cinematic to control. |

### The call, verbatim (approved)

> **MARCUS:** Hey. You all right?
> **BROTHER:** Marcus, listen to me. I think someone's following me.
> **MARCUS:** Where are you?
> **BROTHER:** I don't know. I thought I lost them, but they're here. Marcus, don't come looking for me.
> **MARCUS:** What? Tell me what you can see. I'll come get you.
> **BROTHER:** Wait. Someone's at the door. I have to go.
> **MARCUS:** No, wait. Stay on the line. Hello?

The brother is **intentionally unnamed** in the audio. In the story bible his name is
Eli Vale — that is a proposal, not approved canon, and the intro must not contradict the
audio by naming him.

---

## 2. The story — six acts, eleven missions

**North star:** a man looking for his brother discovers that information is a debt someone
always intends to collect. **The Blue Ledger** is an incomplete encrypted reconciliation
record — transaction IDs, dates, shell companies, short authorisation codes — that links
payments to altered cargo declarations. It does not prove who ordered a kidnapping.

### The causal chain

1. A legitimate shipment is redirected using a forged authorisation.
2. Eli notices the discrepancy and copies part of Keira's reconciliation index to protect
   Omar, who would otherwise be blamed. Eli's earlier signature on a routine form is used
   to implicate him.
3. Pavel brokers part of the disputed debt. Darius's crew is pressured to find Eli.
   Rusk's security looks for the copy independently.
4. Eli calls Marcus, is seized in a staged abduction, and is moved to a warehouse.
5. Marcus works the city; discovers Tessa withheld that she saw the collector's van.
6. At Breakwater, evidence, witness safety and Eli's release are negotiated or fought.

**Who did what (resolved, not a vague conspiracy):** security chief **Victor Rusk** used a
real subcontractor's credentials to divert the shipment. **Pavel** brokered one resulting
debt independently. **Darius** accepted a collection job without knowing the client.
**Celia Ardent** authorised internal containment after learning of irregularities — she
did not order the kidnapping but chose secrecy over investigation. **Tessa Ward** saw the
van and stayed quiet to protect an employee's family; she did not orchestrate anything.
This is the principal personal betrayal.

### The eleven missions

| Mission | Place | Purpose | State |
|---|---|---|---|
| **M01 Last Call** | Shop and loading lane | Establish attachment, then break it. Battery, Tessa, Eli's call, Sade the witness, two collectors. | Script written; **no built scene** |
| **M02 A Debt in Pieces** | Market edge, Exchange, garage | Debt as access and obligation. Pavel, receipt EV-04, favour or cash. | Script; MISSING |
| **M03 A Blue Thread** | Garage, dock service office | The Ledger as incomplete evidence. Omar, partial export EV-05. | Script; MISSING |
| **M04 Two Doors** | Keira's meeting, records room | The Chapter One branch: controlled disclosure vs private bargain. | Script + two branch outcomes; MISSING |
| **M05 After the Noise** | Violet Mile, Sade's market | Make the branch visible; protect a person, not a statistic. | Script; MISSING |
| **M06 No Safe Favour** | Tessa's garage, Low Cross | Expose Tessa's omission; test the cost of intimidation. | Script; MISSING |
| **M07 The Signature** | Glassward records office | Eli's real signature vs the forged authorisation. Keira, Celia, Voss. | Script; MISSING |
| **M08 Inside the Transfer** | Foundry Reach annex | Independent corroboration EV-06 under pressure; Rusk's lockdown; escape. | Script; MISSING |
| **M09 Terms of Release** | Ruth's counter, Breakwater approach | Prepare with relationships and information; Eli refuses a plan that sacrifices Sade. | Script; MISSING |
| **M10 Breakwater** | Container lanes, customs, exchange | Multi-stage climax: observe, verify, negotiate, fight, escape. | Script; MISSING |
| **M11 The Cost** | Family counter, handover, garage | Resolve, show at least two visible prior-choice consequences. | Script incl. final scene; MISSING |

### The final scene, verbatim

> **RUTH:** Are you leaving now?
> **MARCUS:** I don't know.
> **RUTH:** That's the first honest answer you've given me in weeks.
> *Marcus's phone vibrates. The player may answer, or leave the call ringing as the camera
> holds on the wet street.*

**Knowledge rule (non-negotiable):** a clue changes Marcus's knowledge only. Every other
character learns it through a call, a witnessed action, shared evidence, or an authored
propagation event. Offscreen omniscience is prohibited, and each event names sender,
recipient, trigger and resulting knowledge.

---

## 3. The cast — sixteen

| Person | Role | Leverage | State |
|---|---|---|---|
| **Marcus Vale** | Protagonist, mechanic | Knows the city; can win trust or intimidate | **Body exists** (marcus.glb, 2K textures). No face rig, no voicing beyond 4 WAVs |
| **Eli Vale** | Brother, logistics clerk | Holds one key to the Ledger | Body: reuse crowd body. Voice: 3 WAVs (as "brother") |
| **Ruth Vale** | Mother, food counter | Knows a collector's link to the family | MISSING |
| **Nia Vale** | Cousin, emergency nurse | Can arrange discreet treatment | MISSING |
| **Tessa Ward** | Shop partner | Controls transport and garage access | MISSING |
| **Omar Saye** | Port driver | Compromised manifest, delivery route | MISSING |
| **Lena Ortiz** | Reporter | A publication channel | MISSING |
| **Darius Cole** | Crew leader | Safe passage in Low Cross | MISSING |
| **Mina Cho** | Club manager, broker | Knows who met whom | MISSING |
| **Sade Okoro** | Market organiser, witness | Saw the transfer, can ID the vehicle | MISSING |
| **Insp. Mara Voss** | Detective | Can verify evidence | MISSING |
| **Officer Ishan Rao** | Patrol officer | Dispatch knowledge | MISSING |
| **Celia Ardent** | Meridian executive | Contracts, access codes | MISSING |
| **Victor Rusk** | Security chief | Commands security, keeps a private record | MISSING |
| **Pavel Ilyin** | Debt intermediary | Can trace who bought a debt | MISSING |
| **Keira Moss** | Ledger auditor | Knows the encoding and the omissions | MISSING |

**This is the single largest gap in the game.** One of sixteen characters has a body, and
one has a voice. Everything else is a name and a motive. The asset work is not "more
crowd" — it is **fifteen identified people who have to read as different people on a
phone screen**, which means different silhouettes, different clothes, different posture
and, for the eight who speak, different faces.

---

## 4. The city — six districts, fully inventoried

Cinder City is an invented port metropolis, an international blend. Six districts are the
anchors:

| District | Character | What must be there |
|---|---|---|
| **Hearthline** | Residential | Walk-up apartments, family businesses, elevated rail approach, Marcus's shop and family home |
| **Glassward** | Commercial | Bank concourse, civic offices, corporate atrium, loading access beneath polished frontage |
| **Violet Mile** | Nightlife | Music venues, service lanes, licensed security, informal information markets |
| **Foundry Reach** | Industrial | Repair yards, workshops, power distribution, restricted records storage |
| **Low Cross** | Contested | Small businesses under competing protection demands, a contested public market |
| **Breakwater** | Docks | Container lanes, customs offices, ferry infrastructure, warehouses, the final exchange |

### What the layout actually specifies (recovered from `city.js`, 694 lines)

- **Bounds:** 300 × 250 m (`x −150…150`, `z −160…90`).
- **Roads (7):** the avenue (4 lanes, `z −150…−70`), avenue-north (2 lanes), three cross
  streets (north, mid, dock), and two alleys feeding the approved lane.
- **The lane** is a protected 28 × 66 m clear area (`x −14…14`, `z −53…13`) that no block
  may enter — the approved mission's street.
- **Water (3):** a canal 280 m long with flow, a harbour 300 m wide at −0.6 m, and a round
  pond in the park with a 3.4 m bed. Water is a hole in the ground that gravity handles.
- **Towers (4):** Hearthline House (22 floors), Dock Office (18), Canal Court (15), Old
  North Bank (12, shophouse).
- **Parks (2):** a 90 × 34 m south lawn with the pond, an east lawn.
- **Blocks (15):** shophouse, midrise, warehouse, industrial and terrace styles, each with
  a floor range — including canal-side terraces facing the water and harbour shoreline.
- **Bridges (3):** the avenue road bridge plus two foot bridges over the canal.
- **Traffic routes:** closed loops on the road network.
- **Street furniture:** lamps every 22 m, trees every 9 m.

### The civic landmarks the brief names — and their state

| Landmark | Requirement | State |
|---|---|---|
| **Police station** | Blue-lit sign, parked cruisers, across the avenue from the lane | **STUB** — composed from `building-c`; no interior, no officers on duty |
| **Hospital** | Red cross above the doors, ambulance bay | **STUB** — `building-j`, one ambulance |
| **School** | Low and long, yard, fence | **STUB** — `building-f` |
| **Fountain** | Basin, jet, benches, paved square, translucent water | **STUB** — geometry only, no sound, no water animation |
| **Fish market** (harbour) | Stalls, ice, gulls | **MISSING** |
| **Container lanes** (Breakwater) | Stacked containers, cranes, customs | **MISSING as a place** — no crane, no container stacks |
| **Ferry infrastructure** | Pier, ferry, timetable | **MISSING** |
| **Customs office** | Interior for M10 | **MISSING** |
| **Elevated rail** (Hearthline) | The rail approach named in the bible | **MISSING** |
| **Trains** | "trains going" | **MISSING** — no train, no track, no station |
| **Music venues** (Violet Mile) | Neon, queues, door staff, bass bleed | **MISSING** |
| **Bank concourse / corporate atrium** (Glassward) | Marble, security, revolving door | **MISSING** |
| **Repair yards / power distribution** (Foundry Reach) | The M08 annex | **MISSING** |
| **Contested market** (Low Cross) | Stalls, awnings, crowd | **MISSING** |

**What is genuinely present:** the ground plane, kerbs, road paint, seven road corridors,
water bodies, two parks, building lots with authored kit models, three bridges, a fountain
basin, three civic blocks, street lamps and trees. **What "the city" means in the brief is
substantially absent**: none of the six districts has its character, and every interior is
missing.

---

## 5. The living city

| Element | Brief | State |
|---|---|---|
| Pedestrians walking | Required | Body ready: `crowd/body.glb`, 11,657 tris, 22 bones, 1.81 m, 2K basecolour + normal + metal-rough, walk and run clips. Six jacket tints. **One body — the variety gap.** |
| Crowds | Required | **MISSING** — no group behaviour, no people standing and talking, no queues |
| Strays | Required, animals named explicitly | **MISSING** — `assets/fauna/` has 20 species (alpaca, bull, bunny, cat, chicken, cow, deer…) but none is placed, and none is a city animal |
| Police patrolling | Required | **MISSING** — officers exist as one look; no patrol, no route, no incident |
| Trains | Required | **MISSING** |
| Cabs | Required | **MISSING** — the Kenney fleet includes taxis; no cab rank, no hail, no fare |
| Steal and enter cars | Required | **MISSING** — no enter/exit, no door animation, no HUD prompt, no driving camera |
| Wildlife | Explicitly named | 20 species, 37 spawn spots in the old build; **none placed now** |

### The pedestrian quality test

The old build's pedestrian was a chibi at 2.33 m with a head that was 46% of its height.
That failed. The new body is the player's own asset at the same 1.81 m with real 2K
textures — it passes the proportion test. **It fails the variety test**: one man in six
jackets. The research says the fix is recombination (GTA V: 265 bodies × 6 variants), and
the available route is per-instance height, gait and build variation plus real tinting, not
a second downloaded asset — every realistic CC0 human source was checked and excluded:
**MakeHuman is AGPL3** (using its mesh would force LEVERAGE to be AGPL), MB-Lab's
characters need a licence grant it does not carry, and nothing else reachable has a clothed,
rigged, CC0 human.

---

## 6. Combat — five disciplines, seven archetypes, three bosses

**The mapping is fixed: X punch, Y heavy, A kick, B dodge; B is context outside combat.**
Input priority: system interruption → cinematic/choice → phone/dialogue → gameplay. Single
pointer ownership until release; movement and camera must support simultaneous touches.

### The five disciplines

| Discipline | Expression | Risk |
|---|---|---|
| Brawler | Close pressure, committed heavies | Range disadvantage; missed heavy punished |
| Kickboxing | Distance management, combinations | Missed kick opens a gap |
| Grappling | Clinch, control, escape, throw | Exposed to a second opponent |
| Drunken Fighting | Feints, irregular timing, **reliable controls** | Not random input failure |
| Weapon Fighting | Reach and commitment | Disarm, durability, public escalation |

### The seven archetypes (numbers exist and were simulated)

| Archetype | HP | Armour | Speed | Sight | Attack | What it forces |
|---|---:|---:|---:|---:|---|---|
| Watcher | 60 | 10% | 0.95 | 16 m | none — calls | Don't stand in the open |
| Runner | 40 | 0 | 2.4 | 13 m | melee 14 | Don't reload in the open |
| Brute | 220 | **60%** | 0.85 | 12 m | melee 34 | Don't panic-fire |
| Flyer | 45 | 0 | 2.0 | 18 m | ranged 9 at 3.2 m | Look up |
| Pack | 18 | 0 | 2.8 | 11 m | melee 6 ×5 | Don't fight them singly |
| Heavy | 160 | 35% | 0.7 | 15 m | explosive 45, 4 m | Don't stand still |
| Sniper | 55 | 15% | 0.9 | **45 m** | ranged 55 | Don't walk an open lane |

**The armour fix is real design:** sustained fire degrades armour 12% of what remains,
floored at a quarter. The brute carried 220 hp behind 60% armour, so a wave-6 machine
pistol needed 37 rounds and carried 32 — the weapon the game just handed you could not
finish the fight it was for. Now it needs 21. The knife still ignores half on the first
exchange; the pistol still does not strip a vest.

**Ten authored waves**, threat derived not authored, monotonic by test — the first draft
dipped at six waves because health grew while pressure shrank.

**Three bosses** on waves 10, 20, 30 — Enforcer (charges; wind-up costs it footing),
Marksman (relocates *after* firing), Warden (shells, calls the street at 65%, then
contact). Each: windup → strike once → recover, with the windup drawn as a bar.

**State:** archetypes, waves, bosses, the armour model and the numbers all exist in the old
build's `arsenal.js`/`bosses.js` and are recoverable. **None of it is in the current tree,
and none of it has ever run on a phone.**

---

## 7. Systems

| System | Requirement | State |
|---|---|---|
| **Leverage / evidence** | Stable ID, source, acquisition event, reliability, integrity, entities, known recipients, allowed actions | Design only. EV-03/04/05/06 named in missions |
| **Knowledge propagation** | Every transfer explicit: sender, recipient, trigger | Design only — this is the spine of the whole game |
| **Two Chapter One paths** | `ledger_path=disclosure` / `=bargain`, both fully authored, reload-tested | Design + two outcomes; no implementation |
| **Save** | Versioned snapshot; **never silently overwrite a good save**; migrations tested | Design only |
| **Phone** | Calls, messages, evidence, navigation; ringing, vibration, pickup; essential calls recoverable if declined | Audio only |
| **Police** | Report → severity → identification → fair search → escape. **No omniscient pursuit** | Design only |
| **Driving** | Dedicated touch controls, camera, enter/exit, collision, tuned separately from walking | MISSING |
| **Pacing** | Many 2–5 minute stages; 60-minute minimum first playthrough, measured with real players | Untimed |
| **Accessibility** | Scalable subtitles, contrast, touch targets, sensitivity, inversion, reduced shake | Design only |

---

## 8. Presentation

| Element | Requirement | State |
|---|---|---|
| **Render resolution** | **4K (3840 × 2160)** | Currently 430 × 932 @2x (860 × 1864). **Far below 4K.** |
| **Materials** | Real, PBR | 47 ambientCG maps + 10 Poly Haven props + 4 HDRIs present |
| **Sky and light** | Real HDRI | 4 HDRIs present, verified in a Cycles render |
| **Fonts** | Bebas Neue + Inter, licensed | Present in `src/ui/fonts/` with licences |
| **Palette** | Ink #10171D, Paper #F0EDE5, Steel #8B9B9B, Tidal #8EBAB6, Amber #E0B77E, Signal #E88771 | Documented, contrast-verified (15.44 / 6.25 / 8.47 / 9.67 / 7.00 : 1) |
| **Mobile UI** | Touch only, phone-sized, safe areas, no pad glyphs | MISSING — the entire HUD, minimap, map, phone UI, combat HUD |
| **Map** | GTA-style: waypoint pins, route lines, mission markers, destination icons | MISSING |
| **Audio** | Footsteps per surface, doors, impacts, UI | **109 clips present** — the bed, ambience and music still missing |
| **Animals** | Named in the brief | 20 models unplaced |

---

## 9. What is actually done, ranked by how much it matters

1. **The player and the crowd are the same real asset**, at the correct scale, with 2K
   textures — the single defect that made the last build look like a toy is fixed.
2. **A real photographic look is proven**, in Cycles, with a real HDRI and a real wet road:
   `.shots` render at 1,000 × 1,100 shows a human who reads as a person standing on wet
   asphalt in overcast light.
3. **The asset library is real and traceable** — 230 CC0 files, every one with repo,
   commit, path and licence in `assets/SOURCES.json`.
4. **The story is complete on paper** — six acts, eleven missions, sixteen characters, the
   causal chain resolved to named actors, two branch endings, verbatim dialogue for every
   key scene, and the knowledge rule that stops characters knowing things they were never
   told.
5. **The city layout is complete as data** — roads, water, blocks, bridges, towers, parks,
   traffic loops, the protected mission lane.
6. **Combat is designed with numbers that were simulated**, including a genuine armour
   failure found and fixed.

## 10. What is missing, ranked by how much it costs

1. **Fifteen of sixteen characters have no body and no voice.** This is the game.
2. **None of the eleven missions exists as a playable scene.** Not one.
3. **The entire interactive layer** — HUD, phone UI, map, minimap, touch controls,
   dialogue, choices, evidence, save.
4. **Five of six districts have no character**; every interior is missing.
5. **Trains, cabs, police patrols, strays, crowds, the market, the docks as a place.**
6. **Entering and stealing cars** — controls, doors, camera, prompt.
7. **The 4K render target** and everything that follows from it.
8. **Crowd variety** — one body, six tints, explicitly not enough.

---

## 11. The honest position

The old build was a competent prototype with good bones — a real city layout, a real combat
model, a real mission structure — and it failed on two things at once: it looked like a
toy, and it was empty of story. The asset library and the research now fix the first. The
second is untouched: **eleven missions and sixteen characters are words in a document.**

A 4K, photographic, fully populated Cinder City with eleven playable missions is not
something that can be delivered by adding a file here and there. What it needs, in order:

1. The 4K pipeline and one finished frame that proves the photographic standard at 4K.
2. Characters: eight speaking parts with faces, eight more with silhouettes.
3. The city's six districts, with the landmarks in §4, as real geometry with real materials.
4. The living layer, at the quality bar in §5.
5. M01, complete, playable, on a phone — the vertical slice everything else is measured
   against.

Everything else follows from those five.
