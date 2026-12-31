# LEVERAGE: CINDER CITY — implementation recovery register

**Prepared:** 2026-11-27 (UTC)
**Authority:** `production/governance/README.md` identifies V1.1 as controlling; the R1.6 directive carries the 66-run control and seven-run district structure. Canon/story is not rewritten here.
**Scope:** operational register for recovery, not a replacement roadmap, canon, acceptance, or asset-approval record.

## Evidence and snapshot hygiene

- Verified working branch: `arena/ebb627c6-jumboo`; baseline HEAD at start of this pass `7386957272c4d2aa91c46560fd380373d4a33390`; PR #116 remains open. Existing tracked edits and unrelated untracked diagnostics/assets were present; preserve them and stage only explicitly reviewed in-scope files.
- `production/roadmap/MASTER_ROADMAP_STATUS.json` is a 41-row input inventory, but is **not a current status authority**: it says `generated_at` `2026-12-10T03:45:55Z`, later than this session date (2026-11-27), and its recorded HEAD is `6c398c3468c848bb55ec399919aaed27ffdaf4d4`, not a verified current HEAD. Treat every imported status/evidence/commit as stale and re-verify before acting on it. The table preserves IDs and wording as leads, not accepted claims.
- No earlier gate is retroactively promoted by the direct engine run. Toolchain bootstrap remains **FAIL** (Blender follow-up probe and four Godot preflight checks); headless gameplay execution is a separate verified capability. The first M01 checkpoint run timed out; a later clean rerun reached all assertions and exited 0. The cause of the earlier timeout is undetermined.

## Current evidence-backed gate results

| Gate | Status | Reproducible result | Boundary |
|---|---|---|---|
| Godot binary invocation | PASS (headless only) | Godot `4.7.2.stable.custom_build`; `Godot --headless --path game --script res://tests/...` | Not editor, GPU/Vulkan, Mobile render output, export, or iOS proof. |
| Main project scene smoke | PASS (headless, no audio playback) | Godot `4.7.2.stable.custom_build` `--verbose --headless --path game --quit-after 120`, exit 0; final scan had no ObjectDB/leak/error/warning lines | The dummy headless backend has no audio output. Starting its `AudioStreamGeneratorPlayback` reproduces a real ObjectDB leak at exit; the headless-only audio guard avoids creating that unused stream. This does not qualify desktop/browser audio or prove the underlying backend teardown issue is fixed. |
| `city_data_check.gd` | PASS | `CITYDATA RESULT PASS fails=0` | Data test only. |
| `mission_data_check.gd` | PASS | `MDC RESULT PASS fails=0` | Data/canon checks only; not 48 playable missions. |
| `mission_runtime_check.gd` | PASS | `MRT RESULT PASS fails=0`; save/load checks pass | Runtime unit tests, not campaign acceptance. |
| `m01_playthrough_check.gd` | PASS | `M01 RESULT PASS checks=19 failures=0`; mission completion/token and checkpoint resume | Script drives interactables and mission/controller APIs; not a recorded human playthrough or physical-device test. |
| `player_control_path_check.gd` | PASS | `PLAYERPATH RESULT PASS checks=33 failures=0`; engine-dispatched key input drives movement/interact, focus/range, NPC event routing, HUD prompt and modal suppression assertions | Headless integration test, not rendered-device acceptance. Browser captures now show real Mags choice UI and each authored consequence, but required prior objectives and a branch-specific consequence reload check remain incomplete. |
| `district_check.gd` | PASS | `DIST RESULT PASS fails=0 checks=59` | Automated scene/system checks; not visual-owner signoff or full M01 playable acceptance. |
| Earlier bootstrap / rendering preflight | FAIL | Blender follow-up `bpy` probe failed; Godot execution/import/runtime/render checks failed | Preserve this negative result; do not infer renderer readiness. |
| iPhone 16 / iPhone 13 mini, Xogot, signed iOS | UNVERIFIED / BLOCKED | No physical device/Xogot/Xcode acceptance evidence in this environment | Automated tests cannot be represented as device validation. |

