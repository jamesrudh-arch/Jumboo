# Toolchain: Blender 5.2.5 LTS and Godot 4.7.2

This document is the authoritative record of how the two required applications are obtained, proved and
used. It is enforced by `tools/pipeline/toolchain_preflight.py` and declared in
`tools/pipeline/toolchain_manifest.json`.

## BLENDER AND GODOT TOOLCHAIN PRECONDITION

**No agent begins any Blender- or Godot-dependent work without first running the preflight.**

```
python3 tools/pipeline/toolchain_preflight.py
```

The preflight must print nine separate results and end with `PREFLIGHT RESULT PASS results=9 fails=0`.
Each is proved by real execution, never by a file existing:

| Result | What has to be true |
|---|---|
| `blender_discovery` | a CPython 3.13 interpreter imports the `bpy` module |
| `blender_version` | it reports the version V10 pins: `5.2.5` |
| `blender_execution` | it creates geometry, applies a modifier and exports a GLB > 1 kB |
| `godot_discovery` | a `godot` binary is found at `GODOT_BIN` or on PATH |
| `godot_version` | it reports the exact version the project targets: `4.7.2` |
| `godot_execution` | it runs a script and reports a result from inside the engine |
| `project_import` | the import cache builds and the clip library is present |
| `runtime_execution` | `res://scenes/mission.tscn` boots and yields a `Skeleton3D` |
| `rendering_capability` | a real raster PNG is produced by the renderer |

If any result is FAIL the preflight exits non-zero. The caller must then run the recovery route from the
manifest (`bash tools/pipeline/blender525.sh`) **before** continuing with dependent work.

### Standing rules

These exist because each one has been violated here and the violation cost more than the rule:

1. **A missing application is not a conclusion.** `which blender` returning nothing, or a `bpy` import
   failing because a library is absent, means "run the provisioning route", not "Blender is unavailable".
   Finding an application unavailable in one sandbox has never been an acceptable final outcome.
2. **Never substitute a Python script for real Blender processing.** A script that computes what Blender
   *would* compute is not evidence that the asset was processed. Blender's own rest matrices, pose
   matrices and glTF exporter are the measurements that count.
3. **Never substitute a static check for Godot runtime execution.** A grep over a file is not a render.
   A headless import is not proof that the visual result is correct.
4. **Never claim an application ran without execution evidence.** The evidence is its own version string
   plus the artefact the operation produced.
5. **Never retry the same failed route without changing a condition.** If an import fails, read the
   symbol or the version that failed; the second attempt must differ from the first.
6. **Never downgrade the required version.** V10 pins these versions. 5.0.1 or 4.5 are not "close enough"
   and the preflight reports them as FAIL, not as a note.
7. **Never report a milestone complete while an application-dependent requirement is unverified.** The
   status for such a requirement is UNVERIFIED, never PASS.

## Blender 5.2.5 LTS

`tools/pipeline/blender525.sh` provisions the exact build. It builds what the sandbox lacks instead of
declaring the version out of reach:

1. CPython 3.13 from source (`codeload.github.com`), using the pre-generated `Parser/parser.c`.
2. `zlib` and `_ctypes` against the system `libz.so.1` / `libffi.so.8` (the headers are absent).
3. `bpy==5.2.5` from PyPI — wheel `bpy-5.2.5-cp313-cp313-manylinux_2_28_x86_64.whl`.
4. `numpy`, `cattrs`, `attrs`, `typing_extensions` (`pip download --python-version 3.13`).
5. X11/GL symbol stubs generated from `nm -D --undefined-only` over the `bpy` shared objects.

Environment overrides: `BLENDER525_WORK`, `BLENDER525_PY313`, `BLENDER525_SITE`, `BLENDER525_LIBDIR`,
`BOOT_PIP`.

```
bash tools/pipeline/blender525.sh --check      # verify a provision
bash tools/pipeline/blender525.sh --run tools/pipeline/retarget_ual_worldspace.py -- out.glb
```

