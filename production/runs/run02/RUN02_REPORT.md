# Run 02 — the game actually runs: collision, camera and reliable capture

Continuation of `production/runs/run01/RUN01_REPORT.md`. Run 1 closed on the honest verdict that a
character could be built and carried to a rigged, animated, validator-clean GLB. Run 2 asks a different
question, the one the locked master insists on: **does the shipped game actually run and behave?**

Starting state: branch `arena/ebb627c6-jumboo`, HEAD `3d224ef`, clean tree.

## 1. Headline

The game runs. Three player-blocking defects were found **by running it**, none of which any existing test
suite could see, and all three are fixed and verified:

| # | Defect | Evidence before | Evidence after |
|---|---|---|---|
| 1 | **Floor had no collision in all three scenes** | player spawn `y=0.90`, sinks to `y=-1.632`, `on_floor=false`, camera underground | `Ground/Shape = BoxShape3D`, `settled_y=0.900`, `on_floor=true`, y never leaves `0.900` |
| 2 | **The whole city had no collision** — visual-only mock-up | ray into terrace: `NO HIT`; only 6 physics bodies in the scene, zero from the district | ray into terrace hits `Col_Ashfield_Buildings` at 9.60 m; road surface at `y=0.012`; interior wall at 2.93 m |
| 3 | **Camera clipped inside walls** (bare `Camera3D` 4.2 m behind the pivot) | view filled by the flat's wall interior | `SpringArm3D`, `hair_hit_length` 3.10 of 4.20 — the arm pulls in on contact |

A fourth, methodological defect mattered more than any of them: **capture was lying.** Both the root
viewport and a `SubViewport` returned byte-identical frames after the player had walked and the camera had
been pitched. Four shots produced one unique hash. The fix is `RenderingServer.force_draw(false)` before
each read-back; with it, four shots produce four unique hashes and the images track the game state.

This matters because two earlier conclusions in this session were drawn from stale frames — an "occluding
surface" and an apparent camera failure that were capture artefacts, not game behaviour. Corrected here.

## 2. What was actually executed

Godot 4.7.2 (custom headless-Vulkan build from `tools/runtime/godot-headless-vulkan.patch`,
`SwiftShader Device (Subzero)`, 1280×720), running the **real shipped scene** `game/scenes/ashfield.tscn`:

```
GAME scene_instantiated nodes=80
GAME child: WorldEnvironment, Moon, District, MissionRuntime, Mission, Audio, Player,
            Ground, NPC_Mags, NPC_Calloway, Interact_Latch, Interact_Drawers, Interact_Phone,
            Interact_Receipt, Trace_Print_0..2, FlatDoor, Enforcer_1, Enforcer_2, HUD, Dialogue, Touch
DISTCOL bodies=7 triangles=38648 build_ms=844 meshes_seen=7
SHOT 01_spawn / 02_walked / 03_turned_90 / 04_pitched_down  frames=4 unique=4  RESULT PASS
SHOT player_pos=(-4.8, 0.900295, 5.176664) on_floor=true
SHOT arm_hit_length=3.10 of 4.20
```

The M01 mission controller exposes a real API — `begin`, `on_world_event`, `choose_protect_mags`,
`choose_expose_mags`, `on_dialogue_choice`, `save_checkpoint`, `load_checkpoint`, `clear_checkpoint`,
`objective_label` — and the dialogue system fires Marcus's canon line on start.

## 3. Files changed

- `game/scripts/world_ground.gd` — generates the ground shape from an exported extent at load, so it cannot
  silently go missing again.
- `game/scripts/district_collision.gd` — derives concave collision from the authored district meshes,
  reports body/triangle/build cost, and skips meshes that already have authored bodies.
- `game/scripts/player_controller.gd` — camera path moved under `CameraArm`; pitch now applied to the arm,
  with the camera left unrotated so the spring aims correctly.
- `game/scenes/*.tscn` — `Ground` gets the ground script; `Camera3D` replaced by `SpringArm3D` +
  child camera; `District/DistrictCollision` node added.
- `game/tests/ground_collision_check.gd` — regression guard: spawns all three scenes, asserts a real shape
  and that the player is standing on the floor.
- `game/tests/shoot_scene.gd` — frame-accurate capture with `force_draw`, SHA-256 per frame, and an explicit
  FAIL if every frame is identical.
- `game/tests/capture_frame.gd` — path fixed for the new camera hierarchy.
- `production/governance/` — pristine read-only copies of the locked master and its two embedded sources,
  with hashes and the provenance proof.

## 4. Defects still open — recorded, not hidden

- **District collision is derived from the visual mesh, not an authored proxy.** 38,648 triangles, 844 ms
  build. V10 §14.5 wants a separate collision proxy; the correct end state is a low-poly proxy GLB exported
  from Blender, which is Blender-side asset work and is scheduled, not done. The current state is solid and
  measurable, which is strictly better than no collision, but it is **not** the accepted final form.
- **Collision is built at runtime on the main thread** (844 ms hitch at load). It must move into the
  exported proxy before this can be called performant.
- **The district art is still the synthetic baseline.** The texture atlases are pale slabs and black voids
  (`docs/evidence/godot/04_district_texture_atlas_synthetic.png`), the surfaces read as flat blue-grey, and
  the buildings are massing with window punches. Run 1's `FAIL_ASSET_BASELINE` verdict stands unchanged.
  Nothing in this run improves art quality, and none of this evidence should be read as doing so.
- **M01 has not been played end to end.** The systems were inspected and the world was driven, but the
  mission's full objective chain, the protect/expose decision and the checkpoint round-trip have not been
  exercised. The V10 baseline is 8–10 minutes of meaningful play; there is no measured playthrough yet.
- **Device qualification remains BLOCKED.** SwiftShader is CPU rasterisation, so nothing here is a
  performance measurement. iPhone 16 and iPhone 13 mini remain unverified.

## 5. Verdict

**Run 2 = PASS on "the game runs and is interactable".** The world is solid, the camera behaves, the player
stands on the floor, and capture now reports the truth. **FAIL on "the game is playable to the V10 standard"** —
M01 is not yet a measured playthrough and the art baseline is unchanged.

Next eligible milestone: exercise M01 end to end against its canon dossier and record a measured playthrough
with real interaction results, then continue the district asset work that Run 1's baseline failure demands.
