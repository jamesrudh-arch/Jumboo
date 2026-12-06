# Cinder City — placement bible

## Where every last thing goes, and which file it comes from

Status: **proposed placement, not approved.** Nothing here is built. This is the sheet you approve
before a single object is placed, and it is the first version of it that was checked against the
actual files rather than written from memory.

**Every inventory number below was verified by listing the directory.** The first draft of this
document claimed "70 props" and "21 fauna species" and "six tints of a crowd body". All three were
wrong. The corrections are recorded in §7, because a placement sheet built on invented inventories
is worse than no sheet.

---

## 0. The five decisions that fix everything else

| # | Decision | Chosen | Why this and not the alternative |
|---|---|---|---|
| 1 | **Which real city is Cinder City's body?** | **Port Harcourt, Lagos and Rotterdam, blended** | The brief says international blend and the story is a port story. Port Harcourt for wet heat, market density, oil-money next to unpainted concrete. Lagos for infrastructure scale and the informal economy under it. Rotterdam for container geometry and the overcast North Sea light the approved HDRI already matches. |
| 2 | **What season, what hour?** | **Late wet season, 06:40, overcast after rain** | The approved opening is overcast. Wet ground is the biggest realism multiplier per unit of work: it doubles every light, gives the camera a reflection to read, and `road-wet` is already in the library. |
| 3 | **What is the scale unit?** | **1 unit = 1 metre. Characters 1.72–1.87 m** | The character glb imports in centimetres and must be scaled 0.01. This single fact broke every render before it was found (§7). |
| 4 | **How tall is a storey?** | **3.2 m residential, 4.2 m commercial ground floor** | A 5-floor walk-up is 16 m. It matters because the phone sits 30 cm from the eye — scale errors read instantly at that distance. |
| 5 | **What is the light rig?** | **One HDRI plus three practicals: sodium lamps, shop fluorescents, phone screen** | `overcast_industrial_courtyard_1k` is the sun. Everything else is a practical. Night scenes are lit by what the city actually owns. |

---

## 1. What the library actually contains

| Category | Real count | What it is | Quality |
|---|---:|---|---|
| `assets/materials/` | 47 | 14 PBR sets: asphalt, brick, concrete, facade, grass, ground, metal, paving a/b/c, road dry/north/wet, sign | **Photographic, 1K–2K.** The best thing in the library |
| `assets/props/` | **10** | aircon, barrier, flood-light, hydrant, manhole, power-box, security-camera, utility-box, wall-lamp, wet-floor-sign | **Photographic (Poly Haven).** High, but only ten |
| `assets/sky/` | 4 | HDRIs, including overcast industrial courtyard | Photographic |
| `assets/kenney/` | 730 files | Furniture, interior kit, some city | Stylised low-poly |
| `assets/kaykit_city/` | 42 | Buildings A–H, roads, cars ×5, streetlight, traffic lights, bench, dumpster, hydrant, watertower | Stylised low-poly, clean |
| `assets/kit/` | 54 | Same KayKit set, `.gltf` | Duplicate of `kaykit_city` |
| `assets/city/` | 146 | A Brazilian city pack (Portuguese names): houses, school, library, boats, bikes, roads, trees, capybara | Stylised low-poly, **wrong climate** |
| `assets/vehicles/` | 28 | 14 real-world vehicles: sedan, taxi, SUV, luxury SUV, hatchback, sports, delivery ×2, police, ambulance, fire, garbage, race ×2 | Stylised but **correctly proportioned** |
| `assets/fauna/` | 20 | Skinned animals incl. cat, dog, pigeon, rat | Stylised low-poly |
| `assets/characters/` | 40 | **Modular human kit**: 1 body, 3 tops, 2 bottoms, 2 boots, 6 hair, 2 beards, 3 hats, 1 backpack, 6 tools, **9 animation sets** | Stylised low-poly, rigged, 23 bones |
| `assets/crowd/` | 2 | `body.glb` — **the same asset as Marcus** | Photographic |
| `assets/arsenal/` | 94 | Weapons and ammo | Stylised |
| `assets/audio/` | 91 | Footsteps on 4 surfaces, doors, cloth, impacts, the 7 approved call clips | Real recordings |

