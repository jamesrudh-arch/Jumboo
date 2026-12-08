# Milestone 2 — requirement-by-requirement acceptance matrix

Every status is **PASS / FAIL / BLOCKED / UNVERIFIED**, and every status carries the evidence that
justifies it or the exact evidence that is missing. No status here is an opinion.

**Commit of record:** see the branch head named in the report accompanying this file.

**The single most important line in this document:** the visual requirements are **PASS on appearance
and BLOCKED on performance**. The frames in `docs/evidence/milestone2_visual/` come from a CPU
rasteriser (SwiftShader). They prove geometry, materials, skinning, lighting and composition. They
prove nothing about frame rate, Metal shading precision or thermals on an iPhone.

---

## 1. Crowd and population

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-POP-01 | Crowd populates all six districts | **PASS** | `VISUAL district` for all six: Hearthline 14, Glassward 27, Violet Mile 29, Foundry Reach 42, Low Cross 24, Breakwater 29 bound within 45 m |
| M2-POP-02 | Animated crowd meets a floor of 24 | **PASS** | `CROWDTEST ALL_PASS`: Hearthline 102, Glassward 75, Violet Mile 113, Foundry Reach 73, Low Cross 135, Breakwater 47 animated (floor 24) |
| M2-POP-03 | District density is district-specific, not uniform | **PASS** | `SIMTEST heavier_district_denser`: Glassward > Hearthline; re-measured this build |
| M2-POP-04 | Population survives demand pressure without starvation | **PASS** | `B18AUDIT ALL_PASS`: settled 606, after_travel 606, demand_spike 874, demand_collapse 96, recovered 781 (0.96-0.98 of target) |
| M2-POP-05 | Simulation cost stays inside its own budget under load | **PASS** | `SCALEBENCH sim_within_budget PASS`. This was **FAILING** at the start of this phase: the tier planner cost 8.8 ms at ~1,000 records against a 5 ms budget. Now 1.4 ms after replacing the sort and the per-candidate dictionaries |

## 2. Character art and animation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-CHR-01 | Character rest heights are correct | **PASS** | `B17AUDIT ALL_PASS measured=4/4`: 1.596 / 1.569 / 1.369 / 1.638 m |
| M2-CHR-02 | All clips actually animate | **PASS** | `B17AUDIT`: 43/43 clips move where the source moves |
| M2-CHR-03 | Skinned crowd renders as coherent humans | **PASS** | Frames, all districts. The identity-bind-pose defect that produced exploded white shards is fixed |
| M2-CHR-04 | Characters are textured, not flat white | **PASS** | `MATAUDIT` from inside the wasm runtime: soldier 2/2, readyplayer 7/9, michelle 1/1 |
| M2-CHR-05 | One body per pedestrian, no placeholder overlap | **PASS** | `PLACEHOLDER both=0 prim_only=0` in every district; the duplicate-cylinder render path is fixed |
| M2-CHR-06 | Pedestrians cast shadows | **PASS** | Visible in every district frame |
| M2-CHR-07 | Faces and clothing read acceptably at close range | **PASS (marginal)** | Two close-ups. Faces are modelled with eyes, teeth and hair; clothing is modelled geometry. Textures are 7/9 slots on `readyplayer`, so some surfaces are flat colour |
| M2-CHR-08 | Crowd variation is "no clone city" | **FAIL** | Variation is tint plus five model slots only. No hairstyles, no clothing geometry, no body builds, no accessories. Requires art work, not engineering |

## 3. Rendering infrastructure

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-RND-01 | The game can be rasterised in this environment | **PASS** | Six districts plus close-ups, 1280x720, engine's own WebGL2 output |
| M2-RND-02 | A reproducible capture route exists | **PASS** | `tools/lab/visual_capture.mjs` + `game/tests/visual_acceptance.tscn`; command recorded in `docs/evidence/milestone2_visual/README.md` |
| M2-RND-03 | All six districts inspectable in one run | **PASS** | `VISUAL DONE` after all six, every run |
| M2-RND-04 | Frame rate on target hardware | **BLOCKED** | No iPhone, no Metal. See B-02 and `docs/DEVICE_TEST_PLAN.md`. Missing evidence: FPS on device. Responsible: device owner. Minimum action: run the plan, report step-4 FPS |
| M2-RND-05 | Draw-call count on device | **BLOCKED** | Same dependency. Not measured, not claimed |
| M2-RND-06 | Thermal behaviour on device | **BLOCKED** | Same dependency. A CPU rasteriser cannot predict it |

## 4. Runtime correctness

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-RUN-01 | Simulation suite passes | **PASS** | `SIMTEST SUMMARY pass=79 fail=0` |
| M2-RUN-02 | Scale behaviour: growth, clamp, contraction, recovery | **PASS** | All five `SCALEBENCH CHECK` lines PASS |
| M2-RUN-03 | Planner leaves the frame budget to the rest of the game | **PASS** | 1.4 ms of a 5.0 ms budget at 943 records, measured after the fix |

## 5. Device acceptance

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-DEV-01 | A reproducible build that runs on an iPhone | **UNVERIFIED** | Project is pure GDScript with `renderer/rendering_method="mobile"` set; no plugins, no native extensions. It has **not been run on a device** |
| M2-DEV-02 | A written capture and acceptance procedure | **PASS** | `docs/DEVICE_TEST_PLAN.md`, 12 numbered steps with the question each answers |
| M2-DEV-03 | iOS export workflow exists in-repo | **FAIL** | No `export_presets.cfg` is committed. Xogot route needs none; the Xcode route would. Not created because it cannot be tested here and an untested export preset is a claim, not a deliverable |

---

## 6. What remains for 100% Milestone 2 acceptance

Four items, and only one of them is blocked on hardware.

1. **`M2-CHR-08` — crowd variation. FAIL.** Art work: more model variants, or modular wardrobe.
   No device needed. This is the largest genuine gap.
2. **`M2-DEV-03` — committed iOS export preset. FAIL.** Cannot be validated without Xcode.
3. **`M2-RND-04/05/06` — device FPS, draw calls, thermals. BLOCKED.** Requires one iPhone and the
   procedure already written.
4. **`M2-DEV-01` — the build running on hardware. UNVERIFIED.** Same dependency as 3.

Everything else in this matrix is PASS with evidence attached.
