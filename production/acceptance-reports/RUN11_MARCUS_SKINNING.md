# RUN 11 — Marcus rig repair: arm-chain rest rotation + rebind

**Status: SUBSTANTIAL PASS on rest-pose and skinning. Finger articulation remains OPEN.**
`P05.1` (Marcus production-ready) stays **FAIL** — see §5. Everything below is measured or rendered in
the real Godot project, not asserted.

## 1. Root cause (confirmed by measurement)

The skeleton and the mesh disagreed about where the arms point.

| side | mesh arm angle | bone-chain angle | delta |
|---|---|---|---|
| Left  | −46.4° | +44.8° | **+91.2°** |
| Right | −46.2° | +46.7° | **+92.9°** |

The X component was identical to three decimals (0.357 m) on both sides; only Z was mirrored. The arm
bone chain described an arm raised *upward* while the mesh's arm hung *downward*, so the chain sat
entirely **outside** the arm geometry. Marcus is authored in an **A-pose**; the rig rest pose had been
authored as if he were in a T-pose.

Because no joint was physically inside the arm, a distance-based skinner correctly bound the hand
geometry to whatever was genuinely nearest — the hips and torso. That is why hand and finger joints
reported zero vertices while the body looked superficially fine.

## 2. Correction of an earlier wrong conclusion

An earlier pass concluded "Marcus has no arms" from z-band width tables, and on that basis built an
arm-grafting pipeline that pulled arms from a CC0 base mesh.

**That was wrong.** The mesh always had arms. A render of the pristine asset
(`evidence/character/tpose_before.png`) shows a complete figure with both arms in an A-pose and hands
with visible fingers. Width alone cannot distinguish a down-angled arm from a flared coat. The graft
produced detached limb segments floating above the head
(`evidence/character/graft_attempt_REJECTED.png`) and has been **abandoned** — it was adding arms the
mesh already had. **Lesson recorded: render the asset before concluding geometry is missing.**

## 3. The fix — `tools/pipeline/repair_skinning.py`

1. **Measure** the mesh arm direction (mean of arm-region vertices) and the bone chain direction
   (shoulder → fingertip) independently, per side, and derive the delta angle.
2. **Rotate only the arm chain** — the arm root and *all* descendants (forearm, hand, every finger,
   thumb) — by `Matrix.Rotation(-delta, 4, "Y")` about the shoulder pivot. Spine, legs and head are
   untouched; the rest of the rig was already correct.
3. **Re-parent** the mesh to the armature so the new rest pose is authoritative.
4. **Rebind** by distance-to-bone-segment, top-4 influences, with nearest-bone-dominance so a clearly
   closest bone claims its vertices and only comparably-near bones blend.
5. **Hands**: a two-zone rule, because palm and digits fail in opposite ways. Palm vertices (nearest to
   the wrist segment) are bound rigidly to `Hand` — they must never follow a finger bone, which is what
   produced a splayed "starfish" hand earlier. Vertices clearly nearest a *finger* segment are weighted
   only among that hand's own finger bones plus `Hand`, excluding the long forearm and upper-arm bones
   whose bleeding influence caused the palm to drift onto the wrong joints.
6. **Pin** the 1,450 rigid skull props (sclera, iris, teeth, tongue, hair) to `Head`.
7. **Verify** per-joint vertex counts and exit non-zero if any hand joint is empty.
8. **Export** all 46 animation clips.

## 4. Results

Arm alignment, measured in the **shipped** file after a full GLB export → re-import round trip:

```
SKIN Left:  mesh arm -46.4 deg   bone arm -46.4 deg   delta  +0.0 deg
SKIN Right: mesh arm -46.2 deg   bone arm -46.2 deg   delta  +0.0 deg
```

| metric | before | after |
|---|---|---|
| arm-chain rest delta | +91.2° / +92.9° | **0.0° / 0.0°** |
| joints with weights | **20 / 52** | **28 / 52** |
| unweighted vertices | 0 | 0 |
| `LeftHand` verts | 0 | **3,569** |
| `LeftForeArm` verts | 0 | **4,055** |
| `LeftArm` verts | — | **4,686** |
| `LeftHandThumb1` verts | 0 | **117** |

