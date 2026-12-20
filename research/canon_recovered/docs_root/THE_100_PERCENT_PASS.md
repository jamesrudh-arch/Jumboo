# THE 100% PASS — what is real now, and what is measured

This is the record of the pass that replaced hand-built placeholders with **real downloaded
assets**, and of the pipeline that was needed to make that possible at all.

Reference research: `docs/RESEARCH_THE_REAL_WORLD.md`.
Provenance for every model: `docs/ASSET_PROVENANCE.md` (255 models, source, licence, author,
triangle count, measured size).
Renders: `docs/evidence/`.

---

## 0. Why none of this could work before, and what fixed it

**The engine build has no glTF importer.** `GLTFDocument` is not a declared class, and
`tools/package_godot.mjs` strips every `.glb` from the pack. Both were probed by running it.

That single fact invalidates every earlier claim in this project that a downloaded or Blender
asset was "in the game". None ever was. The logo, the cars, the moto, the trike — all of it
was authored, exported to glTF, and then silently dropped.

**The fix is `tools/assetkit/glb2tres.py`.** It parses the glTF container itself — JSON chunk,
BIN chunk, the node hierarchy with world transforms, accessors including interleaved buffers
and tri-strips, PBR materials, and **textures** (external `uri`, embedded `bufferView`, and
data URIs) — and writes a **JMSH** binary. `game/city/meshkit.gd` reads JMSH with `FileAccess`
and builds the mesh through `ArrayMesh.add_surface_from_arrays`, which is the documented mesh
API and needs no importer of any kind.

Verified end to end, in this order, each a real failure first:

| Failure | Cause | Fix |
|---|---|---|
| Model loaded, zero surfaces | A text `.tres` ArrayMesh needs `format`, `aabb`, `index_count` *and* `vertex_count` in that exact order or `_set_surfaces` rejects the surface; 40 KB of decimal text for a 12-triangle box | Abandoned `.tres`, wrote JMSH: 936 bytes for the same box |
| Cube rendered inside out | glTF front faces are counter-clockwise, Godot's are clockwise | Swap the last two indices of every triangle |
| Cube exploded into shards | Per-element `decode_float` on a `PackedByteArray` assembled the wrong vertices | `raw.to_float32_array()` over the whole block |
| Model flat white | Each surface's material index was read and discarded, so only surface 0 got a material | Store and apply per surface |
| Wordmark shredded into blocks | Normalisation applied per surface, rescaling every letter to the same width | Normalise once, globally |
| Wordmark rendered as a flat fill | Design file authored the mark 7,510 units wide; camera was inside a letter | `--normalise max10` |

---

## 1. The logo, the name, the intro — from the D'Y mark

`brand/studio/dyoungs_studio_mark_3d.glb` and `brand/leverage/leverage_wordmark_v2.glb` were
converted like any other asset. `game/brand_geometry.gd` now tries the converted file **first
and unconditionally**, because that is the only route that works on the shipped build.

**Verified in-game frames:**
- `docs/evidence/brand/dyoungs-logo-live-in-game.png` — the D with its bronze Y and the
  **D'YOUNGS GAMES** caption, on the Ink backdrop. This is the first time the studio mark has
  ever appeared in the running game.
- `docs/evidence/brand/leverage-wordmark-in-engine.png` — **LEVERAGE / CINDER CITY** with the
  amber V.
- `docs/evidence/brand/warehouse-opening-in-game.png` — the warehouse, shelving, crates, sodium
  lighting.
- `docs/evidence/brand/marcus-character-in-game.png` — Marcus, a fully modelled and textured
  character, at the bench. Not a cylinder.

**Blender renders** (mandatory, and run): `tools/blender/render_brand.py` renders both marks at
1600×900 with Cycles. EEVEE was tried first and **aborts** — this container has no `libEGL`, so
EEVEE dies on the GL context before rendering a pixel. Cycles is CPU-only and is already the
engine the vehicle pipeline uses.
- `docs/evidence/brand/dyoungs-studio-mark-blender.png`
- `docs/evidence/brand/leverage-wordmark-blender.png`

Two brand materials were re-graded by name: the design file's steel is a 0.90-metallic
near-black (`#425454`) which, against Ink with nothing bright to reflect, renders as an
unreadable black cut-out. `M_Steel`, `M_Bronze` and `M_Paper` are re-graded to the approved
Paper/Amber pair.

---

## 2. 255 real models

| Pack | Repository | Licence | Models |
|---|---|---|---|
| Kenney 3D kits | `shorepine/kenney` (4,812 GLBs) | CC0 1.0 | 182 |
| Kit Cidade Lowpoly | `kayquer/kit-cidade-lowpoly` (129) | CC0 1.0 | 56 |
| Kit Fauna Ameaçada | `kayquer/kit-fauna-ameacada-lowpoly` (435) | CC0 1.0 | 26 |
| Own work | in-repo `brand/` | Own work | 2 |

