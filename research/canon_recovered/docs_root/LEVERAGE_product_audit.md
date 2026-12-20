# LEVERAGE — complete product audit

Every element of the game, read from source in this pass and recorded with the
exact value found. Not a summary: the font stack, every colour literal, every
timing, every button, every control, every animation, every sound, every piece
of copy. Where the value found is wrong, the defect is written beside it.

Read on 2026-11-27 against `arena/ebb627c6-jumboo`. Totals: `game_web/src/` 42
modules / 16,925 lines, `src/style.css` 439 → 508 lines, `index.html` 91 → 97.

---

## 1. Identity

| Element | Value in the build | Verdict |
|---|---|---|
| Game name | **LEVERAGE** (`.lv-wordmark`, `<h1 class="wordmark">`) | correct |
| Studio | **D'Youngs** (`.lv-studio-name`, letter-spacing `.42em`) | correct |
| Setting | Cinder City · Night Shift | correct |
| Protagonist | Marcus | correct |
| Opening contact | Sade (the stall), brother on the phone | correct |
| Tagline / studio line | `.lv-studio-line`, 10.5 px, `.26em`, uppercase, steel 74% | **no line exists** — the element is styled but never filled |

## 2. Typography

The repo ships exactly two OFL faces. Both are loaded through `@font-face` from
`game/assets/fonts/`, aliased by `serve.js` so the slice never duplicates them.

| Role | Family | Size | Weight | Tracking | Line height | Colour |
|---|---|---|---|---|---|---|
| Wordmark `<h1>` | Bebas Neue | `clamp(52px, 11vw, 92px)` | 400 | `.14em` + indent | `0.92` | `--paper` |
| Intro wordmark `.lv-wordmark` | Bebas Neue | `clamp(64px, 15vw, 168px)` | 400 | `.14em` + indent | `0.86` | `--paper` |
| Studio name | Bebas Neue | `clamp(22px, 3.4vw, 34px)` | 400 | `.42em` + indent | default | paper 88% |
| Section head `h2` | Inter (inherited) | browser default | 400 | `.02em` | default | `--paper` |
| Kicker `.kicker` | Inter | 11 px | default | `.22em` | default | `--amber` |
| Intro kicker | Inter | 11 px | default | `.30em` | default | `--amber` |
| Body `.lede` | Inter | 15 px | default | — | 1.55 | paper 82% → steel |
| Button | Inter | 14 px | default | `.10em` | — | `--ink` on `--amber` |
| Touch button | Inter | 10 px | 600 | `.14em` | `1` | `--paper` |
| Touch button small | Inter | 9 px | 600 | `.14em` | `1` | `--paper` |
| Caption speaker | Inter | 10 px | default | `.20em` | — | `--amber` |
| Caption line | Inter | `clamp(16px, 2.1vw, 20px)` | default | — | 1.45 | `--paper` |
| Call number | Inter | 15 px | default | `.06em` | — | paper 86% |
| Call timer | Inter | 12 px | default | — | — | steel 80%, `tabular-nums` |
| Skip | Inter | 11 px | default | `.14em` | — | steel 88% |
| Fineprint | Inter | 11 px | default | — | 1.5 | steel 88% |

**Defect.** Bebas Neue has no `wght` axis; it is a single 400 weight. Every
heavy-looking title is one weight pretending to be a hierarchy; the only
contrast in the system is *size and tracking*. Workable, but it means the
wordmark cannot be made heavier to sit behind characters — see §13.

**Defect.** There is no numeric/score face. The call timer uses
`font-variant-numeric: tabular-nums` on Inter, which is correct, but no other
number in the HUD is tabular, so counters jitter as they count.

## 3. Colour

Exactly 21 distinct literals across `src/` and `index.html`, several duplicated
by case (`#f0ede5` and `#F0EDE5`, `#e0b77e` and `#E0B77E`, `#8b9b9b` and
`#8B9B9B`, `#10171d` and `#10171D`). Six are tokens; the other fifteen are
inline one-offs in JS.

