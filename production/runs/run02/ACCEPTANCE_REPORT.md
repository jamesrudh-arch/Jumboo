# RUN 02 — Toolchain and environment

**Status: FAIL (partially cleared) — not eligible for PASS.**

The roadmap's required proof for Run 02 is: *version and launch logs, capability matrix, Mobile renderer
startup, Xogot compatibility.* Godot and Blender both run and both are now proven **together** on one real
asset. Xogot and the Mobile/Metal target are not proven, and the graphical editors still do not launch. On
the roadmap's own rule — every mandatory acceptance criterion needs supporting proof — this run cannot be
called PASS.

Everything below was measured on this checkout. Claims asserted before this run were re-verified rather
than copied forward, and two of them were wrong.

## 1. Starting state

| Item | Value |
|---|---|
| Branch | `arena/ebb627c6-jumboo` |
| Starting commit | `47229f4` ("Run 02: make M01 actually completable by a player") |
| Working tree at start | clean |
| Godot | 4.7.stable **custom build** `5b4e0cb0f` — patched for headless Vulkan (see `tools/runtime/SETUP_GODOT_RENDER.md`) |
| Blender | 5.2.5 LTS (`bpy` headless) |
| Renderer available | Mobile, via **SwiftShader (CPU)** — no GPU present |

## 2. What was actually done this run

Produced and verified in-engine runtime evidence, then fixed what the evidence exposed.

1. **Two-engine shared-asset integration.** The Blender-authored, Blender-rigged Marcus GLB
   (`marcus_ual.glb`, 52 bones, 46 retargeted clips) was imported into Godot at runtime via
   `GLTFDocument` and animated by Godot's own renderer. Machine-read: `load_err=0`, `bones=52`,
   `animations=46`, `playing=ual_Walk_Loop`, frame written at 900×900.
   Evidence: `docs/evidence/godot/BLENDER_TO_GODOT_CHARACTER.md`, `02_godot_marcus_animated.png`.
   This is the shared-asset test the two-engine requirement asks for, on a real asset.
2. **Blender environment in Godot.** `ashfield_street.glb` and `ashfield_buildings.glb` imported and
   rendered in Godot (`03_godot_district_import.png`). While doing it, the embedded texture atlas was
   extracted and inspected, which is direct evidence for the standing `FAIL_ASSET_BASELINE` verdict: the
   district surfaces are procedural placeholder atlases, not researched scans
   (`04_district_texture_atlas_synthetic.png`).
3. **Running the real game, not a fixture.** `scenes/ashfield.tscn` instantiated headless: 80 nodes,
   `Player` (CharacterBody3D), HUD, District, mission runtime, NPCs, enforcers, interactables, dialogue and
   touch layers all live. 1280×720 runtime frames captured.
4. **Defect: HUD bound to the wrong mission controller — fixed.** `mission_runner.gd` and
   `mission_controller.gd` both join the `mission_controller` group but share no interface, and the HUD
   took the first node in the group. Bound to the M01 controller it threw
   `Invalid access to property or key 'mission_number'` from `mission_hud.gd:132` on every scene load.
   The HUD now selects on the actual contract and tolerates either provider.
5. **Defect: `district_builder._place_interiors()` stacked three 47 m corridors — fixed.** The function
   assumed the interiors asset was three room shells stacked along +Y and duplicated it once per room with
   the offset `Vector3(0,-20,0) * int(name.right(1).to_int())`. Measuring the shipped asset shows all 7
   surfaces span `y = 0..3` and `z = -44.3..3.3` — one continuous corridor with the rooms end to end along
   Z, not stacked along Y. Worse, `"e"`, `"B"` and `"C"` all parse to **0**, so the offset was always zero
   and three full corridors were laid on top of each other. It now places the block once.
6. **Test defect: `ground_collision_check.gd` reported a false failure — fixed.** It asserted
   `Ground/Shape.shape != null` immediately after `add_child()`. Node lifecycle callbacks run on the first
   frame, so only the first scene passed the shape check while all three passed the real physics assertion
   (`settled_y=0.900`, `on_floor=true`). The check is now deferred by one frame. The game was never broken
   here; the test was.
7. **Build tooling made repeatable.** `tools/runtime/godot_env.sh` (runtime env + `godot_run`),
   `tools/runtime/playtest_ashfield.gd` (physics playtest), `tools/runtime/capture_scene.gd` (multi-view
   capture).

## 3. Testes executed

| Suite | Result |
|---|---|
| `district_check` | PASS — 59 checks |
| `district_tour_check` | PASS — 114 checks |
| `ground_collision_check` | PASS — 0 failures (was FAIL, false positive) |
| `scene_collision_check` (new) | PASS — 0 failures |
| `m01_playthrough_check` | PASS — 19 checks |
| `asset_import_check` | PASS |
| `mission_data_check` | PASS |
| `city_data_check` | PASS |
| `mission_runtime_check` | PASS |
| `mission_campaign_check` | 48-mission sweep, slow — exceeded a 300 s timeout mid-campaign (reached M24 with no FAIL lines). **Not recorded as PASS.** |

