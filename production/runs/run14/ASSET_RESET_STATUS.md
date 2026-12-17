# Asset reset — initial controls (2026-11-27)

Checkpoint: remote branch commit `82e4d8b` before this reset work; PR #115.
The locked V1.1 governance hierarchy remains authoritative. Its prior no-wipe rule
is compatible with the user's current file-level reset: protect source, canon and
evidence; do not perform a blind project wipe.

`production/ASSET_RESET_INVENTORY.csv` inventories 2,231 tracked files in
`game/assets` and `assets_source`, including SHA-256, size and import sidecar
when present. It is a point-in-time baseline, not a completed audit: all rows are
UNRESOLVED. Textual references are only hints; dynamic loads, embedded dependencies,
ignored files and visual review are not covered. PNG contact-sheet review remains open.

Three previously failed UAL2 scratch exports under `/tmp` were physically removed;
their hashes and reasons are in `production/ASSET_REJECTIONS.json`. These were never
shipped or replacements. No active game asset was deleted: known-defective active
characters and environments remain in use pending a safe, reviewed replacement.
Thus the active-asset reset remains FAIL, not complete. Existing evidence is preserved.

The rejection scanner checks all files under active game and source asset roots,
including ignored files, and both GitHub acquisition scripts reject matching bytes
before writing; unit tests exercise a renamed reintroduction and invalid/missing
registry. Exact hashes cannot catch re-exports, near-duplicates, visual identity or
source identity. Other import/generation routes are not yet individually intercepted,
although the suite scanner catches matching bytes in those asset roots. The scanner
PASS is not an asset-quality or provenance PASS.

The existing manifest uses generic generator and licence defaults; its hash validation
is useful for drift, but its labels do not prove the actual provenance or commercial
rights of individual files. The default claims need a full record-by-record correction.
The prior asset research register records direct catalogue network restrictions; a
new GitHub repository search did not establish a suitable, licensed candidate. No new
asset is presented as acquired, reviewed, integrated or approved. Catalogues, AI
services, all workstreams, district views, mission playthroughs and actual iPhone
verification remain incomplete. This record does not change existing FAIL results.
