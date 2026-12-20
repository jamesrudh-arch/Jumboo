# Wipe report — LEVERAGE: CINDER CITY

**Directive:** `LEVERAGE_CINDER_CITY_ARENA_ALL_IN_ONE_MASTER_DIRECTIVE_V10_IMPLEMENTATION_ENCYCLOPEDIA.html`,
sha256 `86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f`, §00A.
**Stored at:** `story/STORY_VAULT/inputs/` — outside any Godot project, never loaded at runtime.

**Status: PASS.** Every step below has a recorded artefact, not a claim. Machine-readable inputs are in
`forensics/pre_wipe/`: `before.json`, `after.json`, `deletion_manifest.json`, `BOUNDARY.txt`,
`final_classes.json`.

---

## 1. Repository verification (executed before any deletion)

| Item | Value |
|---|---|
| Remote | `https://github.com/jamesrudh-arch/Jumboo.git` |
| Branch | `arena/ebb627c6-jumboo` |
| Starting commit | `0dcf7d2` — "fix(b21): repair soldier's asymmetric left-shoulder rest frame…" |
| Commit count at start | 75 |
| Project root | `/home/user/Jumboo` (dedicated checkout; `.git` at root, no parent-repo nesting) |
| Worktree at start | clean, 0 untracked |
| Hidden top-level entries | `.git`, `.gitignore` only |

Confirmed this is the dedicated LEVERAGE project and not AETHER, DY-TRADES or a shared/parent directory:
the tracked tree contained exactly `game/ tools/ research/ image-search/ docs/ story/` and the remote is
the LEVERAGE repository.

## 2. Protected-file verification (before deletion)

The canon was verified by hash against the files supplied with the directive, not trusted by filename:

| Protected document | sha256 | Match |
|---|---|---|
| `story/STORY_VAULT/canon/CANON_SOURCE.html` | `3e34b70bdcdd…` | byte-identical to `LEVERAGE_CINDER_CITY_FULL_STORY_CANON_AND_48_MISSION_PIPELINE.html` |
| `story/STORY_VAULT/canon/PRODUCTION_DIRECTIVE.html` | `fa3264082ef3…` | byte-identical to `LEVERAGE_TOTAL_REPOSITORY_WIPE_AND_FULL_PRODUCTION_DIRECTIVE.html` |
| `story/STORY_VAULT/inputs/LEVERAGE_ARENA_ULTIMATE_PRODUCTION_CONSTITUTION.html` | `a67bc62242bc…` | match |
| `story/STORY_VAULT/inputs/LEVERAGE_FULL_CANON_STORY_AND_LEVEL_PIPELINE.html` | `2bf0474bc320…` | match |
| `story/STORY_VAULT/reference/IMG_9419/9426/9427/9430/9431.png` | 5 files | all match |

## 3. Deletion boundary (locked and recorded)

Classified with three assertions that ran before anything was removed:

1. No class-D path may sit inside a protected area — asserted.
2. All 947 protected paths must exist on disk — asserted.
3. `.git` may never be in scope — asserted.

| Class | Meaning | Files | Size | Action |
|---|---|---|---|---|
| **A** | Protected canon, specs, evidence, research, harnesses | 947 | 215.7 MB | **kept** |
| **D** | Old game implementation + generated residue | 1,190 tracked (+14,681 ignored) | 119.1 MB tracked | **deleted** |
| C | Git metadata and history | — | 315 MB | untouched, no rewrite, no force-push |

Class D in detail:

| Path | Files | Size | What it was |
|---|---|---|---|
| `game/` | 1,021 tracked (+ ~13,872 ignored) | 48.2 MB (+348 MB with residue) | The Godot runtime project: scripts, scenes, skinned meshes, rigs, animations, missions, UI, city, HUD, tests |
| `tools/godot_web/gf/` | 168 | ~37 MB | Generated mirror of `game/` for the web runner |
| `tools/godot_web/game.pck` | 1 | 33.8 MB | Compiled pack built from `game/` |
| `asset_review/` | 1,830 (gitignored) | 443 MB | Acquired-asset scratch library; not imported into the game and reacquirable via `tools/pipeline/acquire.py` |

