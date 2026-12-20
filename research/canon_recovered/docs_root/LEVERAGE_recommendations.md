# LEVERAGE — Recommendations, Upgrades and Ideas

The previous two documents described what other games do. This one is what **I think we should
build**, in my own opinion, with the reasoning and the cost. Where I am proposing something
original I say so; where I am proposing a borrowed technique I say why it fits us specifically.

Ranked by how much it changes the game per unit of work. Not by how easy it is.

---

## The single strongest idea I have

### A. Make leverage the combat resource, and make the title literal

Right now "leverage" is a good word on a title card. It should be the mechanic, and nobody has
built this.

**The proposition:** in LEVERAGE you do not win fights by removing health. You win by **taking
someone's leverage and keeping yours**. Every fight is a negotiation over position.

Concretely:

- Every fighter has **two values: Balance and Purchase.**
  - **Balance** is what Sifu calls structure — it fills as you absorb, empties as you recover.
  - **Purchase** is *new*: how much of the world you are braced against. It is read from
    geometry, live.

| Your footing | Purchase multiplier |
| --- | --- |
| Open street | 1.00 |
| Against a wall, facing out | 1.30 |
| Kerb / step, downhill side | 1.45 |
| Doorframe, railing, bollard | 1.60 |
| Beside a car or skip | 1.90 |
| Stairs, upper side | 2.20 |

- **Damage scales with the difference in effective purchase.** Two people braced against nothing
  trade evenly. One braced against a doorframe and one standing in the open: the braced one wins
  the exchange decisively.
- So the fight becomes: *get your back to something, get their back to nothing.* That is leverage.
- Enemies understand this. They take the good ground. They push you off kerbs. They put you in the
  road. A crowd fight becomes about **holding a corner** rather than mashing.
- The finisher is not a damage threshold, it is a **balance break while you hold purchase > 1.5** —
  a shove into the wall, a trip over the kerb, a slam onto a car bonnet. Contextual, environmental,
  and it *reads* instantly in a screenshot.

**Why this is the right idea and not a gimmick:**

1. It makes the environment mechanical instead of decorative. Sifu does this and it is the best
   thing about Sifu's combat — but Sifu treats it as flavour on top of a normal damage model. Here
   it *is* the model.
2. It solves the crowd problem elegantly. Tokens decide who may attack; purchase decides who is
   *winning* even while outnumbered. Eight enemies around you and a wall at your back is a fair
   fight; eight in the open is not. Players will learn to read a room in half a second.
3. It is cheap. Purchase is one raycast against a layer mask plus a dot product. No new animation,
   no new assets. It works on grey boxes on day one.
4. It gives every screenshot a story. Marcus backed into a doorway with three men in the road is a
   composition. Two men standing in an empty street is not.
5. It makes the title mean something, which is worth more than any shader.

**What it costs:** the balancing is real work, and the HUD has to communicate purchase without a
clutter of bars. That is a design problem we can solve with one clean arc glyph.

**What I would cut to pay for it:** every cosmetic feature we can live without. This is the idea.

---

### B. The five things that make it look expensive on a phone

Ordered by visual gain per millisecond. These are the answer to "why does it look generic".

**1. Mirror the road.**
No screen-space reflections on Godot Mobile. So do the oldest trick in the book: **duplicate the
city's emissive geometry, flip it on Y, and draw it beneath a semi-transparent road plane.** Signs,
lamp heads, tail-lights and window light all double. One extra draw batch of low-poly emissive
meshes at half resolution, and every wet street immediately reads as a wet street. This is the
single highest ratio of "looks like $60" to "costs nothing" available to us. I would do it before
another building is modelled.

**2. Bake contact occlusion into vertex colour.**
No SSAO. Every prop that touches the ground currently floats, and floating is the universal tell of
cheap 3D. A dark band at the base of every crate, bin, bollard and car — baked offline into vertex
colours — is a content pass, not a runtime cost. It is tedious and it is transformative.

**3. Make emission do the lighting work.**
Eight lights per mesh means the street cannot be lit by lamps. So lamps are **emissive geometry**
plus an additive pool quad on the ground plus a roughness shift in the road. Shop signage becomes
the primary light source. Night is not "dark scene with lights", it is **light sources with
darkness between them** — and on mobile the cheap version of that is the correct version.

**4. Inertialize every animation transition.**
The 37–123°/s velocity discontinuity of a crossfade is why Marcus reads as a model being dragged.
The spring-offset inertializer is ~150 lines and it is the largest animation-quality gain possible
without a single new asset. Measured: 0°/s velocity jump, one clip evaluated.

**5. Give the street props that are alive at 3 a.m.**
Steam from a vent. A shutter rattling. A cat that was there and then isn't. A bin bag moving. Cheap
particles, high-frequency, low-amplitude. A city that is *never* still reads as inhabited even when
it is empty of people. This is the difference between a street and a level.

