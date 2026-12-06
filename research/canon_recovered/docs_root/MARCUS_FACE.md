# Marcus's face rig

![Six expressions](previews/intro/marcus-face-rig.png)

The approved source has **no face bones and no shape keys**. That is the real reason there
has never been lip sync in this project: there was nothing to drive. This is the first face
rig.

---

## How the landmarks were found

Not guessed. Every landmark was measured by **ray-casting the actual surface**: a ray fired
from in front of the face travelling +Y hits the frontmost point at that height. Sweeping
height and width gives the profile.

| Landmark | Position (m) |
|---|---|
| nose tip | `(0.000, −0.0993, 1.620)` |
| mouth | `(0.000, −0.0820, 1.570)` |
| eye centre | `(±0.030, −0.0450, 1.730)` |
| brow | `(±0.030, −0.0600, 1.772)` |
| chin | `(0.000, −0.0620, 1.505)` |
| cheek | `(±0.048, −0.0560, 1.640)` |

## The twelve bones

`Jaw`, `JawTip`, `LipLower`, `LipUpper`, `LipCornerL/R`, `BrowL/R`, `LidL/R`, `CheekL/R` —
parented into the existing `Head`, deforming only. No shape keys, because a GLB with bones
imports into Godot cleanly and a shape-key rig would have to be rebuilt per export.

---

## Three bugs found by measuring, not by looking

The first render *looked* like it worked. It did not. Measurement caught all three.

### 1. The jaw hinge was in the wrong place

The first hinge sat **2.6 cm above the chin**, giving a 2.6 cm lever arm. The whole face
moved **1 cm** — which renders as a faint wobble, not a mouth opening. A real
temporomandibular joint sits about **15 cm** from the chin, in front of the ear. Moved
there, the same 11° gives 2.74 cm of chin travel.

### 2. The chin was half-owned by the head

Even with a correct hinge, the jaw only moved the chin half as far as it rotated, because
every chin vertex kept ~50 % of its original `Head` weight. Adding weights is not enough —
the region has to be rebuilt.

### 3. Rebuilding created a seam, which tore the throat open

Clearing the region and authoring fresh weights produced a hard boundary: the jaw's
influence stopped dead at the edge, and the neck stretched **18×**, opening the throat. The
fix is a **soft mask** — jaw influence fades to zero across the jaw line and the ears, and
whatever owned the vertex before reclaims the remainder. Same lesson as the hands: no step,
only falloff.

---

## The measurements

Maximum displacement, centimetres, against rest:

| Expression | Jaw | Lip | Brow | Lid |
|---|---:|---:|---:|---:|
| **jaw open** (11°) | **2.49** | **2.38** | 0.00 | 0.00 |
| mouth wide | 1.36 | 1.31 | 0.00 | 0.00 |
| brow raised | 0.00 | 0.00 | **0.83** | 0.53 |
| blink | 0.00 | 0.00 | 1.05 | **2.05** |
| smile | 0.44 | 0.15 | 0.00 | 0.00 |

A human jaw opening 11° drops the chin about 2.5 cm. **The rig now matches the anatomy**,
where the first attempt moved everything by one centimetre.

Throat integrity, measured on 103,604 neck and jaw edges:

| | Worst stretch | Edges over 1.5× | Damaged |
|---|---:|---:|---:|
| jaw wide open (11°) | 18.0× | 509 | 0.49 % |
| **typical speech (5°)** | **8.58×** | 91 | **0.09 %** |

---

## What this is, and is not

**Is:** the first rig that can open a mouth, move a brow, close an eyelid and shape a smile.
Roughly anatomy-correct jaw travel. Enough to drive approximate speech, which is exactly the
level the approved audio preview already needs.

**Is not:** production facial animation. Three honest limits:

1. **Still 8.6× stretch at ordinary speech rotation.** Not visible in a mid-shot; visible in
   a 90 cm close-up as a thin red line at the throat.
2. **No visemes.** This moves the jaw and the lips as *regions*. It has no phoneme shapes,
   so it cannot distinguish "P" from "O". Real lip sync needs either shape keys or a
   dedicated facial capture rig.
3. **The smile is nearly invisible** at 0.44 cm. The corner bones barely move the surface.

## The honest next step

Per-phalanx hands and per-feature face weights both want the same thing: **hand weight
painting**, which cannot be done blind in a headless environment. That is genuinely a
Blender-editor job, and it is the one place in this pipeline where a human sitting at the
mesh does a day's work faster than the automation.

Everything up to and including *this* rig is what makes the pickup and the call shootable in
a mid-shot. A hero close-up of Marcus's face wants that painting pass first.

## Files

| Path | What |
|---|---|
| `assets/characters/marcus/marcus_faced.glb` | **this pass** — 12 face bones, blended neck |
| `tools/face_rig.py` | the rig and the weights, reproducible |
| `docs/previews/intro/marcus-face-rig.png` | the six-expression sheet above |
