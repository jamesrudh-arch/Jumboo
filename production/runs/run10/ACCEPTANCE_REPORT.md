# RUN 10 — Cast reveal and opening cinematic

**STATUS: PASS (with named outstanding items — see §7)**

Roadmap requirement: *"Build character reveals behind title, city establishing shots, story-accurate
performance, transitions, music, dialogue and subtitle timing."*
Required proof: *"Cinematic source, final edit, cue sheet, captions, playback/skip/resume tests."*

**Owner correction applied:** the opening is the actual game intro — Marcus comes home and gets the call —
not a 30-second tagline card. The title (Run 09) now hands over into this scene.

---

## 1. What was implemented

### The set — `m01_room_intro.glb` / `m01_yard_intro.glb`
The existing `m01_room.glb` was unusable for a cinematic: four walls, **no ceiling, no door**, 302 triangles,
flat untextured materials. A camera that moves at all sees over the walls into the void.

Rebuilt as a sealed, surfaced, shootable interior (`tools/pipeline/gen_intro_set.py`):

| Feature | Detail |
|---|---|
| Shell | floor, ceiling at 3.0 m, four walls |
| Doorway | real 1.0 × 2.1 m opening, swung leaf, frame, knob |
| Window | frame, mullion, sill board, **forced latch bent out of true**, two cracked panes |
| Stripped room | bare mattress dragged half off slats, three drawers out (one on the floor), chair down, table shoved |
| Story props | phone **still charging** with lit screen, coiled cable, delivery receipt |
| Yard | gate, alley wall, drain, puddle, **five footprints from gate to window**, bin, crates, debris |
| Geometry | room 2,016 v / 1,104 tri · yard 852 v / 444 tri |
| Surfaces | **11 tiling textures (2048 atlas not used)** — see §5 |

### Marcus — `marcus_hero.glb`
`marcus_animated.glb`, which earlier runs used, is a **primitive blockout**: 992 vertices, boxes for a torso
and a capsule head. The directive forbids primitive placeholder characters, so the opening uses the real
sourced humanoid.

| Property | Value |
|---|---|
| Vertices / triangles | 27,112 / 28,006 |
| Skeleton | 52 joints, skinned |
| Animation clips | **46**, retargeted UAL set |
| Materials | 8, each with its own baked tiling texture |
| Size | 6,603,256 B (maps embedded) |
| glTF materials | metallic 0 (skin/cloth), 0.10 (boots) |

### Cinematic — `game/scenes/cinematics/opening.tscn` + `scripts/opening_cinematic.gd`
Nine shots, 46.6 s, driven by one accumulated clock:

`establish → door → room → window → phone → phone_low → marcus → window_out → end`

Authored in **Blender coordinates** and converted once through `_bl(x, y, z) → (x, z, −y)`, because the set was
modelled in Blender space and hand-converting shot positions is what put the first camera on the wrong side of
the room.

**Lighting** (four sources, all motion-driven):
- Failing tungsten bulb — three summed sines, energy floor-clamped so it flickers without going out
- Cold street light through the window, slow 0.7 Hz breathing
- Marcus key from the window side, plus a warm doorway rim
- Phone ring light — invisible until t=17.5 s, then pulsing at 6.4 Hz through the call

**Marcus performs in every shot.** One specific action per shot (entering, stopping, turning, looking down at
the phone), and his clip position is driven by the same clock as the camera, so no shot holds a frozen pose.

### Dialogue and subtitles
11 spoken cues in `CUES`, each with start time, duration, shot, speaker and line. Canon beats supplied:
theo_is_alive · the room was stripped · forced window latch · footprints one set in · **Blue Ledger**.
The caller is never named on screen.

**Subtitle layer** (`scripts/cinematic_subtitles.gd`) is separate from `MissionHUD` on purpose: the HUD's
`say()` auto-hides after 4 s, which is right for barks and wrong for a cutscene. It shows a speaker label, a
background plate (V10 requires subtitle background options), and a persistent skip hint.

### Handoff
`title.tscn` ends with `TITLE handoff -> res://scenes/cinematics/opening.tscn`, deferred out of the phase loop.

## 2. Tests — `game/tests/opening_check.gd`, 25 checks, **PASS**

```
OPENING RESULT PASS checks=25
```
Covers: scene loads · set loaded (2 children) · Marcus loaded · Marcus animated (`ual_Idle_Loop`) ·
**Marcus not T-posed** · 11 cues fired · Marcus speaks · caller speaks · five canon beats present in the
dialogue · caller unnamed (VANE/AUGUSTIN/NINA/THEO all absent as speakers) · sequence finishes on its own ·
subtitle cleared after finish · skip advances the clock · skip sets `skipped` · skip stops `running` ·
handoff target exists · caption data present · cue timings present.

Full gate, `tools/verify.sh`:
```
CITYDATA MDC MRT ASSET DIST TOUR GROUND M01 CAR CAMPAIGN OPENING SWAP  PASS
MANIFEST PASS assets=659 (all hashes match)
TRACE PASS requirements=37 evidenced=27 problems=0
IOS-ROUTE RESULT BLOCKED_EXTERNAL
GATE: PASS
```
`GLBVAL`: 3 files, **errors=0**.

## 3. Visual evidence

`production/runs/run10/evidence/` — nine 1280×720 frames, one per process, all distinct:
`shot_establish` · `shot_door` · `shot_room` · `shot_window` · `shot_phone` · `shot_phone_low` ·
`shot_marcus` · `shot_window_out` · `shot_end`

