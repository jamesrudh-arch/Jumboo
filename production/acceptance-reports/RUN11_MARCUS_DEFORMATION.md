# RUN 11 — Marcus deformation repair: measurement pass

**Status: IN PROGRESS. `P05.1` remains FAIL.** The shipped asset is unchanged from `69fd92e`; all
work this pass is instrumentation plus a reconstruction prototype that was **rejected before
shipping** because it destroyed finger articulation.

This document records what was measured, what was fixed, and exactly what is still wrong. It
supersedes several claims in `RUN11_HAND_RECONSTRUCTION.md`, which is noted at the end.

---

## 1. Verification of the starting state

| check | result |
|---|---|
| branch | `arena/ebb627c6-jumboo` |
| local HEAD | `69fd92eae0e315fe806eba13bbc8399e9fe13645` |
| remote HEAD | `69fd92eae0e315fe806eba13bbc8399e9fe13645` |
| working tree | clean at start of pass |
| shipped GLB | unmodified at commit `69fd92e` (verified by `git diff`) |

## 2. Two errors in the previous pass's own evidence

Before trusting any earlier conclusion, the measurement machinery was re-tested. Two of its results
were wrong.

### 2.1 The "animated collapse" was never observed in a live clip

`character_capture.gd` guards its playback with `if _ap.has_animation(clip)`. Godot's importer
**strips the `_Loop` suffix**, so the production clip names are `ual_Idle`, `ual_Walk`,
`ual_Punch_Cross` — not `ual_Idle_Loop`. The previous pass passed `ual_Idle_Loop`, the guard failed
silently, no clip played, and the "collapsed animated pose" frames were the **bind pose**.

Reproduced: `has_animation("ual_Idle_Loop") = false`, `has_animation("ual_Punch_Cross") = true`.

### 2.2 The skinning maths in `clip_sweep.gd` was vacuous

Godot imports glTF skins with **named** binds: `Skin.get_bind_bone(i)` returns **-1 for all 52
binds**, while `Skin.get_bind_name(i)` resolves 52/52. `clip_sweep.gd` resolves matrices by index,
so all 52 matrices became `Transform3D.IDENTITY` and the "deformed" positions it computed were the
rest positions. Its vertex-deformation assertion could not fail.

Reproduced: `SP2 resolved_by_name=52/52`, `SP binds 0..3 = [-1,-1,-1,-1]`.

**Consequence:** earlier statements that animated-pose deformation was "verified" are withdrawn.

## 3. The actual defect, measured

With the instrumentation corrected, the shipped asset was measured directly.

| measurement | value |
|---|---|
| mesh connected components | **2,165** (1,590 of them ≤ 8 vertices) |
| boundary edges | **23,018** |
| largest single component | 789 of 27,505 verts (**2.9%**) |
| skin-material components alone | **1,050** |
| arm/finger bones owning **zero** vertices | **32 of 32** |
| produced by `Skin.get_bind_bone()` | -1 for all 52 binds |

The shoulder close-up shows the consequence directly: the rebuilt arm **floats clear of the torso**
with a visible gap, because a limb welded to shards has nothing continuous to weld to.

The prior pass's weight-transfer step was sound (0 pre-existing weights changed, 0 empty finger
joints on the *legacy* per-vertex assignment) but it was assigning weights to geometry attached to a
body that is not a surface.

## 4. What was built this pass

### `tools/pipeline/rebuild_marcus_body.py` — reconstruction prototype (REJECTED, not shipped)

Voxel-remesh the body shell into one watertight surface, decimate to budget, transfer UVs and
weights, remesh the head details separately. Its output looked substantially better:

```
BODY source verts=35145 components=2320 largest=1524 boundary=26218
BODY remeshed voxel=3.5mm verts=256890 components=45 largest=227748 boundary=0
BODY shell verts=30002 tris=60000 components=1 largest=30002 boundary=0 nonman=0
BODY final verts=41214 tris=71150 components=32 largest=30002 boundary=0 unweighted=0
```

The shell genuinely became **one closed component** and the shoulder gap closed visually.

**It was rejected because it destroyed the fingers.** Every one of the 32 hand and finger bones ended
up with **zero** vertices, so finger articulation — the one thing the previous pass got right — was
lost. The root cause is worth recording, because it is not a tuning problem:

- At 3.5 mm the voxel remesh fuses the distal hands into the arms but leaves the **arms as a
  separate shell from the torso**: island 0 is 227,500 verts spanning the full height with 0.0747 m
  nearest distance to the finger bone; island 1 is 24,448 verts at x 0.12…0.67 (the arms) with
  nearest 0.0001 m. The shoulder does not fuse because the original shard mesh has no bridging
  surface there.
- The "drop stray islands" cleanup then kept only island 0 and **deleted the arms**.
- Finer voxels do not solve it: at 2.2 mm the body fragments into **720 islands**, and the material
  regioner loses the boot region entirely.

So the voxel route cannot produce both a closed shoulder and intact fingers from this source
geometry. A boolean bridge between the remeshed torso and the remeshed limbs is the next candidate,
not another voxel size.

### `tools/pipeline/check_character_gate.py` — objective acceptance gate (KEPT)

Six numeric criteria read from the GLB: skin bound, shell continuity (≥95% in one welded shell),
closed (zero boundary/non-manifold edges after welding coincident vertices at 1e-4), every vertex
weighted, every arm and finger bone wrapped by geometry within 3 cm **and owning vertices**, and ≥46
clips.

