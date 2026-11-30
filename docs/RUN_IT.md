# Run LEVERAGE: Cinder City

This folder **is** the game. Open it in Godot and press play.

It is also downloadable as a single file: `releases/LEVERAGE-CinderCity-godot.zip` in the
repository, which contains exactly this folder.

## What you need

- **Godot 4.4 or newer** (built and verified on 4.7.2). The standard desktop build from
  [godotengine.org/download](https://godotengine.org/download) is fine — no C#, no
  plugins, no extra downloads.
- Windows, macOS or Linux.

## Run it

1. Unzip this folder somewhere you can write to.
2. Start Godot and choose **Import**.
3. Select the `project.godot` file in this folder and press **Import & Edit**.
4. Wait for the first import to finish (the status bar at the bottom). It is importing
   the brand models and the two call models; on a slow disk this takes a minute.
5. Press **F5** (or the ▶ button, top right).

The opening runs by itself: the D'Youngs studio mark, the LEVERAGE title card, then a
move through the warehouse to Eli at his desk, the phone rings, he answers, and the call
plays with captions available from the on-screen toggle. It lasts about 45 seconds and
then stops on the last frame — this build is the opening, not the full game.

## If something goes wrong

- **The window is blank or grey.** Godot is still importing. Watch the status bar; the
  first launch always imports. If it stays grey after the import bar disappears, open
  **Project ▸ Project Settings ▸ Rendering** and confirm the renderer is **Mobile**.
- **"Cannot open file res://assets/intro/provisional_pickup.glb".** The unzip was
  incomplete — some archivers skip large files. Unzip again.
- **No sound.** The stings and the call audio play through the default output device;
  check the OS mixer and that the project is not muted in-game.

## What is in here

| Path | What it is |
|---|---|
| `project.godot` | the project; `res://main.tscn` is the entry scene |
| `main.tscn`, `main.gd` | the opening sequence: identity, then the call |
| `studio_intro_3d.gd` | the studio mark and the title card |
| `provisional_call.gd` | the call: establishing move, ring, pickup, conversation |
| `warehouse_interior.gd`, `warehouse_scene.gd` | the warehouse set |
| `assets/brand/` | approved studio mark, wordmark, icon and their stings |
| `assets/intro/` | the two call models and their audio |
| `asset_records/call/` | cooked geometry of those models, for builds without glTF |
| `tests/` | smoke tests, run headless (below) |

## Run the tests

From a terminal, in this folder:

```sh
godot --headless --path . --script res://tests/provisional_call_smoke.gd
godot --headless --path . --script res://tests/identity_smoke.gd
godot --headless --path . --script res://tests/opening_call_smoke.gd
```

Each prints `PASS`/`FAIL` per check and a `RESULT:` line. These check structure and
sequencing — that the models load, the phases arrive in order, the desk is where the
camera expects it. They cannot tell you whether it looks or sounds right.

## Honest state

This is the approved opening, staged in a warehouse built to `docs/THE_PIPELINE.md`.
There is **no gameplay** past the call — no street, no menu, no save. The two call models
are still the provisional animation; the warehouse is an interior design target, not a
measured asset. The full status, with what was verified in-engine and what was not, is in
`docs/` in the repository this came from.
