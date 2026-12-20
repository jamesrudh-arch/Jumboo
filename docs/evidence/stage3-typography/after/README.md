# Stage 3 responsive typography — after evidence

## Capture set

These are fresh screenshots from the actual M01 Ashfield scene, re-exported with the working typography code and captured in Chromium. The `before/` folder one level up holds the baseline captures. Opening-dialogue frames use the same initial Marcus line as the baseline pair; Mags-decision frames show the authored two-choice conversation after all four evidence items have been collected.

| Screenshot | Viewport | Content |
|---|---:|---|
| `m01-opening-dialogue-1280x720.png` | 1280×720 | Opening dialogue and M01 HUD |
| `m01-opening-dialogue-812x375.png` | 812×375 | Same opening dialogue at compact landscape size |
| `m01-mags-decision-1280x720.png` | 1280×720 | Mags dialogue, both authored choices, evidence 4/4 |
| `m01-mags-decision-812x375.png` | 812×375 | Same decision at compact landscape size |

The PNG IHDR dimensions were checked after capture; all four match their named dimensions. Chromium logs are retained as `chromium-opening-capture.log` and `chromium-mags-capture.log`.

## Capture procedure

1. Used the checked-in Godot 4.7.2 project and exported the actual `res://scenes/ashfield.tscn` to Web with the Compatibility renderer. The temporary export preset and main-scene override were restored after each export; the temporary decision-screen fixture was removed.
2. For the opening pair, let the actual scene run through its opening Marcus dialogue. For the Mags pair, a temporary capture-only autoload called the actual M01 `Interactable.interact()` methods for the four evidence IDs, called the HUD update route, interacted with the real Mags NPC, and advanced the real Dialogue UI until its two choices appeared. The fixture did not draw or replace UI.
3. Loaded each exported Web build in headless Chromium via Playwright at device scale factor 1. Captured once at 1280×720 and again at 812×375; the capture log records the HTML canvas CSS rectangle at both sizes.

This browser pass addressed the sizing discrepancy observed in headless Godot: a Web CSS resize can leave Godot's logical window at 1280×720, so its window size alone does not trigger responsive minimum font sizes. The HUDs now query the browser viewport in Web exports. M01's evidence counter now counts used interactables only when they have an evidence ID; repeatable footprints no longer make it display an impossible 7/4.

## Fresh test results

Ran after the final responsive-font and evidence-counter changes:

- `python3 tools/test_typography_stage.py` — **PASS, failures=0**; output retained in `typography-resource-tests.log`. This checks font hashes/licenses, theme integration, display/read sizes, and responsive choice sizing.
- Godot 4.7.2 headless editor import — **no script parse errors**.
- `Godot --headless --path game --script res://tests/typography_integration_smoke.gd` — **PASS, failures=0**; output retained in `typography-integration-smoke.log`. This covers Yoruba glyphs, M01 HUD/dialogue, choice targets, 4/4 evidence count, subtitle contrast and viewport checks, mobile typography sizing, and M02 shared UI.
- Chromium exports — scene rendered at both exact viewports and the Mags choice fixture reached `STAGE3 CAPTURE READY`. There were no page errors or failed HTTP requests. The existing ambience stream produced a Godot warning because that stream cannot be sampled; it did not prevent scene rendering or capture.

## Limitations and acceptance

The headless Godot smoke harness still reports a mismatch between requested window size `(812, 375)` and its visible rect `(1559, 720)`, plus an ObjectDB leak warning on exit. Those headless bounds are therefore not treated as proof of small-screen composition; the exact-size Chromium captures provide that visual evidence. Chromium also reports the known unsampleable ambience-stream warning. The captures/tests qualify implementation behavior only: they are **not owner/art-direction approval**. Stage 3 remains pending explicit owner acceptance.
