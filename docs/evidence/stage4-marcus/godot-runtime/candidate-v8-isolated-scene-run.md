# Candidate v8 isolated Godot scene check

- Engine: Godot 4.7.2 stable custom build, headless
- Scene: `res://tests/stage4_candidate_validation.tscn`
- Model: `res://assets/models/marcus_stage4_candidate_v8_unaccepted.glb` (separate from production)
- Command: `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --headless --path game res://tests/stage4_candidate_validation.tscn --quit-after 8`
- Result: loader found 68-bone Skeleton3D and 81 animation entries. The scene selected `ual_Walk`; the next-frame Hips sample was finite. Exit code 0.
- Scope: **PASS for isolated scene loading and finite sampled transform only.** The run was headless, so no Godot screenshot/visual skin review or interactive gameplay acceptance is claimed. The scene provides number keys 1–4 for walk, phone interaction, punch, and sword combo in an interactive Godot session.

Observed output:

```text
STAGE4 SCENE asset=marcus_stage4_candidate_v8_unaccepted bones=68 clips=81
STAGE4 SCENE play=ual_Walk resolved=ual_Walk length=1.333
STAGE4 SCENE sample clip=ual_Walk hips=(0.0, 0.0, 0.0) finite=true
```
