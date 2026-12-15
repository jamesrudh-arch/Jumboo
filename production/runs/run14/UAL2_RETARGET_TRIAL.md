# UAL2 retarget trial — NOT accepted

**Source:** `assets_source/cc0/quaternius_ual/UAL2_Standard.glb`, as recorded in
`assets_source/PROVENANCE.json`. Blender 5.2.5 LTS imported one armature with 65 bones and
43 actions, including `ClimbUp_1m`, `Hit_Knockback`, `Idle_TalkingPhone_Loop` and `LayToIdle`.
The author license in the mirrored package states CC0; the mirror is not independent proof of
publisher chain of custody.

**Trial:** ran `retarget_ual_worldspace.py` with UAL2 as `RT_SRC`, the shipped Marcus GLB as
`RT_DST`, and a scratch output. It used 50 mapped source bones, rebuilt 43 actions and retained
45 destination actions. The scratch export was 22,158,176 bytes. Godot
`4.7.2.stable.custom_build` reported `CLIPS RESULT PASS 88 clips: 84 animated, 4 static poses,
all finite`, and `ARMS RESULT PASS checks=6` for the six existing locomotion clips. These
results do not assess the new clips' appearance or all arm poses.

After importing the scratch file into a temporary project asset path, the engine ground gate
reported `PELVIS RESULT FAIL clips=88 floating=10 penetrating=27`. The source's new actions have
no matching pre-calibrated destination location curves; the existing retargeter preserves
locations only when an old action matches. For example the gate reported a 100% penetrating phone
idle and a get-up with only 8% of frames near the floor. Its apparent pass for `ClimbUp_1m` does
not prove a convincing climb or correct root translation. An initial solver check identified a
shared hips output accessor and multiple excessive corrections; it was **not applied**. No trial
asset was promoted to `game/assets/models`.

**Next requirement:** retain the existing 46 actions, transfer or author each new action's
root translation against Blender's actual coordinate frames, measure the result after import,
classify real flight/contacts, and inspect rendered motion. Repeat per character before treating
any category as covered. Do not loosen the thresholds or infer category completion from the name
or from finite playback.

## Scratch root-translation and ground-solve follow-up

A scratch-only second retarget carried the source pelvis world displacement through the destination
armature and rest-bone inverse frames. The exact unmerged experiment is retained as
`ual2_root_motion_trial.patch`; it is not an approved production change. Godot 4.7.2 again measured
88 finite clips and passed the six-motion arm check. Before solving, ground results were **FAIL**:
1 floating, 41 penetrating. A scratch ground solve wrote corrections for 42 clips to a separate GLB;
a fresh project import and engine measurement then reported **FAIL: 88 clips, 2 floating, 0
penetrating**. The reported remaining clips were `ual_NinjaJump_Idle` and `ual_NinjaJump_Start`.
`ClimbUp_1m`, `Hit_Knockback`, `Idle_TalkingPhone` and `LayToIdle` met that numerical ground gate
after this pass, but that is not proof of good root motion, believable climbing or performance.
Both remaining jump clips might require genuine flight classification, but no exemption is justified
without inspecting source and rendered timing; thresholds were not changed. The result is not
promoted. The correction also touched other clips, so preservation must be verified in detail.

## Scratch rendered poses — FAIL

Six Godot 4.7.2 renders of the scratch ground-solved Marcus asset are retained in
`evidence/ual2_trial/`, using the exploratory harness `ual2_capture_trial.gd`. They show
sampled NinjaJump start/loop/land, phone idle and climb poses, not gameplay or video. The images
show extreme spike-like mesh stretching around the head/hair and distorted arms. The ground and
finite-value tests did not catch this. The harness uses an isolated light rig and no ground plane,
so these frames alone cannot establish correct floor contact or whether the two floating jump
results should be classified as flight. The obvious rendering defects are sufficient to reject
the scratch result; the cause (retarget, skinning, export or capture) still requires diagnosis.
No thresholds were changed and no trial clip was promoted into the shipped character assets.

## Control: shipped Marcus also deforms

Godot 4.7.2 renders of the shipped Marcus asset are preserved under
`evidence/shipped_marcus/`. The rest pose has no comparable spikes; an isolated render of the
**imported** PackedScene playing `ual_Idle` shows prominent stretching around the head and arms.
The alternate test harness is `shipped_imported_capture.gd`. The same symptom appeared with the
raw GLTFDocument capture. This is a real visual failure in this harness, not evidence that only
the UAL2 scratch asset is defective. A Blender 5.2.5 evaluated-mesh probe on the original idle
reported no multi-metre edges, so the discrepancy between Blender and Godot needs investigation.
This isolated render does not by itself establish the exact source or its appearance in every game
scene. The prior acceptance wording that treated only a visual verification gap as outstanding has
been corrected.

A follow-up CPU-baked mesh probe (`shipped_deformation_probe.txt`) did not reproduce the large
rendered spikes: the longest measured triangle edge in idle was 0.266 m for the garment and
0.165 m for the body; the hair's longest measured edge was 0.095 m. This agrees with the separate
Blender evaluation in showing no multi-metre geometric edge at that sample, but it does not
identify the fault. GPU skinning, renderer behavior, blend shapes, materials and capture timing
remain possible investigation paths; no specific cause is established by these probes.

## Weight investigation — root-cause evidence, assets not yet repaired

A Blender 5.2.5 evaluation of shipped Marcus `ual_Idle_Loop` showed head vertices
with 0.55 weight on `mixamorig:RightLeg` and 0.45 on `mixamorig:Head`; for
example, vertex 1128 at approximately (-0.058, -0.073, 1.874) moved 0.187 m
in the sampled pose. The shipped generator's `ensure_bone_ownership` used
`intersect_point_line`, which projects onto an **infinite line**, despite describing
the comparison as distance to a bone segment. It then assigned 0.55 to that
selected bone. This is a concrete mechanism for distant, anatomically incorrect
influences; it is not proof that every visible artifact shares this cause.

A diagnostic scan of exported body meshes flagged dominant 0.55 influences where
the finite-segment distance exceeded 0.2 m and was over three times the distance
to another influencing bone: Marcus 1091, Lila 810, Mags 419, Nina 1547, Ruiz
954, Theo 1693. These are heuristic counts, not validated defect totals; mesh
coordinates, legitimate blends and export may affect them. Marcus included 219
vertices each assigned to left and right lower leg under this heuristic. This
reinforces that all six need review, not just Marcus.

The generator now computes distance to finite segments and handles zero-length
bones; unit tests cover interior, beyond-end and degenerate cases. This prevents
the identified infinite-line error for future builds but **does not repair existing
GLBs** or prove the ownership algorithm produces artistically acceptable weights.
Rebuild from source, inspect the resulting weights and poses across every character
and animation, and rerun all production gates before accepting any result. The
existing visual FAIL and candidate rejection remain in force.
