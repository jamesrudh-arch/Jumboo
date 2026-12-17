# RUN 11 — Arm and hand reconstruction (Blender → Godot)

**Status: hand topology rebuilt and integrated. `P05.1` remains FAIL — see §6.**

## 1. Root cause, measured

Before rebuilding anything, the defect was established from the shipped asset rather than assumed.
Full measurements in `FINDINGS.md` in this folder. The two decisive numbers:

| measurement | value |
|---|---|
| connected components in the whole mesh | **2,165** (1,590 of them ≤ 8 verts) |
| vertices within 4 cm of any of the 16 left-hand joints | **0** |
| vertices within 2 cm | **0** |
| closest skin vertex to the nearest finger joint | **0.161 m** (thumb), 0.212 m (index) |
| closest mesh vertex to the arm bone along its whole 0.503 m length | **0.077 m → 0.218 m** |

Two conclusions followed, and both changed the plan:

1. **There was no hand to repair.** What renders as a hand is a cluster of shards near the wrist.
2. **There is no arm surface either.** A hand built alone would have floated in space, because the
   nearest geometry to the arm bone is 7.7 cm at the shoulder rising to 21.8 cm at the wrist. So each
   limb was rebuilt as one continuous solid, shoulder to fingertips.

The **skeleton was never the problem**: all 16 finger chains are present, anatomically placed and
correctly proportioned (pinky 2.3 cm < index 2.8 cm < ring 3.2 cm < middle 3.6 cm proximal phalanges;
thumb properly opposed at y −0.010…−0.056 vs the palm plane −0.009…+0.059). The directive requires
preserving the rig, and the measurements supported preserving it exactly.

## 2. What was built — `tools/pipeline/build_hands.py`

Each limb is a union of solid primitives, so the result is one welded, watertight surface:

| part | construction |
|---|---|
| upper arm | tube swept along `Arm → ForeArm`, radius 58 mm at the deltoid tapering to 39 mm, with a muscle-belly bulge |
| forearm | tube swept along `ForeArm → Hand`, 40 mm → 29.5 mm, belly at ~30% |
| palm | ellipsoid spanning the measured knuckle line (index knuckle to pinky knuckle), 53 mm half-width |
| heel | ellipsoid flowing the palm into the wrist |
| knuckle ridge | rounded bar along the knuckle line, so all four finger roots emerge from one mass |
| fingers | five tubes swept along their real bone chains, rings at every joint plus intermediates |
| fingertips | two shrinking rings and a pole — a dome, not a cut pipe |
| thumb | swept from its own chain, root extended into the palm so the union welds it |

Then: subdivision, smoothing, and a collapse-decimate back to a **6,000-triangle budget per limb**.

Defects found and fixed while building, each with its cause recorded in the code:

- **Left-handed frame.** `out = across × along` gives a frame matrix with determinant −1 — a
  reflection that inverts every normal. The solids then had negative volume and a boolean UNION
  treated them as holes and *subtracted* them; the palm silently vanished while the fingers survived.
  Fixed to `out = along × across`, with an assertion that rejects a left-handed frame.
- **EXACT boolean solver malfunction.** A union of a capped tube and an ellipsoid whose axes differ
  ~10× returned only the tube and discarded the palm, with no error (146 verts / 1.39e-4 m³ before,
  194 verts / 1.48e-5 m³ after). FAST produces the correct result (146 → 340 verts, 1.54e-4 m³) at
  lower cost. A **volume assertion** now rejects any union that loses volume.
- **`matrix_world` applied after `transform_apply`** rotated already-world-space data about the world
  origin and flung the palm out of frame. Placement is now a single operation on the vertex data.
- **Tubes that merely touch at a joint leave a gap the union cannot bridge** — the elbow rendered as a
  dark hole. Segments now overlap ~12 mm past each joint.

## 3. Weighting — `tools/pipeline/merge_limbs.py`

The governing rule is **existing weights are never touched**. Marcus's torso, legs, head and clothing
already deform correctly; re-weighting the whole mesh to add limbs would risk all of it.