Fresh targeted test/smoke rerun: `docs/evidence/project-recovery-2026-11-27/m01-vertical-slice-rerun-2026-11-27.txt`. Browser output from the exported game is captured under `rendered/current-production-v3/` (protect) and `rendered/current-production-v4/` (expose): real keyboard movement, Mags prompt/choice UI, each narrative consequence, and reload restoring the Mags objective check. This remains PARTIAL: the browser route did not complete the preceding investigation objectives, and the branch-specific saved decision/non-replay consequence was not verified after reload. WebGL/SwiftShader is not native renderer/device acceptance; export logs still include invalid-UID fallback and unsampleable ambience warnings. No production asset was replaced and no Marcus candidate was accepted.

## Workstreams and dependency order

| Stream | Can proceed independently? | Immediate bounded work | Dependencies / acceptance boundary |
|---|---|---|---|
| Gameplay foundation / M01 slice | Yes | Add player-input/world-distance playability acceptance; preserve opening; verify movement, NPCs, focus/interact, decision/consequence, UI/audio, save/reload and failure/retry in the real project. | Existing M01 automated acceptance PASS is a baseline, not the vertical-slice exit. Must prove through the running game path; label headless simulation honestly. |
| World / districts | Yes | Map scene/asset coverage to six canonical districts; inventory placeholders, collision, entrances, navigation, population/traffic and performance. Advance one bounded run at a time. | Asset/provenance register first; district identity and traversal need runtime evidence. |
| Mission / narrative | Yes | Reconcile mission/run identifiers only against controlling canon; audit all 48 dossiers ↔ scenes ↔ runtime ↔ playthrough states; begin next authored mission after M01. | Preserve anchors, consequences, four endings and exact numbering. M01 test does not qualify M02–M48. |
| UI / phone / audio | Yes | Test actual interaction routing and mobile touch controls; inventory phone/Ledger/Exposure/Heat/Open Line; distinguish generated audio from authored/approved audio. | Runtime behavior and user review required; node presence alone is not acceptance. |
| Production / verification | Yes | Maintain register, source/license/provenance, reproducible logs and explicit gates; rerun failed/incomplete checks after relevant changes. | Follow 66-run estimate and seven-run district structure; add runs as needed, max ten assets or one system or one mission per loop. |
| Marcus repair / replacement | Independent; must not block other streams | Follow dedicated shoulder directive: verify source garment, select a genuinely distinct repair strategy, export and inspect in Godot; change strategy if it fails. | Candidate only until provenance/license/compatibility/identity and review gates pass. Never overwrite accepted model prematurely. |

**Dependency spine:** repository/canon and asset/provenance inventory → toolchain + reproducible scene/runtime checks → input/camera/movement + interaction/save/UI → M01/M02 playable slice → connected world/navigation and authored missions → six districts (seven-run structure per district) → all 48 missions + six interludes + four endings → campaign integration → device/release qualification. Marcus is a parallel track, not a gameplay prerequisite.

## Repository roadmap rows (snapshot-only leads; IDs preserved)

Imported from `MASTER_ROADMAP_STATUS.json`. `Snapshot status` is not independently re-verified. Dependencies are preserved for traceability.

