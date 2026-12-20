# Canon Recovery — what was searched, what was found, what is genuinely missing

**Date of this investigation:** 6 December 2026 (environment clock: `Sun Dec 6 15:37:53 UTC 2026`).
**Scope:** Tasks 1–3 of the canon-recovery directive. Nothing here acquires, generates or implements.
**Status:** Investigation complete. Awaiting owner approval before any further work.

---

## 0. Correction of the previous arc's central error

The previous report stated the 30 November 2026 master was "future-dated" and therefore could
not exist. **That conclusion was wrong and is retracted.** It came from assuming a date instead
of running `date`. The environment clock reads 6 December 2026; 30 November is six days in the
past. The document was never impossible.

The error had a second, worse consequence: it stopped the search. The assumption that the file
could not exist was used as a substitute for looking for it. The search below was performed on
the assumption that the file *does* exist and that the only valid reason to report it missing is
having looked everywhere.

---

## 1. Task 1 — the search, and its actual reach

The decisive find this arc is that the pre-purge git bundle was **not corrupt**. Previous
attempts (`git clone --bare`, `git fetch --depth=1`, per-branch fetch) all failed on a missing
object `3dbe42fe…`. Those failures were real but misleading: the bundle's *ref advert* is
damaged, while the packfile itself is intact. A plain fetch into an empty repository lands
**5,857 objects** (4,673 blobs, 1,018 trees, 166 commits) and all three advertised refs
(`45ee4b0`, `4ef7af3`, `9fdfdeb`) resolve and walk correctly.

**Source:** `/home/user/LEVERAGE_VAULT/manifest/pre-purge-history.bundle` (932 MB), outside the repo.

### What was searched

| Source | Reach | Result |
|---|---|---|
| Live repo `main` + this branch | 574 paths, all commits | No 48-mission master |
| `pre-purge-history.bundle` — 166 commits, **159 distinct** | 2026-11-28 → 2026-12-06 | No 48-mission master |
| Union of every path in every commit of both | **6,707 paths** | No 48-mission master |
| Every `.md`/`.txt` ever committed, all versions | **126 files recovered** | Only `CANON_REVIEW.md` mentions 48 |
| **All 4,673 blobs concatenated** (2.1 GB) grepped for `Nina Okafor`, `Augustin Vane`, `Mission 38`, `six playable interludes` | 100% of blob bytes | **Zero hits** |
| `PRE-DELETION-INVENTORY.txt` — 1,733 pre-wipe paths | full wiped tree | No master story, no mission script, no interlude doc |
| `LEVERAGE_VAULT/inputs/`, `restricted/` | all files | Only the four HTML canon docs (already known) |
| Rest of filesystem (`/home/user/docs`, `/tmp`, Godot dirs, caches) | `find -name` sweep | No master story |
| GitHub — `gh api repos/.../branches` | `main` only | No other branch exists |

The blob grep is the load-bearing test. Controls confirm the method works on the same corpus:
`Ashfield` → 1 hit, `48 mission` → 2 hits, `Rent Day` → 29 hits. The four canon anchors return
**exactly zero**. The 48-mission canon is not in the repository history, in any version of any
file, in any branch.

### What *was* recovered

The bundle gave back the entire lost documentation set — this is a genuine recovery, and it
supersedes the previous arc's "canon unrecoverable" verdict.

- **`docs/canon/` — all 19 files.** Complete. Previously believed lost.
- **`docs/` root — 62 files**, including every file the previous arc listed as unrecovered:
  `MARCUS_FACE.md`, `MARCUS_HANDS.md`, `MARCUS_PASS_ONE/TWO/THREE.md`,
  `THE_CAST_AS_IT_EXISTS.md`, `THE_STORY_STATE.md`, `CANON_REVIEW.md`,
  `THE_REALISTIC_BODIES.md`, `THE_UNSEEN_PARTY.md`, `DECISIONS.md`,
  `THE_INTRO_THE_TRUTH.md`, `PLACEMENT_BIBLE.md`, `ASSET_PROVENANCE.md` and more.
- Three further docs that existed only in intermediate commits and were deleted later:
  `LEVERAGE_recommendations.md`, `LEVERAGE_this_pass.md`, `LEVERAGE_brand_production_01.md`.

All 126 files are preserved in this repo at `research/canon_recovered/canon_tree/` (19) and
`research/canon_recovered/docs_root/` (62), with paths flattened and prefixed to record origin.
`/tmp` is volatile; nothing recovered is left there.

**Every 30 November commit was also recovered** — 11 of them, with subjects and timestamps, from
the warehouse build through the landscape pass. Those commits are code and asset work. None of
them adds, changes or restores a narrative document.

---

## 2. Task 2 — established canon, verified against source

