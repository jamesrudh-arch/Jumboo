# Blender toolchain — version status, provisioning, and the X11 workaround

## Requirement and current status

V10 §14.2 pins **Blender 5.2.5 LTS**. That exact version is now **provisioned and operational**:

```
$ bash tools/pipeline/blender525.sh --check
BLENDER525 version=5.2.5 LTS addons=8 verts=8->56
BLENDER525 RESULT PASS
```

All game assets in `game/assets/models/` were regenerated with it.

> **Correction to an earlier report.** A previous version of this document recorded Blender 5.2.5 as
> BLOCKED on the grounds that `bpy` ≥ 5.1 ships only CPython 3.13 wheels and no 3.13 interpreter was
> reachable. The first half was true; the conclusion was wrong. The 3.13 interpreter was buildable from
> source, and that route was not investigated before the limitation was reported. It is now built, and
> the pinned Blender version runs. The lesson is recorded here rather than quietly deleted: *"the package
> manager cannot supply X"* is not the same finding as *"X is unavailable"*.

## What is provisioned, and how

`tools/pipeline/blender525.sh` provisions the whole toolchain from what this sandbox can actually reach
(`codeload.github.com`, `pypi.org`, `files.pythonhosted.org`).

| Step | What | Why it was needed |
|---|---|---|
| 1 | **CPython 3.13.0 built from source** | `bpy` 5.1+ publishes cp313 manylinux wheels only. The sandbox ships CPython 3.11 as its sole interpreter. Source comes from codeload; `Parser/parser.c` ships pre-generated so **bison is not required**. |
| 2 | **Wheels fetched by the 3.11 pip** | pip refuses to resolve a cp313 wheel for a running 3.11, so `bpy-5.2.5-cp313-...whl` is pulled from the PyPI JSON API by URL and unpacked directly. |
| 3 | **`zlib` and `_ctypes` compiled against real libraries** | The container has `libz.so.1` and `libffi.so.8` but no development packages. The provisioner fetches the matching zlib 1.2.13 headers from codeload and libffi 3.4.2 headers from codeload, then builds CPython's own modules against the real shared libraries. The glTF exporter needs `ctypes`; zip handling needs `zlib`. |
| 4 | **`bpy` 5.2.5 unpacked** | 867 MB: the real Blender application as a Python module, including the glTF exporter, Cycles, and 8 addons. |
| 5 | **X11 symbol stubs** | See below. |

Verified capability, not just a successful import:

```
verts 8 -> 96 after applying a Bevel modifier   (geometry kernel + depsgraph)
uv_layers 1                                     (UV unwrap)
bones 1                                         (armature creation)
glb 14820 B                                     (glTF 2.0 exporter)
```

### Byte-identical assets across versions

Regenerating the full asset set on 5.2.5 reproduced the 5.0.1 output exactly — for example
`marcus_animated.glb` = **146,476 B** on both. The generators use no version-specific feature, so the
earlier assets were not wrong; they were built by the wrong *version*. They are now built by the pinned
one.

## What is still unavailable, stated precisely

| Capability | Status | Exact reason |
|---|---|---|
| **Blender GUI editor window** | **UNAVAILABLE** | The `bpy` wheel contains `bpy/__init__.so` and support libraries, but **no `blender` executable** (`bpy.app.binary_path` is empty, `bpy.app.background` is `True`, `wm.window_new()` fails with *context is incorrect*). The module is background-only by construction — it is not a repackaged GUI build. The official tarball that *does* contain a GUI executable is on `download.blender.org`, which is firewalled (HTTP 000). |
| **Godot 4.7 graphical editor** | **UNAVAILABLE** | The available Godot binary is a `custom_build` with `--display-driver` listing only `headless`. It has no X11 or Wayland display server, no software rasteriser, and `RenderingServer.get_video_adapter_name()` returns empty. `--display-driver x11` fails outright. |
| **Any X server** | **UNAVAILABLE** | Exhaustive filesystem search finds no `Xvfb`, `Xorg`, `Xephyr`, `Xvnc` or `weston`. No apt route (`deb.debian.org` firewalled, and the process is not root — it is in `sudo` but `CapEff` is `0`). No PyPI or npm package bundles an X server binary. |
| **GPU** | **ABSENT** | No `/dev/dri`. |
| **Chromium headless WebGL** | **UNRELIABLE** | Chromium 131 runs and its GPU process starts with SwiftShader, but the shared-image mailbox path fails (`Buffer handle is null`) and screenshot/`--dump-dom` runs hang until killed. Not used as evidence. |

So: **the pinned Blender version is now met and is doing real production work. The graphical applications
themselves cannot be launched here, and no document claims otherwise.**

## The X11 workaround — exactly what it replaces

`bpy` is a complete Blender build, so it links against X11 libraries even when nothing is drawn. This
container has none of them, so `import bpy` died before any Blender code ran:

```
ImportError: libXrender.so.1: cannot open shared object file: No such file or directory
```

The provisioning script generates one stub shared object and installs it under the filenames the loader
requests: `libXfixes.so.3`, `libXrender.so.1`, `libXi.so.6`, `libXxf86vm.so.1`, `libSM.so.6`,
`libICE.so.6`, `libxkbcommon.so.0`, `libGL.so.1`, `libGLX.so.0`, `libOpenGL.so.0`, `libEGL.so.1`.
The list is probed, not hard-coded: a name is only stubbed if `/lib/x86_64-linux-gnu` does not already
provide it. `libX11`, `libXext` and `libXau` are real here and must never be shadowed — see the two
regression notes below.

### Two stub regressions, and what they cost

