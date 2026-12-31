# Corrective execution — candidate v8 (2026-11-27)

**Status: partial improvement; candidate still rejected for integration.** Production `game/assets/models/marcus_hero.glb` is unchanged. The isolated candidate is `game/assets/models/marcus_stage4_candidate_v8_unaccepted.glb`; do not wire it into gameplay or replace production.

## Diagnosis and implemented corrections

1. **Face/neck weight contamination was present in the source asset.** Blender inspection of `Human_export` found lower-face/scalp vertices assigned 0.55 to `mixamorig:RightLeg` / `LeftLeg` while the remaining weight was on Head/Neck. This was independent of the new jaw control and explains the stretched face strip in the diagnostic baseline. The previous narrow, front-only region mask missed lateral and lower-jaw vertices. The candidate builder now removes impossible leg/foot/toe influences from the head/neck/shoulder region and transfers them to nearby anatomical groups, pins the scalp hair shell to Head, transfers (rather than double-layers) eye influences, and preserves weight totals. Candidate v8 reports 1,053 lower-body influences repaired, 24 scalp vertices pinned, and all 2,200 hair-shell vertices pinned to Head. Eye/jaw influence counts are not treated as proof of functional facial acting.
2. **Cross-rig retargeting now isolates source/target action sets.** The 38 target-space base dynamics remain in their original target basis; 39 UAL2 motions are retargeted from the source armature using rest-relative torso deltas and aimed limb axes with twist. An experiment aiming the torso the same way as limbs made the face/torso worse and was discarded. The builder retains the eye-pivot correction, maps the UAL2 root, creates explicit Blender action slots for baked actions, and assigns jaw/eye tracks to a target action slot.
3. **The Blender render harness was materially misleading.** It previously framed only `Human_export` (skin), whose bounds stop near the waist, causing the old close shot to miss Marcus and gameplay shots to crop the legs. It also did not reset pose channels before changing actions. `tools/pipeline/render_pose.py` now mutes NLA tracks, restores neutral transforms before applying one clip, frames the union of all character meshes, rejects implausible bounds, and records 900×900 camera/target coordinates.

## Candidate v8 evidence

- Blender build: `logs/blender_candidate_v8_build.log`; output is a 68-joint GLB with 81 animation entries: 77 dynamic and four static poses.
- Independent inventory: `logs/candidate_v8_inventory.log` — **PASS structural counts only** (68 skin joints, 77 varying clips, 4 static poses).
- Godot 4.7.2 headless `clip_sweep.gd`: `logs/godot_candidate_v8_clip_sweep.log` — all 81 entries sampled; 77 dynamic, 4 static; finite values and no numerical sweep failures. This is not visual deformation acceptance.
- Per-entry register: `clip-verification-v8.csv`. It records numeric sweep data for all 81 entries, keeps four poses separately classified, and marks Blender visual review, Godot visual review and canon category coverage **UNVERIFIED / UNMAPPED**.
- Before/after captures: `renders/before_ual_walk_gameplay_day.png`, `renders/candidate_v8_ual_walk_gameplay_day.png`, `renders/candidate_v8_ual_walk_close_day.png`, and `renders/candidate_v8_ual2_phone_gameplay_day.png`.
- The repaired face/neck weight region removes the prominent baseline facial strip in the target-space Walk capture. The UAL2 phone interaction still has a visibly collapsed/triangular arm-sleeve/elbow region. This is a **visual FAIL** for that retargeted interaction; v8 remains rejected and must not be integrated.

## Remaining work / acceptance status

- **FAIL:** UAL2 phone arm/elbow/sleeve deformation is still visible. Correct limb weights/rest-space transfer and repeat the render; do not tune only this one clip.
- **UNVERIFIED:** Other representative poses and visual review of every dynamic clip, full body/facial diagnostic pose matrix, Blender/Godot visual comparison, Godot interactive validation scene, animation transitions, and the 21 V10 category map.
- **OPEN:** functional 68-joint manifest, 77 individually visually verified playable clips, appearance improvements beyond this localized weight repair, mobile performance, owner approval and physical-device acceptance.
- **NOT CLAIMED:** production replacement, owner acceptance, mobile acceptance, iPhone acceptance, or full Stage 4 completion.

