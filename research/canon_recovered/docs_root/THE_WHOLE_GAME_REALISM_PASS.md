# The whole-game realism pass: what was done, and what is still not

The instruction was that **everything** has to be compared against real life — "npcs,
different types of buildings, different types of vehicles, animals, rodents, birds, roads,
infrastructure, sounds and effects, trucks, bicycles, tricycles, restaurants, clubs,
graffiti, weapons, buttons, gameplay, the controls, and all parts of the game I didn't
mention". This document is the record of that pass, in the order it was actually done, with
what is finished and what is not.

Reference base: **`docs/RESEARCH_THE_REAL_WORLD.md`**. Every dimension, species and material
decision below comes from there, and that document cites its sources.

Renders: **`docs/evidence/detail/`**.

---

## 0. The finding that reordered everything

`GLTFDocument` **does not exist in the engine build that runs this game.** Verified by
running it:

```
SCRIPT ERROR: Parse Error: Identifier "GLTFDocument" not declared in the current scope.
SCRIPT ERROR: Parse Error: Identifier "GLTFState" not declared in the current scope.
```

`tools/package_godot.mjs` also **excludes every `.glb`** from the shipped pack. So:

- None of the Blender work has ever appeared in the game. Not the cars, not the motorcycle,
  not the tricycle. It could not.
- Everything the game actually looks like is built at runtime in GDScript.

This is why the previous passes kept producing "correct" models that the game never showed.
The realism work had to move into the code that renders. That is what this pass did.

Blender remains useful for authoring and for reference renders (see
`docs/evidence/detail/blender-sedan-standalone.png`), and it was run again for this pass. It
is not the shipping path until an engine build with glTF is used.

---

## 1. Buildings — rebuilt

**Was:** one pitched-tile template with a gable, a ridge cap, a chimney — and **two chimney
pots and a black flue mouth on every house**. In a tropical delta city. Three "variants"
that differed only in storey count and door count.

**Now** — four real Port Harcourt housing types, each distinguished by its plan, not its
paint:

| Type | What it is |
|---|---|
| **Face-me-I-face-you tenement** | The dominant low-income urban form. A long box, one or two storeys, single rooms on both sides of a central passage with doors facing each other. One door and one small high louvred window per bay per storey, an external steel stair, a deck and railing along the upper floor. In Port Harcourt this is the **Diobu and Rumuola** form. |
| **Bungalow** | Single storey, rendered and painted, one door. |
| **Duplex** | Two floors for one household, two entrances, squarer and taller. |
| **Estate unit** | Narrow, repeating, in a rendered gated-estate finish. |

**The detail that makes them read** — all of it was absent before:

- **Louvred "jealousy" windows**: eight glass slats each rotated 28°, in a thin dark
  aluminium frame. Never a rectangle of glass.
- **Burglar bars**: vertical welded bars plus two cross rails in front of every opening,
  and a grilled outer security door beside every steel panelled door.
- **Two or three satellite dishes per building**, on poles at the eave, tilted to the
  satellite's azimuth, each with its LNB on a short arm.
- **Rusted corrugated zinc roofing**, with corrugation ribs at 0.30 m pitch, a lapped ridge
  cap, a fascia, an eave gutter and a downpipe. No chimneys.
- **Rust run-off** streaking the render below the eave.
- **Spalling render patches** showing the blockwork.
- **Laundry lines** with real cloth hanging at different lengths.
- **Black plastic water tanks** on four-legged stands.
- **Hand-painted signboards** with raised lettering blocks, because half these buildings are
  shops.
- Block boundary walls with capped piers and gateposts.

Evidence: `docs/evidence/detail/houses-nigerian-types.png`.

**Not done:** the fourth type (estate) is placed off-frame in the evidence shot. Balconies
and shop verandahs on the non-tenement types. Air-conditioning units. Roof tanks on the
houses that lack them. Windows are still panes of coloured glass with slats rather than true
transparent panes, because the studio has nothing behind them to see.

---

## 2. Roads and infrastructure — the gutter, finally

