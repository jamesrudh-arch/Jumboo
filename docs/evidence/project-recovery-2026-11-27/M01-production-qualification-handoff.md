# M01 production qualification handoff

**Disposition: OPEN / NOT ACCEPTED.** This is a reproducible operator handoff, not a test pass. The production browser build, uninterrupted eight-minute recording, real-output audio evidence, desktop/mobile launch screenshots, and non-browser platform gates still require an operator with the target environments.

## 1. Exact build identity

Fill these fields from the final source commit and export manifest before distributing the build. Never substitute the branch name or a headless test result for the artifact identity.

- Source branch: `arena/ebb627c6-jumboo`
- Source commit: `8ba2ca71bb77cd7c38d389c26f29a4cd3dab747d` (`Expand M01 investigation and qualification handoff`).
- Godot export engine: `Godot 4.7.2.stable.custom_build` (full version recorded by the evidence bundle's editor log)
- Export preset: `Web Recovery`
- Intended export HTML: `.tools/visual-qualification/public/M01-production-qualification-v2.html`
- Export file SHA-256 manifest: **NONE — export failed before completion; no current-build hashes exist.**
- Repository tree state: source implementation is commit `8ba2ca7`; regenerate the export from exactly that commit in a workspace with adequate free space. Do not use `M01-production-qualification-v1` (prior-source build) or the truncated v2 PCK.

The first current-source export attempt on 2026-11-27 **failed**: the sandbox filesystem reached 100% (20 KB available) while writing the approximately 220 MB partial PCK; Godot reported `ERR_FILE_CANT_WRITE`. No current HTML/JS/WASM/PCK set or hash manifest is accepted. The partial `.tools/visual-qualification/public/M01-production-qualification-v2.pck` was truncated and not usable; only that current-turn failed export artifact was removed after recording its failure, to reclaim space. No pre-existing or user workspace files were removed. The previous v1 output belongs to a different source revision and is not a substitute.

In an adequately provisioned workspace with at least 1 GB free, verify `git rev-parse HEAD` is the source commit above and rebuild from repository root:

```sh
df -h .
git rev-parse HEAD
.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game --export-release "Web Recovery" ../.tools/visual-qualification/public/M01-production-qualification-v2.html
sha256sum .tools/visual-qualification/public/M01-production-qualification-v2.html \
  .tools/visual-qualification/public/M01-production-qualification-v2.*
```

Require exit code 0 and all expected HTML/JS/WASM/PCK/worklet outputs before use. Keep those files together; do not commit the large PCK or other build products. Serve the complete export over HTTP(S), not `file://`. Preserve the exact export directory and checksum manifest with submitted evidence.

## 2. Clean-save setup

1. Use a fresh temporary browser profile (or a new private session with a clean site store) for each independent run. Do not clear or overwrite an operator's normal browser profile or existing save.
2. Open the exact exported HTML from section 1. Record browser name/version, OS, viewport, device scale, GPU/WebGL information, and whether the run is desktop or mobile browser.
3. Before starting, record that this temporary profile has no prior M01 save. If the browser exposes IndexedDB/local storage, capture the database/store inventory. Do not delete data outside this temporary profile.
4. Start the game and leave the capture running continuously through the ending. Do not use a partial checkpoint, debug reset, paused/waiting interval, repeated movement, or test automation to create duration.

## 3. Objective order and expected interactions

Keep the on-screen objective list visible. Complete these authored objectives in order; interaction order among room clues is flexible, but do not skip required deduction/dialogue gates.

1. **Search the warehouse and yard.** Inspect the forced latch, open drawers, Theo's still-charging phone, the delivery receipt, the clothes left behind, and the chained yard gate. The phone presents one caller follow-up choice; select one and let the caller response finish. The search should not complete until all six findings, including the phone follow-up and yard gate, are resolved.
2. **Reconstruct the forced-entry route.** Inspect all three distinct footprint marks, then the route board. Correctly identify the window as the route origin and the yard gate as the exit. A wrong answer should leave the deduction unresolved and allow another attempt.
3. **Question Mags and Calloway.** Speak to Mags and record exactly one branch:
   - `protect_mags`: preserves her identity/trust; Calloway still supplies the route/address/ledger facts.
   - `expose_mags`: exposes her name and adds one local-heat increment; Calloway's answer acknowledges the increased heat.

   Ask Calloway all three topics (van route, delivery address, and what was left behind). The objective must not complete after Mags alone or after only one Calloway question.
4. **Follow the delivery receipt to the flat.** Reach the Kesler Row address. Inspect the building notice, unit 3B letterbox, and service-side marks; use those clues to deduce the service stair; then recover the carbon slip. The carbon slip should reveal Theo's account is still open and complete M01 / award the first debt token.

For branch coverage, run two separate fresh-save sessions. The second run must use the other Mags choice. Preserve both recordings and both final save/decision records.

## 4. Eight-minute continuous gameplay recording

Acceptance requires an uninterrupted capture of **at least 8:00 of genuine gameplay from fresh save to completion**, not a test harness or time spent idle. Let the player read the dialogue, search the physical clues, traverse the authored route, perform the route deductions, question both witnesses, and investigate the flat naturally. Never stretch time with standing still, artificial waits, redundant loops, or repeated interactions.

Capture the whole desktop/browser window at a readable resolution with a visible UTC clock or a continuous recording timestamp. Preserve the unedited original video and a timing index with at least:

- `00:00` clean start / initial objective list
- every objective transition, in order
- phone follow-up and the chosen response
- three footprint inspections and both route-deduction answers
- Mags branch and all three Calloway topics
- arrival at Kesler Row, each flat clue, service-stair deduction, and carbon slip
- final objective completion, debt-token state, and end-of-run save state
- total uninterrupted duration and any recording interruption (an interrupted run is invalid; restart from a fresh profile)

Recommended evidence names:

```text
M01-<source-commit>-<UTC-date>-protect-browser-desktop.mp4
M01-<source-commit>-<UTC-date>-expose-browser-desktop.mp4
M01-<source-commit>-<UTC-date>-objective-timing.csv
M01-<source-commit>-<UTC-date>-browser-console.txt
M01-<source-commit>-<UTC-date>-launch-desktop.png
M01-<source-commit>-<UTC-date>-launch-narrow-mobile.png
M01-<source-commit>-<UTC-date>-export-sha256.txt
```

Keep the continuous video original; do not trim, speed up, splice, or overlay a replacement scene. Screenshots are supplementary and do not replace the recording.

## 5. Browser visual and runtime checks

- Capture the actual exported game launch frame at a desktop viewport (suggested 1280x720) and a narrow-mobile viewport (suggested 390x844). Do not resize a desktop screenshot to simulate mobile. Preserve the raw PNGs, viewport/device-scale metadata, and before/after comparison with the existing baseline `docs/evidence/project-recovery-2026-11-27/rendered/web-smoke-current/01-launch.png`.
- Review Marcus' screen height/visibility, face/body occlusion, headroom, camera clipping, room readability, wall/window visibility, practical-light effect, composition, and HUD overlap. Capture a short console log around initialization, scene transitions, audio state changes, and shutdown; resolve or explicitly classify every runtime error/warning.
- On narrow layout, also verify touch controls, objective readability, dialogue choices, and no clipping/overlap. This is browser responsive evidence only, not iOS or iPhone evidence.
- Current tool limitation is documented in `rendered/production-scene-candidate-v1/capture-environment-limitations.txt`: Godot headless used a dummy renderer and produced no viewport image; bundled Chromium failed to launch because `libnspr4.so` is missing; no display/remote-desktop setup was available. GitHub runner inspection found no configured workflow (`gh workflow list` empty) and only a historical, unrelated `Fetch model library` run; no audio-enabled CI runner was established. These failures are not visual/audio passes. The supported next path is an operator-provided desktop browser/device with real display and audio, using this handoff.

## 6. Real browser audio procedure

Use a real, unmuted browser connected to speakers/headphones and a system/loopback audio recorder. Keep screen video and system audio synchronized. Do not count `AudioContext` state, generated buffer tests, a backend status, muted Chromium, or absence of a warning as audibility evidence.

1. Confirm browser/site/tab and OS output are unmuted; record the actual device/output route and a short audible check before the run.
2. Start the exported game; capture the ambience/bed and representative interaction/phone/reveal transitions with the video. Listen for audibility, balance, clipping, silence gaps, and unexpected overlap while preserving the console.
3. Demonstrate output stop/restart by muting and unmuting the browser tab (mark both timestamps in the audio/video; confirm sound stops and resumes). Also test the game's scene/mission audio transition without resetting the save. This is browser-output lifecycle evidence; do not describe it as proving an internal audio backend teardown fix.
4. Restore audible output, complete the recording, close the game tab/window, and capture the end of the loopback recording plus console to establish output stopped and the session shut down cleanly.
5. Submit the unedited system-audio capture, synchronized video, event/timestamp notes, output-device details, and console log. If no real-output capture can be made, mark browser audio BLOCKED/UNVERIFIED.

## 7. Separate platform gates — report independently

| Gate | Required evidence | Must not be substituted with |
|---|---|---|
| Exported desktop browser | Exact export identity, fresh-profile 8+ minute run, console/runtime logs, desktop screenshot | Headless Godot, native Godot, or a short smoke |
| Exported narrow-mobile browser | Exact export identity, narrow viewport/browser/device details, fresh-save run or agreed responsive test, touch/UI evidence | Desktop resized image, iOS export, or iPhone hardware |
| Browser audio | Real audible output, synchronized system/loopback recording, transitions, stop/restart, close/shutdown | Audio API state, headless generated buffers, muted browser, or warning suppression |
| Native Godot | Native editor/renderer run, screenshots/video, logs and input behavior | WebGL capture, headless renderer, or source review |
| iOS export | iOS-capable export/install/run, logs, input/save/audio | Xogot, browser mobile viewport, or simulator assumptions |
| Xogot | Xogot import/editor/runtime evidence with version and logs | Godot Linux headless or iOS export |
| iPhone 16 | Physical device/OS capture, touch, save, rendering and audio | iPhone 13 mini or a browser emulator |
| iPhone 13 mini | Physical device/OS capture, touch, save, rendering and audio | iPhone 16 or a browser emulator |

Mark each row PASS only after its named evidence is reviewed. Otherwise retain BLOCKED or UNVERIFIED and state the missing environment/operator requirement. M01 remains OPEN / NOT ACCEPTED; PR #116 remains open, draft, and unmerged until the required evidence is reviewed.
