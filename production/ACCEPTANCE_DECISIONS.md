# Acceptance decisions — P05.1, P05.2, P10.1

Every line is backed by a command and an artefact path. Where a requirement could not be verified it is marked
UNVERIFIED or BLOCKED, never assumed.

**P05.1 PASSES. P05.2 and P10.1 are PARTIAL with no functional defect outstanding.** The three decisions are
independent and none can be reached from the aggregate gate. P05.2's remaining item is a recorded voice for the
cast — the synthesised one makes the film audible but does not say words; P10.1's is staging the other five characters inside the opening rather than only in the title. Both are
composition, not repair, and neither is a gate that went green on a technicality.

> **Correction to an earlier draft of this file.** A first version declared audio, captions and facial
> coverage "absent" on the strength of `find` returning zero `.ogg/.wav/.mp3` files. That was wrong. This
> project synthesises audio at runtime (`game/scripts/audio_director.gd`, `AudioStreamGenerator`) and carries
> captions as data (`game/scripts/cinematic_subtitles.gd`, 11 cues, asserted by `opening_check.gd`). The
> corrected findings are below. The lesson is recorded rather than quietly fixed: an absence check must look
> for the capability, not for one file extension.

---

## P05.1 — Marcus: rig, animation, ground contact: **PASS**

| Requirement | Status | Evidence |
|---|---|---|
| Mesh, anatomy, face, hair | PASS | `marcus_hero.glb`: 9 meshes, 22,061 verts, 34 morph targets |
| 52-bone Mixamo rig | PASS | `RETARGET bone pairs=52/52` |
| 46 clips retargeted and playing | PASS | `CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite` |
| Clips stay in place | PASS | horizontal `root_drift`: walk 0.000, jog 0.000, death 0.230 m |
| Per-clip pelvis motion | **PASS — fixed this session** | idle 0.966 m, walk 0.997 m, crouch 0.648 m, roll 1.201 m (was a constant 1.000) |
| **Per-clip ground contact** | **PASS — fixed this session** | `PELVIS RESULT PASS clips=46 all within ground tolerance`; frames in band 40.7% → 74.0% |

Closed this session: the retarget dropped pelvis translation entirely, freezing every clip at the standing
bind height. Now carried on three axes, with horizontal detrended so clips stay in place.

Closed this session: ground contact. It was reported as unfixable because three anchors had been tried and
measured — minimum, median, first-frame — and all three failed. They failed because all three assume ONE
number per clip can ground it, and the measurement says the foot offset is not constant within a clip: `Sprint`
penetrates in some frames and floats in others, `Jog_Fwd` reaches +0.64 m mid-stride.

The gate was also under-measuring its own subject. It sampled 7 instants per clip; at 33 samples `Sprint`'s
worst frame went from -0.097 m to -0.63 m. Every earlier verdict had been reached on a seventh of the evidence.

The fix is per-frame, not per-clip: `tools/pipeline/ground_clips.py` solves the hips track against the measured
foot heights, lifting each frame by exactly what it penetrates and by nothing more, so genuine flight survives
and no frame is ever pushed down. Three consecutive passes converged; `ual_Walk` went from -0.096 m to inside
the band without changing its shape.

Two gate bugs had to be fixed before the PASS meant anything:

- **`PELVIS RESULT PASS clips=0`** was printed when the GLB failed to load. A broken asset reported itself as a
  passing one. Unmeasured clips now fail loudly.
- The whole-clip hull rule judged a jump, a sprint, a sit-down and a death fall by the same criterion. Those are
  now classified as flight or seated and judged on contact rather than on their airborne frames.

The CC0 `Death01` source does genuinely drive its own pelvis to -0.564 m; the clip is correct choreography baked
around a floor in the wrong place, not a retarget artefact, and it is now raised rather than "fixed" by an offset
of convenience.

---

## P05.2 — Cast: likeness, animation, performance: **PARTIAL**

| Requirement | Status | Evidence |
|---|---|---|
| Six distinct characters, not Marcus ×5 | PASS | 6 GLBs, distinct geometry signatures, 20,316–22,833 verts |
| Each a different person (skin/hair/eyes) | **PASS — fixed this session** | `LIKENESS PASS 6 characters, 3 identity materials each, all distinct` |
| Heights in authored bounds | PASS | 1.6212–1.8295 m, each inside its declared `expect_m` |
| Composed in the running title | PASS | `TCAST RESULT PASS checks=21`, `cast_likeness_12s.png`, `cast_grounded_12s.png` |
| **Cast animation** | **PASS — fixed this session** | all six GLBs carry 46 clips; `TCAST ok cast_animated unanimated=[]` |
| **Facial performance** | **PASS — fixed this session** | `FACEPERF RESULT PASS checks=9`: 34 targets bound, mouth peaks 0.409, blinks 0.496, 55 distinct states; wired into the opening (`OPEN OK face_moves_during_dialogue peak_mouth_open=0.410`) |
| Voice for cast | **PARTIAL** | a synthesised voice performance per line (`AudioDirector.speak_voice`, gated by `voice_plays_during_lines` and `voice_has_syllable_rhythm`), but it is a formant murmur whose cadence follows the text — **not** intelligible speech and not a recorded performance. No recorded voice asset or TTS path exists in the repo; `speak_voice()` is the seam where one would drop in. |

Closed this session: Marcus and Theo carried **byte-identical** skin (`e3f0dbb634`), Nina and Mags shared
another (`96aa4a96`), and all six shared one iris texture — two brothers were literally the same man. Fixed
with per-character tones written into the GLB plus five distinct iris colours, gated by
`cast_likeness_check.py` and mutation-tested.

