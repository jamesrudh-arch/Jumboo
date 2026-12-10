# Godot 4.7 in-engine rendering — VERIFIED in this environment

**Result: PASS.** Godot 4.7 stable creates a real Vulkan device (SwiftShader software rasteriser) and
renders 3D scene geometry with PBR materials, directional lighting and ambient environment, producing a
native 800x600 PNG. No GPU, no `/dev/dri`, no X11 server, no Wayland compositor.

![render](01_godot_vulkan_render_proof.png)

Evidence: `01_godot_vulkan_render_proof.png` (800x600, 21,588 B) produced by `godot_vulkan_render_proof.gd`
running under `--headless --rendering-driver vulkan`.

## What the image proves

- `RenderingDevice` was created: `SwiftShader Device (Subzero)`.
- The RD renderer (`RendererCompositorRD`) is the active rasterizer, not the dummy one.
- 3D geometry draws: a `BoxMesh` and a `SphereMesh` with `StandardMaterial3D`, ground `PlaneMesh`.
- Lighting evaluates: the directional light produces a specular highlight on the metallic sphere.
- Environment background and ambient light apply.
- Pixels are read back from the viewport render target and written to disk.

## Why it did not work before

Three independent blockers, all now solved:

1. **No Vulkan implementation existed.** SwiftShader was extracted from the Chromium bundle already on disk
   (`swiftshader.tar.br` -> `libvk_swiftshader.so`, `libvulkan.so.1`, ICD JSON).
2. **The Godot binary had no rendering drivers.** Rebuilt from source with
   `vulkan=yes opengl3=yes x11=yes use_sowrap=yes` (51 min, 2 cores). The previous build had
   `x11=False wayland=False`, which registers only `dummy`.
3. **The headless DisplayServer hardcodes the dummy rasterizer.** Patched
   (`tools/runtime/godot-headless-vulkan.patch`): registers `vulkan` as a headless rendering driver,
   creates a `RenderingContextDriverVulkan`, calls `RenderingDevice::initialize(ctx, INVALID_WINDOW_ID)`
   so **no main surface is needed**, creates an explicit screen, and makes `RendererCompositorRD` current
   instead of `RasterizerDummy`.

## Known caveats - recorded, not hidden

- `ERROR: A surface was not created for the screen` and `A swap chain was not created for the screen` are
  logged. They are expected: there is no window to present to. Rendering to offscreen targets is unaffected,
  and the read-back proves it. This is why the root viewport is not a valid read-back target and a
  `SubViewport` of explicit size is used.
- SwiftShader is CPU rasterisation. It is correct, not fast: it does not measure real device performance.
  **Frame-time and mobile budget measurement remain BLOCKED** until a GPU exists.
- This does not constitute iPhone 16 / 13 mini device acceptance (R1.6 1.7 step 8) and is not presented as
  such.

## Reproduce

```bash
export VK_ICD_FILENAMES=/tmp/swiftshader/vk_swiftshader_icd.json
export LD_LIBRARY_PATH=/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs:$LD_LIBRARY_PATH
/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64 \
  --headless --rendering-driver vulkan --path /tmp/gdrender --script proof.gd
```
