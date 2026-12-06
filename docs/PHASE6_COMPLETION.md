# Phase 6 — what is actually finished

Measured 6 December 2026 on branch `arena/ebb627c6-jumboo`. Every number below came out of a run.
Where something is not verified it says so in the same sentence, not in a footnote.

---

## 1. The warehouse exists in the game

Not a scene file, not a plan: `game/world/warehouse.gd` builds a 22 × 16 m industrial hall with a
12 m walled yard, and it is the level the game boots into.

```
P LEVEL warehouse assets=69 failed=0 triangles=26834 interactables=10
```

Fourteen screenshots of it are in `docs/evidence/warehouse_v1/`. They are captures out of the real
renderer, taken by `game/core/shot_cam.gd` during a real run, not mock-ups.

| shot | what it shows |
|---|---|
| `shot_01_wake_bedroom`, `02_bedroom_wide` | bed, seating corner, mirror, shelving, rug, practical lamp |
| `shot_03_training_bay` | weapon rack with pegs, wall target, bench, tool trolley |
| `shot_04_workbench` | pegboard with tools, bench, parts rack, cabinet |
| `shot_05_phone_table` | phone table with the story phone object, chairs, cabinet |
| `shot_06_storage_aisle` | closed roller shutter, storage island, racking |
| `shot_07_shutter_closed` | the shutter, closed |
| `shot_08_shutter_open` | **the same camera after `open_roller_door()` — you can see through into the yard** |
| `shot_09_yard`, `09b_yard_wide`, `15_courtyard_gate` | lit enclosure, gate, fence, planters, looking back in through the opening |
| `shot_10_room_wide` | the length of the hall: bedroom, dividers, storage, training bay in one frame |
| `shot_11_training_props`, `14_rack_island` | the authored props and the storage furniture |

The street and neighbourhood are **not** in this scene. No airport, no plane, no city roads.

## 2. The four warehouse props are authored, in game, and not primitives

`game/world/gym_props.gd` builds the punching bag, training dummy, full-length mirror and roller
shutter from real geometry with real materials. They exist in no reachable pack, so they are built
rather than substituted.

| prop | size | budget |
|---|---|---|
| punching bag | bracket-to-base 2.1 m | ~600 tris, 4 materials |
| training dummy | 1.95 m, free-standing, spring coil | inside KayKit's 200–1000 range |
| full-length mirror | 0.72 × 1.72 m pane, metallic 1.0 | reads as a mirror, not a grey panel |
| roller shutter | 6.0 × 2.8 m opening, 0.115 m slats, 3.15 m travel | functional |

`TEST PASS authored_props_present 4 props` asserts all four are in the tree. The shutter's travel is
asserted by driving it: `TEST PASS roller_door_actually_opened y 0.11 -> 3.15`.

## 3. Assets are imported, and here is what "imported" means

Godot's export template has **no glTF module** — `ClassDB.class_exists("GLTFDocument")` is false.
Import is editor-only. So glTF is converted offline to LEVM (`tools/pipeline/convert_mesh.py`) and
rebuilt at runtime as real `ArrayMesh` + `StandardMaterial3D` + `ImageTexture`.

**69 assets are in the scene**, zero failures, 26,834 triangles:

furniture (bed, chairs, shelving, cabinets, rugs, lamps, couch, armchair, tables, picture frames),
props (workbench, tool trolley, parts rack, crates, pallets, drums, planters, fences, lights,
fire extinguisher, glass partition), structure (doors, pillars, pallets), nature (tree, shrubs),
and one rigged character.

Three defects were found by looking at the frames rather than the asset list, and all three are
fixed and guarded:

- **JPEG is compiled out of the template.** Every JPEG-textured asset rendered flat white. The
  converter now re-encodes to PNG; zero JPEG textures remain; `TEST PASS all_textures_decoded
  failed=0`.
- **`COLOR_0` was not exported.** Crates and pallets get their whole look from normalized ushort
  vertex colours. They rendered as white solids. LEVM now carries vertex colours.
- **Two kits were the wrong asset for the job** — `fk_box_closed` and `sk_shelf_wall_120` carry a
  product-signage atlas as a second material, so their faces read as black panels. Replaced with
  actual crates and furniture shelving.

## 4. The character walks

`multidao_10`: 1,166 tris, 19 joints, 10 clips, single material, 1.86 m.

```
TEST PASS character_rig_loaded      joints=19 clips=10
TEST PASS character_not_bind_pose   max vertex offset from bind pose=0.509 m
```

