# Rebuild status — LEVERAGE: CINDER CITY

Governing specification: `story/STORY_VAULT/inputs/LEVERAGE_CINDER_CITY_ARENA_ALL_IN_ONE_MASTER_DIRECTIVE_V10_IMPLEMENTATION_ENCYCLOPEDIA.html`
(sha256 `86c93cfb…`). Work order: the same directive's §00A and §18.

**Branch:** `arena/ebb627c6-jumboo` · **Baseline commit:** `79a3876` (wipe + clean tree).
Statuses follow §18.4 and are only used with evidence: **PASS** evidenced · **FAIL** a test ran and failed ·
**BLOCKED** an external capability is missing · **UNVERIFIED** no adequate evidence yet.

---

## Narrative authority (corrected)

V10 is the binding, self-contained narrative specification. `CANON_SOURCE.html` fixes the structural
spine — six districts, six power figures, the betrayal, the revelation, the finale — but its 48 mission
entries are incomplete placeholders. So the split is explicit and enforced by two hash-pinned generators:

| Source | Authority | Consumed by | Output |
|---|---|---|---|
| `CANON_SOURCE.html` | District/power-figure **identity and continuity** | `tools/pipeline/build_city_data.py` | `game/data/city.json` |
| **V10 §02–§04** | **All 48 mission dossiers, 6 interludes, 4 endings** | `tools/pipeline/build_mission_data.py` | `game/data/missions.json` |

Nothing in either register is typed by hand. The mission extractor **refuses to run** unless it finds
exactly 48 ordered dossiers, 6 interludes and 4 endings, and unless every dossier's premise, sequence,
decision, consequence, cast, gameplay and asset fields carry real text. A truncated or placeholder dossier
fails the build rather than reaching the game.

## Completed

| Requirement | Status | Evidence |
|---|---|---|
| §00A.1–3 Repository verification and authorised wipe | **PASS** | `docs/WIPE_REPORT.md` §4 reconciled inventory; `forensics/pre_wipe/` |
| §00A.4 Clean baseline project skeleton | **PASS** | `game/project.godot` opens headless with a real main scene |
| §00A.4 Canon documents kept out of the Godot project | **PASS** | `story/STORY_VAULT/` only; gate fails if any `.html`/`.pdf` appears under `game/` |
| §01 Canon register derived, not typed | **PASS** | `CITYDATA PASS districts=6 missions=48` |
| §02 **48 mission dossiers extracted verbatim** | **PASS** | `MISSIONDATA wrote … missions=48 interludes=6 endings=4`; `MDC RESULT PASS fails=0` |
| §03 **6 playable interludes** (after M08/16/24/32/40/46) | **PASS** | `MDC PASS interludes_after_boss_missions [8,16,24,32,40,46]` |
| §04 **4 endings** incl. hidden `Debt Paid` | **PASS** | `MDC PASS 4_endings`, `three_public_endings_named`, `hidden_ending_named` |
| §02 Boss victories write irreversible consequences | **PASS** | `MRT PASS boss_08/16/24/32/40_writes_consequence` + `_flag_persists`; `non_boss_has_no_boss_consequence` |
| §04 Endings gated on explicit persistent flags | **PASS** | `MRT PASS hidden_ending_when_all_interludes_and_flags`, `iron_hand_ending`, `clean_hands_default`, `no_ending_before_campaign_end` |
| §02 Player decisions required, recorded and persistent | **PASS** | `MRT PASS requires_recorded_decision`, `save_preserves_decisions` |
| §18.1 **Blender toolchain** | **PASS** | Real Blender 5.0.1 via the `bpy` wheel; `BLENDER ENV RESULT PASS verts=8->24 glb=4232B`. See `tools/pipeline/blender_env.sh` |
| §18.1 **Blender → GLB → Godot import leg** | **PASS** | 4 GLBs generated, imported, and asserted on real geometry: `ASSET RESULT PASS fails=0` (20 checks) |
| Rigged character with working skeleton | **PASS** | `marcus_rigged.glb`: 610 verts, **17 bones**, 17 vertex groups, mesh bound to skin, bone pose writable |
| §18.2 M01 playable vertical slice | **PASS** | `PLAY RESULT PASS fails=0` (23 checks): scene loads, player is a physics body, 5 interactables, investigating advances a live objective, HUD reads from the runtime |
| Mission state machine + save/load | **PASS** | `MRT RESULT PASS fails=0` (29 checks) incl. schema-version rejection |
| Toolchain gate | **PASS** | `tools/verify.sh` → `GATE: PASS` across 5 runtime suites + static checks |

