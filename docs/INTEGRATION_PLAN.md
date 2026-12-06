# Incremental integration plan — production order

The library is acquired and measured. This is the order to put it into the game, smallest
verifiable step first. Each step has a check that can fail.

**Rule followed throughout:** nothing moves from `game/assets/library/` into the production tree
until its step is signed off. Candidates stay separate.

---

## Step 0 — unblock Godot import (blocks everything visual)

**Problem.** `GLTFDocument` is editor-only; the export template cannot import glTF. Verified by
direct test (`docs/TECHNICAL_COMPATIBILITY.md` §2). There is no editor in this environment.

**Two ways out, both real:**

1. **Export scenes on a machine with the Godot editor.** Open the project, let Godot import
   `game/assets/library/`, commit the resulting `.import` files and `.godot/imported` resources.
   After that the web harness can load them because they are ordinary `Resource` files.
2. **Pre-bake to `.glb` and convert offline with Blender** — Blender can already read every file
   here, and can re-export `.glb` with flattened materials. That solves the material-count problem
   at the same time.

**Check:** a `MeshInstance3D` created from `load("res://assets/...")` returns a non-null mesh inside
the running engine.

---

## Step 1 — Marcus (highest value, already 95 % sourced)

55 rigged characters are acquired. Marcus needs one cast from that set, dressed, then given the
animation library.

| Task | Asset | Check |
|---|---|---|
| Pick Marcus's base body | `characters/*.glb` — 55 available, all 19-joint | renders, 1.4 k tris |
| Retarget 46 clips | `animation/AnimationLibrary_Godot_Standard.gltf` | idle/walk/jog/sprint/punch/hit drive the rig |
| Replace procedural rig in `actors/player.gd` | — | `TEST` suite still 19/19 |
| Facial detail | none acquired | **gap — see MISSING_RESOURCES.md** |

**Biggest unknown:** the two rigs have different bone hierarchies, so retargeting is required and
has not been tested. Do this first, because if retargeting fails the character plan changes.

---

## Step 2 — warehouse interior (everything is sourced except four items)

Complete list against the directive, with the actual file to use:

| Directive item | File in library | Status |
|---|---|---|
| Bed | `furniture/bed_single_A.gltf`, `bed_double_A/B` | sourced |
| Bedding | `furniture/pillow_A`, `pillow_B`, `rug_*` | sourced |
| Workbench | `props/bancada_trabalho.glb`, `city/bench.gltf` | sourced |
| Tools | `props/caixa_ferramentas`, `carrinho_ferramentas`, `caixa_pecas` | sourced |
| Weapon rack | `props/estante_pecas`, `props/rack_pneus`, `structure/Wall_Target` | **partial** — needs a purpose-built rack |
| Punching bag | — | **GAP** |
| Training dummy | — | **GAP** |
| Mirror | — | **GAP** |
| Chairs / tables | `furniture/chair_A/B/C`, `table_*`, `restaurant/` | sourced |
| Storage shelves | `furniture/shelf_A_big`, `shelf_B_large`, `props/estante_pecas` | sourced |
| Industrial lighting | `props/luminaria_chao`, `torre_iluminacao`, `furniture/lamp_standing` | sourced |
| Electrical | `props/gerador`, `compressor`, `extintor`, `painel_vidro` | sourced |
| Interior decoration | `furniture/pictureframe_*`, `book_set`, `rug_*`, `vaso_planta` | sourced |
| Roller shutter door | `structure/Door_A/B`, `buildings/galpao_*` | **partial** — no roller shutter exists |
| Concrete floor / walls | `structure/Floor`, `Wall*`, `Primitive_*` | sourced |

**Check:** the boot scene builds from real meshes, `verify.sh` still passes, and the room reads as a
place rather than a box.

---

## Step 3 — Cinder City exterior

| Directive item | File | Status |
|---|---|---|
| Residential buildings | `buildings/casa_*`, `sobrado_*`, `city/casa_1..3` | sourced |
| Commercial buildings | `buildings/predio_*`, `loja`, `mercado`, `shopping` | sourced |
| Roads | `buildings/` has none; **`kit-cidade-lowpoly` `ruas/*` not yet pulled** | **GAP — fixable** |
| Pavements | same | **GAP — fixable** |
| Shops / storefronts | `buildings/loja_esquina`, `city/loja_1..4` | sourced |
| Street signs | `props/placa_*` (30+ variants) | sourced |
| Traffic lights | `props/semaforo`, `semaforo_pedestre` | sourced |
| Street furniture | `props/` — 156 items | sourced |
| Vehicles | `vehicles/` — 89 | sourced |
| Construction / clutter | `props/entulho`, `cacamba_entulho`, `monte_lixo` | sourced |
| Vegetation | `nature/` — 57 | sourced |

**The road gap is my error and is fixable immediately:** `kayquer/kit-cidade-lowpoly` (already the
source of the first seven assets) has a full `ruas/` set — `asfalto_reta`, `asfalto_curva`,
`asfalto_cruzamento`, `asfalto_t`, `calcada`, `estacionamento`. Pulling it is one acquire run.

---

## Step 4 — districts

Six districts need distinct identity. The library has enough generic architecture; what is missing
is per-district dressing and lighting mood.

| District | Available now | Missing |
|---|---|---|
| Ashfield | housing, fences, vegetation, poles | identity pass |
| Harbor Row | containers, `armazem_porto`, `porto`, cranes? | waterfront props |
| Neon Mile | `props/painel_seta_luminosa`, signs, `totem_informativo` | emissive signage set |
| Hollows | abandoned props, `monte_lixo`, `carcaça_carro` | identity pass |
| Foundry | `buildings/fabrica`, `chamine_*`, `silo_industria` | interior industrial |
| Crown Square | `buildings/shopping`, `predio_hotel`, `torre_escritorios` | corporate interiors |

**Check per district:** one hero shot renders with distinct palette and prop vocabulary.

---

## Step 5 — audio

623 files acquired. Nothing wired yet.

| Directive item | Candidate | Note |
|---|---|---|
| Punches / impacts | `audio_sfx/impacts/*` (12), `audio_kenney` RPG hits | **not auditioned** |
| Footsteps | `audio_sfx/foley/*` (12) | needs a dedicated footstep pass |
| Fighting sounds | Kenney RPG pack | **not auditioned** |
| Human reactions | — | **GAP** |
| Traffic, engines, horns | — | **GAP** |
| Doors | `audio_kenney/beltHandle*`, `bookClose` — wrong content | **GAP** |
| Ambience beds | — | **GAP** |
| UI | `audio_kenney/UI sounds/*` (51) | good coverage |
| Music | none | **GAP** |

**Honest constraint:** the directive forbids approving audio without listening. WAV durations were
measured (320 files, 309 s) and OGG durations estimated (303 files, 198 s), but **no file has been
auditioned**, so every audio row above stays "candidate, not approved".

---

## Step 6 — device validation (cannot be done here)

Not possible in this environment: no iOS device, no Xcode, no Metal. Required elsewhere:
import the character + warehouse test scene and measure on an iPhone 13 mini.

---

## Sequencing rationale

Marcus first, because he is the thing the player controls and the retargeting risk is the one that
could change the plan. Warehouse second, because it is the only location mission 01 needs. City
third. Districts last, because they are content not capability.

Everything above is gated on Step 0, which needs a Godot editor.
