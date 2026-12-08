# Milestone 2 — requirement-by-requirement acceptance matrix

Every status is **PASS / FAIL / BLOCKED / UNVERIFIED**, and every status carries the evidence that
justifies it or the exact evidence that is missing. No status here is an opinion.

**Commit of record:** the head of branch `arena/ebb627c6-jumboo`.

**The single most important line in this document:** the visual requirements are **PASS on appearance
and BLOCKED on performance**. The frames in `docs/evidence/milestone2_visual/` come from a CPU
rasteriser (SwiftShader). They prove geometry, materials, skinning, lighting and composition. They
prove nothing about frame rate, Metal shading precision or thermals on an iPhone.

---

## 1. Crowd and population

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-POP-01 | Crowd populates all six districts | **PASS** | `VISUAL district` for all six in the final capture, with the two accepted rigs: Hearthline 14, Glassward 27, Violet Mile 29, Foundry Reach 37, Low Cross 54, Breakwater 21+ bound within 45 m. `PLACEHOLDER` in all six reports `both=0 prim_only=0 neither=0` |
| M2-POP-02 | Animated crowd meets a floor of 24 | **PASS** | `CROWDTEST ALL_PASS` re-run with the final two-rig crowd: Hearthline 78, Glassward 79, Violet Mile 116, Foundry Reach 85, Low Cross 107, Breakwater 64 animated. Worst-case sample across all districts is **64**, against a floor of **24**. `anim_us` 829-1155. The floor and the 0.8 recovery factor were not touched |
| M2-POP-03 | District density is district-specific, not uniform | **PASS** | `SIMTEST heavier_district_denser`: Glassward > Hearthline; re-measured this build |
| M2-POP-04 | Population survives demand pressure without starvation | **PASS** | `B18AUDIT ALL_PASS`: settled 606, after_travel 606, demand_spike 874, demand_collapse 96, recovered 781 (0.96-0.98 of target) |
| M2-POP-05 | Simulation cost stays inside its own budget under load | **PASS** | `SCALEBENCH sim_within_budget PASS`. This was **FAILING** at the start of this phase: the tier planner cost 8.8 ms at ~1,000 records against a 5 ms budget. Now 1.4 ms after replacing the sort and the per-candidate dictionaries |

## 2. Character art and animation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-CHR-01 | Character rest heights are correct | **PASS** | `B17AUDIT ALL_PASS measured=4/4`: 1.596 / 1.569 / 1.369 / 1.638 m |
| M2-CHR-02 | All clips actually animate | **PASS** | `B17AUDIT`: 43/43 clips move where the source moves. Re-confirmed independently: leg-bone local rotation spans 1.157 rad over 40 frames of `Walk_Loop`, and clip data carries 8 cm of hip translation |
| M2-CHR-03 | Skinned crowd renders as coherent humans | **PASS** | Frames of all six districts in `docs/evidence/milestone2_visual/`. All four rigs now render as upright, textured humans (B-19 resolved); earlier frames in this milestone contained exploded bodies that had been mistaken for lying debris |
| M2-CHR-04 | Characters are textured, not flat white | **PASS** | `MATAUDIT` from inside the wasm runtime: soldier 2/2, readyplayer 7/9, michelle 1/1 |
| M2-CHR-05 | One body per pedestrian, no placeholder overlap | **PASS** | `PLACEHOLDER both=0 prim_only=0` in every district; the duplicate-cylinder render path is fixed |
| M2-CHR-09 | Every rig shipped in the crowd is intact under real clips | **PASS** | `SKINEXT RESULT PASS fails=0`, 12/12 across all four rigs and all three clips, so the two SHIPPED rigs are covered and the two excluded ones stay measured. Hard gate in `tools/lab/sim_check.sh`. Note this guard proves geometry, not arm posture - that gap is what B-21 records |
| M2-CHR-06 | Pedestrians cast shadows | **PASS** | Visible in every district frame |
| M2-CHR-07 | Faces and clothing read acceptably at close range | **PASS (marginal)** | Two close-ups. Faces are modelled with eyes, teeth and hair; clothing is modelled geometry. Textures are 7/9 slots on `readyplayer`, so some surfaces are flat colour |
| M2-CHR-08 | Crowd variation is "no clone city" | **FAIL** | Still FAIL, re-examined this cycle and confirmed. Two acceptable human rigs ship (readyplayer x3, michelle x1), which is real variation in body, clothing and texture - but it is TWO humans, not the four this row previously claimed, because `xbot` is not human and `soldier` animates wrongly (B-21). Measured appearance: readyplayer 10 surfaces / 7 base-colour textures / modelled head, beard, teeth, eyes; michelle 1 textured 512x512 surface, athletic build. Distinct body proportions and silhouettes are visible in `shot-closeup_model_readyplayer.png` vs `shot-closeup_model_michelle.png`. NOT met because two models over 100+ pedestrians still reads as a crowd of clones. This cycle found B-21's exact cause (`soldier`'s `clavicle_l` rest is not the mirror of `clavicle_r`, so the retargeted delta lands the left arm 180 deg out) but did not ship a repair, so the third rig is still not available and this row stays FAIL |

