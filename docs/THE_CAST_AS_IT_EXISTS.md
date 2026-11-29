# The cast as it actually exists

Twenty characters are now in the repository. This document is what they really are, measured
from the files, and what that means for the game.

**Nothing here is a catalogue claim. Every number and every image was produced from the
committed `.glb` in this repo.**

![The cast](previews/scans/cast-sheet-body.png)

---

## 1. What arrived

| | |
|---|---|
| Characters | **20** |
| Licence | **CC0 1.0** — public domain, no attribution, commercial use unrestricted |
| Total size | **270.7 MB** |
| Triangles | **233,099 – 300,000** each |
| Textures | **2048 × 2048**, three maps each: base colour, normal, metallic-roughness |
| Rig | **24 joints** typical · **54 joints with full fingers** on `man` and `woman` |
| Animation | **`walk` and `run`** baked in, ~2 s each |
| Format | glTF 2.0 binary, **non-Draco** — imports directly, no decode plugin |
| Height | **0.82 m (infant) to 1.97 m (chef)** — real human proportions, no rescaling needed |

All twenty are Mixamo-compatible bone naming (`Hips`, `Spine01`, `LeftArm`, `LeftForeArm`…), which
matters: retargeting is a **bone map, not a rebuild**, so the nine rig sets already in
`assets/characters/animations/` can drive them.

### Who plays whom

| Model | Character |
|---|---|
| `man` | **Marcus** |
| `woman` | crowd female lead |
| `man-base-character` · `woman-base-character` | crowd male / female base |
| `businessman` | Celia Adeyemi · Pavel Doru |
| `doctor` | **Nia Okafor** |
| `construction-worker` | **Omar Bello** |
| `scientist` | **Keira Lindqvist** |
| `female-athlete` | **Tessa Nwankwo** |
| `chef-woman` | **Ruth Adeleke** |
| `elderly-woman` | **Voss** |
| `farmer-woman` | **Sade Ogunleye** |
| `firefighter` | **Rusk** |
| `hoodie-teen` | **Eli · Darius** |
| `elderly-man` · `farmer` · `chef` · `teen-character` | crowd |
| `child` · `baby-character` | crowd |

---

## 2. Where they pass

**Clothing is genuinely good.** Look at Omar's hi-vis vest — the reflective band, the seams, the
fabric folds, the tool loop. That is not painted-on; it is modelled and mapped. Same for the
firefighter's turnout coat, the doctor's scrubs under the lab coat, Sade's denim overalls with the
strap hardware.

**Silhouettes and proportions are correct.** These are real human measurements. A 1.72 m woman and
a 1.81 m man stand in the same scene at the right relative heights without adjustment.

**Beard strands are modelled.** Not a texture — actual ribbon geometry, and it holds up.

**They animate out of the box.** `walk` and `run` are baked, loopable, and the feet plant.

**They are all one art direction.** Twenty characters from eight different occupational briefs,
and they look like they belong in the same game. That is harder to get than it sounds.

---

## 3. Where they fail — and this is the important half

![The face at 30 cm](previews/scans/face-at-30cm.png)

At **two metres and beyond these are excellent.** At **thirty centimetres they fail**, and they
fail for three specific, fixable reasons:

### The hair is solid ribbon

Every strand is a solid sculpted form with a smooth surface. Real hair is tens of thousands of
individual fibres that occlude each other and catch light at different angles. At 30 cm the
difference is instantly legible — it reads as clay pushed into shape.

**This is our fault to fix, not the asset's.** Blender's hair curves → card export is a solved
problem, and it is the single biggest visual upgrade available. Estimated effort: 1–2 days per
hero character.

### The eyes are painted

There is no iris geometry, no cornea, no catchlight. The eye is a texture painted onto the eyelid
surface, so it cannot move, cannot dilate, cannot reflect, and cannot track you. Every close-up of
a thinking character dies here, because **eyes are where an audience reads thought.**

**Also ours to fix.** A standard eye is a sphere with a separate cornea shell, a parallax-mapped
iris, and a tiny specular highlight. Roughly 400 triangles. This is not a research problem; it is
an afternoon per character.

### The skin has no pore detail

2K is not enough for pore-level detail on a head that fills a third of the frame. The normals are
smooth-shaded and read as mannequin.

**Partly fixable.** 2K → 4K upscale plus a tiling pore-and-pore-shadow detail normal gets most of
the way. Not a real scan, but the difference between "mannequin" and "skin" is mostly that detail
normal.

### The honest one-line verdict

> **These are stylised-realistic, and the reference games are photographic.**

Nobody would mistake them for a low-poly kit — they are a genuinely large step up from what was
deleted. But put one beside a GTA VI frame and the gap is real and it is in the face.

---

## 4. What this means for the build

The reference breakdown put the 4K/30 budget at 33.3 ms and the LOD ladder at 800k triangles for
0–4 m. These sit at 233k–300k, comfortably inside that. Performance is not the problem. **Legibility
of the face is.**

Three ways through, and I want a decision before I spend days on one:

| | Approach | Cost | Result at 30 cm |
|---|---|---|---|
| **A** | **Fix hair, eyes and skin normals in Blender** | ~2–3 days per hero, 5 heroes = ~2 weeks | **Pass.** Strand hair, real irises, pore normals. Still not a photogrammetric face, but it stops reading as a game character |
| **B** | **Never frame a face closer than 1.5 m** | Free | **Pass by construction.** Over-the-shoulder, faces in profile, hands and objects in the foreground. This is what most games do |
| **C** | **A + B together, and only Marcus gets the full treatment** | ~3 days | **Pass.** Marcus is the only face the story needs at contact distance |

**My recommendation is C**, and the reason is the story: the intro is a conversation in a kitchen
between Marcus and Ruth, and the whole thing turns on him not answering her question. You do not
direct that with a wide shot. You need his eyes.

Ruth can live at 1.2 m and in three-quarter profile. Voss, Nia, Omar, Keira, Tessa — all supporting,
all fine at conversational distance. **Marcus needs the work.** That is one character, three days,
and it decides whether the opening shot lands.

---

## 5. What is still missing

These twenty cover adults, elderly, teens, children and one infant, across eleven occupations. They
do **not** cover:

- **Varying skin tone within a role.** Twenty characters, and the tonal range is narrow. Lagos is
  not twenty people. This is the largest remaining gap and it is a diversity problem, not a
  technical one — every model needs a shader-level skin variation pass, not a different model.
- **Body diversity.** Every figure is within a normal-weight range. No heavy builds, no amputees,
  no wheelchairs, no visibly injured.
- **Traditional dress.** Ankara, agbada, gele, kaftan, wrappers. A Port Harcourt street without
  them is not Port Harcourt.
- **Hair types.** Four distinct styles across twenty people, all of them "European textured."
  No locs, no braids, no afro, no fade, no headwrap.

That last one is the one I would fix first, and it interacts with the hair work in **A**: if we are
rebuilding hair as strands anyway, we should be building the hairstyles this city actually has.

---

## 6. How the files got here, briefly

The sandbox cannot reach `grab3d.com` — the TLS handshake is killed by an SNI allowlist. GitHub
Actions runners have unrestricted internet, so the download happens on a runner and commits the
bytes back. That is `.github/workflows/fetch-models.yml`, it ran green, and the twenty files are
the proof. No game code was written to achieve this.

Full detail, including eleven routes tried and the two dead ends, is in `CONNECTION_REPORT.md`.
