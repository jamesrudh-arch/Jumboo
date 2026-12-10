# Ashfield architecture rebuild — first pass (owner-directed)

The owner chose "rebuild Ashfield architecture properly" over a materials-only pass. This records exactly
what changed, what it measured, and what it did not fix.

## Measured before / after

| Block | Triangles before | After | Bytes before → after |
|---|---|---|---|
| `ashfield_street.glb` | 1,194 | **5,018** | 549,548 → 434,308 |
| `ashfield_buildings.glb` | 21,356 | **21,500** | 2,377,512 → 1,469,008 |

Both validate clean: `GLBVAL errors=0 warnings=0`.

## What was actually added

Previous state, established by reading the generators rather than the file sizes: buildings were a solid
cube with thin boxes stuck on the outside for windows, sills and lintels, with **no boolean cutting anywhere
in the pipeline**. An "opening" was a dark panel on a wall surface.

New `tools/pipeline/build_detail.py` provides the detail library, and it is now wired into the live builder
path (`art_architecture.ashfield_building`, which is what actually runs — the older
`gen_city_blocks.building_face` is dead code and was left alone):

* `punch_openings()` — EXACT-solver boolean apertures, so each opening is a real hole with a visible reveal.
  Verified in isolation: a wall goes 8 → 16 vertices and 28 triangles when one opening is cut.
* Window grids are now cut through the wall mass in a **single boolean pass per building** (one modifier
  evaluation, not one per window).
* Recessed shopfronts: the ground-floor line is cut back 0.45 m, then glazed with head, sill, mullions and a
  roller shutter, so a shop reads as a space rather than a decal.
* Doorways are cut through the wall (passable), not drawn on it.
* String courses, plinth and damp course as projecting elements, for a shadow line at street distance.
* Rooftop AC condensers with fan discs, alongside the existing tanks and vents.
* **Street trees** (tapered trunk + three ico-sphere canopies, 12 per street) and **flood lamps** (pole,
  cantilever arm, head and emissive lens, 8 per street). Vegetation required a new `leaf` surface, which
  did not exist in any of the six district palettes; it was added to all six.

## Defect found and fixed while doing this

`_place_home_shell()` placed the M01 mission room — measured from its own AABB at 6.15 × 6.43 × 3.0 m —
at `HOME_DOOR + Vector3(4.6, 0, 0)`. With `HOME_DOOR.x = -9.4` that is x = -4.8, i.e. in the middle of an
11 m carriageway. A room-sized solid box was standing in the road in every third-person view. It is now
positioned by its own extents so its street face sits behind the left-hand facade line (x = -12.9).

## What this does NOT fix — and should not be read as fixing

* **The window openings are cut but not yet visible as holes from the street.** The interior glazing plane
  is 0.10 m behind the facade and the exposed blocks are single shells with no room volume behind them, so
  at street level the openings still read as dark panels. The infrastructure to cut real apertures is now
  in place and proven; seeing through them needs the interiors joined to the building shells.
* **The M01 room is a sealed box.** It has no doorway, so it is not yet enterable. `m01_room.glb` needs a
  doorway cut and the `FlatDoor` node wired to it — that is task 3 of this work, not done.
* **Materials are still procedural, not researched PBR.** No CC0 PBR texture source is reachable from this
  sandbox: ambientCG and Poly Haven are firewalled, and the ambientCG mirrors on GitHub
  (`fabien-michel/sweethome3d-textures-ambientcg`) ship previews plus download scripts, not the maps.
* **The district is still one street of repeated plots.** Real architectural variety, corner buildings,
  cross streets and a second terrace line remain outstanding.

So: measurable progress on the largest quality gap, honestly partial. Run 02's architecture requirement
remains **UNVERIFIED** for PASS, and the district is still not production-quality.
