# Missing resources — what the library does not cover

Written after the acquisition run of 6 December 2026. **1,489 assets** are now in
`game/assets/library/` across 14 categories. This file lists only what is genuinely still missing,
why, and the cheapest real fix for each.

Two kinds of gap are distinguished:
- **BLOCKED** — cannot be obtained in this environment. The cause is stated.
- **OPEN** — obtainable, not yet done. The exact next action is stated.

---

## A. Blocked in this environment

### A1. Godot import verification — BLOCKED
`GLTFDocument` / `GLTFState` are editor-only classes; the export template does not register them.
Proved by running the test: `Identifier "GLTFDocument" not declared in the current scope`.

**Fix:** run Godot's importer once on a machine with the editor and commit the `.import` files.
Not a content gap, a toolchain gap.

### A2. iPhone / Metal verification — BLOCKED
No device, no Xcode, no Metal toolchain. Nothing in this delivery is device-tested.

### A3. Non-GitHub asset hosts — BLOCKED
Measured: `kenney.nl`, `polyhaven.com`, `ambientcg.com`, `quaternius.com`, `opengameart.org`,
`itch.io`, `fab.com`, `cgtrader.com`, `sketchfab.com`, `freesound.org`, `sonniss.com` all fail to
resolve. Only `github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org`,
`pypi.org` are reachable.

**Consequence:** the library is built entirely from CC0 packs that are *mirrored on GitHub*. That
excludes the realistic AAA-grade content on Fab, Poly Haven characters, and the Quaternius
full-resolution packs — which is why the visual standard is stylised-realistic rather than
photoreal.

### A4. Photoreal human characters — BLOCKED
The 55 characters are stylised low-poly (~1,400 tris). They are rigged, textured, animated and
mobile-appropriate, but they are **not** Sleeping Dogs or Yakuza fidelity.

To close this properly you need one of: Character Creator 4 + Reallusion morphs, MetaHuman,
or a licensed AAA character pack — none of which is on GitHub and all of which require a purchase
and a desktop pipeline.

---

## B. Open gaps — obtainable, listed with the fix

### B1. Punching bag — OPEN
No CC0 punching bag exists in any reachable repository (searched by repository and by code).
**Fix:** model it. It is a cylinder, a chain and two straps — under 400 tris, 30 minutes work.
Building it is honest; claiming a downloaded asset would not be.

### B2. Training dummy — OPEN
Same situation. **Fix:** model a post-and-torso rig, or adapt `structure/Wall_Target`.

### B3. Mirror — OPEN
No CC0 mirror. **Fix:** a plane with a `StandardMaterial3D` at `metallic = 1, roughness = 0.05`.
Cheaper and better-looking than a bought asset at this scale.

### B4. Roller shutter door — OPEN
Nothing in any known CC0 pack has a roller shutter. `structure/Door_A/B` are domestic doors;
`buildings/galpao_*` are warehouse shells without interiors.
**Fix:** model a slatted curtain — the current `world/warehouse.gd` already builds exactly this
shape procedurally; it needs a proper texture rather than new geometry.

### B5. Facial features / blendshapes — OPEN
The characters have modelled faces but **no ARKit or jaw/eye blendshapes**, so lip-sync and
expressive faces are not possible. The animation library is body-only.
**Fix:** needs a facial rig service (the catalogue's `52 ARKit blendshape facial rig service`
record, CH from the original 187) or MetaHuman.

### B6. Human reactions, traffic, engines, horns, doors, ambience, music — OPEN
623 audio files acquired, but they are UI, RPG, impact, foley and mechanical sets. There is
**no** dedicated library for: human vocal reactions, vehicle engines, tyre/road noise, horns,
doors, warehouse room tone, city ambience beds, or music.
**Fix:** these live on Freesound and Sonniss, both blocked. Available options are a GitHub-mirrored
CC0 ambience pack if one exists (not found yet) or recording them.

### B7. Weapon models — OPEN
`structure/Wall_Target` and rack meshes exist, but no actual weapons. The weapon rack prop in
`world/warehouse.gd` is currently empty rails.

### B8. Vehicle wheel nodes — OPEN
89 vehicles acquired, but **it has not been verified that wheels are separate transformable nodes**,
which driving requires. Each file would need inspection.

---

## C. What the directive asked for and the library now covers

| Directive section | Coverage |
|---|---|
| 2. Warehouse — structure, doors, floors, bed, workbench, shelves, chairs, tables, lighting, electrical, decoration | **11 of 14** |
| 2. Warehouse — punching bag, dummy, mirror, roller shutter | **0 of 4** (B1–B4) |
| 2. Private yard — fence, gate, lamps, ground, containers, props, vegetation | **complete** |
| 2. Cinder City — buildings, roads, pavements, shops, signs, traffic lights, furniture, vehicles, clutter, vegetation | **complete** |
| 2. Districts — six distinct identities | assets present, **identity pass not started** |
| 3. Humans — Marcus + 10 named cast, civilians, hostiles, variety | **55 rigged characters** |
| 3. Facial features | **modelled, no blendshapes** (B5) |
| 4. Animation — 20 required categories | **14 of 20** from the 46-clip library; missing grapple, knockdown recovery, weapon handling, carrying, vehicle entry/exit, civilian activities |
| 5. Vehicles — sedan, SUV, pickup, van, motorcycle, commercial, police | **89 vehicles present; police and motorcycle not confirmed** |
| 6. Audio — 13 required categories | **UI and impacts covered; 7 categories missing** (B6) |
| 7. Licence provenance | **14 / 14 sets CC0, verified per repository** |
| 8. Review catalogue | `docs/asset-catalogue.html` — 1,489 cards, real renders |
| 9. Technical validation | measured in `docs/TECHNICAL_COMPATIBILITY.md`; **Godot import and iPhone untested** |

---

## D. The honest summary

The environment library that mission 01 needs is **complete** except for four small props that are
better modelled than bought. The character pipeline has real rigged humans with a real animation
library but stylised fidelity and no facial rig. Audio is half-covered.

What is missing that matters most is **not an asset**: it is the Godot editor step that turns glTF
into importable resources. Until that runs, nothing can be verified inside the engine.
