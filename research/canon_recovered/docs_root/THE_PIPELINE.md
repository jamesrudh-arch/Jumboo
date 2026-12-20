# THE PIPELINE — canonical, in the order you gave it

**Read this first. Nothing gets built that is not on this page, in this order.**

![What exists](previews/intro/intro-what-exists.png)

You said: don't start building anywhere, build in parts — intro, then menu, music, sfx,
sounds, vibration, controls, feeling, buttons, colours, graphics 4K 10/10, then the
warehouse with interior and exterior, then the street with lights, pedestrians, cars,
conversations, all the way to the end of the game, skipping nothing.

This document is that order, reconciled against the canon that actually existed. Every
stage says what is planned, what is built, and what is blocking it.

---

## First: two corrections, including one to myself

**Correction 1 — I did not invent Ruth.** She is real canon: **Ruth Vale, Marcus's mother,
runs a food counter.** Her scene is real too:

> **RUTH:** Are you leaving now?
> **MARCUS:** I don't know.
> **RUTH:** That's the first honest answer you've given me in weeks.

But it is **the last scene of the game — M11 "The Cost"**, at the family counter, and
Marcus's phone vibrates as the camera holds. It is a deliberate bookend of the opening
phone call. I put it in the intro. It belongs at the end.

**Correction 2 — what I said last turn went too far.** I told you I had fabricated a scene
that "never existed". In fact I took three real fragments — Ruth, the counter, that line —
and moved them from the end of the game to the beginning. The invention was the
*placement*, the kitchen, the two cups, and the claim that it was a 24.5-second intro. The
people and the line are yours and always were.

**Correction 3 — the canon was never lost.** It was in git the whole time. I have restored
eighteen documents to `docs/canon/`. `WHOLE_GAME_AUDIT.md` is a complete 23,000-word
inventory of every element in the game with an honest state for each. I should have read it
before writing a single line of my own.

---

## The canon, in one table

| Thing | Canon |
|---|---|
| Game | **LEVERAGE**, in **Cinder City**, a port metropolis |
| Lead | **Marcus Vale**, mechanic |
| Opening, fixed order | D'Youngs studio mark → LEVERAGE title → ~30 s cinematic → **automatic voiced phone call with visible pickup** → warehouse → city |
| Phone call | 24.36 s, approved, sample-accurate, seven lines. Marcus and his brother **Eli Vale** (unnamed in the audio, deliberately) |
| Story | 6 acts, **11 missions**, M01 Last Call → M11 The Cost |
| Cast | **16 people**. 1 has a body. 1 has a voice |
| Districts | **6**: Hearthline, Glassward, Violet Mile, Foundry Reach, Low Cross, Breakwater |
| Combat | 5 disciplines, 7 archetypes, 3 bosses, numbers already simulated |
| Palette | Ink `#10171D` · Paper `#F0EDE5` · Steel `#8B9B9B` · Tidal `#8EBAB6` · Amber `#E0B77E` · Signal `#E88771` |
| Type | Bebas Neue + Inter, both licensed |
| Target | **4K, 3840 × 2160**, photographic, not stylised |
| Feel | Shake, haptics, hitstop, decals — all separately tunable for accessibility |

---

## The pipeline, stage by stage

Marks: **BUILT** · **PART** · **MISSING** · **BLOCKED**

### A. Identity — one screen, closed

| # | Stage | State | Note |
|---|---|---|---|
| A1 | LEVERAGE wordmark, 4 lockups | **BUILT** | 8 letters + fulcrum + strap, 7.45 : 1 horizontal |
| A2 | V/fulcrum icon, 2 monograms | **BUILT** | both hold at **16 px** |
| A3 | D'Youngs studio mark, 3D, own sting | **MISSING** | must be rebuilt — was in the old tree |

**Closed.** Do not revisit unless you ask.

### B. The intro — 24.5 s to first playable frame

| # | Beat | State | Blocking |
|---|---|---|---|
| B1 | D'Youngs ident | MISSING | art + sting |
| B2 | LEVERAGE title, 4 s camera/light pass | PART | wordmark built; the pass is not |
| B3 | Cast standing behind the wordmark | MISSING | **needs more than one body** |
| B4 | Warehouse cinematic | BLOCKED | the warehouse does not exist — that is stage E |
| B5 | Phone rings, auto-answers, no tap | PART | approved design rendered; no motion |
| B6 | **Visible pickup** | BLOCKED | **hand weights torn — measured, below** |
| B7 | 24.36 s dialogue, phone to ear | PART | audio approved; no lip sync (no face rig at all) |
| B8 | Handoff to playable | MISSING | no transition exists |

**The blocker, measured.** At curl 1.0 the hand mesh stretches 3.43× and 0.86% of edges
tear. The Grab3D auto-rig has bad finger weights. Until that is repainted, B6 cannot be
shot and neither can B7.

### C. Menu, music, sound, vibration, controls, feel, buttons, colour

This is the layer you named, and canon has already specified most of it:

| # | Item | Canon specification | State |
|---|---|---|---|
| C1 | Menu | not yet specified beyond the idents — **needs writing** | MISSING |
| C2 | Music | generated is the licence-safe default; FMA CC-BY per-track is the alternative | MISSING |
| C3 | SFX | 109 clips exist: footsteps per surface, doors, impacts, UI | **PART** |
| C4 | Vibration | weapon-table driven: launcher 1.0, silenced pistol 0.20, **drops to zero past 30 m** | designed, MISSING |
| C5 | Controls | **X punch, Y heavy, A kick, B dodge**; B contextual outside combat; single pointer owner; movement + camera simultaneous | designed, MISSING |
| C6 | Feel | trauma-squared shake, roll ≤ 3°, hitstop 40–80 ms longest-wins, 64 decals | designed, MISSING |
| C7 | Buttons | touch only, no pad glyphs, safe areas, **scalable** targets | MISSING |
| C8 | Colour | the six-colour palette, contrast-verified 15.44 → 7.00 : 1 | **BUILT** (brand) |
| C9 | Graphics 4K | **3840 × 2160**. The old build was 860 × 1864 — 21× short | MISSING |