**Was:** carriageway, kerb, pavement, dashed centre line. **No drainage.** The open concrete
V-channel that runs along almost every Nigerian kerb — the single most recognisable piece of
the infrastructure, and the reason these roads flood — was not there at all.

**Now:**

- **Open V-channel, 0.55 m wide and 0.42 m deep**, on **both sides of every road**, with an
  in-situ concrete inner wall, the kerb as its outer wall, standing water at the invert and
  a drift of refuse along it.
- **Gully gratings** every 40 m, with four bars each.
- **Patch repairs** in a different, darker asphalt mix, slightly proud of the surface.
- **Potholes** at the edges of the patches.
- **Manhole and valve covers**, sunken.
- **Ghost markings**: the faded remains of a previous lane line, offset from the current one.

Getting this to be *visible* took two corrections. The first version laid the channel
entirely under the carriageway slab, so the road simply covered its mouth. The second put
the kerb on top of the channel. The cross-section, once corrected, is: carriageway edge →
0.55 m open channel → 0.15 m kerb upstand → 3.4 m pavement.

Evidence: `docs/evidence/detail/road-gutter-cross-section.png`.

**Not done:** overhead power cables and their pole transformers, which are the other
instinctively recognisable thing in a Nigerian street. Zebra crossings and junction
markings. Culverts at road intersections.

---

## 3. The private car — glasshouse and wheels, in the engine that draws them

**Was**, in `game/city/vehicle.gd`:

- A **rim that was a solid metal disc** the size of the whole rim, with **five full-length
  bars laid across its centre**. That is a five-pointed star, not a wheel, and it is the
  reason every car in the game had a toy wheel.
- A **glass box stuck on the outside of the cabin** for the side windows, and no A, B or C
  pillar.
- A wheel arch **1.16× the tyre radius**, leaving a black ring of daylight right round each
  tyre.
- A track 0.78 against a body half-width of 0.91, so the wheels sat visibly inboard.

**Now:**

- **Wheels**: an outer lip, a tapered barrel behind it, **five twin spokes that stop at the
  hub** so the light goes through between them, a centre cap, **five lug nuts**, a
  **ventilated brake disc** with 24 vanes, and a **red caliper** clamped over the disc. Rim
  diameter derived from the real tyre: a 0.33 m radius tyre on a 17" wheel is a 0.216 m rim,
  0.65 of the tyre radius.
- **Glasshouse**: two door glasses and a blacked-out B-pillar each side, inset 6 mm into the
  painted shell; a **raked windscreen** and **backlight** sized by their slant length; bright
  belt trim; roof rails. The cabin loft is the painted structure — roof, pillars and sills
  are the shell itself.
- **Stance**: track raised to 0.855 against 0.91, arch clearance reduced from 16% of the
  radius to a flat 58 mm.

Three attempts failed before this one and the reasons are recorded in the code, because they
are the traps: a pillar placed at the cabin's *maximum* half-width stands off the surface
everywhere else; a screen sized by its horizontal span rather than its slant stands up
through the roof; and a rotation of the wrong sign leans the windscreen forward over the
bonnet. There is now a `_cab_at(spec, z)` that interpolates the cabin's own half-width and
height at any station, and a `_roof_span(spec)` that finds where the roof actually starts.

Evidence: `docs/evidence/detail/car-glasshouse-and-alloys.png`.

**Not done:** door shut lines and the shoulder crease in the in-game car (the Blender
builder has them). Mirrors and handles are still the old simple parts. The front and rear
ends are unchanged from the previous pass.

---

## 4. The rest of the road — kekes, okadas, bicycles, buses, lorries

**Was:** three car bodies — saloon, hatch, van — from one lofted recipe, recoloured four
ways. Every vehicle on the street was the same soft shape in a different paint.

**Now**, in `game/city/fleet.gd`, each at its manufacturer's dimensions:

