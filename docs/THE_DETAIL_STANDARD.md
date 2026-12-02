# The detail standard

> "not limited to anything… do not make mistakes of using boxes or anything as cars or
> buildings… use real things… real cars, different car brands… solid and sophisticated
> detailing… and this shouldn't only apply to cars… building, vehicles, animals, wildlife,
> npcs, insects, bugs, rodents, objects, environmental hazards, natural disasters and
> occurrences, effects and all… not missing any tiny little detailing."
>
> — the brief, in the user's words

This is a rule about **everything in the game**, not a list of items to fix. Any object that
stands in the world has to be built from what that object actually is: its real proportions,
its real parts, and the details a person uses to recognise it at a glance.

## What that means in practice

**Proportions come from the real thing.** A car is 4.6 m long, 1.82 m wide, 1.46 m tall, with
a 2.8 m wheelbase, ~0.33 m tyre radius and the wheels at the corners. A number that merely
"looks about right" in code is how the first car builder ended up 1.14 m wide — narrower than
a shopping trolley — and nobody noticed, because it was never measured against anything.

**Nothing floats, and nothing is a suggestion of a part.** Every part is anchored to the
surface it belongs to. The first version of the car had a cabin whose sections began 18 cm
above the body, so the glass hovered over the roof line, and a "wheel arch" that was a flat
ring lying on the ground. Both render. Both are wrong.

**Silhouette does the work.** The roofline, the shoulder, the overhangs, the arches and the
stance are what make an object readable. Detail does not rescue a wrong silhouette, and no
amount of lighting or colour fixes geometry.

**Different kinds, not one thing recoloured.** Cars are (kind, brand) pairs: the kind sets the
body, the brand sets the grille, the lamps, the chrome weight and the badge. The marques
(`Kestrel`, `Vantor`, `Hollis`, `Norva`) are fictional on purpose.

**Small parts are still real parts.** Shut lines, handles, mirrors on stalks, arch liners,
spoked rims with a brake disc behind them, number-plate recesses, exhaust tips, aerials. They
are the lines the eye uses to judge an object's size, and their absence is what makes a model
read as one moulded lump.

## Applies to

Buildings (housing types, materials, window reveals, door furniture, roof detail, weathering),
road surfaces and markings, pavements, kerbs and drainage, street furniture, vegetation and
lawns, soils, vehicles of every kind, wildlife and insects and rodents, pedestrians, the sky
and weather, effects, hazards, and everything else that exists in the scene.

## How this is checked

`tools/godot_web/show.mjs` renders one object type in a neutral studio, from four angles, in
about forty seconds:

```
node tools/godot_web/show.mjs 40000 sedan [outDir]
```

The full street is too heavy to iterate on under the software rasteriser — roughly one frame
a minute — so anything that can be judged on its own gets a showcase scene (`game/showcase.gd`)
instead. **Look at the object before claiming it is right.** A log line saying a car was built
is not evidence that it looks like a car; that mistake is what produced the version described
at the top of this file.

## How this is checked, revised

The showcase approach above was not enough, and it cost a release. Every showcase render
looked fine while the game itself was unplayable to look at: the real boot put the camera
into a brick wall, the intro mark never cleared, the road was covered in black scribbles,
220 opaque star quads filled the sky, and the warehouse was dressed in cubes. **None of that
is visible in a showcase render, because the showcase renders a different scene.**

So the check is now two checks, and both are mandatory:

1. **The object**, in `game/showcase.gd`, from several angles (`show.mjs`).
2. **The game**, booted from `main.tscn`, played to the street, and looked at:
   `node tools/godot_web/run.mjs 400000 /tmp/run --skip`. Frames come from the engine's own
   viewport readback, so what is captured is the framebuffer, not a screenshot of a page.

A claim about how the game looks is only ever made from a frame of the game.

## Where the assets come from now

Everything that is a *thing* — vehicles, animals, insects, warehouse props, street furniture,
surface maps — is built in **Blender** (`tools/blender/`) and cooked into the engine
(`tools/cook_models.mjs`, `game/model_library.gd`). See `docs/BLENDER_PIPELINE.md`.

