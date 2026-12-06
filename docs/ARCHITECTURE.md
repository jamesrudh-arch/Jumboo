# ARCHITECTURE

## The one rule

Every system is a service with an explicit owner, a typed interface, and a test. Nothing reaches
into another system's internals. If two systems need to talk, there is a signal or an interface
between them, named in this document.

## Why this document exists first

The Constitution's Mandate 29 says interfaces and schemas are defined *before* mass production,
because retrofitting a shared world-state service after six districts have been built means
rewriting six districts. So the coordinate system, the world-state contract and the save schema
are fixed here, now, before any content is authored against them.

## Engine constraints that shaped the design

Measured, not assumed (`research/R02_ENGINE.md`):

- No `GLTFDocument` → models arrive as OBJ, loaded by `game/core/obj_mesh.gd`
- No MP3, no Ogg → WAV only, so audio is streamed per district and kept short
- GPUParticles silently draw nothing under `gl_compatibility` → **CPUParticles3D only**
- Draw calls under 200, frame time under 16.6 ms, visible nodes under 2 000

## Directory layout

```
game/
  main.tscn / main.gd      boot, opening sequence, scene handoff
  core/                    services with no game-specific content
  world/                   city generation, districts, streaming, landmarks
  actors/                  player, NPCs, vehicles' occupants, animals
  combat/                  combat resolution, weapons, damage
  vehicles/                driving, physics, traffic
  ui/                      screens, HUD, map, phone
  audio/                   buses, music, sfx dispatch
  data/                    JSON content: districts, missions, NPC roles, economy
  art/                     cooked models and textures
```

## Coordinate system — FIXED, never renegotiated

Units are metres. Y is up. The city is laid out in the XZ plane.

| Property | Value | Reason |
|---|---|---|
| City extent | 3 200 m × 2 400 m | walkable across in ~9 min at 5.6 m/s sprint; districts are minutes apart, matching canon's cross-city missions |
| Origin | city centre, in Central district | every other position is a signed offset |
| Blocks | 50 m × 75 m module | the reference city's African-township plot ratio (R01 §2) |
| Streets | 12 m service, 18–25 m collector | R01 §2: 83 % of real service roads are under 12 m |
| Ground plane | y = 0 at mean low water | low city sits below it, high city above |
| Low city band | y = −4 … −1 m | reference: waterfront land 10–15 m below the city, below 4 m elevation |
| High city band | y = +6 … +26 m | retaining walls and stairs between bands |

Districts are axis-aligned regions of that extent so streaming cells can be computed without
geometry queries.

## Service contracts

### `WorldState` — the persistent world

The single owner of everything that outlives a frame. Every other system reads it; only mission
and interaction code writes to it through its typed methods.

```
time_of_day: float      hours 0..24, advancing at a configurable rate
weather: int            enum, see R04
heat: int               0..5, police pressure
faction_pressure: dict  faction id -> 0..100
district_state: dict    district id -> {condition, incidents, npcs_active}
player_knowledge: dict  fact id -> bool  (what Marcus has LEARNED, not what is true)
world_facts: dict       fact id -> bool  (what IS true, regardless of learning)
flags: dict             mission and activity flags
```

`player_knowledge` and `world_facts` are separate on purpose. Mandate 23 forbids an NPC or the
HUD acting on a fact Marcus has not learned. Anything that reveals information must pass through
`WorldState.learn(fact_id)`, which is the only function that writes `player_knowledge`.

### `CityLayout` — the geometry owner

Generated once from district data, shared by rendering, navigation, the map, and traffic. The
map is therefore derived from the same numbers the player walks on, which is what Mandate 18
requires and what makes map-to-world alignment testable.

### `MissionRuntime` — the mission state machine

Data-driven. A mission is a JSON graph of nodes: `beat`, `objective`, `combat`, `activity`,
`chase`, `call`, `unlock`. Each node declares its completion condition and its checkpoint
policy. Failure and retry are properties of the graph, not special code per mission.

### `AudioDirector`

Owns buses and dispatch. Because audio is WAV-only, it streams per district and holds a budget of
concurrent one-shots, preferring the nearest.

## Status vocabulary

From the Constitution: `NOT STARTED · IN PROGRESS · IMPLEMENTED · VERIFIED ON DEVICE · BLOCKED ·
DEFERRED WITH OWNER APPROVAL`. `IMPLEMENTED` means code exists and runs. `VERIFIED` means a test
exercises it and passes and evidence is filed. `VERIFIED ON DEVICE` requires the named iPhone and
is not claimed anywhere in this repository (see `docs/OPEN_BLOCKERS.md` B-02).
