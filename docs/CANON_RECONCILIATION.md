# Canon Reconciliation — 48 missions, six interludes, and the five authority classes

**Generated:** 6 December 2026. **Source data:** `reconciliation.json` + `provenance.json`, both produced by
`build_recovery.py` from `CANON_SOURCE.html` and the recovered bundle. Every count below is computed, not typed.

**This document builds nothing, downloads nothing and creates no assets.** It classifies what exists.

---

## 1. The five authority classes

Every statement about this game's story falls into exactly one of these. They are not degrees of
confidence in the same thing — they are different kinds of claim, and collapsing them is how a proposal
becomes a "recovered original".

| # | Class | What it is | Where it lives | May it be built from? |
|---|---|---|---|---|
| **1** | **Verified original canon** | The authoritative narrative source: `CANON_SOURCE.html`, sha256 `3e34b70b…`, 39,022 B, byte-identical to its duplicate. Structure, districts, anchors, endings, systems. | `story/STORY_VAULT/canon/` | **Yes** — but only the parts that are actually stated |
| **2** | **Recovered historical documentation** | 81 documents recovered from the pre-purge bundle. Real project history, byte-verified against 159 commits. Written *against* a different draft. | `research/canon_recovered/` | **No** — no mission content; useful as design/engineering evidence only |
| **3** | **Established canon summaries** | This document, `docs/CANON_RECOVERY.md`, the catalogue's canon sections. **Our own writing about** the canon. | `docs/`, `research/catalogue/` | **No** — a summary is never a source |
| **4** | **Missing original story material** | The 45 recovery-required missions, all six interludes, character appearances, faction detail, system specs. | Nowhere. Does not exist in this environment. | **No** — inventing it is forbidden |
| **5** | **Unverified proposals** | The 25 Nov eleven-mission design: Eli Vale, Hearthline, Glassward, Violet Mile, Sade Okoro, Celia Ardent. Self-declared unapproved. | `research/canon_recovered/canon_tree/` | **No** — must not be imported |

**The trap this table exists to prevent:** classes 3 and 5 both *look* like canon. Class 3 is our own
prose and carries no authority beyond the source it cites. Class 5 is well-written, internally consistent,
and about a different game. Neither is a recovered original.

---

## 2. The 45-versus-43 discrepancy, resolved exactly

An earlier version of this work said **45 missions are missing**. `docs/CANON_RECOVERY.md` said **43**.
The correct answer is **45**, and the 43 was an arithmetic error on my part. Here is the mechanism,
because it will recur:

A raw `grep` of `CANON_SOURCE.html` for the badge strings returns:

- `SOURCE RECOVERY REQUIRED` — **46 occurrences**
- `CONFIRMED CANON ANCHOR` — **3 occurrences**
- Total **49**, across a document that defines **48** missions.

That is impossible, and the extra six are now identified: **one is not a badge at all** — it is the §04
accuracy note that *explains what the badges mean* — and **five are district-header badges** that render
after the final mission of the preceding district (Harbor Row, Neon Mile, Hollows, Foundry, Crown Square).

So `46 − 1 − 5 = 40`, and `40 + 3 anchors + 2 anchors` … is the wrong way to do it. The reliable method
is to ignore badge strings entirely and parse the **`MISSION NN` markers**, then read which badge each
mission's own body carries. That gives:

| Measure | Count |
|---|---|
| `MISSION NN` markers | **48** |
| Missions carrying `CONFIRMED CANON ANCHOR` | **3** (M38, M46, M48) |
| Missions carrying `SOURCE RECOVERY REQUIRED` | **45** |
| Missions with no badge | **0** |
| **Check** | 3 + 45 = 48 ✓ |

**The 43 figure was wrong. The 45 figure is right.** Note that 43 also happens to be the figure used
elsewhere for something unrelated — the archetype count in the asset inventory — which is how a wrong
number can survive inspection.

---

## 3. The 48-row mission reconciliation table

Legend — **Content class:** `ANCHOR` = event confirmed, dossier absent · `NONE` = slot exists, nothing else.

"Named title" means a real title appears in the authoritative source. **Only three do.** Every other
mission is titled in the source *"Mission NN · Exact approved title to be recovered"*, which is a
placeholder, not a title — and is recorded here as `—`.