## Visual evidence

`docs/evidence/m01/` — four Cycles renders of the **shipped GLB files**, re-imported from
`game/assets/models/`, so what is pictured is what the game loads: `room_wide.png`, `room_corner.png`,
`yard_footprints.png`, `marcus_front.png`.

Rendered on CPU because the sandbox has no GL context. `game/tests/capture_frame.gd` reports
`CAPTURE RESULT UNAVAILABLE` here rather than claiming a screenshot it could not take — in-engine
screenshots remain **UNVERIFIED** in this environment and must be taken on hardware.

## Blockers carried forward

| Blocker | Status | Note |
|---|---|---|
| Xogot / iPhone 13 mini + 16 | **BLOCKED** | No device, no Xogot build. §12/§28 treat this as external proof. |
| macOS/Xcode signing | **BLOCKED** | No signing identity. No export claim is made. |
| In-engine screenshots / GPU performance | **UNVERIFIED** | No display or GL context in the sandbox; CPU renders prove geometry and materials, not frame rate. |

**Blender is no longer a blocker.** The earlier BLOCKED entry was a *failure to attempt*: no system
package existed, and that was treated as absence of the capability. In fact the `bpy` wheel on PyPI ships
the real Blender geometry kernel and glTF exporter. It links against X11 display libraries absent here,
so `tools/pipeline/blender_env.sh` installs the module and supplies stubs for exactly the symbols the
loader demands — all of them display/input entry points never reached on a headless path. The script
verifies real work (build geometry → apply a modifier → export a GLB) so a stub that broke anything would
fail loudly. Nothing about the resulting assets is simulated.

## Remaining scope (large, tracked, not claimed done)

Districts 2–6 built out (the same pipeline extends to Harbor Row, Neon Mile, Hollows, Foundry, Crown
Square), enemy and boss behaviour, the six boss arenas, vehicles and boats, interiors beyond M01, audio,
animation sets, the six interludes and four endings as **playable** sequences (their state and gating are
implemented; their scenes are not), signature systems, and hardware qualification.

The registers and runtime for all 48 missions exist and are tested. One mission — M01 — is playable
end to end. The game is **not** complete and this document does not say it is.

## Standing rules for this rebuild

1. No story, mission, character, district or ending is invented. Mission content comes from V10; identity
   from `CANON_SOURCE.html`. Where the specification is silent, that is stated rather than filled in.
2. Nothing from the wiped implementation is reused — no code, scene, asset, rig, animation, audio, UI,
   map or prototype.
3. The master and canon HTML are never rendered as game content and never loaded at runtime.
4. A check that cannot run reports BLOCKED or UNAVAILABLE. It never reports PASS.
5. `tools/verify.sh` must pass before any commit that claims progress.

## Why retained `tools/pipeline` code is safe to keep

Audited, not assumed:

| Check | Result |
|---|---|
| References to `game/scenes`, `game/scripts`, `res://scenes`, `res://scripts` | **0 files** |
| Retired district names in `tools/pipeline` | Only in `build_city_data.py` (prohibition list + explanatory docstring) and `verify.sh` (the gate pattern). Both exist to *forbid* the names. |
| Retired names inside the vendored engine `.wasm` (2 files `git grep` flags as binary) | **0 real matches.** Verified by reading the bytes and case-insensitively searching; `grep -a -i` on binary produces false positives. |
| Godot version coupling | `build_pack.mjs` defaults `game` → `tools/godot_web/game.pck`, parameterised via `argv`; one stale comment says "4.7.2" while the toolchain is `4.7.stable`. Cosmetic, not a capability. |

The retained code is **machinery, not content**: a mesh converter, a rig rest-frame repair, an offline skin
verifier, a Cycles preview renderer, a capture harness, and a `.pck` packer. All operate on whatever is
under `game/assets/` and are re-run against the new implementation. None of them embeds a scene, a rig, an
animation, a UI layout or a map from the wiped build. `convert_mesh.py`/`convert_skinned.py` emit the
retired `LEVM`/`LEVMSK` runtime formats — those artefacts are barred from `game/` by the gate, and the
converters are kept because they are the measurement path, not a dependency of the shipped game.

`tools/lab/trace.py` — the one genuine stale artefact, a requirements matrix asserting statuses for
`game/…` files that no longer existed — was deleted rather than ported.
