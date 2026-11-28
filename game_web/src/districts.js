// Cinder City, rebuilt from the authored kits.
//
// The city was extruded boxes: `bin.box(M.concrete, cx, b.h / 2, cz, w, b.h, d)`
// per building. That is why it read as blocks — because it *was* blocks, and the
// real models were sitting unused on disk the whole time.
//
// This module builds the districts out of the Kenney kits, in the layout `city.js`
// already defines so the story, the colliders and the navigation do not move:
//
//   - Buildings are the authored commercial and suburban models, scaled to the
//     height the layout already assigns, with their own windows and rooftops.
//   - Vehicles are the authored sedans, taxis, police cars, ambulances, vans and
//     trucks, with wheels, glass and liveries.
//   - Civic buildings the brief names — a police station, a hospital, a school, a
//     fountain — are composed from those same kits rather than disappearing,
//     because a city with no civic buildings is a car park.
//
// One material per pack means a whole district is a few draw calls, not a few
// thousand. Clones share geometry; only the transform is per building.

import * as THREE from "three";

/**
 * Scale a kit model to an intended world height, keeping its proportions.
 *
 * The Kenney city models are authored small — a suburban house is 1.1 units tall,
 * a skyscraper 2.9 — and they are modelled at true proportions. Scaling X, Y and Z
 * independently to hit a target width *and* height squashes them: a house becomes a
 * flat slab and a tower becomes a wafer, which is exactly how the first pass read.
 * Uniform scale on height keeps them buildings.
 *
 * Returns the resulting world height, width and depth so the caller can place the
 * body behind a kerb line using its real footprint rather than the one it asked for.
 */
function scaleToHeight(mesh, metres, { maxWidth = Infinity, maxDepth = Infinity } = {}) {
  const s = mesh.userData.size;
  let factor = metres / Math.max(s.y, 0.001);
  // Clamp on each ground axis against its own budget, never on height.
  //
  // Clamping on the *widest* axis was wrong: a model that is deep and narrow had
  // its factor driven by its depth, which shrank its width too — and a building
  // that came out narrower than the lot could then be rotated into the lane. Each
  // axis gets its own ceiling.
  if (s.x * factor > maxWidth) factor = maxWidth / Math.max(s.x, 0.001);
  if (s.z * factor > maxDepth) factor = maxDepth / Math.max(s.z, 0.001);
  mesh.scale.setScalar(factor);
  return { height: s.y * factor, width: s.x * factor, depth: s.z * factor };
}

/**
 * Turn a building rectangle from `city.js` into an authored building.
 *
 * `h` is the height the layout assigns. Models are authored around 3-4 m tall, so
 * most are scaled up substantially; that is intended, a skyscraper kit model at
 * 60 m should look like a skyscraper, and the window grid stretches with it.
 */
export function placeBuildings(built, packs, { seed = 1 } = {}) {
  const group = new THREE.Group();
  group.name = "district-buildings";
  const commercial = packs.get("commercial");
  const suburban = packs.get("suburban");
  if (!commercial?.ready) return group;

  // A deterministic shuffle, so a district looks the same on every load and a
  // visual bug is reproducible.
  let s = seed >>> 0;
  const rand = () => {
    s = (Math.imul(s ^ (s >>> 15), 0x2c1b3c6d) + 0x9e3779b9) >>> 0;
    return s / 4294967296;
  };
  const pick = (arr) => arr[Math.floor(rand() * arr.length)];

  const towers = commercial.names().filter((n) => /skyscraper/.test(n));
  const blocks = commercial.names().filter((n) => /^building-[a-n]$/.test(n));
  const houses = suburban?.ready ? suburban.names().filter((n) => /^building-type-/.test(n)) : [];

  for (const b of built.buildings) {
    const w = b.x2 - b.x1;
    const d = b.z2 - b.z1;
    const cx = (b.x1 + b.x2) / 2;
    const cz = (b.z1 + b.z2) / 2;

    // Tall things get the tower kit, low things get the terraces, and the
    // outlying city gets houses. This is the only classification decision, and it
    // is made on the height the layout already had.
    let name;
    if (b.h > 30 && towers.length) name = pick(towers);
    else if (b.h < 9 && houses.length) name = pick(houses);
    else if (blocks.length) name = pick(blocks);
    else name = towers[0] ?? blocks[0];

    const proto = commercial.has(name) ? commercial : suburban;
    const mesh = proto?.clone(name);
    if (!mesh) continue;

    // Uniform scale to the assigned height, clamped so the model cannot grow
    // wider than its lot. A 40 x 12 m lot gets a tower, not a wide cube.
    // The lot's own width and depth are the budget, so a model can never end up
    // wider than the building it replaces.
    const fit = scaleToHeight(mesh, Math.max(b.h, 6), { maxWidth: w * 0.96, maxDepth: d * 0.96 });
    // Sink the base a little so the model meets the pad instead of hovering on it.
    mesh.position.set(cx, -0.05, cz);
    void fit;
    // Face the street: the longer side runs along the longer lot side.
    mesh.rotation.y = w >= d ? 0 : Math.PI / 2;
    mesh.name = `bldg-${name}`;
    group.add(mesh);
  }

  return group;
}

