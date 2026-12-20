# Asset research register — LEVERAGE: CINDER CITY

Project-wide provenance record required by the Arena.ai source-first production
contract (§6). One row per candidate actually inspected. A catalogue is never
marked researched merely because a homepage was opened.

**Environment constraint (measured, not assumed).** From this sandbox the only
external hosts that answer are `github.com`, `api.github.com`, `codeload.github.com`
(HTTP 200/200/301) and `registry.npmjs.org` / `pypi.org`. Every commercial
catalogue returns `000` (no TCP connection). Verified by direct probe:

| Host | Result |
|---|---|
| charactercreator.reallusion.com, actorcore.reallusion.com | 000 |
| daz3d.com, renderpeople.com, fab.com, sketchfab.com | 000 |
| cgtrader.com, turbosquid.com, artstation.com | 000 |
| blendermarket.com, blendkit.com, gumroad.com | 000 |
| polyhaven.com, quixel.com, ambientcg.com | 000 |
| mixamo.com, free3d.com | 000 |
| files.makehumancommunity.org (official CC0 asset host) | 000 |
| extensions.blender.org (MPFB extension host) | 000 |

Consequence: those catalogues cannot be inspected from here at all — not "found
unsuitable", but unreachable. Redirecting to GitHub-hosted mirrors was the only
path that could produce *actual inspected assets* rather than unverified claims.
No purchase, subscription or account was created.

---

## Marcus (CHR-01) — character foundation

| # | Candidate / creator | Source | Licence | Formats | Geometry | Rig | Blender/Godot | Decision |
|---|---|---|---|---|---|---|---|---|
| M-01 | **MakeHuman / MPFB 2 CC0 system** — MakeHuman project (Data Collection AB, Joel Palmius, Jonas Hauquier) | `github.com/makehumancommunity/mpfb2`; asset pack via `github.com/vidya-hub/makehuman-core` | **CC0** (94/94 assets in `packs/makehuman_system_assets.json`; CC0 stated in every `.mhclo`/`.mhmat` header) | `.mhclo` + `.obj` + `.mhmat` + PBR textures; MPFB builds GLB | 19,158-vert basemesh; macro morphs; 8 ethnicity targets incl. `african-male-young` | **mixamo** (52 bones, `mixamorig:` names) and game_engine (53) rigs; `weights.mixamo.json` | **SELECTED** — MPFB enables in Blender 4.2 headless; GLB verified in Godot 4.7 | **SELECTED** |
| M-02 | Grab3D "Man Base Mesh" (CC0, rigged walk/run) | grab3d.com | CC0 (claimed) | GLB/FBX/BLEND | 262k tris | rigged + 2 clips | untested | **Rejected** — host unreachable (000); claims unverifiable, cannot inspect |
| M-03 | Blender Studio Human Base Meshes (CC0) | blender.org / cgchannel article | CC0 | `.blend` | clean quad base meshes | none | — | **Rejected** — sculpting base, no rig, no garments; host unreachable. Superseded by M-01 |
| M-04 | Vuena free low-poly characters (CC0) | github.com/Vuena/free-low-poly-characters-cc0 | CC0 | GLB/FBX | 2.4k–4.6k tris | 22-bone, 10 clips | reachable | **Rejected** — deliberately blocky/toy aesthetic, no facial rig, no clothing geometry |
| M-05 | kblood/CharacterCreator (MPFB pipeline, CC0 outputs) | github.com/kblood/CharacterCreator | repo GPL-3.0; **output assets CC0** | GLB | base_body 26,756 tris | 53-bone game_engine | inspected in Blender | **Rejected as the character source**, **kept as proven method** — shipped body is MPFB *neutral* macros (androgynous, heavy build), and garments are pre-fitted to that body so they misfit any other anatomy |
| M-06 | slyedoc/bevy_make_human | github.com/slyedoc/bevy_make_human | Apache-2.0 repo | MakeHuman assets | — | — | — | **Rejected** — Git-LFS pointers, no binary content retrievable |

### Why M-01 wins on evidence, not preference

1. **Identity can be established rather than inherited.** Canon (`docs/COMPLETENESS_AUDIT.md`)
   records that Marcus has "names, roles and dramatic functions only. No faces, builds,
   age, wardrobe". `MARCUS_FACE.md` measures landmarks on a 1.78 m model, but the actual
   baseline head render (`runs/run11/evidence/recon/05_baseline_head.png`) shows hollow eye
   sockets, torn skin and a broken neck. There is no sound face to preserve — so the
   requirement is a *complete, realistic, recognisable* Marcus, which M-01 can supply from
   CC0 anatomy instead of a defective shard mesh.
2. **The animation library survives untouched.** MPFB's mixamo rig uses the *identical*
   52 bone names as the existing `marcus_hero.glb` rig (`mixamorig:Hips`,
   `mixamorig:LeftHandIndex1`, …). Verified: 0 bones missing, 46/46 clips drive the new mesh,
   `CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite`.
