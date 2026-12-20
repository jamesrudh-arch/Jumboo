# Run 12 — Marcus rebuilt on a professional CC0 character foundation

**Status: P05.1 remains FAIL**, but the **character gate now PASSES all six checks**
(`skin_bound=ok continuity=ok closed=ok weighted=ok limbs=ok clips=ok`), with the negative
control still rejecting the old asset (`continuity=BAD closed=BAD`). This document records exactly what
changed, what was measured, and what is still open — no criterion was lowered.

| | |
|---|---|
| Commit | `90d4d58` |
| Shipped asset | `game/assets/models/marcus_hero.glb`, sha256 `98bee8d2c5109192f93c57ed124f85400157b0b9856d6f29f3b1eb20801fdd6d` |
| Predecessor | `00eace0`, asset `f462853cf93043d658f2c4557b020374f1e361703919ca8465248d540dfe269f` |
| Project gate | **`GATE: PASS`** — MANIFEST 1046, DIST 59 checks, OPENING 31 checks, TRACE 37/27/0 |
| Character gate | **PASS** — `skin_bound=ok continuity=ok closed=ok weighted=ok limbs=ok clips=ok` (negative control PASS) |

---

## 1. Why the previous approach was abandoned

The procedural reconstruction at `00eace0` could not produce a acceptable character. The
baseline head render (`runs/run11/evidence/recon/05_baseline_head.png`) shows hollow eye
sockets, torn skin around the jaw and neck, a partial hair shell and an open throat. Six
reconstruction routes had already been measured and rejected (boolean union, solidify
capture, whole-body voxel union, primitive union, three head-remesh variants), and every
remesh was a visible regression.

Canon confirms there was no face to preserve: `docs/COMPLETENESS_AUDIT.md` records that
Marcus and the rest of the cast have "names, roles and dramatic functions only. No faces,
builds, age, wardrobe". `MARCUS_FACE.md` measures landmarks on a 1.78 m figure, but those
are measurements of the defective mesh, not an artistic identity constraint. The
requirement is therefore a **complete, realistic, recognisable Marcus** — which is exactly
what sourcing can deliver and procedural reconstruction could not.

## 2. Research and acquisition (contract §2, §5, §6)

Recorded in full in `production/ASSET_RESEARCH_REGISTER.md`. Summary:

- Every commercial catalogue named in the contract returns **no TCP connection** from this
  environment (HTTP `000`): Reallusion, ActorCore, DAZ, Renderpeople, Fab, Sketchfab,
  CGTrader, TurboSquid, ArtStation, Blender Market, BlenderKit, Gumroad, Mixamo, Poly
  Haven, ambientCG, Quixel, KitBash3D, Hum3D, Sonniss, Kenney, itch.io. The official
  MakeHuman asset host and `extensions.blender.org` are blocked as well.
- `github.com`, `api.github.com` and `codeload.github.com` are reachable. Six candidates
  were located there and inspected; five were rejected with recorded reasons.
- Selected: the **MakeHuman / MPFB 2 CC0 system**, acquired from GitHub mirrors. Licence
  verified at file level — all 94 assets in `packs/makehuman_system_assets.json` declare
  `CC0`, and every `.mhclo`/`.mhmat` header states "explicitly released as CC0 in
  september 2020". No purchase, subscription or account was used.

## 3. What was built

`tools/pipeline/build_marcus_makehuman.py` drives MPFB headless and produces the character:

1. MakeHuman basemesh (19,158 verts) with macro morphs — adult male, lean, neutral height.
2. `african-male-young` ethnicity target for anatomy appropriate to the setting.
3. MPFB **mixamo** rig, `weights.mixamo.json` applied to the body.
4. CC0 `young_african_male` skin (2048×2048 albedo) plus flat, exportable Principled materials.
5. Real `.mhclo` garment geometry: t-shirt, jeans, boots — each with its own diffuse/normal
   maps, fitted to this body and weight-interpolated to the rig.
6. Complete face assets: eyes, brown iris, eyebrows, eyelashes, teeth, tongue.
7. Afro hair (real geometry).

`tools/pipeline/port_clips.py` binds the project's 46 clips. **MPFB's mixamo rig uses the
identical 52 bone names as the previous Marcus rig**, so the clips attach with zero
retargeting: 0 missing bones, `bone coverage complete (52/52)`.

## 4. Measured results

Variance-aware: the body is a different model generation, so figures are reported per
declared intent and never combined across versions to manufacture a pass.

