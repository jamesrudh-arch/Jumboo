# Traceability: 66 production runs → 48 campaign missions

**Control date:** 2026-11-27 UTC

**Authority:** R1.6 production roadmap in `production/governance/LEVERAGE_CINDER_CITY_R1.6_COMPLETE_ASSET_FIRST_PRODUCTION_DIRECTIVE.html` and the 48 dossiers in `game/data/missions.json`. This map explains how production loops support the campaign; it does not replace either source or redefine story canon.

## How to read the crosswalk

- The 66 runs are **production loops**, not a compressed 66-slot campaign and not one run per mission. They cover governance, tool/pipeline, systems, six district builds, campaign integration, and device/release gates.
- Runs 18–59 are six seven-run district cycles. In each cycle, district runs 1–3 build the shared world/building/population foundations; run 4 authors and integrates the first four dossier missions; run 5 authors and integrates the second four; runs 6–7 polish/regress and conduct owner review. Each dossier mission still needs its own implementation and acceptance evidence inside its assigned mission-production run. Bundling them into one generic scene does not satisfy the map.
- Six-district mission ranges follow the exact dossier locations: Ashfield M01–08; Harbor Row M09–16; Neon Mile M17–24; Hollows M25–32; Foundry M33–40; Crown Square M41–48. R1.6 places Interludes I2–I6 in their matching district blocks. Canon places I1 after M08; the original 66-run table does not name its build loop, so a separately tracked extension is reserved below rather than silently squeezing it into a district mission run.
- A run can be subdivided or the baseline expanded when actual content, quality, or engineering needs it. No run count is a quality ceiling. Mission, interlude, system, device, and release gates remain independent.

## Run-to-scope index (all 66 baseline IDs)

