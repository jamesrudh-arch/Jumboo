# Run 13 — toolchain reconstruction and the district render path

## Why this run exists

The sandbox was reset between sessions. `/tmp` is not snapshotted, so both pinned toolchains were gone:

- Blender 5.2.5 LTS — `/tmp/b525` (the `bpy` wheel plus its stub libraries) did not exist.
- Godot 4.7 stable — `/tmp/godot-src-probe` had been deleted during a disk-space clean-up in the same
  session, taking the only patched binary with it.

`tools/verify.sh` reported `GATE BLOCKED: no Godot` and, once Godot was back, `GATE FAIL` on the district
night grade. Both have been repaired. The repairs are recorded here because **two of them were latent
defects in the provisioning scripts, not just missing artefacts** — the scripts had only ever been run
against a warm `/tmp`, so neither defect could show up.

## What was actually wrong

| # | Symptom | Root cause | Where fixed |
|---|---|---|---|
| 1 | `pip download bpy==5.2.5` → "no matching distribution" | pip's `--platform manylinux2014_x86_64` filter does not match bpy's `manylinux_2_28` wheel | `tools/pipeline/blender525.sh` |
| 2 | `libXext.so.6: undefined symbol: _XUnlockMutex_fn` | the stub step installed a fake `libX11.so.6` over a library the container really has | `tools/pipeline/blender525.sh` |
| 3 | `xkb_state_update_mask, version V_0.5.0` | `xkb*` imports are *versioned*; an unversioned stub never satisfies them. The old "stub one symbol, retry" loop cannot converge. | `tools/pipeline/blender525.sh` |
| 4 | `glFinish` undefined | the symbol filter only matched `glX`/`glu`, not core `gl` | `tools/pipeline/blender525.sh` |
| 5 | Godot patch would not apply | the patch was generated as a diff between two `/tmp/...bak` files, with absolute paths | `tools/runtime/godot-headless-vulkan.patch` |
| 6 | **`Parameter "t" is null` — every district capture came back empty** | the headless patch created a Vulkan device but never called `RendererCompositorRD::make_current()`, so `RenderingServerDefault::_init()` still built the **dummy** rasterizer | `tools/runtime/godot-headless-vulkan.patch` |
| 7 | captures saved at **64×64** | `DisplayServerHeadless::window_get_size()` returns `Size2i()`; `Main::setup2()` sizes the root Viewport from it, so it fell back to its 64×64 minimum | `tools/runtime/godot-headless-vulkan.patch` |
| 8 | build script unusable on a clean machine | it began with `cd /tmp/godot-src-probe` | `tools/runtime/build_godot_vulkan.sh` |

Defects 6 and 7 are the reason the district gate failed. **They were not new breakage from the reset** —
they are a defect in the patch that has been in the tree since it was written. It went unnoticed because
`verify.sh` had not been run far enough to reach the district gate in recent runs, and the earlier
`docs/evidence/godot/GODOT_RENDER_CAPABILITY.md` probe only asserted that a `RenderingDevice` existed
(`PROBE main_rd=<RenderingDevice#...>`), which is true even when the compositor is dummy. A device existing
is not the same as the device being used. That probe has been extended to render and read back a frame.

## Evidence

`evidence/districts/*.png` — six districts, 1280x720, captured through the real `mission.tscn` and the
player's own `Camera3D`, one process per district.

```
district     mean   p01   p99       size  verdict
ashfield     66.8    24   136   1280x720  PASS
harbor       67.6    23   147   1280x720  PASS
neon         60.9    20   234   1280x720  PASS
hollows      64.9    23   130   1280x720  PASS
foundry      59.0    20   126   1280x720  PASS
crown        76.2    25   154   1280x720  PASS
DISTRICT LIGHT RESULT PASS 6/6 districts within the night grade
```

For contrast, the run-11 captures that the gate was built to reject measured `foundry mean=32.5 p01=7`.
The districts were always rendering geometry; what they were not doing is being *lit*, and the earlier
64x64 and null-texture failures had been hiding that difference.

## Toolchain versions as verified in this run

```
BLENDER525 version=5.2.5 LTS addons=8 verts=8->56
BLENDER525 RESULT PASS
Godot Engine v4.7.stable.custom_build
PROBE device_name=SwiftShader Device (Subzero)
PROBE RESULT OK
```
