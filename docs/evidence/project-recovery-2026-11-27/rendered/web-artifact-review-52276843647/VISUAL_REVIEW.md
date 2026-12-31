# M01 Web qualification — visual review

**Review target:** GitHub Actions run [52276843647](https://github.com/jamesrudh-arch/Jumboo/actions/runs/52276843647), source/workflow `7a75fee0d5fb3671ec561bc9bcce2e148948bd0d`, official Godot 4.7.2, six-profile Chromium/SwiftShader. The downloaded full and report archives were checked against their GitHub artifact digests before ZIP testing/extraction; verified provenance is in [`visual-review-provenance.txt`](visual-review-provenance.txt). Images are 1× CSS-resolution headless-browser captures, not iPhone or native-render evidence.

## Findings

| Area | Result | Visual finding |
|---|---|---|
| HUD placement and clipping | **PASS (Web layouts)** | All recorded objective, evidence, health, and prompt panels remain within their logical viewport. Portraits use a full-width objective card with a separated evidence/health row; compact landscape uses a left objective column and a right status/prompt column. Text remains legible at the captured sizes. Geometry is recorded in [`capture-summary.json`](captures/capture-summary.json). |
| Dialogue and choices | **PASS (smoke scope)** | Speaker, line, three choice labels, and tap/continue prompts are readable and not clipped in the reviewed captures. The semi-transparent modal correctly masks much of the scene while leaving its text legible. This only evidences the phone-choice interaction, not the full mission or Mags branches. |
| Touch controls | **MIXED** | Controls remain inside the five emulated touch viewports and are visibly placed at the lower corners. On all three portrait layouts, the right-side action cluster partially covers Marcus’s lower-right silhouette; it is a modest but real visual overlap. The small, translucent labels are lower contrast than the HUD text. Landscape keeps more separation because the player is much smaller and centered. |
| Interaction prompt on touch | **FAIL — genuine copy/input affordance mismatch** | The five touch-profile gameplay screenshots display `[E]` although those profiles expose touch and show a `USE` button. That is misleading to a touch-only player. Keep `[E]` for keyboard/desktop, but show a touch-appropriate `USE` affordance on touch profiles. This is a small real UI defect; it does not invalidate the archived qualification result. |
| Marcus visibility, scale, and presentation | **FAIL — Stage 4 remains open** | Marcus is visible, but he is consistently low in frame and reads as a small partial upper-body figure rather than a clearly presented full playable character; dark jagged/overlapping geometry is visible around the head/left shoulder in these captures. The issue persists across aspect ratios and is most conspicuous in portrait where the action buttons also overlap his silhouette. This visual evidence does not isolate camera versus asset/skinning cause. Preserve `marcus_hero.glb`; do not mask the issue with arbitrary camera changes. Resolve it through the separate Stage 4 corrective track and require Godot visual proof. |
| Aspect-ratio consistency and scene | **PASS with a scale caveat** | The room remains coherent and centered across profiles; portrait naturally crops the side windows, while landscape/desktop reveal more room width. However, Marcus becomes especially small in the 812×375, 844×390, and 1280×720 views. Headless SwiftShader imagery is not physical-device visual acceptance. |

## Six-profile image references

Each pair links the HUD/control scene and the real phone-choice screen. Additional captures (first phone line, touch-only scene, choice-background guard, selected-choice follow-up, rotation, and primary 390×844 real-stick movement) are in each linked profile directory.

- **390 × 844 portrait:** [HUD and controls](captures/portrait-390x844/02-hud-and-controls-launch.png) · [phone choices](captures/portrait-390x844/08-phone-decision-screen.png) · [real stick movement](captures/portrait-390x844/05-touch-stick-real-movement.png)
- **375 × 812 portrait:** [HUD and controls](captures/portrait-375x812/02-hud-and-controls-launch.png) · [phone choices](captures/portrait-375x812/08-phone-decision-screen.png)
- **393 × 852 portrait:** [HUD and controls](captures/portrait-393x852/02-hud-and-controls-launch.png) · [phone choices](captures/portrait-393x852/08-phone-decision-screen.png)
- **812 × 375 landscape:** [HUD and controls](captures/landscape-812x375/02-hud-and-controls-launch.png) · [phone choices](captures/landscape-812x375/08-phone-decision-screen.png)
- **844 × 390 landscape:** [HUD and controls](captures/landscape-844x390/02-hud-and-controls-launch.png) · [phone choices](captures/landscape-844x390/08-phone-decision-screen.png)
- **1280 × 720 desktop:** [HUD and controls](captures/desktop-1280x720/02-hud-and-controls-launch.png) · [phone choices](captures/desktop-1280x720/06-phone-decision-screen.png)

## Boundaries

- The six-profile report says **export and browser interaction pass**; it is not the eight-minute gameplay run, complete M01, Mags branch persistence, normal-autoplay audio qualification, native iOS export, Xogot, or an iPhone 16/iPhone 13 mini test.
- The reviewed screenshots show a repeatable Marcus presentation problem. They are enough to keep Stage 4 **FAIL / open**, not enough to assert a specific rig/camera fix.
- Source/report identities and archive digests are recorded in [`qualification-manifest.json`](qualification-manifest.json), [`verified-artifacts.tsv`](verified-artifacts.tsv), and [`visual-review-provenance.txt`](visual-review-provenance.txt).
