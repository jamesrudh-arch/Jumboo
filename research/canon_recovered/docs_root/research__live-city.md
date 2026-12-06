# How the city breathes

## A study of ambient life in the reference games, and what LEVERAGE does differently

This is the research the live city will be built from. It is not a survey of what
these games look like; it is an account of the *machinery* underneath the look, why
each machine exists, where each one fails, and what that means for a phone game that
has to run on one hand and still feel inhabited.

The conclusion up front, because it changes the design: **every game in this list
fakes its crowd, and the ones that feel most alive are the ones whose fakery is
best hidden, not the ones with the most people.** Rockstar runs twenty to thirty
pedestrians on a busy Los Santos pavement and it feels like a city because none of
them is ever seen arriving. Cyberpunk runs hundreds and feels thinner. That is the
lesson, and it is the opposite of the instinct to add more bodies.

---

## 1. Grand Theft Auto V — the streaming illusion

### What it does

Traffic and pedestrians run on a **node network** laid invisibly over the roads.
Each node stores the rules of its stretch — speed limit, lane count, road class —
and NPC cars follow the nodes like rails rather than negotiating space. At junctions
they mostly choose at random and react only to whatever is directly in front of them
[2]. Pedestrians are placed against the same network, on pavements, with a small set
of behaviours: walk a route, react to the player, flee.

The population is not simulated at a fixed density. It is **streamed around the
player**: bodies are created ahead of the camera and destroyed behind it. Rockstar's
own trick for hiding this is to spawn where the view is occluded — around a corner,
behind a building, on a perpendicular street — so the creation is never on screen
[10][4].

### Why it works

Three decisions, and none of them is about fidelity.

1. **Bodies are cheap and the rules are shared.** There are around 265 base pedestrian
   models in GTA V, each with six appearance variations [6]. The variety comes from
   recombination, not from unique assets. The same is true of cars: the engine keeps a
   small pool of vehicle models loaded and recycles them, which is why a street can
   show you four of the car you are driving [1]. What looks like variety is a
   combinatorial explosion from a small set.

2. **The spawn ring is the illusion.** Because bodies appear and disappear out of view,
   the player never sees the edge of the simulation. The mental model is "the city
   continues"; the reality is "the city exists in a 80-metre ring."

3. **Behavioural heuristics instead of planning.** Pedestrians do not plan. They hold a
   direction, avoid a small radius, and respond to a table of stimuli: a gunshot, a
   car horn, a body on the ground, the player sprinting at them. The emergent
   "personality" comes from the combination of simple rules over many agents, not from
   any one agent being clever [3].

### Where it fails, and what to steal from the failure

The traffic is genuinely bad at junctions. Cars do not predict; they respond to the
player's *instantaneous* direction, which is why they swerve into a turn that was never
going to hit them [3]. Speeds also change when a car crosses from the fake physics at
distance into the real physics up close, so a gap that looked safe closes at half speed
[3]. Players notice, and they have been noticing since 2013.

**The lesson for LEVERAGE:** a junction is where a traffic system is judged, because
it is the only place where two agents' intentions are both visible. Everywhere else,
a car following a lane is a car following a lane. If the budget for "smart" exists, it
belongs at intersections and nowhere else.

### The density numbers worth knowing

| | NPCs visible | crowd draw distance |
|---|---|---|
| GTA V, PS3 | ~20–30 | 50–80 m |
| GTA V, PS4 | ~30–50 | 80–120 m |

[4]

Twenty to thirty people is a *busy* pavement. That is the target, and it is smaller
than it feels when you are playing.

---

## 2. Cyberpunk 2077 — the cost of density

### What it does

Night City pushes far more bodies than Los Santos, and the game is honest about the
bill: **Crowd Density is the single most demanding CPU setting in the game**, and
dropping it from High to Medium removes roughly 35% of the pathfinding work [3]. Each
pedestrian is an active agent with navigation queries, behaviour-tree ticks, perception
checks, animation blending, collision and skinning [7]. In the densest districts —
Watson, Kabuki, Corpo Plaza — that costs 12–18 fps [1].

### Why it works, and why it does not

It works as spectacle. It does not work as *life*, and the consensus is unusually
harsh: pedestrians "scatter like roaches" but move in "wonky congas," pathfinding
creaks under density, and the crowd is rated "pretty but puppet-like" [5].

The design lesson is precise: **density without intent reads as a crowd simulation,
not as a city.** A hundred people all walking the same way down a pavement is less
convincing than eight people doing eight different things.

What they later added is exactly the correction: pedestrians visibly carrying props —
phones, cigarettes, bags, cans, umbrellas, tablets — and those props appearing for
nearby players too [2]. It is a small change with a large effect, because a person
holding a phone is a person with somewhere to be.

**The lesson for LEVERAGE:** one prop in a hand is worth ten bodies on a pavement.
And on a phone, where a hundred bodies is not an option, props and intent are the
*only* lever that exists.

---

## 3. Red Dead Redemption 2 — the ecosystem

