# LEVERAGE: CINDER CITY — the game project

This folder is the Godot project. `project.godot` → `res://main.tscn` runs the opening:
the approved studio mark, the LEVERAGE title card, a move through the warehouse to Eli at
his desk, the incoming call, and the conversation. About 45 seconds, no taps needed.

To play it, follow [`../docs/RUN_IT.md`](../docs/RUN_IT.md). The downloadable build is
`releases/LEVERAGE-CinderCity-godot.zip` in the repository root; `node tools/package_game.mjs`
rebuilds it.

## Opening it in Xogot (iPhone / iPad) or Godot on Android

The zip is an ordinary Godot 4 project, so Xogot imports it directly:

1. Download `releases/LEVERAGE-CinderCity-godot.zip` from the repo and unzip it on the
   device (Files app → Download, then tap to extract; Xogot can also import the zip).
2. In Xogot, **Import** (or *Open Project*) and choose the unzipped `LEVERAGE-CinderCity`
   folder — the one containing `project.godot`.
3. Let the import finish before pressing Play. This is the one step that matters: the
   project ships **103 `.glb` files and no `.import` cache**, because the browser build
   this was developed against has no editor to write one. Godot and Xogot build that
   cache themselves on first open, and the scans (5 MB each) take a while on a phone.
   Play pressed early shows the game missing its bodies, not a broken project.
4. Press **Play**. The opening runs ~45 s and then hands over to the street.

Requires Godot **4.3 or newer**; developed against 4.7. `project.godot` pins
`config/features` to 4.7 + Mobile, so a newer editor opens it without a version prompt.

If you would rather build an app package, use the editor's **Android** or **iOS** export
templates with `project.godot` as-is — the renderer is already `mobile`, the viewport is
portrait 1080×1920, and orientation is locked to portrait.

## What runs today

| Phase | Length | What it is |
|---|---|---|
| Studio identity | 3.7 s | approved D'Youngs mark, key/rim lights, sting |
| Title card | 4.0 s | approved v2 wordmark, steel with the bronze V, and the "CINDER CITY" strap |
| Establishing | 30.0 s | opens looking out through the shutter at the night yard, then turns and travels down the east lane onto Eli at the desk |
| Ringing | 3.0 s | synthesized ring, phone shake, screen lit |
| Pickup | 3.67 s | phone lifted to the ear, screen switches to connected at 1.7 s |
| Conversation | 24.36 s | dialogue with elapsed-call counter; optional captions |

The default establishing duration is 30.0 s and a test asserts it. Set
`establishing_duration` on the call scene to shorten it.

## The warehouse

`warehouse_interior.gd` builds the shed, `warehouse_scene.gd` wraps it and places the
desk. Built to `../docs/THE_PIPELINE.md`: the intro happens *inside* the warehouse, and
Breakwater is the docks district — "container lanes, customs offices, ferry
infrastructure, warehouses and the final exchange site"
(`../docs/canon/LEVERAGE_production_bible_draft.md`). Interiors are explicitly design
targets rather than measured assets, so the shed is a stated target: 26 × 14 × 7.5 m,
steel portal frame, sodium work lamps on the frame, wet concrete, a cold rim from the
shutter end. It is not an approved environment.

Through the shutter is a Breakwater loading yard: container rows, a yard lamp on its own
post, a broken skyline beyond. It exists because the establishing move opens looking *out*
— the way out, before the scene traps us in — and that frame has to have depth in it. Its
surfaces are unshaded with the night value in the colour: the shed's lamps carry past the
sill, and on this renderer a lit surface in the yard washed out to pale grey no matter
what its albedo was.

`warehouse.floor` and `warehouse.desk_legs` are the names the call scene and the tests
address. The call model supplies the desk slab (`table`); the warehouse supplies the legs
and the light.

## What is still provisional