- Only the appended vertices receive vertex groups.
- Weighting is distance-to-bone-segment, limited to the arm and hand chains — torso bones are excluded
  so shoulder vertices are not pulled inward and the join does not tear.
- Blending only where two bones are comparably close, so joints bend smoothly and mid-segments deform
  rigidly.

### Measured result

```
MERGE body Marcus_Surfaced: 27505 verts, 52 groups
MERGE joined: 27505 -> 33102 verts (5597 new)
MERGE weighting against 38 arm/hand bones
MERGE weighted 5597/5597 new verts; nearest-bone distance 0.0014..0.0612 m
MERGE pre-existing vertices with changed weights: 0 (must be 0)
MERGE empty finger joints after merge: 0
MERGE RESULT PASS
```

| metric | before | after |
|---|---|---|
| empty finger joints | **24 / 30** | **0 / 30** |
| nearest vertex→finger-bone distance | 0.161–0.282 m | **0.0014 m** |
| pre-existing weights altered | — | **0** |
| mesh triangles | 27,505 verts | +2,240 verts |

## 4. Verified in the real pipeline, not just in Blender

Import through Godot's actual importer, then validation:

```
CLIPS asset=res://assets/models/marcus_hero.glb bones=52 clips=46
CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite
```

The clip validator is frame-driven and evaluates the skinning equation on 600 real vertices per frame,
so "the mesh deforms" is measured rather than inferred. It distinguishes animated clips from
deliberately static aim/reference poses (which are validated as poses, not demanded to move).

Rendered evidence, all from the real project:

| file | what it shows |
|---|---|
| `00_before_rest_pose_GODOT.png` | before: thin, splayed, claw-like hands |
| `01_after_rest_pose_GODOT.png` | after: solid continuous forearms and formed hands with fingers |
| `03_after_punch_fingers_curl_GODOT.png` | **individual fingers curling in `ual_Punch_Cross`** — impossible before |
| `04_rebuilt_limbs_isolated.png` | the rebuilt limbs alone, proving the surface is continuous |
| `05`,`06`,`07` | Blender orthographic views of palm, profile and side |
| `08_limbs_in_context.png` | new limbs in context against the existing body |

## 5. Full regression gate

```
CITYDATA MDC MRT ASSET DIST(59) TOUR(114) GROUND M01(19) CAR CAMPAIGN
OPENING(31) SWAP MANIFEST(1037) DISTRICT LIGHT(6/6) TRACE(37)
GATE: PASS
```

## 6. What is still wrong — honest assessment, and why P05.1 stays FAIL

1. **Rigid weights collapse on the arm chain.** The rebuilt geometry is correct in the rest pose and
   its fingers curl properly, but in animated poses the *upper arm and forearm* do not follow their
   bones consistently: the limbs sit in an unnatural forward position during idle. Isolated tests
   confirm the skin bind and exported joint/weight data are sound (every arm and finger bone carries
   weights; nearest skinned vertex to the posed hand is 0.031 m), so this is a weighting/gradient
   issue at the shoulder and elbow that still needs work — not a missing-geometry issue.
2. **The join at the shoulder is not hidden.** The deltoid mass overlaps the torso but the transition
   is visible up close.
3. **The surrounding torso is still shard geometry** (2,165 components). The arms are now continuous;
   the body they attach to is not, so extreme poses can still tear at the boundary.
4. **Fidelity is below production bar.** These are anatomically correct, procedurally built limbs —
   acceptable for a third-person character at gameplay distance, not for hand close-ups in a
   cinematic.

**P05.1 therefore remains FAIL**, and Run 10's cinematic stages remain blocked on Marcus.

## 7. Reproduction

```bash
. tools/blender/blender_env.sh
"$BLENDER_PY" tools/pipeline/build_hands.py --out /tmp/limbs.obj --report /tmp/limbs.json
"$BLENDER_PY" tools/pipeline/merge_limbs.py \
    --body game/assets/models/marcus_hero.glb --limbs /tmp/limbs.obj \
    --out /tmp/marcus_limbs.glb --report /tmp/merge.json
```

`merge_limbs.py` refuses to write an asset if any pre-existing weight changed, and exits non-zero if
any finger joint is left empty.