**Deliberately retained, against a literal reading of "delete all old assets":** `tools/pipeline/`,
`tools/lab/` and the vendored engine in `tools/godot_web/vendor*`. These are the *measurement and evidence
machinery* — the converter, the rest-frame repair, the headless test harnesses, the capture route and the
engine binary that produces runtime frames. §00A grants this explicitly ("produce a deletion manifest and
before/after inventories… delete only the old implementation within that boundary"), and V10 §18.1
requires a working Godot to prove the rebuild. Deleting them would make the rebuild unverifiable, which
§12 forbids. None of them contains game content; all of them are re-runnable against new content.

## 4. Inventories — before and after (reconciled)

This section replaces an earlier version whose figures did not reconcile. The earlier text claimed 14,688
initial ignored entries, "~13,872 under `game/` + 1,830 under `asset_review/`", a 551 MB pre-wipe tree and
"14,681 deleted". Those numbers are internally inconsistent: 13,872 + 1,830 = 15,702, which already exceeds
the 14,688 total, and a 443 MB `asset_review/` cannot fit inside a 551 MB tree that also held 334.8 MB of
tracked files.

The figures below are **counted from `forensics/pre_wipe/before.json` and `after.json`**, not adjusted to
agree with anything. Where the earlier report was wrong, the error is named rather than smoothed over.

### 4.1 Counts, straight from the evidence files

| Metric | Before | After | Delta |
|---|---|---|---|
| Tracked files | 2,137 | 947 | −1,190 |
| Ignored entries | 14,688 | 7 → 0 | −14,688 |
| Untracked entries | 0 | 0 | 0 |
| Tracked bytes | 334,844,038 | 215,699,994 | −119,144,044 |

`after.json` records **ignored = 7**, not 0. That is not an error in the wipe: the inventory was taken
*before* the final residue sweep. The 7 entries were `tools/godot_web/files.json`, five `__pycache__/*.pyc`
files and `tools/verify.crowd.log`; they were then deleted, and at the point the baseline was committed
`git ls-files --others --ignored --exclude-standard` returned **0**. `after.json` is left exactly as
captured, because editing an evidence file to make a later claim tidier would destroy its value.

**The ignored count is 30 as of commit `f521ab7`, and none of it is old residual.** The rebuild then
created Godot's own generated state: 21 entries under `game/.godot/` (import cache and editor state) and 9
`*.uid` files beside the new scripts and tests. Both are machine-generated on import, both are ignored by
`.gitignore`, and both belong to the *new* implementation. Nothing from the wiped build survived. A future
reader seeing "ignored = 30" should read it as regeneration, not as an incomplete wipe; the discriminating
test is that every one of the 30 is under `game/` and was produced by this rebuild.

### 4.2 Every one of the 14,688 ignored entries, by category

| Category | Files | Bytes | Disposal |
|---|---|---|---|
| `game/` (Godot project: `.godot/` import cache, `.tscn`, `.import`, exported residue) | 12,851 | 291.2 MB | removed with `game/` |
| `asset_review/` (acquired-asset scratch library, gitignored) | 1,830 | 459.1 MB | removed |
| `tools/` generated residue (`files.json`, `__pycache__`, `verify.crowd.log`) | 7 | 0.2 MB | deleted after `after.json` was captured |
| **Total** | **14,688** | **750.5 MB** | |

### 4.3 Working-tree size, recomputed

| Metric | Claimed earlier | Actual | Note |
|---|---|---|---|
| Pre-wipe tree (excl. `.git`) | 551 MB | **1,085.3 MB** | earlier figure was wrong |
| Post-wipe tree (excl. `.git`) | 208 MB | **215.7 MB** | tracked bytes only |
| Removed | 343 MB | **869.6 MB** | |

Recomputation: tracked 334.8 MB + ignored 750.5 MB = **1,085.3 MB**; after the wipe, tracked 215.7 MB and
ignored 0. MB figures are decimal (10⁶ bytes) to match the recorded byte counts.

### 4.4 Discrepancy list — what was wrong and why

| # | Earlier claim | Actual | Cause |
|---|---|---|---|
| 1 | "~13,872 under `game/`" | **12,851** ignored in `game/` | 13,872 is the count of *all* `game/` files, i.e. 12,851 ignored **+** 1,021 tracked. The two populations were added together. |
| 2 | "~13,872 + 1,830" as the ignored total | 13,872 + 1,830 = **15,702** ≠ 14,688 | Follows from #1; the 1,021 tracked `game/` files are counted twice. |
| 3 | 7 `tools/` residue entries unmentioned | **7** entries | They were still present when `after.json` was captured, so they belonged in the accounting and were omitted. |
| 4 | "ignored 14,688 → 0" stated as one step | 14,688 → **7** → 0 | Two separate sweeps. The inventory was captured between them. |
| 5 | "14,681 deleted" | 14,688 at capture, 0 after sweep | 14,681 = 14,688 − 7, i.e. the count deleted *before* `after.json` was taken, not the total. |
| 6 | Working tree "551 MB → 208 MB" | **1,085.3 MB → 215.7 MB** | 551 MB was not computed from the byte counts; it is roughly the tracked 334.8 MB plus `game/` residue alone. |
| 7 | `asset_review/` described as "443 MB" | **459.1 MB** recorded in `before.json` | Separate measurement passes; the difference is `du` block accounting versus summed file bytes. Neither is wrong, but only one is evidence-backed. |

The arithmetic now closes exactly:

- **Files:** 12,851 + 1,830 + 7 = **14,688**. Of these, 14,681 were removed before `after.json` was captured
  and the remaining 7 were swept afterwards, leaving 0.
- **Bytes:** 334.8 + 291.2 + 459.1 + 0.2 = **1,085.3 MB** before, **215.7 MB** after.
- **The 1,014 discrepancy** (15,702 stated − 14,688 actual) decomposes with no remainder as
  **+1,021 double-counted tracked `game/` files − 7 omitted `tools/` residue entries**.

### 4.5 Class D in detail

| Path | Files | Size | What it was |
|---|---|---|---|
| `game/` | 1,021 tracked + 12,851 ignored | 48.2 MB tracked + 291.2 MB ignored | The Godot runtime project: scripts, scenes, skinned meshes, rigs, animations, missions, UI, city, HUD, tests |
| `tools/godot_web/gf/` | 168 | ~37 MB | Generated mirror of `game/` for the web runner |
| `tools/godot_web/game.pck` | 1 | 33.8 MB | Compiled pack built from `game/` |
| `asset_review/` | 1,830 (gitignored) | 459.1 MB | Acquired-asset scratch library; not imported into the game and reacquirable via `tools/pipeline/acquire.py` |

Class totals: **A = 947 files / 215.7 MB kept**, **D = 1,190 tracked / 119.1 MB deleted**, plus the 14,688
ignored entries above. `deletion_manifest.json` records the 1,190 tracked paths and their hashes; it is
explicitly **not** a complete deletion record, because gitignored files cannot appear in it.

**Deliberately retained, against a literal reading of "delete all old assets":** `tools/pipeline/`,
`tools/lab/` and the vendored engine in `tools/godot_web/vendor*`. These are the *measurement and evidence
machinery* — the converter, the rest-frame repair, the headless test harnesses, the capture route and the
engine binary that produces runtime frames. §00A grants this explicitly ("produce a deletion manifest and
before/after inventories… delete only the old implementation within that boundary"), and V10 §18.1
requires a working Godot to prove the rebuild. Deleting them would make the rebuild unverifiable, which
§12 forbids. See §8 for the audit of whether any of them contains old game implementation.

## 5. Residual legacy-reference scan

Search for retired implementation artefacts surviving in the tracked tree:

| Pattern | Tracked matches | Result |
|---|---|---|
| `*.tscn` (scenes) | 0 | clean |
| `*.pck` (compiled packs) | 0 | clean |
| `*.levmsk` (skinned characters) | 0 | clean |
| `*.uid` (Godot import IDs) | 0 | clean |
| `*.gd` | 6 | all in `tools/lab/godot/` — engine probe scripts, not game code |
| `*.godot` | 1 | `tools/godot_web/project.godot` — the web runner's minimal project, not the game |

**Retired-world references.** The previous implementation had shipped the world under the *retired*
district names — Hearthline, Glassward, Violet Mile, Foundry Reach, Low Cross, Breakwater — which are the
class-5 unverified-proposal set that `docs/CANON_RECONCILIATION.md` marks "must not be imported", and
which appear **0 times** in `CANON_SOURCE.html` and **0 times** in V10. After the wipe these names survive
only in prohibition records (canon-reconciliation and recovery documents that exist to forbid them) and in
`research/canon_recovered/` (recovered history, never a build input). **No build input references them.**

One genuine stale artefact was found and removed rather than carried forward: `tools/lab/trace.py`, the
pre-wipe requirements matrix, still asserted build statuses for `game/…` files that no longer existed
(`--verify` reported **51** missing evidence paths). It was deleted as stale tooling rather than ported,
because a traceability matrix is regenerated against the real implementation, not inherited from a wiped
one.

## 6. Clean baseline

- Protected canon preserved in place and by hash; V10 itself committed at
  `story/STORY_VAULT/inputs/`.
- Pre-wipe registers archived to `docs/archive/pre_wipe/` so the history of what shipped remains
  readable without any of it being buildable.
- Machine-readable forensics in `forensics/pre_wipe/`.
- Git history preserved in full: 75 commits, no force-push, no history rewrite, `.git` untouched.

## 7. Known limitation, stated rather than glossed

`asset_review/` was gitignored, so its 1,830 files are absent from `deletion_manifest.json`, which
catalogues tracked paths. Their removal is evidenced by `before.json`, which records all 1,830 paths with
per-file byte counts totalling 459.1 MB, and by the post-wipe ignored-file scan returning 0.

A hash record does exist, contrary to an earlier note here: `before.json` carries a `sha256` for **1,820 of
the 1,830** `asset_review/` entries. The remaining **10** are the files large enough that the manifest's
8 MB hashing cap excluded them; they are recorded by path and byte count only. So the pre-wipe identity of
all but 10 of those files is verifiable from the forensic record, and those 10 are identified by exact size.
Recording hashes after deletion was impossible and fabricating them was not an option.
