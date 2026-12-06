# The asset library

## What is here, where it came from, and what is still missing

Every asset in this repository is **CC0-1.0** and every one is recorded in
`assets/SOURCES.json` with its repository, commit, path, licence and size. Nothing here
requires attribution, and nothing here restricts commercial use.

This document exists because "we have assets" is not a useful statement. What matters is
which gaps are closed, which are still open, and what the honest option is for each.

---

## The constraint that shaped everything

The build environment reaches **only** `github.com`, `codeload.github.com`,
`api.github.com`, `registry.npmjs.org` and `pypi.org`. It does not reach
`raw.githubusercontent.com`, GitHub release CDN redirects, Poly Haven's own API,
ambientCG's site, Quaternius, OpenGameArt or any asset marketplace. Node's built-in
`fetch` also cannot verify this sandbox's TLS chain.

That ruled out the obvious route — download from the sites where these assets are
published — and made the actual route: **find CC0 libraries that are mirrored on
GitHub, and pull individual files through the authenticated `gh` API by path.**
`tools/fetch-assets.mjs` does this. Cloning the sources was not an option: the Kenney
mirror alone is 280 MB of zips, and the Poly Haven and ambientCG mirror org runs to
hundreds of gigabytes across its repositories.

253 requests produced 211 files. The whole library, including what was already here, is
155 MB.

---

## What was added

### Sky and light — `assets/sky/` (6.2 MB)

Four Poly Haven HDRIs at 1K: overcast industrial courtyard, Canary Wharf, crosswalk, and
cobblestone street at night.

| file | role |
|---|---|
| `overcast_industrial_courtyard_1k.hdr` | the default sky: flat, grey, North European |
| `canary_wharf_1k.hdr` | the harbour district: towers and water |
| `crosswalk_1k.hdr` | a street-level sky for the lane |
| `cobblestone_street_night_1k.hdr` | the night mix |

**Why an HDRI and not a gradient.** A gradient sky is a background. An HDRI is a
background, a light source, and a reflection map in one 1.5 MB file. It is the only
asset in the project that changes the look of every other asset at once, because wet
tarmac reflecting a real overcast sky is most of what "cinematic" means in a street
scene. It is also the cheapest: one texture, no shadow maps, no bounce passes.

### Street surfaces — `assets/materials/` (31 MB, 47 files)

Fourteen complete material sets, each an albedo + normal + roughness triple at 1K:

| set | use |
|---|---|
| `road-dry`, `road-wet`, `road-north` | three road variants, so the district does not repeat |
| `asphalt` | car parks, yards, the harbour apron |
| `paving-a/b/c` | three pavements — the texture that says "pavement" more than any other |
| `concrete` (×2) | kerbs, walls, bridges, underpasses |
| `brick` (×2) | the older blocks |
| `facade` | windowed street frontage |
| `metal` | shutters, hoardings, containers |
| `sign` | street furniture and the backs of signs |
| `ground`, `grass` | the park, the wasteland, the verges |

**Why 1K and not 2K or 4K.** The same material at 2K is four times the GPU memory and
four times the download, for detail that a phone screen cannot resolve at the distances
this game is played. 1K tiled at three metres covers a pavement with 2,048 device pixels
of detail. The budget goes to having *fourteen* materials instead of three, which is the
choice that actually changes how the city looks: a street built from four materials reads
as a prototype, and a street built from fourteen reads as a place.

### Street furniture — `assets/props/` (36 MB, 10 models)

Poly Haven models, photographed, PBR, correct in millimetres, each with its own 1K
texture set:

`fire_hydrant` · `concrete_road_barrier` · `water_manhole_cover` · `utility_box_01` ·
`power_box_01` · `security_camera_01` · `exterior_aircon_unit` · `WetFloorSign_01` ·
`industrial_wall_lamp` · `flood_lights`

**Why these ten.** A street reads as a street because of what is bolted to it. A hydrant,
a manhole and a utility box at the correct size are the difference between a corridor and
a road, and they are the specific objects the eye checks for without knowing it. Each one
is also small enough to instance many times and light enough to instance cheaply.

### Vehicles — `assets/vehicles/kenney/` (3.3 MB, 28 GLB)

The Kenney car kit, in GLB: hatchbacks, sedans, vans, a delivery flatbed, a garbage
truck, a fire engine, an ambulance, a police car and the rest.