Camera metadata for stored day renders is recorded in `logs/blender_candidate_v8_walk_render.log` and `logs/blender_candidate_v8_phone_render.log`. Those renders used the actual candidate GLB and the named source clip at 35% of its timeline; the phone action is also evidenced against its source-man mannequin in a temporary diagnostic render, not counted as candidate acceptance.

## Retarget experiments after v8 (same turn)

The v8 probe was preserved. A frame-24 pose-axis comparison (`pose-axis-comparison-v8-phone.csv`) finds the v8 arm and shoulder segment directions at 0° from the source, while torso axes differ by 25.7–32.1°; forearm segment lengths differ by about 14%. v9 global axis aiming reduced those torso direction errors to 0° in the comparison, but the phone still visibly failed. Thus neither the spine-axis mismatch nor simple arm-axis alignment is sufficient by itself to explain/fix the collapsed sleeve/elbow. Fresh v9–v14 experiments were built only under `/tmp` and never promoted:

| Experiment | Retarget approach | Build/render | visual result |
|---|---|---|---|
| v9 | apply source-axis aiming to every mapped joint, including torso | build and phone render succeeded | FAIL, triangular/flattened sleeve-elbow remained |
| v10 | restore torso-only rest-relative delta, aim limb axes | build, walk and phone renders succeeded | FAIL, phone sleeve/elbow remained; walk had an arm contour crease |
| v11 | conjugate full source world rotation through source/target rest orientations | build and phone render succeeded | FAIL, hand/arm pose shifted; sleeve deformation remained |
| v12–v13 | solve per-joint source local deltas through mapped hierarchy (two composition orders) | build and phone renders succeeded | FAIL, hand placement diverged from source pose, sleeve still collapsed |
| v14 | transfer raw source `matrix_basis` channels | build and phone render succeeded | FAIL, hands/feet no longer matched the source phone pose; sleeve remained malformed |

After these comparative failures, the candidate builder was restored to the v8 torso-delta/limb-axis method rather than leaving an unverified experimental method as the default. `python3 -m py_compile tools/pipeline/stage4_marcus_assemble_candidate.py` passes. v8 remains the reproducible diagnostic probe, not an accepted candidate. The evidence establishes that the 32.1-degree Spine-axis observation alone was not a sufficient causal explanation of the arm defect; retarget-space transfer still needs a principled fix.

## Current run gates

- Blender 5.2.5: v8 baseline build completed; 68 bones / 39 selected UAL2 / 77 dynamic goal, with four static poses separately accounted for.
- `stage4_marcus_inventory.py`: 68/68 joints and 77/77 varying dynamic clips, plus 4 static poses — structural count gate PASS only.
- Godot 4.7.2 `clip_sweep.gd`: 81 entries sampled, 77 animated / 4 poses, finite transforms and numerical sweep reports — numeric gate PASS only.
- Godot isolated candidate scene loaded all 68 joints and 81 clips; a walk action could be selected and sampled headless. This is loader/runtime plumbing, **not** screenshot/visual deformation acceptance.
- V10 and V11–V14 clips were not rerun through the complete 81-entry Godot sweep; they are short-lived retarget experiments, not candidates.

**Follow-up (2026-11-27):** v9–v14 remain accurate as records of rejected experiments, but do not treat the preceding statement that retarget-space transfer is the remaining root cause as established. Neutral-bind versus animated renders, source/GLB parity, exact frame-23 garment/body triangle localization, and failed v15/v16 weight probes are recorded in [`phone-deformation-localization-2026-11-27.md`](phone-deformation-localization-2026-11-27.md). The exact cause and a valid correction remain open.
