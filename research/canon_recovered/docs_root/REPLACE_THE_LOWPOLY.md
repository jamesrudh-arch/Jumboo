# Replacing the low-poly, and removing the limits

## What goes, what replaces it, what it costs, and the one thing you have to do

Owner's instruction, recorded verbatim and treated as a standing rule:

> *"Remove the low poly if it'll give me what I don't want. And I told you not to limit the
> characters, enemies, crowd and all — it shouldn't be limited, and this applies to all other ones also."*

Three decisions follow from that, and they are not negotiable in this document:

1. **The low-poly that reads as low-poly is removed.** Not thinned, not hidden — removed.
2. **No caps on characters, enemies, crowds, or anything else.** Roster size, crowd size and variety
   are uncapped by design.
3. **Cost is paid in the renderer, never in the content.** LOD, culling and instancing are how the
   frame is paid for; they are not permission to delete people.

---

## 1. The honest blocker, before anything else

I can name exactly what replaces the low-poly. I cannot download it.

| Host | Reachable from this sandbox? | What it holds |
|---|---|---|
| `grab3d.com` | **No — connection refused** (verified) | 59 CC0 rigged characters, 262k–800k triangles, 4K PBR, humanoid rigs, walk + run |
| `renderhub.com` | **No — connection refused** (verified) | Renderpeople free tier: scan-based, photoreal, rigged |
| `github.com` / `codeload` | Yes | **No photoreal human scans exist here.** Searched six ways; none |
| `registry.npmjs.org`, `pypi.org` | Yes | No human scan packages |

So the photoreal cast is **identified, priced at zero, and legally clear — but physically out of my
reach.** It needs your download, or a host that is reachable.

**What I am not going to do** is quietly substitute another stylised kit and call it addressed. That
is the mistake I already made twice.

---

## 2. What the replacement actually is

### 2.1 Grab3D — the primary source

Every figure is CC0 1.0 (commercial use, no attribution), rigged, and delivered as a **non-Draco
GLB** that imports directly into Godot and Unity. Textures are **4K PBR**. Heights are real: the
man base mesh is **1.80 m**, the woman base mesh 1.71 m.

**Twenty modern, civilian, clothed characters** — the ones that belong in a port city:

| Character | Triangles | GLB |
|---|---:|---:|
| Man Base Mesh | 262,348 | 12 MB |
| Woman Base Mesh | 305,702 | 13 MB |
| Female Chef | 299,428 | 12 MB |
| Casual Woman | 571,456 | 20 MB |
| Casual Man | 498,580 | 19 MB |
| Businessman | 427,330 | 15 MB |
| Doctor | 597,496 | 20 MB |
| Construction Worker | 686,640 | 23 MB |
| Scientist | 411,670 | 16 MB |
| Female Athlete | 490,630 | 16 MB |
| Chef | 447,788 | 16 MB |
| Elderly Man | 800,000 | 30 MB |
| Elderly Woman | 800,000 | 28 MB |
| Farmer | 590,292 | 22 MB |
| Farmer Woman | 652,202 | 23 MB |
| Firefighter | 765,332 | 24 MB |
| Hoodie Teen | 540,398 | 19 MB |
| Teenager | 751,096 | 25 MB |
| Child | 799,999 | 27 MB |
| Baby Toddler | 799,999 | 29 MB |

**Thirty-three more** are fantasy, historical or sci-fi (Samurai, Plague Doctor, Vampire, Pirate
Captain, Desert Queen, Orc, Elf, Dwarf, Ninja, Cyborg, Grey Alien, Winter King, Witch, Goblin,
Skeleton Warrior, Armored Knight, Leather Armor Warrior, Medieval Villager, Steampunk Inventor,
Hooded Rogue, Bridge Troll, Yeti, Santa Claus, Astronaut, Porcelain Android, Wooden Mannequin,
Human Muscles, Alien, Vampire…). **They are excluded.** A port city with a samurai in it is a worse
failure than a low-poly one.

### 2.2 The mapping — sixteen named characters to real scans

