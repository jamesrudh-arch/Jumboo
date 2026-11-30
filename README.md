# LEVERAGE: CINDER CITY

**Download the game and play it:** [`releases/LEVERAGE-CinderCity-godot.zip`](releases/LEVERAGE-CinderCity-godot.zip)
— open that file's page on GitHub and choose **Download raw file**.

Unzip it, open `project.godot` in **Godot 4.4 or newer**, press **F5**. The full
instructions, including what to do if it opens grey, are in
[`docs/RUN_IT.md`](docs/RUN_IT.md) — the same file ships inside the zip as
`READ ME FIRST.md`.

The opening runs about 45 seconds on its own: the studio mark, the title card, a move
through a warehouse to Eli at his desk, the phone ringing, and the call. There is no
gameplay past it yet.

## What is in the repository

| Path | What it is |
|---|---|
| `game/` | the Godot project — this is the game |
| `releases/` | the downloadable build — see its README for why a binary lives in git |
| `docs/` | canon, pipeline, decisions, previews, and how to run the build |
| `brand/` | approved identity source: models, type, renders |
| `tools/` | asset cooks, the packaging script, and the in-browser engine harness used to verify renders |

## Build the download yourself

```sh
node tools/package_game.mjs     # -> releases/LEVERAGE-CinderCity-godot.zip
```

The two call models are 32 MB of glTF and their cooked stand-in geometry is generated
rather than stored, so a bare clone runs the identity but not the call. The packaging
script rebuilds the cook and includes it.

## Verify it

```sh
node tools/make_test_scene.mjs   # SceneTree tests -> runnable scenes
node tools/package_godot.mjs     # package game/ for the browser engine harness
```

Nine smoke tests cover the identity, the opening sequence, the call models, the call
phases, captions, the touch stick and the character motor. See `game/README.md`.

## Status

The current `game/` project is the approved identity opening followed by the provisional
call, staged inside a warehouse built to the canon. The owner directed removal of the
unapproved gameplay prototype; the game is built through the sequential approval
process, one stage at a time. `docs/THE_PIPELINE.md` holds the order. See
`game/README.md`, `brand/` and `docs/canon/LEVERAGE_production_register.md` for status
and limitations.