3. **Real garments, real hands.** `.mhclo` clothing is actual mesh geometry with its own
   `_diffuse`/`_normal` textures — not a material region standing in for cloth
   (which is the open §7 violation in the previous Marcus).
4. **Per-finger articulation.** 32 finger bones with interpolated garment weights;
   34–116 verts owned per finger bone.
5. **Face assets exist.** Eyes, eyebrows, eyelashes, teeth and tongue as separate
   geometry, plus 107 expression targets including an ethnicity-specific **`african`**
   viseme/expression set (the capability `MARCUS_FACE.md` recorded as missing).

### Acquisition record

| Artifact | sha256 / size | Location |
|---|---|---|
| Asset pack manifest (94 assets, all CC0) | — | `production/source-assets/makehuman_cc0/` provenance |
| `young_darkskinned_male_diffuse.png` (young African male albedo) | 2,976,491 B, 2048×2048 RGB | `production/source-assets/makehuman_cc0/` |
| `young_african_male.mhmat` | 1,453 B | `production/source-assets/makehuman_cc0/` |
| Shipped character GLB | **`a05acd672be93e7ff603cefd8adb786d51adcac9acd389eb1c6e7b32d052d852`** | `game/assets/models/marcus_hero.glb` |
| Blender source (editable) | `/tmp/mh_v5.blend` (rebuildable via tool) | `tools/pipeline/build_marcus_makehuman.py` |

Reproduction: `bash tools/pipeline/setup_makehuman_assets.sh` then
`$BLENDER_PY tools/pipeline/build_marcus_makehuman.py --rig mixamo --out game/assets/models/marcus_hero.glb`

### Still outstanding for Marcus

| Requirement | Status |
|---|---|
| Realistic face, hair, anatomy | **PASS** — full adult male head, afro geometry, complete body |
| Actual clothing geometry | **PASS** — t-shirt + jeans + boots as mesh with PBR textures |
| Hands and fingers | **PASS** — 32 finger bones, per-joint weights |
| Rigging and deformation | **PASS** — 52/52 bones weighted, posed and measured |
| Required animations | **PASS** — 46 clips verified in Godot |
| Correct scale | at rest 1.71 m; **open issue** — one clip leaves the character 2 cm above ground |
| No defective geometry | **PARTIAL** — body 1 component / 100% / 41 boundary; hair is 341 cards by construction |
| Garment sleeves retextured to D'YOUNGS identity | **DONE** — the tee carries a steel ring, ember core and D, applied in the diffuse map at the stock mark's measured place (UV 0.5578, 0.8361, r 0.0583) and baked into the GLB by `build_marcus_makehuman.py` (`diffuse_override`). The sidecar PNG alone does nothing: the GLB embeds its textures |

---

## Catalogue research status (contract §3)

Honest status per catalogue. "Unreachable" means the host refused every connection from
this environment — not that the catalogue was reviewed and rejected.

| Catalogue | Status |
|---|---|
| Fab, Sketchfab, CGTrader, TurboSquid, ArtStation, Blender Market, BlenderKit, Gumroad | **BLOCKED_EXTERNAL** — 000 |
| Reallusion / ActorCore, DAZ 3D, Renderpeople, MetaHuman | **BLOCKED_EXTERNAL** — 000 |
| Mixamo | **BLOCKED_EXTERNAL** — 000 (Adobe login + host) |
| Poly Haven, ambientCG, Quixel/Megascans, Poliigon, Textures.com, ShareTextures | **BLOCKED_EXTERNAL** — 000 |
| KitBash3D, Hum3D, Sonniss, Kenney, itch.io, game-icons.net | **BLOCKED_EXTERNAL** — 000 |
| **GitHub-hosted CC0 asset mirrors** | **RESEARCHED** — the only reachable catalogue; yielded M-01…M-06 above |

Until a catalogue is reachable, no claim of suitability for districts, vehicles, props,
audio or UI can be made from this environment. That is an evidenced external constraint,
not an omission.

## Named cast — built 27 November 2026, run 13

The title sequence previously loaded `marcus_hero.glb` five times and called the result "the cast".
V10 §01 fixes six distinct named characters and V10 §10 requires **the actual cast** behind the title, so
those five copies satisfied neither. `tools/pipeline/build_cast.py` now builds the five named characters
that were missing, from the identical CC0 source system as Marcus.

| Asset | Character | Source | Licence | Role |
|---|---|---|---|---|
| `theo_hero.glb` | Theo | MakeHuman/MPFB 2.0.18, CC0 base + targets + skins | CC0 (assets), GPL build-time tool | younger brother, captivity, Interlude I6 |
| `nina_hero.glb` | Nina Okafor "Switch" | as above, female base | CC0 | Open Line, Interlude I3, Mission 38 betrayal |
| `lila_hero.glb` | Lila Voss | as above | CC0 | evidence chain, Interlude I4 |
| `mags_hero.glb` | Mags | as above | CC0 | Ashfield workshop, property consequence |
| `ruiz_hero.glb` | Ruiz | as above | CC0 | boat/vehicle support, Interlude I2 |