| ID | Phase | Work item | Snapshot status | Depends on | Snapshot next action / evidence lead |
|---|---:|---|---|---|---|
| P00.1 | 0 | Repository baseline recorded | PASS (snapshot) | — | Checkpoint committed as the first action after interruption. |
| P00.2 | 0 | Canon traceability baseline | PASS (snapshot) | P00.1 | 37 requirements, 27 evidenced, 0 problems at last gate. |
| P00.3 | 0 | Environment capability report | PASS (snapshot) | P00.1 | Blender 5.2.5 engine PASS; no X server; no audio device; no GPU. |
| P00.4 | 0 | Blender 5.2.5 LTS operational | PASS (snapshot) | P00.1 | BLENDER525 RESULT PASS: version=5.2.5 LTS, addons=8, verts 8->56, GLB exported. |
| P00.5 | 0 | Blender graphical editor window | BLOCKED_EXTERNAL (snapshot) | P00.4 | Re-test if a display server or the official tarball becomes reachable. |
| P00.6 | 0 | Godot 4.7 graphical editor window | BLOCKED_EXTERNAL (snapshot) | P00.1 | Re-test if a display server becomes available. |
| P01.1 | 1 | External resource research | IN_PROGRESS (snapshot) | P00.1 | Continue category-by-category; mark unreachable libraries explicitly. |
| P01.2 | 1 | iOS deployment route established early | BLOCKED_EXTERNAL (snapshot) | P00.1 | Document every step that IS testable here (template presence, export config). |
| P02.1 | 2 | Asset provenance register | PASS (snapshot) | P00.2 | Every shipped GLB is generated in-repo by a versioned Blender generator; no third-party asset is redistributed. |
| P03.1 | 3 | Reproducible build + gate | PASS (snapshot) | P00.2 | GATE: PASS across 9 suites at checkpoint. |
| P03.2 | 3 | Save architecture with migration | PASS (snapshot) | P03.1 | SAVE_VERSION guard + _int_keys() coercion; round-trip asserted by CAMPAIGN. |
| P04.1 | 4 | District visual identity (art direction) | IN_PROGRESS (snapshot) | P00.4 | Furnish interiors; add rooftop traversal. |
| P04.1b | 4 | Surfaces survive export (baked, not just authored) | PASS (snapshot) | P04.1 | Device performance measurement on real hardware remains UNVERIFIED (SwiftShader only). |
| P04.2 | 4 | In-engine visual benchmark | IN_PROGRESS (snapshot) | P04.1, P00.6 | Neon needs a bloom/glow halo to read as neon rather than merely 'lit bars'; street-level density (cast silhouettes, traffic, pedestrians) is still absent and belongs to P05… |
| P05.1 | 5 | Marcus rig + animation set | PARTIAL (snapshot) | P00.4 | Give the garment LEVERAGE/D'YOUNGS identity by retexturing the real .mhclo geometry (never a material region); reduce the hair card shell count (341 cards) or author a shel… |
| P05.2 | 5 | Named cast + civilian/enemy NPC foundations | IN_PROGRESS (snapshot) | P05.1 | Generate distinct character meshes per cast role. |
| P06.1 | 6 | Connected city / navigation | IN_PROGRESS (snapshot) | P04.1 | Connect districts with a traversable route; replace runtime-derived collision with authored low-poly proxy GLBs exported from Blender (V10 14.5); add NavMesh, traffic and p… |
| P07.1 | 7 | Six districts produced (geometry + identity) | IN_PROGRESS (snapshot) | P04.1 | Replace synthetic surfaces with researched CC0 PBR sources; rebuild district architecture under the R1.6 R24/R25 asset-first pilots. |
| P07.2 | 7 | Enterable furnished interiors | IN_PROGRESS (snapshot) | P07.1 | Furnish interiors per district. |
| P07.3 | 7 | Rooftops, NPC population, traffic, vehicles | NOT_STARTED (snapshot) | P07.1 | Scheduled after Phase 06 navigation. |
| P08.1 | 8 | Mission runtime and campaign | PASS (snapshot) | P03.2 | CAMPAIGN PASS: 687 checks, 231 authored objectives, 48/48 close. |
| P08.2 | 8 | Five combat disciplines | NOT_STARTED (snapshot) | P05.1 | Implement the five disciplines as distinct move sets with timing windows. |
| P08.3 | 8 | Persistent systems: Ledger, Exposure, Heat, Open Line | IN_PROGRESS (snapshot) | P08.1 | Implement as first-class systems with UI. |
| P08.4 | 8 | Vehicles, inventory, armory, settings | NOT_STARTED (snapshot) | P08.1 | Scheduled after Phase 06. |
| P09.1 | 9 | Warehouse safehouse | NOT_STARTED (snapshot) | P07.2 | Build after interior production. |
| P10.1 | 10 | Opening: logo, title, cinematic, transition | IN_PROGRESS (snapshot) | P08.1 | Cast reveal performance/likeness for Theo and Nina (face targets + face gate per character); city establishing shots; captions export. Audio remains BLOCKED (no synthesis). |
| P11.1 | 11 | M01 individually authored | PASS (snapshot) | P08.1 | DIST PASS 59 checks. |
| P11.2 | 11 | M02-M16 individually authored | FAIL (snapshot) | P08.1 | Author per-mission content (cast, dialogue, encounter layout, cinematics) on top of the runtime, starting with M02. |
| P12.1 | 12 | M17-M32 individually authored | NOT_STARTED (snapshot) | P11.2 | After P11.2. |
| P13.1 | 13 | M33-M48 individually authored | NOT_STARTED (snapshot) | P12.1 | After P12.1. |
| P13.2 | 13 | M38 betrayal + unreliable HUD | NOT_STARTED (snapshot) | P13.1 | After M38 authored. |
| P13.3 | 13 | M46 Theo revelation | NOT_STARTED (snapshot) | P13.1 | After M46 authored. |
| P13.4 | 13 | M48 Vane finale + Theo choice | NOT_STARTED (snapshot) | P13.1 | After M48 authored. |
| P14.1 | 14 | Six playable interludes | NOT_STARTED (snapshot) | P08.1 | Author interlude 1 as a playable scene. |
| P15.1 | 15 | Four reachable endings | IN_PROGRESS (snapshot) | P08.1 | Author ending presentation; blocked on M48 authored (P13.4). |
| P16.1 | 16 | Audio production | BLOCKED_EXTERNAL (snapshot) | P07.1 | No audio device exists (/dev/snd absent, no ALSA/Pulse). Sound cannot be listened to here. |
| P17.1 | 17 | UI, input and mobile experience | IN_PROGRESS (snapshot) | P08.1 | Build main menu and pause based on the verified in-engine capture path. |
| P17.2 | 17 | iPhone 16 + iPhone 13 mini qualification | BLOCKED_EXTERNAL (snapshot) | P17.1, P01.2 | No iOS device, no Xcode, no macOS. |
| P18.1 | 18 | Full campaign regression | NOT_STARTED (snapshot) | P11.2, P14.1, P15.1 | After campaign phases. |
| P19.1 | 19 | Performance + device qualification | BLOCKED_EXTERNAL (snapshot) | P18.1 | No GPU (/dev/dri absent) and no rendering surface: frame time cannot be measured on target. |
| P20.1 | 20 | Release candidate verification | NOT_STARTED (snapshot) | P18.1, P19.1 | Last. |

