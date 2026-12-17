# Run 10 — Opening cinematic: verification pass

**Status: IN_PROGRESS** (not complete — essential opening requirements remain outstanding)

Branch `arena/ebb627c6-jumboo` · base `41fc091`

## 1. Authoritative roadmap reconciliation — RESOLVED

The supplied 66-run HTML roadmap, RUN 10:

> **RUN 10** — **Cast reveal and opening cinematic**
> "Build character reveals behind title, city establishing shots, story-accurate performance, transitions,
> music, dialogue and subtitle timing."
> Required proof: "Cinematic source, final edit, cue sheet, captions, playback/skip/resume tests."

**It is one run containing both deliverables.** It is not "cast reveal" *or* "opening cinematic". The
discrepancy between the two production agents is not a conflict in the source: both halves were being built
by different people from the same heading.

Decision: **both are preserved under Run 10.** Nothing is renumbered and nothing is deleted. The cast reveal
is not a separate later run and must not be treated as one.

## 2. What is verified working

### 2.1 The chain now reaches gameplay — this was broken
The opening emitted `finished` and then **nothing happened**. The title handed off to the cinematic, the
cinematic ran to completion, and the player was left on a dead frame: there was no link from the cinematic to
Mission 01. The old test "verified" this handoff by asserting that the opening scene itself existed — a
tautology that passed while the game was unplayable past the intro.

Fixed: `opening_cinematic.gd` now carries `NEXT_SCENE = "res://scenes/ashfield.tscn"` and `auto_advance`,
and `_finish()` calls `_go_to_gameplay()`.

```
INTRO handoff -> res://scenes/ashfield.tscn
```

Verified by three new assertions that instantiate the target and check it is a **playable mission**, not
another menu: it must contain a `CharacterBody3D` player, a node in group `mission_controller`, and a node in
group `district`.

### 2.2 Test hardening — the tautology replaced
`game/tests/opening_check.gd` now **31 checks** (was 25), `OPENING RESULT PASS checks=31`:

```
handoff_target_exists    res://scenes/ashfield.tscn
handoff_target_is_gameplay
handoff_scene_loads
handoff_has_player
handoff_has_mission
handoff_has_district
auto_advance_default_on
```

### 2.3 What already holds from `41fc091`
Nine shots authored (`establish, door, room, window, phone, phone_low, marcus, window_out, end`); 11 cues with
canon beats (Theo alive, stripped room, forced window latch, blue ledger, footprints); caller is unnamed;
subtitle data-driven with durations; `skip()` is a distinct path from `advance()`; skip hint shown;
`manual_clock` makes captures reproducible.

## 3. Outstanding — required for PASS

| requirement | status | detail |
|---|---|---|
| Nine shots exist and are distinct | **PASS** | 9 frames in `production/runs/run10/evidence/` |
| Canonical narrative beats | **PASS** | 5 beat assertions |
| Subtitle timing + readability | **PASS** | data-driven cues, clear on finish |
| Playback / skip tests | **PASS** | separate skip path asserted |
| Cinematic → gameplay transition | **PASS (new)** | `NEXT_SCENE` + three gameplay assertions |
| Connection to first playable mission | **PASS (new)** | target is `ashfield.tscn` with mission runtime |
| Cue sheet | **PASS** | `CUE_SHEET.csv`, 11 cues |
| **Captions file as a deliverable** | **FAIL** | captions exist as data in `CUES`, not exported as SRT/VTT |
| **Telephone sound + ambience** | **FAIL** | no audio; audio synthesis unavailable in this environment |
| **Music** | **FAIL** | none |
| **Character reveals (cast other than Marcus)** | **FAIL** | only Marcus is built; Nina, Theo, Vane etc. have no models |
| **City establishing shots** | **FAIL** | no exterior establishing footage in the cinematic |
| **Real Marcus rig + natural presentation** | **FAIL** | see §4 — rig deforms badly under animation |
| **Correctly textured environment** | **FAIL** | intro set is tiled (not atlas) but not re-verified this pass |
| **Functional phone prop** | **PARTIAL** | ring light + cues exist; no modelled handset in the cinematic |

