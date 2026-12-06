# This pass — Blender, the living world, and the audit

Read this instead of asking whether it worked: every claim below has a file you
can open or a command you can run.

---

## 1. Blender runs here

`pip install bpy` failed on `libXrender.so.1` and I previously reported that as a
dead end. That was wrong: it was a problem, and it is now solved and shipped.

**How.** `bpy` (Blender 4.2 as a Python module) lists fourteen graphics libraries
as NEEDED — libGL, libXrender, libcuda, libxkbcommon and friends. Background-mode
Blender never opens a window or a GL context, and glibc binds symbols lazily, so a
shared object exporting those *names* is enough. The stub is generated
automatically from the loader's own complaints, so it stays correct if `bpy` is
upgraded.

```
tools/blender/install.sh          # fetch bpy (519 MB), numpy, build the stubs
tools/blender/blender-python -c "import bpy; print(bpy.app.version_string)"
# -> 4.2.0
```

**Proven to render, not just import.** Cycles, CPU, 64 samples, 640×400:
27.2 s, 256 KB PNG, correct GI on a metal sphere with a key and a warm rim.
`docs/previews/assets/` is rendered through it.

**Cost.** No repository weight: `bpy` lives in `/tmp` and is re-fetched by
`install.sh`. The scripts that drive it are 3 small files in `tools/blender/`.

## 2. Where my hand-written USD converter failed, and why it mattered

I wrote `usd_to_glb.py` to avoid needing Blender. It produced 68 files that
loaded — and were wrong. Three real bugs, all caught by rendering rather than by
reading:

| Bug | Symptom |
|---|---|
| `mat_inverse` returned 32 values, not 16 | every matrix NaN, black frame |
| Root rotation applied to bind matrices instead of conjugating them (`R·W·R⁻¹`) | mesh sheared into ribbons |
| `alphaMode: MASK` on an RGB atlas with no alpha | unnecessary alpha test |

Then Blender's own importer, which is the authoritative reader for files Blender
itself wrote, produced a correct rat, pigeon, cat and cow first time. The
converter is **deleted**. What replaced it is 200 lines that call Blender and then
do the *game* work:

```
tools/blender/fauna_build.py
```

- scales every animal to its real height in metres (a rat is 0.22 m, a horse 1.6 m)
- puts its feet on the origin
- exports GLB with skin, UVs and the pack atlas
- writes `assets/fauna/manifest.json` — height, footprint, triangle count, biome,
  temperament, sound

## 3. The living world — 20 species, from zero

Before this pass there was **no animal asset anywhere in the repository**. Now:

| Species | Tris | Height | Where it lives |
|---|---|---|---|
| Rat | 4004 | 0.22 m | gutters, alleys |
| Pigeon | 3512 | 0.32 m | ledges, awnings |
| Cat | 1772 | 0.26 m | walls, skips |
| Dog / Shiba / Husky | 1392–1950 | 0.55 / 0.40 / 0.60 m | tied at the kerb |
| Chicken | 2904 | 0.42 m | yards |
| Frog | 4920 | 0.09 m | drains, puddles |
| Bunny | 8284 | 0.20 m | park edge |
| Birb | 5704 | 0.22 m | park, flocks |
| Fox | 1848 | 0.38 m | park |
| Wolf | 1962 | 0.80 m | outskirts |
| Deer / Stag | 2098 / 3670 | 1.10 / 1.35 m | outskirts |
| Alpaca / Donkey | 2060 / 2000 | 1.00 / 1.25 m | outskirts |
| Cow / Bull | 2450 / 2418 | 1.40 / 1.55 m | outskirts |
| Horse / HorseWhite | 2182 | 1.60 m | outskirts |

**59,232 triangles for all twenty** — less than one of the old hand-built cars.

Plus `capivara` and `garca` (capybara, heron) in the kit-cidade pack, which are
correct for a Brazilian river city and are already on disk.

### The behaviour layer — `src/fauna.js`

Not decoration. Four states, one distance test, and three rules:

1. **They react to the player, not to a clock.** A rat bolts when you are three
   metres away. A *running* player is heard from 1.7× further than a crouched one,
   using the same noise value the guards use — so the world agrees with itself.
2. **Cheap by construction.** One `InstancedMesh` per species, one draw call.
3. **Sound is part of the species.** Each declares its call; it fires on state
   change, not per frame.

