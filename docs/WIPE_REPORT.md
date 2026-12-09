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

## 4. Inventories — before and after

| Metric | Before | After | Delta |
|---|---|---|---|
| Tracked files | 2,137 | 947 | −1,190 |
| Ignored entries | 14,688 | 0 | −14,688 |
| Untracked entries | 0 | 0 | 0 |
| Tracked bytes | 334,844,038 | 215,699,994 | −119,144,044 |
| Working tree (excl. `.git`) | 551 MB | 208 MB | −343 MB |
| Hidden top-level | `.git`, `.gitignore` | `.git`, `.gitignore` | unchanged |

Ignored-file scan after cleanup returns **0** entries. Every one of the 14,688 pre-wipe ignored entries
was either inside `game/` (removed with it), inside `asset_review/` (removed), or generated residue
(`__pycache__`, a stale `verify.crowd.log`, `tools/godot_web/files.json`) which was deleted.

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
catalogues tracked paths. Their removal is evidenced by the before/after working-tree size
(551 MB → 208 MB) and by the post-wipe ignored-file scan returning 0. No hash list exists for that
directory; recording one was not possible after deletion, and fabricating it was not an option.