**Distinctness is measured, not assumed.** Each character has a different macro build, skin (`mhmat`
material), hair and wardrobe, and a different measured height. The height is asserted at build time against
a canon-consistent band, because the height macro is not linear and gender shifts it:

| Character | Macro | Measured height | Band |
|---|---|---|---|
| Theo | 0.58 | 1.737 m | 1.60–1.75 |
| Nina | 0.74 | 1.717 m | 1.62–1.78 |
| Lila | 0.59 | 1.673 m | 1.66–1.82 |
| Mags | 0.51 | 1.621 m | 1.55–1.72 |
| Ruiz | 0.52 | 1.829 m | 1.76–1.92 |

Marcus measures 1.825 m for comparison, so the cast sits in a believable spread around the protagonist
rather than being one body scaled to different sizes.

### Two defects this work exposed

1. **The height macro was being silently discarded.** `build_marcus_makehuman.py` applied the individual
   macros and *then* loaded the combined ethnicity/sex/age target at weight 1.0, which overwrites every
   macro it covers — height included. Theo at 0.44 and Theo at 0.66 both measured exactly 1.835 m. The
   macros are now re-applied after the target, which is the order MPFB's own UI uses.
2. **Gender, ethnicity and skin were hardcoded** to the hero (`gender 1.0`, `african-male-young`,
   `young_african_male`). There was no way to produce a female character from this pipeline at all, so
   Nina and Mags could not have existed. All three are now parameters, and an absent skin is a hard
   failure rather than a silent grey export.

### A measurement defect worth recording

The glTF **importer** in Blender creates an `Icosphere` placeholder at the origin for a node it cannot
map. Measuring character height over every mesh in the imported scene therefore reported a 1.41 m woman as
2.39 m tall. The measurement was wrong, not the asset. Height is now measured over the `Human*` meshes
only. The exported GLBs themselves were verified to contain no Icosphere: 62 nodes, 9 meshes, no mesh
named Icosphere.

### Not done, and not claimed

These are bodies with a working 52-bone mixamo-class rig, skin, hair and wardrobe. They are **not** yet
the finished characters: Theo and Nina still need face likeness work (only Marcus has the expression
targets baked and the face gate run against him), and no cast member has dialogue, voice or a captured
performance. `P05.2` remains IN_PROGRESS for that reason.

### Retarget source recovery — UAL1

The source actually used by `retarget_ual_worldspace.py` was an untracked temporary GLB, while the
committed default pointed at a different `DEF-*` skeleton. Its SHA-256 is
`69591853d817488edaa8fd9bf8fc1d821eaeaf789f8627b3cd23b41c4ed67997` (7,618,436 bytes).
Its Git blob `473e59080288428d0b6da826ba19324d07b191f0` matches the UAL1 Unreal-Godot GLB in the
third-party GitHub mirror `NafisRayan/Animate-Rigged-Humanoid-No-Blender`, commit
`5821923af517ac5fdc82505faa92a0d575fc1b1a`; the associated Quaternius license states CC0 1.0.
Both source and license are now in `assets_source/cc0/quaternius_ual/` and recorded in
`assets_source/PROVENANCE.json`. The matching mirror and license do not independently establish
chain of custody from the original publisher. The file contains 43 animation records, not 46;
the other three shipped clips were retained from prior character assets. This does not close the
V10 animation-category gaps or prove mobile suitability.

### Candidate animation source — UAL2

The same third-party mirror and Quaternius CC0 license identify `UAL2_Standard.glb` (Git blob
`9a30163d96d890e8849a7956e2d6a61df0276049`, SHA-256
`8cee20ab1bc55130092447e810e26df22dd2803eccc54f52137a7d54d7ab88a8`; 8,091,444 bytes).
The inspected GLB has 43 named animation records, including `ClimbUp_1m`,
`Idle_TalkingPhone_Loop`, `LayToIdle` and `Hit_Knockback`, which are candidates for several
missing V10 categories. The source and license are recorded under `assets_source/`; this is not
proof of rig compatibility, integration, motion quality or category completion. Those require
Blender retargeting and actual Godot playback on all characters, followed by visual review.

## Opening room concrete — 2026-11-27

Poly Haven concrete floor candidates were compared using preview images from the
third-party `zuujis-cc0/polyhaven-textures-concrete` mirror: `concrete_floor_worn_001`
is relatively uniform grey, while `concrete_floor_damaged_01` has visible weathering.
The latter was selected for a worn warehouse interior, not as a blanket district
material. The mirror credits Rob Tuytel and states CC0; three 1K maps and the mirror's
licence text were acquired and hashes match its manifest. Independent publisher
verification is **UNVERIFIED** because Poly Haven itself cannot be reached here.
Exact source, mirror commit, hashes and rights limitations are recorded in
`assets_source/cc0/polyhaven_concrete_floor_damaged_01/PROVENANCE.md`.
The composite room's remaining materials have separate provenance; the concrete
licence cannot establish their rights.