| Vehicle | Real dimensions used |
|---|---|
| **Keke napep** (Bajaj RE) | 2635 × 1300 × 1710 mm, wheelbase 2000 mm, four seats, handlebar, drum brakes, 8 L tank, 348 kg. Scooter nose, single steered front wheel, hard canopy, bench three abreast, cargo boot. |
| **Okada** (Bajaj Boxer 100 / CT 100) | 1945 × 770 × 1072 mm, wheelbase 1235 mm, seat height 678 mm, 2.75-17 / 3.00-17 tyres. Carrier rack with a pad, crash bar, pillion footrests, chrome silencer, and the hand-painted slogan on the rear mudguard. |
| **Bicycle** | 1.75 m, 0.335 m wheels, 28-spoke, diamond frame, saddle, chainring, rear carrier and mudguards — a working bicycle, not a toy. |
| **Danfo** | Toyota Hiace / Nissan Urvan class: 4.70 × 1.70 × 1.98 m, black waist stripe, three side windows, sliding doorway dark, route board behind the screen. |
| **Canopy pickup** | 5.33 × 1.84 × 1.82 m with the tubular canopy frame over the bed — four hoops and two rails. |
| **Molue** | 9.20 × 2.45 × 3.40 m on a 911-class chassis: locally built passenger body, **no windows**, a single rail where a window would be, wire mesh over the driver's cab, a roof destination board, a rear ladder, twinned rear wheels. |
| **Container lorry** | 12.0 × 2.50 m cab-over with a 40 ft container, big mirror arms, exhaust stack. |

**Traffic now draws from a weighted real-world mix** — 30% danfo, 26% keke, 18% okada, 14%
private car, 6% pickup, 4% hatch, 2% lorry — instead of six recoloured saloons, and there
are nine vehicles rather than six.

Evidence: `docs/evidence/detail/fleet-keke-okada-bicycle-danfo-pickup-molue.png`.

**Not done:** the molue and lorry are not yet given the loose load, the roof rack or the
painted slogans that individualise real ones. No articulated trailer. No bus stops.

---

## 5. Roadside economy — restaurants, kiosks, containers, stalls

Built new in `game/city/roadside.gd`, from the street-trading survey: **kiosk 17.9%, open
shed 9.5%, covered display table 13.4%, informal shop 21.2%, market umbrella 15.6%, metal
container 21.2%**, and in materials steel 30.2%, timber 22.9%, sandcrete block 20.7%,
tarpaulin 15.1%.

- **The buka.** A tarpaulin-and-rusty-zinc shack, because that is what a buka is. The food is
  **served from enamel pots displayed out front** — three pots, lids ajar, spoons standing in
  them, a stack of plates — on a timber counter at 1.0 m, because that is where a person's
  hands are. A firewood fire on three stones with a pot on it, and a **column of smoke**,
  because the smoke is how you find a buka. Timber benches and a table. A hand-painted
  **FOOD IS READY** board out on the street.
- **Shipping-container shops**: 6.06 × 2.44 × 2.59 m, **21 corrugation ribs** down each side,
  top and bottom rails, corner castings, the lock rods, a half-rolled shutter with a dark
  interior and stock on the counter, a painted sign over it.
- **Timber kiosks**: 2.4 × 1.8 m, a shutter propped open as a counter on two struts, a
  fascia with raised lettering, a bulb on a wire underneath.
- **Market umbrella stalls**: 2.2 m across, eight gored panels alternating in shade, eight
  ribs, a table behind it with produce trays and stacked bowls.
- **Open sheds**: a corrugated roof on six posts, a work bench, a roasting fire with logs.
- **Display tables**: a tarpaulin over a plank table on two poles, wares in rows.

They are **placed along the real road grid** by `build_kerbside()`, on the pavement, facing
the carriageway, at two-thirds occupancy — deterministic from the position, so the same
stall is in the same place every boot.

Evidence: `docs/evidence/detail/roadside-buka-containers-kiosks-stalls.png`.

**Not done:** the clubs and bars. Port Harcourt's night life clusters on Evo Road, GRA Phase
2, and none of it is built — no lounge, no sports bar, no live-music frontage, no neon, no
parked cars outside. This is a named requirement and it is not met.

---

## 6. Wildlife, rodents and birds — real species

