# Marcus, pass one — what I built, what it proved, and what it cost

Approved direction: **C** — full treatment for Marcus, everyone else stays at conversational
distance. This is the first pass at that treatment, and it is a partial result reported honestly
rather than a win dressed up.

![Six attempts](previews/scans/hair-attempts.png)

---

## 1. The finding that changes the plan

Before touching geometry I measured the cause of the soft eyes, and it is not geometry at all.

**The entire face shares one 2048 × 2048 texture with the whole body, and the face gets about
365 × 330 pixels of it.**

Working it out from the UV atlas:

| Region | Atlas space used | Pixel size |
|---|---|---|
| Whole head | u 0.054–0.991 · v 0.009–0.980 | 1919 × 1988 (91% of atlas) |
| Eye band | u 0.059–0.796 | **~1509 × 1882** |

That reads fine until you look at the atlas itself. The head UVs are interleaved with hair cards,
denim, jacket panels and white fabric — the shell packing fills the whole tile. The actual **face
island** is roughly 420 × 420 px, and the two eye regions inside it are about **85 px wide each**.

An eye is roughly 30 mm across. At **85 px**, that is **2.8 px per millimetre** of eyeball. The
eye in a 4K frame at 30 cm occupies about 1000 px across — so the texture is being magnified
**12×**. No shader can recover detail that is not there.

**So the eye failure is a texture-budget problem, and the fix is a UV overhaul, not sculpting.**
Give the face its own UDIM tile at 4096² and the eyes jump from 85 px to roughly 700 px — an 8×
improvement — before a single polygon is moved. That is cheap, it is deterministic, and it is the
highest-leverage change available.

I did not get to it in this pass because I spent the pass on hair first. That was the wrong order
and I should have measured before I modelled.

---

## 2. The hair rebuild — six attempts, none of them good enough

The hair is 90 separate closed shells, 19,099 vertices, floating over a **completely bald scalp**
(the body mesh ends at z = 1.684 m, below the hairline). Each lock is a sculpted ribbon with a
smooth surface, which is why it reads as clay.

I tried, in order:

| # | Method | Result |
|---|---|---|
| **v1** | One guide curve per shell, 3,600 ribbons grown along each lock's principal axis | Real fibre, but the shells only partially cover the scalp — bald patches, hedgehog silhouette |
| **v2** | Keep the shells as a shrunken under-cap, root 9,000 strands on their surfaces | Full coverage, but strands radiate outward — the hairstyle's flow is lost entirely |
| **v3** | Smooth scalp dome, strands riding the guide spines | Dome reads as a **helmet**; strands read as twigs |
| **v4** | Same at 55,000 ribbons, thinner | Marginally denser, same failure |
| **v5** | Shade the original shells anisotropically with strand bump | Turns into **glossy plastic**. Proves the problem is silhouette, not shading |
| **v6** | **Real Cycles hair curves** with a proper Hair BSDF, 100,000 strands | Technically the right tool, but at render scale the strands are too sparse to read as hair — visible gaps, still twig-like |

**Nothing beat the original shell hair.** The original is clay, but at least it is clay in the
right *shape*. Every one of my reconstructions lost either the shape or the coverage.

### Why this happened, honestly

Scripting strands from a sculpt proxy is the wrong approach. The shells are not hair — they are a
rough volume that a groomer would use as a *starting block*, not as a guide. What the job actually
needs is an interactive groom: draw guide curves over the scalp by hand following the reference
haircut, then interpolate children from those. That is a sitting, not a script, and it needs the
GUI grooming tools. I was trying to approximate a grooming tool with a Python loop, and the loop
does not have taste.

---

## 3. What I would do differently, in order

**1. Face texture first — highest leverage, cheapest, and I skipped it.**
Re-UV the head onto its own UDIM tile, re-bake at 4096², add a tiling pore detail normal. Eyes go
from 85 px to ~700 px. This makes the *existing* eyes look dramatically better with zero modelling.

**2. Eye geometry second.** A 400-triangle eyeball pair — sclera sphere, cornea shell, parallax-mapped
iris — behind the existing eyelids. Once the texture is sharp, geometry gives it a real highlight
and lets the gaze move. Without the texture fix, better eyes would still be blurry.

**3. Hair last, and done interactively.** Guide curves drawn by hand, children interpolated, then
exported as cards for the game runtime. If the scalp is going to be rebuilt anyway, that is also
the moment to build the hairstyles Port Harcourt actually has rather than another European
textured sweep.

---

## 4. What is actually in the repository from this pass

Nothing was written to `assets/`. No half-finished Marcus with twig hair or a helmet. **The
original `man-rigged.glb` is untouched**, and that is deliberate — shipping my v6 would be worse
than shipping what we already have.

Committed: this document and the comparison sheet. The working scripts stay in `/tmp`, and the
curves approach is described above well enough to rebuild in a sitting.

---

## 5. The cost

This pass took a full working session and produced a diagnosis rather than an asset. The useful
outputs are real — the texture-budget measurement is the actual blocker for the face, and it was
not known before today — but I should have found it in twenty minutes by reading the atlas first,
instead of eleven rounds of geometry.

**Next step, if you agree:** texture-budget fix on Marcus's head. It is a UV and bake job, it is
deterministic, and it either produces a sharp-faced Marcus or proves the texture is not the
limitation. Either way it settles the question quickly.