**The honest summary:** the *materials, sky and the ten props* are photographic and excellent. The
*objects* — buildings, vehicles, people — are overwhelmingly stylised low-poly kits. That gap is
the central problem of the art direction, and no amount of placement solves it. It is addressed in
§7.

---

## 2. Districts — the six, with real geography

Each district is defined by what it **does**, because a district is an economy, not a colour.

### 2.1 Hearthline — repair economy

**Reference:** the older grid behind Port Harcourt's Aggrey Road — two-storey shophouses, roller
shutters, balconies used for storage, surface-mount wiring added after the building.

| Slot | Source | State |
|---|---|---|
| Marcus and Tessa's shop | Assembled — no single model | **No asset** |
| Loading lane, 6 m service lane | Design: `x −14…14, z −53…13` | Layout only |
| Family home, 3-storey walk-up | `kaykit_city/building_C` + external stair | Kit exists |
| Elevated rail approach | **Nothing** | **Missing — named in the brief** |
| Shopfront row ×12 | `kaykit_city/building_A…H` | 8 types, need variety by dressing |
| Street lamps | `kaykit_city/streetlight.glb` | Exists, stylised |
| Parked vehicles | `vehicles/sedan`, `delivery`, `taxi` | Exists |

### 2.2 Glassward — money and paperwork

**Reference:** Lagos Island's Marina — glass towers over a street that is still a wet market at
ground level.

| Slot | Source | State |
|---|---|---|
| Meridian tower | `kaykit_city/building_G`/`H` stacked | Kit, needs a real curtain-wall material |
| Bank concourse | **Nothing** | **Missing interior** |
| Records annex | `kaykit_city/building_E` | Kit |
| Civic plaza, fountain | Fountain geometry only (design) | **Missing** |
| Security: turnstiles, cameras | `props/security-camera.glb` only | Partially |

### 2.3 Violet Mile — nightlife and information

**Reference:** Obalende at night with Witte de Withstraat frontage — narrow, neon, door staff, bass.

| Slot | Source | State |
|---|---|---|
| Mina's club | Assembled | **No asset** |
| Venues ×4 | `kaykit_city/building_A…D` | Kit |
| Service lanes | Assembled | Layout |
| Night market, 20 stalls | `props/barrier`, `kenney/` furniture | Thin — needs stall awnings |
| Food stalls ×6 | `kenney/` | Kit |

### 2.4 Foundry Reach — industrial

**Reference:** Trans-Amadi — repair yards, fabrication sheds, a substation behind a fence, haze.

| Slot | Source | State |
|---|---|---|
| Repair yards ×3 | `kaykit_city/building_E`, `kenney/` | Kit |
| Fabrication shed | `kaykit_city/building_F` | Kit |
| Power substation | `props/power-box.glb`, `props/utility-box.glb` | **Only a box — no transformers** |
| Scrap yard | `vehicles/` stacked | Exists |
| Chimney / flare | **Nothing** | **Missing** |

### 2.5 Low Cross — contested

**Reference:** Port Harcourt's Mile 3 — dense, low, busy, protection rackets operating openly.

| Slot | Source | State |
|---|---|---|
| Public market, 40 stalls | `kenney/` + `props/barrier` | Thin |
| Small businesses ×20 | `kaykit_city/building_A…H` | Kit |
| Community hall | `kaykit_city/building_H` | Kit |

### 2.6 Breakwater — the docks

**Reference:** Rotterdam's Maasvlakte for container geometry, Onne for decay and heat.

| Slot | Source | State |
|---|---|---|
| Container stacks | **Nothing** | **The single most important missing asset** |
| Gantry cranes ×3 | **Nothing** | **Missing** |
| Customs office | Assembled | **No asset** |
| Ferry pier and terminal | `city/barco_pesca.glb` (a fishing boat), `city/canoa.glb` | **Not a ferry** |
| Warehouses ×5 | `kaykit_city/building_E/F` | Kit |
| Fish market | `kenney/` + `fauna/SK_Pigeon.glb` | Thin |
| Quay: bollards, fenders, ladders | **Nothing** | **Missing** |