### What it does

RDR2 runs roughly 200 animal species, and the animals are not decoration; they have
temporal routines, habitats, and relationships with each other. Deer and elk are most
active at dawn and dusk; wolves, cougars and boar at night; bison through the day.
Animals retreat into dense tree cover when they are resting, and the modding community's
overhauls reproduce this behaviour because it is what makes the world read as real
[2][6].

The spawn system is explicitly *not* random:

- Animals never spawn **visibly**, and never within a minimum distance of the player —
  the well-regarded overhauls put that floor at 60 m, with occasional herds at 220–300 m,
  again out of sight [2].
- A spawn point is a *set* of possible animals, not one animal: a moose point may give
  an elk, a moose, or a horse, male or female, and a coordinated group of points will
  only produce one or two at a time [3].
- Population is capped per species per area — deer at 10, elk at 8, wolves at 5 — and
  each species occupies only part of its territory at any given moment, changing daily
  [2].
- Herbivores move toward water when their active hours begin. Wolves, cougars and bears
  actively hunt nearby prey. Wolves and coyotes howl between dusk and dawn, and **the
  howl comes from a pack that actually exists in the world**, with other members
  answering [2].

### Why it works

The ecosystem is legible. You can learn it, and learning it rewards patience. The
howl that comes from a real pack is the single best idea in the whole design: it turns
an audio cue into *information about the simulation*, and it costs nothing but a
position lookup.

**The lesson for LEVERAGE:** the strays and the birds should not be spawned noise.
A dog in an alley should be a dog that is *there*, that has been there, that will
still be there when you come back. A pigeon flock should lift when a car passes and
settle again. One animal whose behaviour is readable is worth twenty spawned at random.

### The spacing rules to copy

| rule | value |
|---|---|
| minimum spawn distance from player | 60 m |
| herd spawn distance | 220–300 m |
| species active hours | dawn/dusk, night, or all day |
| per-species cap in an area | 5–10 |

[2]

---

## 4. The GTA 2 problem — and the honest engineering underneath the genre

One of the most useful documents found in this research is not a Rockstar design
memo. It is a developer's issue tracker for an indie GTA-2 tribute, stating the
target as **"GTA 2 never shows an empty street: 8–15 pedestrians and 3–6 moving cars
on every screen"**, and diagnosing their own build as having "120 walkers and 105
traffic cars for the whole town, **2 walkers and 0 cars within 30 m** of the player"
[9].

That is the exact failure mode of a simulation that is *correct* and *dead*: the
counts are right and the player still stands alone. The fix they specify is the
streaming ring — spawn in a ring just outside the view, despawn beyond 2.5× the view
distance, and keep the *targets* attached to the player rather than to the map [9].

**The lesson for LEVERAGE, and the reason the old build failed:** the previous street
had a crowd in the data and an empty lane in the picture. Density that is not attached
to the camera is density the player never sees.

---

## 5. The spawn rules that every good implementation shares

Across GTA V, the GTA 2 tribute, Immersive Santos and the RDR2 overhauls, the same
rules appear, and they are worth stating once as a specification:

1. **Never spawn in view.** Either outside the frustum, or behind solid geometry that
   occludes the point. The Immersive Santos mod accepts an on-screen spot only when a
   building, wall or hill blocks it [7].
2. **Never spawn close.** A floor of 40 m is typical for people, 60 m for animals
   [7][2].
3. **Validate after creation.** Check the point is not inside geometry, not under the
   map, not floating, and that collision is loaded and the feet are on the ground.
   Anything that fails is removed on the spot [7].
4. **Trickle, do not land.** Spawn across a spread of positions and at a limited rate
   per tick, so a crowd arrives rather than appearing [1].
5. **Despawn further than you spawn.** The despawn distance must exceed the spawn
   distance or bodies are removed as they arrive [1].
6. **Weight by place.** A downtown pavement gets the full ceiling, a small town half,
   an industrial yard a rare walker, a forest nobody [1].

---

## 6. What this means for a phone game

The constraints are severe and they are not negotiable: an iPhone GPU, a 500k triangle
budget as the working ceiling, and a game that must hold a readable frame rate or it is
not a game.

The reference games solve density with bodies. **This game has to solve it with
behaviour,** and the research says that is the better trade anyway:

- Cyberpunk proves density alone reads as a puppet show [5].
- GTA V proves twenty-five people is a city if none of them is seen arriving [4].
- RDR2 proves a pack that howls from a real position is more present than fifty animals
  scattered at random [2].

So the design is:

**Population target.** ~24 pedestrians within 45 m, never fewer than 8 in view on the
main lane. For comparison, GTA V's busy pavement is 20–30 [4] and the GTA 2 tribute's
target is 8–15 on screen [9]. Both are inside a phone's budget with an 11.7k-triangle
body and 22 bones.