The two call models are the existing pickup and connected-call performance studies, not
the finished cinematic. The pickup-to-conversation cut still jumps the phone grip: surface
and counter state are made continuous, the pose is not. The mouth is an approximate
audio-driven deformation, not validated lip sync. Captions are optional, off by default,
English only, whole-line rather than word-level, and the setting does not persist.

There is **no gameplay** past the call — no street, menu, city or save.

## Files

| Path | What it is |
|---|---|
| `main.tscn`, `main.gd` | the opening sequence and the hand-off from identity to call |
| `studio_intro_3d.gd` | studio mark and title card, `CLOCK` capture prints |
| `provisional_call.gd` | the call: establishing move, ring, pickup, conversation, captions |
| `warehouse_interior.gd`, `warehouse_scene.gd` | the set |
| `model_recipe.gd` | cooked geometry loader, used when the build has no glTF |
| `assets/brand/` | approved studio mark, wordmark v2, icon, stings |
| `assets/intro/` | the two call models and their audio |
| `asset_records/call/` | cooked geometry of those models (generated; see below) |
| `tests/` | smoke tests |

## The cooked call models, and why they exist

The two call models are 32 MB of binary glTF. Building a call model through
`GLTFDocument` at runtime copies ~40 MB into memory on a phone and takes seconds, so
`tools/cook_call_models.mjs` bakes each one once into `asset_records/call/` — nodes,
bones, animation tracks, and a downscaled PNG base-colour texture. `model_recipe.gd` reads
that back with no glTF involved.

The cooked files are generated, not stored in git: `node tools/cook_call_models.mjs`
rebuilds them from the two `.glb` files in `assets/intro/`. **The packaged download
includes them**; that is why it is 36 MB.

## Tests

Ten `SceneTree` scripts. Run headless from the repository root:

```sh
godot --headless --path game --script res://tests/identity_smoke.gd
godot --headless --path game --script res://tests/provisional_call_smoke.gd
godot --headless --path game --script res://tests/opening_call_smoke.gd
godot --headless --path game --script res://tests/opening_default_timing.gd
godot --headless --path game --script res://tests/call_models_smoke.gd
godot --headless --path game --script res://tests/call_caption_smoke.gd
godot --headless --path game --script res://tests/character_motor_smoke.gd
godot --headless --path game --script res://tests/touch_stick_smoke.gd
godot --headless --path game --script res://tests/title_pass_smoke.gd
```

Each prints `PASS`/`FAIL` per check and a `RESULT:` line; `push_error` also makes the
engine's exit status non-zero where the build supports it.

### Running them in the browser harness

The wasm build used capture here accepts neither `--script` nor a `.gd` as a main scene.
`tools/make_test_scene.mjs` converts each test into a real scene, and the harness repoints
`main_scene` at it:

```sh
node tools/make_test_scene.mjs
node tools/package_godot.mjs
node tools/godot_web/all.mjs "napi.html?boot=tests/scenes/identity_smoke.test.tscn" 110000
```

See `../tools/godot_web/README.md`.

## Verified in the engine, and how

Every frame in `../docs/previews/warehouse/` and
`../docs/previews/opening/title-card-1080.png` was rendered by the real Godot engine —
4.7.2, compatibility renderer, 1080 × 1920 — through the harness in `../tools/godot_web/`,
not by Blender or by hand. Frames are keyed to the game's own printed clock.

What that establishes: the models load and draw, the phases arrive in order, the camera
lands where the desk is, the phone screen renders lit, and the title card reads as the
approved lockup. What it does **not** establish: performance on an iPhone or Android
device, touch behaviour, audio sync as heard, or that the finished cinematic is good.

Two facts about this engine build that shaped the code and are worth not rediscovering:
materials assigned after load only take effect through `material_override` (surface
overrides and surface materials were both silently ignored on the wordmark), and a
0.9-metallic surface is black on this renderer without something to reflect — which is
why the title card bakes its steel gradient into vertex colours rather than relying on
scene lighting.
