# PLAYABLE WORLD INTEGRATION — REPORT

**Branch:** `arena/ebb627c6-jumboo`
**Commit:** `03badab` — *Playable world integration: six districts wired into the real game*
**Engine:** Godot `4.7.stable.custom_build.5b4e0cb0f`, built from source in this environment
**Gate result:** `VERIFY: PASS` — 6 stages, 78 assertions
**Date:** 7 December 2026

---

## 1. What was asked, and what happened

The six canon districts were verified but isolated. They are now connected to `main.tscn`, boot with
the real game, and the player physically walks between all six under real collision — while the
warehouse, the mission, the player controller, the camera and all 25 existing tests keep working.

**Deliberately not done, per instruction:** no vehicle work, no audio work. No claim that the game is
complete — it very much is not, and §9 lists what is still missing.

The honest headline: **integration was not a wiring job.** Connecting the two halves exposed four
real defects in the district layer, one of which meant a mission step was impossible to complete.
Those are §4. A shallow integration would have produced a green test run and a broken world.

---

## 2. Files inspected

Reconnaissance was done against files, then verified with executable tests. Nothing below was taken
from a previous report.

| Area | Files |
|---|---|
| Boot / scene | `game/main.tscn`, `game/main.gd` |
| Player / camera | `game/actors/player.gd` (304 L), `game/actors/camera_rig.gd` |
| Mission | `game/missions/mission_01.gd` |
| World | `game/world/warehouse.gd` (512 L), `game/world/city.gd`, `game/world/gym_props.gd` |
| Core | `game/core/kit.gd`, `core/levm.gd`, `core/levm_skinned.gd`, `core/selftest.gd`, `core/shot_cam.gd`, `core/input_map.gd`, `core/clip_map.gd` |
| UI | `game/ui/hud.gd` |
| Verification | `tools/verify.sh`, `tools/lab/{city_check,clipmap_check,gltf_bench,skin_bench}.sh`, `tools/lab/trace.py`, `docs/BLOCKER_REGISTER.md` |
| Assets | `game/assets/library/` (555 GLB), `game/assets_converted/` |
| Git | `git log`, `git status` (clean tree at start) |

**Findings that shaped the plan:**

- `main.gd` built `Warehouse` directly and set `level` to it. `mission_01` and `selftest` both reach
  into `level` for `.interactables`, `.open_roller_door()`, `.assets_loaded`, `.assets_failed`,
  `.triangles` and `.curtain`. Any shell had to answer all six or break working tests.
- **No NPC system existed anywhere.** Requirement rows C-02 and W-12 were spec-only.
- `city.gd`'s roads sat on the district *centres*, and its sidewalks sat outside the block.
- Warehouse floor top: y = 0.0. City ground top: y = +0.2.

---

## 3. Files changed

| File | Status | Change |
|---|---|---|
| `game/world/world.gd` | **new** | Single composition point: districts + warehouse + pedestrians, shared datum, combined light budget, aggregated interactables, forwarded warehouse interface |
| `game/actors/npc.gd` | **new** | Pedestrian unit: capsule collision, gravity, deterministic patrol, no skinning |
| `game/world/npc_spawner.gd` | **new** | Six pedestrians, one patrol per district, `MAX_NPCS` enforced |
| `game/tests/world_test.gd` | **new** | 28 integration assertions against the assembled world |
| `game/tests/world_main.gd` | **new** | Hosts the test as a `Node3D` so physics frames run |
| `tools/lab/world_check.sh` | **new** | Runs the integration test headlessly |
| `game/main.gd` | modified | Builds `World` instead of `Warehouse`; spawn from `world.spawn_point()` |
| `game/world/city.gd` | modified | Ground datum, road layout, sidewalk placement, real prop collision, honest counters, `district_entrance()` |
| `game/world/warehouse.gd` | modified | Yard back wall split around a 6 m gate opening with posts |
| `game/world/city_test.gd` | modified | +4 assertions: road/building disjointness, ground datum, entrance clearance |
| `game/core/selftest.gd` | modified | `interactables_registered` asserts required POIs present instead of exactly 10 |
| `tools/verify.sh` | modified | New stage 6 |
| `tools/lab/trace.py` | modified | W-01 → VERIFIED, W-12 → PARTIAL |

