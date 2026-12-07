# Native engine: what it can actually do

Written after building Godot 4.7-stable from source in this environment and measuring it against
the real project. Every number here came from a command in `tools/lab/`, not from documentation.

```
Godot Engine v4.7.stable.custom_build.5b4e0cb0f
```

---

## 1. It runs the game

`tools/verify.sh` stage 3 boots `game/` natively and runs the automated playthrough:

```
TEST SUMMARY pass=25 fail=0
TEST RESULT ALL_PASS
engine errors: 0
PERF scene_nodes=446 mesh_instances=298 lights=17 triangles=26834 skin_cost_us=747
```

The first native run found a defect the browser harness had never been healthy enough to surface:
an out-of-bounds index thrown **every frame** by `core/levm_skinned.gd:256`. Root cause and fix are
in that file's history. This is the concrete reason the engine was worth building.

## 2. It imports glTF at runtime — this was believed impossible

The entire LEVM pipeline (`tools/pipeline/convert_mesh.py`, `core/levm.gd`, `core/levm_skinned.gd`)
exists because of a recorded finding: *"the export template has the glTF modules compiled out"*.
That was measured against a **WebGPU-only wasm vendor build**, not the engine.

Natively, `ClassDB.class_exists("GLTFDocument")` is **true** and it instantiates. Measured:

| Check | Result |
|---|---|
| GLBs in the staged library | 555 |
| Loaded successfully | **555 (0 failures)** |
| Total load time | 2.38 s |
| Average per asset | **4.3 ms** |
| Slowest | `gs_pump_modern.glb` 44 ms |
| Geometry reached | 3,262 nodes / 647,289 tris |
| Skinned meshes reached | 55 |
| Animation clips reached | 550 |

Command: `tools/lab/gltf_bench.sh`. Source: `tools/lab/godot/gltf_bench.gd`.

## 3. Skinned rigs play their clips

`tools/lab/skin_bench.sh` loads every skinned `.glb` in the review library, plays the clip with the
most tracks, lets real frames pass, and compares bone global poses at two clip times. A non-zero
delta is deformation actually happening:

```
cesium_man.glb    bones=19 clips=1   tris=4672  PLAYS
fox_animated.glb  bones=24 clips=3   tris=576   PLAYS
michelle.glb      bones=65 clips=2   tris=28106 PLAYS
soldier.glb       bones=49 clips=4   tris=11186 PLAYS
xbot.glb          bones=67 clips=7   tris=20840 PLAYS
UAL1_Standard.glb bones=65 clips=43  tris=13744 PLAYS
UAL2_Standard.glb bones=65 clips=43  tris=13744 PLAYS
SKINBENCH SUMMARY plays=7 no_clips=0 static=0 scanned=171
```

Two measurement traps found on the way, both worth remembering:

- **`clips[0]` is not a good clip.** UAL's first clip alphabetically is `A_TPose`, a deliberate
  static pose. It made a working 43-clip library report STATIC. The bench now selects by track count.
- **AnimationPlayer only evaluates inside a running tree.** A `SceneTree`-based probe that loads,
  plays and reads back in one `_initialize()` reports zero motion even when animation works. The
  bench runs as a `Node3D` with frames actually processing.

## 4. What this means for LEVM

LEVM is **still correct for the shipped target** and should stay. The reasoning is not "glTF cannot
load" any more; it is:

- The iOS export target must be built with `scons platform=ios`. That is **unproven here** (no
  macOS, no Xcode) and remains an open blocker.
- LEVM is proven to run on the export-style template this project actually has, and the game's 25
  automated tests pass through it.
- glTF-at-runtime is proven to work natively and is the obvious path for a desktop/editor workflow,
  and for any tooling that needs to inspect assets in-engine.

Recording the old justification as fact would be wrong. It is superseded above.

## 5. Limits that are still real

- **No frame has been rasterised.** The build has no GPU path here (`--headless`); nothing in this
  document is a rendered image. FPS is not measured and is not claimed.
- **No iOS export.** Unproven, not attempted here.
- **No device.** All phone-related numbers are budgets, never measurements.
- **The 3 GB / 2 CPU budget is tight.** `-j2` was OOM-killed once during the build (a single
  translation unit); `-j1` completed. Keep this in mind before starting other large jobs.