`playtest_ashfield.gd`: `spawn_y=1.399`, `settled_y=1.399`, `on_floor=true`, `vy=0.000`,
`y_range=1.399..1.399` over 231 frames, walked without falling — **PASS**.

## 4. Capture-path findings (these caused several false "the scene is black" conclusions)

Recorded because they will be hit again by anyone capturing frames here.

* **The root viewport's 3D pass returns black frames** in this headless configuration. Captures must come
  from a `SubViewport` with `own_world_3d = true`. This is a capture limitation, **not** a game defect.
  An earlier conclusion in this session that "district_builder.gd prevents rendering" was an artefact of
  this and is retracted.
* **The scene's own `Camera3D` re-claims `current`** when it enters the tree, silently overriding a camera
  added before `add_child()`. Four "different views" came out byte-identical until the scene cameras were
  explicitly stood down.
* A `SpringArm3D` will collide with the player's own capsule unless the body is excluded; this was added to
  `player_controller.gd`.

## 5. Known open defects

* **A large flat horizontal slab cuts across the street** in every third-person view (visible as the solid
  band in `evidence/views/03_street.png`). A hide-one-node-at-a-time bisect was inconclusive because the
  luminance probe was contaminated by the HUD overlay. Ownership is **not yet identified**. Reproduced
  reliably; **OPEN**.
* **The in-block camera sits outside the room.** The interior room's rear wall is at z≈9.1 and the spring
  arm resolves to z=10.2, so the player camera looks at wall backfaces. The boom was shortened to 2.4 m and
  the player body excluded from the arm, but the placement still needs a proper fix. **OPEN**.
* **District textures are synthetic placeholder atlases.** Carried forward from Run 01 as
  `FAIL_ASSET_BASELINE`; now backed by an extracted atlas image. **OPEN** — needs researched CC0 PBR maps.
* **No vehicle asset.** See §7.

## 6. Blockers (external, with precise causes)

* **Xogot** — not available in this sandbox; compatibility **UNVERIFIED**.
* **iOS / Metal / iPhone 16 + 13 mini** — no macOS/Xcode path and no device. Roadmap Run 02 asks for
  Mobile renderer startup, which is satisfied (`renderer/rendering_method = "mobile"` renders correctly
  under Vulkan); the Metal path and physical-device qualification are **BLOCKED**.
* **Graphical Blender and Godot editor windows** — no display server; `BLOCKED_EXTERNAL`, unchanged.
* **Mobile performance budgets** — the only rasteriser is SwiftShader (CPU). Every in-engine image here
  proves *correctness*, never *performance*. `BLOCKED`.
* **Graphical editors** — `bpy.app.background`, `wm.window_new()` poll failure. Unchanged.

## 7. Vehicle pilot — search log and blocker

R1.6 requires vehicle *meshes*; the project's own catalogue has vehicle *physics* candidates only.

* Catalogue (`research/catalogue/assets.json`) records **GAP-05 closed by VEH-04**: "Generic Sedan with
  modelled interior", 9,525 vertices, GLB export, 2K PBR, commercial licence — **paid**, and the listing
  reports *regional unavailability*. Owner authorisation is required before any purchase.
* GitHub CC0 car packs located (`kayquer/scitizia-frota-64`, `Vuena/free-low-poly-toy-cars-cc0`,
  `kayquer/kit-cidade-lowpoly`). **Rejected**: R1.6 classifies "low-poly starter packs" as STUDY ONLY, and
  Kenney is documented as "not a shortcut to high-realism final art" with "no placeholder assets in final
  build". Using them would breach the no-placeholder rule.
* `production/ASSET_MANIFEST.csv` has **0 vehicle rows** out of 649. Correctly reported rather than padded.

**Blocker:** the vehicle pilot needs either owner approval for VEH-04 or a genuinely free,
production-quality vehicle mesh. Neither is available now.

## 8. Capability matrix delta from Run 01

| Capability | Run 01 | Now |
|---|---|---|
| Godot in-engine 3D render | proven, isolated proof scene | **proven on the real game scene and on a Blender asset** |
| Blender asset → Godot runtime | not proven | **PASS** (52 bones, 46 clips, animated on screen) |
| Godot graphical editor | BLOCKED | BLOCKED |
| Mobile/Metal target | BLOCKED | Mobile renderer runs; Metal **UNVERIFIED** |
| Xogot | UNVERIFIED | UNVERIFIED |
| Device qualification | BLOCKED | BLOCKED |

## 9. Git

Branch `arena/ebb627c6-jumboo`. Commit and push recorded at the end of this run.

## 10. Next eligible run

**Run 03 — Blender-to-Godot pipeline.** Its required proof (blend, GLB, validator report, import log,
runtime capture, automated test) is now *partly* satisfiable: the character path already produces all of
those. Run 03 should formalise the contract for a *static environment* asset and close the missing
validator/import-log evidence for the district blocks, which is also the fastest route to retiring the
`FAIL_ASSET_BASELINE` defects listed above.