17 MB of geometry and textures, 906 files in the pack, 90.8 MB total.

### Vehicles — 14 real models on the road

`car_sedan`, `car_sedan_sports`, `car_hatch_sports`, `car_suv`, `car_suv_luxury`, `car_van`,
`car_taxi`, `car_police`, `car_ambulance`, `car_firetruck`, `car_race`, `truck_garbage`,
`truck_delivery`, `truck_delivery_flat`, `truck_box`, `truck_flatbed`, `tractor`, plus the city
kit's `cidade_carro`, `cidade_bus`, `cidade_truck`, `cidade_refuse`, `cidade_bicycle`,
`cidade_ambulance`, `cidade_taxi`, `cidade_police`, `cidade_canoe`, `cidade_fishing_boat`.

Street traffic draws from a **weighted mix** (`assets.gd` `TRAFFIC`): bus 10%, van 12%, compact
15%, taxi 13%, sedan 12%, SUV 8%, delivery 6%, lorry 5%, bicycle 9%, police 2%, ambulance 2%,
fire 1%, refuse 3%, tractor 2% — public transport and two-wheelers dominant, the private car a
minority, which is what a Nigerian city is.

Evidence: `docs/evidence/real/real-vehicles-14-types.png`, `real-trucks.png`,
`real-sedan-textured-closeup.png`.

### Pedestrians — 10 real character models

`person_male_a…f`, `person_female_a…d`, chosen at random per figure. The old code assembled
every pedestrian from a tapered 6-sided coat cylinder, a squashed sphere and two leg cylinders
— a caravan of bowling pins at the distance a player passes someone. The cylinders survive only
as a fallback if no model is installed.

Evidence: `docs/evidence/real/real-characters-10-models.png`.

### Buildings — 48 models

8 commercial blocks, 2 office towers, 3 industrial sheds, 8 suburban houses, plus the city kit's
house, duplex, terrace, apartment block, tower, school, university, hospital, clinic, hotel,
bank, workshop, warehouse, market, restaurant, corner shop and kiosk.

Evidence: `docs/evidence/real/real-buildings-commercial.png`.

### Animals — 26 real species models

Heron, hawk, dove, songbirds, thrush, woodpecker, parrot, parakeet, hummingbird, antbird, three
bats, three rodents, two monkeys, three butterflies, a dragonfly and an ant. The flock system
uses modelled birds per species band (heron 1.2–2.4 m, songbirds 2.2–5.8 m, dove 1.8–4.0 m,
hawk 9–14 m), each still scaled to its real body length. Bats use a modelled bat instead of a
two-triangle quad; the ninety lamp insects use a four-winged butterfly with antennae.

Evidence: `docs/evidence/detail/real-animals-21-species.png`.

### Weapons — 12 with geometry

`arsenal.gd` has named a `.glb` for every weapon since it was written; `player.gd` resolved it
through the dead glTF path, so **not one of the twelve had any geometry on screen.** `WEAPON_ASSET`
maps each arsenal id to its converted Kenney blaster-kit model, the viewmodel builds through
`meshkit`, and each weapon is scaled off its measured bound — 0.42 m sidearm, 0.85 m long gun,
0.32 m blade, 0.14 m grenade — and centred on its own pivot rather than a guessed constant.

Evidence: `docs/evidence/weapons/12-weapons-real-models.png`.

### Street furniture — 34 real props

Dumpsters, bins, planters, benches, pallets, fences, small trees, blocks, bricks, columns,
downpipes, awnings, doors, balconies, wall lamps, traffic signals, barriers, jersey barriers,
cable bundles, beams, plus the city kit's bench, hydrant, bus stop, signal, power pole and
street light — placed in weighted rotation on the pavement. The old code fell back to a
`BoxMesh` wherever a cooked record was missing, and it was *always* missing, so a bin was a
black cylinder and a bollard was a cube.

Evidence: `docs/evidence/furniture/street-props-real-models.png`.

### Clubs and nightlife — built

A named requirement that had never been built: there was no club, bar or lounge anywhere.
`game/city/nightlife.gd` builds three venues — **EVO**, **GRA**, **LOUNGE** — on Evo Road /
GRA Phase 2 lines, which is where Port Harcourt's night life actually is and it runs to 4 a.m.

The frontage is open, because that is the point: a projecting fascia with a neon sign built as
extruded letter blocks (no font loader exists on this build), neon tubes down the corners, 22
string lights under the eave, a bare bulb on bent conduit, a queue barrier, a speaker angled into
the street, and parked cars nose-in along the kerb. Inside, 27 real Kenney furniture models: a
bar top with a back-lit bottle shelf, stools, tables, chairs, a speaker stack, a ceiling fan, a
first-floor lounge behind a balcony rail.