### The arm was shredded in the source, and the repair consolidated it

This is the most important visual finding, and it inverts the earlier reading of the "blades".

Rendering the **pristine original** at a close hand view (`handBEFORE_shards.png`) shows the forearm
and hand as a mass of **thin flat shards** — disintegrated triangles, not a solid limb. The repaired
asset at the same camera (`handAFTER_solid.png`) shows a **continuous, solid forearm with a defined
hand and thumb**.

So the flat "blades" visible in earlier walk renders are **source geometry**, not a skinning artifact,
and the repair substantially improved them rather than causing them.

### Clip validation — all 46 clips, individually

`game/tests/clip_sweep.gd` plays every clip and measures what actually happens. It is frame-driven,
because `Skeleton3D` only refreshes its pose cache during a process frame — sampling in `_initialize()`
reads a stale pose and reports every clip as dead (an earlier version of this harness made exactly
that mistake).

It measures bone travel, and it also evaluates the **skinning equation on the CPU for 600 real
vertices per frame** (`p' = Σ wᵢ·(bone_global_pose·bind_pose)·p`) so that "the mesh deforms" is proven
rather than inferred — `get_aabb()` does not reflect GPU skinning and always reported zero.

```
CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite
```

Largest mesh displacement per clip, selected: `ual_Jump_Start` 1.176 m, `ual_Punch_Cross` 1.140 m,
`ual_Dance_Loop` 1.099 m, `ual_Pistol_Reload` 0.952 m, `ual_Roll` 0.931 m, `ual_Walk_Loop` 0.448 m,
`ual_Idle_Loop` 0.085 m. Zero NaNs; no root drift beyond threshold. The 4 "static poses"
(`ual_A_TPose`, `ual_Pistol_Aim_Down/Neutral/Up`) hold a single posture — they are legitimate aim and
reference poses, not broken animations.

Full per-clip table: `/tmp/clip_report.json` (regenerate with the command in §7).

## 5. What is still wrong — honest assessment

1. **Fingers do not articulate individually.** 24 finger joints are still empty. Measured cause: every
   finger bone sits **0.16–0.28 m** from the nearest vertex, and the source hand is a shell with
   degenerate, non-manifold finger geometry. The visible fingers in the source are flat ribbons; they
   do not enclose their bones and cannot be driven independently. This is a **modelling** problem — the
   hand needs to be reconstructed so fingers are real tubes around their joints. A weighting change
   cannot fix geometry that does not enclose the bone. Only 117 digit vertices are currently weighted
   to `Thumb1`; the rest of the hand is solid and follows the wrist correctly.
2. **Shoulder seams** remain visible where the rotating arm meets the static torso.
3. **Hand is oversized and slab-like** relative to the arm at this camera distance.
4. **Hair/crown** still reads as bare skin in some clips.

## 6. Consequence for the schedule

`P05.1` stays **FAIL**. Run 10's cinematic stages stay **BLOCKED** on Marcus — the character is now
usable for a body-level performance but not for hand close-ups or finger acting. The remaining work is
hand-topology reconstruction in Blender, which is a geometry task, not a rigging-parameter task.

## 7. Reproduction

```bash
. tools/blender/blender_env.sh
# measure only
"$BLENDER_PY" tools/pipeline/repair_skinning.py \
    --in game/assets/models/marcus_hero.glb --out /tmp/x.glb --measure-only
# full rebuild from the pristine source
"$BLENDER_PY" tools/pipeline/repair_skinning.py \
    --in /tmp/hero_pre_rigfix.glb --out game/assets/models/marcus_hero.glb
```

```bash
. tools/runtime/godot_env.sh
CLIP_ASSET=res://assets/models/marcus_hero.glb CLIP_OUT=/tmp/clip_report.json \
  "$GODOT_BIN" --headless --path game --script res://tests/clip_sweep.gd
```

Pristine pre-repair copy retained at `/tmp/hero_pre_rigfix.glb`.
