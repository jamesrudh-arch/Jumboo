# The opening idents

![Both idents](previews/intro/opening-idents.png)

The first two beats of the approved order: **D'Youngs studio mark → LEVERAGE title.** Both
now exist as real geometry, rendered at the game's actual ratio.

---

## What was already there, and what I nearly did

Canon's inventory marks the D'Youngs mark as **UNVERIFIED** and says it needs rebuilding. It
did not. The mark, its `.blend`, its 1.47 MB GLB, its own sting and its builder script were
in git at `40ab057` the whole time, deleted by the clear-out at `4b6f9f4`. Recovered intact:

| File | What |
|---|---|
| `brand/studio/dyoungs_studio_ident.blend` | editable scene, volumetric D/Y, Inter lettering |
| `brand/studio/dyoungs_studio_mark_3d.glb` | 56,708 triangles, three mesh instances |
| `brand/studio/dyoungs_studio_sting.wav` | 635 KB, original synthesised sting |
| `tools/build_studio_ident_3d.py` | the builder, reproducible |

The typography is **3D geometry reading `D'YOUNGS GAMES`**, not a rasterised image. I
checked the source string before putting it on screen rather than assuming.

---

## The framing problem, which is the real finding

The mark is **3.62 × 4.29 m — portrait**, and the LEVERAGE lockup is a **portrait stack at
1.45 : 1**. Neither fits a 16 : 9 frame: the first renders with the D cropped, the second
with the outer letters sliced off. Both of my early attempts did exactly that.

That is not a nuisance. **The game is portrait mobile** — iPhone and Android, handheld
orientation, which `project.godot` already sets. So portrait is the correct ident format and
landscape was never right. Both images above are 1080 × 1920.

---

## Four rendering bugs worth recording

Every one produced a black or empty frame while every object reported correct bounds:

1. **Wrong axis.** The lockup lies in the XZ plane; looking along −Y sees its extrusion edge.
2. **`clip_end`.** The lockup is 7,510 units wide, so the camera sat 33,750 units away and
   the default 1,000-unit far clip cut the entire scene. Silent.
3. **`sensor_height`.** With `sensor_fit = AUTO`, a portrait image uses the sensor's
   *height*, which defaults to 24, not the 36 I assumed — every field-of-view calculation
   was wrong by a third.
4. **Inverse-square.** I placed lights relative to a normalised 10-unit copy of the object
   but left the *object* at its authored 7,510-unit scale, putting the lights 30,000 units
   away where an area light delivers nothing.

The lesson that cost the most time: **an empty frame is a measurement problem, not a look
problem.** Staring at settings does not fix it; printing the bounding box, the camera
distance and the clip range does.

---

## The title needs one more thing

The lockup renders, but its **four-second camera and light pass does not exist yet** — canon
calls for a move over the wordmark, and what is above is a single frame from a static camera.
That pass is animation, not render setup, and it is the next step in this beat.

The letters also read almost black here because they are `M_Ink` on an ink background: the
wordmark is meant to be lit *by* the pass, and a still with the pass at frame zero is
necessarily dark. The stage-1 renders on paper show the system correctly.

---

## What is now in the repo

| Path | What |
|---|---|
| `brand/studio/` | the mark, the GLB, the sting, the README |
| `tools/build_studio_ident_3d.py` | rebuilds the mark |
| `docs/previews/intro/opening-idents.png` | the sheet above |

**Next:** the LEVERAGE title pass in motion, then the cast standing behind the wordmark —
which needs more than one body, so it waits on the character work in stage H.
