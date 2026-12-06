# Marcus, pass two — the eyes are fixed

Approved direction: **C**. This pass took the face-treatment work from pass one and did the part
that could actually be won: the eyes.

![Passes](previews/scans/marcus-face-passes.png)

---

## 1. What changed and why it matters

**Before:** the eye was 63 pixels of texture per eye, painted onto the eyelid surface. No iris
geometry, no cornea, no reflection. The eye could not move, could not catch light, and could not
read as an eye at any distance closer than about three metres.

**After:** two real eyeballs per character — a sclera sphere under a clear cornea shell, an iris
that is a **2048 × 2048 procedurally generated texture**, and a glass cornea that produces a moving
specular highlight. The gaze is now a thing that exists in the scene rather than a picture of a gaze.

### The iris, built from anatomy

`iris_basecolor.png` is not noise. It is layered in the order a real iris is:

| Feature | What it does |
|---|---|
| **Stromal base** | Three-stop radial gradient — lighter amber near the pupil, mid brown through the body, near-black at the rim |
| **Radial fibre wedges** | 1,400 individual fibres at varied angle, width and length, brightest near the collarette |
| **Collarette** | The ragged ridge at ~35% radius, built from two sine harmonics so it is not a circle |
| **Crypts** | Dark pits just outside the collarette |
| **Limbal ring** | The dark rim at the outer edge — the single feature that makes an eye read as an eye |
| **Pupil** | With a soft edge rather than a hard disc |
| **Sclera** | Off-white with mottling, 260 drawn vessel arcs, and limbal redness where the iris meets white |

Plus a matching `iris_normal.png` derived from the same height field, so the fibres catch light
rather than just being painted on.

### The placement, measured not guessed

The painted eye in the UV atlas sits at u 0.293–0.354, v 0.789–0.817. Reading the 1,080 polygons
that map there gave the physical centres: **±25 mm from the midline, at y = −0.067, z = 1.674** —
which is a 50 mm interpupillary distance, exactly right for an adult male.

The eyeball centre sits **12 mm behind the corneal apex**, so only the front cap emerges through
the lids. That one number is the difference between this pass and the googly-eyed version that
came before it.

---

## 2. What it does and does not solve

### Solved

- **The eyes have detail.** At 30 cm you can see fibres, the collarette, the limbal ring and a
  highlight. Confirmed in the front and three-quarter renders above.
- **The eyes are capable of performance.** Because they are geometry with a separate iris texture,
  gaze direction, pupil dilation and eyelid-driven blinks are now all animatable. Before, they
  were flat paint and could do nothing.
- **The face holds at three-quarter.** This matters more than the frontal view — three-quarter is
  the angle most dialogue is shot at.

### Not solved

- **The skin still reads as vinyl** at 30 cm. A procedural pore normal helps the surface but it
  cannot invent the tonal variation, subsurface redness and fine structural detail that a real
  scan carries. This is the ceiling of synthesised detail.
- **The hair is still sculpted shells.** Pass one proved six different rebuilds all lose to the
  original. That job needs interactive grooming with hand-drawn guide curves, not a script.
- **The teeth are a painted strip.** Visible when he smiles. Same texture-budget problem as the
  eyes were.

**Both remaining problems have the same shape: they need real data, not more cleverness.**
A 4K face scan — or a licensed scanned face mesh — would solve skin and teeth at once. Nothing I
can synthesise will.

---

## 3. What is in the repository

`assets/characters/marcus/`:

| File | Purpose |
|---|---|
| `marcus_sculpted.glb` | **14.3 MB.** The body with eyeballs, corneas, socket adjustment and the skin detail normal attached. Rig and weights preserved. |
| `iris_basecolor.png` | 2048² procedural iris, CC0, generated in this repo |
| `iris_normal.png` | 2048² fibre normals derived from the same height field |
| `skin_detail_normal.png` | 1024² tileable pore and micro-crease detail |
| `marcus_face_4k.png` | 2160 × 2700 render of the result |

The generator scripts stay in `/tmp` for now; if the iris needs to change (different eye colour for
a different character, or a dilating pupil driven by story state), it should be committed properly
as a tool. That is a decision for when we are past Marcus.

---

## 4. What this cost, honestly

Two long renders and a great deal of iteration. The parts that failed are all documented in
`MARCUS_PASS_ONE.md`, including the eleven geometry attempts on hair and the moment anisotropic
shading turned the shells into glossy plastic.

The instruction that mattered most was the boring one: **measure before modelling.** The eye-centre
measurement took four minutes and got the eyeballs right on the second attempt. The hair work took a
session and got nowhere because I started modelling before I understood what the shells actually
were.

---

## 5. Next

Three candidates, in the order I would take them:

1. **The hair, done properly** — interactive groom with hand-drawn guide curves. This is the single
   largest remaining visual gap on Marcus, and it is also where the city's actual hairstyles should
   be built rather than another European textured sweep.
2. **Move to the world** — the characters now pass at conversational distance, which is where the
   game actually lives. City, crowd, street detail, and the intro's shot list may be worth more
   than more Marcus.
3. **Teeth and mouth interior** — cheap, and it is what a smiling close-up needs.

I would take **2** next, then **1**. The story opens on a face, but it *lives* in a street, and
right now there is no street.