Why the stubs cannot fake a result: a stub returns 0 for a display symbol such as `glXCreateWindow`. It
cannot synthesize a vertex, evaluate a modifier, or produce a rotation curve. `docs/BLENDER_TOOLCHAIN.md`
records exactly which symbols are stubbed and why.

### Known traps, each found the hard way

- **`pip install` under the built CPython 3.13 always fails** (no `ssl` module). Use any other pip to
  `download --python-version 3.13` and unzip the wheels into the site directory.
- **`bpy` additionally needs `_XiGetDevicePresenceNotifyEvent`**, beyond the `nm`-derived set, in both
  `gen.c` and the unnamed `LEVERAGE_0` node of the version script.
- **Blender 4.4+ slotted actions**: `bpy.data.actions.new()` creates no slot, so `animation_data` binds
  nothing and every `keyframe_insert` is silently discarded — the export is then byte-identical to the
  previous one. Create the slot and assign `action_slot`.
- **Never name a rebuilt action the same as an action already in the scene.** Blender renames the new one
  to `X.001`; both export, the consumer keeps the first, and a correct fix looks like it did nothing.
- The `requests` import error and the `EXTENSIONS_OT_repo_sync already registered` warning are benign
  addon-loader noise.

## Godot 4.7.2

`GODOT_BIN` must point at a 4.7.2 editor binary. A `4.7.stable` build is not 4.7.2.
`tools/runtime/build_godot_vulkan.sh` fetches the 4.7.2-stable source tag, applies the committed
headless Vulkan patch and builds it; the bootstrap attempts this route when no exact version is found.
The build needs SCons, a C++ toolchain and the dependencies below. Set `SCONS`, `GODOT_SRC` and
`GODOT_BUILD_JOBS` as needed. The existing sandbox also uses `/tmp/pcbin` and dependency prefixes
(`/tmp/zlib-prefix`, `/tmp/expat-prefix`, `/tmp/drm-prefix`); those are not provisioned by this
script. Clean-machine recovery of those dependencies and the SwiftShader/X11 runtime remains
**UNVERIFIED**, not a claim of fresh-clone reproducibility. Headless runs need a named Vulkan device and the X11
stubs:

```
export GODOT_BIN=/path/to/godot.linuxbsd.editor.x86_64
export VK_ICD_FILENAMES=/tmp/swiftshader/vk_swiftshader_icd.json
export LD_LIBRARY_PATH=/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs
```

**The import cache is a trap.** `load()` and `GLTFDocument` read the imported `.scn`, not the `.glb`. A
freshly written GLB is invisible to the next gate until `--import` runs again (~27 s). A gate that
"passes" straight after an asset edit is usually reading the previous build; a solver that measures
without re-importing stacks its correction on top of itself. Run `--import` after any asset change, and
before any measurement whose input was just written.

## Reproducing from a clean clone

1. `git clone` the branch and `cd` into it.
2. `bash tools/pipeline/blender525.sh` (only if the provision is absent; it takes several minutes).
3. `export GODOT_BIN=<a 4.7.2 binary>` plus the two variables above.
4. `python3 tools/pipeline/toolchain_preflight.py` — expect `PREFLIGHT PASS results=9 fails=0`.
5. `bash tools/verify.sh` — the full gate set.
6. `python3 tools/pipeline/build_asset_manifest.py --verify` — provenance.

No step depends on the working directory of whoever made the assets, and no application binary is
committed to this repository. The manifest, the bootstrap and the preflight are.

## Version-check correction

Earlier preflight versions incorrectly accepted `4.7.stable.custom_build` as 4.7.2 by checking
only major/minor. Those reports are not proof of the required version. The preflight now checks
the complete version and requires successful process exit; prior 4.7 measurements remain evidence
only for that build. The historical preflight image (748904 bytes, SHA-256
`5f188b61bf8bc817bed774e378e4f8b90d5b1aa9fe4bd9a72e8532d54e3811dd`) was a temporary raster,
not visual acceptance evidence. New preflight renders default to `/tmp` and can be redirected with
`PREFLIGHT_RENDER_OUT`.