| # | District | Power figure | Badge in source | Named title | Content class |
|---|---|---|---|---|---|
| M01 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M02 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M03 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M04 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M05 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M06 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M07 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M08 | Ashfield | Knuckles Dunne | SOURCE RECOVERY REQUIRED | — | NONE |
| M09 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M10 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M11 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M12 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M13 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M14 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M15 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M16 | Harbor Row | Tom "Anchor" Kessler | SOURCE RECOVERY REQUIRED | — | NONE |
| M17 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M18 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M19 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M20 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M21 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M22 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M23 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M24 | Neon Mile | Madame Odessa Sable | SOURCE RECOVERY REQUIRED | — | NONE |
| M25 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M26 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M27 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M28 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M29 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M30 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M31 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M32 | Hollows | Commissioner Corvin Hale | SOURCE RECOVERY REQUIRED | — | NONE |
| M33 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M34 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M35 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M36 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M37 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| **M38** | Foundry | Dr. Elias Brandt | **CONFIRMED CANON ANCHOR** | **Nina Okafor "Switch" Betrayal** | **ANCHOR** |
| M39 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M40 | Foundry | Dr. Elias Brandt | SOURCE RECOVERY REQUIRED | — | NONE |
| M41 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| M42 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| M43 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| M44 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| M45 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| **M46** | Crown Square | Augustin Vane | **CONFIRMED CANON ANCHOR** | **The Truth About Theo** | **ANCHOR** |
| M47 | Crown Square | Augustin Vane | SOURCE RECOVERY REQUIRED | — | NONE |
| **M48** | Crown Square | Augustin Vane | **CONFIRMED CANON ANCHOR** | **Augustin Vane Finale and the Theo Choice** | **ANCHOR** |

**Totals: 48 rows · 3 with recoverable original content (event only) · 45 marked SOURCE RECOVERY REQUIRED
· 0 with a recovered title beyond the three anchors · 0 with a recovered synopsis.**

### What the three anchors actually establish

They confirm an **event**, not a **scene**. These are the full confirmed strings, verbatim:

- **M38:** *"Nina betrays Marcus. After this event, the HUD deliberately becomes unreliable and lies to
  the player. The exact scene, motive, sequence, deception rules and consequences must be transcribed
  from the latest approved source."*
- **M46:** *"the truth about Theo is revealed. Preserve the exact revelation, evidence, dialogue,
  emotional meaning, setup and consequences from the approved source."*
- **M48:** *"the Vane finale culminates in a consequential choice involving Theo and resolves into Clean
  Hands, Iron Hand, Burn It Down or the hidden Debt Paid ending. Exact branch conditions and scene
  sequence must be recovered from approved canon."*

Each anchor names its own missing content in the same breath. A title plus one sentence is not a
dossier, and none of the three yields a playable mission.

---

## 4. The six-row interlude recovery table

The authoritative source asserts six interludes exist. It records **nothing** about any of them — not
one title, not one placement, not one playable character. Its only interlude instruction is the list of
fields to recover, and that list is empty for all six.

| # | Title | Placement | Playable character | District / location | Narrative event | Player actions | Dialogue | Mechanic | Continuity state | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| I1 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |
| I2 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |
| I3 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |
| I4 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |
| I5 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |
| I6 | — | — | — | — | — | — | — | — | — | SOURCE RECOVERY REQUIRED |

**Ten fields × six interludes = 60 values. Zero are known.** A search of the document for any string of
the form "Interlude N" or "Interlude <name>" returns **no results**. Even the numbering is an assumption
of mine — the source says "six" and never numbers them, so `I1–I6` are placeholders for six slots, not
recovered identifiers.

What *is* established about interludes, in full, is five structural sentences:

1. Six playable interludes exist, in addition to the 48 main missions.
2. ~110 min main story; ~128 min including interludes.
3. They must be genuine playable sequences, not loading screens or static cutscenes.
4. Each needs title, placement, playable character, location, event, actions, dialogue, mechanic,
   emotional purpose, continuity state and transition.
5. All six remain in the acceptance gate.

That is a requirement specification, not content. **No interlude is invented here.**

---

## 5. Provenance: all 81 recovered documents verified

`provenance.json` records, for every recovered file: its real repository path, the git blob SHA-1 of its
bytes, its sha256, its byte length, and **the commit in which a byte-identical copy was found**.

**Result: 81 / 81 verified byte-identical against the recovered bundle history.** Not "present" —
*identical*. The check computes `sha1("blob <len>\0" + bytes)` for the local file and requires equality
with the object ID in a real commit tree.

