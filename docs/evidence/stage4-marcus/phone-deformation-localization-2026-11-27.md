# Marcus phone-loop deformation — localization update (2026-11-27)

**Status: unresolved; no correction accepted, no candidate promoted.** Production `game/assets/models/marcus_hero.glb` and preserved v8 candidate are unchanged. PR #116 remains open and unmerged. The v15/v16 builds are diagnostic outputs only.

## Reconciliation of the v8–v14 experiments

The history in [`corrective-execution-v8.md`](corrective-execution-v8.md#retarget-experiments-after-v8) remains valid: v8 already has the collapsed sleeve/elbow in the phone clip; v9–v14 varied retarget-space transfer and all failed visually. The v8 pose-axis check showed the phone arm/shoulder axes already aligned to the source while torso axes differed by 25.7–32.1 degrees; v9 removed that torso-axis difference without fixing the sleeve. Thus the v9–v14 results do **not** justify another retarget variation as the next fix.

v15 kept a materially different, spatial arm-weight transfer (93 influences across body and garment) and changed the retarget path. Its all-72-frame gameplay sheet is broadly continuous at small scale, but its close frame 23 still tears at the shoulder/sleeve. The v15 face/edge diagnostic still found 10.559x local edge stretch. v15 remains rejected.

## New controlled observations

- The neutral bind-pose close render is clean; the same v8 asset shows conspicuous upper-arm/sleeve tearing already at phone clip frame 0 and again at frame 23. See `renders/phone-deformation-localization/`.
- v8 source and exported GLB were rendered through the same Blender 5.2.5 path for the whole 72-frame action. Sampled source-vs-GLB MAE at frames 0, 23, 27, and 71 is 1.58, 1.60, 1.88, and 1.31 (8-bit ImageMagick metric). This does not support an export-only cause.
- v16 was a separate diagnostic build using the v15 builder path plus a new, spatially localized cross-side shoulder transfer. It changed 20 `Human_export` influences (weights remained normalized), and had a full 72-frame gameplay sequence rendered. The close frame-23 image still has the shoulder/sleeve tear. Do not use v16 as a correction.
- A separate v8-blend test transferred 42 garment vertex weight sets from a nearby body vertex only where the body vertex was within 4 cm, strongly arm-weighted, and the garment/body weights differed. The close render showed no visible improvement. This nearest-body transfer hypothesis is rejected and was not left in the builder.
- In frame-23 geometry localization, `Human.male_casualsuit04` shoulder/upper-arm triangle 1073 had a 19.232x neutral-to-pose area ratio at rest centroid (-0.199, 0.011, 1.272) m; triangle 368 had a 16.210x ratio at (+0.199, 0.011, 1.272) m. Both carry mixed arm/shoulder/spine weights. Body triangle 2342 at (-0.164, -0.002, 1.463) m shrank to 2.729% of its neutral area (36.638x distortion score). These retained face IDs, vertex weights, centroids, and poses are reproducible in the forensic JSON. Ratios can be large for very small source triangles, so they localize distortion but do not by themselves prove that a particular weight is the root cause. The earlier v15 edge-stretch diagnostic (10.559x) and these face-area ratios are different metrics and must not be compared as if they were the same test.
- The body-to-garment audit found nearby weights can differ in the shoulder band, but the controlled 42-vertex transfer did not remove the visible defect. Treat that mismatch as a lead, not a confirmed mechanism.

These observations establish that the visible defect is present in the animated mesh response before/after GLB export and is not repaired by the tried retarget-axis or simple proximity-transfer variants. They **do not yet establish the exact causal skinning/topology mechanism**. No source correction or acceptance is claimed.

## Validation performed (not visual acceptance)

- Blender 5.2.5 rendered all 72 frames of v16 from both the source `.blend` and exported `.glb`; sampled source-vs-GLB MAE at frames 0, 23, 27, and 71 was 0.97, 1.15, 0.88, and 1.03. The GLB's complete gameplay contact sheet and 24-fps loop are at `renders/v16-phone-full-loop/`; the close frame-23 render remains visibly defective.
- Blender 5.2.5 forensic sampling covered all 72 frames for v8 and v16. Both report 68 bones, and the mesh deformation data is retained in `reports/v8-phone-forensic-72.json` and `reports/v16-phone-forensic-72.json`. The report is diagnostic; finite transforms or counts do not qualify the visual result.
- `stage4_marcus_inventory.py` on v16 reports 68/68 joints, 77/77 varying dynamic clips, 81 named entries, and structural PASS. Godot 4.7.2 `tests/clip_sweep.gd` reports 81 entries (77 animated, 4 static) with finite transforms. This is a runtime/animation-structure pass only, **not** a visual pass. Logs and JSON are retained under `logs/` and `reports/`.
- Python syntax compilation passed for the candidate builder, forensic tool, renderer, sequence renderer, and inventory tool.

## Latest continuation: boundary and shoulder ROI diagnostics

The 2026-11-27 continuation adds all-72-frame exact boundary-pair, local edge-segment proximity, and shoulder ROI measurements; a frame-23 garment/body isolation pair; a 72-frame close contact sheet; and a topology-only exact-pair weld test. The exact matched seam pairs remain coincident, simple welding does not fix the opening, and the garment/body deformation metrics remain severe. The full data, images, and cautions are in [`shoulder-diagnostics-2026-11-27/README.md`](shoulder-diagnostics-2026-11-27/README.md). No correction passed; the shoulder gate remains closed and production/v8–v16 are unchanged.

## Next work

Continue from the unresolved garment boundary correspondence and the separate garment/body shoulder deformation measurements. Establish intended torso-to-sleeve edge correspondence and inspect deformation before an evidence-backed garment-side correction. Do not automatically weld/bridge nearest boundaries. Test a materially different correction on a separate asset, then render the affected close view and the complete phone loop. No candidate build before the isolated shoulder passes all 72 frames. Keep v8 and production untouched. PR #116 must remain open and unmerged until there is an accepted correction and approval evidence.
