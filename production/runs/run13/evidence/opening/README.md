# Opening cinematic — evidence, and what each frame actually shows

Rendered from the real Godot project through `game/tests/opening_capture.gd` (`AT=<seconds>
SHOT_OUT=<png>`), which instantiates `scenes/cinematics/opening.tscn` in a SubViewport and advances the
cinematic's own clock. Not editor previews, not mock-ups.

| File | Beat | What it shows — including what is wrong |
|---|---|---|
| `01_establishing_street.png` | t=3.5 s, `shot=city` | The establishing shot from the road: two rows of buildings, shopfronts, lamp posts, vanishing point. The district has no ground under the buildings' base and no inhabitants, so it reads as a set rather than a city. |
| `02_door_arms_broken.png` | t=9.5 s, `shot=door` | **Defect.** Marcus's hair cards read as flat black plates and geometry crosses his silhouette. Root cause: the arms fold through the head and chest — see `06`. |
| `03_room_arms_broken.png` | t=14.0 s, `shot=room` | **Defect.** The same. His forearm passes through the torso. |
| `04_phone_call.png` | t=26.0 s, `shot=phone` | The phone beat: Marcus leaning to the dresser, phone lit on top. Still shows the arm fault at the shoulder. |
| `05_cast_reveal_title.png` | title, t=12 s | The cast reveal: all six characters staged behind the LEVERAGE wordmark. Backlit silhouettes by design. Gated by `TCAST RESULT PASS checks=21`. |
| `06_jog_arms_in_torso.png` | Jog clip, t=0.15 s | **The root-cause frame.** Both hands crossed at the sternum, elbows flared, spine bent back. `ual_Jog_Fwd_Loop` brings a hand to 0.029 m from the spine; Sprint reaches 0.003 m. |
| `07_jog_after_partial_fix.png` | same, after `rederive_arm_rotations.py` | **Improvement, not a fix.** Spine upright, head level, legs striding — but the elbows are still flared and the hands still at the chest. Recorded to show exactly how far the local-frame correction gets. |

## The measured claim behind frames 06 and 07

`game/tests/arms_clearance_check.gd`, hand distance to the spine segment (hips→neck):

```
original    Idle 0.086  Walk 0.058  Jog 0.029  Sprint 0.003  CrouchIdle 0.188  CrouchFwd 0.097
re-derived  Idle 0.201  Walk 0.002  Jog 0.006  Sprint 0.006  CrouchIdle 0.143  CrouchFwd 0.142
threshold   0.130 m
```

A hand 3 mm from the spine axis is inside the ribcage. This is why the sequence renders the way it does while
every other gate is green: no gate looked at the relation between an arm and a body.

## Not captured in this run

- A full video recording of the sequence. The stills are real but they are stills; a recording needs an
  encoder this sandbox does not have.
- Audio playback proof. `OPENAU` asserts which stream played (`dialogue_used_recordings_not_fallback
  fallbacks=0`) and that every line has a committed recording, but no one has listened to the output.
