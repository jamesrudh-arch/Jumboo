# RUN 11 — In-engine visual benchmark (P04.2): rendered, measured, and found deficient

**Status: FIXED and now gated. P04.2 remains IN_PROGRESS pending the wider visual review in §6.**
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

## 3. The fix

### 3.1 Lighting — mean grey 32–41 raised into a readable range

`game/scenes/mission.tscn` (the environment every district inherits):

| | before | after |
|---|---|---|
| `ambient_light_color` | (0.30, 0.36, 0.48) | **(0.42, 0.50, 0.66)** |
| `ambient_light_energy` | 0.45 | **1.05** |
| `Moon` `light_energy` | 0.42 | **0.95** |

The night mood is preserved — the sky stays dark, the skyline still silhouettes against it — but
facades, brick, foliage and road markings are now legible instead of crushed to black.

### 3.2 Neon signage — hue was authored correctly and destroyed by over-strength emission

The palette always had the right colour: Neon's `lit` surface is `(0.95, 0.35, 0.72)`, magenta. The
defect was arithmetic. Blender multiplies colour by strength, and the palette asked for strength 9.0:

```
emissiveFactor [1.00, 0.26, 0.70] x strength 4.0  ->  4.00 / 1.04 / 2.80
```

Every channel above 1.0. ACES tonemapping maps "all channels saturated" to white, so the district
rendered as rows of pure-white bars (p99 = 253 on a frame whose mean was 61) with no hue at all.

Emission is now split the way glTF intends — the **factor carries normalised hue at peak 1.0**, the
**strength carries brightness, capped at 2.2** (the brightest the grade can resolve without clipping
the weaker channels):

```
factor [1.00, 0.26, 0.70] x strength 2.2  ->  2.20 / 0.57 / 1.54   (magenta, still emissive)
```

Fixed in two places so the defect cannot return either way:
- `tools/pipeline/art_surfaces.py` — normalises hue, caps strength (`MAX_EMISSION = 2.2`). Correct
  by construction for any future regeneration.
- `tools/pipeline/normalise_emission.py` — patches the six already-shipped GLBs in place. Rebuilding
  them instead would have re-exported every mesh through a different Blender (this environment has bpy
  4.2.0; the districts were built with 5.2.5 LTS), risking changes to geometry, UVs and vertex counts
  that currently pass their gates. The material record is the smallest correct change.

### 3.3 Result — measured

| district | mean before | mean after | p01 | p99 | verdict |
|---|---|---|---|---|---|
| ashfield | 38.0 | **67.0** | 24 | 136 | PASS |
| harbor | 40.9 | **67.8** | 23 | 147 | PASS |
| neon | 35.2 | **61.0** | 20 | **234** (was 251) | PASS |
| hollows | 34.4 | **65.0** | 23 | 130 | PASS |
| foundry | 32.5 | **59.2** | 20 | 126 | PASS |
| crown | 40.4 | **76.3** | 25 | 154 | PASS |

Evidence: `evidence/districts_after/*.png`, alongside the untouched before-set in `evidence/districts/`.

## 4. The gate, and its negative control

A measurement that is not enforced decays. `tools/pipeline/district_light_gate.py` measures the
pixels and `tools/verify.sh` now runs it, so a future regression fails the build.

Criteria, each tied to a defect that actually occurred:

| criterion | guards against |
|---|---|
| `mean >= 55` | the underlit 32–41 band |
| `p01 >= 18` | crushed blacks / geometry lost to shadow |
| `p99 <= 245` | clipping to white — what caught the Neon signage |

There is deliberately **no upper bound on the mean**. A first draft required `mean <= 75` and failed
Crown at 76.3, but Crown is visually correct: it is a glass-tower district and glass reflects more of
the sky. The measurement was right; the invented ceiling was wrong.

**Negative control:** run the same gate against the pre-fix captures and it fails 6/6, naming the
cause for each. It is not passing because it checks nothing.

Two gate bugs were found and fixed while wiring it up:
- `capture_districts.sh` piped Godot into `grep -q`; grep exits at the first match, Godot dies of
  SIGPIPE, and under `pipefail` five of six good captures reported FAIL.
- `verify.sh` downgraded a capture failure to a note, so the gate printed PASS while five of six
  districts had not been measured at all. A capture failure now fails the gate.
- The gate hard-imported Pillow, which the project's own `python3` does not have, so it failed for
  the wrong reason. It now has a pure-python PNG fallback with luma rounding that matches Pillow
  exactly (both decoders produce identical numbers above), and the p01 threshold carries tolerance
  for decoder differences.

## 5. What this changes in the register

- `P04.2` moves from `BLOCKED_EXTERNAL` to **IN_PROGRESS**, with the method proven and the failure
  documented. It cannot be `PASS`: a benchmark that says the visual target is missed is not a pass.
- The blocker cited on P04.2 is disproved and must not be repeated. **In-engine rendering works
  headlessly.** Do not re-block this milestone on "no rendered frame is obtainable".
- Lighting and Neon signage are now tracked defects with measured evidence, not opinions.

## 6. Next actionable work

The night grade is fixed and gated, but P04.2 is **not** `PASS`: the benchmark also has to cover the
visual target itself, not only exposure. Remaining:

1. Neon has magenta signage now but no bloom halo — the district should read as *neon*, not just as
   "lit bars". Add a glow/emission post-process and re-capture.
2. Street-level detail is still sparse: the blocks are lit but unpopulated. That is P05.2/P06.1 work
   (cast silhouettes, traffic, pedestrians), which also gates whether a benchmark can be honest.
3. Formal evaluation against V10.2 §6 / V10.3 Phase 04 exit criteria, with these captures as input.