| Run(s) | Baseline production scope | Mission / interlude traceability | State |
|---|---|---|---|
| 01 | Gate 0: repository baseline and authorized worktree verification | Prerequisite for all 48 missions; not a mission slot | Historical baseline; re-verify per session |
| 02–03 | Gate 1: Godot/Blender toolchain, source/editable files, import/runtime, owner Xogot check | Pipeline supports all mission environments and assets | Gate evidence tracked separately; Xogot remains unverified |
| 04–06 | Gate 2: requirement ledger, asset/source/license register, imported candidate tests and research | Cross-cutting provenance and mission requirement traceability | Ongoing; do not infer approval from inventory presence |
| 07–10 | Gate 3: pipeline spike for character, street block, vehicle, interior, mission interaction and profiling | Shared pipeline proof before district-scale mission production | Not a playable campaign segment |
| 11–17 | Gate 4: player/input/camera/movement, combat/stealth, Leverage Strikes, phone, Ledger, evidence, save, UI, audio | Shared systems consumed by every mission; M01–M48 remain separately authored | Systems remain independently gated |
| 18 | Ashfield district run 1: world, terrain, roads, infrastructure, connected layout, landmarks | M01–08 share Ashfield world | District foundation |
| 19 | Ashfield district run 2: buildings, businesses, interiors, functional doors | M01–08 locations; current M03 tenement asset/source work is evidence in `production/runs/run19/` | Building/content loop; not mission acceptance |
| 20 | Ashfield district run 3: population, traffic, vehicles and public systems | Shared Ashfield cast/routines and world services for M01–08 | Separate from authored mission completion |
| 21 | Ashfield district run 4: first half of district missions | **M01 The Empty Room; M02 The Collection Route; M03 A Name in the Wall; M04 No Safe Address** | Each mission has its own dossier-level implementation and gates |
| 22 | Ashfield district run 5: second half, boss and permanent consequence | **M05 The Man Who Counts; M06 Knuckles' Arithmetic; M07 A Debt of Blood; M08 The First Ledger** | Each mission has its own dossier-level implementation and gates |
| 23 | Ashfield district run 6: polish, profiling and regression | Regress M01–08 and shared Ashfield systems | Not a substitute for mission playthroughs |
| 24 | Ashfield district run 7: owner review, defects and fixes | Owner acceptance across M01–08 and Ashfield | Review/sign-off still required |
| 25 | Harbor Row district run 1: world, terrain, roads, infrastructure, layout, landmarks | M09–16 share Harbor Row world | District foundation |
| 26 | Harbor Row district run 2: buildings, businesses, interiors, functional doors | M09–16 locations | District build |
| 27 | Harbor Row district run 3: population, traffic, vehicles, boats and public systems | M09–16; water/port life and boats | District build |
| 28 | Harbor Row district run 4: first half of district missions | **M09 Low Water Mark; M10 Manifest of Names; M11 The Night Shift; M12 Cargo Without a Number** | M10 cast reveal remains a required independent story gate |
| 29 | Harbor Row district run 5: second half, boss and permanent consequence | **M13 The Passenger List; M14 Anchor's Toll; M15 The Moving Warehouse; M16 The Dockmaster's Due** | Each mission retains its own state/consequence tests |
| 30 | Harbor Row district run 6: polish, profiling and regression | Regress M09–16 and water/harbor systems | Independent gate |
| 31 | Harbor Row district run 7: owner review, defects and fixes | Owner acceptance across M09–16 and Harbor Row | Independent gate |
| 32 | Neon Mile district run 1: world, streets, infrastructure, connected layout, landmarks | M17–24 share Neon Mile world | District foundation |
| 33 | Neon Mile district run 2: buildings, businesses, venues, interiors, doors | M17–24 locations | District build |
| 34 | Neon Mile district run 3: population, traffic, venues and public systems | M17–24; night activity and social systems | District build |
| 35 | Neon Mile district run 4: first half of district missions | **M17 House Lights; M18 The Velvet Queue; M19 Names on the Guest List; M20 A Beautiful Lie** | Separate authored mission loops |
| 36 | Neon Mile district run 5: second half and consequences | **M21 The Quiet Auction; M22 The Cost of Applause; M23 Switchboard; M24 The Last Table** | Separate authored mission loops |
| 37 | Neon Mile district run 6: polish, profiling and regression | Regress M17–24, venue lighting/audio and social systems | Independent gate |
| 38 | Neon Mile district run 7: owner review, defects and fixes | Owner acceptance across M17–24 and Neon Mile | Independent gate |
| 39 | Hollows district run 1: world, civic layout, infrastructure, connections, landmarks | M25–32 share Hollows | District foundation |
| 40 | Hollows district run 2: civic buildings, services, interiors, functional doors | M25–32 locations | District build |
| 41 | Hollows district run 3: population, public services, police and surveillance | M25–32; crowd and civic systems | District build |
| 42 | Hollows district run 4: first half of district missions | **M25 Public Record; M26 The Witness Room; M27 A Lawful Threat; M28 Blue Copy** | Separate authored mission loops |
| 43 | Hollows district run 5: second half and consequences | **M29 The Search Pattern; M30 The Unmarked Unit; M31 The People Who Sign; M32 The Commissioner's Seal** | Separate authored mission loops |
| 44 | Hollows district run 6: polish, profiling and regression | Regress M25–32, police/surveillance/crowd | Independent gate |
| 45 | Hollows district run 7: owner review, defects and fixes | Owner acceptance across M25–32 and Hollows | Independent gate |
| 46 | Foundry district run 1: industrial world, infrastructure, hazards and connections | M33–40 share Foundry | District foundation |
| 47 | Foundry district run 2: plants, industrial interiors, service doors and power | M33–40 locations | District build |
| 48 | Foundry district run 3: workers, security, industrial public systems | M33–40; hazard/security behaviors | District build |
| 49 | Foundry district run 4: first half of district missions | **M33 Heat Signature; M34 Shift Change; M35 The Night Furnace; M36 Pressure Test** | Separate authored mission loops |
| 50 | Foundry district run 5: second half, boss and permanent consequence | **M37 A Familiar Voice; M38 Switch; M39 False Exit; M40 The Cost of Truth** | M38 betrayal, lying HUD and permanent consequences are mandatory sub-gates |
| 51 | Foundry district run 6: polish, profiling and regression | Regress M33–40 and all M38 state/HUD branches | M38 regression does not replace full mission acceptance |
| 52 | Foundry district run 7: owner review, defects and fixes | Owner acceptance across M33–40 and Foundry | Independent gate |
| 53 | Crown Square district run 1: civic/tower world, connected layout and landmarks | M41–48 share Crown Square | District foundation |
| 54 | Crown Square district run 2: tower, archive and civic interiors/doors | M41–48 locations | District build |
| 55 | Crown Square district run 3: population, security and public systems | M41–48; evidence/security and endgame support | District build |
| 56 | Crown Square district run 4: first half of district missions | **M41 Glass District; M42 The Quiet Floor; M43 Terms of Entry; M44 The Other Ledger** | Separate authored mission loops |
| 57 | Crown Square district run 5: second half, boss/finale and consequences | **M45 The Witness Protocol; M46 The Truth About Theo; M47 The Open Account; M48 Vane's Last Offer** | M46 truth, M48 finale and four ending branches are mandatory sub-gates |
| 58 | Crown Square district run 6: polish, profiling and regression | Regress M41–48, M46/M48 and all four endings | Independent gate |
| 59 | Crown Square district run 7: owner review, defects and fixes | Owner acceptance across M41–48, Crown Square and endings | Independent gate |
| 60–62 | Gate 11: full campaign integration | Continuous M01–48 saves/choices/consequences, six interludes, replays and branch regression | Does not replace any individual mission gate |
| 63–66 | Gate 12: device acceptance, regression and release | All 48 missions, six interludes, four endings, iPhone 16 and iPhone 13 mini evidence, release path | Requires genuine device and release proof |

## Interlude crosswalk

| Interlude | Canon placement | Production trace |
|---|---|---|
| I1 “The Kitchen Light” | After M08, Ashfield | Not explicitly named in the original 66-run table. **R67 is reserved as an explicit extension** for its standalone playable production; its continuity is also included in R60–62 integration. This prevents losing it inside a district mission batch. |
| I2 “Tide Table” | After M16, Harbor Row | R25–31 Harbor Row block (explicit in R1.6); standalone authored work plus district integration. |
| I3 “After the Applause” | After M24, Neon Mile | R32–38 Neon Mile block (explicit in R1.6); standalone authored work plus district integration. |
| I4 “Public Record” | After M32, Hollows | R39–45 Hollows block (explicit in R1.6); standalone authored work plus district integration. |
| I5 “Dead Air” | After M40, Foundry | R46–52 Foundry block (explicit in R1.6); standalone authored work plus district integration. |
| I6 “The Quiet Room” | After M46, Crown Square | R53–59 Crown Square block (explicit in R1.6); standalone authored work plus district integration. |

## Current evidence overlay (not a completion claim)

As of 2026-11-27, M03 has headless scripted integration evidence in `production/runs/run19/M03_STATUS.md`. That makes selected M03 controller/campaign gates **FUNCTIONALLY VERIFIED in the harness only**. M03 has not passed human rendered-game review, Xogot, iPhone, numeric rent-economy payment, or full mission acceptance. Do not mark Run 19, Run 21, Ashfield, M03, any other mission, or the 66-run program complete from the evidence attached to that one scripted harness.
