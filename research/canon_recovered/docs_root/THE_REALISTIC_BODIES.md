# What is reused, and why nothing low-poly is a body any more

Two questions came up while the Godot build was being extended, and both deserve
a measured answer rather than an assurance.

## 1. "Are you reusing what already exists?"

Yes — and this is now on the record so it can be checked.

The repository's own history contains a complete earlier study: `game_web/`, a
three.js build with 34 source modules and a 221-test suite. It was removed from
the working tree by `4b6f9f4` ("Clear the tree to the current state and nothing
else"), but **the design and the assets are still recoverable from git**, and
they are better than a rewrite would have been, because they were tuned and
tested rather than guessed.

What was recovered from commit `4681620` and is now in the Godot project:

| Recovered | Where it lives now | What it gave |
|---|---|---|
| `src/arsenal.js` (490 lines) | `game/combat/arsenal.gd` | 12 weapons, the ladder, `armourAt`, `resolveHit` |
| `src/mods.js` (256) | `game/combat/mods.gd` | 10 mods, one slot per kind, the trade-off checker |
| `src/arsenal.js` Loadout | `game/combat/loadout.gd` | ownership, ammo, cycling, auto-draw |
| `src/enemies.js` (307) | `game/combat/roster.gd` | 7 archetypes, 10 waves, threat curve, clip mapping |
| `src/feel.js` (289) | `game/combat/feel.gd` | shake, hitstop, decal budget, per-weapon profiles |
| `assets/arsenal/enemies` | `game/assets/arsenal/enemies` | 17 rigged models |
| `assets/arsenal/weapons` | `game/assets/arsenal/weapons` | 77 weapon models |

The design reasoning came across with the numbers. The armour-degradation
mechanic, for example, exists because the brute carries 60% armour and a wave-6
machine pistol needed 37 rounds and carried 32 — the weapon the game had just
handed the player could not finish the fight it was for. That is a measured
failure, and it is kept.

**Not recovered, deliberately:** `kenney/` (70.1 MB of 1,000–3,000 triangle
building and road kits). They were already tested and rejected in
`THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md` — "boxes in a row read as a corridor".
Pulling them back in would be building the same rejected thing twice.

## 2. "Is this actually 3D and realistic, or is it low-poly?"

Measured from the committed files, not from a catalogue:

| Asset | Triangles | Textures | Verdict |
|---|---:|---|---|
| `scans/*-rigged.glb` (20 characters) | **233,099 – 300,000** | 3 × **2048²** PBR | realistic |
| `marcus/marcus_hands_fixed.glb` | **244,257** | 3 × 2048² | realistic |
| ambientCG street set | — | **2048²** colour + normal + roughness | realistic |
| `arsenal/enemies/*.glb` | **1,848 – 7,520** | **none — flat colour** | low-poly |
| `arsenal/weapons/*.glb` | **350 – 1,660** | none | low-poly |

So the concern was correct: the recovered collector rigs are 4–7k triangles with
no textures at all. Dropped next to a 300,000-triangle scanned worker they would
read as placeholders.

### The fix, and it does not need new art

The scans and the CC0 packs share the same skeleton description:

- Scans: 24 bones, Mixamo naming (`Hips`, `Spine`, `LeftUpArm`…), 54 with fingers on `man`/`woman`
- Quaternius/CC0 donor rigs: the same chain under different names

So the low-poly rigs are **animation donors only**. `tools/retarget_animations.py`
bakes the donor clips onto the scanned skeleton with a world-space rotation-delta
method — invariant to bone roll, length and scale, which is why it works across
two authors who never agreed on axis conventions. Verified numerically on the
300k-triangle `construction-worker`:

| Clip | Evidence it is real deformation |
|---|---|
| `walk` | hip-to-head height 1.83 → 1.77 m, front-to-back span 0.54 → **1.14 m** (a stride) |
| `death` | height 1.76 → **1.27 → 0.91 m**, width 0.79 → **1.14 m** (it collapses) |
| `shoot` | right hand y −0.084 → **+0.049** and back (recoil), legs static (standing fire) |
| `idle` | holds, which is what it should do |

Available donor clips, all CC0 (Quaternius Universal Animation Library, mirrored
at `J-Ponzo/gltf-universal-animation-library`): `Idle_Loop`, `Walk_Loop`,
`Jog_Fwd_Loop`, `Sprint_Loop`, `Crouch_Idle_Loop`, `Crouch_Fwd_Loop`,
`Pistol_Idle_Loop`, `Pistol_Aim_*`, `Pistol_Shoot`, `Pistol_Reload`,
`Punch_Jab`, `Punch_Cross`, `Hit_Chest`, `Hit_Head`, `Death01`, `Roll`,
`Interact`, `PickUp_Table`, `Idle_Talking_Loop`, `Sitting_*`, `Jump_Start`,
`Jump_Land`, `Dodge`, `Spell_Simple_*`, `Sword_*`.

The bodies in the street are therefore the realistic scans. The enemies that are
*not* human — the pack animals, the flyer — keep their own rigs, because there is
no scanned equivalent and a low-poly creature at distance is not the same
problem as a low-poly human at two metres.

## 3. Where to draw the line on file size

A scanned body with textures is ~13.3 MB, of which **3.4 MB is index data** —
the cost of 300,000 triangles. The 20 scans total 270 MB, which cannot ship
inside a browser pack or a GitHub-friendly zip.

Plan: keep the full-detail scans as the source of truth in `assets/`, and cook a
game set with:

- welded vertices and a decimated LOD where the silhouette survives (target
  ~60–90k triangles per body, which at 1–10 m is indistinguishable)
- textures downsampled 2048 → 1024 (measured: the base-colour atlas is 517 KB at
  2048, so 1024 costs almost nothing in bytes and keeps the fabric detail)

and the same for the enemies the game actually spawns.

That is a **cook step**, not a re-author: the geometry and the atlas are the ones
already in the repository, just packaged for a game that has to load in a browser
and download over a phone connection.
