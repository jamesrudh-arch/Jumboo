# Running the opening in the real engine

This directory boots the actual Godot build shipped to the browser (wasm32, 4.7.2) in
headless Chromium and screenshots what it draws. A frame from here is a frame the
player would see, modulo device timing.

## Why this exists

The opening was previously judged from Blender renders. Those are the art, not the
game: they cannot show that a script fails to parse, that the camera crops the lockup,
or that the viewport letterboxes a portrait phone. Running the engine found all three.

## Two entry points, and why it matters

The wasm build is compiled with `noInitialRun`, so instantiating it does **not** start
the game, and `callMain` never fires. Two of its own C exports are useful, and they
behave very differently:

| Export | Behaviour |
|---|---|
| `__Z14godot_web_mainiPPc` | Runs the engine, but builds its **own** argv (`["index.mjs"]`). `--main-pack` and `++` user args are ignored; a nonexistent pack behaves exactly like a good one. |
| `_libgodot_create_godot_instance` | Wants a GDExtension, not a pack: `Can't open GDExtension dynamic library: 'libgodot://main'`. |

The route that works is the third one, the one the build is actually designed for:
`emnapiInit` creates and starts the instance ("Godot Instance initialization",
`GodotInstance::start()`), and the **host pumps frames** by calling
`GodotInstance.iteration()` — `_C(instance, 8470)` in the generated bindings — once per
animation frame. That is what the adapter's `runGodot()` does on desktop.

`res://` on this build is the **MEMFS root**, so the project is staged at `/`, not in a
subdirectory. `copy_to_fs` creates parent directories itself; `eng.FS` is not exported.

## Running it

```sh
node tools/package_godot.mjs                 # builds tools/godot_web/game.pck
PORT=8091 node tools/godot_web/serve.mjs     # serves the harness (live preview)
```

Then, with puppeteer available:

```sh
node tools/godot_web/shot_napi.mjs /tmp/out 540 960 3.0,5.0,7.0
```

`serve.mjs` generates the stage manifest (`/files.json`) per request, so adding a script
or asset never leaves a stale list behind; that bug cost an hour.

## Running the whole opening

The call models need their own cook, `node tools/cook_call_models.mjs`, and the pack
grows to ~72 MB with them.
`docs/THE_CALL_MODELS.md` records what that cook keeps and the six bugs found doing it.

## What the engine cannot do here

The wasm build has **no glTF support**: `ClassDB.class_exists("GLTFDocument")` is false
and a `.glb` fails to load, so every identity asset — all of which are `.glb` — is
undrawable on this build. `tools/cook_brand_geometry.mjs` converts the same `.glb` into
vertex arrays under `game/asset_records/brand_cooked/`, and `game/brand_geometry.gd`
builds `ArrayMesh`es from them. The native build still loads the `.glb` directly.

Consequence worth knowing: a bare `GLTFDocument` identifier is a **parse error** on this
build, and so is a typed cast of it. The helper instantiates through `ClassDB.instantiate`
and never names the type.

It also has **no JPEG decoder**: `Image.load_from_file` on a `.jpg` returns an empty image
without error. Textures are cooked to PNG for that reason.

## Timing is not wall time

The engine is pumped with fixed deltas and runs at roughly 0.4x real time here. Printing a
clock line per 0.1 s of engine time made it ~3x slower again, so timing is taken from the
harness, and frames are described by what they show rather than by the second they were
taken. `game/main.gd` enables the clock on `res://.capture`; a shipped build has no such
file and stays quiet.

## Dependency note

`shot_napi.mjs` and friends import `puppeteer-core` and `@sparticuz/chromium`, which are
not vendored in this repository. Point `tools/godot_web/node_modules` at an install of
them (a symlink is fine); it is gitignored, along with the 17 MB engine binary and the
46 MB pack, which are rebuildable.