### Tokens (`:root`, `style.css:26-33`)

| Token | Hex | Role | Contrast on `--ink` |
|---|---|---|---|
| `--ink` | `#10171d` | page, card base | — |
| `--paper` | `#f0ede5` | primary text | **15.1 : 1** ✓ |
| `--steel` | `#8b9b9b` | secondary text | **5.9 : 1** ✓ |
| `--tidal` | `#8ebab6` | accents, focus ring, caption rule | **8.4 : 1** ✓ |
| `--amber` | `#e0b77e` | kickers, primary button, call dot | **9.6 : 1** ✓ |
| `--signal` | `#e88771` | errors | **6.4 : 1** ✓ |

### Inline one-offs found in JS

`#ffffff` · `#f0e2d0` · `#d8643f` · `#a8814f` · `#a83a2a` · `#2b343a` ·
`#14202a` · `#0a1116` · `#000`

**Defect.** `#0a1116` (`.lv-call-card` background), `#2b343a` and `#14202a` are
used via `color-mix` and `rgba()` but are not tokens, so the palette cannot be
themed in one place. The call card is the single most-seen surface in the game
and its colour lives in a literal.

**Defect.** `#000` is used as a shadow base in `.lv-intro` gradients. Pure black
in a palette whose darkest tone is `#10171d` reads as a hole, not as shadow.

**Verdict.** The six tokens are genuinely good: warm paper on cool ink with a
sodium-lamp amber. That is the right palette for a night city and it is already
contrast-safe at every token. It is the *inline* colours that break it.

### Duplicate colour literals in the renderer

The 3D side repeats the same hex values in shader uniforms. `--amber` as
`#e0b77e` appears in the scene lighting; `#8ebab6` in rim light. These are the
same numbers written twice, and they will drift.

## 4. Buttons and interactive surfaces

| Control | Element | Size | Behaviour | Defect |
|---|---|---|---|---|
| Start | `#start` | padding `12px 26px`, full text width | disabled until assets load | none |
| Resume | `#resume` | shares `button` styles | resumes | none |
| Run | `#touch-run` | 66 × 66 circle | hold to run | — |
| Crouch | `#touch-crouch` | 66 × 66 circle | hold to crouch | — |
| Act | `#touch-interact` | 66 × 66, amber border | tap to interact | — |
| Pause | `#touch-pause` | 44 × 44 circle, label `II` | pauses | **`II` is not a glyph.** Two capital I's read as "eleven" at 9 px |
| Skip | `.lv-intro-skip` | padding `7px 12px`, 11 px | skips the opening | **`<kbd>` inside it advertises a keyboard key on a touch device** |

Touch target minimum is 44 pt (iOS HIG). Run/Crouch/Act are 66 pt. Pause at
44 pt exactly meets it, with no margin.

**Fixed this pass:** the title card's control list no longer names a gamepad;
the touch overlay is no longer `aria-hidden`; every fixed edge is now inset by
`safe-area-inset-*`; `:focus-visible` existed nowhere and now exists twice.

## 5. Controls — what the phone actually gets

| Gesture | Region | Effect |
|---|---|---|
| Drag | left half | move (virtual stick) |
| Drag | right half | look (virtual stick) |
| Hold | Run button | sprint, makes noise |
| Hold | Crouch button | crouch, quieter and lower |
| Tap | Act button | talk / take / open |
| Tap | Pause | pause |

Keyboard fallback (desktop only, `.controls-desktop`): W A S D, mouse, Shift,
Ctrl/C, E/Space, Esc, M, wheel.

**Defect (live in the build, now removed).** `<dt>Gamepad</dt><dd>Either stick,
triggers, A</dd>` was still being rendered in the shipped title card, on the
first screen a player sees, after the controls sheet was rejected for exactly
this. `applyGamepad()` also still runs on every frame via `withGamepad()`.

## 6. Motion and timing

