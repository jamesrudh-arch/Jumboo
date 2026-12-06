# Asset Inventory Triage — complete record-by-record assessment

**Date:** 6 December 2026 · **Base:** `97093f0` (= `main`) · **Nothing acquired, generated or implemented.**

**Companion data (every decision machine-readable):** `research/triage/triage.json`
**Decision engine (rules live here, not in prose):** `research/triage/build_triage.py`
**Inspection surface:** `research/review/index.html`

---

## 0. Repository state, verified

| Check | Result |
|---|---|
| Current branch | `main` |
| HEAD | `97093f0599ded9bfaf16f6732de868852f658f64` |
| `97093f0` reachable from `origin/main` | **yes** |
| `97093f0` == `main` tip | **yes** |
| Remote `refs/heads/*` | `main` only |
| PR #114 imported | **no** — unrelated root commit `bb2049e`, no common ancestor, temp ref deleted |
| Working tree | clean |

**On submitting this through a clean branch based on `main`:** I cannot create or switch branches
in this session. More importantly, there is nothing to submit *through* a PR — this work lands
directly on `main`, as all prior work in this repository has. A PR from `main` to `main` has an
empty diff and GitHub rejects it. **This is a decision for you, not a step I can take.** If you want
PR-based review, the session needs to be started on a working branch; I have flagged this twice and
will not keep re-flagging it.

---

## 1. The decision rules

Every one of the 229 records was assessed by code against declared rules, so no decision rests on
my assertion. The rules, in application order:

| Decision | Meaning | Criterion |
|---|---|---|
| **APPROVE** | Greenlight to acquire (source) or to produce against (requirement) | Page-verified licence + live page + real preview |
| **REJECT** | Evidence contradicts the record | A specific, quotable contradiction |
| **REPLACE** | Right requirement, wrong vehicle | Placeholder, reference-as-asset, or lead too weak to act on |
| **HOLD** | Legitimately undecidable today | Blocked on canon, owner decision, or absent information |

**Two corrections were made to my own first pass, and they matter:**

1. I initially rejected three records for having an *unread licence*. **That was wrong.** An unread
   licence is *absent evidence*, not a contradiction. All three were reclassified to **REPLACE**.
   Rejecting on missing information would have destroyed legitimate leads.
2. `AUD-02` (Freesound) was first flagged for non-commercial language. On inspection the record
   itself says *"Not a blanket-safe source"* — that **is** a documented contradiction, so it stands
   as the single REJECT.

### What APPROVE does and does not mean

This distinction is load-bearing, so it is recorded per record in `approve_kind`:

- **`SOURCE` (38 records)** — the source is worth acquiring: a real page, a readable licence,
  preview imagery of the actual product. **The asset is still unacquired and unverified as files.**
- **`REQUIREMENT` (38 records)** — the *requirement specification* is sound enough to produce
  against. Approves a description, not an asset. No file exists and none can be downloaded.

**No APPROVE anywhere means "this asset is production-ready."** Not one entry has been acquired.

---

## 2. Complete triage: all 187 asset records

### Totals

| Decision | Assets | Sounds | Total |
|---|---|---|---|
| APPROVE | 76 (38 source + 38 requirement) | 32 | **108** |
| REJECT | 1 | 0 | **1** |
| REPLACE | 84 | 10 | **94** |
| HOLD | 26 | 0 | **26** |
| **Total** | **187** | **42** | **229** |

### By decision code

| Code | Count | Records |
|---|---|---|
| `LICENCE_SECONDARY` | 50 | Commercial leads whose licence was recorded second-hand, not read from the source |
| `EVIDENCED_LEAD` | 37 | Strongest class: page licence + page + preview |
| `POP_DISTRICT_BOUND` | 34 | District-scoped generic population archetypes |
| `LEAD_NO_PREVIEW` | 22 | Named products with a page but no preview to judge |
| `CANON_LOCKED_CHARACTER` | 10 | The ten named characters |
| `REFERENCE_NOT_ASSET` | 9 | Visual references that are not the asset |
| `POP_NO_DISTRICT_IDENTITY` | 9 | Population scoped to `all` |
| `AUDIO_LIBRARY_EVIDENCED` | 4 | Real licenced libraries with unresolved clip selection |
| `LICENCE_UNREAD` | 3 | Licence never read |
| `CANON_BLOCKED_MISSION` | 3 | M38/M46/M48 props |
| `COMMISSION_SERVICE_VERIFIED` | 1 | `RIG-02` ARKit blendshape service |
| `CANON_BLOCKED_MISSION`, `CASTING_APPROVAL` | 1 | `AUD-04` voice |
| `MUSIC_DIRECTION` | 1 | `AUD-05` music |
| `OWNER_BRANDING` | 1 | `UI-05` logo |
| `LICENCE_MIXED_UNTRIAGED` | 1 | `AUD-02` Freesound |
| `INSUFFICIENT_EVIDENCE` | 1 | `CH-04` |