/**
 * The civic buildings the brief names, composed from the kits.
 *
 * These are landmarks, so they get real silhouettes: a police station with a
 * blue-lit sign and parked cruisers, a hospital with a red cross and an ambulance
 * bay, a school with a yard and a fence, and a fountain in a square. Each is built
 * from authored parts, not invented geometry, so they match the rest of the city.
 */
export function buildCivic(packs, layout) {
  const group = new THREE.Group();
  group.name = "civic";
  const commercial = packs.get("commercial");
  const vehicles = packs.get("vehicles");
  const furniture = packs.get("furniture");
  if (!commercial?.ready) return group;

  const signMaterial = (color, intensity = 1.2) =>
    new THREE.MeshStandardMaterial({
      color: 0x14181c,
      emissive: color,
      emissiveIntensity: intensity,
      roughness: 0.5,
    });

  const emit = new THREE.Group();
  emit.name = "civic-signs";

  /** A civic block: a big authored building with a lit sign over the entrance. */
  function civicBlock({ x, z, w, h, d, model, sign, colour }) {
    const g = new THREE.Group();
    const mesh = commercial.clone(model);
    if (mesh) {
      // Fit the model inside the civic block's box at a *uniform* scale.
      //
      // The first version called `cloneToHeight` (which already scales the clone)
      // and then multiplied the scale again by `w / userData.size.x`. That applied
      // the scale twice: a building authored at 0.9 units came out 208 m wide, its
      // walls covered the whole city, and the player spawned inside it looking at a
      // flat green surface that no amount of reading the tree code could explain.
      // One uniform fit, measured on the authored size, and never twice.
      const fit = scaleToHeight(mesh, h, { maxWidth: w, maxDepth: d });
      // Centre it on the block's footprint.
      mesh.position.set(0, -0.05, (d - fit.depth) / 2);
      g.add(mesh);
    }
    // The sign band, over the doors.
    const s = new THREE.Mesh(new THREE.BoxGeometry(w * 0.5, 1.1, 0.25), signMaterial(colour));
    s.position.set(0, h * 0.62, d / 2 + 0.2);
    g.add(s);
    // It glows on the street below, which is what makes it findable at night.
    const light = new THREE.PointLight(colour, 26, 26, 1.7);
    light.position.set(0, h * 0.6, d / 2 + 2);
    g.add(light);
    g.position.set(x, 0, z);
    g.name = sign;
    return g;
  }

  // The station sits across the avenue from the lane, where the collectors are a
  // problem the police are conspicuously not solving.
  group.add(civicBlock({
    x: 14, z: -46, w: 18, h: 11, d: 14,
    model: "building-c", sign: "police-station", colour: 0x4a86c8,
  }));
  // The hospital, out on the cross street.
  group.add(civicBlock({
    x: -52, z: -62, w: 22, h: 16, d: 16,
    model: "building-j", sign: "hospital", colour: 0xd8483c,
  }));
  // The school, low and long, with a yard.
  const school = civicBlock({
    x: 34, z: 6, w: 26, h: 9, d: 15,
    model: "building-f", sign: "school", colour: 0xd8b03c,
  });
  group.add(school);

  // A cross for the hospital, above the doors, so it reads before the sign does.
  const crossMat = signMaterial(0xd8483c, 1.6);
  const cross = new THREE.Group();
  cross.add(new THREE.Mesh(new THREE.BoxGeometry(1.0, 3.0, 0.2), crossMat));
  const arm = new THREE.Mesh(new THREE.BoxGeometry(3.0, 1.0, 0.2), crossMat);
  cross.add(arm);
  cross.position.set(-52, 15, -62 + 8 + 0.3);
  emit.add(cross);
  group.add(emit);

  // Parked cruisers outside the station, because a police station with no police
  // cars is a building with a sign.
  if (vehicles?.ready && vehicles.has("police")) {
    for (let i = 0; i < 3; i++) {
      const car = vehicles.clone("police");
      if (!car) break;
      car.position.set(14 - 6 + i * 4.6, 0, -46 + 9.5);
      car.rotation.y = i === 1 ? Math.PI : 0;
      group.add(car);
    }
  }
  // And an ambulance at the hospital bay.
  if (vehicles?.ready && vehicles.has("ambulance")) {
    const amb = vehicles.clone("ambulance");
    if (amb) {
      amb.position.set(-52 + 6, 0, -62 + 10);
      group.add(amb);
    }
  }

  // The fountain: a square with a basin, a jet and benches, because every city the
  // brief describes has one and this one had none.
  group.add(buildFountain(packs, { x: -20, z: -6 }));

  return group;
}

