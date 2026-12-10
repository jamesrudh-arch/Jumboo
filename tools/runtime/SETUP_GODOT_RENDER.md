# Godot rendering runtime — how this environment renders without a GPU or display server

Status: **VERIFIED WORKING**. Godot 4.7 stable creates a real Vulkan rendering device and renders scene
geometry in this sandbox, which has no GPU, no `/dev/dri`, no X11 server and no Wayland compositor.

## What was wrong before

The machine has no Vulkan ICD, no Mesa, and no X or Wayland server. The Godot binary that existed here had
been built with `x11=False wayland=False`, so it could only register `dummy` as a rendering driver - it
could execute GDScript but never create a rendering device. That is why earlier runs produced no in-engine
frames.

## What makes it work

1. **Software Vulkan.** SwiftShader (`libvk_swiftshader.so` + `libvulkan.so.1` + an ICD JSON) was extracted
   from the Chromium software-rendering bundle already present at
   `/tmp/nm/@sparticuz/chromium/bin/swiftshader.tar.br`. `vkCreateInstance` + `vkEnumeratePhysicalDevices`
   return one physical device.

2. **A Godot build that exposes it.** Godot 4.7 stable was rebuilt from source with
   `vulkan=yes opengl3=yes x11=yes use_sowrap=yes`. This produces `DisplayServerX11` and the Vulkan driver.

3. **A small engine patch.** The stock headless DisplayServer hardcodes `RasterizerDummy::make_current()`
   and registers only the `dummy` rendering driver, so `--headless` could never render even with a working
   GPU. `tools/runtime/godot-headless-vulkan.patch` adds `vulkan` to the headless driver list and creates a
   `RenderingContextDriverVulkan` + `RenderingDevice` with **no window** - Godot then renders into offscreen
   render targets instead of presenting to a surface. Surfaces are only needed to present to a window, which
   is why this works with no display server at all.

## Verified output

```
PROBE engine=4.7-stable (custom_build)
PROBE main_rd=<RenderingDevice#...>
PROBE device_name=SwiftShader Device (Subzero)
PROBE RESULT OK
```

Binaries are rebuilt at `/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64`; SwiftShader and the
`libX*` symbol stubs live in `/tmp/swiftshader` and `/tmp/xstub2`.

## Reproduce

```bash
export VK_ICD_FILENAMES=/tmp/swiftshader/vk_swiftshader_icd.json
export LD_LIBRARY_PATH=/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs:$LD_LIBRARY_PATH
/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64 \
  --headless --rendering-driver vulkan --path <project> --script <script.gd>
```

Note: `--headless` is what selects the (patched) headless display server; without it Godot tries X11 and
crashes for want of a server.