## Next execution sequence

1. Keep the five fresh passing logs; M01 checkpoint/reload is 19/19. The prior timeout is superseded by a later clean exit, but the earlier bootstrap failure is not.
2. Reconcile the roadmap snapshot against current branch files and controlling canon; set status only from fresh acceptance evidence. Do not import its future timestamp or claimed commit as current facts.
3. Extend the passing player-path check from one investigation to an end-to-end player-input flow through all authored M01 objectives, the actual dialogue choice control, persistent consequences and a reload. Capture a visible runtime run; if rendering/display blocks it, mark those gates PARTIAL/BLOCKED, not PASS.
4. Independently inventory districts, mission dossiers/scenes/runtime/playthroughs, UI systems, source assets and licenses. Map evidence per implementation item; data-only tests do not count as playable mission coverage.
5. Continue Marcus as a technically distinct candidate-only repair; no production overwrite until exported Godot inspection and acceptance.
6. Commit only coherent, tested, in-scope stages. Do not stage unrelated untracked diagnostics/assets or claim vertical-slice/device gates without actual acceptance tests.

## Next bounded pass

**One system:** implement and run a player-driven M01 verification using the game input and world interaction range rather than directly calling mission objective helpers. Keep Marcus visuals explicitly replaceable if they block systems. Establish what the existing opening/input routing do; avoid story edits. Record PASS/FAIL/PARTIAL and reproduce the command.

