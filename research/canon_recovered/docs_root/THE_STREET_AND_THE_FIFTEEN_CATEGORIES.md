# The street, and the fifteen-category verdict

![Material test](previews/scans/street-material-test.png)

This pass set out to answer one question that every plan in this project has been guessing
at: **can this environment reach the bar for a city, or can't it?** It can. The answer came
in two halves, and the second half is uncomfortable.

---

## 1. What this environment can actually reach

Before sourcing anything, I tested the network rather than assuming.

| Host | Reachable |
|---|---|
| `api.github.com`, `codeload.github.com`, `github.com` (git over HTTPS) | **yes** |
| `grab3d.com` | no |
| `polyhaven.com` | no |
| `ambientcg.com` | no |
| `raw.githubusercontent.com` | no |

**Only GitHub.** That rules out every asset site directly — but GitHub carries mirrors of
almost all of them, and `git clone --filter=blob:none --sparse` can pull single folders out
of a six-hundred-megabyte repository without downloading the rest. That is how this pass
worked.

---

## 2. What was sourced, and it is real

### Textures — solved

**ambientCG, 2K PBR, CC0.** Ten materials: three asphalts, four concretes, two bricks, one
paving stone. Colour, normal and roughness for each — 30 files, 2048 px, 131 MB. Verified
by reading the actual dimensions rather than trusting the folder name:

```
Asphalt003_2K-JPG_Color.jpg       2048×2048
Bricks023_2K-JPG_Color.jpg        2048×2048
Concrete021_2K-JPG_Color.jpg      2048×2048
PavingStones001_2K-JPG_Color.jpg  2048×1825
```

The mirror carries a **SHA-256 manifest for every file**, so this is traceable rather than
"downloaded from somewhere".

### Skies — solved, and this is the find of the pass

**Poly Haven HDRIs, 2K, CC0.** 37 were available; four are in the repo. The one that
matters is `cobblestone_street_night_2k.hdr` — a real European night street, sodium light
on wet stone, with actual signage in the reflections.

### Geometry — not solved

