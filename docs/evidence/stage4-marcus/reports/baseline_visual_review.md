# Baseline visual review — existing `marcus_hero.glb`

**Capture source:** Blender 5.2.5 LTS `bpy` import of `game/assets/models/marcus_hero.glb`, rendered in Cycles by `tools/pipeline/render_asset.py`; not a concept render. Day and night uses the same imported model and camera setup. Files are in `../before/`.

## Defects to correct before Stage 4 acceptance

1. The hair has a visibly high, bulky cap and hard side lobes. R1.6 calls for a short close haircut; the existing `Human.afro01` mesh and its silhouette do not satisfy that direction.
2. No integrated moustache/beard is present, although the private R1.6 portrait reference explicitly calls for both.
3. The close render shows distracting hard geometry around the ears/neck transition and an unnatural facial/eye read. The body needs a corrected head/neck integration and close-up eye/face inspection.
4. The current bright blue/orange top has a prominent chest mark and sportswear proportions. R1.6 says the dark polo in the likeness source is clothing context, not a design to copy, and that third-party sports branding must not ship. Marcus needs original, unbranded story wardrobe with real fit and construction detail.
5. The provided gameplay-distance T-pose is not usable final performance evidence. It demonstrates the asset's outline and material separation only; it does not prove deformation, animation or acting quality.

These observations are deliberately limited to visible defects. No image generated from the private likeness source is stored here. Current before captures are retained, unaltered, for comparison after corrections.

## Bounds measurement correction

An earlier provisional inspection attributed an approximately 2 m X span to the body. A repeat Blender 5.2.5 import isolated scene objects: `Human_export` is 1.2409 m wide, while an importer-created `Icosphere` helper is 1.9021 m wide (2.0 m in Y/Z) and has no skin groups. The helper is not part of the GLB mesh inventory; its large bounds must not be misreported as body geometry. The per-object measurements are reproducible with `tools/pipeline/stage4_marcus_bounds.py`; see `body_bounds_diagnostic.json` and `../tests/body-bounds-diagnostic.log`.

## Objective structure measurements

`../reports/baseline_inventory.json` was generated directly from the GLB JSON/binary chunks. It records 52 unique skin joints, 46 unique animation names, 46 clips with non-empty channels, and only 42 clips with time-varying output data. The four static entries are `ual_A_TPose` and the three `ual_Pistol_Aim_*` poses. These static poses are not counted as animated coverage. The hero mesh has 34 named morph targets, but their presence alone does not prove a functioning facial performance.
