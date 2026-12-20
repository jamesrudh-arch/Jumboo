# LEVERAGE — Advanced Systems Research

Companion to `LEVERAGE_reference_game_audit.md`. That document established *what* the reference
games do. This one is the engineering layer: the actual architectures, the measured numbers, and
the specific decisions they force in **our** stack.

Our stack is the constraint that makes most of this hard, so it comes first.

---

## 0. The constraint that dictates everything else

The build is on **Xogot, a Godot 4.4-based iPhone/iPad editor** (`game/README.md`), using GDScript
with no compiled extensions. That single fact invalidates a large fraction of the techniques the
reference games use, and it has to be faced before anything is designed.

### What the Mobile renderer actually gives us

| Feature | Forward+ | **Mobile (ours)** | Compatibility |
| --- | --- | --- | --- |
| Omni/spot lights | 512 per cluster | **8 per mesh, 256 per view** | 8 per mesh |
| Directional lights | 4 | 1 | 1 |
| SDFGI / VoxelGI / SSIL | Yes | **No** | No |
| Volumetric fog, FogVolume | Yes | **No** | No |
| SSAO | Yes | **No** | 4.6+ |
| SSR | Yes | **No** | No |
| TAA / FSR2 | Yes | **No** | No |
| PCSS soft shadows (directional) | Yes | **No** | No |
| Colour precision | RGBA16F | **RGB10A2** | RGBA8 |
| Decals, DOF, glow, HDR output, VRS | Yes | **Yes** | mostly no |

Sources: Godot 4.4 renderers documentation; Slicker's renderer comparison.

This kills four default instincts at once:

1. **No SDFGI.** The city cannot be lit by a global-illumination solve. Ambient has to be authored
   — baked, or faked with a hemispheric gradient and cheap probes.
2. **No volumetric fog.** "Wet night air with light shafts" cannot be a fog volume. It has to be
   billboards, cheap depth fog, and additive quads.
3. **No SSAO.** Contact darkening between a crate and the road has to be **baked into vertex
   colours or a lightmap**. This is a content-pipeline decision, not a runtime one, and it is the
   single biggest reason mobile games look "flat" when they are ported from desktop.
4. **8 lights per mesh, 256 per view.** A street of sodium lamps cannot be 40 real OmniLights. It
   has to be a *light manager* that binds the nearest N per object, or a fake: emissive geometry
   plus a decal-like light pool on the ground.

### The 1 ms animation budget

A production figure worth taking seriously: modern productions budget **~1 ms of CPU for all
animation in a scene**. On a phone that is more like 0.5 ms. This is why we cannot motion-match
200 NPCs, and it is why the crowd has to be instanced with shared animation, not individually
animated skeletons.

### And the thing the engine does not give us

Godot has **no packaged motion-matching**, no packaged inertialization, no packaged crowd-token
system. Every advanced technique below is one we build or we do not have. That is the actual work
ahead, and it is why the previous plan (add features to a build that had nowhere to hand off to)
was wrong.

---

## 1. Lighting: the timecycle, and why it is the answer

GTA V does not have "a night setting". It has a **lookup table**.

### How it actually works

- Per weather type, a block of several hundred parameters.
- Each parameter carries **13 values**, one per time-of-day sample, with the last repeating the
  first so the day wraps. `w_clear.xml` alone holds **10,998 floats**.
- Two **regions**: GLOBAL and URBAN. URBAN is blended over GLOBAL by a strength value; at full
  strength the game takes URBAN alone.
- The renderer interpolates between the two nearest keyframes every frame — which is why the sky
  slides rather than snaps.
- On top of the base table sit **timecycle modifiers**: short override lists applied by boxes in
  the map. One shipped DLC file contains **3,043 modifiers and 78,389 parameter entries**. A
  modifier sets a handful of values and leaves the rest, which is why underwater looks right at
  noon *and* at midnight.
- The urban boxes fade out over **750 m**, and heights are counted three times.
- Each field resolves by its own mode: interpolate, interpolate-by-multiplier, clamp, max, none.
- Colour is stored as separate `_r`, `_g`, `_b` parameters. (The most common modding bug is
  changing red alone and getting pink.)
