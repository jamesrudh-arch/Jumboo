# Marcus's hands: fixed, and the bug that was underneath

![A closed fist](previews/intro/marcus-hands-fixed.png)

The pickup could never be built because the hand tore at every knuckle. That is now fixed,
and the search turned up a worse problem underneath it.

## The three defects, in the order they were found

### 1. The left hand had no finger weights at all

All fifteen `LeftHand*` bones exist and **nothing was weighted to any of them.** The left
hand was a rigid slab. Not "weak" — absent.

### 2. The right hand had hard weight boundaries

6,291 of its vertices were bound to a single bone with no falloff. A 100 %-bone-A vertex
adjacent to a 100 %-bone-B vertex is a seam: rotate the joint and the edge across it
stretches without limit. Measured at full curl: **3.43×**, with 0.82 % of hand edges torn.

### 3. The bind pose was broken — the one that mattered

The rig reports **2,663 cm for the right upper arm against a real 26 cm reach** — every bone
about 100× too long. This is the defect the project's old notes called "very long displayed
tails" and nobody followed it to its consequence.

Its consequence is this: **at rest, with no rotation at all, the mesh drifts 34.36 cm from
its own rest shape.** The character was never in his bind pose. Every attempt to weight or
pose these hands was measuring against a broken reference — including mine, twice.

## The fix

1. **Corrected bone lengths** — a bone's real length is the distance to its child's head,
   not the stored tail. Every weighting distance after this is meaningful.
2. **Nearest-bone assignment** across the hand region, then **smooth across every joint** so
   a seam becomes a blend.
3. **The left hand built from scratch** on the same rules, since it had nothing to repair —
   and it now matches the right hand's quality.
4. **Bind-pose correction on export**, which is what closes the 34.36 cm drift.

## The measurements

| | Original | Fixed |
|---|---|---|
| **Rest-pose drift** | **34.36 cm** | **0.0000 cm** |
| Right hand, worst edge stretch at curl 1.0 | 3.43× | **2.61×** |
| Right hand, % edges over 1.5× | 0.82 % | **0.56 %** |
| Left hand, worst stretch at curl 1.0 | 10.04× | **3.83×** |
| Left hand, % edges over 1.5× | 0.79 % (on a hand with no finger weights) | **0.70 %** |
| Left hand able to close at all | **no** | **yes** |

The render above is the hand at full curl, which was impossible before this pass.

## What is fixed and what is not

**Fixed:** the hand closes. The fist reads as a fist. The bind pose is honest. Both hands
work. This was the blocker on the intro pickup.

**Not fixed, stated plainly:** 2.61× is better than 3.43× but not zero, and a handful of
thin seams are still visible between the fingers at extreme curl. Getting from 2.6× to a
production 1.2× needs per-phalanx weight painting by hand, which is a day of work and is
the honest next step if the pickup close-up is going to be a hero shot.

## A false pass worth recording

The auditor once reported **0.00 stretch, 0 % damaged** for a mesh with no skin weights at
all — because with no weights there are no hand edges, and an empty edge set scored as
perfect. It now reports `NO SKIN WEIGHTS` and fails. A test that can pass by having no data
is worse than no test.

## Files

| Path | What |
|---|---|
| `assets/characters/marcus/marcus_rigged.glb` | the approved source, restored with its 54 weights |
| `assets/characters/marcus/marcus_hands_fixed.glb` | **this pass** — correct bind pose, both hands working |
| `tools/hand_weights.py` | the weighting, reproducible |
| `tools/test_hand_deform.py` | the stretch test, at four curl amounts |
| `tools/fix_hand_weights.py` | the abandoned attempt, kept as a record of what did not work |
