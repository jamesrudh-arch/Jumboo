# Evidence

Frames from the real game, booted through `main.tscn` by `tools/godot_web/run.mjs`, and
looked at. These are committed so the claims in the docs can be checked rather than taken
on trust.

Every image here is the engine reading its own framebuffer at 640×360 — not a screenshot of
a web page, and not a render of a showcase scene. That distinction matters: the showcases
all looked fine while the game itself was unplayable to look at.

---

## `street/` — the surface and lighting fixes, in order

Each frame is one round of work. The faults are labelled because most of them were
diagnosed wrongly at least once, and the wrong diagnosis is instructive.

| Frame | What it shows |
|---|---|
| `01-first-frame-capture-worked.png` | First successful capture after the wall-clock gate fix. Mid-camera-settle, so a wall and a wedge of pavement — which looks worse than no frame, and is why the capture now settles 30 s first. |
| `02-grey-sky-slabs-gone.png` | The opaque grey squares are gone. Those were the 220 untextured star quads, **not** the clouds, as the notes had claimed for several rounds. Sky now reads as a gradient. |
| `03-windows-still-cream.png` | Lit windows as flat cream panels. Albedo was the colour of the light behind the glass, so by day every window was a white slab in a dark wall. |
| `04-daylight-rebalanced.png` | Ambient raised to fill shadows, sun dropped to 0.95. The hard black wedge across the road softens. |
| `05-double-light-fixed.png` | Sun plus ambient was ~2× total, putting a 0.43-albedo slab out at 220/255. This is the frame after the arithmetic fix — the white lot is still slightly hot. |
| `06-pavement-tinted.png` | Pavement map tinted `#b9b6ae` rather than pure white. Stone rather than paper. |
| `07-lane-frontages-textured.png` | The lane's frontage walls get real brick and concrete maps instead of flat tan. |
| `08-final-cream-slab-gone.png` | The last flat surface — the garden and boundary walls beside the pavement — textured. |

The recurring lesson: several of these were exposure and albedo arithmetic, not missing art.
A "missing texture" was twice a material lit to 220/255.

---

## `boot/` — the real boot, no `--skip`

Taken 2026-11-27, after being asked whether everything had been run end to end. It had not:
every earlier verification had bypassed the opening.

`boot-frame-00` through `boot-frame-20` walk the opening scene into the street. The opening
renders, the character in it looks like a person, and the transition to the street works.

`boot-frame-05` onwards is where the defect below becomes visible.

---

## `animation/` — the frozen cast

| Frame | What it shows |
|---|---|
| `01-bind-pose-crop.png` | The player at close range. Arms held out at 45°, legs straight: the bind pose, not an idle stance. |
| `02-bind-pose-later-frame.png` | The same pose several seconds later. Identical — the clip is not being applied. |
| `03-after-bonemap-fix-still-frozen.png` | After correcting `_bone_map`. Still frozen. The mapping bug was real and is fixed; it was not the whole fault. |

Measured, not guessed: the rest pose puts the arms at `(+0.50, −0.84, −0.21)` and the `idle`
clip puts them at `(−0.53, −0.64, −0.55)`. The render matches the rest pose. `seek(0)` then
`seek(1.2)` changes `get_bone_pose_rotation` by exactly zero, so the mixer computes nothing.

Full diagnosis in `docs/THE_DETAIL_STANDARD.md`.

---

## Reproducing

```
node tools/package_godot.mjs
node tools/godot_web/run.mjs 300000 /tmp/run --skip --w 640 --h 360   # street
node tools/godot_web/run.mjs 320000 /tmp/boot            --w 640 --h 360   # real boot
```

The capture surface is clamped to 640 px wide in the harness: larger surfaces read back too
slowly on the software rasteriser to land inside a run, and produce a clean log with zero
frames — which reads exactly like a broken build.