GDScript geometry is now limited to things a generator has to lay out procedurally: walls,
road slabs, kerbs, window reveals, cables. If a hand-written `BoxMesh` is standing in for a
recognisable object, that is a bug against this standard.


## The street, as it stands

Verified from frames of the real boot (`/tmp/st19`, 640×360, `--skip`), 17 frames per run:

- **Asphalt** — rendered in Blender, 1 m tile, real aggregate and tar seams. No scribbles.
- **Paving, yard slabs, lawns, brick, concrete** — all Blender maps, all tinted rather than
  drawn white, because at full sun a pure-white albedo is a white plate on the ground.
- **Sky** — a procedural gradient, a moon, drifting cloud sprites and a star field that
  fades with the dawn. No opaque geometry.
- **Frontages** — recessed glazing bays with jambs, heads, sills and glazing bars; dark glass;
  brick, concrete or stone depending on the district; lit bays fading out by day.
- **Vehicles** — cooked Blender models, parked and moving, with glass, lamps and number plates.
- **Player, HUD, objectives, dialogue** — all present and driving the mission.

Still known-faulty, in the order they would be attacked next:

1. **Pedestrians and wildlife read as silhouettes at distance** — they are built, and they
   move, but they have not been looked at from close range since the models were cooked.
2. **The lot mid-distance on the left is bare earth** with a few shrubs, where the reference
   is a forecourt, a yard with bins, or a piece of grass. It is textured now, but it is empty.
3. **Nothing is wet.** There are puddles in `street_art.gd`, but the road has no reflective
   sheen after rain, and rain itself is missing from the effects list.
4. **Only the spawn street has been verified.** The rest of the city is built by the same
   code, but "same code" has been wrong before — the boot, the stars and the exposure all
   proved it. Each district needs frames of its own before it can be called done.

## Open defect: the cast is frozen in its bind pose

The player, and every other model that comes from a cooked recipe, renders in the rest
pose: arms held out at 45°, legs straight. All 23 clips are present, `idle` is selected,
`is_playing` is true, and nothing moves.

Found on 2026-11-27 by booting the game **without** `--skip`, which no previous run in this
session had done. Every earlier verification used `--skip`, and the street frames look
plausible enough that the frozen character reads as a low-detail pose rather than a fault.

Two real bugs were found and one is fixed:

**Fixed — `_bone_map` conflated two different orderings.** `joints[slot]` is the glTF node
index for bone *slot*; `bones[slot]` is that slot's name. The code indexed the names by the
node index, so 52 of 56 nodes were assigned someone else's bone name. Every track path
still resolved, because the names are all real bone names — which is why this survived so
long. `LeftUpLeg` was being driven by the `LeftFoot` channel.

**Not fixed.** With the mapping corrected, the pose still does not move. What is established:

- `idle` holds 162 tracks, none empty; `LeftArm`'s rotation track has 76 keys of 4 floats.
- The path `Armature/Skeleton3D:bone_pose/LeftArm` resolves from the mixer's root.
- Skeleton has 54 bones, all names present; one skinned mesh, bone arrays present.
- `anim.seek(0, true)` then `seek(1.2, true)` produces a **zero** change in
  `get_bone_pose_rotation` — the mixer computes nothing at all.
- The rest pose puts the arms at `(+0.50, -0.84, -0.21)`; the `idle` clip puts them at
  `(-0.53, -0.64, -0.55)`. The render matches the rest pose, computed from the recipe JSON.

So the mixer is accepting a play request and applying nothing. The next thing to check is
whether `Animation` value tracks for `bone_pose/…` resolve at all in this engine build, by
setting `Skeleton3D.bone_pose` from a plain script animation as a control, and by trying
`AnimationMixer` with `ANIMATION_CALLBACK_MODE_MANUAL` and explicit `advance()`.

Diagnostics that misled, and should not be trusted again: `is_playing()`, a nonzero
`get_animation_list()`, `find_track()` returning a valid index, and a bone-name coverage
check. All of them pass on a completely frozen character.
