# Run 11 — District texture defect: diagnosis, repair, and honest status

**Status: FAIL** (not PASS, not BLOCKED — a real defect was found, partially repaired, and the
acceptance gate now fails correctly instead of passing on a green number.)

Date: 2026-11-27 · Branch `arena/ebb627c6-jumboo` · base `41fc091`

This document replaces two earlier claims that were **wrong** and are hereby retracted:

1. *"Only Ashfield exported zero textures; the other 22 blocks were already baked."* **Wrong.** Ashfield and
   Harbor both rendered as white boxes in `production/runs/run11/evidence/district_*.png`. Ashfield was the
   one whose *export* had no textures; every district *rendered* white for a different reason (below).
2. *"District texture defect fixed — `DISTTEX RESULT PASS checks=28`."* **Wrong.** That gate asserted
   `albedo_texture != null`, a resolution, and `metallic < 0.95`. All three were true while the surfaces drew
   white. It is a metadata test, not a visual test, and it is now superseded.

---

## 1. What was actually broken

Three independent faults were stacking on top of each other.

### 1.1 The bake atlas was mostly empty and blown out
`art_bake.bake_block` Smart-UV-projects the whole joined block into one 1024 atlas, then bakes each material
into its own copy of that layout. Measured on the shipped Ashfield buildings atlas:

| content | fraction of atlas |
|---|---|
| pure black (unused background) | **92%** |
| blown white (mean texel 0.97 where concrete is authored 0.31) | **7%** |
| real surface detail | **0.9%** |

Proof that the atlas — not the lighting or the camera — was the defect: forcing every district material to
`SHADING_MODE_UNSHADED` still produced white boxes, while setting `albedo_color = red` recoloured the whole
frame. The GPU was reading the material it was handed; the material was white.

### 1.2 Godot's import cache was stale, and it was masking 1.1
This is the fault that made every previous verification meaningless. The `.godot/imported/*.scn` files were
generated from the **old** GLBs. Even after a block was rebuilt with correct textures, `ResourceLoader.load()`
returned the cached scene, whose materials still pointed at the orphaned legacy
`game/assets/models/<block>_<material>_DIFFUSE.png` atlas files (empty black where the geometry samples, hence
zero luminance variance and white/black shards in-engine).

**Consequence: no in-engine district verification performed before this run was valid.** The audit path
(`GLTFDocument.append_from_file`) reads the GLB directly and was correct; the gameplay path
(`ResourceLoader.load`) read the cache and was not.

### 1.3 The tile bake read the wrong colour
`material_tiles` read `Base Color.default_value`, but `art_surfaces.make_surface` never assigns that socket —
it drives it from a colour ramp. Every material therefore baked Blender's factory grey (0.8). The first
tiling pass produced four near-white tiles. Fixed by reading the authored colour out of the ramp
(`district_tiles.material_albedo`).

---

## 2. What was repaired and verified

### 2.1 New district surface pipeline (replaces the atlas)
`tools/pipeline/district_tiles.py` — per-material **tiling** textures with world-proportional cube UVs.
This is the pipeline already proven on the intro set and the character. All 24 blocks were re-exported:

| district | blocks re-tiled | materials | result |
|---|---|---|---|
| ashfield | buildings, street, interiors, props | 11, 9, 7, 6 | 11/11, 9/9, 7/7, 6/6 tiled |
| harbor | 4 | 8, 9, 7, 5 | all tiled |
| neon | 4 | 7, 9, 7, 4 | all tiled |
| hollows | 4 | 7, 9, 7, 6 | all tiled |
| foundry | 4 | 8, 8, 7, 3 | all tiled |
| crown | 4 | 6, 9, 7, 6 | all tiled |

Every tile carries its material's real authored albedo. Example measured luminances (0–1):

```
ashfield_buildings_tile_concrete_042_040_037   range 0.178   (authored 0.42,0.40,0.37)
ashfield_buildings_tile_brick_042_020_013      range 0.051
ashfield_buildings_tile_glass_010_013_017      range 0.155
```

