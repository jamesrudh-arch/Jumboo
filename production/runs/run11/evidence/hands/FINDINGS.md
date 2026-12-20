# Hand defect — measured root cause (before any rebuild)

All numbers measured from `game/assets/models/marcus_hero.glb`
(sha256 `7fa4f6108613b215dc17…`), pristine pre-repair copy at `/tmp/hero_pre_rigfix.glb`.

## 1. The mesh is not a body surface, it is a debris field

| measurement | value |
|---|---|
| connected components in the whole mesh | **2,165** |
| components of <= 8 vertices | **1,590** |
| vertices in the largest single component | 789 (of 27,505 total) |

A deformable character needs its body to be one continuous surface, or at most a handful of shells.
This mesh is 2,165 separate pieces. That is the reason every skinning attempt over several sessions
produced tearing and streamers: **there is no continuous surface to keep continuous.** Weights cannot
hold together geometry that is not joined.

## 2. There is no hand geometry at all

Measured against the 16 left-hand joints (`mixamorig:LeftHand`, `Thumb1-3`, `Index1-3`, `Middle1-3`,
`Ring1-3`, `Pinky1-3`):

| search radius around any left-hand joint | vertices found |
|---|---|
| 2 cm | **0** |
| 4 cm | **0** |

The closest skin vertex to the nearest finger joint is 0.161 m (the thumb) and 0.212 m (the index).
The nearest *cloth* vertex is 0.212 m. There is nothing where a hand should be.

The visible "hand" shapes in renders are **shards that happen to be near the wrist**, not a hand. An
earlier render of the arm at close range shows them as thin flat ribbons, which is consistent: the arm
tube is assembled from 62 small components, several of which are flat planes (one is 0.153 x 0.029 x
0.175 m — 29 mm thick).

## 3. The skeleton, by contrast, is good

Every finger chain is present, anatomically placed, and correctly proportioned:

```
LeftHand         head (+0.529, +0.015, +1.096)
LeftHandThumb1   (+0.554,-0.010,+1.063) -> Thumb2 -> Thumb3   3.3 / 3.9 / 3.9 cm
LeftHandIndex1   (+0.602,-0.009,+1.010) -> Index2 -> Index3   2.8 / 2.5 / 2.5 cm
LeftHandMiddle1  (+0.604,+0.019,+1.015) -> Middle2 -> Middle3 3.6 / 3.0 / 3.0 cm
LeftHandRing1    (+0.600,+0.040,+1.020) -> Ring2 -> Ring3     3.2 / 2.7 / 2.7 cm
LeftHandPinky1   (+0.589,+0.059,+1.024) -> Pinky2 -> Pinky3   2.3 / 1.7 / 1.7 cm
```

The palm plane spans roughly y = -0.009 (index) to +0.059 (pinky); the **thumb is offset forward to
y = -0.010..-0.056**, which is correct opposition. Finger lengths decrease pinky < index < ring <
middle, which is correct. Hand length wrist-to-middle-tip is 20.6 cm, normal for a 1.78 m figure.

**Conclusion: the rig is usable and must be preserved (as the directive requires). The defect is
entirely in the geometry.**

## 4. What the rebuild must therefore do

1. Build a hand that actually encloses those 16 joints, with a palm and five separate fingers.
2. Join it to the arm with a continuous wrist, so the "hand" is not a floating prop.
3. Give the fingers ring topology and bone-aligned loops so they bend without collapsing.
4. Weight it so each segment follows its own bone, and the palm follows `Hand`.

Arms beyond the hand are addressed separately; they are shattered but they are not what this stage's
acceptance turns on, and replacing them wholesale would discard the silhouette that currently reads
correctly at gameplay distance.

---

## ADDENDUM — the arms were missing too (measured, not assumed)

The plan above treated the hand as the defect. Before building, the arm was measured the same way.

Sweeping the bone segments from shoulder to wrist (shoulder `(0.182,-0.003,1.46)`,
wrist `(0.529,0.015,1.096)`, **0.503 m total**) and asking how far the nearest mesh vertex is from the
axis:

| position along arm | nearest vertex |
|---|---|
| shoulder end | 0.077 m |
| mid upper arm | ~0.13 m |
| wrist end | **0.218 m** |

A real arm surface sits about 0.04 m from its own bone. Every segment between shoulder and wrist
returned **0 vertices within 0.05 m** of the bone. So there is no arm surface at all — and a hand
built on its own would have floated 20 cm off the wrist.

That measurement changed the scope: each limb is now rebuilt **shoulder → fingertips as a single
continuous solid**, so the hand has something to attach to. See `RUN11_HAND_RECONSTRUCTION.md` in
`production/acceptance-reports/` for the build, the weighting guarantees and the verification.
