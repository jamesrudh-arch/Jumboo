# STORY VAULT — RESTRICTED · DO NOT QUOTE OUTSIDE THIS DIRECTORY

`canon/CANON_SOURCE.html` is the **authority** for story, missions, characters, progression
and the ending.

```
file    story/STORY_VAULT/canon/CANON_SOURCE.html
sha256  2bf0474bc320976771bedc71283017d342d45ee17d3d5ab1c09636f8beeab4b2
bytes   30426
```

`canon/` is the owner's text, unmodified. Never edit it. If the canon changes, it arrives as a
new file with a new hash and a dated entry in `CHANGES.md`.

## The disclosure rule

Only these four surfaces may contain canon detail: `canon/`, `MISSIONS.md` (restricted),
`traceability.csv` (restricted) and `proposals/`. Everything outside this directory — `docs/`,
`README.md`, commit messages, task names, screenshot filenames, the ledger, progress reports,
anything the owner reads as a status update — uses **opaque IDs only** with a spoiler-safe
label. A screenshot is named `L07-CENTRAL-03.png`, never by what happens in it.

## Opaque ID scheme

| Prefix | Meaning | Count |
|---|---|---|
| `D01`–`D06` | Districts | 6 |
| `L01`–`L14` | Levels, in canon order | 14 |
| `C01`–`C12` | Characters | 12 |
| `A01`–`A20` | Open-world activities | 20 |
| `W1`–`W5` | Weapon tiers | 5 |
| `V1`–`V4` | Vehicle classes | 4 |
| `P1`–`P4` | Phone capability unlocks | 4 |

`L14` is the finale. It is never named in an owner-facing report; it is referred to as
"the final level" and its content is confirmed only by its ledger row reaching `VERIFIED`.

## Files here

- `MISSIONS.md` — every level broken into beat, activity, combat, call/text, unlock, and the
  systems that must exist for it to be playable. This is the implementation spec.
- `traceability.csv` — `ID, type, spoiler_safe_label, canon_ref, reveal_payload, severity,
  implementation, status`. `reveal_payload` is the actual secret and **never** leaves here.
- `proposals/` — any change to canon. Canon is never silently rewritten. A change is a written
  proposal with rationale, affected IDs, and a status of `AWAITING OWNER APPROVAL`.