## 3. Rendering infrastructure

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-RND-01 | The game can be rasterised in this environment | **PASS** | Six districts plus close-ups plus a per-model close-up set, 1280x720, the engine's own WebGL2 output, captured from `game.pck` rebuilt at the commit of record |
| M2-RND-02 | A reproducible capture route exists | **PASS** | `tools/lab/visual_capture.mjs` + `game/tests/visual_acceptance.tscn`; command recorded in `docs/evidence/milestone2_visual/README.md` |
| M2-RND-03 | All six districts inspectable in one run | **PASS** | `VISUAL DONE` after all six, every run |
| M2-RND-04 | Frame rate on target hardware | **BLOCKED** | No iPhone, no Metal. See B-02 and `docs/DEVICE_TEST_PLAN.md`. Missing evidence: FPS on device. Responsible: device owner. Minimum action: run the plan, report step-4 FPS |
| M2-RND-05 | Draw-call count on device | **BLOCKED** | Same dependency. Not measured, not claimed |
| M2-RND-06 | Thermal behaviour on device | **BLOCKED** | Same dependency. A CPU rasteriser cannot predict it |

## 4. Runtime correctness

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-RUN-01 | Simulation suite passes | **PASS** | `SIMTEST SUMMARY pass=82 fail=0` |
| M2-RUN-02 | Scale behaviour: growth, clamp, contraction, recovery | **PASS** | All five `SCALEBENCH CHECK` lines PASS |
| M2-RUN-03 | Planner leaves the frame budget to the rest of the game | **PASS** | 1.4 ms of a 5.0 ms budget at 943 records, measured after the fix |

## 5. Device acceptance

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M2-DEV-01 | A reproducible build that runs on an iPhone | **UNVERIFIED** | Project is pure GDScript with `renderer/rendering_method="mobile"` set; no plugins, no native extensions. It has **not been run on a device** |
| M2-DEV-02 | A written capture and acceptance procedure | **PASS** | `docs/DEVICE_TEST_PLAN.md`, 12 numbered steps with the question each answers |
| M2-DEV-03 | iOS export workflow exists in-repo | **PASS (config only)** | `game/export_presets.cfg` committed and **parsed by the engine itself**: `IOSCHECK SUMMARY pass=11 fail=0`. Verified: platform is `iOS`, bundle id reverse-DNS, min iOS 16.0, relative export path, `tests/*` excluded from the shipped bundle, and the project agrees (`rendering_method=mobile` in both keys, landscape orientation, touch-to-mouse). Gated in `tools/lab/sim_check.sh`. **Not verified:** that the export runs, signs, installs or launches — that needs Xcode and an Apple signing identity, see §6 |

---

## 6. What remains for 100% Milestone 2 acceptance

Three items. One is art work with no external dependency, two need hardware.

1. **`M2-CHR-08` — crowd variation. FAIL. Needs art, no device.** Two acceptable human rigs ship
   (`readyplayer`, `michelle`). `xbot` was removed because it is an android rather than a human, and
   `soldier` was removed because its arms hold a permanent raised posture. That leaves two humans over
   a crowd of 100+, which is real variation in body, clothing and texture but still reads as a crowd of
   clones. Closing this needs one of, in order of cost:
   a. **Fix `soldier`'s arm posture (B-21).** Recovers a third human count without any new art. The
      joint mapping and both retarget conjugations are already ruled out; the next measurement is the
      arm bones' local roll against the source library's. **No device needed.**
   b. **Add human rigs** from the catalogue already acquired, each required to pass `SKINEXT`, a
      texture check and a rendered-frame check of arm posture - not just load success.
   c. **Modular wardrobe or tint sets** on the existing rigs, which is explicitly NOT counted as
      character variation on its own.
2. **`M2-DEV-03` — iOS signing and export. PARTIALLY DONE.** The export configuration is committed and
   validated (`IOSCHECK 11/11`), so the in-repo half is complete. What remains is executing the export:
   it needs Xcode, an iOS export template and an Apple signing identity. Nothing in this repository can
   produce that, and no claim is made that the export succeeds.
3. **`M2-DEV-01`, `M2-RND-04/05/06` — device validation, FPS, draw calls, thermals. BLOCKED.** One
   iPhone plus the procedure already written (`docs/DEVICE_TEST_PLAN.md`, 12 numbered steps). No CPU
   rasteriser can predict Metal frame rate or thermal behaviour, so these stay BLOCKED rather than
   estimated.

**Corrected in this revision, and why the correction matters.** The previous revision marked
`M2-CHR-08` PASS on the strength of four rigs being in the crowd. That was wrong twice over: `xbot` is
not a human, and `soldier` animates with a permanently raised arm that no headless check could catch
because a raised arm does not violate a body-extent bound. Enabling rigs because they load, rather than
because they survive a rendered frame, is precisely the failure this milestone has repeated. The row is
FAIL, and the two exclusions are each backed by a measurement and a frame.

**Closed and still closed:** `B-19` skinning (mesh/bone space) — see `docs/BLOCKER_REGISTER.md`.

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
