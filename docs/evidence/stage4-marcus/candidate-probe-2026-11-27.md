# Stage 4 candidate probe — 2026-11-27

**Result: rejected as an integration candidate.** This was a non-destructive builder probe against the unchanged `marcus_hero.glb`; it did not replace the production asset and is not acceptance evidence.

## Structural and runtime checks

- Builder: `tools/pipeline/stage4_marcus_assemble_candidate.py`; outputs were written to `/tmp/marcus_68_77_candidate.{blend,glb,json}`.
- Blender export completed with 68 skin joints and 81 named animation entries. The independent GLB inventory reported 77 varying/dynamic entries and 4 static poses (`ual_A_TPose`, `ual_Pistol_Aim_Down`, `ual_Pistol_Aim_Neutral`, `ual_Pistol_Aim_Up`); its 68/77 structural check passed.
- Godot `tests/clip_sweep.gd`, using a temporary copy of the candidate asset, reported 81 entries, 77 animated, 4 static, finite values and no sweep failures. This sweep establishes structural/runtime sampling only; it does **not** establish good skin deformation, correct retargeting, category coverage, or practical playability.
- Builder-generated face influence counts were 830 jaw vertices and 669/657 left/right eye-region vertices. These counts do not establish anatomically correct regions or useful deformation.

## Visual rejection

A Blender Cycles gameplay render of `ual2_Idle_TalkingPhone_Loop` showed severe mesh/skin deformation: the head/face and hair are fragmented, clothing/arms fold and intersect, and the body silhouette is visibly broken. The close render was blank due to framing/pose behavior and is not valid evidence. The candidate therefore fails visual quality and retarget-quality review despite passing count and finite-channel checks. Do not promote or integrate it.

Temporary render paths: `/tmp/marcus_candidate_renders/marcus_candidate_talking_gameplay_day.png` and the corresponding `_night.png`; the source GLB and intermediate Blend remain in `/tmp/` for this sandbox session only. No physical-device checks or owner visual approval were performed.

## Follow-up

Fix and verify the source-to-target pose-space retargeting and the face/eye weight-region assignment, then re-render representative locomotion, dialogue, combat, and interaction clips before reconsidering the candidate. Maintain the independent 68/77 numeric gates and V10 category coverage; no category coverage or full acceptance is claimed by this probe.
