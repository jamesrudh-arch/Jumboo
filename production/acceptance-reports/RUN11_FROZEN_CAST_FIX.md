# RUN 11 — The frozen cast: imported clip names vs resolver (highest-impact bug found)

**Status: FIXED and verified in the running game.**
This is a second, independent defect from the arm-rotation fix in
`RUN11_MARCUS_SKINNING.md`, and it is the one that mattered most: the repaired asset was correct,
but **nothing in the game animated**. Marcus and every NPC stood frozen in the rest A-pose.

## 1. Symptom

With the repaired `marcus_hero.glb` instanced in all three production scenes, in-game captures showed
Marcus standing in a spread A-pose — arms out, motionless — while the HUD ran normally.

Compare:

| | |
|---|---|
| `INGAME_mission_FROZEN_Apose.png` | frozen A-pose, arms out, before the fix |
| `INGAME_mission_idle.png` | arms down, mid-idle, after the fix |
| `INGAME_ashfield_idle.png` | Mission 01 with Marcus animating and dialogue visible |

## 2. Root cause — the importer renames clips

Godot's glTF importer **strips the `_Loop` suffix** from animation names. In glTF the loop is a
property of the sampler, not the clip name, so the importer normalises it away. The same asset
therefore presents two different ways:

| access path | clip names | who saw it |
|---|---|---|
| loaded from the `.glb` via `GLTFDocument` | `ual_Idle_Loop`, `ual_Walk_Loop` | `character_capture.gd`, `opening_cinematic.gd` |
| loaded through `res://...glb` (the game's `.import`) | `ual_Idle`, `ual_Walk` | the running game |

`anim_resolver.gd`'s candidate table was written against the first spelling. In the actual game
`resolve("idle")` returned `""` for **every** action, and `_physics_process` did:

```gdscript
var clip := AnimResolver.resolve(_anim, want)
if clip != "" and _anim.current_animation != clip:
    _anim.play(clip)          # never reached
```

So nothing was ever played and the character stayed in the pose the importer left it in.

**Why it survived so long:** the evidence path and the runtime path disagreed. Every capture tool and
the cinematic loader read clips straight from the GLB and saw `ual_Idle_Loop`, so the animation
"worked" in every screenshot taken directly from the asset, while never working in the game. The
screenshot looked right; the game was frozen.

## 3. The fix — `game/scripts/anim_resolver.gd`

Resolution now **normalises both sides** before comparing (`_norm()` lowercases and strips a trailing
`_Loop`), so it does not matter which spelling the importer produced:

```
ual_Idle_Loop  -> ual_idle
ual_Idle       -> ual_idle
```

The resolved name returned is the spelling that **actually exists** on the player, so it can be passed
straight to `AnimationPlayer.play()`. The candidate table, ordering and the `ual_A_TPose` refusal are
unchanged.

`play()` also now warns loudly when an action does not resolve, so this class of failure is visible
instead of silent.

## 4. Verification — measured in the running game

```
DIAG idle     -> [ual_Idle]
DIAG walk     -> [ual_Walk]
DIAG run      -> [ual_Jog_Fwd]
DIAG sprint   -> [ual_Sprint]
DIAG attack   -> [ual_Punch_Jab]
DIAG hit      -> [ual_Hit_Chest]
DIAG death    -> [ual_Death01]
DIAG roll     -> [ual_Roll]
DIAG jump     -> [ual_Jump]
DIAG land     -> [ual_Jump_Land]
DIAG talk     -> [ual_Idle_Talking]
DIAG current=[ual_Idle]
```

`current=[ual_Idle]` is the proof: the game's own `AnimationPlayer` is playing a clip. Before the fix,
the same probe reported `current=` (empty).

Everything above went through `res://scenes/mission.tscn` — the real scene, the real import path, the
real player controller — not a direct GLB load.

## 5. Asset swap — the repaired Marcus is now the one the game uses

`marcus_animated.glb` (the defective untextured asset: 5 surfaces, 5 untextured, 17 bones, 6 clips) has
been removed from every production scene:

| scene | references replaced |
|---|---|
| `game/scenes/mission.tscn` | `Player/Model/Marcus` |
| `game/scenes/ashfield.tscn` | `Player/Model/Marcus` + NPC bodies `NPC_Mags`, `NPC_Calloway`, `Enforcer_1`, `Enforcer_2` |
| `game/scenes/district_tour.tscn` | `Player/Model/Marcus` |

`grep -rn "marcus_animated" game/scenes/` now returns **0**.

Because the resolver is shared, the same fix animates the NPCs as well — they had the identical defect.

## 6. Negative control — restored

`game/tests/_negctl.gd` had been lost from the working tree without ever being committed; only its
`.uid` survived, and the user requires the control to stay active. It has been **rebuilt** and now
guards the exact bug above.

```
NEGCTL RESULT PASS checks=11 - every gate rejected its known-bad input
```

It asserts:
- `resolve("idle")` works against the **imported** spelling (`ual_Idle`) — the bug that froze the cast
- `resolve("idle")` still works against the **raw** spelling (`ual_Idle_Loop`) — so asset-direct tools keep working
- `resolve("idle")` returns `""` for a rig that has only `ual_A_TPose` — no T-pose fallback
- the luminance band **rejects** a blown-out atlas (0.97 linear) and a near-black void (0.004), and **accepts** correct brick (0.33)
- overlapping/degenerate caption cues are **detected** as malformed

## 7. Gates re-run after the change

| gate | result |
|---|---|
| `district_surface_check.gd` | **PASS checks=140 blocks=24** |
| `opening_check.gd` | **PASS checks=31** |
| `_negctl.gd` | **PASS checks=11** |
| scene boot × 3 (`ashfield`, `mission`, `district_tour`) | no script errors |

## 8. Remaining defects (unchanged by this run)

Marcus's **finger joints still do not articulate** (24 empty) and shoulder seams remain — see
`RUN11_MARCUS_SKINNING.md` §5. `P05.1` therefore stays **FAIL**. What changed here is that the
character the game now uses is the repaired one, and it actually animates.
