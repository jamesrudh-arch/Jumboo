# LEVERAGE — the shape system, closed

![Monograms](previews/brand/leverage-monograms.png)

This closes the shape system: four lockups, three marks, and the smallest size proved
rather than assumed.

---

## 1. The four lockups

| Lockup | Aspect | Construction | Use |
|---|---|---|---|
| **Horizontal** | 7.45 : 1 | plate = cap height, gap = 36% of cap | header, nav, watermark |
| **Stacked** | 1.45 : 1 | plate = 46% of wordmark width, gap = 52% of cap | title card, splash, end card |
| **Wordmark** | 6.31 : 1 | primary form, strapless | tight placements |
| **Icon** | 1 : 1 | V + fulcrum in the housing | app tile |

The stacked ratio matters: a stacked mark is read as a **column**, so the plate must not
equal the wordmark width or the lockup goes top-heavy. At 46% it reads as a pedestal
above the word.

One lighting fact worth recording: the stacked composition is 5,165 units tall against the
wordmark's 1,190, so a single key cannot reach both the icon and the type. Adding a
dedicated low key for the wordmark is what stopped the type rendering in shadow — visible
in the commit history as the dark first attempt.

## 2. The monograms, and why there are two

At 16 px the fulcrum's overhang rounds to nothing and leaves a **stub** under the V — which
is worse than no fulcrum at all. So there are two cuts:

| | Contents | Survives to |
|---|---|---|
| **Monogram A** | V + fulcrum | **16 px** |
| **Monogram B** | V only, 14% heavier | **16 px** |

Both hold at 16 px, which is the answer the shape system needed. A is the mark wherever the
fulcrum can read; B is the honest cut when it cannot — a heavier V with no foot pretending
to be there.

## 3. Files

| File | What it is |
|---|---|
| `brand/leverage/leverage_lockup_stacked.blend` | icon above, wordmark below |
| `brand/leverage/leverage_monogram_a.blend` | V + fulcrum |
| `brand/leverage/leverage_monogram_b.blend` | V only, heavier |
| `docs/previews/brand/leverage-lockup-stacked.png` | 1700 wide |
| `docs/previews/brand/leverage-monograms.png` | 1024 / 64 / 32 / 16 for both cuts |

## 4. What is still open in the name

The shape system is closed. The identity is not, and these are the gaps, in the order they
actually hurt:

1. **The typeface is still DejaVu Sans Bold.** This is now the single largest ceiling on
   the whole identity. Every mark is built on a placeholder grotesque chosen because it was
   the best available offline. A face with more character in the R and G would lift the
   wordmark substantially.
2. **No light or single-colour cuts.** Every asset is the dark-room version. A mark used
   over gameplay needs a reversed cut and a flat single-colour cut for HUD and stamping.
3. **The type system is not defined.** One wordmark is not a typographic system. UI sizes,
   weights, leading and the relationship between the wordmark and screen type are all
   unanswered, and this is what the menus will need first.
4. **The housing is a rounded cube**, not a real plate — no bezel, no thickness read, no
   floor.
5. **Nothing is in motion.** The sting and reveal are next.
