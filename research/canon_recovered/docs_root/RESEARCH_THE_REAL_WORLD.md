# Research: the real world this game is set in

The standing brief is that **everything** must be compared against real life — vehicles,
buildings, wildlife, rodents, birds, roads, infrastructure, sounds, effects, trucks,
bicycles, tricycles, restaurants, clubs, graffiti, weapons, buttons, controls, gameplay.
This document is the reference base for that. Every number here is either from a
manufacturer specification, a peer-reviewed survey, or a named primary source; nothing in
it is "about right".

The setting is **Port Harcourt, Rivers State, Nigeria** — the brief's real city, the oil
capital, on the Bonny River. Port Harcourt is the fourth most populous Nigerian city, about
3.8 m urban population as of 2025, and its named districts include Old GRA, New GRA 1–5,
Diobu, Rumuola, Rumuomasi, D-Line, Elekahia, Borikiri, Woji, Mgbuoba, Eliozu and Rumuokoro.
[[1]](https://en.wikipedia.org/wiki/Diobu) The districts below are drawn from those names,
not invented.

---

## 1. Housing — what a Port Harcourt street actually contains

Four housing forms dominate, and they are **not** interchangeable. Each has its own
footprint, plan depth, storey count, window type, roofing and weathering.

### 1.1 Face-me-I-face-you (the tenement)

Formally a *tenement building*; historically the *Brazilian house* in Lagos. A long box of
single rooms lined up **on both sides of one central passage**, each door directly opposite
another, so that when a resident emerges in the morning the first person they see is the
neighbour emerging from theirs.

- One or two storeys. Rooms barely big enough for a bed and a wardrobe.
- A shared communal kitchen at the far end of the block, and shared toilets and bathrooms
  used by twenty to thirty people.
- In the South-South and Niger Delta — **Port Harcourt, Warri, Benin City** — the form is
  firmly rooted in the low-income districts around the industrial and commercial life of the
  oil economy. In Port Harcourt specifically: **Diobu and Rumuola**.
- The service building (kitchen and bathrooms) sits **separately behind** the main house,
  across a yard. [[2]](https://www.bloomberg.com/news/features/2022-05-05/the-history-and-design-of-lagos-face-me-i-face-you-homes) [[3]](https://en.wikipedia.org/wiki/Face-me-I-face-you) [[4]](https://peegeen.com/pidgin/face-me-i-face-you/)

### 1.2 Bungalow

Single-storey detached house, the aspiration of a middle-class family: sitting room, dining,
kitchen, two to three bedrooms, and often a **BQ (boys' quarters)** — a small separate unit at
the back for domestic staff or extended family. BQ usually shares the main house's borehole,
water tank and gate. [[5]](https://shortrent.app/blog/nigerian-apartment-types-explained)

### 1.3 Duplex (terraced / semi-detached / fully detached)

Two floors for **one household** with internal stairs — not two stacked flats, which is what
"duplex" means in North America. Terraced shares both side walls and is the cheapest and most
common format in new estates; semi-detached joins one neighbour; fully detached stands in its
own compound with parking and usually a BQ. A **maisonette** is a two-floor unit with its own
entrance inside a larger building. [[5]](https://shortrent.app/blog/nigerian-apartment-types-explained)

### 1.4 Gated estate

Proliferated across Lagos, Abuja and Port Harcourt over the last two decades — security, steady
power, shared green space, service charges. Physically: a high rendered boundary wall, a steel
gate, a gatehouse, and identical houses on a private road.

### 1.5 The details that make these read as real

These are what the current facades are missing entirely. Taken from the reference photographs
in `image-search/face-me-i-face-you-tenement-building-nig-*.jpg` and
`image-search/port-harcourt-nigeria-street-scene-roads-*.jpg`, read directly:

- **Louvre / "jealousy" windows** — horizontal glass slats in a metal frame, angled to admit
  air and block sightlines. Ubiquitous. Never a plain rectangle of glass.
- **Burglar bars** — welded steel grilles or decorative wrought-iron over every ground-floor
  opening, plus window security mesh.
- **Multiple satellite dishes** — 60 cm–1.2 m offset dishes, often two or three per building,
  plus a terrestrial aerial. Mounted on poles at the eaves and on the roof.
- **Rusted corrugated-zinc roofing** with overhanging eaves and exposed timber or steel purlins;
  the eave line is uneven and streaked with rust run-off down the render below.
- **Spalling render and water staining** — the wall under the eave is darker and stained, and
  patches of render have fallen off to show blockwork.
- **Laundry lines** strung across the yard between poles, with real cloth hanging.
- **Patched concrete yard** — repair patches, a broken slab, gravel piles, a black plastic
  water drum, buckets.
- **A bicycle leaning against a wall**, sandals at a door.
- **External steel stair** on two-storey tenements.
- **A hand-painted signboard** over a shop front, and a separate "FOOD IS READY" board for a buka.

---

## 2. Vehicles

### 2.1 The private car

A sedan-class car is ~4.7–4.9 m long, 1.80–1.84 m wide, 1.44–1.46 m tall, 2.80–2.82 m
wheelbase, ~0.33 m tyre radius, wheels at the corners. See
`tools/blender/vehicle_detail.py` and `docs/THE_DETAIL_STANDARD.md`. The marques in the game
(`Kestrel`, `Vantor`, `Hollis`, `Norva`) are fictional on purpose; the *kinds* are real.

### 2.2 Keke napep — the tricycle

The name comes from **NAPEP**, the National Poverty Eradication Programme that promoted
tricycle transport in the early 2000s. The dominant brands in Nigeria are **Bajaj, TVS,
Piaggio and Daylong**; the reference vehicle is the **Bajaj RE**.

| Spec | Bajaj RE 4S | Source |
|---|---|---|
| Length | **2635 mm** | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Width | **1300 mm** | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Height | **1710 mm** | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Wheelbase | **2000 mm** | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) [[7]](https://wanhoo-motor.com/product-news/tuk-tuk-bajaj-keke-passenger-guide/) |
| Engine | 200–236 cc, 4-stroke, forced air-cooled | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Seats | 4 including driver | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Kerb weight | 348 kg (gross 678 kg) | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Fuel tank | 8 L | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Brakes | drum front and rear | [[7]](https://wanhoo-motor.com/product-news/tuk-tuk-bajaj-keke-passenger-guide/) |
| Steering | **handlebar**, not a wheel | [[6]](https://www.oto.com/en/motor-roda-tiga-baru/bajaj/re/spesifikasi) |
| Top speed | ~65 km/h | [[7]](https://wanhoo-motor.com/product-news/tuk-tuk-bajaj-keke-passenger-guide/) |

Piaggio Ape (Classic 400) for comparison: 3150 × 1490 × 1690 mm, 2120 mm wheelbase, 450 kg
curb. [[8]](https://www.dimensions.com/element/piaggio-ape)

Note the shape consequences: a keke is **short and narrow with a tall cabin** — 1.71 m tall on
a 2.635 m length. The front is a single steered wheel under a handlebar with a small scooter
nose, the cabin has a fabric or hard canopy, the rear bench seats three abreast, and there is
a **cargo boot behind the bench** with a drop-down or open back.

### 2.3 Okada — the commercial motorcycle

Reference vehicle: **Bajaj Boxer 100 / CT 100**, the standard okada.

| Spec | CT 100 |
|---|---|
| Length | **1945 mm** alloy / 1965 mm spoke |
| Width | **770 mm** (752 mm bar) |
| Height | **1072 mm** |
| Wheelbase | **1235 mm** |
| Seat height | 678 mm |
| Ground clearance | 169–170 mm |
| Kerb weight | 108–109 kg |
| Tyres | Front 2.75×17", Rear 3.00×17" |
| Brakes | 110 mm drum front and rear |
| Tank | 9.3–10.5 L |
| Headlamp | 35/35 W halogen |

[[9]](https://en.wikipedia.org/wiki/Bajaj_Boxer) [[10]](https://motopowerng.com/p/bajaj-boxer-100-motorcycle/) [[11]](https://www.bajajauto.com/pdf/ct-100-110.pdf)

Okada-specific fitting, which is what distinguishes it from a showroom bike: a rear luggage
rack or carrier pad, a crash bar / leg guard, a pillion step, and often a hand-painted
"NO BODY GO DIE" or route slogan on the rear mudguard. The rider wears a helmet; the pillion
often does not.

### 2.4 Danfo — the yellow minibus

Informally any small commuter bus; in Lagos the **Volkswagen Kombi/Transporter**,
**Toyota Hiace**, **Nissan Urvan** and **Mitsubishi L300** are the classic bodies, with extra
seat rows fitted for 14–18 seats. A danfo typically lacks side mirrors, some lights, and is
in poor paint. Bus conductors hang out of the sliding doorway. [[12]](https://naijachronicles.wordpress.com/2013/02/08/30/)

### 2.5 Molue — the big yellow bus

A **Mercedes-Benz 911** or Bedford flatbed truck chassis fitted with a **locally fabricated
passenger body** — no windows, passengers on bare planks welded to iron bars, no dashboard
instruments, wire mesh around the driver, no mirrors. 47–52 seated, or 29–32 for the small
version. Roof height measured at 175–200 cm; handrail at 163–186 cm; aisle width 39–63 cm.
[[13]](https://go.gale.com/ps/i.do?id=GALE%7CA183858247&sid=googleScholar&v=2.1&it=r&linkaccess=abs&issn=00019933&v=AONE&sw=w) [[14]](https://www.researchgate.net/publication/313620581_Ergonomic_appraisal_of_aisles_of_molue_buses_in_Nigeria) [[15]](https://autojosh.com/seperated-by-decades-lagos-state-govt-share-picture-of-molue-and-brt-bus/)

### 2.6 Trucks

The Nigerian road haulage mix: imported used **Mercedes-Benz Actros / 911**, **MAN TGA**,
**Scania**, **Howo** and **Shacman** tractor units; flatbeds loaded with cocoa, cement,
timber or containers; and the **canopy pickup** (Hilux-style) with a tubular frame over the
bed. Trailers are usually 40 ft container skellies.

---

## 3. Roads and infrastructure

- **Asphalt carriageway** with a concrete **V-channel drainage gutter** along the kerb. The
  gutters are almost always **uncovered**, which is why they collect refuse and flood. This
  single feature is the most recognisable piece of Nigerian road infrastructure and the
  current street has none of it. [[16]](https://nigeriaworld.com/columnist/uzokwe/021908.html)
- **Kerb**: precast concrete, 150 mm upstand, with a 300–400 mm flat apron.
- **Manholes and gully gratings**, often missing their covers.
- **Markings**: dashed white centre line, solid edge line, zebra crossings, and the faded
  remains of previous markings showing through.
- **Potholes and patch repairs** — asphalt patches of a different, darker mix; alligator
  cracking around them.
- **Overhead** — sagging bundled power cables on concrete or timber poles, transformers on
  poles, and a nest of cables at every junction.
- **Roadside**: timber kiosks, metal shipping-container shops, sheds, covered display tables,
  and big market umbrellas. A surveyed sample of street trading in Osogbo put the split at
  kiosk 17.9%, open shed 9.5%, covered table 13.4%, informal shop 21.2%, market umbrella 15.6%,
  metal container 21.2%. Construction materials: steel 30.2%, timber 22.9%, sandcrete block
  20.7%, tarpaulin 15.1%. [[17]](http://article.sapub.org/10.5923.s.arch.201401.05.html)

---

## 4. Food, drink and night life

- **Buka / mama put** — the indigenous street restaurant. Physically almost always a
  **shack**: tarpaulin and rusty corrugated iron, an open canopy tent with plastic chairs and
  small wooden tables, or a timber kiosk. Food is served **from pots displayed in front of the
  room** — the pot is the kitchen, the menu and the rating at once. A hand-lettered
  **"FOOD IS READY"** board goes out on the street when the food is ready. Cooked over
  firewood, which is why there is smoke. Wooden benches, plastic chairs. [[18]](https://demandafrica.com/travel/bukas-a-look-at-nigeria-street-food/) [[19]](https://icmsinc.blogspot.com/2016/01/buka-roadside-restaurants-nigerian.html)
- Port Harcourt specifics: **bole** (roast plantain) and roast fish is the city's signature
  street food; native soups (**abacha**, **isi ewu**, **ofe akwu**, **afang**) are the menus.
  Named local institutions include BoleKing, Collins Bukka and Abacha Villa. [[20]](https://guardian.ng/life/buka-tourism-finding-nigerias-hidden-local-food-gems/)
- **Night life** in Port Harcourt clusters on **Evo Road, GRA Phase 2** — sports bars,
  lounges, craft-beer gastropubs, live music, open until 4 a.m. [[21]](https://www.kupi.com/en-ae/explore/nigeria/port-harcourt/beer-barn)

---

## 5. Wildlife — the real Port Harcourt species list

This matters because the game currently ships four generic meshes (`_bird_mesh`,
`_bat_mesh`, `_moth_mesh`, `_rat_mesh`) and no species. A survey of urban birds in Choba,
Obio-Akpor (part of the Port Harcourt metropolis) recorded **760 individuals of 36 species**,
and the Avibase checklist for Port Harcourt lists **90 species**. The most frequently observed:

| Species | Relative abundance |
|---|---|
| **Pied Crow** *Corvus albus* | 10.79% |
| **Village Weaver** *Ploceus cucullatus* | 10.39% |
| **Cattle Egret** *Bubulcus ibis* | 10.26% |
| **Northern Grey-headed Sparrow** *Passer griseus* | 5.66% |
| **Bronze Mannikin** *Lonchura cucullatus* | 4.74% |
| **Vieillot's Black Weaver** *Ploceus nigerrimus* | 4.21% |
| **Laughing Dove** *Spilopelia senegalensis* | 3.42% |
| **Rock Dove** *Columba livia* | 2.76% |
| **Didric Cuckoo** *Chrysococcyx caprius* | 2.11% |
| **Red-eyed Dove** *Streptopelia semitorquata* | 0.79% |

[[22]](https://www.researchgate.net/publication/335699677_Birds_and_Urbanization_A_case_study_of_Choba_Community_River_State_Nigeria) [[23]](https://avibase.bsc-eoc.org/checklist.jsp?region=NGric1)

Also present in the urban bird community of Port Harcourt: **Intermediate Egret**
*Ardeita intermedia* (the single most abundant species in a GRA Phase 3 survey, 55.8%),
**Long-tailed Cormorant**, **Piapiac** *Ptilostomus afer*, **Western Reef Heron**, **Grey
Heron**, **Great Egret**, **Yellow-billed Kite** and **Spur-winged Lapwing**. [[24]](https://sryahwapublications.com/article/download/2637-5338.0801003)

The behaviours that make them readable:
- **Pied Crow** — black with a white mantle and breast, ~48 cm, heavy bill, walks on the
  ground around bins and rooftops, and perches on masts, rooftops, poles and billboards.
- **Cattle Egret** — white, stocky, ~50 cm, follows anything that disturbs insects, stands in
  the road behind vehicles, and often in loose flocks.
- **Village Weaver** — the male is bright yellow with a black face, and the species builds
  **hanging woven nests** in colonies on palm and mango trees and on power lines. The nest
  clusters are a landmark in themselves.
- **Laughing Dove** — small, sandy-pink, with a black-speckled neck patch, walks with a
  bobbing head.
- **Piapiac** — glossy black, long tail, walks on cattle and on the ground in groups.

Rodents — the urban rodent in Nigerian cities is the **house rat** *Rattus rattus* and the
**Nigerian mole rat**; the **grasscutter** (*Thryonomys swinderianus*, "cutting grass") is the
large cane rat sold at roadsides and farmed. Bats at dusk over street lights are common.

---

## 6. What this research changes

| Area | Was | Must be |
|---|---|---|
| Buildings | 3 kinds, plain boxes | tenement, bungalow, duplex, estate; louvres, bars, dishes, rust, laundry |
| Street | asphalt only | V-channel gutters, kerbs, patches, overhead cables, kiosks, containers, umbrella stalls |
| Keke | 2720×1400×1720, wb 1920 | **2635×1300×1710, wb 2000**, handlebar, drum brakes |
| Okada | 2100×420×1120, wb 1420 | **1945×770×1072, wb 1235**, 2.75/3.00-17 tyres, 9.3 L tank |
| Buses | none | danfo minibus, molue on a 911 chassis |
| Wildlife | 4 generic meshes | named Port Harcourt species with real plumage and behaviour |
| Food | none | buka shack, pots, benches, umbrella, FOOD IS READY board |