### D. Marcus — the body everything hangs on

| # | Item | State |
|---|---|---|
| D1 | Body, 167,662 v, 54 bones, 2K PBR | **BUILT** (`marcus_rigged.glb`) |
| D2 | Hair groomed | BUILT |
| D3 | **Finger weights** | **BROKEN** — tears above 0.45 curl |
| D4 | Face rig — jaw, brows, eyelids | **MISSING.** He has no face bones or shape keys |
| D5 | Voice | 4 approved WAVs only |

**D3 and D4 block the entire intro.** There is no lip sync because there is nothing to
drive. This is the true root blocker of stage B.

### E. The warehouse — the intro's location

| Item | State |
|---|---|
| One approved frame (`cinematic_shot_study`) | **PART** — recoverable from git |
| Interior shell, frame, lamps, dressing | **PART** — `game/warehouse_interior.gd`, built to this doc; design target, not measured |
| The desk the call happens at | **PART** — `game/warehouse_scene.gd`; slab from the call model, legs and light from the warehouse |
| Exterior, approach, the shutter as a shot | MISSING |
| The B4 cinematic itself | MISSING — the interior exists, the story beat does not |

The interior is dressed to the palette and the district, not to a measured asset: 26 ×
14 × 7.5 m shed, steel portal frame, sodium work lamps, wet concrete, rack aisles on the
west side, a cold rim from the loading end. `docs/previews/warehouse/` holds the engine
frames. Treat every dimension here as a stated target.

### F. The city — six districts

| District | Character | State |
|---|---|---|
| Hearthline | residential, **elevated rail**, Marcus's shop and family home | MISSING |
| Glassward | bank concourse, corporate atrium | MISSING |
| Violet Mile | venues, neon, queues, bass bleed | MISSING |
| Foundry Reach | repair yards, power distribution | MISSING |
| Low Cross | contested market | MISSING |
| Breakwater | container lanes, cranes, customs, ferry | MISSING |

City layout survives in history as data (`city.js`, 694 lines): 300 × 250 m, 7 roads, 3
water bodies, 15 blocks, 3 bridges, a protected 28 × 66 m mission lane, lamps every 22 m,
trees every 9 m.

### G. The living layer

Pedestrians (one body, six tints — fails the variety test) · crowds and queueing · police
patrols · **trains** · cabs, hail and fare · **enter and steal cars** · strays · wildlife
(20 species, none placed) · **conversations between characters**.

### H. The sixteen characters

One has a body. One has a voice. Fifteen are a name and a motive.
MakeHuman is **AGPL3** and excluded; MB-Lab lacks a grant; nothing else reachable is a
clothed rigged CC0 human. **This is the single largest gap in the game.**

### I. The eleven missions and the systems

M01 Last Call → M11 The Cost, plus the Leverage/evidence model, knowledge propagation
(sender, recipient, trigger — no offscreen omniscience), the two Chapter One branches, save,
police, driving, pacing, accessibility. **None of the eleven exists as a playable scene.**

---

## The order I will build in, and why it differs from the list

You gave a linear order. Two of its stages cannot execute linearly, and pretending otherwise
would waste months:

1. **The warehouse cannot precede the intro** — the intro is *in* the warehouse. It has to
   exist first, or B1–B8 are shot against nothing.
2. **The menu and HUD cannot properly precede the game systems** — the buttons, safe areas
   and controls are judged on a real device running real gameplay. Building them first
   means rebuilding them.

So the honest sequence is:

| Order | Stage | Why here |
|---|---|---|
| **1** | **Marcus's hands and face** (D3, D4) | Every intro frame and every mission needs them. Currently broken or absent |
| **2** | Intro B1–B3, B5, B7 (not B4/B6 yet) | the parts not blocked |
| **3** | Warehouse (E) | unblocks B4 and B6 |
| **4** | Intro completes end to end | |
| **5** | Menu + the whole C layer, on a real device | now there is something to run |
| **6** | One district (Hearthline) to the 4K bar | proves the city standard |
| **7** | The living layer, M01 playable | the vertical slice |
| **8** | Remaining districts, missions, cast | scaled from proven systems |

Stages 1–2 start now. Stage 3 needs your decision on the warehouse's look.

---

## The five decisions — answered, see `docs/DECISIONS.md`

| # | Decision | Answer |
|---|---|---|
| 1 | Engine | **Godot.** Web build retired. Project restored to `game/` |
| 2 | Voice | **Actors where possible, TTS + subtitles otherwise.** Subtitles for every line, always |
| 3 | Devices | **iPhone and Android.** Metal and Vulkan, two safe areas, thermal is a system |
| 4 | Resolution | **Recommended: true-4K assets, 1440p internal with a 1080p floor, temporal upscale, 4K for cinematics** |
| 5 | Story canon | **Canon is canon, but the story is only ~a third written** — `docs/THE_STORY_STATE.md` |

Nothing remains blocking stage 1.

---

## What I got wrong, recorded so it does not repeat

1. I wrote a spec for a scene I had not checked, and put the game's last scene in the intro.
2. I told you the canon was lost when it was in git.
3. I then overcorrected and told you I had invented a character who is real.
4. I built a street before reading the document that says exactly what the city needs.
5. The hair pass silently stripped Marcus's skin weights and I did not notice for two
   passes.

The rule that stops 1–4: **read `docs/canon/` before writing, and quote the canon rather
than paraphrasing it.**