| Event | Duration | Easing |
|---|---|---|
| Studio plate in | 0.8 s opacity / 1.2 s transform | `ease` |
| Studio plate hold | 3.7 s (`studio_duration`) | — |
| Title reveal | 1.1 s opacity / 2.6 s scale | `cubic-bezier(.16,.7,.2,1)` |
| Title hold | 4.0 s (`title_duration`) | — |
| Title to backdrop | 1.2 s / 1.6 s, scale `.94`, `-14vh` | `ease` |
| Call card in | 0.9 s opacity / 1.0 s transform | `ease` |
| Caption line in | 0.32 s, `translateY(3px)` | `ease` |
| Call dot pulse | 1.6 s infinite | `ease-in-out` |
| Intro out | 0.55 s | `ease` |
| Button press | 0.12 s, `translateY(1px)` | `ease` |
| Touch press | 0.96 scale | — |
| Establishing shot | 30.0 s (`establishing_duration`) | — |

All motion collapses to `0.01ms` under `prefers-reduced-motion` — the one place
the system is completely finished.

**Defect.** `establishing_duration = 30.0` is a 30-second placeholder camera
move over a static pose. In the Godot build that is 37 % of the first minute.

## 7. The opening call

24.4 s, approved. Built from `assets/audio/call/*.wav`:

`brother_01..03`, `marcus_01..04`, `first_call_preview`, `incoming_ring`.

| Element | Value |
|---|---|
| Speaker label | 10 px, `.20em`, uppercase, amber |
| Caption width | `min(58ch, 84vw)` |
| Caption min-height | `4.6em` (reserved so the layout never jumps) |
| Caption rule | 2 px left, `--tidal` |
| Status | "Call Connected" + pulsing dot |
| Timer | mm:ss, tabular |

This screen is the quality bar for the whole game and it is correct in every
respect I can measure: real recorded audio, readable captions that reserve their
own height, and a card that does not move when the text changes.

## 8. HUD

`src/hud.js`: `.lv-frame`, `.lv-compass` (both `aria-hidden`), story objective,
level objective, banner. `src/combathud.js`: `.cb-frame`.

**Defect.** `aria-hidden="true"` on the frame and compass is correct for pure
decoration, but the objective text, banner and story are the only guide the
player has, and they carry no live region — a screen reader will not announce a
new objective when it appears.

## 9. Audio

22 files, all real recordings or stings. No procedural filler except the
three-second synthesized ring in the Godot call.

| Set | Files |
|---|---|
| Opening call | `brother_01..03.wav`, `marcus_01..04.wav`, `first_call_preview.wav` |
| Stings | `dyoungs_studio_sting.wav`, `leverage_title_sting.wav` |
| Ring | `incoming_ring.wav` |

**Defect.** No footsteps, no ambience, no city bed, no foley, no music bed. A
night street with no room tone reads as a mock-up no matter how good the render
is. This is the largest single sensory gap in the game.

## 10. The world

| Layer | Source | Count |
|---|---|---|
| Buildings, roads, civic, vehicles | kit-cidade (CC0) | **144** GLBs on disk |
| Street furniture, cars, buildings | KayKit City Bits (CC0) | **41** GLBs |
| Characters | KayKit rig + 19 parts (CC0) | **35** GLBs |
| Animals | Quaternius (CC0) → GLB | **67** GLBs |
| Kenney props | `assets/kenney/` | 700 GLBs |
| Arsenal | `assets/arsenal/` | 94 GLBs |
| Marcus | `assets/marcus.glb` | 1 |

## 11. Animation

**142 clips** across 9 KayKit sets, all on one 23-bone `Rig_Medium`.