The authoritative document is `story/STORY_VAULT/canon/CANON_SOURCE.html`
(= `LEVERAGE_CINDER_CITY_FULL_STORY_CANON_AND_48_MISSION_PIPELINE.html`, `cda7f661…`, 39,022 B).

### Confirmed, from the authoritative source

| Element | Confirmed content |
|---|---|
| Protagonist | **Marcus**; objective is to recover his kidnapped younger brother **Theo** |
| Structure | **48 missions, six districts, eight missions per district act**; **six playable interludes** |
| Runtime | ~110 min main story, ~128 min including interludes |
| Pillars | Pressure; Cost; Everyone is playing someone; Earned power |
| Districts | Ashfield (01–08, **Knuckles Dunne**), Harbor Row (09–16, **Tom "Anchor" Kessler**), Neon Mile (17–24, **Madame Odessa Sable**), Hollows (25–32, **Commissioner Corvin Hale**), Foundry (33–40, **Dr. Elias Brandt**), Crown Square (41–48, **Augustin Vane**) |
| M38 | **Nina Okafor "Switch"** betrays Marcus; the HUD becomes deliberately unreliable after this |
| M46 | The truth about **Theo** is revealed |
| M48 | **Augustin Vane** finale; consequential choice involving Theo; four endings |
| Endings | **Clean Hands · Iron Hand · Burn It Down · Debt Paid** (hidden) |
| Systems | Leverage Strikes, Ledger, Exposure/Heat, Cornered Fury, Open Line, permanent boss consequences, unreliable HUD |
| Other named cast | Calloway, Hanlon, Maddox, **Lila Voss**, Mags, Ruiz |
| Excluded | The 14-level Marcus Vale / Danny Vale / Ray "Sully" story — **not imported** |

### The document's own admission — the most important finding

`CANON_SOURCE.html` §04, quoted verbatim:

> "the available approved context confirms the 48-slot structure and several major story anchors,
> but **it does not contain the full exact text of every mission or the six interludes**. The
> entries marked 'SOURCE RECOVERY REQUIRED' are deliberately not fabricated."

**45 of 48 missions carry `SOURCE RECOVERY REQUIRED`.** (An earlier version of this line said 43 — see
`docs/CANON_RECONCILIATION.md` §2 for why that arithmetic was wrong and 45 is correct.) Five carry `CONFIRMED CANON ANCHOR`
(M38, M46, M48, plus two structural anchors). The recovery instructions in §12 are addressed to
*this project*, and name the missing artifact explicitly:

> "Arena must search the approved canon vault and all authorised project sources for the latest
> Cinder City master story **dated 30 November 2026**… If the exact approved source cannot be
> found, mark the detail unresolved and ask for the missing source rather than inventing it."

That is exactly the situation. The document that §12 points to is the one §1 above searched
6,707 paths and 4,673 blobs for and did not find.

### Confirmed vs. incomplete — kept strictly separate

**Confirmed canon** is the table above, and nothing else. It is all district-level, anchor-level
and system-level. There is no confirmed mission title, synopsis, beat, line of dialogue, choice
or consequence for any mission other than the named anchors.

**Incomplete summaries** — material that is real writing about this game but is *not* approved
canon and must not be promoted:

1. **The 25 November drafts** (`research/canon_recovered/canon_tree/*.md`). These describe a
   **different story**: eleven missions, six acts, brother named **Eli Vale**, cast including
   Sade Okoro / Celia Ardent / Victor Rusk / Pavel Ilyin / Keira Moss, districts named
   Hearthline / Glassward / Violet Mile / Foundry Reach / Low Cross / Breakwater, and a
   "Blue Ledger". Every one of these conflicts with the authoritative canon (Theo, Nina Okafor,
   Augustin Vane, Ashfield…Crown Square). Their own text says so: *"These names are not the
   missing historical roster"*; *"Names and branches below are new proposals; they must not be
   presented as recovered originals."* **Not imported.**
2. **`docs/canon/README.md`** — authoritative *at the time* it was written, and it asserts the
   opposite structure: *"six acts, eleven missions, sixteen characters"* and *"the brother is
   unnamed in the audio by design."* It predates the 48-mission canon. It is evidence of the
   project's earlier state, not of current canon.
