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
| M2-CHR-02 | All clips actually animate | **PASS** | `B17AUDIT`: 43/43 clips move where the source moves. Re-confirmed independently: leg-bone local rotation spans 1.157 rad over 40 frames of `Walk_Loop`, and clip data carries 8 cm of hip translation |
| M2-CHR-03 | Skinned crowd renders as coherent humans | **PASS** | Frames, all districts, after the crowd was restricted to the one rig that survives animation (B-19). Earlier frames in this milestone contained exploded bodies that had been mistaken for lying debris |
| M2-CHR-04 | Characters are textured, not flat white | **PASS** | `MATAUDIT` from inside the wasm runtime: soldier 2/2, readyplayer 7/9, michelle 1/1 |
| M2-CHR-05 | One body per pedestrian, no placeholder overlap | **PASS** | `PLACEHOLDER both=0 prim_only=0` in every district; the duplicate-cylinder render path is fixed |
| M2-CHR-09 | Every rig shipped in the crowd is intact under real clips | **PASS (by exclusion)** | `SKINEXT`: `readyplayer` PASS on Walk/Idle/Jog. The other three rigs FAIL and are not shipped - see B-19 |
| M2-CHR-06 | Pedestrians cast shadows | **PASS** | Visible in every district frame |
| M2-CHR-07 | Faces and clothing read acceptably at close range | **PASS (marginal)** | Two close-ups. Faces are modelled with eyes, teeth and hair; clothing is modelled geometry. Textures are 7/9 slots on `readyplayer`, so some surfaces are flat colour |
| M2-CHR-08 | Crowd variation is "no clone city" | **FAIL** | Now a SINGLE model plus tint. Three of the five model slots were removed because those rigs are broken under animation (B-19), so this requirement is further from met than it was, and is recorded that way. Requires the retarget fix plus art work |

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

Four items. One needs code, one needs Xcode, two need a phone.

1. **`M2-CHR-08` — crowd variation. FAIL.** Two things, in order:
   a. **B-19**, the retarget defect that forced the crowd down to one rig. Suspected cause identified:
      `role_map()` binds all three destination spine joints to the same source bone. Fix, reconvert,
      require `SKINEXT RESULT PASS` on all four rigs. **No device needed.**
   b. Art work: more model variants or modular wardrobe. **No device needed.**
2. **`M2-DEV-03` — committed iOS export preset. FAIL.** Cannot be validated without Xcode, so an
   untested preset would be a claim rather than a deliverable. Deliberately not committed.
3. **`M2-RND-04/05/06` — device FPS, draw calls, thermals. BLOCKED.** One iPhone and the procedure
   already written (`docs/DEVICE_TEST_PLAN.md`).
4. **`M2-DEV-01` — the build running on hardware. UNVERIFIED.** Same dependency as 3.

Everything else in this matrix is PASS with evidence attached.

---

## 7. What this milestone found that every previous report missed

Four defects, each of which passed `SIMTEST pass=79 fail=0` and every other headless check:

| defect | how it hid | how it was found |
|---|---|---|
| identity bind poses | tests assert poses are written, never that a vertex lands anywhere | first rendered frame: white shards |
| JPEG textures | desktop decodes JPEG; the wasm build has no JPEG codec at all | runtime `MATAUDIT` reporting `with_texture=0` |
| duplicate crowd body | invisible while both render paths were textureless | first textured frame: a cylinder at every pair of feet |
| three broken rigs | probes used the bind pose or `A_TPose`; `get_bone_global_pose()` is stale under the dummy renderer | rendering each rig playing the clip it actually plays |

The common cause is worth stating plainly: a test suite that never rasterises a pixel can certify a
game that renders catastrophically wrong. The visual capture rig built in this phase is what closes
that hole, and it is now the gate for every visual claim.
