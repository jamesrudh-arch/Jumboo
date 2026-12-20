# Visual Review Readiness — what can be judged, and what cannot

**Prepared:** 6 December 2026. **Nothing acquired, downloaded or created.** **Files:**
`research/review/index.html` (the review experience), `research/review/review.json` (its data),
`research/review/build_review.py` (generator).

---

## 0. What this is

A guided review of the entire proposed visual and audio identity of CINDER CITY, built from the
existing 187-record encyclopedia. The point is to let you inspect and mark assets — not to add,
acquire or approve anything on your behalf.

**The central finding:** the inventory is **wide but not deep**, and **39% of it cannot be visually
judged at all** because no preview exists. Of the 86 records with no preview, 43 are population
archetypes and 42 are custom-production or unresolved slots that by definition have no product.
That leaves a genuinely reviewable core of about **101 records**.

---

## 1. Audit against the complete scope of the game

### Field coverage against your 14 requirements

| Required field | Records carrying it | Missing | Verdict |
|---|---|---|---|
| Exact asset name | 187 / 187 | — | complete |
| Visual preview | 101 / 187 | 86 | **54%** |
| Original source | 187 / 187 | — | complete |
| Download / product page | 128 / 187 | 59 | **68%** |
| Licence + commercial use | 187 / 187 | — | complete |
| File format | 128 / 187 | 59 | **68%** |
| Polygon / geometry | 115 / 187 | 72 | **61%** |
| Textures / materials | 95 / 187 | 92 | **51%** |
| Rigging availability | 84 / 187 | 103 | **45%** |
| Animation availability | 77 / 187 | 110 | **41%** |
| Mobile compatibility | 158 / 187 | 29 | **84%** |
| **Required optimisation** | 0 / 187 | 187 | **FIELD DOES NOT EXIST** |
| District relevance | 187 / 187 | — | complete |
| **Mission relevance** | 0 / 187 | 187 | **FIELD DOES NOT EXIST** |
| Acquisition status | 187 / 187 | — | complete |
| **Approval status** | 0 / 187 | 187 | **FIELD DOES NOT EXIST** (by design — it is yours to set) |

**Three of the fourteen fields do not exist in the data model.** They are shown as `NOT RECORDED`
in the review, not filled with placeholders. Adding them is a schema change and is deliberately not
done here.

### What the 187 records actually are

| Type | Count | Preview | Product page |
|---|---|---|---|
| Downloadable model | 100 | 80 | 100 |
| Animation asset | 10 | 8 | 10 |
| Visual reference | 10 | 10 | 10 |
| Custom production | 57 | **1** | **1** |
| Unresolved | 10 | 2 | 7 |

The 57 custom-production records are things that **do not exist anywhere** — they must be
commissioned. A catalogue cannot preview something that has never been made, and this page does not
pretend otherwise.

---

## 2. Navigation and accessibility

Every category is reachable from the sidebar with its record count. Twenty-two categories:
Animation 11 · Architecture 15 · Audio 7 · Businesses 1 · Characters 13 · Clothing 4 · Crowd 7 ·
Faces 3 · Infrastructure 5 · Interiors 9 · Lighting 1 · Materials 7 · Population 43 · Props 16 ·
Rigging 1 · Technical 1 · Type 3 · UI 8 · VFX 3 · Vegetation 3 · Vehicles 13 · Wildlife 13.

Sections: Overview · Field audit · Asset categories · Audio library · Districts · Requirement
coverage · 48 missions + 6 interludes · Review summary. Filterable by category, type, sourcing
status, review state and preview availability, with free-text search.

---

## 3. Images, previews, turntables and audio

**What is shown:** 101 records with real recorded images (267 image references in all), plus 15
contact sheets for animation and architecture records. Clicking any preview opens a lightbox with
arrow-key navigation through that record's images. Verified: **101 / 101 images load, zero broken.**

**What is honestly absent:**

- **86 records have no image.** They render a labelled empty slot — *"NO PREVIEW RECORDED — no
  generic thumbnail used"*. No stock image, icon or stand-in is ever substituted.
- **No turntables exist.** The data model has a `motion` field and it reads `MOTION_STILL` for 144
  records and `NONE` for 43. Neither value means motion. **There is not one turntable or animated
  preview in this repository.**
- **No audio has been heard.** There is not a single `.wav`, `.mp3` or `.ogg` file on disk. The
  Freesound preview CDN is unreachable and direct downloads returned connection resets. All 42 sound
  records carry **page-level metadata only** (32 page-verified, 10 unverified). Nothing is marked
  auditioned, because nothing was auditioned.

---

## 4. District and environmental audit

| District | District-specific records | Including shared `all` records |
|---|---|---|
| Ashfield | 53 | 134 |
| Harbor Row | 28 | 109 |
| Neon Mile | 24 | 104 |
| Hollows | 45 | 126 |
| Foundry | 22 | 103 |
| Crown Square | 26 | 107 |

