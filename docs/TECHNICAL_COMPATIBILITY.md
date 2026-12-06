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

## 5. Open technical risks

1. **Material count on buildings and vehicles** — 133 models exceed 4 materials. Needs atlasing
   before those assets go into a scene at scale.
2. **Animation retargeting** — the two rigs are different: Scitizia characters use a 19-joint
   Portuguese-named skeleton, the Quaternius library uses its own humanoid hierarchy. Bone names
   will not match automatically, so retargeting is required and untested. This is the single
   biggest unknown in the character pipeline.
3. **Scale consistency** — characters measure 1.62–1.89 m, which is correct. Furniture and
   structures are authored in different kits and may not agree; each model's measured bounds are
   in `_analysis.json` so this is checkable per asset.
4. **No vehicle wheels as separate nodes verified** — the 89 vehicles have not been inspected for
   individually steppable wheel transforms, which driving will need.

## 6. What has to happen on a machine with the Godot editor

1. Import the character set, confirm the 19-joint skeleton maps to `Skeleton3D` and the 10 clips
   land in an `AnimationPlayer`.
2. Retarget the Quaternius 46-clip library onto that skeleton; measure how many survive.
3. Atlas buildings and vehicles down to ≤4 materials.
4. Build one test scene with 12 characters + warehouse interior and measure on an iPhone 13 mini.
5. Verify wheel nodes on vehicles.

Until step 4 has run on hardware, LEVERAGE's device performance is unmeasured.
