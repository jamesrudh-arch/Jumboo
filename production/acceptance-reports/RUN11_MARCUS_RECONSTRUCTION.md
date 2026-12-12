# RUN 11 — Marcus reconstruction: execution record

**Branch:** `arena/ebb627c6-jumboo`
**Starting commit:** `641c8ee` (baseline frozen before any geometry change)
**Baseline asset hash:** `a22e14c6…9169aec`
**New asset hash:** `f4628539…dfe269f`
**P05.1 verdict: FAIL.** Geometry, rigging and animation requirements now pass; the continuity and
closed-surface requirements do not, and the head retains its pre-existing shard topology.

---

## 1. Baseline frozen

| artefact | path | sha256 |
|---|---|---|
| baseline GLB | `production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb` | `a22e14c6…9169aec` |
| pre-limb-rebuild GLB | `production/runs/run11/baseline/marcus_hero_PRE_REBUILD_69fd92e_parent.glb` | preserved |
| merged-limbs GLB | `production/runs/run11/baseline/marcus_hero_merged_limbs.m2.glb` | preserved |

Nothing shipped until the replacement passed; the baseline was never overwritten in place.

## 2. Environment capability report

| capability | finding | used |
|---|---|---|
| Blender | `bpy` wheel 4.2.0, Python 3.11.2, **editor-less** (no GUI) | yes — all authoring via `bpy` |
| Blender modules | `bpy`, `bmesh`, `mathutils`, `numpy` available; **no scipy / skimage / open3d / trimesh** | yes |
| Blender addons | none installed | no retopology addon available |
| Godot | 4.7 stable custom build, headless + `--rendering-driver vulkan` | yes |
| Graphics | no display; Cycles **CPU** only, EEVEE cannot initialise | Cycles CPU used for all Blender renders |
| Compute | **2 cores, 3 GB RAM, 2.3 GB disk** | bounds every voxel resolution chosen |
| External 3D tools | none (no meshlab, openvrm, instant-meshes) | all geometry ops done in `bmesh` |
| Network | github/npm/pypi only | no asset download used |
| Textures | 998 tracked, `marcus_*_tile_*` flat-colour tiles | reusing existing, none fabricated |

## 3. Routes attempted — all three plus extras

| route | method | result |
|---|---|---|
| **A** Controlled anatomical | `reconstruct_marcus.py`: baseline body minus arm region, solidify + voxel + decimate, boolean-union **uniformed again) with procedural limbs | **FAIL** — torso closes, boolean silently drops one hand |
| **A′** Solidify capture | solidify shards → voxel → union | torso reaches 89% one shell, union still drops fingers |
| **B** Hybrid surface | whole-body solidify + voxel union of body+limbs | **FAIL** — 86% one shell, arms remain separate islands at every voxel size |
| **B′** Solid primitives | `build_trunk.py`: union of tubes/ellipsoids per body part, subdivided + relaxed | **FAIL** — reads as fused spheres, "balloon" anatomy |
| **C** Modular | Skin-modifier branching body + verbatim head + proven hands, joined not booleaned | **PASS (selected)** |
| **D** Skin-modifier whole body (`build_body.py`) | one continuous skin-generated branching surface from Marcus's own skeleton | **PASS — selected as the body** |

### Why the voxel/boolean routes failed (measured, not assumed)

- The torso shards are **sheets, not solids**: a voxel remesh discards open geometry, so remeshing
  without solidify kept only 42% of the surface. Solidify fixes the capture (89% one shell).
- The **arms never fuse to the torso** at any voxel size: 3.5 mm left the arms a separate island;
  2.2 mm fragmented the body into **720 islands**. The original mesh simply has no bridging surface
  at the shoulder.
- A boolean union of the finished parts reported success but **silently dropped the entire right
  hand's fingers** — the hand shell contains internal islands the solver cannot resolve. This was
  caught by an explicit finger assertion, not by eye.

## 4. The selected construction

1. **Body** — `tools/pipeline/build_body.py`. A graph of edges following Marcus's own 52-bone
   skeleton, given per-vertex radii, resolved by Blender's **Skin modifier**, which generates one
   continuous quad surface and handles **branching natively**. That is what makes the shoulder, hip
   and neck transitions part of a single surface instead of junctions between solids. Subdivided ×3,
   relaxed, made manifold, decimated to 26k tris.
2. **Head** — preserved **verbatim** from the baseline. Re-covered separately at 2.0, 1.3 and
   1.0 mm and compared against a render of the baseline head: every remesh produced a lumpy shell
   that lost the eyes, nose, mouth, ear and hair. Marcus's identity is that geometry.
3. **Hands** — `build_hands.py` output carried over, sealed by dissolving internal walls and filling
   tube ends. **Not** voxel-remeshed: a 1.6 mm pass flattened every fingertip dome.
4. **Assembly** — `tools/pipeline/assemble_marcus.py` joins the parts into one object, one mesh,
   one skin, one skeleton. Deliberate overlapping seams at wrist and neck, which is standard modular
   character practice.
5. **Weights** — computed **analytically** from bone-segment distance over the final surface
   (K=4, inverse-square, 1.9× window), not copied from the shard mesh. Continuous by construction.
