# Godot baseline runtime check — pre-correction hero asset

**Scope:** baseline only. This imports and exercises the current `game/assets/models/marcus_hero.glb`; it is not Stage 4 completion, corrected-asset integration, or visual acceptance.

## Environment

- Executable: `.tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64`
- Reported version: `4.7.2.stable.custom_build` (custom build; not the official GUI editor)
- Mode: headless. The build uses the dummy renderer for these runs; it provides no GPU/visual capture surface.
- Model: current committed `marcus_hero.glb` baseline

## Results

| Check | Result | Evidence |
|---|---|---|
| Project asset import | PASS, exit 0 | `../tests/godot-baseline-import.log` |
| Runtime animation sweep | PASS, 46 named entries; 42 varying clips and 4 static pose entries | `../tests/godot-baseline-clip-sweep.log` |
| Facial blendshape deformation/region assertions | PASS, 66 checks, 0 fails | `../tests/godot-baseline-face-check.log` |
| Character visual/skin-bleed capture test | BLOCKED/FAIL in this renderer: the test could not attach a duplicated model and the dummy renderer returned a null viewport texture. This is not visual evidence and does not establish garment bleed either way. | `../tests/godot-baseline-character-check.log` |
| Required Stage 4 contract | FAIL at baseline: 52 skin joints vs 68; 42 dynamic clips vs 77 | `../tests/baseline-inventory.log` |

The clip sweep confirms the engine can instantiate the GLB, seek/play imported actions, and observe finite skeleton/mesh motion. It also independently identifies the four static pose entries, so they are not promoted to animation coverage. This test does **not** prove good acting, usable contacts, corrected likeness, transitions, mobile performance, or that the new Blender source asset has been integrated.

## Limits and next verification

Blender 5.2.5 Cycles provides genuine baseline renders (`../before/`), but the available Godot build cannot produce a visual runtime capture in this environment. A corrected source/export, official GUI-capable Godot 4.7.2 runtime, and visible before/after in-game comparison are still required. No iPhone/Xogot device acceptance is claimed.
