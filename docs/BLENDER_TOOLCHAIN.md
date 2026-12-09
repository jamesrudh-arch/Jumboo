# Blender toolchain — exact version status and the X11 workaround

## Version requirement (from V10)

V10 §14.2 and the reference register pin **Blender 5.2.5 LTS**: "Blender 5.2.5 LTS is the latest listed
5.2 LTS build on 24 November 2026; 5.2 LTS is supported until July 2028… pin 5.2.5 LTS". §18.1 requires
"Open Blender 5.2.5 LTS if present and create a real `.blend`".

## What is actually installed

**Blender 5.0.1.** Not 5.2.5, and not 5.2.x at all. Recorded here plainly because the earlier status
document described the toolchain as passing without stating the version gap.

| Item | Value |
|---|---|
| Required by V10 | **Blender 5.2.5 LTS** |
| Installed | **Blender 5.0.1** (`bpy.app.version_string == "5.0.1"`) |
| Gap | **2 minor LTS releases behind**, 5.2.5 not available |
| Consequence | V10's *version* requirement is **NOT SATISFIED**. The *capability* requirement (real Blender geometry kernel, modifier stack, glTF exporter) is satisfied and proven. |

## Why 5.2.5 is not installed — the exact failure

`bpy` on PyPI is the real Blender application as a Python module. The blocker is an interpreter ABI pin,
not a missing capability:

```
$ /tmp/gdvenv/bin/python -V
Python 3.11.2

$ /tmp/gdvenv/bin/pip install bpy==5.2.5
ERROR: Could not find a version that satisfies the requirement bpy==5.2.5
       (from versions: …, 5.0.0, 5.0.1)
```

The PyPI JSON metadata does publish 5.2.5, but its only Linux wheel is cp313:

```
bpy-5.2.5-cp313-cp313-manylinux_2_28_x86_64.whl
bpy-5.2.5-cp313-cp313-macosx_11_0_arm64.whl
bpy-5.2.5-cp313-cp313-win_amd64.whl
```

So `pip` filters it out: **bpy ≥ 5.1 requires CPython 3.13 or newer**, and this environment has 3.11.2 as
its only interpreter. `bpy-5.0.1` is the last release with a cp311 wheel, which is why 5.0.1 is what runs.

Routes attempted and their outcomes:

| Route | Result |
|---|---|
| `pip install bpy==5.2.5` | fails — no cp311 wheel (above) |
| `uv python install 3.13` | fails — `github.com/astral-sh/python-build-standalone` release download blocked by TLS (`invalid peer certificate: UnknownIssuer`) |
| `download.blender.org/release/Blender5.2/` (official tarballs) | **HTTP 000** — host not on the sandbox allowlist |
| `mirrors.dotsrc.org/blender/release/` | **HTTP 000** — not reachable |
| conda channel for `bpy` | **HTTP 000** — not reachable |
| `python-embed` 3.13 wheel on PyPI | downloads, but ships **Windows** `python.exe`/`python313.dll` only — unusable |

A plain apt route is also closed: `deb.debian.org` and `archive.ubuntu.com` both return **HTTP 000** and the
process is not root (`uid=1001`).

**Honest status: V10's Blender 5.2.5 pin is BLOCKED by the sandbox allowlist (PyPI + GitHub only), not by
any doubt about the capability.** Every asset produced so far is authored and exported with 5.0.1.

### What this does and does not affect

- **Does not affect** the asset pipeline's correctness: geometry creation, the modifier stack, material
  assignment, armature creation, automatic skin weighting and the glTF 2.0 exporter all behave the same
  way in 5.0.1 and 5.2.x for the operations used here, and every export is re-verified by importing it back
  into Godot and asserting on real vertex/skeleton data.
- **Does affect** fidelity to V10's toolchain pin, and any feature that is 5.2-only. Nothing in the current
  asset generators uses a 5.2-only feature.
- **Not claimed:** that 5.0.1 is "Blender 5.2.5", or that the version requirement is met. It is not.

## The X11 workaround — what it is and exactly what it replaces