Both were found by re-provisioning from scratch on 27 November 2026 after the sandbox reset lost `/tmp`.
The provisioner had passed its own check when it was written, so neither defect was visible from the
`--check` output alone; each one only appears on a *cold* provision.

| # | Symptom | Cause | Fix |
|---|---|---|---|
| 1 | `libXext.so.6: undefined symbol: _XUnlockMutex_fn` | A stub `libX11.so.6` was installed. The real `libX11.so.6.4.0` is present, and the system `libXext.so.6` binds against *its* internals. The stub replaced it on `LD_LIBRARY_PATH`. | Only stub libraries that are genuinely absent. |
| 2 | `xkb_state_update_mask, version V_0.5.0` and later `glFinish` | (a) `xkb*` symbols are versioned; an unversioned export does not satisfy a versioned reference, so a linker version script is required. (b) The script first used `local: *` in a single node, which silently hid every plain stub; then quoted the version name, which GNU ld rejects outright. | Derive the symbol set from bpy's own undefined-symbol table, emit one node per version **plus** a plain node, and emit the version name unquoted. |

Because of (2) the stub step no longer uses the old "stub one symbol, import, repeat" loop: that loop cannot
converge on a versioned symbol, and it silently stopped early whenever the import failed for a different
reason than a missing symbol. The set is now computed in one pass and both symbol families are exported.

**155 symbols** are stubbed for 5.2.5 (130 plain + 25 versioned in the current provision). Every one is a display or input entry point:

| Family | Examples |
|---|---|
| XFixes (cursor) | `XFixesShowCursor`, `XFixesHideCursor` |
| XKB (keymap/compose) | `xkb_state_new`, `xkb_keymap_new_from_string`, `xkb_compose_state_feed`, `xkb_keymap_key_get_syms_by_level` |
| XInput (device list) | `XOpenDevice`, `XListInputDevices`, `XQueryDeviceState` |
| XKB internals / selection | `_XiGetDevicePresenceNotifyEvent`, `XSelectExtensionEvent`, `XkbGetControls` |

All take generic pointer arguments and return `0`.

**What it replaces:** library *filenames* the loader must resolve. **No GL, EGL or X11 function is ever
called** on any path used here, because nothing opens a window.

**What it replaces nothing of:** geometry, modifiers, materials, UV, rigging, animation, Cycles, or the
glTF exporter. Those are Blender's own compiled code inside the wheel and are untouched.

**Why it cannot silently fake a result:** the check does not stop at a successful import. It builds a cube,
applies a Bevel (8 → 56 verts, proving the depsgraph evaluated), and exports a GLB, failing loudly if any
number is wrong. Every shipped asset is then re-imported into Godot and asserted on vertex counts, surface
counts and skeleton binding (`ASSET RESULT PASS`, 20 checks). A stub that broke real work cannot pass both.

**Isolation:** the workaround lives entirely in `tools/pipeline/blender525.sh` and its output directory
(`$BLENDER525_WORK`, default `/tmp/b525`). It is never on `LD_LIBRARY_PATH` for Godot, for the pipeline's
Python modules, or for any other tool. Nothing in `game/` depends on it. Deleting the work directory
affects nothing but the ability to run `bpy` here.

## Reproduce

```bash
bash tools/pipeline/blender525.sh                 # provision (~7 min build) and verify
bash tools/pipeline/blender525.sh --check          # verify only
bash tools/pipeline/blender525.sh --run tools/pipeline/gen_city_blocks.py --out game/assets/models
```

If a provision already exists elsewhere:

```bash
export BLENDER525_PY313=/path/to/python3.13
export BLENDER525_SITE=/path/to/site-packages
export BLENDER525_LIBDIR=/path/to/x11-stubs
bash tools/pipeline/blender525.sh --check
```

`tools/verify.sh` runs this check as a gate step when `BLENDER525_PY313` is set, and prints
`GATE NOTE: ... not checked in this run` otherwise — it never silently passes.

## If a display ever becomes available

With an X server or the official GUI tarball, the graphical editor would be launched as normal. The
project's assets do not depend on it: every asset is generated by the same Python generators, so a GUI
session would be used for inspection and authoring, not for reproducing output. The generators are the
record.

## Stage 4 cold-provision corrections (2026-11-27)

A fresh environment run of `tools/pipeline/blender525.sh --provision` caught cold-start defects that a warm
`/tmp/b525` check had missed. They were corrected in the provisioner before continuing character production:

- CPython `make install` provides `python3.13`, while the script expected `python3`; the script now normalizes
  that executable name before continuing.
- The handwritten zlib shim omitted APIs CPython 3.13 uses. The script now uses matching upstream zlib 1.2.13
  headers from codeload, paired with the system `libz.so.1`.
- The generated libffi header had an unresolved `@HAVE_LONG_DOUBLE@`, and `_ctypes` omitted the installed
  `pyconfig.h` include path and passed a source directory as a linker input. The placeholders/includes/link
  arguments are now resolved explicitly.
- The undefined-symbol matcher omitted `_Xi*`, which made the XInput stub set incomplete. It is now covered;
  the current set is 130 plain plus 25 versioned symbols.
- The provisioner changed into its work directory before its final check and invoked `$0` relatively. It now
  invokes the absolute repository path and falls back to `pip3` when the default `/tmp/gdvenv/bin/pip` is absent.

The corrected run reports `BLENDER525 version=5.2.5 LTS addons=8 verts=8->56` and
`BLENDER525 RESULT PASS`, including a real GLB export. Optional Draco and MeshOptimizer bridge warnings remain
because those optional libraries are absent; they are not needed for this non-Draco test asset. The `bpy`
build is headless-only; it is not represented as the Blender GUI editor.