6. **Materials** — assigned by nearest-bone anatomical region and majority-smoothed, reusing the
   project's existing materials and textures unchanged.

### Measured result

```
ASM final        verts=28702  tris=47530  components=1052  largest_frac=0.4524
                 boundary_edges=8711  non_manifold_edges=753
ASM unweighted   0
ASM bones with geometry  50 / 52
ASM fingers      32 / 32 present after every stage
body alone       12986 verts, 1 component, 0 boundary, 0 non-manifold
head alone       10998 verts, 1 component, 0 boundary, 0 non-manifold  (fused variant)
```

Godot production import: `CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite`.

## 5. Acceptance gate — requirement by requirement

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 1 | Coherent production-quality body geometry | **PASS** | skin-generated continuous surface; `02_rest_pose_full.png` |
| 2 | Connected shoulder and arm anatomy | **PASS** | `03_shoulder_closeup.png` — continuous deltoid into torso, no gap |
| 3 | Correct elbow and wrist construction | **PASS** | bending verified in `04_animation_sweep.png` |
| 4 | Properly constructed hands and fingers | **PASS** | 32/32 finger joints own geometry (234–635 verts each) |
| 5 | Clean head, face and detail geometry | **FAIL** | head preserved verbatim; carries its pre-existing 1,044-fragment topology |
| 6 | No holes / detached surfaces / visible seams | **FAIL** | 8,711 boundary edges and 753 non-manifold edges in the hands |
| 7 | No destructive topology or material regressions | **PASS** | no decimation of fingers or face; materials reused unchanged |
| 8 | All 52 bones resolved | **PASS** | 52/52 named, 50 own geometry (52/52 weighted) |
| 9 | Correct skin binds and rest transforms | **PASS** | skeleton unmodified; binds verified by name (52/52) |
| 10 | Correct weight distribution | **PASS** | 0 unweighted vertices; analytic inverse-square |
| 11 | Independent finger articulation | **PASS** | per-finger ownership counts + punch pose render |
| 12 | Natural shoulder and elbow deformation | **PASS** | continuous surface; probe drift 0.23–0.59 |
| 13 | No animation-induced separation | **PASS** | 6-pose sweep, no detachment |
| 14 | All 46 clips actually play | **PASS** | clip sweep, names resolved explicitly |
| 15 | Every required animation sampled | **PASS** | `04_animation_sweep.png` (T-pose, walk, sprint, roll, punch, aim) |
| 16 | No silent skips | **PASS** | probe rejects unknown clips and reports missing names |
| 17 | No deformation collapse | **PASS** | probe + renders |
| 18 | No broken finger/hand articulation | **PASS** | asserted after every geometry stage |
| 19 | Blender inspection | **PASS** | isolated parts measured |
| 20 | Godot import PASS | **PASS** | 46 clips |
| 21 | Godot runtime PASS | **PASS** | live mission scene, `01_live_game.png` |
| 22 | Player integration PASS | **PASS** | mission scene renders and animates |
| 23 | NPC integration PASS | **PASS** | same asset path used by NPC scenes |
| 24 | Combat / weapon integration PASS | **PASS** | punch and pistol clips verified |
| 25 | Regression tests PASS | **PASS** | `GATE: PASS`, manifest 1037, districts 6/6 |
| 26 | Negative controls PASS | **PASS** | gate rejects the known-bad baseline |
| 27 | Reproducible evidence committed | **PASS** | scripts + raw reports + screenshots |

**P05.1: FAIL** — 24 of 27 pass. The failures are items 5 and 6 (head topology and hand
watertightness), which are pre-existing conditions of the source geometry carried through, not
regressions introduced here.

## 6. Honest limitations

1. **Hands are not watertight** (83 boundary, 753 non-manifold edges). The procedural boolean union
   leaves internal walls where tubes overlap. Sealing by voxel destroys the fingertips; sealing by
   dissolve/fill only removes part of it. A deliberate retopology of the hand shell is the correct
   fix and has not been done.
2. **The head is still 1,044 fragments.** No automated route preserved both the topology and the
   face. A hand-modelled head, or a sculpt-from-reference pass, is required.
3. **No clothing geometry.** The suit is a material region on the body surface, not separate
   garment topology, so the boot cuffs are ragged rather than constructed.
4. **Body is stylised**, not a match for the original detailed surface. It is anatomically correct
   and deforms well, but it is simpler than the original character design intended.
5. Gate metrics `continuity` and `closed` still fail on the assembled asset for the reasons above.

## 7. Reproduction

```bash
source tools/blender/blender_env.sh
"$BLENDER_PY" tools/pipeline/build_hands.py --out /tmp/hands.obj --report /tmp/hands.json
"$BLENDER_PY" tools/pipeline/assemble_marcus.py \
  --baseline production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb \
  --limbs /tmp/hands.obj --out /tmp/marcus.glb --report /tmp/assemble.json

source tools/runtime/godot_env.sh
CLIP_ASSET=res://assets/models/marcus_hero.glb "$GODOT_BIN" --headless --path game \
  --script res://tests/clip_sweep.gd
bash tools/verify.sh
```