**One body, many people.** The crowd wears the player's own asset —
`assets/crowd/body.glb`, marcus decimated to 11,657 triangles and 22 bones at 1.81 m.
Identity comes from six jacket tints multiplying the authored texture, plus per-person
gait speed, height jitter and heading. This is GTA V's recombination trick [6] applied to
a single mesh: the variety is in the parameters, not the assets.

**Intent over count.** Every pedestrian gets a reason to be on that pavement — going to
a stall, waiting at a crossing, watching a phone, carrying a bag, walking a dog. The
prop-in-hand idea from Cyberpunk [2] and the group-standing idea from Immersive Santos
[7] are the highest-value details available at this budget.

**Props are the luxury that reads.** A bag, a coffee, a phone, an umbrella in the rain.
At 1,000 triangles each these are the cheapest realism in the project.

**Animals with positions, not spawns.** Strays and birds follow RDR2's rule: they exist,
they have a home, and their sound comes from where they are [2]. A dog that barks from a
spot you can walk to is better than a bark randomised in the mix.

**Traffic that is honest about its limits.** Node-following with gap-following, which is
GTA V's model [2], but with two additions the reference games lack: **predictive gap
checks** at junctions, which is the documented GTA V failure [3], and **no speed
discontinuity** between near and far simulation — the second documented failure [3].

**The spawn ring.** Everything spawns out of view beyond 40 m, is validated on creation,
trickles in, and despawns beyond 2× the view distance. The ring is attached to the
camera, not the map, which is the specific failure the old build shipped [9].

---

## 7. The upgrade list

Things the reference games do not do, or do badly, that this game can do:

1. **Predictive junction yield.** Check where a car *will* be, not where it is pointing.
   Fixes the single most-complained-about behaviour in GTA V traffic [3].
2. **Consistent simulation speed across the LOD boundary.** No half-speed handoff [3].
3. **Crowd memory.** Remember that a pedestrian was scared ten seconds ago and let them
   stay scared, or look back. GTA V forgets instantly; RDR2's animals remember [2].
4. **Sound that has a position.** Every animal call and every car horn comes from a
   world position, and is quieter behind a building. RDR2 does this for wolves [2];
   almost nothing does it for a city.
5. **A reactive street.** Pigeons lift from a car, a dog barks at a sprinting player, a
   vendor shouts when you knock the stall, wet pedestrians run for awnings in rain.
6. **Footstep surfaces that match the ground.** The asset library now has footsteps on
   concrete, grass, wood, gravel, snow and carpet. The pavement, the park and the
   stairwell should not sound the same, and no GTA has ever done this for pedestrians.
7. **The phone's own voice.** The UI audio here is Kenney's interface set, chosen for
   consistency: every tap is the same family of click, so the phone feels like an object
   rather than a web page.

---

## 8. Sources

1. HumaLike — Ambient NPCs (spawn/despawn distances, density by zone, extras budget).
   https://docs.humalike.com/ai-npc/ambient-npcs
2. GTA 6 traffic AI: the patent and leaked file explained (GTA V node network, junction
   behaviour, vehicle memory pool). https://gta6cartel.com/news/gta-6-traffic-ai
3. GTA V Traffic AI is terrible — video proof (junction prediction failure, speed
   discontinuity at the LOD boundary). https://gtaforums.com/topic/854468-gta-v-traffic-ai-is-terrible-video-proof
4. GTA 6 console limitations — NPC density and draw distance table for GTA V PS3/PS4.
   https://gta6index.com/news/gta-6-console-limitations-npc-rendering-tricks/
5. The persistent glitch: Cyberpunk 2077's NPCs (crowd-density CPU cost, "puppet-like"
   consensus). https://www.indiekings.com/2025/12/the-persistent-glitch-cyberpunk-2077s.html
6. Pixel-wise Crowd Understanding via Synthetic Data (265 GTA V pedestrian models, six
   appearance variants each, 256-agent cap). https://arxiv.org/pdf/2007.16032
7. Immersive Santos V4.1 (spawn validation rules, occlusion checks, density by area,
   group behaviour). https://gta5mod.net/gta-5-mods/scripts/immersive-santos-v1-1/
8. T.W.O. — True Wildlife Overhaul (species activity windows, 60 m minimum spawn, herd
   distances, howls from real packs). https://www.nexusmods.com/reddeadredemption2/mods/8215
9. "Feels like GTA 2" issue F-2 — the density target and the streaming-ring diagnosis.
   https://github.com/alexanderop/geretsried-gta/issues/2
10. GTA Forums — traffic spawning observation (spawn on perpendicular streets hidden by
    buildings). https://gtaforums.com/topic/834363-has-rockstar-ever-addressed-the-fact-that-the-traffic-deliberately-cut/page/3/
11. Cyberpunk 2077 best graphics settings (crowd density as the largest CPU lever; per-NPC
    cost breakdown). https://targetfps.com/games/cyberpunk-2077/
12. OPEN//77 devblog — crowd props (phones, cigarettes, bags, umbrellas) as the later fix.
    https://open2077.net/devblog/2026-10-09-living-crowd-and-world-tools