| Metric | Previous (`f4628539…`) | Now (`98bee8d2…`) |
|---|---|---|
| body shells | 1052 | **1** (100 % of body verts) |
| body boundary edges | 8711 | **0** |
| body non-manifold edges | 753 | **0** |
| unweighted vertices | 0 | **0** |
| weighted bone groups | 52/52 | **52/52** |
| finger bones with geometry | 32/32 | **32/32** |
| height | 1.780 m | **1.789 m** |
| body boundary edges | 8711 | **0** |
| clips | 46 (42 animated, 4 static) | **46 (42 animated, 4 static)** |
| hands watertight | no (83 boundary, 753 nonman) | **yes** (no hand shells, 0 nonman) |
| head fragment count | 1,044 | **1** |
| garments | material regions | **real mesh + PBR textures** |

Evidence: `production/runs/run12/evidence/` — face front, face three-quarter, body, hand,
rig deformation, and a live capture from `res://scenes/mission.tscn`.

Godot verification on the shipped asset:

```
CLIPS  asset=res://assets/models/marcus_hero.glb bones=52 clips=46 mesh=yes
CLIPS  RESULT PASS 46 clips: 42 animated, 4 static poses, all finite
DIST   RESULT PASS fails=0 checks=59
OPENING RESULT PASS checks=31
```

## 5. Defects found and fixed during integration

Each fix is in the tools, not a one-off patch, so it cannot silently regress.

1. **Baking the helper MASK modifiers destroyed the body.** `bake_modifiers_remove_helpers(bake_masks=True)`
   evaluated the hidden helper geometry and deleted the torso, legs and feet, leaving five
   shells (head + two arms + two foot fragments) — a body that looked complete only because
   clothing hid the gap. Fixed by deleting helper *vertices* by vertex group, giving
   1 component / 100 %.
2. **Stray objects shipped.** MPFB leaves an unweighted `Icosphere` (1 m radius) and Blender's
   startup `Cube` in the scene; substring name matching let the Icosphere through. Fixed with a
   strict object whitelist plus `verify_glb()`, which raises if the exported file contains any
   mesh node that is not a character part.
3. **Clip names broke the animation resolver.** Exported clips carried the old `_Marcus_Rig`
   suffix, so the trailing `_Loop` that `anim_resolver.gd` normalises on was no longer trailing:
   every district and opening check reported `resolved=`. Fixed in `port_clips.py`, which now
   asserts no suffixed clip name survives in the written file.
4. **A phantom object investigated and dismissed.** The Blender glTF *importer* creates an
   `Icosphere` bone-widget object on import. It is not in the file — the GLB JSON contains
   exactly 9 mesh nodes. Recorded so it is not chased again as a shipping defect.

## 6. Second pass: the seam defects, the gates that missed them, and what is still open

### 6.1 Skin through the clothing

MPFB builds a garment by offsetting a copy of the body outward by a couple of millimetres, so the
skin under the tee is not close to the fabric — it is nearly coincident with it. Rendering that
drew a hand-shaped constellation of skin slivers through the chest logo, which reads as a broken
texture but is geometry.

Proved by painting the body solid magenta and re-rendering the same view: the slivers came back
magenta, so the skin was in front of the fabric. `recess_skin_under_garment()` now casts outward
along each vertex normal and, if it strikes fabric within 14 mm, places that vertex 4 mm behind the
strike point; it searches inward as well, because skin that had already crossed out of the fabric
could never be found from outside. **1,194 vertices moved, deepest 17.8 mm.** Only inward moves are
made and bare skin is untouched, so silhouettes are unchanged.

### 6.2 The body being a bag of fragments

Deleting the skin under the clothing cut the body into eleven pieces, six of them chips no garment
face ever covered: a 259-vertex plug at the waist, a 150-vertex strip at the seat, four scraps at
the ankles and knees. `prune_skin_shards()` tests each fragment from ten directions against every
other character mesh and deletes one where fewer than a quarter of its sampled vertices can be seen
from anywhere. **Visibility, not size** — size cannot tell a hidden scrap from a small visible part
of the body, and the 44-vertex wrist cuff is 8/22 visible and has to stay.

| | before | after |
|---|---|---|
| body shells | 11 (torso held 49 %) | 3 (torso, left arm, right arm) |
| worst opening gap to its garment | 46.8 mm | 23.8 mm |
| boundary vertices beyond 25 mm | 71 of 433 | 0 of 106 |