- Night lighting specifically lives in `light_artifical_ext_down` / `_up`.

### Our version

We cannot afford 13 keyframes × 400 parameters authored by hand. But the **structure** is exactly
right for us and it is cheap:

```
night_cycle.tres   (a Resource, authored once)
  hour -> {                      # 24 rows, not 13
    ambient_colour, ambient_energy,
    key_colour,    key_energy,   # the one directional light
    sky_top, sky_bottom, fog_colour, fog_density,
    lamp_intensity, lamp_colour,
    wetness,                     # drives road roughness + reflection
    exposure, grade_lift, grade_gamma, grade_gain
  }
zones.tres
  [{ box, strength, hours, overrides }]   # a warehouse interior, a lit shopfront,
                                          # the harbour edge, the police forecourt
```

Two dimensions, exactly like GTA: **time** (interpolate between hours) and **space** (blend zone
strengths by distance, fade at the edges). Our solver is one function, called when the camera
crosses a cell boundary or the hour ticks, not every frame.

This is the difference between "our street is dark" and "our street has a *look*". And because it
is data, we can iterate the look without recompiling anything — which on a phone editor is the
difference between a 2-second change and a 20-minute one.

### The mobile lighting rig that replaces SDFGI

Since 8 lights per mesh and no SSAO:

- **One directional light** (moon / skyglow). It is the only light that can cast shadows badly
  enough to matter, so spend the shadow budget here.
- **Baked ambient**: a hemispheric gradient in `Environment` (sky colour from above, road bounce
  from below). Cheap and instantly better than flat grey.
- **Baked contact occlusion** into vertex colours on every prop that sits on the ground. A crate
  with a dark band at its base reads as *sitting on* the road. Without it, everything floats.
- **Emission as light**: shop signs, lamp heads, car tail-lights. On mobile, emission is nearly
  free and it *is* the night look.
- **Fake pools**: a single additive quad with a soft radial texture under each lamp, plus a
  roughness shift in the road material. Two draw calls per lamp beats a real light by a mile.
- **A light manager**: every frame, for each nearby mesh-bearing cluster, bind the 8 nearest
  lamps. One script, and the street stays lit without blowing the 256-per-view cap.

---

## 2. Animation: motion matching is out, inertialization is in

### What motion matching costs

The real numbers, from the implementations:

- **Runtime cost is not the problem.** Literature puts a search at **~0.2 ms in a 50-minute
  database**. That is affordable for *one* character.
- **Feature vector**: a working implementation used **60 floats** — 6 future-trajectory samples
  (position + forward, over 1.2 s) plus left/right foot position and velocity plus left/right hand
  position and velocity. Searched **3× per second**. A "good enough" variant drops the hands
  entirely and uses feet + root trajectory only.
- **The cost function is a weighted L1/L2 sum** over trajectory position, trajectory direction,
  foot position, foot velocity, (optionally hand position/velocity).
- **Foot notes:** For Honor's team used **about 10 factors** and explicitly did *not* require exact
  foot phase matching, because turn-in-place has feet shuffling constantly — so for those clips the
  feet are ignored.
- **Data kills it for us:** half a gigabyte of matching database for one rich character is normal.
  Learned motion matching compresses that to **~17 MB of network weights** — but that is a neural
  net in the runtime, and we are on GDScript with no compute shaders.
- **Ubisoft's own stated goal is the important line:** *"The goal is not to be as responsive as
  possible, the goal is to be as predictable as possible."* They accept roughly **a one-metre delay
  between stop and start acceleration** because consistency of control matters more than latency.

