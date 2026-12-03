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

---

## `driving/` — the car, actually driven

Taken 2026-11-27, after being asked why the frames only ever showed the spawn point. They
did: every previous capture was a camera parked at spawn with the character standing still.

`enter_vehicle` was not a thing until this run. The street had cars, but they were
`StaticBody3D` scenery — a body mesh with a collision box — and the player had no way in. So
there was nothing to photograph, which is why the answer to "show me the car" had to be a
feature first and a screenshot second.

| Frame | What it shows |
|---|---|
| `01-walk-up-to-car.png` | The car kerbside at the checkpoint, inside the interact radius |
| `02-seated-pull-away.png` | Marcus gone from the road, chase camera behind the roofline |
| `03-driving-street.png` | Moving under throttle, road markings passing |
| `04-driving-on.png` | Further down the avenue, having held it |
| `05-turning.png` | Steering, with the body leaning on its suspension |
| `06-stepped-out.png` | Back on foot, the car left where it was parked |
| `07-city-from-above.png` | The whole block from `--overview`: rooflines, wires, birds, the street |

The car is a `VehicleBody3D` with four raycast wheels and real sedan numbers — 1500 kg,
2.7 m wheelbase, 1.55 m track — hung with the same `city/vehicle.gd` art the parked cars
use, so it is not a different car from the ones beside it.

Geometry is unforgiving here: a `VehicleBody3D` whose centre of mass sits where the body
suggests will roll onto two wheels at the first bend. The mass sits 22 cm below the origin
for that reason.

### What is not shown, and why

**The mission and the pause menu.** Both exist; neither could be driven from a script in this
environment, and neither is faked here.

The mission needs the player walked to a marker several streets away, and the tour's
synthesised `W` presses through a body that then has to navigate past parked cars, kerbs and a
roadworks barrier. The pause menu is opened from an `is_action_pressed("ui_cancel")` check,
and synthetic events — both `InputEventKey` and `InputEventAction` — do not reach it, because
in a headless browser nothing holds focus to deliver them. A real tap opens it: the opening's
own "tap to skip" is handled in `_input` for exactly the opposite reason.

They were attempted for several runs each and are honest gaps, not passes.

---

## `menu/` — the pause menu, on a phone

| Frame | What it shows |
|---|---|
| `00-unpaused-before.png` | The street with the game running |
| `01-pause-menu-open.png` | PAUSED, with RESUME / MISSION / CONTROLS / QUIT, dimmed world behind |

There was no way to open this on a phone. Escape is the only key that opens it and a phone
has no Escape — so the game shipped with a pause menu a phone user could never reach. It now
has a button, and the same button closes it.

### Why it took so long to photograph

Three separate faults, each of which alone made the menu look broken:

1. **The capture node stopped when the game paused.** `viewport_capture.gd` ran on `_process`,
   which a paused tree skips, so a paused run wrote no frames at all. Every "the menu never
   appears" conclusion in this session was drawn from runs that had stopped taking pictures.
   It is `PROCESS_MODE_ALWAYS` now.
2. **The menu button could open but not close.** `open_menu` returned early if a menu already
   existed, so on a phone the menu was a one-way door.
3. **A synthesised touch never reached a button.** The touch layer's own `_input` claims a tap
   on the look area before any button's rect is consulted, so a scripted tap on the menu icon
   was consumed by the camera. A real finger goes through the GUI first; a synthesised event
   does not. The tour now calls the same handler the tap would reach.

---

## `city/` — the city from outside the player's shoulder

| Frame | What it shows |
|---|---|
| `01-above-the-street.png` | The block from above: rooflines, wires, birds, the red car on the road |
| `02-across-the-roofs.png` | Along the avenue, roofs and chimneys receding |
| `03-overview-camera.png` | The `--overview` diagnostic camera, whole play area |

The third-person camera can never show the street the player is standing in, which is why
every earlier frame was a shoulder view of a road. These are the layout views.