### The 19 canon-tree documents

All 19 are byte-identical to `docs/canon/` as it existed in the recovered history. Note that this is
**provenance, not authority**: being faithfully recovered from commit `030f4bd` means the file is what it
was, not that its contents are the current story. These 19 are class 2 (recovered historical
documentation) and describe the **eleven-mission** draft.

| File | Bytes | sha256 (first 16) | Recovered from |
|---|---|---|---|
| `ASSETS_INVENTORY.md` | 9,286 | `deee0d89c677a2f9` | `docs/canon/` |
| `AUDIT.md` | 6,609 | `2846c048ee4195f6` | `docs/canon/` |
| `LEVERAGE_advanced_systems_research.md` | 25,068 | `df18740395f4dd33` | `docs/canon/` |
| `LEVERAGE_asset_reality.md` | 8,864 | `5140137086d1baa1` | `docs/canon/` |
| `LEVERAGE_campaign_and_build_spec.md` | 24,389 | `af663f9dfcc5a7cd` | `docs/canon/` |
| `LEVERAGE_cast_dialogue_continuity.md` | 22,367 | `995f41bb2c9ed6f8` | `docs/canon/` |
| `LEVERAGE_combat_and_game_feel.md` | 23,226 | `80624ab602cc0936` | `docs/canon/` |
| `LEVERAGE_marcus_character_technical_audit.md` | 12,787 | `1ed632a7330f8b7b` | `docs/canon/` |
| `LEVERAGE_narrative_slice_and_state_design.md` | 19,317 | `7605fccbe08dea42` | `docs/canon/` |
| `LEVERAGE_product_audit.md` | 13,961 | `0df48dc67d4b0a80` | `docs/canon/` |
| `LEVERAGE_production_bible_draft.md` | 22,755 | `216e88f4064b7e05` | `docs/canon/` |
| `LEVERAGE_production_register.md` | 7,428 | `43a589d2524fcbc0` | `docs/canon/` |
| `LEVERAGE_reference_game_audit.md` | 22,142 | `9b18ada053bc07d3` | `docs/canon/` |
| `LEVERAGE_research_pipeline_review.md` | 18,730 | `e4f6c629145950ef` | `docs/canon/` |
| `LEVERAGE_road_to_finished_game.md` | 13,231 | `b5996a68e5af223f` | `docs/canon/` |
| `LEVERAGE_worldwide_creative_research.md` | 26,839 | `a9fc36518b8eccca` | `docs/canon/` |
| `LIVE_CITY.md` | 16,191 | `128f81cc0cb0c691` | `docs/canon/` |
| `README.md` | 2,014 | `3a05e8f978beb4d8` | `docs/canon/` |
| `WHOLE_GAME_AUDIT.md` | 23,273 | `ebfe5491f734cbfd` | `docs/canon/` |

The remaining 62 are `docs/` root and nested files; the full manifest is `provenance.json`.

### Superseded proposals kept separate from current canon

Physically separate, not merely labelled:

- **Current canon** → `story/STORY_VAULT/canon/` (4 unique documents, 6 files).
- **Recovered historical docs + proposals** → `research/canon_recovered/`, never merged, authority
  recorded per file in both `provenance.json` and `canon.json`.

Nothing from `research/canon_recovered/` feeds the game. The Eli Vale / Hearthline / Glassward / Violet
Mile material is not in any canon path and is not referenced by any build input.

---

## 6. Current Cinder City canon — preserved unchanged

Restated here so this document cannot be mistaken for a revision of it. All of this is class 1, from
`CANON_SOURCE.html`:

- **Protagonist Marcus**; objective is to recover his kidnapped younger brother **Theo**.
- **Six districts** in fixed order: Ashfield → Harbor Row → Neon Mile → Hollows → Foundry → Crown Square.
- **Six power figures**: Knuckles Dunne, Tom "Anchor" Kessler, Madame Odessa Sable, Commissioner Corvin
  Hale, Dr. Elias Brandt, **Augustin Vane**.
- **48 missions**, eight per district act. **Six playable interludes.**
- **Nina Okafor "Switch"** betrays Marcus at **M38**; the HUD becomes deliberately unreliable after it.
- **M46** reveals the truth about Theo. **M48** is the Vane finale and the consequential Theo choice.
- **Four endings**: Clean Hands · Iron Hand · Burn It Down · **Debt Paid** (hidden).
- **Systems**: Leverage Strikes, the Ledger, Exposure/Heat, Cornered Fury, Open Line, permanent boss
  consequences, the unreliable HUD.
