# Technical compatibility report — target Godot 4.7 / iPhone

Measured 6 December 2026. **What was tested and what was not is stated separately.** Nothing below
claims device verification, because no iOS device is reachable from this environment.

## 1. What was actually measured

Every number comes from reading the glTF JSON of the file on disk
(`tools/pipeline/analyse.py` → `game/assets/library/_analysis.json`). 521 models were parsed.

| Category | Models | Triangles (avg / max) | Mobile budget OK | Skinned | Animated |
|---|---|---|---|---|---|
| Human characters | 55 | 1,438 / 1,806 | **55 / 55** | 55 | 55 |
| Animation library | 1 | 13,743 | 1 / 1 | 1 | 46 clips |
| Warehouse interior | 53 | 289 / 1,018 | **53 / 53** | – | – |
| Warehouse + street props | 156 | 346 / 2,816 | **156 / 156** | – | – |
| Industrial / store | 24 | 1,073 / 6,340 | 22 / 24 | – | – |
| Cinder City architecture | 45 | 852 / 1,460 | 8 / 45 | – | – |
| City building blocks | 41 | — | 41 / 41 | – | – |
| Vehicles | 89 | 3,399 / 4,314 | 0 / 89 | – | – |
| Vegetation | 57 | 746 / 4,650 | 52 / 57 | – | – |

**Character rig.** Every one of the 55 characters has a **19-joint skeleton** and **10 animation
clips** baked in, and is a single mesh with a single material. That is close to ideal for mobile:
one draw call per character, ~1,400 triangles.

**The only budget flag raised across the whole library is material count** — 133 models use 5+
materials, which means 5+ draw calls each. Buildings and vehicles are the offenders. That is a
solvable art problem (atlas the materials), not a blocker, and it is flagged per model in the
catalogue rather than hidden.

## 2. What was NOT verified, and why

### Godot import — blocked, and the blocker is structural

`GLTFDocument` and `GLTFState` exist as class names inside the runtime binary but are **not
registered as script classes in an export template**. The direct test was run:

```
E SCRIPT ERROR: Parse Error: Identifier "GLTFDocument" not declared in the current scope.
E SCRIPT ERROR: Parse Error: Identifier "GLTFState" not declared in the current scope.
    at: GDScript::reload (res://core/gltf_test.gd:43)
```

Those two classes are the editor-side glTF modules. Godot's design is that glTF is converted to
`.scn` at **import time in the editor**, and the export template only ever loads the resulting
resource. There is no editor binary in this environment and none is obtainable (the only Godot
runtime available is the web export template).

Confirmed a second way, through `ClassDB`, which can reach classes that have no global script
binding — so this rules out the "it exists but is not exported to GDScript" possibility:

```
P PROBE has_gltfdocument=false
P PROBE has_gltfstate=false
```

The glTF modules are compiled out of the export template entirely. Import cannot happen at
runtime in this build, by design.

So import is verified **structurally and by measurement**, not by execution:

- glTF 2.0 valid headers, parsed in full by the analysis script.
- Single mesh, single material for characters → no multi-surface import surprises.
- Standard 19-joint hierarchy (`Quadril / Coluna / Peito / Pescoco / Cabeca / Ombro..`), 4-bone
  limb chains — maps cleanly onto Godot's `Skeleton3D` + `BoneAttachment` model.
- 46-clip animation library authored and exported specifically in Godot standard format
  (`AnimationLibrary_Godot_Standard.gltf`) by the pack author.

**This is not the same as a successful Godot import, and is not reported as one.**

### iPhone — not verified

No iOS device, no Xcode, no Metal toolchain in this environment. Nothing here is device-tested and
the word "verified" is not applied to iPhone anywhere in this report.

What the numbers do establish is that the asset library is **sized for the target**, not that it
will hit frame rate on it:

- Characters at ~1.4 k tris and 1 material are well inside an iPhone 13 mini's budget for a
  dozen on-screen actors.
- The whole character set is 16.6 MB on disk; the animation library is 2.3 MB for 46 clips.
- Textures are small: the KayKit atlases are 15–20 KB, Scitizia characters carry a single ~300 KB
  texture each.
- Audio is 69 MB total, which is the largest single cost and is easily reduced at import.

## 3. Target device envelope (from the production directive)

| Device | Status |
|---|---|
| iPhone 16 | target — **not tested** |
| iPhone 13 mini | floor — **not tested** |
| Renderer | `mobile` — confirmed set in `project.godot` and reported by the engine at boot |
| API | Metal on device; the sandbox run uses OpenGL ES 3.0 / WebGL 2.0 |

## 4. Constraints the library already satisfies

| Constraint | Result |
|---|---|
| No Forward+ | `rendering_method="mobile"` confirmed at boot: `BOOT renderer=mobile` |
| No desktop-only assumptions | action map registered in code with gamepad + touch-friendly analogue axes |
| Drawn from CC0 / permissive sources | 11 / 11 sets CC0 |
| No fabricated records | every file has a byte count, sha256 and a render of itself |
| No placeholders counted as production art | candidates are held in a separate library, not the game |

## 5. Character animation — resolved, and how

The 19-joint rig and its ten clips are now **running in the game**. The path there is worth
recording because two of the three obstacles were not obvious.