---

### C. Three things nobody has done that fit us exactly

**1. The phone is the HUD.**
You already have the pipeline: the call is real, the captions are sample-accurate, the 3D phone
models are modelled. So don't put a HUD on top of the game — put the game *through the phone*.

- Objectives arrive as messages, not as floating text.
- The map is the phone's map.
- Your combat rating is *what the street says about you*, arriving as messages.
- The brother's voicemails are the collectibles and the story, delivered in his voice.
- Battery drains through the night. It is not a fail state; it is a soft timer that makes late
  objectives costlier.

Diegetic UI is the single biggest "this is not an indie game" signal in 2026, and for us it is
almost free because the assets already exist. It also solves the phone-screen problem: on a phone
you are already looking at a phone.

**2. You never see a clock — you hear the time.**
The night runs on a six-hour clock. Instead of an on-screen timer:

- 01:00 — the last tram, felt through a bass rumble
- 02:00 — the ferry horn, three long blasts
- 03:30 — the fish market shutters, metal on metal
- 04:15 — street sweepers, brushes and diesel
- 05:00 — the first gull, then too many
- 05:40 — the sky goes the colour of a bruise

The player learns the city's clock the way you learn a real one. This is pure audio, which is the
cheapest system we have, and it is *completely* ours.

**3. Witnesses, and who is filming.**
A bystander with a phone changes a fight. If you put someone through a shop window on camera, the
response escalates — police arrive with an attitude, and later, someone has the footage and wants
something for it. "Leverage" becomes a *social* resource as well as a physical one.

Mechanically: a bystander AI with a `filming` state, a pressure clock, and a flag on the encounter.
That flag pays off in the story, in the music, and in what the street says about you. It also gives
the street something to *be* — not an empty stage between fights.

---

### D. Two features I would add that sound expensive and aren't

**1. The last six seconds.**
When you go down, replay the last six seconds from a tight angle over the top, then cut back. On a
phone that is cheap: record 15 Hz transforms into a ring buffer, replay them. It makes every death
feel authored, it teaches you what killed you, and it is the single strongest "this is a real game"
signal you can put on a screen. Fighting games have done it for decades; open-world brawlers
mostly haven't.

**2. The tuning room.**
Build a grey-box arena *into the game* behind a debug toggle, with live sliders for every feel
value: hitstop, shake trauma, coyote time, buffer window, telegraph length, purchase multipliers.
On a phone editor, being able to feel a change in four seconds instead of a re-export cycle is the
difference between tuning and guessing. This is a tool, but it is the tool that makes the other
forty items possible.

---

### E. What I would cut

Saying yes to everything is how the build got here. I would cut:

- **Any lock-on system.** DMC5's most criticised feature; our crowd system doesn't need it.
- **A style-rank letter grade.** Grade variety, don't print "SSS" at a port-city brawler. Put it in
  the music and in what people say to you.
- **A skill tree with numbers.** Progression should be *knowledge* and *access*, not +5% damage.
- **Ranged combat at launch.** One verb done properly beats three done adequately. Leverage combat
  is melee; guns can come when the melee is undeniable.
- **Any cinematic we cannot walk out of.** The call is 24 seconds and it is earned because it is
  the inciting incident. Nothing else gets that privilege.

---

### F. The 20-second opening, rewritten

You asked about the intro. Here is my version, and I think it is much stronger than what exists:

| Time | What happens |
| --- | --- |
| 0.0–2.4 | Black. Rain. The D'Youngs mark resolves out of the wet with **D'YOUNGS GAMES** and the rights line, held long enough to read. |
| 2.4–3.1 | Cut to black. |
| 3.1–6.5 | **LEVERAGE** lands. Cinder City underneath. No tagline, no icon, no extra beats. |
| 6.5–7.5 | The wordmark dims *onto a phone screen in Marcus's hand* — the title becomes the wallpaper, then the screen changes to an incoming call. |
| 7.5–10.5 | Ringing. Marcus picks up. |
| 10.5–31 | The approved call, captioned. |
| 31–34 | He lowers the phone. His hand is shaking. The street is behind him, out of focus, then in. |
| 34 | Control. |

Two changes matter: the title **lands on the phone screen** rather than as an overlay, and the call
ends with a 3-second playable-feeling beat rather than a fade. The player takes control while still
upset, which is the whole point.

---

### G. If I had to pick three

1. **Leverage as the combat resource.** It is the idea. It makes the game ours.
2. **The mirrored road.** It is the cheapest possible answer to "it looks generic".
3. **Exit the opening and give the phone to the player as the HUD.** The game has to start.

Everything else in these three documents is in service of those three.
