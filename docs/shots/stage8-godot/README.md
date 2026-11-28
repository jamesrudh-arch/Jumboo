# Stage 8 — Godot build, run in a real engine

The Godot project was executed on a **real Godot 4.7.2 engine** compiled to wasm32
(`@ringozz/godot-web-wasm32`, 17 MB wasm), booted in headless Chromium with SwiftShader.

- `game.pck` was built from `game/` by `tools/package_godot.mjs` (30 files, 40.4 MB).
- The engine logged `pack 40.4 MB` then `engine ready`.
- All three frames (`00-t2s.png`, `01-t6s.png`, `02-t12s.png`) are **the same dark rectangle**:
  the `libgodot` build instantiates the wasm module but does not start a main loop on its own.

So: the pack format is valid (the engine mounted it without complaint), but the frames are
**not evidence of anything rendered**. No visual judgement has been made from this stage, and
none should be.

Remaining options, in order of cost: `@ringozz/godot`'s JS bindings call
`libgodot_create_godot_instance` + `iteration()` explicitly and would pump the engine; or build a
native headless Godot, which needs a CDN this environment cannot reach.