**Was:** four nameless meshes — `_bird_mesh`, `_bat_mesh`, `_moth_mesh`, `_rat_mesh` —
tinted four colours.

**Now**, the surveyed Port Harcourt species, at their real lengths and plumage:

| Species | Length | Why it is identifiable |
|---|---|---|
| **Pied Crow** *Corvus albus* | 48 cm | Black with a white mantle and breast. 10.79% relative abundance. Walks on the ground around bins, perches on masts and billboards. |
| **Village Weaver** *Ploceus cucullatus* | 15 cm | Breeding male bright yellow with a black face. 10.39%. Its **colonies of hanging woven nests** are built too, because those are the landmark. |
| **Cattle Egret** *Bubulcus ibis* | 52 cm | White, stocky, short neck, yellow bill, long legs. 10.26%. |
| **Northern Grey-headed Sparrow** *Passer griseus* | 15.5 cm | The commonest small brown bird. 5.66%. |

The flock is mixed in the ratio the Choba survey found, and each species keeps its own
length, so a crow reads as three times a sparrow.

Evidence: `docs/evidence/detail/wildlife-port-harcourt-species.png`.

**Not done:** the **rodents and insects** are still the old generic rat and moth meshes —
no house rat, no grasscutter, no bats by species. The egret and crow have no walk or peck
cycle; they fly the same loop as everything else. Gulls, herons, kites and the piapiac are
in the research but not modelled.

---

## 7. Street furniture — not done

`game/city/street_furniture.gd` is unchanged apart from inheriting the studio's new lighting.
`docs/evidence/detail/furniture-before.png` is the current state: a bin is a black cylinder,
a bench is flat slats, a sign is a box on a stick, the bollard has no reflective band. This
is exactly the "crude primitive" bar that was rejected, and it is the next thing to rebuild.

---

## 8. Weapons — not done, and worse than expected

**Weapons are not rendered at all.** `arsenal.gd` names a GLB for each of the twelve weapons,
but the engine cannot load GLB, and nothing else builds a weapon mesh:
`grep -rn viewmodel game/` returns nothing. The only weapon feedback is a HUD label and an
ammo count.

So the weapons exist as data — power, reach, rate, noise, armour pierce, spread, pellets,
burn — and as **no geometry whatsoever**. Twelve weapons need building in GDScript the way
the vehicles now are.

---

## 9. Sound and effects — not audited this pass

`game/assets/sfx/` holds **33 files**, all generic synthesised names (`gun_mg.wav`,
`impact_flesh.wav`, `bird_chirp.wav`, `tyre_screech.wav`, `amb_city.wav`). No provenance
exists for them. What is missing against the research: okada and keke two-stroke exhaust
notes, the keke's characteristic rattle, danfo horns and the conductor's call, buka
chatter and the sound of a mortar, generator hum, church audio at a distance, the gutter
after rain. Not started.

---

## 10. Controls, buttons, gameplay — not audited this pass

The HUD, touch controls, pause menu, compass and minimap were not reviewed against real
reference this pass. `game/ui/touch_controls.gd` and `game/ui/hud.gd` are untouched.

---

## What the pass established technically

- The engine has no glTF. Blender output cannot ship. Any claim that a Blender asset is "in
  the game" is false in this build.
- `game/.capture` enables the diagnostic probes. Without that file every capture run reports
  zero mission state, which is why earlier mission runs looked like they were not working.
- The game boots with all of this in place: a verified run reached
  `MISSION step=1 kind=reach t=26.0 hostiles=0 ... GET TO THE CORNER`.

## What is left, in the order the brief ranks it

1. **Street furniture** (§7) — the rejected bar, still standing.
2. **Weapons** (§8) — twelve weapons with no geometry at all.
3. **Clubs and bars** (§5) — a named requirement, not built.
4. **Rodents, insects and bats by species** (§6).
5. **Sound** (§9) — 33 undocumented generic files.
6. **Controls, buttons, HUD** (§10).
7. **Overhead cables and junction infrastructure** (§2).
8. Then the standing mission requirement: a frame and log proving `mission_completed` fired.
