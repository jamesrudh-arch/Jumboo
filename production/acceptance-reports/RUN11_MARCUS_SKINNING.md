# RUN 11 — Marcus rig repair: arm-chain rest rotation + rebind

**Status: PARTIAL PASS — major defect fixed, finger-level articulation still OPEN.**
Marcus is **not yet cleared**. `P05.1` remains **FAIL**.

## 1. Root cause (confirmed by measurement)

The skeleton and the mesh disagreed about where the arms point.

| side | mesh arm angle | bone-chain angle | delta |
|---|---|---|---|
| Left  | −46.4° | +44.8° | **+91.2°** |
| Right | −46.2° | +46.7° | **+92.9°** |

The X component was identical to three decimals (0.357 m) on both sides; only Z was mirrored.
So the arm bone chain described an arm raised *upward* while the mesh's arm hung *downward* — the
chain sat **outside** the arm geometry. Marcus is authored in an **A-pose**, not a T-pose; the rig
rest pose had been authored as if he were in a T-pose.

Because no joint was physically inside the arm, a distance-based skinner correctly bound the hand
geometry to whatever was genuinely nearest — the hips and torso. That is why hand and finger joints
reported **zero** vertices while the body looked superficially fine.

This also corrects an earlier wrong conclusion: the mesh was **never** armless. A render of the asset
(`evidence/character/tpose_before.png`) shows a complete figure with both arms in an A-pose and hands
with visible fingers. Width-only measurements could not distinguish a down-angled arm from a flared
coat, and an "add arms from a base mesh" graft was pursued on that mistaken basis. The graft produced
detached limb segments floating above the head (`evidence/character/graft_attempt_REJECTED.png`) and
has been **abandoned** — the mesh already contained the arms it was being given.

## 2. The fix — `tools/pipeline/repair_skinning.py`

1. **Measure** the mesh arm direction (mean of skin-weighted vertices in the arm region) and the bone
   chain direction (shoulder → fingertip) independently, per side, and derive the delta angle.
2. **Rotate only the arm chain** — the arm root and *all* descendants (forearm, hand, every finger,
   thumb) — by `Matrix.Rotation(-delta, 4, "Y")` about the shoulder pivot. The spine, legs and head are
   untouched; the rest of the rig was already correct.
3. **Re-parent** the mesh to the armature so the new rest pose is authoritative.
4. **Rebind** by distance-to-bone-segment, top-4 influences, with a nearest-bone-dominance rule so a
   clearly-closest bone claims its vertices outright and only comparably-near bones blend.
5. **Pin** the 1,450 rigid skull props (sclera, iris, teeth, tongue, hair) to `Head` so face parts never
   shear.
6. **Verify** per-joint vertex counts and **exit non-zero** if any hand joint is empty.
7. **Export** all 46 animation clips.

## 3. Results

Arm alignment, measured in the **shipped** file after a full GLB export → re-import round trip:

```
SKIN Left:  mesh arm -46.4 deg   bone arm -46.4 deg   delta  +0.0 deg
SKIN Right: mesh arm -46.2 deg   bone arm -46.2 deg   delta  +0.0 deg
```

| metric | before | after |
|---|---|---|
| arm-chain rest delta | +91.2° / +92.9° | **0.0° / 0.0°** |
| joints with weights | **20 / 52** | **34 / 52** |
| empty joints | 32 | **18** |
| unweighted vertices | 0 | 0 |
| `LeftHand` verts | 0 | **199** |
| `LeftForeArm` verts | 0 | **814** |
| `LeftArm` verts | — | **1,257** |
| `LeftHandIndex1` verts | 0 | **2,532** |
| `LeftHandThumb1` verts | 0 | **3,363** |

Visually (`evidence/character/idle_after_skin_repair.png`, `evidence/character/hand_after_skin_repair.png`):
the hands are now **attached to the arms and hold a correct hand shape under animation**, with a
continuous wrist and forearm. Previously the hands rendered as detached streamers. This is a real,
rendered, in-engine improvement — not a numerical claim.

## 4. What is still wrong — honest assessment

These defects are visible and are **not** cleared:

1. **Fingers do not articulate individually.** The 18 remaining empty joints are the middle, ring and
   pinky bones (and `RightHandMiddle1`). Measured reason: every finger bone sits **0.17–0.26 m** from
   the nearest vertex. The source hand geometry is a smooth mitten-like volume with no inter-finger
   separation, so there is no geometry for those joints to claim. This is a **limitation of the source
   mesh's hand topology**, not of the solver — a weighting change cannot create fingers that the
   geometry does not have. The assigned counts on `Index1`/`Thumb1` are the palm body being claimed by
   the nearest finger bone, which is why they are large.
2. **Shoulder seams.** The sleeve/arm junction shows a visible discontinuity where the rotating arm
   meets the static torso (`idle_after_skin_repair.png`, both shoulders).
3. **The head appears bald/detached at the crown** in the idle render and the material reads as skin
   rather than hair — the hair prop may be pinned but not correctly textured or positioned.

## 5. Consequence for the schedule

`P05.1` (Marcus production-ready) stays **FAIL**. Run 10's cinematic stages stay **BLOCKED** on Marcus.
The remaining work is hand topology reconstruction and shoulder-blend repair, which is a geometry task
in Blender, not a rigging-parameter task.

## 6. Reproduction

```bash
. tools/blender/blender_env.sh
"$BLENDER_PY" tools/pipeline/repair_skinning.py \
    --in game/assets/models/marcus_hero.glb --out /tmp/hero_skin.glb --measure-only
```

Full rebuild from the pristine source:

```bash
"$BLENDER_PY" tools/pipeline/repair_skinning.py \
    --in /tmp/hero_pre_rigfix.glb --out game/assets/models/marcus_hero.glb
```

Pristine pre-repair copy retained at `/tmp/hero_pre_rigfix.glb`.