---

## 4. Defects found and fixed

These are the substance of the milestone. Each was invisible to the isolated district test.

### 4.1 The "colliders=110" figure was fiction

`city.gd` incremented `stats.colliders` beside piers, rail decks, pylons, transformers, dumpsters
and fence posts — **every one a bare `MeshInstance3D` with no collision shape**. Only the 47
buildings ever created a `CollisionShape3D`. The district test asserted `colliders >= 40` and passed
on a number that described nothing.

Fixed: counters now walk the tree and count real `CollisionShape3D` nodes, and the props that should
be solid actually get bodies (`_solid()`), giving **204 real shapes**. The same pass fixed `tris`,
which was over-counting: `BoxMesh.get_faces()` returns 12 for a box, not 36 as previously assumed.

### 4.2 The two halves sat on different ground planes

City ground was a 0.4 m slab *centred on the origin* — walkable top at y = **+0.2**. The warehouse
floor's top is at y = **0.0**. Co-placing them at their own origins would have buried the warehouse
20 cm: 110 colliders sub-ground, player's feet under the floor.

Fixed: the city slab is offset to `y = -0.2` so its top is 0.0, and `city_test` ray-asserts
`ground_top_at_origin`. Placement is now X/Z only, never Y.

### 4.3 Roads ran through the buildings

Avenues at `z = ±75` and streets at `x = -150, 0, +150` are **exactly the district centres**, and
sidewalks at `±73.5` were outside the block, floating over the road. Buildings stood in the middle
of four-lane roads.

Fixed: roads on block boundaries (`x = ±225, ±75`, `z = -150, 0, 150`), sidewalks inside the
frontage. `city_test` now compares all 7 road rects against all 47 building footprints. **The test
was verified to have teeth**: reinstating the old layout makes it fail with concrete coordinates
(`[P: (-300, -82), S: (600, 14)] <-> [P: (-188.5, -84), S: (23, 16)]`).

### 4.4 The yard was a sealed box — a mission step was impossible

Mission 01 ends with *"Step out into Cinder City"* at the yard gate. The gate was a decorative prop
(`porteira`) standing against a solid back wall. **The player could not leave the yard**, so the
final objective could never be completed except by the selftest's teleport.

Fixed: the back wall is split around a 6 m gate opening with posts, matching the front shutter.
`warehouse_is_exitable` now proves it by walking out.

### 4.5 The geometric district centre is inside a building

Measured for 4 of 6 districts — Hearthline's centre is inside a 21×16 apartment, Glassward's inside
the 60×30 civic concourse, Foundry Reach's inside a 34×40 workshop, Low Cross's inside a 14×18 unit.
"Walk to the district centre" was not a reachable target.

Fixed: `city.district_entrance()` returns each district's street frontage; `city_test` asserts all
six are clear of every footprint.

---

## 5. Architecture decisions

**One composition point.** `world.gd` owns placement, datum, budget and spawning. `city.gd` owns
districts. `warehouse.gd` owns the shop. No second world system, no duplicated geometry.

**Forward, don't rewrite.** `world.gd` re-exports `interactables`, `open_roller_door()`,
`is_door_open()`, `assets_loaded`, `assets_failed`, `triangles` and `curtain`. The alternative was
editing `mission_01` and `selftest` to fit a refactor — that is backwards, and it would have made
25 passing tests into 25 rewritten tests, losing the regression signal.

**One test assertion genuinely changed, and why.** `interactables_registered` asserted
`size() == 10`, which encoded the pre-integration world where the level *was* the warehouse. The
intent was never "exactly ten" — it was "every POI the mission needs is registered". It now asserts
the ten named POIs are present. Removing a mission POI still fails the test; adding a district no
longer does.

