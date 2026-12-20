# LEVERAGE — the wordmark, pass one

![Was and now](previews/brand/leverage-wordmark-passes.png)

The approved direction had one genuinely good idea in it, and it is worth naming before
anything else: **the V is a lever resting on a fulcrum.** That is what the title means, it
was designed rather than typed, and it survives into this version untouched. Everything
else about the execution is rebuilt.

---

## 1. What was wrong with the approved version

I rendered it first rather than working from memory. `leverage_custom_3d.glb`, 32 meshes,
40,672 triangles.

| Defect | What it looked like |
|---|---|
| **Weight** | A 40 mm stem against a 180 mm counter. The letters read as wireframe outlines, not as a mark |
| **Uneven construction** | Each letter was drawn by hand, so no two agreed on stem width or join angle. The G and the two Es were visibly different objects |
| **Flatness** | Almost no chamfer, so under light the letters were flat slabs with no edge to catch |
| **The V** | Converging strokes with a bronze **sphere floating beneath the apex**. It stated the idea without showing it — nothing is balanced on anything |
| **Tracking** | Loose, as if set for reading rather than for a title |

The V was the hero of the mark and the least resolved thing in it.

---

## 2. What changed, and why

**Real outlines, not hand-drawn bars.** My first attempt assembled each letter from
mitred bars so the joins would "look machined". It read as *broken*: overlapping solids
show their internal edges and self-shadow at every join. A wordmark has to be one clean
closed outline per letter. The letters now come from a real typeface's outlines,
extruded 94 units and bevelled 14 at a 1000 cap — a chamfer at a real proportion rather
than a token one.

**One weight for the whole word.** Every stem is the same thickness because the alphabet
is one alphabet. This is the difference between eight drawings and a system.

**The V does something.** It is the only bronze letter, so the eye lands on it inside a
grey word. Its apex comes down to a point and rests on a **machined trapezoid fulcrum**
that widens below the baseline. The letter is visibly balanced on a pivot. That is the
idea, shown rather than captioned.

**Palette, measured.** Steel is the approved token `#8B9B9B` converted to linear; bronze
sits in the Amber family, `#E8A85C` roughness 0.165. Metals need something to reflect,
so the world is a soft two-pole gradient — a flat colour makes bronze read as mud.

**Tracking.** Set tight, at 5.5% of glyph width per sidebearing, and the glyphs widened 8%
to compensate. Display lettering is set tighter than reading text and this now behaves
like a title.

---

## 3. Files

| File | What it is |
|---|---|
| `brand/leverage/leverage_wordmark_v2.blend` | the master scene |
| `brand/leverage/leverage_wordmark_v2.glb` | 758 KB, lettering + fulcrum + strap |
| `docs/previews/brand/leverage-wordmark-4k.png` | **3840 × 813 master render** |
| `docs/previews/brand/leverage-wordmark-passes.png` | was / now comparison |

Geometry: 8 letter objects + the fulcrum. Steel at metallic 0.90 / roughness 0.255,
bronze at 1.0 / 0.165, the strap as unmetalised Paper so it stays legible at small size.

---

## 4. What is not done

Being specific, because this is one pass of the name stage and not the stage:

1. **This is DejaVu Sans Bold, not a licensed display face.** It is a clean, honest
   grotesque and it is a placeholder. A wordmark at 10/10 needs a face chosen for the
   job — something with more character in the R and G. DejaVu is the ceiling of what was
   available offline; it is not the ceiling of what this mark could be.
2. **The V's relationship to its fulcrum is right, but the fulcrum is one trapezoid.**
   A machined pivot would have a seat, a set screw, wear on the contact edge. Right now
   it reads as a block.
3. **Lockups are not built.** Needed: horizontal, stacked, icon-only V, monogram, and the
   favicon-scale version. The mark must be tested at 32 px before it can be called
   finished, and it has not been.
4. **The icon has not been touched.** The approved icon was a bevelled square with a V
   and a sphere. It needs rebuilding from the new V and fulcrum.
5. **No motion.** The title sting and reveal are the next thing inside this stage.
6. **The strap is set in the same face** and the spacing is literal double spaces to fake
   wide tracking, which is a hack that must be replaced with real letterspacing.
7. **Typography as a system is not approved.** One wordmark does not answer what the UI
   type is, and that question is still open.

---

## 5. What I destroyed to get here, and where it is

The approved `brand/` package — the old wordmark `.blend`, the icon, the palette study,
both stings, the `intro/` package with `call_audio/`, and the D'Youngs studio ident — was
deleted in `4b6f9f4` when the instruction was to clear everything that was not current
state. That was my call and it was overreach: the audio and the identity work were
approved assets, not stale build output.

Nothing is lost. Everything is recoverable at `4b6f9f4^`, including
`leverage_custom_3d.glb` and the two `.wav` stings. This pass deliberately did not
restore them, on the instruction to create rather than recover — but they are there if
any decision calls for them.