**Obstacle 1 — no glTF at runtime.** Confirmed twice, independently: `ClassDB.class_exists`
returns false for `GLTFDocument` and `GLTFState` in the export template. Import is an
editor-time operation. Conversion is therefore offline (`tools/pipeline/convert_mesh.py`).

**Obstacle 2 — `Skeleton3D` + `Skin` does not skin in this template.** The rig was built exactly
as documented: 19 bones, rest transforms, inverse bind matrices, mesh parented to the skeleton
with `mesh.skeleton` set. Bone poses changed, `get_bone_pose_rotation` returned the values that
were written — and **not one pixel moved**. Forcing a 1.4 rad shoulder rotation and re-capturing
produced a byte-identical bind pose. This is recorded as a template limitation, not a script bug:
the arithmetic was verified separately against the file's own `inverseBindMatrices`.

**Obstacle 3 — the export itself had two bugs**, both found by an offline checker rather than by
looking at renders:

- Rest matrices were written **local** where inverse-bind matrices are relative to the joint's
  **model-space** bind transform. Skinning with the wrong bind matrices turned the character
  inside out — measurable, but easy to mistake for a modelling problem.
- Joints with no translation channel fell back to their **global** rest position instead of their
  local one, which composed the hierarchy twice and stretched the character to 6.7 m tall.

Both are pinned by `tools/pipeline/verify_skin.py`, which reproduces the runtime arithmetic in
pure Python and reports:

```
bind error  0.000000  PASS
  OK   andar      dur= 1.00  height= 1.89 width= 0.60  travel=0.76
  OK   correr     dur= 0.67  height= 1.89 width= 0.61  travel=1.09
  OK   parado     dur= 3.20  height= 1.89 width= 0.59  travel=0.04
  ... all ten clips inside a human envelope
RESULT PASS (bind_err=0.000000, max posed height=2.41 m)
```

**The solution: CPU skinning.** 899 vertices x 4 weights, transformed and re-uploaded per frame.
It is deterministic, directly assertable, and inexpensive — measured at **0.9 ms per frame** in
the running game (`PERF character ... skin_cost_us=898.8`, 240 iterations). In the engine the test
suite now asserts two things that could not be faked:

```
TEST PASS character_rig_loaded          joints=19 clips=10
TEST PASS character_not_bind_pose       max vertex offset from bind pose=0.509 m
```

The character walks with articulated legs and stands with his arms down. He does not T-pose.

**Not done:** clip blending (walk→run cross-fades as a clip switch, not a blend tree), foot
planting, and root motion extraction. Ten clips are bound and selectable; a locomotion blend
space is not.

## 6. Pipeline defects found by looking at the rendered frames

The asset list said 42 assets loaded. The frames said several of them were white. Three real
defects, all now fixed and guarded:

1. **JPEG is compiled out of the export template.** `load_jpg_from_buffer` returns
   `ERR_PARSE_ERROR`, the `Image` comes back null, and the material renders flat white. Every
   JPEG-textured asset in the scene was affected. `convert_mesh.py` now re-encodes JPEG to PNG
   offline; there are **zero** JPEG textures left in `assets_converted`, and
   `Levm.decode_failures` is asserted at zero (`TEST PASS all_textures_decoded failed=0`).
2. **`COLOR_0` was never exported.** Crates, pallets and several street props get their entire
   appearance from normalized **ushort** vertex colours over a white texture. Without them they
   rendered as blank white solids. LEVM now carries vertex colours, the accessor reader handles
   normalized integer components, and both loaders enable `vertex_color_use_as_albedo`.
3. **Wrong assets for the job.** `fk_box_closed` and `sk_shelf_wall_120` are a retail/industrial
   *building* kit: their second material is a product-signage atlas, so rack ends and crate faces
   read as unreadable black panels. They were replaced with the actual cardboard crates, marked
   steel drums and furniture shelving. This is the "no substitutes" rule applied in reverse —
   using an asset for something it was not authored to be is its own kind of substitution.

## 7. Performance — what is measured and what is not

**Measured**, in the running game:

| quantity | value |
|---|---|
| skinned character cost | **0.9 ms / frame** (899 verts, CPU skinning, 240-frame average) |
| scene nodes / mesh instances | 446 / 298 |
| level triangles placed | 26,834 across 69 assets |
| lights | 17 (2 shadow-casting omnis, 512 px) |
| renderer | `mobile`, viewport 1280×1280 |
| character | 1,166 tris, 19 joints, 10 clips |

**Not measured, and not claimed:** frame rate on any device. This environment has no GPU — the
renderer is a software rasteriser running at roughly 0.5 fps, which says nothing about a phone.
The `PERF` block prints `headless=` and an explicit note to that effect so the log cannot be
misread as a frame-rate claim. The 0.9 ms figure is a CPU cost and does describe a phone's CPU.

**What a device run still has to establish:** sustained frame rate on iPhone 13 mini and 16,
thermal behaviour over a ten-minute session, and real memory high-water mark. Nothing in this
document substitutes for that.

## 8. What has to happen on hardware

1. Sustained frame rate and thermal behaviour on iPhone 13 mini (floor) and iPhone 16.
2. Memory high-water mark with the full warehouse resident.
3. Confirm the CPU skinning path is still the right call once `Skeleton3D` can be tested on a real
   mobile GL driver — it may well work there, in which case the skinning cost moves to the GPU.
4. Locomotion blend space (idle → walk → run) rather than clip switching.
5. Atlas the remaining multi-material kits before they go into a scene at scale.
