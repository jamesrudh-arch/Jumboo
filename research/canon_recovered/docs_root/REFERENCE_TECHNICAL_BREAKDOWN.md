# Reference games, taken apart properly

## Picture, frames, motion, staging and technology — what they are actually made of

The existing `LEVERAGE_reference_game_audit.md` covers combat grammar well and says almost nothing
about the things the owner asked for: **how the pictures are made, what frame rates they run at,
how the motion works, and how each stage is actually built.** This document is that half.

Every number below is cited. Where a figure is community measurement rather than developer
statement, it says so. Nothing here is inferred from memory.

---

## 0. The five technical facts that decide everything

Before the games, the five things that determine whether a game can look like this at all.

### 0.1 A GTA V frame is 4,155 draw calls, 1,113 textures and 88 render targets

Adrian Courrèges reverse-engineered the PC DX11 frame and published the pass-by-pass breakdown.
The pipeline is **deferred with MRT** — each draw call writes to up to five render targets at once
(albedo, normal, specular, irradiance, plus stencil), and the final shading is computed afterwards
from those buffers.

**What that means for us.** A deferred pipeline is how you afford a city: lights are evaluated per
*pixel*, and only pixels actually touched by a light cost anything. In a forward renderer every
fragment pays for every light whether it is lit or not. For a wet street at night with forty
sodium lamps, that difference is the entire frame budget.

Two more details from the same study that we should copy outright:

- **Reversed logarithmic Z-buffer.** Floating point has more precision near zero, so storing depth
  *reversed* puts precision far away, where a long draw distance needs it. This is why GTA V can
  render to the horizon without Z-fighting. It costs nothing to adopt.
- **Front-to-back draw order.** Occluded fragments fail the depth test and are discarded before the
  expensive pixel shader runs. Back-to-front is the worst possible order for a heavy shader.

### 0.2 LOD is not an optimisation, it is the artistic technique

From the same study: at distance, a whole district of Los Santos — *Little Seoul* — renders in a
**single draw call** from a low-poly mesh with one diffuse texture. Beyond a certain range, grass
and flowers are never drawn at all. Cars far away are **two headlight quads**, nothing else.

This is the single most important lesson in the document, and it cuts against a naive reading of
"4K, all the detail". Rockstar's cities look expensive because the *near* ten metres are
photographic and everything past forty metres is a painted backdrop with the correct silhouette.
Trying to render full detail to the horizon is how a project dies.

### 0.3 Rockstar limits crowd rendering to about 30 metres — and hides it

A 2025 analysis of GTA VI material found NPC rendering limited to **roughly 30 m from the camera**,
concealed by three tricks: a visual barrier (a building corner, a parked vehicle) blocking the view
down the street; heavy depth-of-field blur making distant figures unreadable; and camera placement
that only ever reveals a narrow corridor.

For reference, the same analysis puts GTA V at roughly **20–30 NPCs at 50–80 m on PS3** and
**30–50 at 80–120 m on PS4**.

**What that means for us.** "A crowded city" does not mean thousands of people. It means **eight
to twelve people inside 30 m, positioned so the street cannot be seen past them**, with fog and
focal falloff doing the rest. This is achievable. Rendering a real crowd is not.

### 0.4 Every game here runs at 30 fps in fidelity mode, and it is a choice

- GTA V on PS3: **720p, 25–30 fps**, heavily variable, with dynamic resolution scaling. On PS5
  Fidelity mode is **native 4K at 30 fps**; Performance RT is **1440p at 60**.
- GTA V's PC recommended spec is **native 1080p at 60 fps**.

30 fps buys roughly double the per-frame budget, which is spent on resolution, shadows and crowd —
the three things a city needs. A 4K 30 fps target and a 1080p 60 fps target are not the same game,
and the owner asked for 4K.

### 0.5 Motion is captured at 60 fps even when the game runs at 30

From mocap pipeline documentation: **60 fps is the standard for locomotion capture**, for blend
quality and foot-contact precision, and **it is strongly recommended for motion matching regardless
of target frame rate** because the matching algorithm benefits from temporal density. 30 fps is
acceptable for a 30 fps game; it is not acceptable as capture rate.

---

## 1. Sifu — the defence-first grammar, and its real numbers

### How the motion is made
Sloclap worked with kung fu teacher **Benjamin Colussi** so the animation is authentic Pak Mei rather
than generic brawling. The result reads as martial arts film, not as game combat — and the studio
put a **slight grain filter** over the whole image to push it toward gritty film stock.

### The actual mechanism
Three defensive verbs, not one:

| Verb | Input | What it does |
|---|---|---|
| Block | hold guard | Absorbs health damage, **builds your own Structure gauge** |
| Parry | tap guard at the moment of impact | Deflects, damages the attacker's Structure, can interrupt a combo |
| Avoid | guard + stick flick (high/low) | Evades unblockables, **slows time briefly** for the counter |

Unblockable attacks are **telegraphed by a glowing red limb**. The parry window is small — community
measurement puts it around **0.2 s (12–20 frames at 60)**, and players consistently describe it as
tighter than Sekiro's. Sekiro's perfect deflect is commonly measured at **13 frames**, its normal
deflect at **23** — and Sekiro's *staple* defence is deliberately generous (up to ~1 s) precisely
because perilous attacks exist to punish over-reliance on it.

**The design lesson, stated exactly:** Sifu has a *staple* defence that is safe but costly
(blocking drains Structure) and a *mastery* defence that is risky but free (parry). It does not have
one button that solves defence. Community advice converges on the same thing — *"don't mash, wait for
an enemy to start, then punish"*.

### Transferable to LEVERAGE
- **Structure as a second health bar** that depletes when you block. It makes turtling a losing
  strategy without adding a timer.
- **Red-limb telegraphs** on unblockables. Cheap to build, decisive to read.
- **Avoid slows time fractionally.** This is the "haptic" feeling the owner keeps asking for — the
  game acknowledging your timing.
- Community-measured **12–20 frame parry** is a defensible target for a mobile game at 30 fps:
  4–10 frames of real input window.

---

## 2. GTA V — how a city is actually assembled

Beyond §0, the structural lessons:

- **Field research.** Rockstar staff took field trips around Southern California and used **Google
  Maps projections of Los Angeles** to lay out the road network. The city is not invented from
  imagination; it is surveyed.
- **RAGE was rebuilt** specifically to raise draw distance, and the world was built knowing the
  hardware.
- **Euphoria** handles animation and **Bullet** handles physics — two separate middleware systems,
  not one engine doing everything.
- **Asset streaming** is the real constraint. The streaming system cannot keep up with aircraft, so
  Rockstar **deliberately reduced plane speed below reality** to hide pop-in.
- **Reflection cubemaps are rendered from the low-poly LOD** — about 30 draw calls per face, scenery
  only, no characters or cars. That is why a car reflects buildings but not other cars.

**The lesson:** every one of these is a compromise made openly, in service of a stable frame. The
city reads as real because the compromises are chosen, not because nothing was compromised.

---

## 3. How stages actually run

### 3.1 The structure every reference shares

Looking at Sifu (5 stages: The Squats, The Club, The Museum, The Tower, The Sanctuary), GTA V's
mission chains and the Arkham lineage:

1. **Teach in safety.** The mechanic is introduced where failure costs nothing.
2. **Test in isolation.** One new enemy type, one new room, the mechanic you just learned.
3. **Combine.** Two mechanics that were individually easy become hard together.
4. **Escalate, then rest.** Every reference puts a quiet beat after a hard one, because a game
   with no valley has no peak.
5. **Reveal.** The stage ends by telling you something you did not know at the start.

Sifu's five stages are a clean example of the same shape at a larger scale: each stage is a
self-contained escalation, and the difficulty curve is carried by **enemy composition**, not by
numbers.

### 3.2 The parry-window numbers as a design tool

A documented fighting-game implementation gives a concrete model worth stealing:

- **Parry window opens 300 ms before an attack connects and closes 100 ms before**, i.e. a 200 ms
  active window positioned late in the attack.
- **Stagger for a parried light: 900 ms. Parried heavy: 600 ms.**
- **Parry animation lasts 800 ms** and auto-parries further hits during it, extending it.

That is a complete, readable grammar: a window, a punish of known length, and a rule for what
happens when you succeed twice.

---

## 4. Motion, engineered

### 4.1 State machines versus motion matching
- **State machine + blend tree** is the standard hand-authored route. A 2D blend tree with
  direction on X and speed on Y interpolates diagonals for free — you do not need diagonal clips.
- **Motion matching** (popularised by Ubisoft 2015, native in Unreal 5.4) replaces the state machine
  with a **nearest-neighbour search** over a frame database, matched against current pose plus a
  predicted trajectory, then hidden behind an inertialisation blend. It handles starts, stops,
  pivots and turns with no explicit transitions.

For a mobile project, **blend trees are the correct choice**: motion matching needs a large database,
tight memory and 60 fps sampling, none of which a phone has to spare.

### 4.2 Root motion versus in-place
Root motion gives **perfect physical grounding** — the character's speed matches the animation's
travel exactly, so feet never slide. The cost is that blending between clips of different travel
speed becomes hard, and the controller must accept root motion.