---

## 3. Interiors — where the game actually happens

The old build had **no interiors**. Every mission after M01 is inside one. This is a bigger hole
than the cast.

| Interior | Mission | Required | State |
|---|---|---|---|
| Marcus and Tessa's shop | M01, M06, M11 | Lift, bench, shelves, kettle, radio, shutter | **Not built** |
| Tessa's garage | M06 | Lift, pit, work-order board, tyre rack | **Not built** |
| Pavel's office | M02 | Desk, ledgers, chair, street window | **Not built** |
| Dock service office | M03 | Route binders, terminal, key rack, time clock | **Not built** |
| Records room | M04 | Shelving, index cabinet, terminal, one exit | **Not built** |
| Keira's meeting point | M04 | One table, two chairs, nothing else | **Not built** |
| Mina's back room | M05 | Sofa, sink, locked door, sealed window | **Not built** |
| Ruth's counter | M09, M11 | Counter, pots, stools, till, photographs | **Not built** |
| Records annex | M08 | Server racks, cold aisle, terminal, loading door | **Not built** |
| Customs office | M10 | Counter, holding room, manifest desk, radio | **Not built** |
| Container interior | M10 | Empty, one bulb, a chair, a bucket | **Not built** |

**Rule for all of them:** an interior is not a box with a door. It is a room someone works in —
wear, clutter, a light that is not the ceiling, and something on the wall that is not a poster. The
materials for this already exist and are the library's strongest asset.

---

## 4. Vehicles — 14, and where each belongs

| Model | Where | Whose |
|---|---|---|
| `sedan.glb` | Everywhere — the default car | Ambient |
| `taxi.glb` | Violet Mile, Glassward ranks | Cab rank ×4 |
| `hatchbackSports.glb` | Low Cross | Darius's crew |
| `suv.glb` | Glassward car park | Corporate |
| `suvLuxury.glb` | Meridian executive entrance | Celia's car |
| `delivery.glb` | Hearthline lane, Breakwater | **The damaged van in M01** |
| `deliveryFlat.glb` | Breakwater, Foundry Reach | Port freight |
| `police.glb` | Outside the station, patrolling | Voss and Rao |
| `ambulance.glb` | Hospital bay | Nia's world |
| `firetruck.glb` | Station yard, one | Ambient |
| `garbageTruck.glb` | 06:00 route | The city at work |
| `sedanSports.glb` | Violet Mile, one, parked badly | |
| `race.glb`, `raceFuture.glb` | **Exclude** | Wrong world |

**The van detail that matters:** Sade describes *"back corner dented, blue tarp over the cargo."*
The base model has neither. That dent and tarp are the mission's first real clue and must be
modelled onto the vehicle.

---

## 5. Characters — the real answer

This is the section I had wrong, and the correction matters more than the rest of the document.

**There is exactly one real clothed human in the library.** `assets/crowd/body.glb` and
`assets/marcus.glb` are the same asset: mesh `char1`, 22 joints, 2K basecolour + metallic-roughness
+ normal, walk and run clips. I had described them as providing crowd variety. They do not — they
are one man.

**There is also a modular human kit** — `assets/characters/kit/` — which is the only route to a
varied cast:

| Part | Files | Count |
|---|---|---|
| Body | `kit/body/Body.glb` — 23 bones, skin material, separate eye/brow/mouth meshes | 1 |
| Tops | `top_tee`, `top_long`, `top_tunic` | 3 |
| Bottoms | `bottom_trousers`, `bottom_shorts` | 2 |
| Footwear | `boots_low`, `boots_tall` | 2 |
| Hair | `short`, `long`, `bun`, `ponytail`, `tousled`, `balding` | 6 |
| Beards | `short`, `long` | 2 |
| Hats | `beanie`, `cap`, `straw` | 3 |
| Carry | `back_pack` | 1 |
| Tools | axe, hammer, net, pickaxe, rod, spoon | 6 |
| **Animations** | 9 sets: Melee, Ranged, General, Movement Basic, Movement Advanced, Simulation, Special, Tools, Ours | **9** |