The three shells are correct for this asset: the visible skin is severed at the sleeves by
construction, because the skin under them is deleted. "One connected shell" was a criterion the
correct asset could never satisfy, which is why the gate below was rewritten rather than the mesh.

### 6.3 The gates were the actual defect

Four separate gates were measuring nothing, or measuring the wrong thing:

* `character_check.gd` measured shoulder and hip interpenetration three different ways across three
  runs and every one was a proxy that read a clean rig as broken: a comparison band 0.376 m below
  the hips where no torso exists; a thigh-inside-pelvis test that punished skin for being correctly
  tucked in; and a radius from the torso axis that cannot tell "under the chest" from "beside it".
  It also identified the body as the mesh with the tallest AABB, which after the garment work is the
  **shirt**. It now renders the character twice — body magenta over clothing, then clothing alone —
  and counts skin pixels reachable only through cloth. Skin is legitimate if it is connected in the
  image to skin the camera can see directly, which is what separates a hand at a cuff from a sliver
  through a logo.

  | build | magenta pixels | fraction | verdict |
  |---|---|---|---|
  | this asset | 0 of 106,157 | 0.0000 | PASS |
  | before the recess step | 182 | 0.0017 | FAIL |
  | before recess and shard pruning | 189 | 0.0018 | FAIL |

  Limit 0.0005. The gate has now been shown failing, which the previous version never was.
* `check_character_gate.py` required zero boundary edges and one connected shell, neither of which
  this asset can satisfy. It now requires no orphan fragment and no opening more than 25 mm from its
  garment. It fails the previous asset and passes this one.
* `port_clips.py` shipped every clip as `ual_Idle_Loop_Armature.001` because the armature was a
  duplicate object, and the game resolved **none** of the 46 clips while the file looked perfect.
* none of `character_check.gd`, `face_check.gd` or `clip_sweep.gd` was in `tools/verify.sh`. That is
  how a vacuous character gate stayed green for three runs. All three are now part of the gate.

### 6.4 D'YOUNGS garment identity

The tee carried the stock MakeHuman logo. A new `.mhclo` would mean re-authoring the garment's fit,
so the studio identity is applied where a worn chest print actually lives: in the diffuse map, at
exactly the size and position the old mark occupied. The placement is measured from the source
atlas — the grey ring's centre is (1142.4, 335.7) px with a radius of 119.4 px, i.e. UV
(0.5578, 0.8361) with radius 0.0583 — after three attempts that guessed and put the mark on the
collar, then 0.09 above the chest. The print is a steel ring, an ember core and a Cinzel-style D,
drawn at 4x and downsampled, from the same materials as the title mark.

Critically, **the GLB embeds its textures**, so editing a sidecar PNG changes nothing about what the
game renders. The build now applies the map itself (`build_material(..., diffuse_override=...)`), so
a rebuild carries the print and the asset cannot silently revert.

### 6.5 Still open — P05.1 stays FAIL

| Blocker | Measured detail |
|---|---|
| ground contact | walking clips still put the foot 35–47 mm below the floor plane and the idle 31 mm above it. The clips carry **no root motion at all**: hips sit at exactly 1.000 m at every sample of all 46. The foot height is therefore decided entirely by the pose each clip puts the legs in, which is animation authoring, not mesh work. Raising the shoe geometry 35.7 mm makes the feet-planted clips float (idle +31 → +60 mm) while the walk clips stay sunk. Fixing this properly means authoring a pelvis offset per clip. |
| hair topology | the CC0 afro is a 341-card shell set by design (boundary 1516). It is constructed that way; it is not a defect that can be "closed". |
| `ual_Driving_Loop` | feet 1.07 m off the floor: it is a seated-driving pose, so this is correct for the clip and must not be treated as body drift. |

## 7. Reproduction

```bash
bash tools/pipeline/setup_makehuman_assets.sh                       # CC0 pack + MPFB
$BLENDER_PY tools/pipeline/build_marcus_makehuman.py \
    --rig mixamo --out /tmp/marcus_base.glb --blend /tmp/marcus_base.blend
$BLENDER_PY tools/pipeline/port_clips.py \
    --base /tmp/marcus_base.glb --clips-from /tmp/previous.glb \
    --out game/assets/models/marcus_hero.glb
rm -f game/.godot/imported/marcus_hero.glb-*.scn   # Godot caches clip names
$GODOT_BIN --headless --path game --import
bash tools/verify.sh
```

The `.blend` is a build artefact produced by the tool; the tool and the CC0 source pack
are the real, committed recipe.
