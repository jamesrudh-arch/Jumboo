# Engine and acquisition status — measured, 6 December 2026

Every claim here was produced by running something, not by assuming it.

## 1. What engine actually runs

| Question | Answer | How it was established |
|---|---|---|
| Is a Godot editor binary available? | **No** | `which godot` empty; only `/home/user/godot-bin/godot.zip` (0 bytes) |
| Is it downloadable? | **No** | `release-assets.githubusercontent.com` refuses TLS (`SSL_ERROR_SYSCALL`); it is not on the allowlist |
| Is a runtime available? | **Yes** | `tools/godot_web/vendor/` — npm `@ringozz/godot-web-wasm32`, the real engine compiled to WASM |
| Which engine version? | **4.8-rc (custom_build cc9694609)** | engine's own banner at boot. **Not 4.7.2** — the wrapper is labelled 4.7.2 but the embedded engine reports 4.8 |
| Does it boot our project? | **Yes** | `BOOT engine=4.8-rc / renderer=mobile / scene_ready / frames=12 / BOOT ok` |

## 2. The WebGPU constraint — the hard limit

The runtime is a **WebGPU-only build**. Verified by its own error output:

```
ERROR: WebGPU: Failed to get pre-initialized device. Ensure JS shell calls navigator.gpu.requestDevice() before WASM.
ERROR: WebGPU: failed to initialize the rendering context.
ERROR: Unable to create DisplayServer, all display drivers failed.
```

This sandbox exposes **no WebGPU adapter**. Tested `navigator.gpu.requestAdapter()` under four flag
sets — plain, `--use-webgpu-adapter=swiftshader`, Vulkan/SwiftShader, and Dawn unsafe-apis:

| Flags | Result |
|---|---|
| `--enable-unsafe-webgpu` | `adapter null` |
| `+ --use-webgpu-adapter=swiftshader` | `adapter null` |
| `+ --enable-features=Vulkan --use-vulkan=swiftshader` | `adapter null` |
| Dawn `allow_unsafe_apis` | `adapter null` |

WebGL 2.0 works, but this engine build cannot use it — it is WebGPU or nothing.

**Consequence: no rendered frame can be produced in this environment.** Not a code problem, not
fixable from here. What *does* run is the complete engine with `--headless`: scene tree, GDScript,
physics, signals, timers, input action map. That is what is tested below, and it is the only thing
claimed.

## 3. How files reach the engine

There is no editor, so no `.pck` can be exported, and a hand-written `GDPC` container (v2 and v3
headers, engine fields 4.7.2 and 4.8) is **not** accepted — `Cannot open file 'res://main.tscn'`.

What works: every project file is copied into the engine's virtual filesystem before boot, then
`--path /`. Verified: `vfs-files 4` → `BOOT scene_ready children=4` → `BOOT ok`.

## 4. Asset acquisition — every marketplace is unreachable

`curl` against each, with the same result:

| Source | HTTP |
|---|---|
| kenney.nl | blocked |
| poly.pizza | blocked |
| opengameart.org | blocked |
| quaternius.com | blocked |
| cgtrader.com | blocked |
| sketchfab.com | blocked |
| sonniss.com | blocked |
| freesound.org | blocked |

Only `github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org` and `pypi.org`
resolve. **No third-party model, texture or sound can be downloaded in this environment.**

Therefore this build uses **procedurally generated geometry authored in GDScript** — every box,
cylinder and material is written by hand in the project and is original work. No placeholder is
presented as a downloaded asset, and no acquisition record is invented.

## 5. What that means for the deliverable

Honest position:

- **Gameplay logic can be built and proven.** Scene tree, controller, camera, interaction, state.
- **Appearance cannot be seen here.** Geometry and materials are authored, but no frame is rendered.
- **Where visual verification is needed, it must come from a machine with WebGPU** — which is exactly
  the iPhone/Xogot target the project is being built for.

## 6. The verification harness

`tools/pipeline/run_engine.mjs` — boots the project in the real engine, pumps a fixed number of
frames, collects engine stdout, and **exits non-zero** on any engine error, any missing expected
string, or an unfinished run. A silent pass is impossible.

It immediately found a real defect in the pre-existing boot script: `cam.look_at()` was called
before the camera was added to the tree, producing
`Node not inside tree. Use look_at_from_position() instead.` That is fixed in the new code.