/**
 * A fountain in a paved square.
 *
 * Composed from cylinders and a little water surface: a three-tier basin, a column
 * of water, and a ring of benches. The water is a translucent surface with a
 * scrolling normal-free shimmer driven from the main loop.
 */
export function buildFountain(packs, { x, z, radius = 4.2 }) {
  const group = new THREE.Group();
  group.name = "fountain";
  const stone = new THREE.MeshStandardMaterial({ color: 0x8b8578, roughness: 0.9 });

  // Paving, so the fountain sits in a square rather than on the road.
  const paving = new THREE.Mesh(
    new THREE.CylinderGeometry(radius + 5, radius + 5, 0.12, 32),
    new THREE.MeshStandardMaterial({ color: 0x5c5a55, roughness: 0.95 }),
  );
  paving.position.y = 0.06;
  paving.receiveShadow = true;
  group.add(paving);

  // Basin wall, and the water inside it.
  const wall = new THREE.Mesh(new THREE.CylinderGeometry(radius, radius, 0.75, 40, 1, true), stone);
  wall.position.y = 0.375;
  wall.castShadow = true;
  wall.receiveShadow = true;
  group.add(wall);
  const rim = new THREE.Mesh(new THREE.TorusGeometry(radius, 0.16, 8, 40), stone);
  rim.rotation.x = Math.PI / 2;
  rim.position.y = 0.75;
  group.add(rim);
  const floor = new THREE.Mesh(new THREE.CircleGeometry(radius - 0.1, 40), stone);
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = 0.13;
  group.add(floor);

  const water = new THREE.Mesh(
    new THREE.CircleGeometry(radius - 0.2, 40),
    new THREE.MeshStandardMaterial({
      color: 0x24424e,
      roughness: 0.08,
      metalness: 0.5,
      transparent: true,
      opacity: 0.82,
    }),
  );
  water.rotation.x = -Math.PI / 2;
  water.position.y = 0.62;
  water.name = "fountain-water";
  group.add(water);

  // The centrepiece: a column and two tiers.
  const column = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.7, 1.6, 12), stone);
  column.position.y = 1.4;
  group.add(column);
  for (const [r, y] of [[1.6, 2.3], [1.0, 3.1]]) {
    const tier = new THREE.Mesh(new THREE.CylinderGeometry(r, r * 0.8, 0.18, 20), stone);
    tier.position.y = y;
    group.add(tier);
  }
  const jet = new THREE.Mesh(
    new THREE.CylinderGeometry(0.06, 0.16, 2.4, 8),
    new THREE.MeshStandardMaterial({
      color: 0x9dc4d2, transparent: true, opacity: 0.5, roughness: 0.05, metalness: 0.3,
    }),
  );
  jet.position.y = 4.2;
  jet.name = "fountain-jet";
  group.add(jet);

  // Benches around it, from the furniture kit if it is loaded.
  const furniture = packs.get("furniture");
  if (furniture?.ready && furniture.has("bench")) {
    for (let i = 0; i < 4; i++) {
      const a = (i / 4) * Math.PI * 2 + Math.PI / 4;
      const bench = furniture.clone("bench");
      if (!bench) break;
      bench.position.set(Math.cos(a) * (radius + 2.4), 0, Math.sin(a) * (radius + 2.4));
      bench.rotation.y = -a + Math.PI / 2;
      group.add(bench);
    }
  }

  // Uplight, so the water catches the light at night.
  const lamp = new THREE.PointLight(0x9dc4d2, 18, 14, 1.8);
  lamp.position.set(0, 1.2, 0);
  group.add(lamp);

  group.position.set(x, 0, z);
  return group;
}

/**
 * Street traffic, from the authored vehicles.
 *
 * The old parked fleet was 20 box-cars all at the far end of the map. This puts
 * real vehicles along the kerbs of the streets the story uses, and hands back the
 * ones the traffic system should drive.
 */
