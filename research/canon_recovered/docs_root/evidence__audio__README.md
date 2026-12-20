# Audio and vibration

## What was there before this

Nothing. `grep AudioStreamPlayer` across `street_scene.gd`, `player.gd` and every file in
`combat/` returned **zero**. The entire game — the opening, the warehouse, the street, every
fight — ran in silence except for the studio sting and six phone-call voice lines.

Vibration was worse than missing. `game/combat/feel.gd` carries a full per-weapon table:

```gdscript
"pistol":       {"trauma": 0.24, "hitstop": 0.02, "rumble": 0.45, "flash": 0.5},
"shotgun":      {"trauma": 0.55, "hitstop": 0.05, "rumble": 0.85, "flash": 0.95},
"rocketlauncher": {"trauma": 1.0, "hitstop": 0.08, "rumble": 1.0, "flash": 1.0},
```

...and its header says "device vibration on the phone, scaled by the same trauma so both
agree". `on_use()` read `trauma`, `hitstop` and `flash`. It never read `rumble`.
`Input.vibrate_handheld` appeared **zero** times in the codebase. The values were computed and
discarded; the game has never vibrated.

## `tools/audio/build_sfx.py` — 33 sounds, 1.08 MB

Synthesised from first principles rather than sampled: frequency, envelope, noise colour and
filter. Reasons, in order of weight: licensing, size (the whole bank is under a megabyte of
22 kHz mono, which matters on a phone), and coherence — a gunshot, its casing and its reverb
tail share a spectral tilt, so a fight sounds like one place rather than a folder of clips.

Each effect is layers with separate envelopes:

| Layer | Job |
|---|---|
| crack | broadband, under 10 ms — the supersonic front, what the ear localises |
| body | short pitched thump at 80–200 Hz — gives a weapon weight |
| tail | darker, longer, quieter room — on a street of brick, noticeably present |

Verified by spectral centroid, not by ear alone:

| Sound | Centroid | Reads as |
|---|---|---|
| `gun_pistol` | 3.5 kHz | sharp crack |
| `gun_shotgun` | 3.4 kHz, 0.55 s | same crack, far more body and tail |
| `gun_silenced` | 1.6 kHz | action and puff, crack removed |
| `engine_idle` | 752 Hz | 30 Hz firing fundamental plus harmonics |
| `bird_chirp` | 2.5 kHz | fast frequency slide |
| `glass_break` | 4.9 kHz | eight shards over a low rumble |

Bank contents: 6 weapons, 4 melee, 5 impacts, 4 body, 5 car, 5 world, 4 interface.

## Wiring

`game/audio/sound.gd`, registered as the `Sound` autoload.

- **A pool of 24 voices**, not a player per sound. A firefight asks for a dozen impacts in a
  frame; a fixed pool drops the quietest rather than stuttering.
- **Every one-shot is positioned in 3D.** A shot down the street is quieter and panned away
  from a shot at the hip — most of what makes a city feel like a place.
- **Pitch variation on every shot.** Identical samples repeated exactly sound like a
  woodpecker; a few percent of detune makes a burst read as separate rounds.

Wired at the points that matter:

| Event | Sound |
|---|---|
| Weapon fires | `WEAPON_SFX` lookup by weapon id, from the same result the animation uses |
| Round connects | `impact_flesh` **at the target**, so a shot across a street lands across it |
| Shell ejects | `shell_road` on the ground under the shooter, a beat later |
| Walking | `step_concrete`, driven by **distance travelled**, not a timer |
| The block | `amb_city` bed on the listener, plus `bird_chirp` every 2.5–7.5 s |

Footsteps use accumulated distance over stride length (0.78 m walking, 1.05 m sprinting)
rather than a timer. A timer is the obvious implementation and makes the walk and the run
sound identical.

## The two-route load, and why it was silent the first time

In a stock editor a WAV is imported and `load()` returns an `AudioStream`. **This browser
harness has no import step** — the pack ships the raw `.wav` and `load()` returns null. The
first run with the bank wired produced:

```
WARNING: Sounds: missing bank entry res://assets/sfx/melee_swing.wav
```

...for files that were demonstrably in the pack. The fallback is `AudioStreamWAV.load_from_file`,
the same route `studio_intro_3d.gd` already used for the ident sting. Zero warnings after.

## Vibration

`feel.gd` now reads the `rumble` column and calls `Input.vibrate_handheld(ms, strength)`.
Duration scales with strength — 35 ms at the low end to 125 ms for a launcher — because a 40 ms
buzz per round merges into one continuous vibration, which is exactly right for a machine gun
and exactly wrong for a pistol. `buzz()` is exposed for non-weapon events.

**Honest caveat:** `vibrate_handheld` is a no-op on desktop and in the browser. This session
runs in a headless browser, so I can verify the call is made and the values are right, but I
cannot feel it. The proof is in the code path, not in a recording.

## Not yet done

- No reverb zone per district; the tail is baked into the one-shots.
- No music. A score is a separate authorship problem and a placeholder loop would be worse
  than silence.
- Vehicle engine loop is not yet attached to the driveable car.
- Crowd chatter, radio, and footstep variation by surface (only concrete exists).
