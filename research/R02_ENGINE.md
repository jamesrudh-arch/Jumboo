# R02 · ENGINE & PLATFORM RESEARCH — Godot 4.7.2

Facts established about the engine this project actually builds against. Every one of these
came from either the official release assets, the engine binary itself, or documented behaviour —
and the ones marked **measured** were probed by running the engine, not read.

## 1 · Version and lineage

| Fact | Value |
|---|---|
| Godot 4.7 stable | released **18 June 2026** [1][3] |
| 4.7.1 | 14 July 2026 | 
| **4.7.2** | **18 August 2026**, 57 fixes from 39 contributors [3][5] |
| Renderer choice | Compatibility / Mobile / Forward+ |

Godot 4.7 is *not* a rendering rewrite. Headline features: **HDR output** on Windows/macOS/iOS/
visionOS/Linux-Wayland, **AreaLight3D** (rectangular real-time area lights), nearest-neighbour 3D
viewport scaling, per-pass environment uniform buffers, clearcoat fixes, **built-in
VirtualJoystick node**, iOS controller support via SDL3, `Tween.tween_await()`, MeshLibrary
editor, one-way collisions in any direction, Android XR production support. [1][2][3][5]

Nothing in 4.7 is marked experimental. [3]

## 2 · Capability probe — MEASURED on 4.7.2-stable

Run through `tools/godot_web/probe.mjs` against the real engine. Full output in
`docs/evidence/probe/engine-capabilities.txt`.

```
GLTFDocument        false     <-- glTF cannot be imported at runtime in this build
Image               true
ArrayMesh           true
SurfaceTool         true
AudioStreamWAV      true
AudioStreamMP3      false     <-- no MP3
AudioStreamOggVorbis false    <-- no Ogg Vorbis
FontFile            true
SystemFont          true
Label3D             true
CSGShape3D          true
MultiMeshInstance3D true
NavigationMesh      true
NavigationRegion3D  true
PhysicsServer3D     true
AnimationTree       true
AnimationPlayer     true
ResourceSaver       true
ResourceLoader      true
JSON                true
FastNoiseLite       true
WorldEnvironment    true
DirectionalLight3D  true
GPUParticles3D      true      <-- class exists, see §4: it still will not draw
GridMap             true
MeshLibrary         true
```

**Version string:** `4.7.2-stable (custom_build)`.

### Consequences, decided now and not revisited

1. **Audio must be WAV.** No MP3, no Ogg. All audio is authored or converted to 16-bit PCM WAV.
   This drives the audio budget: WAV is ~10 MB/minute at 44.1 kHz stereo, so music is mono or
   22.05 kHz where it can be, and is streamed per-district.
2. **glTF needs a conversion step.** Since `GLTFDocument` is absent, models reach the engine as
   **Wavefront OBJ**, which Blender writes natively and a small GDScript parser reads. OBJ keeps
   `.blend` as the editable source of truth and avoids a proprietary intermediate.
3. **Geometry is built with `ArrayMesh` / `SurfaceTool`** for procedural city fabric, and OBJ for
   authored props, characters and vehicles.

## 3 · Renderer decision

`gl_compatibility` for all targets.

| Reason | Evidence |
|---|---|
| iPhone 13 mini is the floor; Compatibility supports the widest hardware range | [4] |
| The wasm build used for every capture here is a GL build | measured |
| Devs shipping iOS report being **forced** onto `gl_compatibility` because the Mobile renderer crashes on older devices via a fallback-detection bug | [5] |
| Compatibility supports screen texture and depth texture — enough for fog, rain, wetness, vignette | [4] |

**Cost accepted:** no compute shaders. Per [4], Compatibility does not support them.

## 4 · The particle trap

GPUParticles2D/3D **silently fail under Compatibility — no error, no warning, nothing renders.** [4]

`ClassDB.class_exists("GPUParticles3D")` returns `true` (measured), so a capability check passes
while the effect draws nothing. Every visual effect in this project — rain, dust, smoke, sparks,
muzzle flash, fire — therefore uses **CPUParticles3D** or a shader/mesh approach. Any code that
reaches for GPUParticles is a defect.

## 5 · Mobile performance doctrine

| Rule | Threshold | Source |
|---|---|---|
| Frame time | < 16.6 ms for 60 fps, < 33.3 ms for 30 fps | [6] |
| Draw calls | < 200 safe; 200–500 borderline; > 500 thermal-throttles budget chips | [6] |
| Visible nodes | > 2 000 slows culling on low-end CPUs | [6] |
| Physics step | < 4 ms | [6] |
| Resident memory | approaching 1 GB on a 2 GB device → killed on background | [6] |
| Sustained load | test **15–20 min**, not 30 s — throttling appears at ~3 min | [6] |

Mobile CPUs are slow at dispatching many small draw calls: every extra call is CPU time. Use
`MultiMeshInstance3D` for repeated geometry, atlas 2D textures, prefer per-vertex lighting, limit
dynamic omni/spot lights, bake static lighting, reserve dynamic shadows for the player and a few
moving objects, and use `OccluderInstance3D` + visibility ranges. [6]

**The Mobile renderer has no depth prepass, which makes occlusion culling especially valuable** —
and Compatibility, being simpler still, benefits even more. [6]

## 6 · Touch input

4.7 ships an official **VirtualJoystick** node with Fixed, Dynamic and Following modes, plus SDL3
controller support on iOS. [1][2][3] This is the mandated basis for the touch layer; it does not
replace the custom art direction on top of it, but it removes the reason to hand-roll a joystick
that fights the engine's event model.

## 7 · Textures

ETC2 (Android) / ASTC (iOS), both enabled via one setting: *Rendering → Textures → VRAM
Compression → Import ETC2 ASTC*. **Enabling it does nothing until assets are reimported** — the
`.godot/imported` cache must be cleared. Source textures are PNG. [6]

## 8 · What this means for the build order

The engine's own tooling forces a specific pipeline, so it is fixed here once:

```
Blender (.blend, editable)  --export-->  .obj + .mtl + .png textures
                                            |
                                            v
                              tools/pipeline/cook_meshes.mjs
                                            |
                                            v
                        game/art/cooked/*.bin + *.json   (engine reads these)
```

Procedural city fabric bypasses the file stage entirely and is built as `ArrayMesh` at load time
from district JSON. Hero assets — vehicles, characters, weapons, landmarks — come from Blender.

Audio pipeline is the same shape, ending in `.wav`.

---

## Sources

[1] Ziva, *Godot 4.7: Stable Release Date, HDR & Key Features* — https://ziva.sh/blogs/godot-4-7
[2] GodotLearning, *What's New in Godot 4.7* — https://godotlearning.com/blog/godot-4-7-whats-new
[3] GodotAwesome, *Godot 4.7 Features* — https://godotawesome.com/godot-4-7-features/
[4] Godot docs, `renderers.rst` — https://github.com/godotengine/godot-docs/blob/master/tutorials/rendering/renderers.rst
[5] Godot issue #111729, mobile renderer device support / iOS fallback — https://github.com/godotengine/godot/issues/111729
[6] Bugnet, *How to Test Your Godot Game on Low-End Android Phones* — https://bugnet.io/blog/how-to-test-your-godot-game-on-low-end-android-phones
[7] GTSTU, *Godot 4 Mobile Optimization: Android & iOS* — https://gtstu.com/godot-4-optimize-android-ios/
[8] LoreOwl, *Godot 4.7: the changes worth knowing* — https://loreowl.com/blogs/godot-4-7