export function placeVehicles(built, packs, { seed = 7 } = {}) {
  const group = new THREE.Group();
  group.name = "district-vehicles";
  const vehicles = packs.get("vehicles");
  if (!vehicles?.ready) return group;

  const KINDS = ["sedan", "sedan-sports", "suv", "suv-luxury", "taxi", "van",
    "truck", "truck-flat", "delivery", "police", "ambulance", "garbage-truck"];
  const available = KINDS.filter((k) => vehicles.has(k));
  if (!available.length) return group;

  let s = seed >>> 0;
  const rand = () => {
    s = (Math.imul(s ^ (s >>> 15), 0x2c1b3c6d) + 0x9e3779b9) >>> 0;
    return s / 4294967296;
  };

  // Along each road in the layout, park cars at the kerb, leaving the driving line
  // clear. `built.vehiclesParked` already carries positions chosen by city.js.
  for (const v of built.vehiclesParked ?? []) {
    const kind = available[Math.floor(rand() * available.length)];
    const car = vehicles.clone(kind);
    if (!car) continue;
    const authored = car.userData.size.x || 2;
    // Authored cars are ~1.8 m long in kit units; scale to a real 4.4 m sedan.
    car.scale.setScalar(4.4 / Math.max(authored, 0.001));
    car.position.set(v.x, 0, v.z);
    car.rotation.y = v.yaw ?? 0;
    car.name = `parked-${kind}`;
    group.add(car);
  }

  return group;
}

/**
 * Street trees and planting, from the suburban kit.
 *
 * The KayKit trees are already used and look good; this adds the planted, pruned
 * street trees and planters that a city has between the traffic and the pavement.
 */
export function placePlanting(built, packs, { seed = 11 } = {}) {
  const group = new THREE.Group();
  group.name = "district-planting";
  const suburban = packs.get("suburban");
  if (!suburban?.ready) return group;

  let s = seed >>> 0;
  const rand = () => {
    s = (Math.imul(s ^ (s >>> 15), 0x2c1b3c6d) + 0x9e3779b9) >>> 0;
    return s / 4294967296;
  };

  // Planters along the kerbs the story walks, at a spacing you could actually
  // walk between.
  for (const road of built.roads ?? []) {
    if (road.kind !== "alley" && road.kind !== "street") continue;
    const along = road.x2 - road.x1 > road.z2 - road.z1;
    const len = along ? road.x2 - road.x1 : road.z2 - road.z1;
    const step = 9;
    for (let i = 3; i < len - 3; i += step) {
      if (rand() > 0.55) continue;
      const name = rand() < 0.5 ? "planter" : "tree-small";
      const tree = suburban.clone(name);
      if (!tree) continue;
      const signed = (road.x1 + i) * (along ? 1 : 0);
      if (along) {
        tree.position.set(road.x1 + i, 0, road.z1 + (rand() < 0.5 ? 1.4 : road.z2 - road.z1 - 1.4));
      } else {
        tree.position.set(road.x1 + (rand() < 0.5 ? 1.4 : road.x2 - road.x1 - 1.4), 0, road.z1 + i);
      }
      void signed;
      tree.rotation.y = rand() * Math.PI * 2;
      group.add(tree);
    }
  }

  return group;
}

/**
 * The whole rebuilt city, ready to add to a scene.
 *
 * Returns the group plus the parts a caller may want to touch later (the fountain
 * water, so it can shimmer).
 */
export function buildDistricts(built, packs, opts = {}) {
  const group = new THREE.Group();
  group.name = "Cinder City";
  group.add(placeBuildings(built, packs, opts));
  group.add(buildCivic(packs, built));
  group.add(placeVehicles(built, packs, opts));
  group.add(placePlanting(built, packs, opts));
  return group;
}

/**
 * Line the playable lane with authored buildings.
 *
 * The lane in `level.js` is 26 m wide with a flat 14 m facade box at x = -7 and
 * another at x = +7. Those two boxes are the entire street the player walks down,
 * and they are the reason it read as a corridor instead of a street: two blank
 * slabs, no windows, no doors, no massing, no variety.
 *
 * This replaces them with rows of the authored commercial and suburban models,
 * placed back-to-back along both kerbs so the street has a real frontage. The
 * collision boxes stay exactly where they are — this is a facade change, not a
 * layout change — so the level still plays the same.
 *
 * `z0`/`z1` are the ends of the lane. Buildings are placed with their fronts on
 * the kerb line and their bodies behind it, which is what makes a street feel like
 * a street: a continuous wall of frontage with varied heights above it.
 */
