# LEVERAGE — Engineering Charter

This repository is a **clean-slate rebuild** of LEVERAGE. There is no prior implementation in
it. Everything here is new, and every claim about it is meant to be checkable.

Production constitution: `research/CONSTITUTION.md` (verbatim extraction of the supplied HTML).
Story canon: `story/STORY_VAULT/` (**restricted** — see `story/STORY_VAULT/README.md`).

---

## Mandatory tools, verified in this environment

| Tool | Version | Verification |
|---|---|---|
| Godot engine (web export) | 4.7.2 stable custom build | `tools/godot_web/godot.web.template_release.wasm32.nothreads.js` |
| Blender / `bpy` | 4.2.0 | `bpy.app.version_string` → `4.2.0` |

Blender is used for authored 3D and render validation. Godot is the runtime. glTF is **not**
importable by this engine build (probed: `GLTFDocument` is not a declared class), so authored
geometry reaches the game through the project's own converter — see `docs/PIPELINE.md`.

## Rules this project holds itself to

1. **No silent omissions.** Every mandate becomes ledger rows with IDs. Nothing is dropped
   because it looked hard or because a render looked good.
2. **Implemented is not verified.** A requirement moves to `VERIFIED` only with a real test
   result and an evidence path.
3. **No fabricated evidence.** Screenshots are from the running game. Videos are unedited.
   If something could not be tested here, it says so in the exact place it matters.
4. **Spoiler protection.** The ending and its reveals live only in `story/STORY_VAULT/`.
   Owner-facing reports use opaque IDs (`M-01`, `R-03`) and spoiler-free summaries.
5. **Licence discipline.** No model, texture, sound or font ships without a recorded creator,
   URL, licence, acquisition date and hash. See `docs/ASSET_PROVENANCE.md`.
6. **Canon is not mine to edit.** Anything that would branch, extend or alter canon is
   written up as a proposal and waits for owner approval.

## Where things live

```
game/                 Godot project (project.godot, scenes, GDScript)
tools/                engine templates, Blender pipeline, asset conversion, capture harness
research/             constitution, sourced world/visual atlas, decision log
story/STORY_VAULT/    restricted canon (not for owner-facing reports)
docs/                 architecture, ledger, provenance, evidence index, pipeline
docs/evidence/        genuine PNG/video/log evidence, indexed
```

## Status vocabulary

`NOT STARTED` · `IN PROGRESS` · `IMPLEMENTED` · `VERIFIED` · `VERIFIED ON DEVICE` ·
`BLOCKED` · `DEFERRED WITH OWNER APPROVAL`

Only the owner may approve a deferral. This project does not defer its own scope.