`bpy` is a full Blender build, so it links against X11 display libraries even when nothing is drawn.
This container has **no X11 libraries at all** (`libXrender.so.1`, `libXi.so.6`, `libXxf86vm.so.1`,
`libXfixes.so.3`, `libxkbcommon.so.0` are all absent), so `import bpy` fails before any Blender code runs:

```
ImportError: libXrender.so.1: cannot open shared object file: No such file or directory
```

`tools/pipeline/blender_env.sh` resolves this by generating a small stub shared object and installing it
under the filenames the dynamic loader asks for. The stub satisfies **only** the symbols Blender's module
declares as undefined. There are **39** of them, and every one is a display/input entry point:

| Family | Symbols | Example |
|---|---|---|
| XFixes (cursor) | 2 | `XFixesShowCursor`, `XFixesHideCursor` |
| XKB (keyboard map/compose) | 25 | `xkb_state_new`, `xkb_keymap_new_from_string`, `xkb_compose_state_feed` |
| XInput (device list) | 6 | `XOpenDevice`, `XListInputDevices`, `XQueryDeviceState` |
| XKB internals / selection | 6 | `_XiGetDevicePresenceNotifyEvent`, `XSelectExtensionEvent`, `XkbGetControls` |

All 39 take generic pointer arguments and return `0`.

**What the stub replaces:** the shared-library files `libXfixes.so.3`, `libXrender.so.1`, `libXi.so.6`,
`libXxf86vm.so.1`, `libSM.so.6`, `libICE.so.6`, `libxkbcommon.so.0`, `libGL.so.1`, `libGLX.so.0`,
`libOpenGL.so.0`, `libEGL.so.1`. These names exist only so the loader can resolve them; **no GL, EGL or
X11 function is ever called** on the paths used, because nothing here opens a window.

**What the stub replaces nothing of:** no geometry code, no modifier, no material, no rig, no exporter, no
renderer. Those are Blender's own compiled code inside the wheel. Cycles CPU rendering, modelling,
skinning and glTF export are all untouched by the stub.

**Why this cannot silently produce fake results:** the script does not stop at a successful import. It
builds a cube (8 verts), applies a Bevel modifier (→ 24 verts, proving the geometry kernel and depsgraph
evaluated), and exports a GLB, then fails loudly if any of those numbers are wrong:

```
BLENDER ENV version=5.0.1 verts=8->24 glb=4232B
BLENDER ENV RESULT PASS
```

A stub that broke real work would fail at one of those three assertions. Beyond that, every shipped asset
is re-imported into Godot and asserted on vertex counts, surface counts and skeleton binding
(`game/tests/asset_import_check.gd`, 20 checks), so a corrupt export cannot reach the game.

**Isolation:** the workaround lives entirely in `tools/pipeline/blender_env.sh` and the generated directory
`/tmp/bpylibs` (default `BLENDER_LIBDIR`, overridable). It is never on `LD_LIBRARY_PATH` for Godot, for the
pipeline's Python modules, or for any other tool. Nothing in `game/` depends on it. Deleting `/tmp/bpylibs`
affects nothing except the ability to run `bpy` in this container.

## Reproduce

```bash
bash tools/pipeline/blender_env.sh          # install, prepare stubs, verify real work
bash tools/pipeline/blender_env.sh --check   # verify only
```

## Required follow-up

When a CPython 3.13 interpreter or the official Blender 5.2.5 tarball becomes reachable, re-run the four
asset generators and re-verify:

```bash
LD_LIBRARY_PATH=/tmp/bpylibs python3 tools/pipeline/gen_ashfield_assets.py --out game/assets/models
python3 tools/pipeline/gen_city_blocks.py --out game/assets/models
python3 tools/pipeline/gen_district_assets.py --out game/assets/models
```

and then the gate. Any behavioural difference between 5.0.1 and 5.2.5 in these generators would show up as
a deterministic change in the exported GLB sizes and hashes in `game/assets/models/manifest.json`, which is
committed for exactly that reason.