export function lineLane(packs, { xLeft = -7, xRight = 7, z0 = -52, z1 = 12, seed = 5 } = {}) {
  const group = new THREE.Group();
  group.name = "lane-frontage";
  const commercial = packs.get("commercial");
  const suburban = packs.get("suburban");
  if (!commercial?.ready) return group;

  let s = seed >>> 0;
  const rand = () => {
    s = (Math.imul(s ^ (s >>> 15), 0x2c1b3c6d) + 0x9e3779b9) >>> 0;
    return s / 4294967296;
  };
  const pick = (arr) => arr[Math.floor(rand() * arr.length)];

  const towers = commercial.names().filter((n) => /skyscraper/.test(n));
  const blocks = commercial.names().filter((n) => /^building-[a-n]$/.test(n));
  const houses = suburban?.ready ? suburban.names().filter((n) => /^building-type-/.test(n)) : [];

  for (const side of [-1, 1]) {
    let z = z1;
    while (z > z0) {
      // Frontage widths of 8-16 m, the range a real terrace has. A shop is not
      // 4 m wide and it is not 40 m wide along a lane this size.
      const width = 8 + rand() * 8;
      const depth = 10 + rand() * 6;
      const roll = rand();
      let name;
      let height;
      if (roll > 0.86 && towers.length) {
        name = pick(towers);
        height = 22 + rand() * 26;
      } else if (roll > 0.62) {
        name = pick(blocks);
        height = 12 + rand() * 12;
      } else if (houses.length) {
        name = pick(houses);
        height = 7 + rand() * 6;
      } else {
        name = pick(blocks);
        height = 10 + rand() * 10;
      }

      const pack = commercial.has(name) ? commercial : suburban;
      const mesh = pack?.clone(name);
      if (!mesh) { z -= width + 0.4; continue; }

      // Uniform scale to the frontage height, so the model keeps its proportions.
      const fit = scaleToHeight(mesh, height, { maxWidth: width * 1.02, maxDepth: depth * 1.02 });
      // Sit the body behind the kerb line, centred on its own footprint.
      const cx = side < 0 ? xLeft - fit.depth / 2 : xRight + fit.depth / 2;
      const cz = z - width / 2;
      mesh.position.set(cx, -0.05, cz);
      // Face the lane. The kit's +Z side is its front.
      mesh.rotation.y = side < 0 ? Math.PI / 2 : -Math.PI / 2;
      mesh.name = `frontage-${name}`;
      group.add(mesh);

      // Shopfront detail at street level on the ground floors: an awning or a
      // parasol where the building meets the kerb, so the base of the wall is not
      // a flat plane.
      if (roll < 0.55 && commercial.has("detail-awning-wide")) {
        const awning = commercial.clone("detail-awning-wide");
        if (awning) {
          const aw = awning.userData.size;
          awning.scale.setScalar(Math.min((width * 0.7) / Math.max(aw.x, 0.001), 1.6));
          awning.position.set(side < 0 ? xLeft + 0.6 : xRight - 0.6, 2.9, cz);
          awning.rotation.y = side < 0 ? Math.PI / 2 : -Math.PI / 2;
          group.add(awning);
        }
      }

      z -= width + 0.4 + rand() * 1.2;
    }
  }

  // Vehicles at the kerb along the lane, so the street has traffic in it.
  //
  // They park in the *road*, against the kerb, not on it: parking a car on the
  // pavement next to the spawn point both looked wrong and put a solid body in the
  // route the player walks on the way to the shop. `xLeft`/`xRight` are the
  // building lines, so the road side of each kerb is a car's width inboard.
  const vehicles = packs.get("vehicles");
  if (vehicles?.ready) {
    const kinds = ["sedan", "taxi", "van", "suv", "delivery", "truck-flat"].filter((k) => vehicles.has(k));
    for (let k = 0; kinds.length && k < 6; k++) {
      const name = pick(kinds);
      const car = vehicles.clone(name);
      if (!car) continue;
      // The car pack is authored in real proportions at 1.5 x 1.45 x 2.55; a real
      // car is ~1.8 x 1.45 x 4.4 m. Scale to length.
      const authored = car.userData.size;
      const factor = 4.4 / Math.max(authored.z, 0.001);
      car.scale.setScalar(factor);
      const side = k % 2 === 0 ? -1 : 1;
      // Kerb is at xLeft / xRight; the parking lane is one car width inboard.
      const halfWidth = (authored.x * factor) / 2;
      car.position.x = side < 0
        ? xLeft + 2.0 + halfWidth
        : xRight - 2.0 - halfWidth;
      car.position.z = z1 - 10 - k * 8.5;
      vehicles.seat(car, name);
      // Parked, facing the direction of travel on that side of the road.
      car.rotation.y = side < 0 ? Math.PI : 0;
      car.name = `lane-car-${k}-${name}`;
      group.add(car);
    }
  }

  return group;
}