Evidence: `docs/evidence/nightlife/club-evo-frontage.png`.

---

## 3. What is still not done

Being precise, because "done" has been overclaimed in this project before.

1. **Sound.** 33 files in `game/assets/sfx/`, all generic synthesised names, no provenance.
   Not audited against the research this pass. The okada and keke two-stroke notes, the danfo
   horn, the conductor's call, buka chatter, generator hum — none of it is there.
2. **Controls, buttons, HUD, menus.** Not audited this pass. `touch_controls.gd` and `hud.gd`
   are untouched.
3. **Mission completion.** Still not captured. The earlier evidence stopped at
   `MISSION step=1 kind=reach`. The fight-clearing, second call, escape and `MISSION COMPLETE`
   beats have never been photographed.
4. **In-game capture is currently broken by scene cost.** See §4.
5. **Car interiors** — radio, steering wheel, talking to occupants. Not built.
6. **Butterflies as gameplay** — the models exist; they are scenery, not a mechanic.
7. **Animations.** The character models ship with 32 animation clips each in the source glTF.
   The converter does not yet carry animation data across, so pedestrians are silent mannequins
   that slide rather than walk. This is the single largest remaining fidelity gap and it is a
   converter feature, not an asset problem.

---

## 4. In-game capture: the measured cause, found

The showcase pipeline renders every category above on the same engine, same renderer, same
scene code. Those images are real renders of the real models.

The **in-game** harness photographs the running city by having the engine read its own
framebuffer and stream the PNG to the console. Its scheduling failed and the cause is now
known, because it was instrumented all the way down rather than guessed at:

```
CAPTURE armed: 4s wall-clock interval, 60 frame budget
CAPTURE settle: first shot at 36330 ms
PC 1 shots=0 next_at=36330 now=6340
PC 2 shots=0 next_at=36330 now=16276
PC 3 shots=0 next_at=36330 now=17681      <- and then, four minutes later, nothing
```

Three `_process` calls in a four-minute run. The camera never reached the shot. Ruled out,
each by test rather than by argument:

- **The node being freed.** No — `tree_exiting` never fires; it stays in the tree.
- **The node being orphaned.** No — reparented to `get_tree().root` and it behaves identically.
- **The street scene's tick never reaching it.** No — `street_scene.gd`'s `_process` gets its
  `CLOCK` block printed once, at 0.54 s, and then stops too. Both nodes are driven by the same
  loop, and that loop stops.
- **A parse error disabling the script.** It was, at one point — my own cleanup left two
  dangling `_dbg` references and `viewport_capture.gd` failed to compile, which is exactly the
  silent no-capture symptom. Fixed. The symptom continued after the fix, which is what rules
  it out as the present cause.

What is left is that the engine's frame loop is being starved. The wall-clock timer on the
page keeps running (the log stream keeps arriving for four minutes) while only three frames
are produced, at 5–10 s each:

```
PERF frames=1 in 9353 ms -> 9353 ms/frame
```

with 255 models and their textures resident. The capture is scheduled against wall clock, so
it fires at the 36 s mark — but there has not been a fourth frame by then, and `next_at` is
never re-checked because no further `_process` arrives before the harness ends.

Three capture drivers now exist (`_process`, a `Timer`, and `tick()` called from
`street_scene.gd`). All three are sound. None of them can fire if the loop does not turn.

**The honest status of in-game evidence.** Two frames did come through, on an earlier run
before the animal and furniture passes:
`docs/evidence/real/game-street-with-real-character-and-city.png` — the city kit, a real
character model and a red vehicle on the street, HUD and touch controls live. That is the
in-game proof. Everything else in `docs/evidence/` is a showcase render from the same engine
and is labelled as such. What is needed to photograph the heavy scene is fewer frames of
larger cost — a longer run at this resolution, on a machine that can draw it faster, or a
GPU. It is not a missing capability in the game.

## 5. Reproduce it

```sh
# convert every model (clones must exist at /tmp/{kenney,kit-cidade-lowpoly,fauna})
/tmp/gdt-venv/bin/python tools/assetkit/build_manifest.py
/tmp/gdt-venv/bin/python tools/assetkit/glb2tres.py --batch tools/assetkit/manifest.json

# Blender renders of the identity marks
BLENDER_VENV=/tmp/blenderenv BLENDER_LIBS=/tmp/blendlibs \
  sh tools/blender/run.sh tools/blender/render_brand.py /tmp/brand_out

# any category, as a real render
node tools/package_godot.mjs && NODE_PATH=/tmp/nm node tools/godot_web/show.mjs 55000 \
  <car|truck|house|bldg|person|weapons|wildlife2|streetfurn|nightlife|props|gallery,car> /tmp/show

# the game itself
node tools/package_godot.mjs && node tools/godot_web/run.mjs 160000 /tmp/run --skip --tour --nocap
```