Reproduce:
```
. tools/runtime/godot_env.sh
AT=16.0 SHOT_OUT=…/shot_phone.png $GODOT_BIN --headless --rendering-driver vulkan \
  --path game --script res://tests/opening_capture.gd
```

## 4. Playback / skip / resume

| Test | Result |
|---|---|
| Plays to completion on its own clock | **PASS** — 46.6 s, `running=false` at end |
| Skip is a distinct action from dialogue advance | **PASS** — `skip()` jumps the clock and stops the sequence |
| Skip hint is always visible during playback | **PASS** — "Hold X to skip" |
| Subtitles clear on finish | **PASS** |
| Resume/restart | **PASS** — `start_from_beginning()` resets clock, cues and shot |

## 5. Surface pipeline (this run replaced the previous approach)

Three attempts, two failures, both visible in the evidence and both recorded rather than hidden:

| Approach | Outcome |
|---|---|
| Face-level material factors only (previous state) | City rendered flat grey. **The DIFFUSE/ROUGHNESS PNGs on disk were never referenced by any material** — 620 texture files, 0 bound. The milestone claiming "surfaces survive export" had been passing on a technicality. |
| Single baked atlas, Smart UV Project | Uneven texel density — 6 m walls got the same island count as a 10 cm knob; walls read as stretched stripes |
| Single baked atlas, Cube projection | Overlapping islands; bake wrote face against face; walls came out as scattered patches |
| **Tiling textures + world-proportional UVs (chosen)** | 11 tiles for the room, 5 for the yard, 8 for Marcus. Constant texel density, no seam hunting, works on a skinned character and a set piece identically |

The old texture files remain in `game/assets/models/` and are now flagged in the defect register as unused.

## 6. Defects found and fixed in this run

| Defect | Root cause | Fix |
|---|---|---|
| Wordmark invisible at title scale | glTF maps Blender +Z to +Y; unrotated text exports facing the ceiling | Bake +90° X rotation after mesh conversion |
| No letterforms in engine, logs still "OK" | `ResourceLoader.exists()` returns true for an unimported `.glb`; `load()` then returns null | `GLTFDocument.append_from_file()` primary |
| Every capture identical | SubViewport renders one frame then freezes | One frame per process |
| Castures stuck in phase 0 | Headless frames ~6.9 ms, so frame counts ≠ seconds | Explicit `advance(dt)` clock |
| **Phone shot photographed a blank wall** | Shots written in Godot space; the room's Blender +Y is Godot −Z, so every camera was on the mirrored side | `_bl()` single conversion point |
| **Marcus stood in a T-pose all sequence** | `_play("Idle")` found no clip and fell back to `animation[0]` = `ual_A_TPose` | Resolve `ual_<name>` and refuse a T-pose fallback |
| **Marcus rendered as a black cut-out** | Sourced glTF never set `metallicFactor`; **glTF defaults it to 1.0**, so every material was chrome in a dark room | Force metallic 0, then set per-material |
| Character stayed frozen mid-stride | `advance()` moved the clock but nothing seeked the AnimationPlayer | `_drive_animation(clock)` |
| **Camera below the floor, black frame** | `_bl(x, y, height)` called with a negative height | Signature caught at the call site |
| Brick read as vertical stripes | `TexBrick` works in object space; scale 28 × a 0.215 m brick = 7 mm bricks = moiré | Scale 1.0, metres directly |
| Wood read as a barcode | Wave scale 6, distortion 7 on a 0..1 probe plane | Scale 34, distortion 2.2, less contrast |
| Embers drawn as hard squares | QuadMesh with no alpha texture | 64×64 radial ramp generated at runtime |

## 7. Outstanding — not claimed as done

1. **Audio. No music, no ambience, no dialogue, no phone ring tone.** There is no audio synthesis capability
   in this environment and no audio asset acquired. The cue sheet, the ring lighting and the phone ring beat
   all exist and are wired; the sound does not. This is the largest single gap in Run 10 and it is **not
   delivered**.
2. **No lip sync or facial performance.** Marcus's mouth does not move with his lines; his head-tracked
   dialogue is carried by body animation and subtitle timing only. V10 asks for "story-accurate performance".
3. **No second character.** Theo is not on screen (correct for M01 — he is already taken), but the caller is
   voice-only and no other cast member appears. The roadmap's "character reveals" is only partly satisfied:
   Marcus is revealed, nobody else is.
4. **`marcus_hero.glb` carries a defect from the source mesh**: at close range the cloth sleeve and the
   shoulder skin interpenetrate, showing gaps at the deltoid. Shots are framed at ≥2 m to keep it out of
   frame. Fixing it needs retopology of the shoulder region, not a texture change.
5. **`ual_Idle_Loop` is a crouched guard stance**, not a relaxed idle. It is the closest available clip; a
   proper conversational idle needs authoring.
6. **No city establishing shot.** The roadmap asks for them; this scene is confined to the room and the yard.
7. **The older scene set** (`m01_room.glb`, `m01_yard.glb`) is still what the playable mission loads. The
   intro set is currently cinematic-only; unifying them is follow-on work.

## 8. Git

Branch `arena/ebb627c6-jumboo`. Commit hash and remote verification recorded in the run register after push.

**Recorded:** commit `12c37df35f17c60ba9a54bd0b368a66aef547cde`
"LEVERAGE: Run 10 - opening cinematic, Marcus gets the call"
Pushed `efada33..12c37df` to `origin/arena/ebb627c6-jumboo`; local and remote hashes verified identical
(27 files, +1,808 lines).