Those totals look healthy until the composition is examined: 80 of the 187 records are tagged
`all`, and 43 of those are population archetypes rather than district architecture, signage,
businesses or dressing. **No district has dedicated coverage of its own identity** — the thing that
makes Ashfield look like Ashfield rather than a generic street.

**Environmental categories that do not exist at all:** dedicated signage; street-furniture wear;
decal and grunge sets; doorway and entrance kits; market stall and roadside-economy dressing;
cinematic camera rigs. Each of these is required by §11 of the canon (*"the six districts must be
distinct in architecture, street life, economic activity, soundscape, lighting, security, transport,
social behaviour"*) and none has a record.

---

## 5. Requirement coverage — the honest denominator

The 187 records are **not** the requirement list. There are **70 requirements**, and
**8 have zero records**:

| Requirement | What is missing |
|---|---|
| `RQ-CHR-VAR` | Per-character wardrobe variants across acts (30–50) |
| `RQ-ANI-VEH` | Vehicle animation: wheels, suspension, doors, wipers |
| `RQ-UI-TEX` | UI textures, patterns, gradients, grunge overlays |
| `RQ-UI-MAP` | Map, radar, minimap, waypoint, navigation |
| `RQ-CAM` | Camera rigs, cinematic transitions, shake, shoulder rigs |
| `RQ-TECH-COLL` | Collision meshes, physics bodies, navmesh |
| `RQ-TECH-LOD` | LOD chains and impostors |
| `RQ-TECH-PERF` | Performance budget and device validation |

A further 12 requirements are addressed by exactly **one** record. "Addressed by one record" is not
coverage; for a requirement needing 60+ items, one lead is a starting point.

---

## 6. Canon traceability — 48 missions and 6 interludes

All 48 missions and all 6 interludes remain visible in the review, each with its true state.

- **3 missions carry an anchor** (M38 Nina betrayal, M46 Theo truth, M48 Vane finale): *"ANCHOR —
  event confirmed, dossier missing"*.
- **45 missions**: *"UNRESOLVED — no approved content exists"*.
- **6 interludes**: *"UNRESOLVED — no approved content exists"*.

**No mission-specific asset requirement is attached to any mission.** A mission's prop list follows
from its content; where the content does not exist, attaching requirements would mean inventing it.
Anchors confirm an *event*, not a scene, so even they cannot yield a prop list. This is the correct
state, not an oversight.

---

## 7. Records that lack sufficient evidence for approval

| Deficiency | Records |
|---|---|
| No visual preview — cannot be judged on appearance | **86** |
| No product or source page — cannot be verified or bought | **59** |
| Licence not page-verified (70 "secondary", 62 unknown) | **132** |
| Zero acquired — no file exists for any record | **187** |

**A record is only genuinely approvable when it has a preview you can see, a page you can verify and
a licence read from that page.** By that standard, 70 records qualify outright; 117 do not. The
review page states this rather than letting a card look approvable because it exists.

---

## 8. The review experience

- **Individual inspection** — one card per record with its preview, source, page, licence and every
  technical field on file.
- **Comparison** — filter by category or type to view alternatives side by side; lightbox for
  full-size comparison.
- **Marking** — every card has **APPROVED / REJECT / REPLACE** and a free-text note.
- **Persistence** — decisions and notes save in the browser; **Export review JSON** writes a file.
- **Summary** — counts of approved, rejected, needs-replacement and unreviewed across 187 records
  and 42 sounds, with per-group progress bars.

**229 reviewable items** (187 records + 42 sounds). Everything starts **unreviewed**. Nothing is
approved by default, and a record marked APPROVED here still means *no file has been acquired* —
acquisition status and approval status are deliberately separate.

---

## 9. What is preserved

Nothing existing was modified, reset or overwritten. `assets.json` (187 records), `sounds.json`
(42 records), `canon.json`, `tech.json`, `integrity.json`, `reconciliation.json`, `provenance.json`
and all 81 recovered canon documents are untouched. The review reads them and writes only into
`research/review/`.

The original encyclopedia remains at `research/catalogue/index.html`, still passing 30/30 integrity
checks with 884/884 images decoding.

---

## 10. Honest bottom line

**The review is ready and it is usable, but it covers less of the game than 187 records suggests.**

- **101 of 187 records can actually be looked at.** The other 86 cannot be judged on appearance,
  and 57 of those are commissions that do not exist yet.
- **No turntable, no animation preview and no audio sample exists.** Those three requested
  capabilities cannot be delivered from this repository's contents, and are reported as absent
  rather than simulated.
- **Eight requirements have no record at all**, and no district has identity-specific coverage.
- **Every mission-specific requirement is unresolved**, correctly, because the mission content does
  not exist.

**The single most useful thing this review can do next** is let you reject the custom-production and
population records outright — 100 of the 187 — so the inventory stops carrying things that are
placeholders rather than proposals.

**Production has not started. Awaiting your approval.**
