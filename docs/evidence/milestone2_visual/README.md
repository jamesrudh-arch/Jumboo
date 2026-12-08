# Milestone 2 visual evidence

Real frames of the game, captured from the live wasm build. 1280x720. These are
`canvas.toDataURL()` taken after the engine presented a frame, so they are the engine's own WebGL2
output and not a mock-up.

## Reproduce

```
node tools/pipeline/sync_web_assets.mjs
node tools/pipeline/build_pack.mjs          # REQUIRED - see the warning below
pkill -f '[s]erve\.mjs'
export LD_LIBRARY_PATH=/tmp/chromium-libs/lib:$LD_LIBRARY_PATH
SHOTS_DIR=/tmp/shots PROBE_PORT=8615 timeout 900 \
  node tools/lab/visual_capture.mjs tests/visual_acceptance.tscn 420 18
```

Run time is about 8 minutes. `PROBE_PORT` must be free; a stale `serve.mjs` will block it.

> **`build_pack.mjs` is not optional.** The harness boots `tools/godot_web/game.pck`, not the source
> tree. On 2026-11-27 a set of frames was captured against a pack built hours earlier: the fixes being
> verified were not in it, and the frames silently described old code. Any change under `game/` must be
> followed by a rebuild or the capture is meaningless.

## What the run prints

- `VISUAL district <name> bound45=N animated45=N` — the crowd within 45 m, and how much of it animates.
  Note this counts characters that are *scheduled* to animate, which after the 2026-11-27 scheduler fix
  is every character that has written at least one pose. The pose actually being written is what a
  frame shows; `SIMTEST static_character_frozen_out_of_bind_pose` is the guard for it.
- `VISUAL closeup <district> model=<model>` — a pedestrian close-up.
- `MATAUDIT <model> materials=N with_texture=N` — texture state **from inside the runtime**.
- `PLACEHOLDER <district> char_only=N both=N prim_only=N` — proves no pedestrian is drawn twice.
- `VISUAL DONE` — all six districts were visited.

## Rendered limits

The renderer is SwiftShader, a CPU rasteriser. These frames prove geometry, materials, skinning,
lighting and composition. They prove **nothing** about frame rate, Metal shading precision or thermal
behaviour on a phone. Device acceptance is `docs/DEVICE_TEST_PLAN.md`.
