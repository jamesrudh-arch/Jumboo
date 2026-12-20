# Blender, headless, in a container with no GPU and no X

This is how `bpy` — Blender as a Python module — was made to run here, because the
pipeline's next stage (per-phalanx hand weights, per-feature face weights) is
weight-painting, and it was written off as "a Blender-editor job that cannot be done in a
headless environment". That was wrong, and the correction matters: it is not the *editing*
that is refused, it is the *window*. Background mode never opens one.

## What now works

```sh
export LD_PRELOAD=/tmp/blendlibs/libgenerated.so
export LD_LIBRARY_PATH=/tmp/blendlibs:/tmp/bpyx/bpy/lib
export PYTHONPATH=/tmp/bpyx:/tmp/np
python3 -c "import bpy; print(bpy.app.version_string)"          # 4.2.0
```

The glTF importer is not enabled in a factory-reset module, and needs numpy, which the
module does not ship:

```python
import bpy, addon_utils
bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("io_scene_gltf2", default_set=True)
bpy.ops.import_scene.gltf(filepath="assets/characters/marcus/marcus_hands_fixed.glb")
```

Verified: it opens the rig — `Armature`, 54 bones, `char1` at 167,662 vertices with 54
vertex groups. That is the whole thing needed to inspect and repaint weights.

## Why it took stubbing, and why stubbing is right

`bpy`'s binary lists fourteen shared libraries as NEEDED that this image lacks — libGL,
libXrender, libcuda, libxkbcommon and so on. `apt-get install libxrender1` needs a package
mirror and root, and neither exists here. But background mode never creates a GL context
and never talks to a GPU, so those libraries are dead weight at *import* time. glibc binds
them lazily, so a shared object that exports the right *names* satisfies the loader as long
as nothing calls them. If anything does call one, the process dies loudly at that call
instead of silently producing a wrong render — the failure mode you want.

`/tmp/blendlibs/gen.py` builds that stub iteratively: stub one missing symbol, retry the
import, repeat. It converged at **36 symbols**. Three flavours need different handling —
plain functions (`void name(void) {}`), data (a `PyTypeObject`, a `va_list` → `char name[64]`),
and versioned symbols, which need a linker version script so the stub exports the exact
version the binary asks for.

Two details that cost time:

- The stub must be **`LD_PRELOAD`ed**, not merely on `LD_LIBRARY_PATH`. On the path alone
  the import fails with `undefined symbol: XFixesShowCursor`, which reads like a missing
  stub but is a load-order problem.
- Factory-reset disables `io_scene_gltf2`, and the importer then dies on a missing `numpy`
  rather than saying the addon is off. Both have to be fixed before a rig will open.

## What this is not

It is not a renderer, and it is not verification of anything on a device. It is a geometry
and weight tool. What it unlocks is exactly what the pipeline lists as stage 1: measuring
and repainting weights, and re-exporting a `.glb` that then gets checked in the *game*
engine — where the real judge is, as always, a frame.