**7 tests, all passing** (`test/fauna.test.mjs`): habitat coverage, no-life-without-
floor, crouched-vs-running detection, flee direction, seed determinism, drift
bounds, PRNG uniformity.

## 4. The street got a real kit

`kit-cidade` turned out to be a **129-model CC0 Brazilian city kit**, and the 35
models already on disk were a partial copy of it. Hospital, school, police station,
the entire modular road system, the vehicles — all were missing. 109 models added.

Then KayKit City Bits: 41 models, **one material and one 19.9 KB atlas each**, so a
whole block renders in a handful of draw calls. That is the iPhone answer.

`docs/previews/assets/street.png` — textured windows, storefront awnings, roof
water towers, painted lane markings, a police cruiser. **7,960 triangles for all
twelve objects.** Compare `docs/previews/city/07-street-north.png`, which is the
same street as flat grey boxes.

## 5. The cast

KayKit's body kit: one 23-bone `Rig_Medium`, 19 swappable parts, **142 animation
clips**, and materials *named* `skin`/`hair`/`shirt`/`trousers`/`boots` so a
character is a list of parts plus a colour map.

`docs/previews/assets/characters.png` — six people from one body: Marcus in
charcoal, Sade in red, a collector in grey, a vendor in gold, an old man with white
hair, a kid in blue. **11.5–12.4 K triangles each.** That is the crowd Cinder Lane
never had.

## 6. The purchase break has motion now

`docs/previews/assets/anim.png` — four clips from the one rig: walk, punch, hit,
death. The five-frame storyboard I owed you is fully animatable:

| Beat | Clip |
|---|---|
| reach in | `Rummage` |
| take it | `PickUp` |
| break it | `Melee_Unarmed_Attack_Punch_A` |
| recoil | `Hit_A` |
| leave | `Dodge_Backward` |

142 clips across 9 sets, CC0, one skeleton.

## 7. The full product audit

`docs/LEVERAGE_product_audit.md` — every element, read from source this pass:

- **2 fonts only** (Bebas Neue, Inter), full size/weight/tracking table for 15 roles
- **21 colour literals**, 6 real tokens, all contrasted (15.1:1 paper, 5.9:1 steel,
  8.4:1 tidal, 9.6:1 amber, 6.4:1 signal) — and the 15 inline ones that break it
- **every button**, with its size and its defect
- **every duration**, 12 of them
- **22 audio files**, and the finding that there is no footstep, ambience or music
- **142 animations**, named
- the 30 s placeholder shot

## 8. Defects fixed

1. `game/main.gd` — `call_completed` now connected. The Godot opening ran out into
   a black frame with no way forward; that is now a real hand-off.
2. `index.html` — **`<dt>Gamepad</dt>` was still being rendered** on the first
   screen a player sees, after the controls sheet was rejected for exactly this.
   Removed.
3. `index.html` — the touch overlay was `aria-hidden`, hiding the only controls a
   phone player has. Now a labelled group.
4. `index.html` — "Press Esc or click Resume" → "Tap Resume".
5. `style.css` — `viewport-fit=cover` was set with **no `env(safe-area-inset-*)`
   anywhere**: buttons sat under the home indicator. Now inset.
6. `style.css` — **zero `:focus-visible` rules**; there are now two.
7. `feel.js` — `detect()` claimed a gamepad because `getGamepads` *exists* (it does
   on iOS and returns nulls), and claimed haptics on iOS, which has no Vibration
   API. Both now truthful.

## 9. Verified

- `npm test` → **562 / 562 passing**
- `node tools/browser-smoke.mjs` → **PASS**, no page errors
- every preview in `docs/previews/assets/` rendered from the real assets

## 10. Still open — honestly

| # | Not done |
|---|---|
| 1 | **No map**: no waypoint pin, route line, mission marker, destination icon |
| 2 | **Title is not behind characters** — it fades to 16%, which is not the same thing |
| 3 | No footstep, ambience, foley or music of any kind |
| 4 | Animals are not yet placed in the live scene (module + tests done, wiring next) |
| 5 | 30 s placeholder establishing shot |
| 6 | Pause glyph is `II` |
| 7 | No facial animation on any character |

Items 1 and 2 are the two blockers against your spec.