## 2026-11-27 continuation overlay — M03 and campaign access

This dated overlay supersedes neither the historical snapshot table above nor any governing canon. Current branch is `arena/ebb627c6-jumboo`, observed HEAD before this increment `ad47b6423fa7486f86ef288c57fbd0b14e3dface`.

| Gate | Status | Fresh evidence | Boundary |
|---|---|---|---|
| M03 implementation | IMPLEMENTED | `production/runs/run19/M03_STATUS.md`; scene/controller and Blender-source model in repository | Not a production-accepted mission. |
| M03 scripted campaign integration | FUNCTIONALLY VERIFIED (headless harness) | Godot 4.7.2 `m03_name_in_wall_check.gd`; both rent/photo branches, campaign lock, evidence, source-contract forgery rejection, dialogue, retry, roof exit, save/reload; `M03 RESULT PASS failures=0`. | Programmatic test fixture, not manual play or full player route. |
| M01→M02→M03 continuation | FUNCTIONALLY VERIFIED (scripted harness) | `campaign_m01_m02_m03_flow_check.gd`; all four transition assertions pass. | No human input playthrough; M03→M04 remains unbuilt. |
| M02 regression | FUNCTIONALLY VERIFIED (headless harness) | 22 quiet-path checks and separate public-path result pass; logs under `production/runs/run19/evidence/`. | Prior visual/device acceptance is not implied. |
| Rendered gameplay / tenement quality | UNVERIFIED | Blender 5.2.5 asset render exists only. No X server or `xvfb-run` was available. | Do not promote to VISUALLY VERIFIED; resident routines, play-space reachability and doors need genuine rendered/manual inspection. |
| Xogot / iPhone | UNVERIFIED | No actual Xogot, iPhone 16 or iPhone 13 mini run. | No device or compatibility claim. |
| Rent economy cost | BLOCKED / NOT IMPLEMENTED | Repository search found no wallet/balance/currency subsystem; M03 persists semantic transaction and witness flags only. | Numeric amount/start balance unspecified; do not invent a deduction. |
| Campaign scope | IN PRODUCTION | `production/roadmap/TRACEABILITY_66_RUNS_TO_48_MISSIONS.md` maps baseline runs to the six eight-mission district ranges, six interludes, and campaign/device gates. | 66-run baseline and 48 mission scope remain open; M03 evidence does not promote P11.2 or any broad campaign phase. |

Fresh logs: `production/runs/run19/evidence/m03-import-godot-4.7.2.txt`, `m03-integration-godot-4.7.2.txt`, `m03-scene-smoke-godot-4.7.2.txt`, `m01-m02-m03-campaign-transition-godot-4.7.2.txt`, `m02-quiet-regression-godot-4.7.2.txt`, and `m02-public-regression-godot-4.7.2.txt`. The asset generator reran with Blender 5.2.5 LTS (exit 0, 408 meshes); preview is supporting Blender evidence only. Commit `8452471` was pushed to `origin/arena/ebb627c6-jumboo`. One failed transition-harness attempt timed out before cleanup after removing its sandbox `user://` seed files. The later successful run preserved and restored the then-current files, but cannot reconstruct their exact pre-timeout contents; no user-save files are tracked in the repository. The remainder of the worktree is still dirty with unrelated existing M01 furnishing, district, typography, and Marcus diagnostic changes; those were deliberately not staged.
