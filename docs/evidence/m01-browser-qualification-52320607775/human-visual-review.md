# Human visual review — M01 browser qualification 52320607775

Review scope: inspect the persisted browser screenshots from all six emulated viewport profiles after verifying the qualification artifacts' published and downloaded ZIP digests. This is a visual review of browser captures, not a physical-device test or a complete player-run mission.

## Screens inspected

- `captures/portrait-390x844/02-hud-and-controls-launch.png`
- `captures/portrait-390x844/05-touch-stick-real-movement.png`
- `captures/portrait-390x844/08-phone-decision-screen.png`
- `captures/desktop-1280x720/06-phone-decision-screen.png`
- The corresponding launch, movement, phone-dialogue, choice-background-tap, modal-movement-block and choice-followup captures across the other portrait and landscape profiles.

## Findings

- **Browser interaction qualification: PASS.** The six-profile capture summary reports the expected 3 portrait, 2 landscape and 1 desktop profiles; real Playwright touch/pointer actions reached the phone dialogue, advanced dialogue with separate taps, retained the decision panel on background taps, selected a choice once, and rejected gameplay movement while the modal was open. The report has `errorCount: 0` and `captures/browser-errors.json` is empty.
- **Responsive presentation: reviewed, not device-qualified.** HUD panels and touch controls remain on-screen in the inspected emulated layouts. The portrait decision panel is dense and overlays much of the gameplay image; this is recorded for visual tuning, but it did not block the automated choice interaction.
- **Production visual defect remains open.** In `portrait-390x844/05-touch-stick-real-movement.png`, Marcus's rendered head/upper-body silhouette is visibly fragmented and has horizontally displaced-looking pieces. This is a gameplay-visible character deformation issue, not a qualification assertion failure. Keep the protected production GLB unchanged until the separate source-provenance diagnosis and isolated correction pass the required Blender/Godot visual gates.
- The screenshots show the opening HUD and phone caller dialogue/choices, not completion of M01's evidence, route, Mags decision, and receipt objectives. The captured phone-caller choices are not evidence of either Mags branch decision.

## Audio and acceptance boundaries

`browser-loopback-analysis.json` reports `CAPTURE_EMPTY`, zero PCM samples, and `human_listening: NOT_PERFORMED`. There is no audio acceptance evidence in this run. Browser viewport emulation is not iPhone 16, iPhone 13 mini or Xogot acceptance. No uninterrupted eight-minute gameplay capture is present.

**Disposition:** record the six-profile browser interaction result as PASS; keep full M01 mission acceptance, audio/listening, eight-minute play and physical-device acceptance UNVERIFIED or NOT PERFORMED. Keep the Marcus visual defect open for causal correction.
