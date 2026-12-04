# The downloadable build

**`LEVERAGE-CinderCity-godot.zip`** — unzip it, open `project.godot` in Godot 4.4 or
newer, press **F5**. Instructions are inside the zip as `READ ME FIRST.md`, and in
`../docs/RUN_IT.md`.

Download it from the repository: open this folder on GitHub and choose
**Download raw file** on the zip.

## Why a binary sits in the repository

It usually should not, and this is a deliberate exception. Three things are true at once:

- The project is runnable from a clone, but not *completely*: the two call models are
  32 MB of glTF and their cooked stand-in geometry is generated rather than stored, so a
  clone plays the identity and then has nothing to call with.
- The user asked for a game they could download and run, and could not find one. A build
  they have to assemble first does not answer that.
- Uploading it as a GitHub release asset failed: the release-upload host is not reachable
  from the environment this was built in.

So the 36 MB zip is committed, once, in one place. It is replaced in place by
`node tools/package_game.mjs` — do not add a second copy under a different name, and do
not commit `dist/`, which is the staging directory the script assembles the zip in.

## What is in it

The whole `game/` project — scripts, scenes, brand models, the two call models, their
audio, the warehouse textures — plus the cooked call geometry from
`game/asset_records/call/`, which is not in git. 59 files.

## When to replace it

Any change to `game/` that a player would see. If the zip and the source disagree, the
zip is wrong.