**Decision: no motion matching.** Not because it is bad, but because the data and the runtime are
the wrong shape for a GDScript phone build. We take the *lessons*: predictable over responsive;
trajectory drives the animation, not the reverse; and do not time-scale clips more than **+10% /
−20%** (For Honor's rule) — slide the character and fix the feet with IK instead.

### What we do take: inertialization

This one is cheap, correct, and transforms how switching feels. The measured comparison is
decisive:

| Method | Error from new clip | Peak accel | **Speed jump at switch** | Overshoot | Clips evaluated |
| --- | --- | --- | --- | --- | --- |
| Crossfade, linear | 13.76° | 2.03× | **123°/s** | 2.64° | 2 |
| Crossfade, smoothstep | 14.49° | 0.97× | **37°/s** | 2.52° | 2 |
| **Inertialization, quintic** | 14.49° | 2.03× | **0°/s** | 0.03° | **1** |
| Inertialization, spring | 12.19° | 2.21× | 0°/s | 0.20° | 1 |
| Dead blending, adaptive | 15.76° | 0.92× | 0°/s | 2.18° | 1 |

And under interruption — six switches with 0.3 s blends:

| Six switches, 0.3 s blends | Peak accel | Clips running |
| --- | --- | --- |
| Crossfade stack | 1.48–1.54× | **up to 7** |
| Inertialization, quintic | 3.70–4.20× | **1** |
| Dead blending, adaptive | **1.00–1.10×** | 1 |

The mechanism, in six lines of arithmetic we can write in GDScript:

```
on switch:
    x0 = (lastShown + velocity * dt) - newPose          # offset, carried one frame
    v0 = velocity along x0
every frame:
    shown = newPose + offset(t)                          # offset decays to zero
    decay offset with a critically damped spring (half-life per switch kind)
```

The spring version, exactly solved so it is stable at any frame rate:

```gdscript
# halflife in seconds; smaller is faster
func decay(offset: Vector3, offset_vel: Vector3, halflife: float, dt: float) -> Array:
    var rate := (4.0 * ln(2.0)) / (halflife + 1e-5) / 2.0
    var linear := offset_vel + offset * rate
    var e := exp(-rate * dt)
    return [e * (offset + linear * dt), e * (offset_vel - linear * rate * dt)]
```

**Which to use, per the evidence:**

- **Inertialization** for attacks, dodges, quick turns — it shows the new animation a frame sooner.
- **Dead blending** for anything that switches often (crowd NPCs) — it degrades most gracefully
  under interruption, 1.00–1.10× peak acceleration versus 3.70× for quintic under stacking.
- **Crossfade** only where two poses must genuinely run together (sync markers). Its 37–123°/s
  velocity jump at the switch is exactly the "floaty" people complain about.

Godot note: `AnimationTree` gives us crossfade natively. Inertialization has to be a **script on
top of `Skeleton3D`**: sample the new clip's pose, hold the offset per bone, decay it, and write
`set_bone_global_pose_override()` every frame. That is a real system, but it is ~150 lines, and it
buys us the single biggest visual-quality jump available without new assets.

---

## 3. Streaming: what an open world costs, and what we can afford

The numbers that matter, from UE's world partition and the generic streaming literature:

| Parameter | Starting point |
| --- | --- |
| Cell size | **128 m dense city**, 256 m mixed, 512 m sparse |
| Loading range | ≥ **2× cell size** on foot; **3–4×** for vehicles/flight |
| Hysteresis | unload radius **1.2–1.5×** load radius, or ≥ 2 s unload delay |
| Streaming frame budget | **1–5 ms/frame** at 60 fps |
| Per-cell actor count | **hundreds, instanced**. ~500 raw actors = visible hitch |
| Max cells loading per frame | 2 |
| Max actors spawned per frame | 10 |
| HLOD L0 (mid) | merged meshes, simplified materials, 2–4× cell size, 4–8× range |
| HLOD L1 (far) | **10–20% of original triangles**, one atlas per cluster |
| HLOD L2 (skyline) | impostor billboards, landmarks and large structures only |

And the detail that decides whether the city loads smoothly or hitches:

> A cell brings **14 ms of activation work**. All-at-once lands that on one frame and punches
> through 16.7 ms. Time-sliced, the same work is metered out under a per-frame budget and the cell
> goes live a few frames later with no hitch.

**Budget model for Cinder City** (walking and short sprints, phone):

- Cell **96 m** (denser than the table's 128 because our streets are narrow and the walk speed is
  low), loading range **192 m**, unload at **240 m** (1.25× hysteresis).
- Streaming budget **2 ms/frame** hard cap. That leaves 14 ms for everything else on a phone.
- Build order is the published one: **walking skeleton first** (uniform grid, synchronous load,
  debug overlay), then async + time-slicing, then HLOD, then budgets. Do not skip tier 1 — the
  debug overlay showing cell states and resident count is what makes the rest debuggable.

**Our HLOD substitute on Godot Mobile:** there is no World Partition. We author the city as
**cell scenes inside one persistent scene**, with a `CellStreamer` node that keeps a grid of
cell instances alive around the player. Impostors for the far skyline are a single **MultiMesh** of
camera-facing quads with baked atlas — that is the Fortnite/Unity lesson: switching to impostors
saved ~270,000 verts of proxy geometry and cost ~600 draw calls for the whole island, with textures
at **1024² on mobile (341 KB each in ASTC)**. Cheap, and it is what lets the horizon exist.

---

## 4. The combat clock: what the nervous system permits

This is where the reference-game numbers stop being trivia and become a specification.

### The measured chain

| Stage | Cost |
| --- | --- |
| Photon to visual cortex | 30–50 ms |
| Cortical processing / decision | 100–150 ms |
| Motor command to muscle | 50–70 ms |
| **Simple visual reaction, total** | **~220 ms** (typical 200–250) |
| Auditory reaction | ~140–170 ms (**20–50 ms faster than visual**) |
| **Choice reaction (multiple stimuli)** | **300–400 ms**, +115 ms over simple |
| Fastest reliably recorded visual | 120 ms |
| Absolute physiological floor | 80–90 ms |

*Anything under 100 ms is anticipation, not reaction* — which is the definition of memorising a
pattern rather than reading it.

### The rules this produces

1. **An attack telegraph must be ≥ 250 ms** for a player to see it and react. **300 ms** is the
   design target for a *new* enemy the player has never seen. This is why Sifu's parry window sits
   at 200–330 ms and not at 120.
2. **Choice reaction is 115 ms slower than simple.** Every extra defensive verb costs the player
   ~115 ms of decision time. Three verbs is the ceiling for a crowd fight; four is a tax. (This is
   the quantitative case for the earlier design note that our game should have exactly three.)
3. **Sound beats sight by 20–50 ms.** Every telegraph should carry an audio layer: a foot scuff, a
   breath, a coat rustle. It arrives earlier than the animation does, and it is the cheapest
   accessibility feature in the project.
4. **Telegraph must be longer than the animation that follows it.** If the wind-up is 200 ms and
   the strike is 250 ms, the player cannot possibly respond — they will only ever trade.
5. **On a phone, add input latency.** Touches are slower than mouse. Assume our bar is the
   *non-gamer* 350 ms, not the 250 ms gamer figure. Design to the slow end and good players get
   a generous read.

### The frame table becomes a reaction table

Combine MK's frame discipline with the above. Every enemy attack is authored as:

```
name            startup   telegraph-visible   active   recovery   advantage-on-block
jab             180 ms    always             60 ms    180 ms     -2 frames
heavy_swing     520 ms    300 ms before hit  90 ms    400 ms     -14 frames
unblockable     600 ms    350 ms, colour cue  80 ms    500 ms     cannot block
```

The rule is mechanical: **telegraph duration ≥ 300 ms** for anything the player must defend
against, and unblockables get *longer* telegraphs than blockables so the colour read has time to
land.

---

## 5. The crowd, engineered

Three layers, each solving a different failure.

**Layer 1 — tokens (timing).** A per-target pool. Defaults from shipped games: **melee 1, heavy 1,
ranged 2**. No token, no swing. Difficulty is the **pool size**, not enemy damage: 1 = tense, 3 =
overwhelming, with no brain re-authored. Add a **reissue delay** so a freed slot stays out of
circulation briefly and the fight reads as turns.

**Layer 2 — slots (space).** Six slots, 60° apart, refreshed every 0.2 s, enemies reserve the
nearest free slot. Tokens without slots gives a conga line: seven enemies pathing to one point,
pushing each other, crowding out the one you can hit.

**Layer 3 — stealing (fairness).** Doom 2016 let an *on-screen* enemy steal a token from an
*off-screen* one and force the hidden attacker to cancel. The player never sees the cancellation,
only the attack they could read. This is the concrete mechanism behind "it is never unfair".

### Our GDScript shape

```gdscript
# CombatDirector — a single node on the player, not per-enemy bookkeeping.
var pools := {"melee": 1, "heavy": 1, "ranged": 2}
var held := {}          # enemy_id -> {pool, expires}
var slots := []         # 6 positions, rebuilt every 0.2 s around the player

func request(enemy_id: String, pool: String, visible: bool) -> bool:
    if held.count(pool) < pools[pool]:
        held[enemy_id] = {...}
        return true
    if visible:
        # steal from an off-screen holder; they cancel silently
        for id in held:
            if not is_on_screen(id) and held[id].pool == pool:
                held[id] = held[enemy_id]   # swap
                cancel_attack(id)
                return true
    return false
```

Every enemy runs one state loop: `Combat → Chase(slot) → Wait(3.0 s ± 0.5) → WaitForToken →
Attack → Rest(2.0 s) → release`. The ±0.5 s jitter and the first-come race are what stop it
feeling like a queue. **Tokens are per-target**, so this must live on the player.

---

## 6. Motion warping, foot IK, and the things that stop combat looking cheap

- **Motion warping** pulls an attacker into contact so a lunge never visibly whiffs. Spider-Man's
  version; the cheap form is: at attack start, compute the target point, and blend the attacker's
  root from its current position to `target - reach` over the wind-up.
- **Foot IK**: lock the toe to its ground position at the socket; on slopes, pull the hips down to
  meet the low foot *without* breaking posture or stretching the knee. This is the fix for the
  sliding feet that make cheap 3D look cheap.
- **Do not time-scale more than +10% / −20%.** Beyond that, bodies read as wrong. Slide and IK
  instead.
- **Root motion ownership**: pick one owner per axis. Root motion owns XZ; gravity owns Y. Never
  both. Godot: `get_root_motion_position()` returns a delta that resets each call — read it once.
- **Retarget drift**: Godot's `AnimationTree.active` must be true before `travel()`, and `travel()`
  should only fire on an actual state change, not every frame.

---

## 7. Audio as a system, not decoration

Two findings worth building on:

1. **DMC5's style rank is heard before it is read** — each rank adds layers to the battle track.
   That is the single most effective feedback mechanism in the genre and it costs a mixer.
2. **Auditory reaction is 20–50 ms faster than visual.** Sound is not atmosphere, it is *input*.

Our audio architecture:

```
MusicDirector
  stem sets keyed by threat level (calm / aware / engaged / chase)
  each stem has an intensity variant; crossfade on 0.4 s when the rank changes
  style rank (ours, in-fiction) drives the stem, not a UI meter
SFX
  every telegraph has an audio layer 20-50 ms AHEAD of its visual
  every hit has 3 layers: impact body, material detail, tail
  every one of those gets ±3% random pitch and ±15% random gain
  (repetition is the tell that a sound is a sample)
```

The call already proves the pipeline works: 7 lines, 24.4 s, 44.1 kHz, sample-accurate caption
offsets in `dialogue_timeline.json`. Everything else uses the same shape.

---

## 8. What this means for the next ten stages, concretely

Ordered so that each stage makes the next one possible, and none requires re-doing work.

**S1 — Exit the opening.** Connect `call_completed`. The call hands to a playable street. Without
this, nothing else is testable and no amount of quality shows.

**S2 — The D'Youngs identity, correct.** Mark + `D'YOUNGS GAMES` + rights line, reframed so the
name sits inside the shot (currently at y≈0.50 against a camera framed `y ∈ [-0.95, 5.85]`), then
cut to the title on the same camera.

**S3 — Feel pass, on grey boxes.** Coyote 120 ms, input buffer 150 ms, camera lag, acceleration
curve. Hitstop 45/90 ms, trauma² shake, 8-frame settle. No art. This is the stage where the game
starts feeling like a game, and it must be measured on the phone.

**S4 — Inertialized locomotion.** The ~150-line bone-offset spring on top of `Skeleton3D`. Kills
the frozen-crossfade pop that currently makes Marcus read as a model being dragged.

**S5 — The timecycle.** `night_cycle.tres` + `zones.tres` + a solver. Two dimensions, 24 rows. This
is the whole visual identity in one data file.

**S6 — The mobile light rig.** One shadowed directional, baked hemisphere, baked contact bands in
vertex colour, emissive signage, fake light pools, and the 8-nearest light manager.

**S7 — Three defensive verbs + the frame table.** Authored to the reaction numbers: telegraph ≥
300 ms, choice reaction budget 115 ms per extra verb.

**S8 — The CombatDirector.** Tokens, slots, stealing, jitter. One node on the player.

**S9 — The cell streamer.** 96 m cells, 192 m range, 2 ms/frame, debug overlay first, then async,
then impostor skyline.

**S10 — The cast.** Voices for every character, using the call's established pipeline.

---

## 9. The honest risks

- **GDScript on a phone is the hard constraint**, not the renderer. Motion matching and learned
  animation are out on CPU grounds. The ~1 ms animation budget means crowds share animation.
- **No volumetric fog, no SSAO** means "atmosphere" has to be authored as content. This is more
  work than a desktop build, and it cannot be deferred to a post-process at the end.
- **Xogot's exact engine build is unverified** (`game/README.md`: "actual Xogot import and
  compatibility remain unverified"). Everything above assumes Godot 4.4 Mobile semantics.
- **The wasm engine available in this environment is `libgodot`**, which instantiates but does not
  start a main loop on its own. Verifying any of this visually still needs either the JS bindings
  pumped manually or a native build.

---

## Sources

GTA timecycle: FiveRift "GTA 5 timecycle modding, explained properly"; FiveM Timecycle Editor
(the 423-parameter / 13-keyframe / 10,998-float figures, 3,043 modifiers); GTAForums timecycle
documentation threads (artificial-light parameters); HikariHopper PR #295 (URBAN-over-GLOBAL
regions, 750 m fade, per-field interpolation modes); Project Eagle (dual time/space interpolation
formulas).

Motion matching / inertialization: Bollo, "Inertialization" (GDC); Holden, "Dead Blending" (2023);
AnimForge "Inertialization and Dead Blending" (the comparison tables reproduced here);
arxiv 2310.05215 (motion matching thesis, feature and cost definitions); PeterHyun motion matching
playground (60-float vector, 3 Hz search); Ubisoft La Forge "Learned Motion Matching"
(17 MB weights); Karatos write-up of the For Honor GDC talk (10 factors, ±10%/−20% time-scaling,
one-metre delay, "predictable over responsive"); Aldermoor spike (0.2 ms search in a 50-minute
database).

Streaming: StraySpark "World Partition Deep Dive" (cell sizes, load ranges, per-frame budgets);
StraySpark "UE5 Landscape & World Partition"; MightyProfessional "Open-World Streaming"
(14 ms activation, time-slicing, tier list, 25/0.5/5.5 GB/s IO floors); Epic World Building Guide
(HLOD layer configs); Unity forum "HLOD + Streaming Octahedral Impostors" (270k verts, 600 draw
calls, 341 KB ASTC mobile textures).

Godot: official renderers documentation (Mobile feature matrix); Slicker "Godot 4 Rendering
Backends"; bugnet.io mobile-renderer fallback notes; Godot 4.4 internal rendering architecture
(PCSS, clustered lighting).

Reaction time: reaction-time-test.io and Tobii summaries of the perception chain;
Retrogame Deconstruction Zone "Reaction Time and Game Design" (250 ms = 12–18 frames);
WPI technical report 20-04 (gamer vs non-gamer tables); Hick's Law review, Proctor & Schneider
(2018) for choice-reaction scaling.

Crowd combat: StraySpark "Attack Tokens in UE5"; serfofcinder "Enemy AI Tech Talk" (Doom 2016
token stealing); Sidhvi Gandikota "Free-Flow Melee Combat" (6 slots / 60° / 0.2 s, 3.0 s ± 0.5
idle, 2.0 s rest).
