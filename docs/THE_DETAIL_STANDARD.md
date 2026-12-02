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