Recombination gives roughly 3 × 2 × 2 × 6 × 3 × 3 ≈ 650 body variants before any texture work.

**But it is low-poly and cartoon-proportioned.** At 0.5 m — phone distance — it will read as a
stylised character, not a person. That is the decision this sheet cannot make for you:

> **One photographic man, or a full stylised cast?**

| Option | What you get | Cost |
|---|---|---|
| **A — photographic, one person** | Marcus looks real. Every other character is Marcus tinted and re-dressed | No new assets; looks wrong the moment two named characters share a frame |
| **B — stylised cast** | 16 distinct people from the kit, all consistent with each other | Marcus stops matching them; the approved Marcus look is abandoned |
| **C — hybrid** | Marcus photographic, everyone else stylised | Two art styles in one frame — visible immediately |
| **D — commission or buy eight faces** | Sixteen real people | Money; and it breaks free-to-use |

My recommendation is **B for the world, A for Marcus's own scenes**, with the caveat that C is
visible and I will not pretend otherwise. This needs your decision before character work starts.

---

## 6. Fauna — verified, and one gap

| Belongs | File | Where |
|---|---|---|
| Pigeon | `fauna/SK_Pigeon.glb` | Every district, on ledges |
| Cat | `fauna/SK_Cat.glb` | Hearthline, Low Cross, the market |
| Dog | `fauna/SK_Dog.glb` | Low Cross, Foundry Reach |
| Rat | `fauna/SK_Rat.glb` | Breakwater, canal, service lanes |
| Small bird | `fauna/SK_Birb.glb` | Breakwater — but it is cartoon, not a gull |

| Does not belong | Why |
|---|---|
| Alpaca, bull, cow, deer, stag, donkey, horse ×2, chicken, bunny, fox, frog, wolf, husky, Shiba | Rural or domestic-exotic. In a port city they read as a mistake. |

**The gap:** no gull. Gulls over a fish market are the most recognisable dock silhouette and sound,
and `SK_Birb` is a cartoon bird that will read as one at close range.

---

## 7. What was wrong in the first draft, and what it teaches

Recorded because it is the exact failure the placement sheet exists to prevent.

| Claimed | Truth | Cause |
|---|---|---|
| "70 props in the library" | **10** | Counted files including textures, not models |
| "21 fauna species, 5 belong" | 20 species; 4 belong, no gull | Assumed from a directory count |
| "Six jacket tints give crowd variety" | One body shared by Marcus and the crowd | Never compared the two files |
| "Characters 4–6 exist as one look" | A full modular kit with 9 animation sets — 650 variants | Assumed from a README, not the tree |

**The lesson:** I wrote the first draft from memory and directory names. Every one of those four
errors would have sent assets to the wrong place or started work on a false premise. The sheet is
worth nothing unless it is checked against `ls`.

---

## 8. Missing entirely — cannot be placed because it does not exist

| Missing | Consequence |
|---|---|
| **Containers and gantry crane** | Breakwater is the final act and cannot be built |
| **Elevated rail and a train** | Named in the brief, in Hearthline |
| **Power substation** (real transformers) | Foundry Reach's identity; only a box exists |
| **Ferry, pier, quay furniture** | Breakwater's second half |
| **Eleven interiors** | Every mission after M01 happens inside one |
| **Seven speaking faces** | No dialogue scene is possible beyond Marcus |
| **A gull** | The dock's most recognisable animal |
| **Traffic signals in a city style** | KayKit has three, low-poly |
| **Warehouse shelving and the opening's set** | The first 30 seconds of the game |

---

## 9. The four answers that would make this sheet final

1. **Port Harcourt as the body of Cinder City** — confirm or redirect. Everything in §2 changes
   with it.
2. **§8 missing assets** — source from CC0 libraries, or build them?
3. **§5 characters — A, B, C or D.** This is the largest single decision left.
4. **The stylised-versus-photographic gap in §1.** The materials and ten props are photographic;
   the buildings, vehicles and people are low-poly. Do we accept that mix, or does the object
   library need replacing before placement can honestly begin?
