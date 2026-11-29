# Marcus — pass three: the hair

![The hair, before and after](previews/scans/marcus-hair-passes.png)

Pass one tried to rebuild this hair six times and lost every time. Pass two deferred it
and said the job needed an interactive groom with hand-drawn guide curves. This pass did
it without a mouse, and the thing that unlocked it was **stopping the guessing and
measuring the hair that was already there**.

---

## 1. What was actually there

The sculpt ships 5,475 separate islands. That is not a character mesh with hair on it, it
is a kitbash, and it explains why every earlier attempt mis-identified its parts:

| Measurement | Value |
|---|---|
| Total islands in `marcus_sculpted.glb` | **5,475** |
| Verts | 167,662 |
| Islands whose top sits above the scalp (1.7175 m) | **725** — the hair |
| Verts in those | 18,936 |
| Hair islands longer than 12 mm | 78 |
| Hair reaching down to | z = 1.630 |
| **Highest hair** | **z = 1.800** |
| **Highest actual scalp skin** | **z = 1.716** |

That last pair is the number this whole pass turned on. **The hairstyle carries 84 mm of
height above the skull.** Hair volume on a real head is not a surface property; it is
space. Every attempt that deleted the sculpt and grew cards from a skull surface was
asked to invent 84 mm of volume that nobody had modelled, and every one of them came back
flat, or with a dome, or with a mushroom, depending on which fake scalp I substituted.

I also got the scalp wrong twice in the other direction. The skull ellipsoid inherited
from pass one is centred at z = 1.716 with a 90 mm vertical radius, so its crown lands at
**z = 1.806** — 90 mm above Marcus's actual head. Building a cap from it produced a bowl
cut hovering in the air. That is the mushroom in `hair_v8`.

---

## 2. What the failures had in common

Twelve builds. The pattern is worth recording because it is general:

| Attempt | Method | What it actually looked like |
|---|---|---|
| v1 | Cards from the 97 long locks along their principal axes | Dandelion — cards projected off the skull |
| v2 | Narrow cards, alpha clip, measured hairline, cap | Grey helmet under a spray of splinters |
| v3 | Swept cards on spherical coordinates | Basket handles wrapping the crown |
| v4 | Rotation-matrix sweep, constant shell | Basket weave, unmistakably |
| v5 | Keep all hair, cards on a whorl flow field | **A crop** — the first real shape |
| v6 | v5 + fringe band at the hairline | Bowl cut, glossy horns where shells and cards disagreed |
| v7 | Cap conformed to an abstract ellipsoid | Mushroom, 90 mm too high |
| v8 | Cap inflated from real scalp normals | Correct cap, cards too sparse and too pale |
| v9 | One shared material for both surfaces | **Hair, but the cards were flickering plates** |
| v10 | Full-texture-tile UV per card | Strand detail correct, pale speckles |
| v11 | Darker tips, weaker normal, sheen 0.10 | **Real matte dark hair** |
| v12 | Horizontal alpha feather on each card | Card rectangles dissolve — final |

Two errors account for most of it. **Cards built root-to-tip from a root and a direction
project off a round skull** — they need to be swept on the surface, which I only got right
at v3 and still had wrong until the flow field at v5. And **two materials on one
silhouette always read as two materials** — the plastic horns in v6 and the grey felt in
v9 were not shape problems at all.

---

## 3. What shipped

The construction is the one real game hair actually uses: a solid under-mass for volume
and silhouette, cards over it for fibre.

- **Silhouette** — the artist's own geometry, all 725 islands of it, kept exactly. Its
  surface is replaced with the fibre material, so it reads as the dark interior of the
  hair mass rather than as clay. Nothing was re-invented, so coverage cannot be lost.
- **Fibre** — **28,404 cards**, 340,848 verts, laid over that surface. Roots sampled from
  9,468 points on the hair geometry; three cards per root; each card 13–32 mm long,
  6–10 mm wide. Flow is a **whorl field** — radiating from a crown point at
  (0.004, 0.075, 1.770) and biased 60% toward gravity, so it falls the way short hair
  falls instead of radiating like a sea urchin.
- **Fibre material** — 1024² RGBA strand card, 442 strands in 34 clumps, tapered with
  broken tips, alpha *clipped* at 0.52 rather than blended (blending was what produced
  the milky stacking in v2). Roughness 0.58, specular 0.24, sheen 0.10, no metallic.
- **Under-mass material** — base `(0.0085, 0.0058, 0.0044)`, roughness 0.78, specular
  0.12. Near-black, fully matte. This is what stops the pale patches.
- **Horizontal alpha feather** — the fix that ended the visible card rectangles. A card
  samples only ~22% of the tile width, so the tile's left and right edges are windowed to
  zero. A card's boundary therefore never survives the alpha test.

Total: 36.7 MB, exported as `marcus_hair_groomed.glb`.

---

## 4. Files

| File | What it is |
|---|---|
| `assets/characters/marcus/marcus_hair_groomed.glb` | 36.7 MB — body, eyes, corneas, groomed hair |
| `assets/characters/marcus/hair_strand_card.png` | 1024² RGBA strand card |
| `assets/characters/marcus/hair_strand_normal.png` | matching normal |
| `assets/characters/marcus/hair_hairline.json` | measured hairline, 72 azimuth sectors |
| `assets/characters/marcus/hair_lock_measurements.json` | all 97 long locks: centre, axis, length, width |
| `docs/previews/scans/marcus-hair-passes.png` | before / after |
| `docs/previews/scans/marcus-hair-front-2k.png` | 1600 × 2048 front |

---

## 5. What is still wrong

Being straight about it, because this is the third pass and the gaps are now specific:

1. **The fringe is too even.** The shells' bottom edge is a near-constant height, so the
   hairline sits like a straight bar. Real crops break up. Needs per-vertex variation on
   the hairline band, not another uniform sweep.
2. **No strands escape the silhouette.** Every card is inside the under-mass envelope, so
   there is no rim light catching a lone hair. That is most of what makes real hair read
   as soft at the edges.
3. **Cards do not deform with the head yet.** They are static geometry; the export has no
   weight painting on the card mesh. Correct at conversational distance, wrong in any
   animation that turns the head.
4. **Almost certainly more than the game needs.** 28,404 cards for one head is a
   close-up budget. The runtime version needs a LOD, and the honest split is roughly
   1/4 the cards beyond 3 m.
5. **Still a European textured crop.** The point in `THE_CAST_AS_IT_EXISTS.md` §5 stands
   unchanged: this city has no locs, no braids, no afro, no fade. Marcus being a crew-cut
   man is a choice the story can make, but the cast as a whole is still wrong on hair and
   this pass did not fix that.