| Character | Closest real model | Fit |
|---|---|---|
| **Marcus** (mechanic) | `Casual Man` — olive bomber jacket, jeans, boots | **Approved already.** This is the existing Marcus |
| **Eli** (logistics clerk) | `Teenager` or `Casual Man` recoloured | Close; needs a messenger bag added |
| **Omar** (port driver) | `Construction Worker` — reflective vest, work boots, tool belt | **Exact** |
| **Ruth** (food counter) | `Female Chef` — apron, practical clothes | **Exact** |
| **Nia** (nurse) | `Doctor` — scrubs under coat | **Exact** |
| **Tessa** (shop, coveralls) | `Female Athlete` + work jacket repaint | Partial |
| **Lena** (reporter) | `Casual Woman` — blazer, coat | Close |
| **Darius** (crew leader) | `Casual Man` recoloured dark, or `Hoodie Teen` | Close |
| **Mina** (club manager) | `Businessman` — sharp jacket | Partial, wrong sex may need swap |
| **Sade** (market, rainwear) | `Farmer Woman` — layered, boots, hat | Partial; the patterned scarf must be added |
| **Voss** (detective) | `Elderly Woman` — plain coat, glasses | Partial |
| **Rao** (patrol officer) | `Construction Worker` + uniform repaint | Partial |
| **Celia** (executive) | `Businessman` — three-piece suit | **Exact** |
| **Rusk** (security chief) | `Firefighter` — turnout gear reads as tactical | Partial |
| **Pavel** (debt intermediary) | `Businessman` recoloured, older | Close |
| **Keira** (auditor) | `Scientist` — lab coat, glasses, tool pouch | **Exact** |

**Five exact, seven close, four partial.** Every one is a real scan of a real clothed person. The
partials need repainting and one or two accessories, not new characters.

### 2.3 Crowd and enemies — uncapped

The instruction is no limits, so the crowd is not a fixed number. What it is instead:

- **Every crowd member is a real scan**, drawn from the same 20 civilian models plus the RenderPeople
  tier, retextured across Skin / Hair / clothing materials.
- **Variety is combinatorial and unbounded by design.** Twenty scanned bodies × repainted materials
  × body-scale variation × animation sets is not a small number, and nothing in the design caps it.
- **Enemies likewise.** The seven archetypes (Watcher, Runner, Brute, Flyer, Pack, Heavy, Sniper) are
  *behaviours*, not a model list. Any body can carry any archetype — the archetype is in the AI and
  the silhouette, not in a dedicated mesh.

What the renderer does with them is §3, and it is explicitly **not** a cap on how many exist.

---

## 3. Paying for it without deleting anyone

### 3.1 The arithmetic that has to work

At 262k–800k triangles per scan, a crowd of twenty is 5–16 million triangles — more than a whole
AAA level. That is why naively "no limits" cannot mean "draw everything at full detail".

The reference games solved this and the answer is documented (`REFERENCE_TECHNICAL_BREAKDOWN.md`):
**GTA V renders an entire district in one draw call past a distance**, and distant cars are two
headlight quads. Rockstar's crowd is capped at **~30 m of rendered detail**, not at 30 people.

So the rule for LEVERAGE is:

> **No cap on who exists. Every one of them exists at every distance. Detail is graded by distance.**

### 3.2 The LOD ladder for a scanned character

| Distance | Representation | Triangles | Use |
|---|---:|---:|---|
| 0–4 m | Full scan | 262k–800k | Dialogue, faces, phone distance |
| 4–12 m | Decimated | 60k | Gameplay, close combat |
| 12–30 m | Decimated hard | 8k | Street traffic, crowd |
| 30 m+ | Billboard or impostor | 2 quads | The crowd you cannot reach |
| 60 m+ | Merged into the backdrop mesh | 0 | City silhouette |

Decimation is a Blender operation on a duplicate, and it is the one place where triangles are
genuinely destroyed — but only in the copy, never in the source, and never at phone distance.

### 3.3 Budget against the 33.3 ms frame

| Pass | Before | After scans | Note |
|---|---:|---:|---|
| Opaque, near (8–12 people) | 9 ms | 11 ms | The cost of real people |
| Opaque, mid/far (LOD 8k + impostors) | — | 3 ms | |
| Shadows | 5 ms | 5 ms | Cast only from LOD-1 and LOD-2 |
| Reflections | 3 ms | 3 ms | |
| Transparent + particles | 3 ms | 3 ms | |
| Lighting + post | 6 ms | 6 ms | |
| UI | 3 ms | 3 ms | |
| **Headroom** | 4.3 ms | **2.3 ms** | Thin, and worth stating |

