# MISSION SYSTEMS CONTRACT — RESTRICTED

Full canon text is in `canon/CANON_SOURCE.html`; read it there. This file maps each level to
the systems that must exist for it to be playable, so the build order is derived rather than
guessed. A level is `VERIFIED` only when every system in its row exists, is integrated, and its
own test passes.

## Global prerequisites (must exist before L01)

| System | Reason |
|---|---|
| Player controller: walk/jog/sprint, accel, turn, foot contact | every level |
| Third-person camera with obstruction handling | every level |
| Melee combat core: anticipation → hit confirm → recovery, stagger | L01 teaches block/dodge |
| Touch + gamepad action maps over one binding layer | mobile first |
| Phone UI shell: calls, texts, contacts | L01 receives a call and a text |
| Mission state machine (data-driven graph, checkpoints, fail/retry) | all 14 levels |
| World state service: time, weather, heat, faction pressure | L04 adds heat |
| Interior/exterior streaming with real door transitions | L01 apartment interior |
| Save/load with versioned schema | progress must persist from L01 |
| HUD, subtitles, loading, pause, settings | every level |

## Level rows

| ID | District | Must already exist | New this level | Activity woven in |
|---|---|---|---|---|
| L01 | D01 | controller, camera, jab, phone, mission FSM, interiors | block, dodge, foot-chase AI | tow job (A08), burglary tutorial (A01) |
| L02 | D01 | L01 set | melee weapon (W2), 3-hit combo, car theft (V1), vehicle chase | fight club (A07), street race (A03) |
| L03 | D02 | L02 set | knife, grab/throw, light stealth, mini-boss frame | boat run (A11/A14), burglary with codes |
| L04 | D02 | L03 set | pistol (W3), scarce ammo, slippery surface, boss-with-retreat AI, heat (A06) | stakeout (A12), burglary, chop shop (A04) |
| L05 | D03 | L04 set | shotgun, 5-hit combo, hazard volumes, 3-phase boss, call tracing (P2) | drag race (A03), burglary, armored van (A09) |
| L06 | D04 | L05 set | social stealth/infiltration, leverage lookups (P3), vault crack (A16), SMG (W4), flanker AI, sports car (V3) | nightclub (A02) full, poker (A17), race |
| L07 | D05 | L06 set | player choice node with canon-locked outcome, evidence-room stealth, 4-star heat, SWAT, helicopter, takedowns | burglary (judge), rooftop chase (A13), pursuit |
| L08 | D01 | L07 set | fire propagation, civilian rescue objective, flamethrower enemy, armored vest, first aid, rifle pickups | rooftop rescue, burglary, fight club |
| L09 | D06 | L08 set | sniper AI, riot shields, guard dogs, gala social layer, rifle, armored sedan (V4), hill chase | drift race, burglary w/ alarms+dogs, hostage rescue (A15) |
| L10 | D02 | L09 set | three-faction simultaneous combat, faction-targeting, assault rifle (W5), grenades, boat chase | speedboat chase, tailing, timed delivery |
| L11 | D01-CEM | L10 set | night rain, mercenary AI, mentor boss mirroring player moveset, full book access (P4) | stakeout, caretaker burglary |
| L12 | D04 | L11 set | heist plan board (loud/quiet/social) branching one level 3 ways, elite squads, flashbangs, shield walls, crew call-ins | nightclub heist, final race |
| L13 | D05 | L12 set | multi-floor building combat, dynamic cover, hostages, rooftop helicopter, riot captain boss, explosives | vault crack, rooftop, max heat |
| L14 | D06 | L13 set | boss-rush variants, weapon-strip scanner, bare-hand-only finale, ending sequence | penthouse infiltration, duel |

## Hard rules from canon

1. Difficulty rises every level and never eases. Enemy count, health, aggression; ammo scarcer;
   checkpoints further apart; heat faster; bosses gain phases and reuse earlier abilities.
2. Every unlock arrives with a challenge that demands it — the tier gate is a gameplay gate.
3. The loop is: story beat → activity → fight or chase → call or text → unlock → harder level.
4. A cutscene never substitutes for an interactive mechanic. If canon says the player fights out,
   the player fights out.
5. L07's choice is real as a player action but canon-locked in outcome. Both branches execute;
   the canonical branch is what continues.

## Runtime

14 levels × 8–10 min = 130 min minimum, with activities counted inside each level's window.
Activities also exist as optional extras outside missions.