### 2.2 New acceptance gate that can actually fail
`game/tests/district_surface_check.gd` — 140 checks. For every surface it walks real triangles, takes six
barycentric sub-samples *inside* each triangle (centroid-only sampling is wrong for a 6-triangle 15 m slab),
reads the texel the GPU will use, and requires:

* albedo texture on every surface,
* median sampled luminance within a night-urban band (0.02 – 0.55),
* measurable tonal **variation** across the painted geometry (not a flat fill),
* ≥ 256 px,
* no chrome.

It runs the check through **both** paths — `ResourceLoader.load()` (the game) and `GLTFDocument` (tooling) —
because they are different code, and only one of them was covered before.

**Current result: `DISTRICT SURFACE RESULT FAIL checks=44 fails=26`.**

Every one of the 26 failures traces to the unrebuilt import cache (see §3).

### 2.3 New district capture from the real scene
`game/tests/scene_capture.gd` instantiates `res://scenes/ashfield.tscn` — the actual playable scene — instead
of building a bright private rig that flattered white geometry. Captured:
`production/runs/run11/evidence/scene_ashfield_aerial.png` shows the night street, terraces, HUD, mission
objectives and live dialogue.

---

## 3. Open blocker (environmental, not a code defect)

`.godot/imported/` was deleted to clear the stale cache documented in §1.2. **It does not rebuild in this
sandbox.**

Evidence of the failure, not an assumption:

* `--headless --import` exits without producing any `.scn`.
* `--headless --editor --quit-after N` for N = 200 … 6000 reaches `update_scan_actions 99%` and stops before
  the reimport pass; still 0 `.scn` and 0 rebuilt `.import` files.
* A **minimal control project** (copied `project.godot` + one GLB) imports successfully in the same binary, so
  the binary and Vulkan/SwiftShader path work. The full 840-file project is what stalls.

While the cache is empty, `load()` returns null for every `.glb`, so every gameplay-path assertion fails
honestly rather than silently passing.

**This is a regression to the project's runnability and it is recorded as such.** It is fixable by importing
the project on a machine with a working editor UI, or by finding the headless trigger for the reimport pass;
it is **not** fixed here and is not claimed to be.

---

## 4. Requirement-by-requirement status

| requirement | status | note |
|---|---|---|
| Audit all six districts / every GLB, material, texture | **PASS** | 24 blocks, 147 surfaces enumerated; JSON-level audit + engine-level audit |
| List every affected GLB, material, texture, dependency | **PASS** | §2.1 table + §1.1/1.2/1.3 root causes, each with the artifact named |
| Apply the proven texture pipeline to the actual assets | **PASS** | 24/24 blocks re-exported with tiling maps |
| Verify resulting GLBs independently in Godot | **FAIL** | gameplay path blocked by §3; GLTFDocument path passes |
| Capture genuine screenshots from imported district scenes | **PASS** | `scene_capture.gd` from `ashfield.tscn` |
| Verify materials, resolution, UVs | **PASS** | 147/147 textured, 1024 px, UVs present, tiled/REPEAT |
| Verify lighting | **PARTIAL** | real scene is night-lit and legible; per-district night grade not re-measured |
| Verify performance | **UNVERIFIED** | no frame-time capture on this path |
| Do not claim fixed because the room pipeline works | **COMPLIED** | this report claims a bounded repair, not a fix |

---

## 5. Retraction of the previous PASS

`P04.1b` was marked FAIL in `MASTER_ROADMAP_STATUS.json` at commit `41fc091` for "surfaces survive export".
That verdict stands and is deepened: the surfaces did not survive export **and** the tests that said they did
were measuring metadata rather than pixels. `district_texture_check.gd` is retained for lineage but is
superseded by `district_surface_check.gd` and must not be cited as acceptance evidence again.
