# Development environment recovery — Run 11

**Status: RESOLVED.** Import and launch are reproducible from a fresh clone, verified below.

This document exists because the project could not import at all. The previous agent recorded it as
"the cache does not rebuild in this sandbox" and stopped there. That assumption was wrong, and the
true cause was something else entirely.

## 1. Environment (exact)

| item | value |
|---|---|
| Godot | `4.7.stable.custom_build.5b4e0cb0f` (2026-06-17), patched Vulkan headless build at `/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64` |
| Renderer | `mobile` (project setting), Vulkan on SwiftShader ICD `/tmp/swiftshader/vk_swiftshader_icd.json` |
| Blender | `bpy 4.2.0` in-wheel, driven through `tools/blender/blender_env.sh` (`$BLENDER_PY`) |
| OS | Linux 6.1.158 x86_64, 2 vCPU, 3 GB RAM |
| X / display | none. `--headless` only. There is no GUI Blender and no display server. |

Reproduce with:

```bash
. tools/runtime/godot_env.sh      # Godot binary + Vulkan ICD + X stubs
. tools/blender/blender_env.sh    # bpy interpreter, X stubs, libpreload
```

## 2. The import failure, and its real cause

### Symptom
```bash
godot --headless --import --path game     # exit 0, but 0 .scn files
godot --headless --editor --quit-after N  # stalls at update_scan_actions 99%, 0 .scn
```
The game then failed at runtime on every model:
```
ERROR: Cannot open file 'res://.godot/imported/marcus_animated.glb-…scn'
ERROR: Failed loading resource: res://assets/models/marcus_animated.glb
```

### Hypotheses that were WRONG — do not revisit
* "The project is too big for the sandbox." A minimal control project imported fine, and so does the
  full project once the real cause is removed. Project size was never the issue.
* "Vulkan/SwiftShader is broken." Vulkan renders fine; `--headless --import` does not even use it.
* "`--quit-after` is too short." It counts frames, and the scan *does* finish.
* "Only the editor's `filesystem_cache10` is stale." Deleting it changed nothing.

### Two real causes

**Cause 1 — a `.blend` file inside the scanned tree aborts the whole import pass.**

```
ERROR: Blender path is invalid or not set, check your Editor Settings.
       Cannot configure blender path in headless mode.
   at: query (modules/gltf/editor/editor_scene_importer_blend.cpp:552)
```

`game/assets/source_blend/marcus_sourced.blend` is tracked in the repository. Godot scans it, the
Blender scene importer cannot configure without a Blender path, and that failure terminates the import
run before any other asset is processed. Every other asset silently waits forever.

Proven by controlled experiment on a fresh clone of the same commit:

| checkout state | `.scn` produced | imported files | Importing passes |
|---|---|---|---|
| as committed (`.blend` present) | **0** | 0 | **0** |
| `.blend` removed | **39** | 2074 | 45 |
| `.blend` present, `.import` files deleted | **0** | 0 | 0 |

Fix: `game/assets/source_blend/.gdignore`. The Blender source stays in the repository — it is required
project material — but is excluded from the import scan. This is the canonical Godot mechanism and
does not delete or move anything.

**Cause 2 — stale `.scn` files carrying external texture paths.**

With imports running, the district blocks still loaded with `surfaces=33 textured=0` and threw
`Resource file not found: res://assets/models/crown_street_crown_street_tile_*.png`. Those paths exist
only transiently: an earlier tiling bake wrote PNGs into `assets/models/`, the GLBs embedded them, and
the PNGs were later removed. Godot's `.scn` for each block had cached the *external* references from
that bake, so the blocks had no textures even though the GLBs carry embedded images.

Fix: delete the district `.glb.import` files and their `.scn`, then re-import. After that every block
reports `textured == surfaces`:
```
ERROR: Resource file not found: res://assets/models/crown_street_crown_street_tile_…
  -> (none)
SCAP meshes=5 surfaces=33 textured=28   (the 5 shortfall was Marcus, a separate asset)
```

## 3. Reproducible procedure

```bash
git clone --branch arena/ebb627c6-jumboo https://github.com/jamesrudh-arch/Jumboo.git
cd Jumboo
. tools/runtime/godot_env.sh
godot --headless --import --path game          # 38-39 .scn, 470-2074 files
godot --headless --rendering-driver vulkan --path game --quit-after 120
```

### Fresh-checkout verification (sparse clone of the pushed commit `1935d9f`)

```
git clone --filter=blob:none --no-checkout ...   # game/, scripts/, scenes/, data/, models
godot --headless --import --path game
  EXIT=0   scn=38   imported_files=470   Importing=40

godot --headless --rendering-driver vulkan --path game --quit-after 120
  LAUNCH EXIT=0
  ERROR: A surface was not created for the screen.     <- headless swapchain, not a game error
  ERROR: A swap chain was not created for the screen.  <- same
```

Both acceptance gates also pass **in that fresh clone**, not just in the working tree:

```
DISTRICT SURFACE RESULT PASS checks=140 blocks=24
OPENING RESULT PASS checks=31
```

This is the "fresh project checkout can import and launch" demonstration the directive requires. It is
not inferred from a minimal test project.

## 4. What is still not possible here

* **No graphical Godot editor.** There is no display server, so the editor UI cannot be used as a
  fallback path. Headless import is the only route, and it now works.
* **No GUI Blender.** `bpy` runs headless; EEVEE-Next cannot initialise (no GL 4.3 context), so Cycles
  CPU is the only render engine.
* **Device performance is UNVERIFIED.** Draw calls, GPU memory, texture residency and frame time on
  iPhone 16 / 13 mini cannot be measured on SwiftShader. Recording raw numbers from this sandbox would
  be fabrication; the status stays UNVERIFIED until real hardware is available.

## 5. Operational rules learned (keep these)

1. **Never delete `game/.godot/imported/`** — recover by fixing the cause and re-importing instead.
2. **A `.blend` in the scanned tree blocks all imports.** Keep authoring sources `.gdignore`d.
3. **After changing a texture pipeline, delete that GLB's `.import` and `.scn`.** The cached scene can
   keep stale external texture paths even when the GLB embeds its images.
4. **`--quit-after` counts frames, not seconds.** It is not a mechanism for waiting on imports.
5. **Verify imports by counting `.scn` files**, never by exit code. `--import` exits 0 when it does
   nothing at all.
