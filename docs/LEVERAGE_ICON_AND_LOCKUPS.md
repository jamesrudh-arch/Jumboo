# LEVERAGE — the icon and the lockups

![Lockups and icon](previews/brand/leverage-lockups.png)

## 1. The icon, rebuilt

The approved icon was a bevelled square with a thin V and a **sphere floating beneath it**.
It carried the same two faults as the wordmark: not enough weight, and a V balancing on
nothing. At small size a thin V inside a large square also spends most of its pixels on
empty plate.

The rebuild treats **the V as the whole mark**. It is large, bronze, and seated on its
fulcrum inside an Ink housing with a 250-unit chamfer, at 56% of the plate height.

| Property | Value |
|---|---|
| Plate | 2400 × 2400, chamfer 250, 8 segments |
| Mark | V + fulcrum, optically centred 4% high (a pointed form wants to sit up) |
| Housing | Ink `#10171D`, metallic 0.28, roughness 0.42 |
| V | bronze, metallic 1.0, roughness 0.165 |

## 2. The 32 px test

This is the acceptance test, and it is the reason the icon looks the way it does. Rendered
at 1024, 512, 128, 64 and 32, then shown with no smoothing so every shipped pixel is
visible in `previews/brand/leverage-icon-sizes.png`.

**It holds at 32 px.** The V reads, the fulcrum reads as a foot rather than an artefact.

**It fails below 24 px.** At 16 px the fulcrum collapses and the mark reads as a bare V.
That is the floor, and it is recorded rather than hidden — if a 16 px favicon is ever
needed it requires a separate simplified cut, not a downscale of this one.

## 3. The lockups

| Lockup | Aspect | Geometry |
|---|---|---|
| **Horizontal** | 7.45 : 1 | plate height = cap height; gap = 36% of cap |
| **Wordmark** | 6.31 : 1 | the primary form, strapless |
| **Icon** | 1 : 1 | the V and its fulcrum in the housing |

Proportions are measured, not guessed: the plate is set to the cap height exactly, and the
gap is a fraction of the cap so the relationship survives rescaling. Both are built from
the same master geometry, so they cannot drift apart.

A mistake worth recording: my first horizontal attempt rebuilt the housing from scratch and
left the **V behind in `icon.blend`**, so the plate rendered empty. The icon is one unit and
must be moved as one unit — it is now appended with its letter and its fulcrum together.

## 4. Files

| File | What it is |
|---|---|
| `brand/leverage/leverage_icon_v2.blend` | the icon scene |
| `brand/leverage/leverage_lockup_horizontal.blend` | icon + wordmark, placed |
| `brand/leverage/leverage_wordmark_only.blend` | primary form |
| `docs/previews/brand/leverage-lockup-horizontal.png` | 3200 wide |
| `docs/previews/brand/leverage-icon-512.png` | app tile |
| `docs/previews/brand/leverage-icon-32.png` | the favicon, as shipped |
| `docs/previews/brand/leverage-icon-sizes.png` | 512 / 192 / 128 / 64 / 32 + 4× zooms |
| `docs/previews/brand/leverage-lockups.png` | the whole system on one sheet |

## 5. What is still not done

1. **Stacked lockup is specified but not rendered.** Measured aspect 5407 × 2131, about
   2.54 : 1. It needs a title-card use case before its gap values are worth fixing.
2. **No monogram.** Once the mark is used at 16 px or in a HUD corner, a simplified
   two-element cut is needed — the fulcrum drops out first.
3. **The housing is a rounded cube**, not a real object. A physical plate would have a
   bezel, a thickness read, and a floor to sit on.
4. **Still DejaVu Sans Bold.** The typeface question is open and it is the single biggest
   ceiling on this mark.
5. **No colour variants.** Every asset is the dark-room version. A light-background cut, a
   single-colour cut for stamping, and a reversed cut all remain unbuilt.
6. **Nothing is exercised in motion.** The title sting and the reveal are the next thing
   in this stage.