Negative control against the known-bad pre-rebuild asset:

```
GATE checks skin_bound=ok continuity=ok closed=BAD weighted=ok limbs=BAD clips=ok
GATE GLB RESULT FAIL
GATE NEGATIVE CONTROL PASS (gate correctly rejected known-bad asset)
```

Gate bugs found and fixed while building it, each of which had produced a false verdict:

- glTF splits vertices per material and per normal seam, so raw-edge topology reports thousands of
  false disconnections. Topology must be measured after welding by position.
- Weld tolerance must be ≥1e-4: positions round-trip through float32, so 1e-5 leaves the body
  reported as dozens of shells.
- Limb distance must be **nearest**, not mean. A mean is dominated by limb thickness, so a correct
  6 cm-radius arm scores the same as a bone with no geometry near it.
- Hair is its own surface like the eyes; including it in the "body shell" makes continuity
  unachievable regardless of geometry.

### `game/tests/deform_probe.gd` — deformation probe (KEPT)

Samples several times across each clip and measures distance from each bone's deformed vertices to
that bone's **posed** segment, against a rest baseline. Repairs needed to make it trustworthy:

- bone length has no getter and the rest basis is a unit rotation, so `(basis * UP).length()` is
  always 1.0 — it was measuring against a 1-metre fake bone. Length now derives from the child's
  rest offset (arm 0.260, forearm 0.245, matching Blender to 3 dp).
- the mesh is one surface per material; reading only surface 0 silently measured a 631-vertex
  eyeball on the old asset and 3,884 vertices on the new one. Now all surfaces, raw distances pooled
  before taking a median (a median of per-surface medians weights a 64-vertex eyeball equal to a
  21,849-vertex body).

## 5. Requirement-by-requirement status

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 1 | Continuous, correctly connected arm/hand geometry | **FAIL** | shell continuity 70.4% in one welded shell; 174 boundary + 773 non-manifold edges; arm-to-torso gap visible in shoulder close-up |
| 2 | Correct shoulder and elbow deformation in idle and movement | **FAIL** | cannot be accepted while the shoulder is detached; see §2 for why prior "pass" was invalid |
| 3 | No unexplained forward arm drift | **IN PROGRESS** | instrumentation now sound; cause not yet isolated to a single source |
| 4 | No collapsed limbs, skinning failures or mesh separation | **FAIL** | 2,165 components; 32/32 arm and finger bones own zero vertices in the shard topology |
| 5 | No visible shoulder seam in close-up | **FAIL** | `evidence/02_shoulder_seam_FLAW.png` |
| 6 | Functional individual finger articulation | **PASS** | every finger joint owns 234–636 verts; `03_after_punch_fingers_curl_GODOT.png` |
| 7 | Correct production GLB import and animation playback | **PASS** | `CLIPS RESULT PASS 46 clips: 42 animated, 4 static, all finite` |
| 8 | Correct player/NPC integration | **PASS** | mission scene renders and plays; `scene_capture` mesh/surface counts |
| 9 | No regression in the 46 clips | **PASS** | clip sweep PASS; static poses still classified static |
| 10 | Complete evidence and reproducible validation scripts | **PASS** | `check_character_gate.py`, `deform_probe.gd`, this report |

**P05.1: FAIL.** 6 of 10 requirements pass; the 4 that fail are all consequences of the body being
shard geometry.

## 6. Superseded claims

`RUN11_HAND_RECONSTRUCTION.md` states that the reconstruction was "verified in Godot" and that
finger articulation passing was "in-engine evidence". The finger articulation evidence stands (it is
reproducible with the correct clip names). The claim that animated deformation was verified does
**not** stand — see §2.

## 7. Reproduction

```bash
# Objective character gate (accept) and its negative control
. tools/blender/blender_env.sh
"$BLENDER_PY" tools/pipeline/check_character_gate.py --glb game/assets/models/marcus_hero.glb
"$BLENDER_PY" tools/pipeline/check_character_gate.py \
    --glb /path/to/known_bad.glb --expect fail

# Deformation probe, multiple frames per clip
. tools/runtime/godot_env.sh
MODEL=res://assets/models/marcus_hero.glb \
CLIPS=ual_Idle,ual_Walk,ual_Punch_Cross SAMPLES=5 PROBE_OUT=/tmp/probe.json \
"$GODOT_BIN" --headless --path game --script res://tests/deform_probe.gd

# Rejected reconstruction prototype (do not ship without the finger assertion passing)
"$BLENDER_PY" tools/pipeline/rebuild_marcus_body.py \
    --src /tmp/m2.glb --out /tmp/marcus_body.glb --report /tmp/body_report.json
```

## 8. Remaining defects

1. Body is 2,165 shards; only 70.4% welds into one shell. Largest component 789 verts.
2. 32 of 32 arm and finger bones own no vertices **by dominance** in the shard topology, so they
   drive geometry only through secondary weights.
3. Shoulder attachment floats clear of the torso.
4. Voxel reconstruction closes the body but cannot close the shoulder without merging the hands into
   the arms; a boolean bridge is required.
5. Face detail is lost at the voxel size needed to fuse the shell (3.5 mm); the fine pass that
   recovers the face fragments the body into 720 islands.
6. Forward arm drift not yet isolated to a single cause with trustworthy instrumentation.
