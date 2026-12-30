# Run 18 — M02 “The Collection Route” status

**Branch:** `arena/ebb627c6-jumboo`

**Authority:** controlling production Bible v1.1, with M02 dossier/mission 2 requirements; the P11.2 campaign milestone still covers M02–M16 collectively.

**Overall M02 status:** **PARTIAL — functional gameplay PASS; imported content integration PASS; game-render visual acceptance UNVERIFIED; device/Xogot acceptance UNVERIFIED.**

**Overall P11.2 status:** **FAIL / IN PROGRESS**. This run advances M02 only; it does not complete individually authored M03–M16 or meet the whole milestone.

## Gate results

| Gate | Status | Evidence / limitation |
|---|---|---|
| Mission-specific playable loop (route photo → marked van → sustained tail → two timed stops → ledger choice → mission 2 completion/save) | **PASS** | `evidence/m02-quiet-path.log`: `M02 RESULT PASS checks=22 failures=0`. |
| Alternate public-confrontation branch | **PASS** | `evidence/m02-public-path.log`: `M02PUBLIC RESULT PASS failures=0`; records distinct `public_confrontation` decision and Calloway leverage flag, talks to Hanlon, and completes mission. |
| Scene startup and Ashfield/Godot integration | **PASS** | `evidence/m02-scene-headless-run.log`: Godot 4.7.2 headless scene startup, `M02 READY`, district collision build `DISTCOL RESULT OK`, no script/scene errors. |
| M02 vehicle, market stall, garage asset source/export | **PASS (asset build)** | `evidence/m02-blender-asset-build.log`: Blender 5.2.5 LTS generator reports authored van (18 parts), market and garage meshes, GLB export and editable `.blend` source. Optional Draco/MeshOptimizer libraries are absent; GLB still exported successfully. |
| Godot-imported geometry sanity | **PASS** | Quiet-path check finds the detailed imported route set with at least 20 meshes/surfaces and 10,000 vertices; runtime collision diagnostic reports 41,035 district triangles. This is structural/import evidence, not visual acceptance. |
| Actual M02 in-game visual review / capture | **UNVERIFIED** | The only image here, `evidence/m02_collection_route_blender.png`, is a Blender asset preview, not a Godot gameplay capture. The available Godot binary has only its dummy renderer; `evidence/m02-render-driver-probe.log` records Vulkan rejected as unavailable. No visual-quality PASS is claimed. |
| iPhone 16, iPhone 13 mini, Xogot, touch/device performance | **UNVERIFIED** | No device or Xogot run occurred. |
| Cast visual differentiation / final character art | **UNVERIFIED** | Gameplay uses the existing Marcus hero model as the NPC visual source; this is not evidence of final, individually approved cast appearances. |
| Entire P11.2 (M02–M16 individually authored) | **FAIL / IN PROGRESS** | M03–M16 remain outside this M02 implementation and need their own bespoke authored content, implementation, and evidence. Do not promote P11.2 to PASS. |

## Implementation and verification

M02 now runs as an Ashfield-inherited Godot scene with an individually authored controller. The route photograph starts an actual moving van route. The follow objective measures sustained proximity, two stop interactions are time-windowed and gated, and a cargo-door interaction presents two dialogue choices. The quiet path opens the door and exposes the paper-ledger target; the public path unlocks a Hanlon NPC conversation and sets the Calloway leverage consequence. Both paths can finish mission 2 and save campaign state. Stall, garage, and van collision proxies were added for the authored set pieces.

The test records Calloway's route briefing and persistence, imported geometry dimensions, objective order, stop evidence, branch consequences, mission completion and save creation. It runs the actual loaded scene/controller rather than only asserting source text.

### Commands and results

- `bash tools/pipeline/blender525.sh --run tools/pipeline/gen_m02_collection_route.py -- --out game/assets/models/m02_collection_route.glb --blend-source game/assets/source_blend/m02_collection_route.blend --preview production/runs/run18/evidence/m02_collection_route_blender.png` — **exit 0**, Blender 5.2.5 LTS; source and GLB generated. Nonfatal: optional Draco and MeshOptimizer libraries unavailable.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --editor --path game --import` — **exit 0**, imported M02 GLB and three external base-color textures. Editor-theme `<null>_color` warnings appeared; no import failure.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/m02_collection_route_check.gd` — **exit 0**, **22 checks passed, 0 failed**.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/m02_public_confrontation_check.gd` — **exit 0**, alternate branch **6 checks passed, 0 failed**.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --quit-after 180 res://scenes/m02_collection_route.tscn` — **exit 0**, clean M02/Ashfield setup.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --rendering-driver vulkan --path game --quit-after 60 res://scenes/m02_collection_route.tscn` — renderer probe fails before startup: only dummy renderer is available; retained as the reason visual capture is blocked here.

## M02 files produced/changed in this run

- `game/scenes/m02_collection_route.tscn`
- `game/scripts/m02_collection_route.gd`
- `game/scripts/m02_target.gd`
- `game/tests/m02_collection_route_check.gd`
- `game/tests/m02_public_confrontation_check.gd`
- `game/assets/models/m02_collection_route.glb` and its Godot `.import` settings / imported texture sidecars
- `game/assets/models/ashfield_collection_van_enamel_basecolor.png`
- `game/assets/models/ashfield_market_canvas_basecolor.png`
- `game/assets/models/market_stall_weathered_hardwood_basecolor.png`
- `game/assets/source_blend/m02_collection_route.blend`
- `tools/pipeline/gen_m02_collection_route.py`
- `production/runs/run18/evidence/` (logs and Blender preview listed above)

The shared `production/ASSET_MANIFEST.csv` was not regenerated: its tree-wide generator would also scoop up unrelated, currently unreviewed working-tree assets. This remains a production bookkeeping follow-up; it does not change the M02 runtime test result.

## Commit / push

The reviewed M02 implementation and evidence were committed on the required branch as `d0771dd` (`Implement playable M02 collection route`) and pushed successfully to `origin/arena/ebb627c6-jumboo` (`20dfa64..d0771dd`). Only the listed M02 implementation/evidence files were staged for that commit; unrelated pre-existing work remains untouched. This status report does not claim visual or device acceptance.
