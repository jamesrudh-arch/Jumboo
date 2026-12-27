# M01 mobile-layout correction and player-input rerun — 2026-11-27

**Scope:** bounded correction of the observed 390×844 emulated mobile HUD collision, plus a fresh headless production-scene input-path rerun. This is implementation evidence, not overall LEVERAGE acceptance. PR #116 remains draft/open/unmerged.

## Changes

- Reflowed compact HUD cards into a full-width objective card followed by a separate evidence/health row; the desktop layout is restored when the viewport returns to desktop dimensions.
- Hide objective/evidence/health cards while modal dialogue is active, then restore them when dialogue closes.
- Reduced and repositioned the touch stick/buttons to fit compact portrait/landscape viewports; hide those virtual controls during modal dialogue so they cannot cover the choice UI.
- Made the dialogue plate accept a tap to advance ordinary non-choice dialogue, and updated compact hints. Choice options remain explicit buttons.
- Extended the typography integration smoke checks with 390×844 portrait geometry, non-overlap, touch-control bounds, and compact-dialogue visibility assertions.

The archived screenshots from run `51690936136` remain immutable and are not recaptures of this correction. No new production-browser screenshot was made in this pass.

## Fresh verification

| Check | Result | Evidence / limits |
|---|---|---|
| Godot typography/mobile geometry integration | **PASS** — `TYPOGRAPHY INTEGRATION RESULT: failures=0` | `mobile-ui-typography-smoke-round5.txt`; Godot `4.7.2.stable.custom_build`, headless. Checks 812×375 landscape and 390×844 portrait card/control bounds, including tap-to-advance, single-tap coalescing, and protected decision behavior. It does not render pixels or qualify browser/mobile visuals. Round 2 caught a stale touch hint after viewport resize; later rounds fixed and rechecked it. |
| M01 full player-input route | **PASS (engine-dispatched inputs)** — `PLAYERPATH RESULT PASS checks=102 failures=0` | `player_control_path_check-round5.txt`; fresh isolated user-data directory. Exercises objective order, authored route/UI choices, protect and expose branches, objective completion, checkpoint/scene reload and anti-replay assertions. The final flat-entry choice is selected through the dialogue handler by the test; this is not a human/browser playthrough. Both branch runs occur in the same engine process; independent OS-process restart evidence was not produced here. |
| Patch formatting | **PASS** | `git diff --check`. |

## Acceptance boundaries that remain open

- **Production browser gameplay:** UNVERIFIED for this correction. The preserved browser artifact is launch/opening-only and corresponds to source `8ba2ca71bb77cd7c38d389c26f29a4cd3dab747d`, not these current edits. No current-source browser build, real-keyboard browser M01 run, continuous eight-minute gameplay, or timestamped browser transition log was produced.
- **Mobile visual/native:** the headless geometry checks are not visual review. Fresh emulated browser capture and human visual approval remain open; native renderer, Xogot/iOS, iPhone 16/iPhone 13 mini, and physical touch remain separate UNVERIFIED/BLOCKED gates.
- **Audio:** prior archived loopback capture was empty/zero-duration and not human-listened. This work does not determine whether browser audio played, repair an audio path, or qualify audibility.
- **Marcus:** production `game/assets/models/marcus_hero.glb` was not edited. The adjacent shoulder classification/benchmark evidence remains diagnostic: mapped source geometry is continuous and exact coincident split pairs remain coincident, while animated cloth/skin intersection and pinching persist. No causal skinning/topology repair, corrected candidate, Blender/GLB/Godot parity review, or owner approval is claimed.
- **Campaign:** this only exercises M01; it does not substitute for the approved 66-run roadmap, 48 missions, six districts/interludes, four endings, or missing canon reconciliation.

## Raw transcript hashes

- `mobile-ui-typography-smoke-round1.txt` — SHA-256 `a8cf61d0a8f69c6a2bb69138b754942a4ae29a86689e994fc4af7789d366df59`
- `mobile-ui-typography-smoke-round2.txt` — SHA-256 `7914e5300fe21cce1fdeb1eeacfb8efec9dca4709feba89fe82680ad4c5adbf6` (failed hint-after-resize assertion; retained as regression evidence)
- `mobile-ui-typography-smoke-round3.txt` — SHA-256 `6527e10745b4dda079e4c97edfa690d0e1775e67265622a70e2cca2626a854de`
- `mobile-ui-typography-smoke-round4.txt` — SHA-256 `e1fd013192d87b844d8f099007dee7a5e6c5cf7f0c9e4910708bd55f8e174ec5`
- `mobile-ui-typography-smoke-round5.txt` — SHA-256 `a1e42f26a3d6b90ace0e5645e2b47134d6d2ddc4dd00bae37f1e747383f3d1c9` (passes with first-tap guard)
- `player_control_path_check-round5.txt` — SHA-256 `07326a4ceca677e285004a5964d2825eba840e168acb3b17eec058c8fc75c3c3`