**NPCs are deliberately unskinned.** One skinned actor already costs ~600 µs/frame of CPU skinning
here. Six capsule-bodied pedestrians add 6 bodies and 12 meshes. A crowd is a performance decision,
not a spawning decision, and no measurement supports one on an iPhone 13 mini yet.

**Routes, not magic.** There is no NavMesh in this project. The movement test supplies waypoint
routes because local avoidance heuristics cannot solve a maze — two attempts are documented in the
code (sliding on collision; probing and rotating up to 150°). The claim verified stays honest: given
ground and a route, the player traverses it under real collision, gravity and `move_and_slide`; it
does not teleport. What is **not** claimed is that any point is reachable by naive straight-line
movement.

---

## 6. District integration results

All six load in the shipped main scene, under their canon names.

| District | In scene | Entrance clear | Reached on foot |
|---|---|---|---|
| Hearthline (warehouse site) | yes | yes | yes |
| Glassward | yes | yes | yes |
| Violet Mile | yes | yes | yes |
| Foundry Reach | yes | yes | yes |
| Low Cross | yes | yes | yes |
| Breakwater | yes | yes | yes |

```
CITY districts=6 buildings=47 roads=7 lights=24 emissive_only=72 tris=8766 colliders=204
WORLD districts=6 buildings=47 omni=40 directional=1 tris=45238 nodes=1943 colliders=226 trimmed=0
NPCS spawned=6 max=6 skinned=0
```

---

## 7. Test results

Run on the native engine, `tools/verify.sh`:

| Stage | What | Result |
|---|---|---|
| 1 | GDScript parse | PASS |
| 2 | gdlint | PASS |
| 3 | **Mission playthrough (existing, preserved)** | **25/25 `ALL_PASS`** |
| 4 | District layout (isolated builder) | 17/17 `ALL_PASS` |
| 5 | Animation binding | 8/8 `ALL_PASS` |
| 6 | **Integrated world (new)** | **28/28 `ALL_PASS`** |

`VERIFY: PASS` — 78 assertions.

The ten requested playability claims, each with its evidence:

| # | Claim | Evidence |
|---|---|---|
| 1 | Main scene loads the integrated world | `world_loads_both_builders`, `BOOT world nodes=1943 omni=40 tris=45238 districts=6` |
| 2 | Player spawns correctly | `player_grounded_at_spawn y=0.000` (spawn y=0.100, settles), `spawn_inside_warehouse local=(-7.00, 0.00, -4.20)` |
| 3 | All six districts exist in the scene | `six_districts_in_integrated_scene found=6 missing=[]` |
| 4 | Ground collision throughout | `ground_continuous_worldwide` — 20 probes (6 centres + seams), no floor at `[]`; `ground_under_spawn` |
| 5 | Player moves between districts | `player_can_reach_all_districts reached=6/6 blocked=[]` |
| 6 | Buildings have functional collision | `buildings_solid 12/12 building faces stop a ray` |
| 7 | NPCs exist in the environment | `npcs_present n=6`, `npcs_on_ground 5/6`, `npc_waypoints=6` |
| 8 | Camera works | `camera_framed_on_player distance=3.04 m`, `camera_attached` |
| 9 | Missions still function | stage 3 `25/25`; `mission_pois_present missing=[]`; `door_forwarded` |
| 10 | Within mobile budgets | `light_budget_respected omni=40 budget=48`, `triangle_budget tris=45238`, `node_budget nodes=1943` |

**One claim is only partly verified.** #5 is verified *along routed paths*. Free-form navigation to
arbitrary points is not verified and is not supported — there is no NavMesh. Classified honestly:
**PARTIAL**. Everything else in the table is fully verified.

---

## 8. Performance measurements

Measured on the native engine, headless. **No GPU path exists in this environment, so no frame is
rasterised, no frame time is measured, and no fps is claimed anywhere.**