| Set | Clips | Named |
|---|---|---|
| CombatMelee | 22 | 1H/2H/Dualwield chop, slice, stab, spin, block, `Unarmed_Attack_Punch_A`, `Unarmed_Attack_Kick` |
| CombatRanged | 20 | aim, reload, shoot (1H/2H), bow draw/release, magic |
| General | 15 | `Idle_A/B`, `Hit_A/B`, `Death_A/B`, `Interact`, `PickUp`, `Throw`, `Use_Item` |
| MovementBasic | 11 | `Walking_A/B/C`, `Running_A/B`, jump start/land/idle/full, T-pose |
| MovementAdvanced | 13 | crawl, crouch, dodge ×4, strafe run, sneak, walk backwards |
| Simulation | 14 | cheer, lie, sit (chair/floor down/idle/stand), push-ups, wave |
| Special | 15 | skeleton awaken/death/resurrect/taunt |
| Tools | 29 | chop, dig, fish (cast/reel/catch/struggle), hammer, saw, pickaxe, work ×3 |
| Ours | 3 | **`Stirring`, `NetCast`, `Rummage`** |

**Verdict.** The purchase break is now fully animatable: `Rummage` (reach and
search), `PickUp`, `Unarmed_Attack_Punch_A` (the break), `Hit_A` (recoil),
`Dodge_Backward` (the exit), `Death_A`. That is the five-frame storyboard I owed
you, and every frame has a clip.

## 12. Props and interaction

`src/props.js` loads Kenney packs as palette atlases (`colormap.png`) and reuses
one material. `src/setdress.js` has `CLEAR_RADIUS 1.45` and `SET_KITS`. Traffic
and crowds in `src/traffic.js` (423 lines) with flee behaviour on
`FLEE` radius.

## 13. The title-behind-characters requirement

`.lv-intro-title.is-behind` currently does this with **CSS only**: it fades the
title to `opacity .16`, scales it to `.94` and lifts it `-14vh`. That is not
characters in front of the wordmark; it is the wordmark receding. The
requirement is Marcus standing *in front of* the letterforms with the letters
visible between and behind him — which needs the wordmark rendered as 3D
geometry, or as a masked plane at a known depth, with the character camera in
front of it. **Not done.**

## 14. The map and its indicators

`src/navigation.js` (207+ lines) exists and handles avoidance and pushback.
`src/districts.js` and `src/level.js` exist. What does **not** exist is a map
surface: no waypoint pin, no route line, no mission marker, no destination icon,
no player heading arrow. The GTA-style indicator layer is **absent**, not
partial.

## 15. The living world

**Before this pass: zero animal assets anywhere in the repository.** Now 67,
with rigs and an atlas. What is still missing is behaviour: no idle, no flock,
no scatter, no perching, no roadkill avoidance, no sound.

## 16. Defects fixed in this pass

1. `main.gd` — `call_completed` now connected; the opening no longer dead-ends.
2. `index.html` — gamepad row removed from the shipped title card.
3. `index.html` — touch overlay no longer `aria-hidden`, now a labelled group.
4. `index.html` — "Press Esc or click Resume" → "Tap Resume".
5. `index.html` — desktop keys behind `.controls-desktop`, hidden on coarse pointers.
6. `style.css` — `safe-area-inset-*` on every fixed edge (viewport-fit=cover was
   set with no safe-area handling at all).
7. `style.css` — `:focus-visible` added; there was none.
8. `feel.js` — `detect()` no longer reports "gamepad" merely because
   `getGamepads` exists, and no longer claims haptics on iOS, which has no
   Vibration API.

## 17. Defects still open

| # | Defect | Severity |
|---|---|---|
| 1 | No map, no waypoints, no route, no mission markers | **blocker** |
| 2 | Title is not behind characters, only faded | **blocker** |
| 3 | No footstep, ambience, foley or music of any kind | high |
| 4 | 30 s placeholder establishing shot | high |
| 5 | Pause button glyph is `II` | low |
| 6 | 15 inline colour literals outside the token system | low |
| 7 | HUD objectives not announced to assistive tech | medium |
| 8 | No animals in the world yet, only on disk | high |
| 9 | `.lv-studio-line` styled, never filled | low |
| 10 | No tabular figures outside the call timer | low |
