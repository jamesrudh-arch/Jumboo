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

## 6. What is still open (P05.1 = FAIL)

| Blocker | Detail |
|---|---|
| ~~`continuity=BAD`~~ | **fixed** — ankle loops capped with `holes_fill`; body is 1 component, 100%, boundary 0 |
| ~~`limbs=BAD`~~ | **fixed** — clavicle ownership authored on the shipped mesh (96 / 56 verts) |
| gate was vacuous | **fixed** — it hardcoded `marcus_skin`/`marcus_cloth`/`marcus_boot` and measured zero faces on this asset |
| D'YOUNGS identity | the garment is still the stock teal crew tee; the LEVERAGE identity requires its own treatment, and that means retexturing real geometry, not a material region |
| hair topology | the CC0 afro is a 341-card shell set by design (boundary 1516) |
| ground contact | one clip leaves the character ~2 cm above ground at the sampled frame |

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