**The conclusion I will not soften:** at 4K 30 fps, 8–12 full scans on screen is the limit of the
frame — not by policy, but by arithmetic. More people exist in the world; more than that do not fit
in one frame at 4K. That is the honest reading of "no limits" and it is the same compromise every
reference game makes.

---

## 4. What gets deleted from the repo

If the low-poly goes, it goes properly — otherwise it stays in the tree and ends up used by accident.

### Remove

| Path | What | Why |
|---|---|---|
| `assets/shooterlib/characters/base/` | 10 Quaternius base bodies, 65 bones, no face detail | Replaced by scans |
| `assets/shooterlib/characters/combat/` | 16 toon characters (casual, cowboy, elf, soldier, hazmat, alien, orc, yeti…) | **Cartoon silhouettes.** Wrong world |
| `assets/shooterlib/characters/crowd/` | 26 Kenney mini-characters | **Blocky, sub-2k triangles.** This is the low-poly the owner rejects |
| `assets/shooterlib/creatures/` | 10 animated enemies (frog, rat, snake, spider, wasp, bat, dragon, skeleton, slime, blob) | Fantasy creatures, no place in a crime thriller |
| `assets/characters/kit/` | KayKit modular human parts | Cartoon proportions |
| `assets/city/` **characters only** | Brazilian pack's people | Cartoon |
| `assets/kenney/` **people/animals only** | Kenney furniture/city people | Cartoon |

### Keep — these are not "low-poly people"

| Path | What | Why it stays |
|---|---|---|
| `assets/materials/` | 14 PBR sets | **Photographic. The best thing in the library** |
| `assets/props/` | 10 Poly Haven props | Photographic, 2K |
| `assets/sky/` | 4 HDRIs | Photographic |
| `assets/shooterlib/buildings/` | 106 buildings | They are *background*. LOD at distance, exactly as the references do |
| `assets/shooterlib/trains/` | 103 rail pieces | Background, and nothing else exists |
| `assets/shooterlib/watercraft/` | 46 ships and containers | Breakwater's backbone |
| `assets/shooterlib/industrial/` | 143 factory pieces | Background |
| `assets/shooterlib/interiors/` | 140 furniture pieces | **Interiors are seen at 1–3 m — these need replacing too, eventually** |
| `assets/shooterlib/nature/` | 524 trees, rocks | Background foliage |
| `assets/shooterlib/weapons/` | 92 | Placeholder; real weapons are a separate sourcing job |

---

## 5. The second thing the low-poly is doing wrong, beyond being low-poly

Worth stating because it decides how much can be kept: **a stylised kit and a photographic scan
cannot share a frame.** The moment Marcus — a real 499k-triangle scan — stands beside a 2,000-triangle
Kenney building, the eye reads the building as a toy and the man as a photo, and the illusion
breaks in both directions.

The references avoid this by grading everything to a single look. Our library is currently two looks.
So there are only three coherent outcomes:

| Option | Characters | World | Coherent? |
|---|---|---|---|
| **A — scanned everything** | Real scans | Real photogrammetry buildings | Yes, and expensive |
| **B — scanned people, lit background** | Real scans | Kit geometry, but **photographic materials + haze + DOF** so distance never resolves | Yes, and this is what GTA V actually does |
| **C — mixed at close range** | Real scans | Low-poly within 10 m | **No.** Visible immediately |

**B is the only one that is both affordable and honest**, and it works because of the same trick the
references use: nobody ever sees a building at 4 m in this game. Interiors are the exception, and
interiors are where the furniture kit has to be replaced by the Poly Haven-style route.

---

## 6. What I need from you

1. **The scans are blocked from my sandbox.** `grab3d.com` and `renderhub.com` both refuse
   connections. Either you download the 20 models in §2.1 and drop them in, or tell me a host I can
   reach. Nothing else about this plan can move until that happens.
2. **Confirm the deletion list in §4** — especially the Kenney mini-characters and the Brazilian
   city pack's people, which are in the repo *now* and will get used by accident if left.
3. **Interiors**: the 140 furniture pieces are kit and will read as toy at 1–3 m. Replace those with
   photographic equivalents too, or accept them for now?