Every CC0 building repository reachable from here is **Kenney or Quaternius** — 1,252
triangles per building, 64 per barricade. That is exactly the look that was rejected, and
it is what nearly every "CC0 city" repository on GitHub actually contains. The honest
finding: **there is no CC0 scanned-architecture library on GitHub.** Photogrammetric cities
are commercial (Megascans, Poly Haven's model section, Textures.com) and their sites are
unreachable from here.

---

## 3. The test that decides it

So I built a 42 m street from authored boxes at true architectural scale — not low-poly
art, just correct construction, because a modern facade *is* a plane — and put the real
materials and the real HDRI on it.

The result is the image at the top of this document.

**What it proves.** Real 2K PBR plus a real HDRI lifts plain geometry a long way. The road
grazes, the concrete reads as concrete, and the sky does more work than the material does —
the reflections in the surfaces are of an actual street, so they are actually correct.

**What it fails at, and this is the uncomfortable half:**

1. **Windows are the whole problem.** A real facade is mostly glass, and glass needs
   geometry, reveals and depth. Boxes have none, so every facade is a blank wall. This is
   not a material issue and no texture fixes it.
2. **The vertical smearing** on the left and right walls is the mapping scale wrong — my
   error, fixable, but it shows how badly a plane takes a material meant for an object.
3. **No street furniture, no kerb detail, no doors, no signage** except what is baked into
   the HDRI.
4. **The composition is a corridor**, because boxes in a row are a corridor.

**The verdict stands: plain geometry plus real material reads as *a test*, not as a street.**
It got closer than the low-poly kit ever did, and it is not the bar.

---

## 4. The fifteen categories

The standing instruction was to cover all of them and not to decide the scope myself. Here
is every one, with a measured verdict rather than an optimistic one.

| # | Category | Source reachable | Measured | Verdict |
|---|---|---|---|---|
| 1 | **Buildings** | Kenney only | 1,252 tris, 1 texture | **FAIL.** No CC0 scanned architecture exists on GitHub |
| 2 | **Cities** (kits) | Kenney, Quaternius | 64–1,300 tris | **FAIL.** Same |
| 3 | **Environment / skies** | Poly Haven mirror | 2K HDRI, real | **PASS** |
| 4 | **Textures / materials** | ambientCG mirror | 2048 px PBR | **PASS** |
| 5 | **Trees** | Quaternius | stylized, low | **FAIL.** No scanned vegetation reachable |
| 6 | **Landscape** | ambientCG ground/gravel | 2K PBR, real | **PARTIAL.** Materials pass, terrain geometry must be generated |
| 7 | **Vehicles** | Kenney, Grab3D | 2,300 tris, 0 textures | **FAIL** |
| 8 | **Trains** | *none found* | — | **FAIL.** Nothing reachable at any quality |
| 9 | **Animals** | Grab3D fauna (20) | Skinned, low | **FAIL** at close range, usable at distance |
| 10 | **Wildlife / livestock** | same 20 fauna | — | **FAIL.** Same ceiling |
| 11 | **Rodents / insects** | Grab3D rat, frog | Low | **PARTIAL.** Pass at >2 m only |
| 12 | **Guns** | Kenney blasters | 1,620 tris, **0 textures** | **FAIL** |
| 13 | **Knives** | Kenney | Low, untextured | **FAIL** |
| 14 | **Ammunition** | Kenney | 178 tris, untextured | **FAIL** |
| 15 | **Crowd / characters** | Grab3D scans | 233k–300k tris, 2K PBR | **PASS** (already in repo) |

**Score: 3 pass, 2 partial, 10 fail.** The three that pass are the three that are
procedural or scanned by hand — skies, materials, characters. Everything that has to be
*scanned as an object* fails, because that is exactly what the reachable mirrors do not
carry.

---

## 5. What this means for the plan

The city cannot be assembled from CC0 scans in this environment. There are three real
routes and only one of them can start now:

| Route | What it needs | Can start now |
|---|---|---|
| **A. Authored architecture** | Build facades as real geometry — bays, reveals, glazing, mullions — at true scale, with the materials already in the repo. Slower, but no dependency | **Yes** |
| **B. Buy or licence scans** | Megascans, Poly Haven models, a paid architecture pack. Unreachable from here, needs a decision outside this environment | No |
| **C. Open the network** | Let this sandbox reach ambientcg.com, polyhaven.com and grab3d.com directly | No |

**A is the only route that starts today**, and the street test above is its first, worst
frame. The good news is that it is the route that scales: authored bays can be built to any
detail level, reused across a whole city, and they are the only way to get glazing right,
which the test just proved is the deciding feature.

---

## 6. What is in the repository now

| Path | Contents |
|---|---|
| `assets/materials/curated/` | 10 ambientCG 2K PBR sets, 30 files, 131 MB, CC0, with provenance |
| `assets/hdri/` | 4 Poly Haven 2K HDRIs, 26 MB, CC0, with provenance |
| `docs/previews/scans/street-material-test.png` | 1920×1080, the render above |

Both folders carry a `PROVENANCE.md` naming the source, the licence and the mirror, because
"we have textures" is worth nothing without knowing where they came from.

---

## 7. What is still wrong with this pass

1. **The test render is one frame at one time of day**, in a composition built to be a test.
   It is not a street yet and should not be shown as one.
2. **The 2K set is 131 MB for ten materials.** A full city needs dozens. A 1K runtime set
   and a 2K close-up set is the next thing to build.
3. **Nothing is authored yet.** The bay system — module widths, storey heights, reveal
   depths, glazing types — has not been designed.
4. **Ten of fifteen categories have no answer**, and the document says so rather than
   shipping the low-poly kits that already failed once.
