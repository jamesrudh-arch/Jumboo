# EVIDENCE INDEX

Every image here was produced by running the real engine build and reading its own framebuffer.
None are mock-ups, composites or renders from another tool unless stated.

| # | File | What it shows | Produced by | Test ID |
|---|---|---|---|---|
| 1 | `pipeline/obj-cook-verified.png` | A real CC0 vehicle, cooked from glTF through the OBJ pipeline, textured and shadowed in engine. Proves the asset path works end to end. | `game/test_render.gd` | T-PIPE-01 |
| 2 | `W02_player/01_spawn_street.png` | Player spawn on a real Ashfall street, buildings both sides | `game/test_play.gd` | T-PLAY-01 |
| 3 | `W02_player/02_walk_street.png` | Player walking, camera behind, street perspective | `game/test_play.gd` | T-PLAY-02 |
| 4 | `W02_player/03_sprint.png` | Player at sprint speed 6.60 m/s | `game/test_play.gd` | T-PLAY-03 |
| 5 | `W02_player/04_jump_air.png` | Airborne, jump physics | `game/test_play.gd` | T-PLAY-04 |
| 6 | `W02_player/05_night_street.png` | Night lighting: generator windows, dark gaps | `game/test_play.gd` | T-PLAY-05 |
| 7 | `W02_player/06_spawn_with_hud.png` | Touch control cluster composited over the world | `game/test_play.gd` | T-PLAY-06 |
| 8 | `W02_player/07_sprint_lit_street.png` | Sprinting, lit windows with varied room tones | `game/test_play.gd` | T-PLAY-07 |
| 9 | `W02_player/08_jump.png` | Jump again post-shader-change | `game/test_play.gd` | T-PLAY-08 |
| 10 | `W02_player/09_walk.png` | Walking, HUD present | `game/test_play.gd` | T-PLAY-09 |
| 11 | `W03_touch/controls.png` | Touch layer isolated: stick and button cluster | `game/test_touch.gd` | T-TOUCH-01 |

## Environment statement

All captures in this batch were made under the **SwiftShader software rasteriser**, at
640×360, in the Godot 4.7.2 web build. That is stated on every claim because it is the honest
provenance: these are real renders of a real build, but not a device capture. Device verification
status is not claimed anywhere (see `docs/OPEN_BLOCKERS.md` B-02).