### The 57 custom-production records, individually

**The ten named characters — all HOLD (`CANON_LOCKED_CHARACTER`)**

`CHR-01` Marcus · `CHR-02` Theo · `CHR-03` Nina Okafor "Switch" · `CHR-04` Calloway ·
`CHR-05` Hanlon · `CHR-06` Maddox · `CHR-07` Lila Voss · `CHR-08` Mags · `CHR-09` Ruiz ·
`CHR-10` Augustin Vane

**Reason (identical, and it is the honest one):** canon §06 requires a dossier with approved name,
role, appearance, voice, history, public face, private objective, secrets, leverage, relationships,
faction ties, appearances, arc and final state. **None exists.** There is no age, build, ethnicity,
wardrobe, scar, silhouette or reference art for any of them. They cannot be approved, and they must
not be rejected — the requirement is real, the design authority is missing. They unblock the moment
the master story supplies appearance descriptions.

**The 43 population archetypes — 34 APPROVE (`POP_DISTRICT_BOUND`), 9 HOLD (`POP_NO_DISTRICT_IDENTITY`)**

Approved, by district: Ashfield 7, Harbor Row 5, Neon Mile 6, Hollows 6, Foundry 5,
Crown Square 5. Each is explicitly *"a GENERIC population archetype — a production requirement, not
a canon character. No name, history or story role is implied."* They are derived from that
district's documented power structure, and each district currently has almost no population of its
own, so they are genuinely needed.

Held: `POP-A35`–`POP-A43` — courier, homeless person, street sweeper, photographer/tourist, runner,
nurse, construction worker, mother with pram, conversation pair. All scoped to `all`. Legitimate
crowd requirements, but they **differentiate no district**, and canon §11 requires the six districts
to be distinct. Retain, but they cannot substitute for district identity.

**Branding, voice, music, mission props — 5 HOLD, and none is a research question**

- `UI-05` logo/title/act cards — **`OWNER_BRANDING`**. Not mine to decide.
- `AUD-04` ten voice leads — **`CASTING_APPROVAL`**. Needs casting and dossiers.
- `AUD-05` music — **`MUSIC_DIRECTION`**. No brief in canon.
- `MISSION-38`, `MISSION-46`, `MISSION-48` — **`CANON_BLOCKED_MISSION`**. The scenes do not exist.
- `RIG-02` ARKit blendshape service — **APPROVE** (`COMMISSION_SERVICE_VERIFIED`). Real provider,
  page-verified licence, previews of output. A commission, but documented well enough to engage.

### Sources and evidence classes

| Class | Count | Treatment |
|---|---|---|
| Page-verified + URL + preview (`EVIDENCED_LEAD`) | 37 | **APPROVE** |
| Licence `secondary`, everything else strong | 50 | **REPLACE** — read the licence at source |
| Page but no preview | 22 | **REPLACE** — cannot approve sight-unseen |
| Visual references | 9–10 | **REPLACE** — proves appearance, is not the asset |
| Licence never read | 3 | **REPLACE** — missing evidence |
| No page at all | — | **REPLACE** |

**The single largest finding: 50 records are strong commercial leads whose licence was recorded
second-hand.** That is one afternoon of reading licence pages away from being approvable, and it is
the highest-yield unblocking action in the whole inventory.

---

## 3. Sound records — all 42

| Decision | Count | Basis |
|---|---|---|
| **APPROVE** | 32 | Freesound page verified: duration, format, licence, author read from the page |
| **REPLACE** | 10 | Page not verified in this pass |

**What this approval does not mean:** no clip has been auditioned and there is not one audio file on
disk. The Freesound preview CDN is unreachable and direct downloads returned connection resets. This
approves the **source and its metadata**, nothing about how anything sounds.

---

## 4. Six-district asset requirements matrix

Canon §11 requires the districts to be distinct in architecture, street life, economic activity,
soundscape, lighting, security, transport and social behaviour. Measured against that:

| District | Canon identity | District-specific records | Categories absent | Identity-critical gaps |
|---|---|---|---|---|
| **ASHFIELD** | Opening district; street-level debt economy; first leverage; first permanent cost | 53 | Characters, Clothing, Faces, Rigging, Technical, UI | No tenant-block or debt-collection props; no pawn/lender frontage; no stoop/courtyard dressing |
| **HARBOR ROW** | Logistics, docks, cargo, controlled access | **28** | + **Infrastructure, Interiors**, Vegetation | **No dock infrastructure at all**; no customs interior; no cargo/container dressing; no floodlighting |
| **NEON MILE** | Nightlife, influence, money, information; social leverage | **24** | + **Lighting, Audio, Wildlife**, UI | No club signage; no casino tables; no neon/LED set; no queue or bouncer furniture |
| **HOLLOWS** | Institutional power, surveillance, coercion, public order | 45 | + **Crowd, VFX**, UI | No surveillance cameras; no checkpoint or precinct; no crowd-control barriers; no holding cell |
| **FOUNDRY** | The industrial machinery behind the city | **22** | + **Infrastructure**, Lighting, Materials | No plant machinery; no conveyor/gantry; no ducting; no hazard dressing; no control room |
| **CROWN SQUARE** | Power network in direct confrontation; corporate | 26 | + **Lighting, VFX**, Businesses | No tower lobby; no boardroom; no security turnstiles; no plaza or monument |

**What this table actually shows:** every count is inflated by shared `all` records. The
district-specific column is the real number, and it ranges from **22 to 53** across a district that
carries eight missions. **Four of six districts lack the category that defines their identity** —
Harbor Row has no infrastructure, Neon Mile no lighting, Hollows no crowd, Foundry no infrastructure.
A district cannot read as itself without the things that define it, and in each case those things
are missing.

**Categories absent from all six districts:** Characters, Clothing, Faces, Rigging, Technical, UI.
The first five are cross-district by nature and correctly scoped `all`. **UI absent from every
district is wrong** — each district needs its own map, signage and interface treatment, and canon
requires distinct lighting, security and transport per district, all of which surface in UI.

---

## 5. Character and population requirements matrix

| Requirement | Need | Records | Evidence | Decision |
|---|---|---|---|---|
| Ten named characters | 10 | 10 (`CHR-01`–`CHR-10`) | **None** — no approved appearance | **HOLD** (canon-locked) |
| Character rigs | 1 rig + 1 facial | `RIG-01` ref, `RIG-02` service, `RIG-03` ref | Page-verified service | APPROVE (RIG-02), REPLACE (refs) |
| Crowd archetypes | 24–40 | 43 | District-derived, generic | 34 APPROVE, 9 HOLD |
| Crowd variation system | 200+ instances | `CH-01`–`CH-08`, `CH-04` | Mixed | 0 APPROVE — 7 REPLACE, 1 HOLD |
| Per-character wardrobe | 30–50 variants | **0** | — | **GAP — no record exists** |
| Bodies/faces/hair | n/a | `POP-01`–`POP-06`, `FACE-*` | Partly sourced | Mixed |

**The character problem in one line:** the ten characters the story is *about* have nothing, while
the crowd the story walks past has 34 approved production requirements. That is the correct triage —
you cannot design Marcus from nothing, but you can produce a dockworker from a documented job
description — but it means **zero named-character production can begin**.

---

## 6. Technical asset requirements matrix

| Requirement | Records | Records with evidence | Status |
|---|---|---|---|
| Mobile performance budget | `tech.json` (derived) | derived, not a product | **GAP — no validation on device** |
| PBR material library | 7 (`MAT-*`, `ENV-01`) | 4 page, 3 secondary | Partial |
| Shaders | — | — | **GAP — no record** |
| Collision / physics / navmesh | — | — | **GAP — no record** |
| LOD chains and impostors | — | — | **GAP — no record** |
| Rigging pipeline | 3 | 1 page-verified service | Partial |
| Textures / materials field | 95 / 187 records | — | 92 records silent |
| Polygon data | 115 / 187 records | — | 72 records silent |
| Required optimisation | **field does not exist** | — | **STRUCTURAL GAP** |
| Mission relevance | **field does not exist** | — | **STRUCTURAL GAP** |
| Approval status | **field does not exist** by design | — | Deliberate |

**Four technical requirements have no record at all**, and two required fields do not exist in the
schema. This is the weakest area of the inventory and the area most likely to derail a mobile build:
the game targets iPhone 13 mini floor and nothing in the inventory demonstrates it will fit.

---

## 7. Missing production specifications

| Missing specification | Consequence |
|---|---|
| Character dossiers ×10 (15 fields each = 150 values) | No named character can be modelled, cast or voiced |
| Mission dossiers (45 × 15 = 675 values) | No mission prop list can be derived |
| Interlude specifications (6 × 10 = 60 values) | No interlude content can be planned |
| Ending branch logic ×4 | Ending stings and cards cannot be specified |
| Faction architecture ×6 | No faction insignia, territory or NPC dressing |
| Required-optimisation field | No record states how it must be optimised for mobile |
| Mission-relevance field | No record is traceable to a mission |
| District identity briefs ×6 | No district has an authored look to design against |

---

## 8. Prioritised acquisition register