3. **`CANON_REVIEW.md`, `THE_STORY_STATE.md`, `THE_UNSEEN_PARTY.md`** — high-quality engineering
   and design documents written *against the eleven-mission draft*. `THE_UNSEEN_PARTY.md` is
   explicitly recorded as canon **within that superseded frame** ("Recorded as canon. This rule
   outranks any later draft"). Its substance — the unseen party stays unseen, the three competing
   theories — is compatible with and useful to the 48-mission canon, but its mission numbers
   (M10/M11) are not.

The distinction is the whole point of Task 2. Sixteen characters with Eli Vale is not a partial
version of Marcus and Theo; it is a different cast. Reconciling them by renaming would be
invention.

---

## 3. Task 3 — mission recovery: the exact missing-document report

### Can the 45 missions and six interludes be recovered from any accessible source?

**No.** They are not in this repository, not in its history, not in the recovered bundle, not in
the vault, not on disk, and not on GitHub. The authoritative canon document itself declares them
absent and marks them for recovery rather than fabricating them.

### What is confirmed (5 of 48 missions)

| Mission | Confirmed content |
|---|---|
| **38** | Nina Okafor "Switch" betrayal; unreliable HUD begins |
| **46** | The truth about Theo is revealed |
| **48** | Augustin Vane finale; Theo choice; four endings |
| 01–08 / 09–16 / … | District assignment and power figure only — **no mission-level content** |

Mission **02** was called "Rent Day" in `CANON_REVIEW.md`. That document is the 25 November
eleven-mission design; "Rent Day" appears **zero times** in the authoritative canon. It is a
proposal, and is recorded here as a proposal only.

### The missing documents, exactly

**A. The 43 unnamed missions.** Missions 01–37, 39–45, 47. For each, all fourteen dossier fields
of `CANON_SOURCE.html` §09 are missing: approved title, act/time/location/continuity state,
story purpose, synopsis, ordered beats, characters and knowledge state, dialogue and calls,
objectives and verbs, gameplay sequence, enemy roster and boss design, signature-system usage,
choices and permanent consequences, required assets, checkpoints and duration, source reference.
**Nothing is known about any of them beyond its district.**

**B. The six playable interludes.** Wholly absent. Not one title, placement, playable character,
location, mechanic or narrative event is recorded anywhere in any accessible source. §05 requires
them to be genuine playable sequences; none has been specified.

**C. The 14 dossier fields for the anchors.** M38, M46 and M48 have their *event* confirmed and
their *content* missing — the motive, scene, sequence, deception rules, revelation evidence,
branch conditions and dialogue are all marked for recovery. M48 names the four endings but
supplies no prerequisites or branch logic for any of them.

**D. Character dossiers.** The canon lists ten named characters and requires fifteen fields each
(name, role, appearance, voice, history, public face, private objective, secrets, leverage held
and owed, relationships, faction ties, first appearance, mission appearances, arc, dialogue style,
final state). **Zero of the ten have an approved appearance.** This is the direct basis for
Task 4's lock: the canon does not describe what any of them look like, so nothing may be built
that claims to be them.

**E. Faction architecture.** Six power figures are named. Lieutenants, membership, territories,
businesses, fronts, resources, alliances, rivalries and chain of command are all marked for
recovery.

**F. System specifications.** Six systems named; exact triggers, thresholds, escalation, decay,
persistence, counterplay and presentation are all marked for recovery for every one.

### What the missing artifact is

A single document — **the Cinder City master story dated 30 November 2026** — containing the 48
mission dossiers, six interludes, character dossiers, faction structure, boss consequences,
dialogue and ending conditions. `CANON_SOURCE.html` §12 names it, describes its contents, and
instructs that it be searched for in "the approved canon vault and all authorised project
sources". It is not in any source accessible from this environment.

**It is not recoverable by search. It has to be supplied.**

---

## 4. Consequences for the encyclopedia (Tasks 4 and 5)

- **Ten named characters remain canon-locked.** Appearance, silhouette, wardrobe and face are
  unspecified in canon. Generic population models are unaffected and may continue to be
  documented, because they make no claim to a named character.
- **No mission content may be authored.** The 48 slots exist as structure; filling any of them is
  invention.
- **The encyclopedia's inventory is untouched by this investigation.** All 187 records, 267 image
  references, 42 sound records, 70 requirements and the 30/30 integrity gate stand exactly as
  before. Recovery of the documentation set adds source material; it does not change a single
  asset record.
- **The new material should be registered in `canon.json`** as provenance with authority levels
  (authoritative / superseded / proposal) — not merged into canon.

---

## 5. Honest bottom line

Two things are true at once, and the previous arc collapsed them into one.

**The documentation was recoverable, and is now recovered.** The "canon unrecoverable" verdict
was premature. 19 canon files, 62 root docs and 126 total documents came back, and the bundle
that was written off as corrupt reads fine.

**The story was not recoverable, and still is not.** No amount of searching this environment
produces the 30 November master, because it is not here. The authoritative canon document says so
in its own words, marks 45 missions as recovery-required, and forbids fabrication. That is not a
gap in the investigation; it is the finding.

**The 48-mission canon exists as a skeleton, not a script.** What is confirmed — six districts,
six power figures, three story anchors, four endings, seven systems, ten names — is enough to
design against and not enough to write. Anything more would be invented.

Awaiting approval before any further work.