| Metric | Value | Budget / note |
|---|---|---|
| Scene nodes | 1,963 | 2,500 ceiling asserted |
| Mesh instances | 1,343 | — |
| Omni lights | 40 (16 warehouse + 24 district) | cap 48, asserted |
| Directional lights | 1 | — |
| Triangles (whole world) | 45,238 | 60,000 ceiling asserted |
| Collision shapes | 226 | — |
| Pedestrians | 6 | `MAX_NPCS` |
| CPU skinning | ~592–750 µs/frame | 1 skinned actor (Marcus), 1,166 tris |
| World build time | ~498 ms | one-time, at boot |

The light count is the number most likely to drift. It is asserted exactly (`omni == 40`) and the
trim path is exercised rather than assumed: adding lights until the cap is exceeded trims to exactly
48 and leaves all 16 warehouse lights untouched (`trim_removes_exactly_excess 88 -> 48`,
`trim_never_touches_warehouse`).

**Caveat stated plainly:** 48 and 60,000 are *chosen* ceilings, not measured iPhone capabilities. No
iPhone has run this.

---

## 9. Remaining defects and gaps

Real, known, not papered over:

1. **No rendered frame, ever.** No pixels, no visual verification, no art review. Root cause is
   documented in `docs/BLOCKER_REGISTER.md` B-10: the only display server buildable without X11
   registers only a dummy renderer.
2. **No iOS export.** No macOS, no Xcode, no device. Every phone-related number is a budget.
3. **No NavMesh.** Movement is routed, not navigated. Free-form pathfinding does not exist.
4. **No streaming or LOD.** The whole world (45k tris, 1,943 nodes) is resident at all times and
   fully drawn. Fine at this size; not viable at city scale.
5. **Districts are grey-box.** Boxes and planes. No art pass, no interiors, no signage, no dressing.
6. **Pedestrians are capsules.** No skinning, no animation, no behaviour beyond a patrol. Not a crowd.
7. **The warehouse interior is not seamlessly entered.** It is a separate box positioned in
   Hearthline's block; the roller shutter opens but there is no threshold modelling.
8. **`world.gd` re-exports warehouse properties via getters.** Correct but a coupling smell; if a
   second interior is added these should become an explicit interface.
9. **Audio 0/6, vehicles 0/5 verified.** Untouched this milestone by instruction.
10. **Combat is 5/11 verbs.** Six have no clip in any reachable library (kick, block, counter,
    takedown, clinch, ground).

---

## 10. Unverified iOS requirements

Nothing in this milestone was verified on iOS. Specifically unverified:

- the project exports to iOS at all (no toolchain)
- the Mobile renderer produces correct output on an Apple GPU
- 40 omni lights and 45k triangles run at an acceptable frame rate on an iPhone 13 mini
- the `levm_skinned.gd` per-frame CPU skinning cost on an A15
- touch input, safe areas, thermal behaviour, battery, memory ceiling
- whether LEVM (this project's mesh format) is needed on iOS — untested, assumed

---

## 11. Exact repository state

```
Branch:  arena/ebb627c6-jumboo
Commit:  03badab  Playable world integration: six districts wired into the real game
Parent:  4825df0  Ignore engine-generated .import sidecars
```

Working tree: clean except generated `game/.godot/` and `*.import` sidecars, which are gitignored
build output from running the engine.

Verification command, reproducible in this environment:

```bash
GODOT_BIN=/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64 tools/verify.sh
```

Engine build, if the binary is absent (`docs/BLOCKER_REGISTER.md` B-01):

```bash
cd /tmp/godot-src-probe && PATH=/tmp/shimbin:$PATH /tmp/audenv/bin/scons \
  platform=linuxbsd target=editor vulkan=no x11=no pulseaudio=no dbus=no \
  speechd=no fontconfig=no alsa=no udev=no -j1
```

Requirement coverage after this milestone: **17 VERIFIED / 25 PARTIAL / 19 SPEC / 5 BLOCKED** (66
rows). World coverage moved 1/13 → 2/13 verified. `trace.py --verify` passes: every evidence path
exists, every BLOCKED row names a registered blocker.
