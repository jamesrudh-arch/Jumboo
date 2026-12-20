# Stage 3 responsive typography — final evidence

## Capture set

These four PNGs are fresh captures of the real `res://scenes/ashfield.tscn` game running in Chromium. The opening pair shows Marcus's first dialogue. The Mags pair shows the authored two-choice decision after collecting the four M01 evidence items. Screenshots are saved at device scale factor 1; PNG dimensions were read from each file's IHDR and verified against the requested viewport.

| Screenshot | Verified dimensions | State |
|---|---:|---|
| `m01-opening-dialogue-1280x720.png` | 1280×720 | Opening Marcus dialogue and HUD |
| `m01-opening-dialogue-812x375.png` | 812×375 | Same opening dialogue in compact landscape |
| `m01-mags-decision-1280x720.png` | 1280×720 | Mags dialogue, both choices, evidence 4/4 |
| `m01-mags-decision-812x375.png` | 812×375 | Same decision in compact landscape |

The capture transcripts are retained as `chromium-opening-capture.log` and `chromium-mags-capture.log`. They include the Chromium canvas CSS bounds at both viewports and the actual Mags/evidence interaction transcript.

## Reproduction notes

The Web export used Godot 4.7.2 and its Compatibility renderer, then ran in headless Chromium through the repository's Playwright capture runner at device scale factor 1. The opening export displayed the authored scene dialogue without a fixture. For the Mags export, a temporary capture-only autoload invoked the actual M01 evidence interactables, HUD interaction route, Mags NPC, and Dialogue UI until its two authored choices were visible. It did not draw or substitute UI. The temporary driver, autoload, and export preset were removed/restored after exporting; they are not part of the deliverable.

At 812×375 the M01 objective panel is constrained to the upper-left HUD region, health is relocated to the upper-right, and the compact dialogue panel grows for choices. The objective and health rectangles are checked against the dialogue bounds by the integration test at both target viewports. Chromium captures confirm the real browser layout, rather than relying on the headless window dimensions.

## Verification

Logs in this folder are the outputs from the final source state:

- `typography-resource-tests.log` — `python3 tools/test_typography_stage.py`: **PASS, failures=0**.
- `godot-import.log` — Godot 4.7.2 headless editor import: **exit 0**, no script parse/load errors.
- `typography-integration-smoke.log` — Godot headless integration smoke: **PASS, failures=0**. Includes M01 font/theme/glyph/evidence/UI checks, subtitle contrast and responsive bounds, and explicit no-overlap assertions for objective/dialogue and health/dialogue at 1280×720 and 812×375.
- Chromium capture logs — both Web exports render at the exact requested canvas CSS bounds; the decision export reports `STAGE3 CAPTURE READY` after showing two choices and evidence 4/4.
- PNG verification — all four files' encoded dimensions match the table above.

Known non-blocking runtime warnings: the Web export falls back from three invalid external script UIDs to their valid resource paths, and the existing ambience stream cannot be sampled. Neither stopped scene rendering or capture. The headless integration harness reports an ObjectDB leak at exit; its assertions pass. The optional M02 scene is absent in this project branch and is explicitly skipped, so M02 remains unverified.

## Acceptance boundary

These artifacts demonstrate implementation and test results; they are **not owner or art-direction acceptance**. Stage 3 remains pending explicit owner approval.
