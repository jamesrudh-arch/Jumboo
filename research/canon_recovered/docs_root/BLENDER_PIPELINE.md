# The Blender pipeline

Everything in this game that looks like a thing is modelled in Blender and cooked into the
engine. There are no placeholders left in the asset path: a crate is a modelled crate, a
pigeon is a modelled pigeon, and the only GDScript geometry still in the game is what the
generator needs to lay out a city (walls, road slabs, kerbs, window reveals).

## Why this exists

The engine build this repository runs is the **wasm32 build, which has no glTF module**:
`ClassDB.class_exists("GLTFDocument")` is false and a `.glb` on disk cannot be loaded. The
first version of the city therefore had to draw itself from GDScript primitives, and every
prop became a `BoxMesh`. That is why the warehouse was a room full of orange cubes and the
birds were triangles.

The fix is the same one the identity marks already used: **cook the glTF into flat arrays**
that the engine can build a mesh from.

    Blender (tools/blender/*.py)  ->  .glb  ->  tools/cook_models.mjs
                                                    |
                                                    v
                              game/asset_records/models/<name>.{json,bin}
                                                    |
                                                    v
                              game/model_library.gd  ->  ArrayMesh in game

## Running it

    tools/blender/run.sh tools/blender/warehouse.py          # all warehouse props
    tools/blender/run.sh tools/blender/animals.py pigeon     # one animal
    node tools/cook_models.mjs                               # cook everything
    node tools/package_godot.mjs                             # rebuild the pack

`run.sh` needs `bpy` installed (`pip install bpy==4.2.0`) and the X/GL stubs from
`tools/blender/xlibs/gen.py`, which generates no-op shared objects for exactly the symbols
the import demands. Background-mode Blender never calls any of them; if it ever does, the
process dies loudly rather than rendering something quietly wrong.

## Conventions that matter

* **+Y is forward, +Z is up, X is left.** The exporter maps Blender `(x, y, z)` to
  `(x, z, -y)`, so `+Y forward / +Z up` exports as `-Z forward / +Y up`, which is a Godot
  mesh's convention. Building with Z forward produced a pigeon lying on its back.
* **Metres.** No scaling for effect: a bollard is 0.95 m, a car is 4.6 m.
* **Real construction.** A crate has boards and corner battens; a drum has rolling hoops
  and bungs; a bollard is a lathed profile with a flared foot. Boxes with textures on them
  are what this pipeline replaces.
* **Smooth by angle must be applied**, not left as a modifier: the exporter writes flat
  normals otherwise and every curved surface arrives faceted.
* **Materials are PBR factors.** The cook keeps `baseColorFactor`, `metallicFactor` and
  `roughnessFactor`; textures are not carried, so an asset's colour must come from the
  material, not an image.

## Traps found the hard way

* `ShaderNodeMix` has **ten inputs, with "A" and "B" repeated per data type**. Looking a
  socket up by name gets the Float one. `tools/blender/textures.py` looks up by name *and*
  type for this reason.
* A shader graph that is built but **never assigned to the mesh** renders black, which looks
  exactly like a broken graph. `_plane()` returns the object; it has to be given the
  material.
* An emission-only render is the right way to bake a colour map: no lighting, no falloff,
  no exposure, and the output is the pattern.
* Area lights are inverse-square. A studio rig set for a 4.6 m car blows a 0.35 m pigeon to
  white, so `lib.studio()` takes a `subject_size` and scales everything from it.

## Capture and exposure, as measured

Two things cost most of a day here; both are now fixed in code and worth knowing.

**Capture was gated on accumulated `delta`.** Under the software rasteriser the game runs
at roughly 0.4 frames a second, and Godot clamps `delta` per frame, so a "6 second" gate
needed about a minute of real time to open — and a 300 s run produced zero frames, which
looks exactly like a broken build. `game/viewport_capture.gd` now gates on
`Time.get_ticks_msec()`, and settles for 30 s before the first shot so the frame is taken
after the intro dolly has arrived. 15–30 frames per 300 s run, at 640×360.
`tools/godot_web/run.mjs` clamps the capture surface to 640 px wide for the same reason —
larger surfaces read back too slowly to land inside the run.

**Daylight was roughly double-lit.** Sun at 1.25 plus ambient at 0.62 put a mid-grey
concrete slab (albedo 0.43) out at 220/255: the yard slabs on the left of the spawn read as
blank white paper, and those were mistaken for missing textures for several rounds. The
fix was arithmetic, not art — `ambient_light_energy` now falls from 0.70 to 0.52 as the sun
rises to 0.80, `tonemap_exposure` to 0.92, and the pavement map carries a `#b9b6ae` tint
instead of pure white.

**Windows were cream because of their albedo.** `glass_lit` used `#e8dcc0` as its albedo,
which is the colour of the light *behind* the glass. At 09:00 that made every lit window a
flat white panel in a dark wall. Glass is now dark (`#2b3038`) and the warmth lives only in
the emission, which `street_scene.gd` already fades out during the day.