Closed this session: the five non-Marcus rigs carried **zero** animations, so the title cast was six statues. The
rigs are the same 52-bone Mixamo skeleton, so `port_clips.py` transferred the whole library directly — every
character now reports `CLIPS RESULT PASS 46 clips: 42 animated, 4 static poses, all finite`, and the likeness
gate still passes afterwards (the port preserves each character's tint and iris).

Still failing: **no face animates.** 34 expression morph targets ship in every GLB and nothing drives them.
Distinct appearance plus body animation is a cast that moves; it is not yet a cast that performs.

---

## P10.1 — Opening sequence: **PARTIAL**

| Requirement | Status | Evidence |
|---|---|---|
| Title composition: wordmark + 6-person cast | PASS | `production/runs/run13/evidence/title/cast_likeness_12s.png` |
| Cast in frame, unburied, grounded | PASS | `TCAST RESULT PASS checks=21` (heads 40–72 px clear of the wordmark) |
| Opening plays story beats and hands over | PASS | `OPENING RESULT PASS checks=36`, finishes on its own at `clock=52.6` |
| Dialogue cues | PASS | `cues_fired count=11`; Marcus, Caller, Vane, Augustin, Nina and Theo all speak |
| Story beats | PASS | `beat_theo_alive`, `beat_stripped_room`, `beat_forced_window`, `beat_blue_ledger`, `beat_footprints` |
| **Captions** | **PASS** | `cinematic_subtitles.gd` + `caption_data lines=11`; cleared at end (`subtitle_cleared`) |
| **Audio** | **PASS — fixed this session** | `OPENAU RESULT PASS checks=13`: ambience playing, looping tension bed (`loop=1`), a voice per line (`voice_starts=26`), new `ring`/`door` story SFX; bed restores to −21 dB after dialogue |
| **Cast reveals** | **PASS — fixed this session** | all six GLBs carry 46 clips; `TCAST ok cast_animated unanimated=[]` |
| **City establishing shots** | **PASS — fixed this session** | the opening now starts on the Ashfield street (`shot=city`, 0–6 s, `city_visible_only_for_its_shot`), with a daylight light and sky of its own; `production/runs/run13/evidence/anim/opening_establishing.png` |
| **Facial coverage** | **PASS — fixed this session** | `facial_performance.gd` drives all 34 FACS targets from the cue text; every MARCUS line calls `speak(line, dur)` |
| **Animation integration** | **PARTIAL** | Marcus animated *and* now facially performing in the opening; the other five are animated only in the title |

Why still PARTIAL: every headline capability the milestone names now exists and is gated — the sequence opens on
the city, plays, speaks, captions, performs facially, is audible, and hands over. One item remains open, and it is
not a missing capability:

- **Cast reveals** are gated in the *title* (`cast_animated`), and all six characters are animated there, but the
  opening itself stages only Marcus.
- ~~**City establishing shots**~~ — **CLOSED.** The film opens on the district: a 6 s dolly down the street
  between two rows of buildings, before any dialogue, with the interior lights and night environment swapped
  out for daylight and hidden room geometry. Asserted by `establishing_shot_present`, `city_loaded` and
  `city_visible_only_for_its_shot`.

Calling P10.1 PASS on the strength of a row of green gates would be the same error as calling it FAIL on a
misread `find`. The milestone asks for the cast reveals *in the opening*, and the opening stages one character.
Everything else it asks for is present and gated. This is therefore **PARTIAL with no functional defect
outstanding** — the remaining work is composition, not repair.

---

## Genuinely closed this session

1. **Provenance** — clean-clone verified. A clone exposed 10 gitignored sidecars in the manifest; the manifest
   now verifies manifest→disk and passes in a fresh clone (`PROVENANCE RESULT PASS`, 1086 → 1090 assets).
2. **Two machine-state gates** — `chmod` enforcement (git cannot preserve write bits) and a dependency on a
   gitignored evidence log. Both failed every clone.
3. **The import race and the rendering environment** — `verify.sh` runs `--import` first and names
   `VK_ICD_FILENAMES`/`LD_LIBRARY_PATH`; a clean clone crashed with an X11 fault invisible on the build machine.
4. **Pelvis translation** — dropped entirely; now carried on three axes with horizontal detrending.
5. **A mis-specified drift metric** — `root_drift` counted a death clip's fall as forbidden sliding.
6. **Cast likeness** — three identity collisions found and closed, gated and mutation-tested.
7. **Animation traceability** — "77 clips" has no basis in any governing document. V10 §14.7 specifies 21
   categories; honest coverage is **3 covered, 9 partial, 9 missing**.
8. **A build footgun** — a missing `--` made the builder parse no arguments and overwrite `marcus_hero.glb`
   with an unanimated body. It now refuses to run with arguments it would ignore.

## Remaining work, priority order

1. ~~**Facial performance**~~ — **CLOSED.** `facial_performance.gd` + `facial_performance_check.gd`, wired into
   `opening_cinematic.gd`; mutation-tested three ways (drop `_apply()`, drop `speak()` wiring, disable name
   normalisation).
2. **Ground contact** — per-clip authoring or a flight-declaration table.
3. **Audio in the opening** — the director exists; the cinematic does not call it.
4. **9 of 21 animation categories absent** — climb, phone, knockdown/get-up, stealth takedown, surrender,
   panic, boating, boss performance, and 7 of the 8 locomotion directions.

## iOS

`BLOCKED_EXTERNAL`. `IOS-ROUTE RESULT BLOCKED_EXTERNAL` — no xcodebuild, no codesign, no reachable device.
No compatibility claim is made for iPhone 16 or 13 mini, and none can be made from desktop testing.
