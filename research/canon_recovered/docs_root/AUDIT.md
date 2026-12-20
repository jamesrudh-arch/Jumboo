# Line-by-line audit

Measured against the repository as it stands, not against what the code claims.
Every finding below was observed, not assumed.

## Assets: 916 files, almost none of them shipping

`game_web/assets/` holds 37 MB of properly licensed, textured models:

| Pack | Models | Used by the game? |
| --- | --- | --- |
| `kenney/city-commercial` | 41 storefronts, 5 skyscrapers, awnings, parasols | **no** |
| `kenney/city-suburban` | 40 houses, fences, driveways, paths, planters | **no** |
| `kenney/building` | 79 modular walls, roofs, stairs, doorways, gutters | **no** |
| `kenney/modular-buildings` | 108 wall/floor/roof pieces | **no** |
| `kenney/retro-urban` | 124 city blocks, trams, awnings, cables, brick | **no** |
| `kenney/car` | 50 vehicles: sedan, taxi, police, ambulance, firetruck, garbage truck, tractor, debris, wheels | **no** |
| `kenney/city-roads` | 72 road tiles, crossings, roundabouts, traffic lights, bridges | **no** |
| `kenney/furniture` | 140 interior pieces including a bear, beds, bookcases | **no** |
| `kenney/watercraft` | 46 boats | yes (one call site) |
| `arsenal/enemies` | 17 rigged enemies: fox, wolf, rat, spider, snake, wasp, armed soldiers, flyers | loaded, check use |
| `arsenal/weapons` | 77 weapons and ammo | loaded, check use |
| `city/models` | 35 KayKit street trees, benches, bus stops, playground | yes |

The city the player actually sees is built from **extruded boxes and beams** in
`src/cityview.js`: `bin.box(M.concrete, cx, b.h / 2, cz, w, b.h, d)` for every
building. That is why it reads as blocks. The real models were on disk the whole
time.

## The name

`index.html` titles the game **"Last Call"**. The approved brand is **LEVERAGE**
(the owner specifically requested a "leverage_custom_3d" asset), and
`docs/previews/leverage_approved_title_reveal.mp4` is the approved reveal.
`brand/leverage/` holds that asset. The in-game title card does not use it.

## The intro

`brand/intro/call_audio/` holds the approved first-call dialogue as separate
recordings with sample-accurate timing (`dialogue_timeline.json`, 24.4 s):

- `marcus_01.wav`, `brother_01.wav`, `marcus_02.wav`, `brother_02.wav`, ... alternating.
- Provenance and SHA-256 for every source file are recorded in the timeline.

`game_web/` contains **no .wav files at all** and no reference to any of them.
`game/assets/` has four `.wav` files (two brand stings, two intro) that are not
referenced by the browser build either.

So the approved 20-second intro does not exist in the game. The game opens on a
title card and a menu.

## The world

The requested world has police stations, officers, a hospital, schools and a
fountain. `src/city.js` produces 84 building rectangles, roads, 20 parked
vehicles far from every mission place, and props of 13 kinds, none of them
civic. There is no police station, no hospital, no school, no fountain, no
police officer, and no animal or insect anywhere in the playable area — although
`arsenal/enemies` holds a fox, a wolf, a rat, a spider, a snake and a wasp.

## What this document is not

It is not a plan. It is the measurement the plan is built on. Corrections and
resolutions are tracked in commit messages and in `docs/shots/`.

---

# Stage 6: the rebuild, and what was actually wrong

The audit found that 916 authored models were unused and the city was extruded
boxes. Replacing the boxes with the models exposed a second layer of defects,
several of which were worse than the boxes. This section is the record of them,
because each one was invisible from the code and obvious from a frame.

## The level put the player inside a wall

`level.js` drew the left facade as a solid box from x = -13.4 to x = **-7.0**. The
pavement runs from -10.3 to -6.9. The facade's volume therefore covered the entire
pavement, and **five of the twelve mission places were inside solid geometry**:

| place | position | was |
| --- | --- | --- |
| shop | (-8.6, -6) | inside `wall` |
| charger | (-10.2, -8.4) | inside `wall` |
| callLog | (-9.4, -5.2) | inside `wall` |
| laneShadow | (-11.5, -19.5) | inside `wall` |
| dock | (-8.6, -40) | inside `wall` |

The game opened with the player embedded in a building, looking at the inside face
of it. The wall now starts where the pavement ends (x = -10.4), and
`test/places.test.mjs` asserts that no mission place is in a wall and that the
pavement is walkable along its whole length.

## The civic blocks were scaled twice

`buildCivic` called `commercial.cloneToHeight(model, h)` — which already scales the
clone — and then multiplied `scale.x` by `w / userData.size.x`. The scale was
applied twice. A hospital authored at 0.9 units came out **208 m wide**: its walls
covered the entire city, the player spawns inside it, and the first thing on screen
was a flat green surface. Every "the street is green" hypothesis about trees,
ground planes and fog was wrong; a raycast through the live camera found the
bounding box in one probe.

## Flat parts of the tree models tiled the ground

The authored tree models carry a flat base quad — a grass patch under the trunk.
Instanced once per tree those quads tile the road. They are now skipped when a
model's parts are batched: a part that is flat *and* at the model's base is a decal,
not a tree.

## Buildings were being squashed

The first pass scaled X, Y and Z independently to hit a target width and height.
The kit is authored at true proportions, so this turned houses into flat slabs and
towers into wafers. Everything is now scaled uniformly against the lot's own budget
(`scaleToHeight`), and a building can never be wider or deeper than the lot it
replaces.

## Cars were half a metre under the road

The `car` pack pivots 0.3 units **above** its wheels. Placing a scaled car at y = 0
buried its wheels and sills, so every parked car read as a wreck. `props.js` now
records each model's base drop and `seat()` places the lowest point on the ground.

## The hand-built walls are gone

`scene.js` drew two flat slabs — 0.7 x 14 x 60 m and 0.7 x 13 x 56 m — as the entire
left and right sides of the street. They were the street. Both are removed; the
authored frontage stands in their place and the collision boxes are unchanged.

## Standing rules added

- Every stage ships frames at `docs/shots/<stage>/`. `game_web/.shots/` is
  git-ignored and the owner cannot see it, so nothing published there counts.
- A frame is judged from the real gameplay camera, not from a camera placed by
  hand: two hand-placed cameras ended up inside a car and inside a wall, and both
  said nothing about what a player sees.