**Run 10 is not complete.** Seven required items are outstanding, four of which are hard blockers (audio,
cast reveals, city establishing shots, rig quality).

## 4. Character quality — the defect is real and now documented

The owner reported a crouched idle and shoulder interpenetration. Both are confirmed, and their causes are
not the ones I previously assumed.

### 4.1 Root cause 1 — wrong idle clip (FIXED)
Every caller asked `has_animation("Idle")`. The rig's clips are UAL-style — `ual_Idle_Loop`,
`ual_Jog_Fwd_Loop`, `ual_Crouch_Idle_Loop`. Nothing ever matched, so nothing was played and the rig kept
whatever pose the importer left selected, which is a crouched combat guard stance.

Fixed with `game/scripts/anim_resolver.gd`: one semantic table (`idle`, `walk`, `run`, `sprint`, `crouch`,
`attack`, `hit`, `death`, `interact`, …), explicit ordered candidates, **refuses to fall back to a T-pose**.
`player_controller.gd`, `npc.gd` and `opening_cinematic.gd` now use it. `ual_Crouch_Idle_Loop` is reserved
for an actual crouch.

### 4.2 Root cause 2 — the playable character is the wrong asset (OPEN)
`gameplay` scenes (`ashfield.tscn`, `mission.tscn`, `district_tour.tscn`) instance **`marcus_animated.glb`**:
a 17-bone rig with **6 clips** (`Idle, Run, Walk, Attack, Hit, Death`) and no skinning detail. The real hero
asset, `marcus_hero.glb`, has **52 bones and 46 clips** and is used only by the cinematic.

`character_check.gd` asserts this honestly and currently **fails**:

```
CHAR FAIL animated_core_clips missing=["walk","run","attack","hit","death","interact"]
```

Swapping gameplay onto the hero rig is required and is the next character task.

### 4.3 Root cause 3 — the 52-bone rig tears under animation (OPEN, attempted, not solved)
Close-range inspection (`character_capture.gd`) at the shoulder:

* **Bind pose is clean** — intact hands, coherent silhouette, no holes.
* **Under `ual_Idle_Loop` the shirt tears open** at the shoulder, jagged holes with bare arm through them.
* The skull attachments (eye sphere, teeth, tongue, hair) smear into metre-long shards.

Attempted repairs, all measured, none successful:

1. Replaced distance-based skinning with MPFB2's **authored** weights → requires a vertex map; without it the
   mesh exploded. Added the mapping via `marcus_sourced_vertex_map.json`, matching by position
   (`19,922 / 21,026` vertices mapped). Glitches reduced but remained.
2. Pinned the 1,104 unmapped attachment vertices rigidly to `Head` (they are rigid skull parts and are not in
   the base.obj index space). Explosion persisted.
3. Changed `parent_set(type="ARMATURE_NAME")` → `type="ARMATURE"`. `ARMATURE_NAME` means "deform with **empty
   groups**" and can discard authored weights. Weights now provably survive (21,026 → 21,026). Explosion
   persisted.
4. Verified from the GLB itself that weights, inverse bind matrices and node transforms are all correct:
   every weight sum is exactly 1.000, 0/52 IBM mismatches, translations constant, scales 1.0.

Python-side skinning of the GLB reports a **mean displacement of 1.44 m across essentially every vertex**
under `ual_Idle_Loop`, i.e. a global transform error in the retarget rather than a local weighting error.

**The known-good asset was restored** (`9545136b…` md5 matches the pre-attempt backup). No regression shipped.
This is recorded as an **open FAIL** with its diagnosis, not papered over.

### 4.4 Remaining character defects and their assigned stages

| defect | assigned stage |
|---|---|
| Gameplay uses the 17-bone / 6-clip rig instead of the 52-bone / 46-clip hero | Run 13 (roadmap: "Marcus and animation") |
| 52-bone rig tears at shoulder under animation | Run 13 |
| Skull attachments smear under animation | Run 13 |
| Cloth/skin interpenetration at hip | Run 13 |
| NPCs and enemies reuse the Marcus mesh as their body | Run 10 cast reveal + Run 13 |
| No other cast members modelled (Nina, Theo, Vane) | Run 10 cast reveal |