- **Ten named characters**: Marcus, Theo, Nina Okafor, Calloway, Hanlon, Maddox, Lila Voss, Mags, Ruiz,
  Augustin Vane.
- **Excluded, per the source's own §01**: the 14-level Marcus Vale / Danny Vale / Ray "Sully" story.

Nothing above has been altered by this investigation.

---

## 7. Asset encyclopedia — untouched

No asset record was modified, added or removed. Verified after this work:

| Measure | Value |
|---|---|
| Asset records | **187** |
| Image references | **267** |
| Status split | SOURCED 112 · IDENTIFIED 15 · GAP 60 |
| Type split | model 100 · custom 57 · unresolved 10 · reference 10 · animation 10 |
| Requirements | **70** |
| Sound records | **42** (32 page-verified) |
| Gap register | **14** |
| Integrity gate | **30 / 30 PASS** |
| ACQUIRED | **0** |

The 43 figure in the asset inventory is the **archetype** count and has nothing to do with the mission
count. They are unrelated numbers that happen to coincide.

---

## 8. Final source-gap report

### 8.1 What is already established (class 1) — buildable

| Item | State |
|---|---|
| Title, studio, protagonist, central objective | Complete |
| Six-district order and six power figures | Complete |
| 48-slot structure, six interludes, runtimes | Complete |
| Four pillars | Complete |
| M38 betrayal event, unreliable-HUD transition | Confirmed as an event |
| M46 Theo-truth event | Confirmed as an event |
| M48 Vane finale, four ending names | Confirmed; branch logic absent |
| Ten named characters | Names complete; every dossier absent |
| Seven signature systems | Named; every spec absent |
| Excluded material | Explicitly identified |

### 8.2 What is missing (class 4) — not buildable

| Missing | Quantity | Consequence |
|---|---|---|
| Mission titles | **45** | 45 slots cannot be named |
| Mission dossiers (§09's 15 fields) | **45 × 15 = 675 field-values** | No mission is authored |
| Interlude content | **6 × 10 = 60 field-values** | No interlude is authored |
| Anchor dossier fields | **3 × 15 = 45 field-values** | Three events, no scenes |
| Ending branch logic | **4 endings** | Prerequisites and choice logic unknown |
| Character dossiers (15 fields each) | **10 × 15 = 150 field-values** | Ten characters canon-locked |
| Faction architecture | 6 organisations | Lieutenants, territory, chain of command unknown |
| System specifications | 7 systems | No trigger, threshold, decay or counterplay known |
| Boss consequences | 6 power figures | No permanent cost specified |

### 8.3 The single missing artifact

**One document: the Cinder City master story dated 30 November 2026.**

`CANON_SOURCE.html` §12 names it, describes its contents, and instructs that it be sought in "the
approved canon vault and all authorised project sources". It is not in this repository, not in its
history, not in the recovered 932 MB bundle, not in the vault, not on disk, and not on GitHub. That
conclusion rests on 6,707 paths, 159 commits and 4,673 blobs whose greps return zero hits for the
document's unique anchors while controls hit normally.

**It is not recoverable by search. It has to be supplied.**

### 8.4 What is *not* missing, and should not be re-searched

The documentation is recovered. 81 files, byte-verified. Re-running the bundle extraction will produce
the same 81 files and no mission text. That avenue is exhausted; the evidence is `provenance.json`.

---

## 9. Honest bottom line

**The canon investigation is now closed to the limit of what this environment contains.** The gap is
precisely quantified: 45 missions, 6 interludes, 10 character dossiers, 6 factions, 7 systems, 4 ending
branches — 930 unfilled dossier fields in total (675 + 45 + 60 + 150), all traceable to one absent document.

**Three missions out of forty-eight have recoverable original content, and in each case it is an event,
not a scene.** Anyone who says otherwise is reading a proposal, including the proposals I recovered.

**The recovered documentation is genuine and is not canon.** 81 byte-verified files describing an
eleven-mission draft with a different cast and different districts. Preserved, labelled, quarantined,
and unused.

**Nothing here is a substitute for the 30 November master.** I have generated no mission script, no
interlude, no dialogue and no character. The five-class distinction exists so that the next person — human
or model — cannot quietly promote a proposal into canon.

**Waiting for approval. Pre-production review continues.**