This is the traffic fleet, and it is a **deliberate** choice over a higher-fidelity
alternative. Poly Haven's vehicle collection has exactly one road vehicle (a covered car
under a tarpaulin); everything else is ships. Kenney's kit is 28 vehicles with a
consistent style, consistent scale, and a shared palette, at around 100 KB each. On a
phone, in traffic, at 8 m and moving, that is indistinguishable from a 40 MB truck, and
it lets thirty cars exist at once.

### Audio — `assets/audio/` (4.3 MB, 109 clips)

| folder | contents |
|---|---|
| `foley/` | footsteps on concrete, grass, wood, gravel, snow and carpet (5 each); doors open and close; creaks; cloth; belt handles |
| `ui/` | 35 interface sounds: click, confirmation, error, back, open, close, tick, drop, bong, glitch |
| `impact/` | collisions and glass: impact metal, soft, plate, wood, tin, mining, glass light/medium/heavy/broken |

**Why this matters more than it sounds.** The build had *no sound effects at all*. A city
with no footsteps, no doors and no clicks does not feel empty, it feels switched off.
Footsteps alone — matched to the surface under the player — does more for presence than
another thousand triangles of geometry.

---

## What is still missing, and the honest options

### 1. Crowd variety — the one real gap

The crowd currently wears **one body**: `assets/crowd/body.glb`, the player's own asset
(marcus) decimated to 11,657 triangles, 22 bones, 1.81 m, with six jacket tints.

That is a working, realistic crowd and it is what the brief asked for — pedestrians that
match the player rather than the chibi kit. But one body multiplied by six tints is a
crowd of near-identical people, and the research in `live-city.md` says the fix for
variety is **recombination, not new models** — GTA V does it with 265 bodies and six
variants each; we have one body and six tints.

**The strong option is MakeHuman** (`makehumancommunity/makehuman`, 1,669 stars, CC0
mesh assets, exportable to riggable proxies). It is not a set of characters; it is a
system that generates a human from a set of parameters — height, build, age, sex,
proportions. Run headless, it could produce eight or ten genuinely different bodies with
the same skeleton binding as `body.glb`, and the crowd would stop being one man in six
jackets.

That is a Blender-side pipeline job, not a download, and it is the next asset task.

**The cheap option** is per-instance variation on the existing body: height scaled
1.68–1.90, four gait speeds, shoulder and spine rotation jitter, and a two-tone tint that
lets a jacket and trousers differ. That is already a large visual improvement and costs
nothing. It is the fallback, not the target.

### 2. Trains

There is no train in any reachable CC0 source found so far. Kenney's kits are all road
vehicles; Poly Haven's transport models are ships.

**The honest answer:** build it. A train is a box on rails with a cab — the least
modelling of anything in this document, and it will read correctly at the distance a
train is ever seen (a viaduct 60 m away, moving). It does not need an asset; it needs
one afternoon and the steel material that is already in `materials/metal`.

### 3. Engine and traffic ambience

Kenney has no engine loops, no rain, no city murmur. The library has footsteps, impacts
and UI, but nothing that plays continuously under the street.

**Options, in order:** synthesise it (an engine loop is a filtered sawtooth with an
LFO on the pitch — forty lines of Web Audio, and it is *tunable* to the car's speed,
which a recording is not); or use `maximilianfeix/plinkfx` (CC0, 180 SFX defined as code,
91 stars) and its WAV/OGG CLI; or accept that traffic is heard through its horns and
tyres rather than a bed.

### 4. Glass and window materials

`materials/facade` covers windowed frontage as a flat texture. There is no real
refractive glass, and on a phone with an HDRI there is no need: the correct answer for a
window at 10 m is a dark tinted material with the HDRI as an environment map, which
costs nothing and looks better than a refraction shader that the tile-based GPU cannot
afford.

---

## Licences in full

| source | licence | files |
|---|---|---|
| Poly Haven (sky HDRIs, props) via `zuujis-cc0` | CC0-1.0 | 74 |
| ambientCG (materials) via `zuujis-cc0` | CC0-1.0 | 47 |
| Kenney (audio, vehicles) via `ETdoFresh/kenney.nl` | CC0-1.0 | 109 |
| Grab3D Casual Man (`marcus.glb`, `crowd/body.glb`) | CC0 | 2 |
| KayKit city and character kits (already present) | CC0 | 41 + 35 |

**All CC0-1.0.** No attribution required, no commercial restriction, no share-alike.
`assets/SOURCES.json` holds the per-file record; re-running
`node tools/fetch-assets.mjs` regenerates it and skips anything already on disk.
