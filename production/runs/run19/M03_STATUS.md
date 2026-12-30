# M03 “A Name in the Wall” — milestone evidence record

**Record date:** 2026-11-27 UTC

**Branch:** `arena/ebb627c6-jumboo`

**Observed HEAD before this milestone:** `ad47b6423fa7486f86ef288c57fbd0b14e3dface`

**Required engines:** Godot 4.7.2; Blender 5.2.5 LTS.

## Gate status

| Gate | Status | Evidence | Limit / unmet criterion |
|---|---|---|---|
| Implementation | IMPLEMENTED | Bespoke M03 scene/controller, authored objective and source-event contracts, service door/stair, cavity evidence, tenant decision, watcher timer/retry and campaign access. | Not a production-accepted mission; no owner review. |
| Automated integration | FUNCTIONALLY VERIFIED (scripted/headless only) | `evidence/m03-integration-godot-4.7.2.txt`: exit 0, `M03 RESULT PASS failures=0`, both `m03_pay_rent` and `m03_take_photo` branches. | Script programmatically positions the player and invokes interactions/controller calls. It is not a real player playthrough or rendered visual acceptance. |
| Campaign transition | FUNCTIONALLY VERIFIED (scripted/headless only) | `evidence/m01-m02-m03-campaign-transition-godot-4.7.2.txt`: M01 continue visibility, M01→M02 campaign carry, M02 continue visibility, M02→M03 unblocked production scene; `CAMPAIGN FLOW RESULT PASS failures=0`. | Test programmatically completes objectives and emits the existing continue flow; no human-driven transition playthrough. M03 has no authored M04 continuation yet. |
| M02 regression | FUNCTIONALLY VERIFIED (scripted/headless only) | `evidence/m02-quiet-regression-godot-4.7.2.txt`: 22 checks, 0 failures. `evidence/m02-public-regression-godot-4.7.2.txt`: 0 failures. | Prior M02 visuals/device gates remain unchanged and unverified here. |
| Blender source/export | IMPLEMENTED; pipeline command exit 0 | Blender 5.2.5 LTS regenerated `game/assets/models/m03_ashfield_tenement.glb` and editable `game/assets/source_blend/m03_ashfield_tenement.blend`; 408 meshes reported. Preview: `evidence/m03_tenement_blender.png`. | Preview is a Blender render of the asset, not game rendering. Generator output includes missing Draco/MeshOptimizer bridge notices. No in-game visual/reachability inspection. |
| Rendered-game visual inspection | UNVERIFIED | None. No X server / `xvfb-run` was available in this environment. | Do not infer visual quality, traversal usability or final occupancy from headless tests or Blender preview. The current tenant still uses a borrowed cast model; it is explicitly not likeness approval. |
| Xogot readiness/test | UNVERIFIED | No installed Xogot test evidence. | Do not claim compatibility or send the owner to a PC workflow. |
| iPhone 16 / iPhone 13 mini | UNVERIFIED | No physical-device run. | No device, touch usability, Metal, performance, memory, thermal or export acceptance. |
| M03 money consequence | BLOCKED / NOT IMPLEMENTED | The rent branch persists `m03_rent_paid`, `m03_cash_transaction="overdue_rent"`, safe-witness and consent facts. Search of the runtime found no wallet/balance/currency subsystem. | The dossier specifies a monetary cost but gives neither an amount nor a starting balance. No amount was invented; no numeric funds deduction is performed. This is an explicit campaign-economy dependency. |

## Authored scope present

- Five ordered beats match the dossier: inspect mark; compare Theo's old messages; enter via service stair; locate cavity; escape via roof before watchers return.
- Coded stub retains Dunne-controlled account initials and the first Blue Ledger reference.
- Registered event/source pairs are validated; a forged source tuple is rejected by the integration harness.
- Retry after watcher failure preserves collected evidence; the test also checks that the branch consequence is saved and survives a campaign-runtime reload.
- Rent branch records the intended safe-witness/consent facts; nonconsensual-photo branch records future tenant distrust. Numeric economy payment remains absent, as called out above.
- M03 is locked until completed M02 campaign state is present. A visible M02 Continue button now enters the real M03 scene; M01 and M02 transitions have a separate scripted integration check.

## Exact commands / outcomes

- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --editor --path game --import` — exit 0.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/m03_name_in_wall_check.gd` — exit 0; both branches and campaign gate checked; `M03 RESULT PASS failures=0`.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/campaign_m01_m02_m03_flow_check.gd` — exit 0; `CAMPAIGN FLOW RESULT PASS failures=0`.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/m02_collection_route_check.gd` — exit 0; `M02 RESULT PASS checks=22 failures=0`.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --script res://tests/m02_public_confrontation_check.gd` — exit 0; `M02PUBLIC RESULT PASS failures=0`.
- `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --quit-after 100 res://scenes/m03_name_in_the_wall.tscn` — exit 0; `M03 READY` and district-collision smoke passed.
- `bash tools/pipeline/blender525.sh --run tools/pipeline/gen_m03_tenement.py -- --out game/assets/models/m03_ashfield_tenement.glb --blend-source game/assets/source_blend/m03_ashfield_tenement.blend --preview production/runs/run19/evidence/m03_tenement_blender.png` — exit 0; Blender 5.2.5 LTS; export result `M03ASSET RESULT PASS`.

Full console output is archived in `evidence/`. No device, Xogot, audio, genuine rendered-game or human usability gate was run. One early, erroneous transition-harness attempt timed out before its cleanup and changed sandbox `user://` test-save data; the subsequent successful run backed up and restored the post-timeout files, so the exact pre-timeout save state cannot be recovered from this session. No save data is tracked in the repository. Implementation/evidence commit `8452471` was created on `arena/ebb627c6-jumboo` and pushed successfully to `origin/arena/ebb627c6-jumboo`.
