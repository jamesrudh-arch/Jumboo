# Rebuild status — LEVERAGE: CINDER CITY

Governing specification: `story/STORY_VAULT/inputs/LEVERAGE_CINDER_CITY_ARENA_ALL_IN_ONE_MASTER_DIRECTIVE_V10_IMPLEMENTATION_ENCYCLOPEDIA.html`
(sha256 `86c93cfb…`). Work order: the same directive's §00A and §18.

Statuses follow the directive's §18.4 vocabulary and are only used with evidence:
**PASS** evidenced · **FAIL** a test ran and failed · **BLOCKED** an external capability is missing ·
**UNVERIFIED** no adequate evidence yet.

---

## Completed

| Requirement | Status | Evidence |
|---|---|---|
| §00A.1–3 Repository verification and authorised wipe | **PASS** | `docs/WIPE_REPORT.md`; `forensics/pre_wipe/` (before/after inventories, deletion manifest, boundary, class split) |
| §00A.4 Clean baseline project skeleton | **PASS** | `game/project.godot` opens headless; layout `scenes/ scripts/ data/ assets/ audio/ tests/ evidence/ blender/` |
| §00A.4 Canon documents kept out of the Godot project | **PASS** | V10 and all canon live in `story/STORY_VAULT/`; `game/` contains no canon source |
| §01 Canon register derived, not typed | **PASS** | `tools/pipeline/build_city_data.py` generates `game/data/city.json` from `CANON_SOURCE.html` (hash-pinned). `CITYDATA PASS districts=6 missions=48` |
| §00A.4 Retired proposal names barred from build inputs | **PASS** | Generator refuses proposal names; `game/tests/city_data_check.gd` `CITYDATA RESULT PASS`; `tools/verify.sh` gate |
| §18.1 Toolchain probe | **PASS (partial)** | Godot `4.7.stable.custom_build.5b4e0cb0f` present and runs headless; Node 22.22.3; Python 3.11.2. **Blender NOT PRESENT — §18.1's Blender→GLB leg is BLOCKED.** |

## Not started

Everything from §18.2 onward: Blender pipeline samples, character rig/animation production, building and
interior, street block with collision and navigation, vehicle, boat, audio, mission registry and objective
graph validator, the six district build-outs, the 48 mission dossiers, the six interludes, the four
endings, the signature systems, and the iPhone/Xogot qualification.

This is a large production programme. It is being built in the directive's gate order (§18.3, Gates
0–12), not in one pass.

## Blockers carried forward

| Blocker | Status | Note |
|---|---|---|
| Blender absent | **BLOCKED** | §18.1 requires a real `.blend` → render → GLB → Godot import. No Blender binary in this environment. Name the exact capability and leave the leg untested rather than simulating it. |
| Xogot / iPhone 13 mini + 16 | **BLOCKED** | No device, no Xogot build. §12 and §28 both list this as external proof. |
| macOS/Xcode signing | **BLOCKED** | No signing identity. No export claim is made. |

## Standing rules for this rebuild

1. No story, mission, character, district or ending is invented. Narrative comes from
   `CANON_SOURCE.html`; technical scope from V10. Where a detail is absent, the work is BLOCKED, not
   filled in.
2. Nothing from the wiped implementation is reused — no code, scene, asset, rig, animation, audio, UI,
   map or prototype.
3. The master and canon HTML are never rendered as game content and never loaded at runtime.
4. A check that cannot run reports BLOCKED. It never reports PASS.
5. `tools/verify.sh` must pass before any commit that claims progress.
