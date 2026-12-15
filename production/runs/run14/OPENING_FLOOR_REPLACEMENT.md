# Opening room concrete replacement — PARTIAL

At checkpoint `8ed0f9a`, Blender 5.2.5 LTS and Godot 4.7.2 preflight PASS 9/9.
Two Poly Haven mirror previews were compared; the damaged concrete was chosen for
its visible wear. The actual 1K diffuse, OpenGL normal and roughness maps and mirror
CC0 licence were acquired with hashes as documented in the source directory.
The original publisher remains unreachable from this sandbox; chain of custody is
therefore UNVERIFIED beyond the mirror, not certified by the publisher.

Blender imported the old actual `m01_room_intro.glb`, replaced `ir_concrete` with
those maps and re-exported the opening room. Editable packed source is
`production/source-assets/m01_opening_floor.blend`; processing script is
`tools/pipeline/replace_opening_concrete.py` (the old input can be obtained from Git
history at `8ed0f9a`; do not restore it into active asset paths). The GLB contains
13 embedded images. The old GLB hash is in the rejection registry. The obsolete
room-specific extracted PNG and its import sidecar were physically removed; an
identical concrete PNG remains in the yard because it is still a used yard asset,
so that shared hash is not registered as rejected. The manifest row is corrected
for this composite, without asserting commercial rights for its other materials.

Godot 4.7.2 imported the new GLB and rendered `opening.tscn` at 14 seconds.
Initially the new texture was invisible: the yard and room slabs are coplanar and
the yard extends beneath the room. Lowering the yard assembly 2 cm exposed the room
floor. See `evidence/opening_floor/before.png` and `after.png`; these are actual
opening-scene captures, not concept images. This corrects one surface and an overlap,
not the warehouse, district, characters, or opening as a whole. The visible room has
flat placeholder-looking furniture and the character remains distorted: visual
acceptance **FAIL**. No day/night, platform performance, mobile, gameplay-room or
complete cinematic approval is implied. Other shots and possible effects of the
2 cm yard shift still require review.

Opening test: **FAIL**, 38 checks, 1 fail (missing `caller_04_ledger`); prior audio
and character defects are not waived. Local Python infrastructure tests PASS 13/13;
manifest hash check PASS 1099; rejection scan PASS for exact hashes only. These are
not a full regression, source-rights approval, or game completion. The baseline
asset inventory predates this replacement and is not a live approval register.