The path there took three findings, all in `docs/TECHNICAL_COMPATIBILITY.md` §5:

1. `Skeleton3D` + `Skin` was built exactly as documented, bone poses changed, and **not one pixel
   moved** in this export template. Verified by forcing a 1.4 rad shoulder rotation and re-capturing
   a byte-identical bind pose.
2. The exporter wrote **local** rest matrices where inverse-bind matrices need **model-space** ones,
   and joints without a translation channel inherited their **global** rest position, which doubled
   the hierarchy and stretched him to 6.7 m.
3. Fixed by CPU skinning: 899 vertices × 4 weights, rebuilt per frame, **0.9 ms/frame measured**.

`tools/pipeline/verify_skin.py` reproduces the runtime arithmetic offline:

```
bind error  0.000000  PASS
  OK   andar   dur=1.00  height=1.89  travel=0.76
  OK   correr  dur=0.67  height=1.89  travel=1.09
RESULT PASS (bind_err=0.000000, max posed height=2.41 m)
```

**Not done:** clip blending, foot planting, root motion. Ten clips are bound and selectable; a
locomotion blend space is not.

## 5. Tests

```
tools/verify.sh  ->  VERIFY: PASS
--autotest       ->  TEST SUMMARY pass=25 fail=0 / TEST RESULT ALL_PASS
```

New assertions this phase, on top of the 22 that already passed:

| test | result |
|---|---|
| `assets_loaded >= 40` | 69, 26834 triangles |
| `no_missing_assets` | `[]` |
| `all_textures_decoded` | `failed=0` |
| `authored_props_present` | 4 props |
| `character_rig_loaded` | joints=19 clips=10 |
| `character_not_bind_pose` | 0.509 m from bind pose |

Existing gameplay is untouched and still passing: walk, strafe, grounded, no-NaN, camera, ten
interactables, `mission_complete step=7`, `roller_door_actually_opened y 0.11 -> 3.15`.

## 6. Performance — measured and not measured

| measured | value |
|---|---|
| skinned character (CPU) | **0.9 ms/frame**, 240-frame average |
| scene nodes / mesh instances | 446 / 298 |
| level triangles | 26,834 across 69 assets |
| lights | 17, of which 2 cast shadows (512 px) |
| renderer / viewport | `mobile`, 1280 × 1280 |

**Not measured, not claimed: frame rate on any device.** This environment has no GPU; it renders
through a software rasteriser at roughly 0.5 fps, which says nothing about a phone. The `PERF`
block prints `headless=` and an explicit note so the log cannot be misread as a frame-rate claim.

**Still blocked on hardware:** sustained frame rate and thermals on iPhone 13 mini (floor) and
iPhone 16, memory high-water mark, and whether `Skeleton3D` works on a real mobile GL driver — if
it does, skinning moves to the GPU and the 0.9 ms becomes free.

## 7. Files changed this phase

```
game/core/levm_skinned.gd          NEW  CPU-skinned LEVM character runtime
game/core/levm.gd                  version 1-2, vertex colours, decode-failure counter
game/core/shot_cam.gd              survey camera, 15-shot plan, door action
game/core/selftest.gd              3 new tests + measured perf block
game/world/warehouse.gd            storage wing, dividers, shadows, yard lighting, kit fixes
game/actions/player.gd             real skeletal character
game/main.gd                       sky value
tools/pipeline/convert_mesh.py     skin export, JPEG→PNG, vertex colours, normalized accessors
tools/pipeline/verify_skin.py      NEW  offline bind-pose and pose-envelope checker
docs/TECHNICAL_COMPATIBILITY.md    §5 resolved, §6 defects, §7 perf
docs/PHASE6_COMPLETION.md          this file
docs/evidence/warehouse_v1/*.jpg   14 screenshots out of the real renderer
game/assets_converted/*.levm       69 static + 5 character files reconverted
```

## 8. Remaining blockers

1. **No device access.** Every compatibility statement here is about the web export template, the
   closest obtainable proxy. It is not an iPhone.
2. **No frame rate.** See §6. Do not read the CPU numbers as rendering performance.
3. **No locomotion blend space.** Walk and run switch clips; they do not cross-fade.
4. **Multi-material kits** (some buildings, vehicles) still exceed 4 materials and need atlasing
   before they go into a scene at scale.
5. **Audio is still unapproved.** Nothing has been listened to; preview CDN unreachable.
