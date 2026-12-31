# Shoulder seam-correspondence probe follow-up — 2026-11-27

**Status: INCONCLUSIVE diagnostic; no garment repair, candidate promotion, or production edit.** The protected game asset remains unchanged.

## Reproduction

- Tool: `tools/pipeline/stage4_marcus_seam_correspondence.py`
- Blender: 5.2.5 LTS, background `bpy`
- Diagnostic input: `/tmp/marcus_corrective_v8.blend`, SHA-256 `70bbb4fb67fcbda1d991f632d0b654871c9380198e7404c39e54a3281be54ff9`
- Phone action: `ual2_Idle_TalkingPhone_Loop`; five action frames sampled (0, 16, 23, 29, 71) plus the bind pose
- Shoulder ROI radius: 0.14 m; permissive maximum endpoint gap for a proposed edge pairing: 0.08 m
- Durable machine-readable result: [`v8-seam-correspondence-r014.json`](v8-seam-correspondence-r014.json), SHA-256 `b7aca51c6154e718844306d5090e65c220004daa40f92c1b875314536b06fabf`
- Protected production asset SHA-256 before and after: `99a793ec2f5570dbeb1fa86078f318fa7f730474bf73f7c4f357d510e2bb7420`

The probe explicitly binds the imported glTF action slot. Python syntax compilation passed. The first implementation omitted the explicit slot assignment; after adding it, the report hash was identical, so this correction did not change the measurements. The current GLB was also attempted as probe input, but it has no `ual2_Idle_TalkingPhone_Loop` action, so the phone-specific test cannot run on the protected production export. This missing clip is a separate Stage 4 integration gap, not a reason to substitute another motion and call it a phone test.

## Measurements and interpretation

| Character-local side | Candidate edge pairs / ROI edges (torso, sleeve) | Median pair max-endpoint gap at bind | Median pair max-endpoint gap at frame 23 | Largest paired endpoint gap at frame 23 | Largest gap over sampled animated frames |
|---|---:|---:|---:|---:|---:|
| +X / left | 18; 22 torso, 36 sleeve | 44.33 mm | 44.91 mm | 206.84 mm | 209.53 mm |
| −X / right | 18; 22 torso, 36 sleeve | 44.33 mm | 81.87 mm | 150.37 mm | 155.43 mm |

These are *greedy proximity proposals*, not author-verified seam pairs. The 80 mm acceptance radius is deliberately only a search cutoff; the resulting tens-of-millimetres bind gaps, incomplete edge coverage, and large animated separations show that this method does not identify an intended stitch correspondence. The endpoint weights also differ across many proposed pairs. No pair list from this probe is suitable for automatic welding, bridging, weight transfer, or geometry correction.

This result does not contradict the earlier exact-coordinate finding: the 21 truly coincident torso/sleeve vertex pairs per side have identical weights and remain coincident through all 72 frames. This probe asks a broader, different question by greedily pairing boundary *edges* within a shoulder ROI, and it does not establish that the unmatched edges should meet. The source topology report still classifies the shoulder region as continuous source geometry with coincident export splits; therefore boundary proximity alone is not a demonstrated open seam.

## Decision / next step

- The proposed edge pairing is **rejected as a repair basis**; it is not evidence for missing topology.
- Do not weld or bridge these candidates and do not run a broad garment weight patch from these pairs.
- Continue from source-face/edge provenance to identify which garment surfaces and boundaries are actually intended to meet; inspect normals, layered surfaces, and cloth/skin intersection separately. Any eventual correction stays isolated and must pass the fixed close view across all 72 phone frames before export/runtime work.
- Keep production `marcus_hero.glb`, prior rejected v8–v16 evidence, and PR #116 unchanged/open/unmerged.