Ordered by unblocking value per unit of effort. **Nothing here is authorised to begin.**

### Tier 1 — Unblocks the most for the least effort (no owners' decision needed)

| # | Action | Records | Why first |
|---|---|---|---|
| 1 | **Read 50 licences at source** | 50 `LICENCE_SECONDARY` | One afternoon converts 50 REPLACE into likely APPROVE. Highest yield in the inventory. |
| 2 | **Capture 22 previews** | 22 `LEAD_NO_PREVIEW` | Converts 22 unapprovable leads into judgeable ones. |
| 3 | **Read 3 unread licences** | `WILD-04`, `VEH-05`, `VEH-08` | Trivial; may clear three unknowns. |
| 4 | **Add the 3 missing schema fields** | 187 records | Without them no record can be approved, mission-traced or optimised. Structural prerequisite. |

### Tier 2 — District identity, the largest creative gap

| # | Action | Districts | Why now |
|---|---|---|---|
| 5 | **Harbor Row infrastructure + interiors** | Harbor Row | A dock district with no docks. 28 records for 8 missions. |
| 6 | **Foundry plant machinery** | Foundry | No infrastructure, no lighting, no materials. |
| 7 | **Neon Mile lighting + signage** | Neon Mile | Nightlife district with no lighting records. |
| 8 | **Hollows surveillance + crowd control** | Hollows | Institutional district with no cameras, barriers or crowd. |
| 9 | **Crown Square corporate interiors** | Crown Square | No lobby, boardroom or turnstiles. |
| 10 | **Ashfield street economy props** | Ashfield | Best-covered district, still missing the debt-economy dressing. |

### Tier 3 — Technical prerequisites for a phone build

| # | Action | Why |
|---|---|---|
| 11 | **Mobile performance validation** | iPhone 13 mini floor is asserted, never demonstrated |
| 12 | **LOD and impostor strategy** | No record; a city of this density will not fit without it |
| 13 | **Collision / navmesh pipeline** | No record |

### Tier 4 — Blocked on the owner, not on research

| # | Action | Blocked by |
|---|---|---|
| 14 | Ten character appearances | The master story (30 Nov 2026) |
| 15 | Logo, title, act cards | Owner branding decision |
| 16 | Voice casting | Owner casting decision |
| 17 | Music direction | Owner artistic direction |
| 18 | Mission 38/46/48 props | Mission content that does not exist |

---

## 9. Mission and interlude traceability

All 48 missions and 6 interludes remain visible in `research/review/index.html` with true states:
3 anchors (*"event confirmed, dossier missing"*), 45 missions and 6 interludes
(*"no approved content exists"*).

**Mission-specific asset requirements remain empty on all 54 rows.** Attaching props to a mission
whose content does not exist would be inventing that content. The three anchors confirm an *event*,
not a scene, so even they cannot yield a prop list. This is the correct state and it is deliberate.

---

## 10. Remaining production blockers

| # | Blocker | Severity | Owner |
|---|---|---|---|
| 1 | **The 30 Nov 2026 master story does not exist in any accessible source** | **Critical** | Owner — must supply |
| 2 | Ten named characters have no appearance | **Critical** | Blocked on #1 |
| 3 | 45 mission dossiers + 6 interludes absent | **Critical** | Blocked on #1 |
| 4 | No asset acquired; 0 files verified | **High** | Resolved by Tier 1 |
| 5 | No mobile performance validation | **High** | Engineering |
| 6 | No turntable, animation preview or audio sample exists | **High** | Environmental limit |
| 7 | 50 licences recorded second-hand | **Medium** | Tier 1 |
| 8 | Four districts lack their defining category | **Medium** | Tier 2 |
| 9 | Four technical requirements have no record | **Medium** | Engineering |
| 10 | Three schema fields missing | **Medium** | Tier 1 |

---

## 11. Honest bottom line

**The triage is done and every one of the 229 records has a decision with a stated reason.** The
inventory is in better shape than it looked — **76 assets and 32 sounds are approvable today**, which
is more than the bare "101 with previews" suggested, because many records are requirement
specifications that never needed a product image.

**But the two hardest blockers did not move, because they cannot move.** The ten characters the
story is about, and the 45 missions it is told through, are still design authority that does not
exist in this repository. Triage cannot fix that, and I have not pretended it can.

**Thirty-eight of the 76 approvals are requirement specifications, not sources.** That number is
recorded per record precisely because it would otherwise inflate the headline. Read "76 approved"
as *38 things you could buy and 38 things you could specify* — and not one of them acquired.

**The single highest-value action is reading 50 licence pages.** It is dull, it needs no owner
decision, and it would roughly double the actionable inventory.

**No production has begun. Awaiting independent verification.**
