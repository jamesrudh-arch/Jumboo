# RUN 11 — In-engine visual benchmark (P04.2): rendered, measured, and found deficient

**Status: evidence now exists; the districts fail their own acceptance target.**
P04.2 was recorded as `BLOCKED_EXTERNAL` with the note *"No rendered frame is obtainable from this
Godot build (headless only, no software rasteriser)."* **That note is wrong** and has been corrected:
in-engine frames are obtainable headlessly via Vulkan, through the game's own camera. They have now
been captured for all six districts.

The result is not a pass. The benchmark was blocked, and the first honest look at it shows the
districts are too dark to read.

## 1. How the frames were obtained

A new harness, `game/tests/scene_district_capture.gd`, instantiates **`res://scenes/mission.tscn`**,
calls the scene's real `DistrictLoader.load_district(slug)`, waits for the blocks to be placed, and
photographs the live `Camera3D` that the player uses.

This deliberately replaces the existing `district_capture.gd`, which loads block GLBs directly and
lights them with a bright procedural sky and a 1.6-energy sun. The codebase already recorded why that
is not evidence — it is a lighting rig, not the game, and it is how a district full of white boxes was
once signed off. Frames produced by it look washed out because they are lit by a rig the game never
uses.

```bash
. tools/runtime/godot_env.sh
DISTRICT=neon SHOT_OUT=/abs/path/neon.png \
  "$GODOT_BIN" --headless --rendering-driver vulkan --path game \
  --script res://tests/scene_district_capture.gd
```

All six districts load and render, with real geometry confirmed by the loader report:

| district | blocks | meshes | verts |
|---|---|---|---|
| ashfield | 4 | 4 | 71,156 |
| harbor | 4 | 4 | 46,124 |
| neon | 4 | 4 | 59,492 |
| hollows | 4 | 4 | 76,964 |
| foundry | 4 | 4 | 41,096 |
| crown | 4 | 4 | 41,996 |

Evidence: `evidence/districts/{ashfield,harbor,neon,hollows,foundry,crown}.png` (1280×720).

## 2. Measured luminance — the districts are too dark

Grey-level statistics over each full frame:

| district | mean luminance (0–255) | p01 | p99 | finding |
|---|---|---|---|---|
| ashfield | 38.0 | 8 | 80 | **underlit** — reads as silhouette |
| harbor | 40.9 | 8 | 89 | marginal |
| neon | 35.2 | 7 | **251** | **underlit AND blown highlights** |
| hollows | 34.4 | 8 | 76 | **underlit** |
| foundry | 32.5 | 7 | 74 | **underlit** |
| crown | 40.4 | 9 | 96 | marginal |

Four of six districts have a mean grey level below 40/255 with a 1st percentile of 7–9, meaning
roughly a third of the image is at or near black. The scene reads as a silhouette rather than an
environment. This is the opposite failure from the earlier white-box problem, and it is not a capture
artifact — the same darkness is visible in the Mission 01 and Mission 02 gameplay frames.

**Neon specifically has a colour defect.** Its signage materials reach p99 = 251 (blown to white)
while the rest of the frame sits at 35. Frames show rows of pure-white bars where the district's
identity should be. Neon's design intent is coloured signage; it is currently emitting white with no
hue and no bloom.

## 3. What this changes in the register

- `P04.2` moves from `BLOCKED_EXTERNAL` to **IN_PROGRESS**, with the method proven and the failure
  documented. It cannot be `PASS`: a benchmark that says the visual target is missed is not a pass.
- The blocker cited on P04.2 is disproved and must not be repeated. **In-engine rendering works
  headlessly.** Do not re-block this milestone on "no rendered frame is obtainable".
- Lighting and Neon signage are now tracked defects with measured evidence, not opinions.

## 4. Next actionable work

1. Raise ambient/key lighting to bring the district mean out of the 32–41 band while preserving the
   night mood — target a mean in the 55–75 range with p01 above ~20.
2. Give Neon's signage materials real hue and emission instead of blowing to white, and confirm
   coloured bloom in a fresh capture.
3. Re-run all six captures and require the measured band, not a visual impression.
4. Then evaluate against V10.2 §6 / V10.3 Phase 04 exit criteria for the actual `PASS`.