### 4.3 What this means for our animation data
The library already has the right shape:
- `assets/characters/animations/` — 9 rig sets including **MovementBasic, MovementAdvanced, CombatMelee, CombatRanged, General, Tools**
- `assets/shooterlib/characters/combat/` — characters with **Punch, Shoot_OneHanded, RecieveHit, Death, Idle, Run, Victory**
- `assets/shooterlib/characters/` — a runner with **Walk, Run, Roll, Jump, Punch, RecieveHit, Death**

That covers locomotion, combat, hit reaction and death. It does not cover **sitting, leaning, phone
holding, or conversation idles** — the four things a dialogue-driven crime story needs most.

### 4.4 Faces, concretely
- Every combat character in the new library carries **six separate materials: Skin, Shirt, Pants,
  Belt, Face, Hair.** Different people come from swapping Face, Hair and clothing textures — not
  from new meshes. That is how the owner's "why do you need the faces" question resolves: the faces
  are **materials to download and repaint**, not models to build.
- Reference-grade facial animation (MetaHuman Animator, UCap) uses **52 blend shapes** driven from
  video, with the body and face animated on **separate layers** blended per bone below the neck.
  That is out of scope here, but it is the direction any future upgrade would take.

---

## 5. The frame budget, written down

This is the number that decides whether the game ships. Using the reference data:

| Target | Available per frame | What it buys |
|---|---:|---|
| 4K 30 fps | 33.3 ms | Resolution, shadows, 8–12 close NPCs |
| 4K 60 fps | 16.7 ms | Half of everything above |
| 1080p 60 fps | 16.7 ms | Same time, quarter the pixels — the only route to 60 |

**The honest arithmetic:** the owner asked for 4K. At 4K the target is **30 fps**, and that is what
every reference game in this document does in fidelity mode. Claiming 4K 60 fps on a phone-class GPU
with a populated city would be a lie.

Suggested allocation of the 33.3 ms:

| Pass | Budget | Note |
|---|---:|---|
| Opaque geometry (front-to-back, LOD'd) | 9 ms | 8–12 NPCs inside 30 m, backdrop beyond |
| Shadows (1 cascade tight, 2 loose) | 5 ms | Not 4 full cascades |
| Wet-street reflections (planar, low-res) | 3 ms | GTA V uses a 240×120 planar texture for the ocean |
| Transparent pass + particles | 3 ms | Rain, steam, glass |
| Lighting + post (bloom, tonemap, grade) | 6 ms | |
| UI, phone screen, HUD | 3 ms | |
| Headroom | 4.3 ms | The OOM of frame budgets is stutter |

---

## 6. What we take, and what we refuse

**Take:**
- Reversed-Z depth and front-to-back ordering — free, and they fix long-distance rendering.
- LOD as art direction: photographic at 0–10 m, painted silhouette beyond 30 m.
- Crowd confined to ~30 m with fog, DOF and obstacles doing the culling.
- Parry in a late 200 ms window, with an 800 ms parry animation and a 600–900 ms punish.
- Structure bar as a second health, so defence has a cost.
- Red-limb telegraphs on unblockables.
- Aspect of motion capture at 60 fps even if the game runs at 30.
- Six materials per character, so sixteen people cost one mesh and sixteen textures.

**Refuse:**
- Motion matching. Wrong tool for a phone.
- Full-detail crowds. The references do not do it either.
- 4K 60 fps. Pick one; the owner picked 4K.
- Photoreal faces at MetaHuman standard. 52 blend shapes and video capture is a different project
  with a different budget.

---

## Sources

- GTA V frame breakdown — Adrian Courrèges, *GTA V Graphics Study*, parts 1–3 (2015).
- GTA V development, field research and Google Maps road layout — *Development of Grand Theft Auto V*, Wikipedia.
- GTA V / PS5 resolution and frame targets — GamingBolt, *GTA 5 PS5 Graphics Analysis*.
- Crowd draw distance and its concealment — gta6index, *GTA 6 Console Limitations*, 2025.
- Sifu combat, structure, parry and avoid — Grokipedia *Sifu (video game)*; *Deep Design Dive: Sifu*, Steventus; ScreenRant hands-on; r/SifuGame community frame estimates.
- Sifu grain filter and Colussi collaboration — ScreenRant preview; Grokipedia.
- Sekiro deflect frame data — community measurement, r/SifuGame discussion.
- Parry timings, stagger and animation lengths — For Honor Info Hub, *Attack Recoveries & Chain Links*.
- Motion matching, blend trees, root motion, capture frame rates — mocaponline *Locomotion System Design*; Unity Kinematica documentation; *Animation: Blending, State Machines & IK*.
- Facial animation and blend shapes — mocaponline *Facial Motion Capture*; MetaHuman Animator guide; UCap paper (ACM).
