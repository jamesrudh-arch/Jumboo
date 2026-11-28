// Set dressing.
//
// The problem this solves, stated plainly: the mission sends the player to a shop,
// a market, a van and a dock, and every one of those places was bare asphalt with a
// black wall on one side. Twenty parked vehicles existed in a city 280 m across and
// none of them were where the story looks. A level where the player is told to
// "look at the van" and there is no van is not atmospheric, it is broken.
//
// So each mission place gets a *kit*: a deterministic arrangement of props that
// says what the place is, built from primitives and the assets already loaded. No
// new downloads, no invented canon — a shop gets a counter and a lit window because
// a shop has those, not because the document says so.
//
// Everything here is seeded, so a place looks the same on every run and a bug in a
// kit is reproducible.

import * as THREE from "three";

/** Small deterministic PRNG, so dressing is identical every run. */
function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const MAT = {
  // Warm interior light, the colour a shop window throws onto wet pavement.
  litWindow: new THREE.MeshStandardMaterial({
    color: 0x2a2119, emissive: 0xe8b06a, emissiveIntensity: 1.6, roughness: 0.4,
  }),
  litCold: new THREE.MeshStandardMaterial({
    color: 0x1e2429, emissive: 0xa8c4d4, emissiveIntensity: 0.9, roughness: 0.4,
  }),
  // A shop door at night, seen from a metre away: dark glass with the interior
  // showing through, not a sheet of light. The first version used `litCold` and
  // filled a third of the screen with a glowing white rectangle.
  doorGlass: new THREE.MeshStandardMaterial({
    color: 0x171a1c, emissive: 0xd8a862, emissiveIntensity: 0.18, roughness: 0.25, metalness: 0.1,
  }),
  counter: new THREE.MeshStandardMaterial({ color: 0x5a4634, roughness: 0.82 }),
  // Building walls. Warm grey plaster with a little self-illumination: measured
  // facade albedo at night is near zero, and pure-black slabs were most of what the
  // opening looked like before this pass.
  wall: new THREE.MeshStandardMaterial({
    color: 0x4a4640, emissive: 0x2a2622, emissiveIntensity: 0.2, roughness: 0.92,
  }),
  wallDark: new THREE.MeshStandardMaterial({
    color: 0x2e2b28, emissive: 0x1a1816, emissiveIntensity: 0.18, roughness: 0.95,
  }),
  sign: new THREE.MeshStandardMaterial({
    color: 0x241d16, emissive: 0xe8b06a, emissiveIntensity: 0.6, roughness: 0.5,
  }),
  metal: new THREE.MeshStandardMaterial({ color: 0x5c666b, roughness: 0.42, metalness: 0.68 }),
  darkMetal: new THREE.MeshStandardMaterial({ color: 0x333c42, roughness: 0.55, metalness: 0.5 }),
  canvas: new THREE.MeshStandardMaterial({ color: 0x8d7a5e, roughness: 0.95 }),
  redCanvas: new THREE.MeshStandardMaterial({ color: 0x8a4038, roughness: 0.95 }),
  crate: new THREE.MeshStandardMaterial({ color: 0x6b5334, roughness: 0.9 }),
  plastic: new THREE.MeshStandardMaterial({ color: 0x2f4a52, roughness: 0.7 }),
  hull: new THREE.MeshStandardMaterial({ color: 0x7a8288, roughness: 0.6, metalness: 0.25 }),
  hazard: new THREE.MeshStandardMaterial({
    color: 0xd9b166, emissive: 0x8a6a2a, emissiveIntensity: 0.25, roughness: 0.7,
  }),
  vanBody: new THREE.MeshStandardMaterial({ color: 0xb8bcc0, roughness: 0.5, metalness: 0.3 }),
  vanWound: new THREE.MeshStandardMaterial({ color: 0x3a3f44, roughness: 0.9 }),
};

/** A box mesh placed by its base centre. */
function box(w, h, d, material, x, y, z, yaw = 0) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), material);
  m.position.set(x, y + h / 2, z);
  m.rotation.y = yaw;
  return m;
}

// ---------------------------------------------------------------- the kits

/**
 * How much ground around a place must stay clear.
 *
 * Every kit is built *at* a mission place, and a mission place is a coordinate the
 * player is put on. So a kit must never put a solid object on that coordinate: the
 * first version of the market built a stall centred on it and the player opened the
 * scene inside a counter, under a tarpaulin, looking at the back of a roof. Props go
 * beside and ahead of the place, never on it.
 *
 * `test/setdress.test.mjs` enforces this rather than trusting the eye, because the
 * failure looks like "the market is cramped" and not like a bug.
 */
export const CLEAR_RADIUS = 1.45;


/**
 * The shop: a counter, a shutter half up, a lit window onto the street.
 *
 * This is the place the story opens in, so it has to look like somewhere a person
 * works rather than a wall beside a road.
 */
function shopKit(group, at) {
  const { x, z } = at;

  // The shop is a *building*, because there was not one.
  //
  // Measured, not guessed: `buildCity()` puts no building, no prop and no road
  // within 16 m of this place — the opening was staged on open asphalt with a black
  // mass in the distance. So the kit cannot dress a wall that exists; it has to
  // build one. Single storey, three walls, a roof, an open front.
  //
  // Its position is the fussy part. It runs *along* the street, off the player's
  // left, and starts level with them and extends ahead — not beside and behind.
  // The camera is a 4.1 m boom on the player's back; a building behind them swallows
  // the camera and the shot becomes the inside face of a wall.
  //
  // `face` takes (forward, lateral) in the player's own frame, so the unit does not
  // need to know which way the street runs.
  const yaw = at.yaw ?? 0;
  const fwd = { x: Math.sin(yaw), z: Math.cos(yaw) };
  const lat = { x: Math.cos(yaw), z: -Math.sin(yaw) };
  const face = (f, l) => ({ x: x + fwd.x * f + lat.x * l, z: z + fwd.z * f + lat.z * l });
  // A wall on the left runs along the street: its plane turns a quarter turn.
  const alongYaw = yaw + Math.PI / 2;

  const W = 7.6;        // frontage width, along the street
  const D = 5.0;        // depth, away from the street
  const H = 3.4;        // storey height
  const FRONT = -3.6;   // the open face, this far off the player's shoulder
  const BACK = FRONT - D;
  const F0 = 0.6;       // frontage starts just ahead of the player...
  const FC = F0 + W / 2; // ...and is centred here, so the boom behind is clear.

  // Back and side walls. Solid boxes, so they read as a building's mass.
  const back = face(FC, BACK - 0.2);
  group.add(box(W, H, 0.4, MAT.wall, back.x, 0, back.z, alongYaw));
  for (const f of [F0 + 0.2, F0 + W - 0.2]) {
    const side = face(f, (FRONT + BACK) / 2);
    group.add(box(0.4, H, D, MAT.wall, side.x, 0, side.z, yaw));
  }
  // Roof, with a small overhang over the pavement.
  const roof = face(FC, (FRONT + BACK) / 2);
  group.add(box(W + 0.6, 0.3, D + 0.6, MAT.wallDark, roof.x, H, roof.z, alongYaw));
  // A fascia sign over the opening: a lit band, which is what makes a shopfront
  // legible from across a street at night.
  const sign = face(FC, FRONT + 0.1);
  group.add(box(W - 0.4, 0.55, 0.18, MAT.sign, sign.x, H - 0.75, sign.z, alongYaw));

  // The shutter, half down. Below it the shop is open to the street.
  const sh = face(FC, FRONT + 0.02);
  group.add(box(W - 0.6, 1.5, 0.12, MAT.darkMetal, sh.x, H - 1.9, sh.z, alongYaw));

  // Inside: a counter, a shelf behind it, and a warm light. Seen from the street
  // through the open front, this is what makes the place read as *inside*.
  const c1 = face(FC, FRONT - 1.1);
  group.add(box(3.4, 1.05, 0.8, MAT.counter, c1.x, 0, c1.z, alongYaw));
  const till = face(FC + 1.1, FRONT - 1.1);
  group.add(box(0.4, 0.32, 0.34, MAT.darkMetal, till.x, 1.05, till.z, alongYaw));
  const shelf = face(FC, BACK + 0.45);
  group.add(box(2.6, 1.8, 0.35, MAT.crate, shelf.x, 1.0, shelf.z, alongYaw));
  // Warm interior light, under the roof and behind the counter.
  const inLight = new THREE.PointLight(0xffc478, 30, 12, 1.5);
  const ip = face(FC, FRONT - 1.6);
  inLight.position.set(ip.x, 2.5, ip.z);
  group.add(inLight);
  group.add(box(0.3, 0.12, 0.3, MAT.litWindow, ip.x, 2.45, ip.z));

  // Stock stacked against the frontage, and a bucket, so the wall has depth.
  const k1 = face(F0 + 0.5, FRONT + 1.0);
  group.add(box(0.7, 0.7, 0.7, MAT.crate, k1.x, 0.0, k1.z, yaw + 0.2));
  group.add(box(0.62, 0.62, 0.62, MAT.crate, k1.x, 0.7, k1.z, yaw - 0.3));
  const b1 = face(F0 + W - 0.4, FRONT + 0.9);
  group.add(box(0.34, 0.42, 0.34, MAT.plastic, b1.x, 0.0, b1.z, yaw));

  // Light spilling out of the doorway onto the pavement: the player is met by the
  // glow of an open shop, not by another dark mass.
  const spill = new THREE.PointLight(0xe8b06a, 16, 11, 1.8);
  const sp = face(F0 + 0.9, FRONT + 1.6);
  spill.position.set(sp.x, 2.2, sp.z);
  group.add(spill);
}

/**
 * The market: two rows of stalls along a walkway, lit from above.
 *
 * Laid out in the player's own frame — forward is where they look, lateral is
 * across it — so the walkway always runs the way the story walks and the ground
 * behind the player is always open. A stall behind the player is not a stall, it
 * is a wall the camera boom collapses against.
 */
function marketKit(group, at) {
  const r = rng(0x51ad);
  const { x, z } = at;
  const yaw = at.yaw ?? 0;
  const fwd = { x: Math.sin(yaw), z: Math.cos(yaw) };
  const lat = { x: Math.cos(yaw), z: -Math.sin(yaw) };
  const at2 = (f, l) => ({ x: x + fwd.x * f + lat.x * l, z: z + fwd.z * f + lat.z * l });

  const LANE = 3.2;
  for (const side of [-1, 1]) {
    for (let i = 0; i < 3; i++) {
      const f = 1.4 + i * 3.2;
      const l = side * (LANE + (r() - 0.5) * 0.4);
      const p = at2(f, l);
      // Stall fronts face the walkway.
      const stallYaw = yaw + (side < 0 ? Math.PI / 2 : -Math.PI / 2);

      for (const [px, pz] of [[-1.0, -0.8], [1.0, -0.8], [-1.0, 0.8], [1.0, 0.8]]) {
        const o = at2(f + px, l + pz);
        group.add(box(0.08, 2.0, 0.08, MAT.metal, o.x, 0.0, o.z, stallYaw));
      }
      const tarp = r() < 0.3 ? MAT.redCanvas : MAT.canvas;
      group.add(box(2.3, 0.1, 1.9, tarp, p.x, 2.0, p.z, stallYaw));
      // Counter, with a tray of goods on it.
      group.add(box(1.9, 0.8, 1.0, MAT.crate, p.x, 0.0, p.z, stallYaw));
      group.add(box(1.4, 0.18, 0.7, MAT.plastic, p.x, 0.8, p.z, stallYaw));
      // Crates stacked behind the counter, away from the walkway.
      for (let k = 0; k < 3; k++) {
        const o = at2(f + (r() - 0.5) * 1.2, l + side * 1.15);
        group.add(box(0.45, 0.45, 0.45, MAT.crate, o.x, k * 0.45, o.z, r() * 3));
      }
    }
  }

  // Lamps strung down the lane, one over the near pair and one over the far pair.
  for (const f of [1.4, 7.8]) {
    const p = at2(f, 0);
    const lamp = new THREE.PointLight(0xe8b06a, 26, 19, 1.6);
    lamp.position.set(p.x, 2.6, p.z);
    group.add(lamp);
    group.add(box(0.2, 0.16, 0.2, MAT.litWindow, p.x, 2.55, p.z));
  }
}

/**
 * The east alley: narrow, wet, stacked with the things nobody wants in front of
 * their shop. This is the quiet route, so it should feel like one.
 */
/**
 * The confrontation: a yard behind the lane where the collectors wait.
 *
 * The whole set piece happens here, including a version of it that is a fight, so
 * this place needs cover to move around, a way in and out, and enough light that
 * the player can tell the difference between a collector and a wall.
 */
/**
 * The van: the thing the whole opening is about, parked where it can be seen.
 *
 * It sits beside and ahead of the place, along the kerb, so a player standing at
 * the place and looking where the story tells them to look sees its flank and the
 * damaged side. Its hazard lights are still blinking at nothing.
 */
function vanKit(group, at) {
  const { x, z } = at;
  const yaw = at.yaw ?? 0;
  const fwd = { x: Math.sin(yaw), z: Math.cos(yaw) };
  const lat = { x: Math.cos(yaw), z: -Math.sin(yaw) };
  // Ahead and to the right: visible from the place, out of the camera's corridor.
  const vx = x + fwd.x * 4.4 + lat.x * 2.8;
  const vz = z + fwd.z * 4.4 + lat.z * 2.8;

  const g = new THREE.Group();
  // Body: two boxes, because a van is a cab and a box.
  g.add(box(2.0, 1.5, 4.2, MAT.vanBody, 0, 0.35, -0.5, 0));
  g.add(box(2.0, 0.95, 1.3, MAT.vanBody, 0, 0.35, 2.0, 0));
  // Windscreen and side glass.
  g.add(box(1.72, 0.62, 0.08, MAT.litCold, 0, 1.02, 2.62, 0));
  // The wound: a crumpled passenger side, standing proud of the panel next to it.
  g.add(box(0.16, 0.85, 1.5, MAT.vanWound, -1.04, 0.62, 1.5, 0.06));
  g.add(box(0.1, 0.4, 0.5, MAT.vanWound, -1.12, 0.5, 0.4, -0.12));
  // Wheels.
  for (const [wx, wz] of [[-0.95, 1.6], [0.95, 1.6], [-0.95, -1.6], [0.95, -1.6]]) {
    const tyre = new THREE.Mesh(new THREE.CylinderGeometry(0.42, 0.42, 0.26, 12), MAT.darkMetal);
    tyre.rotation.z = Math.PI / 2;
    tyre.position.set(wx, 0.42, wz);
    g.add(tyre);
  }
  g.position.set(vx, 0, vz);
  g.rotation.y = yaw;
  group.add(g);

  // Hazard lights, offset from the body so the light spills onto the road rather
  // than sitting inside the door panel.
  const warn = new THREE.PointLight(0x8a3a2c, 8, 10, 1.8);
  warn.position.set(vx - 1.5 * lat.x + fwd.x * 1.6, 1.1, vz - 1.5 * lat.z + fwd.z * 1.6);
  group.add(warn);
  group.add(box(0.3, 0.16, 0.1, MAT.hazard, vx - 1.05 * lat.x, 0.95, vz - 1.05 * lat.z));
}

/**
 * The dock: container stacks, bollards, a crane, and one cold floodlight.
 *
 * The dock is where the player has to cross open ground with no cover, so it is
 * built wide and lit from above rather than furnished — the emptiness is the
 * point, and the containers give it edges.
 */
function dockKit(group, at) {
  const r = rng(0xd0cc);
  const { x, z } = at;
  const yaw = at.yaw ?? 0;
  const fwd = { x: Math.sin(yaw), z: Math.cos(yaw) };
  const lat = { x: Math.cos(yaw), z: -Math.sin(yaw) };
  const at2 = (f, l) => ({ x: x + fwd.x * f + lat.x * l, z: z + fwd.z * f + lat.z * l });

  // Container stacks: cover, silhouette, and something to run around. Kept to the
  // sides and ahead, so the ground the player walks across stays open.
  const spots = [
    [8, -9], [8, 9], [16, -8], [16, 8], [24, -10], [24, 10],
  ];
  for (const [f, l] of spots) {
    const p = at2(f, l);
    const w = 2.4 + r() * 0.3;
    const h = 2.5 + (r() < 0.45 ? 2.5 : 0);
    const d = 6.0;
    const tone = [MAT.plastic, MAT.redCanvas, MAT.canvas][Math.floor(r() * 3)];
    group.add(box(w, h, d, tone, p.x, 0, p.z, yaw + (r() - 0.5) * 0.25));
    // Corrugation: a few ribs, cheap, and it stops the slab reading as a box.
    for (let i = 0; i < 5; i++) {
      group.add(box(w + 0.04, 0.1, 0.1, MAT.darkMetal, p.x, 0.3 + i * (h / 5), p.z + d / 2));
    }
  }
  // Bollards along the water side.
  for (let i = 0; i < 7; i++) {
    const p = at2(-4 + i * 3.4, 12);
    group.add(box(0.3, 0.9, 0.3, MAT.hazard, p.x, 0, p.z));
  }
  // A crane, so the dock has a ceiling line.
  for (const l of [-3, 7]) {
    const p = at2(20, l);
    group.add(box(1.2, 12, 1.2, MAT.metal, p.x, 0, p.z));
  }
  const top = at2(20, 2);
  group.add(box(2.0, 1.0, 14, MAT.metal, top.x, 12, top.z, yaw));

  // Working light over the dock, cold and high, hung off the spawn point.
  const fp = at2(2, 3);
  const flood = new THREE.PointLight(0xa8c4d4, 46, 38, 1.5);
  flood.position.set(fp.x, 7.5, fp.z);
  group.add(flood);
  group.add(box(0.5, 0.3, 0.5, MAT.litCold, fp.x, 7.4, fp.z));
}

function collectorsKit(group, at) {
  const r = rng(0xc011);
  const { x, z } = at;

  // A chain fence down one side and a stack of spares down the other: two sides to
  // the yard, both of them something to break line of sight on.
  for (let i = 0; i < 5; i++) {
    group.add(box(0.18, 2.4, 2.6, MAT.darkMetal, x - 4.6, 0, z - 5 + i * 2.7, 0));
  }
  const spares = [
    [-3.6, -4.2, 2.4, 1.6], [-1.8, -5.4, 1.6, 1.6], [-3.9, 2.6, 2.8, 1.2],
  ];
  for (const [dx, dz, w, h] of spares) {
    group.add(box(w, h, 0.9, MAT.canvas, x + dx, 0, z + dz, (r() - 0.5) * 0.3));
    group.add(box(w, h, 0.9, MAT.plastic, x + dx, h, z + dz, (r() - 0.5) * 0.3));
  }
  // A brazier, because someone has been waiting here a while.
  group.add(box(0.9, 0.5, 0.9, MAT.darkMetal, x + 3.4, 0, z + 2.2, 0));
  const fire = new THREE.PointLight(0xd07a34, 13, 11, 1.7);
  fire.position.set(x + 3.4, 0.9, z + 2.2);
  group.add(fire);
  group.add(box(0.5, 0.24, 0.5, MAT.hazard, x + 3.4, 0.5, z + 2.2, 0.4));

  // A security lamp above the gate, cold against the fire's warmth.
  const gate = new THREE.PointLight(0xb9c9cf, 22, 20, 1.7);
  gate.position.set(x - 2.5, 4.0, z - 7);
  group.add(gate);
  group.add(box(0.3, 0.2, 0.3, MAT.litCold, x - 2.5, 3.9, z - 7));
}

/**
 * The shadow beat: the stretch of lane where the collectors step out of the dark.
 *
 * It is staged, so it needs to be staged *visibly* — a bit of clutter to come from
 * behind and one weak light, so the moment a figure appears out of it lands. It
 * deliberately does not get a bright lamp: the point of the beat is that the lane
 * is dark until it is not.
 */
function laneShadowKit(group, at) {
  const r = rng(0x5a0d);
  const { x, z } = at;

  for (let i = 0; i < 4; i++) {
    const side = i % 2 === 0 ? -1 : 1;
    // Start well clear of the standing spot: a 1.5 m tall box 0.6 m away is a box
    // the camera is inside, which is the bug this test exists to catch.
    const px = x + side * (3.1 + r() * 0.6);
    const pz = z - 5.5 + i * 3.4 + (r() - 0.5) * 0.8;
    group.add(box(1.1, 1.5, 0.9, MAT.darkMetal, px, 0, pz, (r() - 0.5) * 0.4));
  }
  // A skip off to one side: something to be behind, not something to spawn inside.
  group.add(box(2.2, 1.3, 1.2, MAT.plastic, x + 3.2, 0, z - 2.4, 0.35));

  // One weak light, high and off to the side, so figures read as silhouettes.
  const lamp = new THREE.PointLight(0x9aa8b0, 11, 15, 1.8);
  lamp.position.set(x - 2.4, 4.4, z - 2.0);
  group.add(lamp);
  group.add(box(0.2, 0.14, 0.2, MAT.litCold, x - 2.4, 4.3, z - 2.0));
}

/**
 * The alley: bins down both walls, one lamp, a walkable centre.
 *
 * The player is sent through here on a quiet route, so the job of the dressing is
 * to give the route walls and cover without blocking it.
 */
function alleyKit(group, at) {
  const r = rng(0xa11e);
  const { x, z } = at;

  // Bins and bagged rubbish down both sides, leaving a walkable centre.
  for (let i = 0; i < 6; i++) {
    const side = i % 2 === 0 ? -1 : 1;
    const px = x + (r() - 0.5) * 1.2 + side * 2.6;
    const pz = z - 9 + i * 3.1;
    group.add(box(0.8, 1.1, 0.7, MAT.darkMetal, px, 0, pz, r() * 3));
    if (r() < 0.6) {
      group.add(box(0.6, 0.5, 0.55, MAT.plastic, px + side * 0.4, 0, pz + 1.0, r() * 3));
    }
  }

  // A single working light partway down: enough to read the route, not the whole
  // alley. The point of a quiet route is that it is quiet.
  const lamp = new THREE.PointLight(0xb9c9cf, 16, 17, 1.7);
  lamp.position.set(x + 2.2, 3.2, z);
  group.add(lamp);
  group.add(box(0.2, 0.14, 0.2, MAT.litCold, x + 2.2, 3.15, z));
}

function witnessKit(group, at) {
  const { x, z } = at;
  const r = rng(0x5ade);

  // Sade is met in a loading bay, so the thing to build is a bay: crates stacked
  // against the wall behind her, and a work lamp so she is actually visible when
  // the player turns around. The crates go ~2.5 m out, leaving the place itself
  // clear — a player who spawns inside a crate stack cannot talk to anyone.
  for (let i = 0; i < 6; i++) {
    const px = x - 2.6 + (r() - 0.5) * 1.2;
    const pz = z - 2.4 + (r() - 0.5) * 3.2;
    group.add(box(0.62, 0.62, 0.62, MAT.crate, px, (i % 2) * 0.62, pz, r() * 3));
  }
  // Pallets to prop the stack against, and a spilled drum.
  group.add(box(1.4, 0.14, 1.1, MAT.crate, x - 2.8, 0, z + 1.9, 0.3));
  group.add(box(0.55, 0.8, 0.55, MAT.plastic, x - 3.6, 0, z - 1.2, 0.8));

  // A propped work lamp on a stick, aimed at the bay. Somewhere she can be seen.
  const lamp = new THREE.PointLight(0xffd9a0, 24, 15, 1.6);
  lamp.position.set(x - 1.8, 2.0, z - 1.6);
  group.add(lamp);
  group.add(box(0.16, 0.2, 0.16, MAT.litWindow, x - 1.8, 1.75, z - 1.6));
  group.add(box(0.08, 1.7, 0.08, MAT.metal, x - 1.8, 0, z - 1.6));
}

function laneKit(group, at) {
  const r = rng(0x1a4e);
  const { x, z } = at;

  // Skips and pallets down both sides of the lane, leaving the middle walkable.
  // The lane is a route the player is meant to run along, so clutter in the centre
  // is clutter that stops the level being a level.
  for (let i = 0; i < 5; i++) {
    const side = i % 2 === 0 ? -1 : 1;
    const px = x + side * (2.6 + r() * 1.8);
    const pz = z - 8 + i * 3.6 + (r() - 0.5) * 1.4;
    group.add(box(1.6, 1.2, 1.1, MAT.darkMetal, px, 0, pz, (r() - 0.5) * 0.5));
    if (r() < 0.5) group.add(box(0.7, 0.5, 0.6, MAT.plastic, px + side * 1.1, 0, pz + 0.9, r() * 3));
  }
  for (let i = 0; i < 4; i++) {
    const side = i % 2 === 0 ? 1 : -1;
    const px = x + side * (3.2 + r() * 1.6);
    const pz = z - 6 + i * 4.2 + (r() - 0.5) * 1.2;
    group.add(box(1.2, 0.14, 1.0, MAT.crate, px, 0.0, pz, r() * 3));
    group.add(box(1.2, 0.14, 1.0, MAT.crate, px, 0.14, pz + 0.05, r() * 3));
  }

  // One working lamp on the lane: the collectors' torch, not a streetlight.
  const lamp = new THREE.PointLight(0xd9cbb0, 18, 19, 1.7);
  lamp.position.set(x, 4.2, z);
  group.add(lamp);
  group.add(box(0.22, 0.16, 0.22, MAT.litWindow, x, 4.15, z));
}

export const SET_KITS = {
  shop: shopKit,
  market: marketKit,
  van: vanKit,
  dock: dockKit,
  // The mission names this place `alleyEast`; the kit is keyed to the place, not to
  // a second spelling of it, because two names for one place is how a kit silently
  // fails to build.
  alleyEast: alleyKit,
  sade: witnessKit,
  collectors: collectorsKit,
  laneShadow: laneShadowKit,
  lane: laneKit,
};

/**
 * Build the dressing for a set of places.
 *
 * `places` is `{ shop: { x, z, yaw }, ... }` — the mission's own place table, so a
 * place and its dressing cannot drift apart. Returns a group to add to the scene,
 * and the lights, so a caller can budget them.
 */
export function dressPlaces(places, { only = null } = {}) {
  const group = new THREE.Group();
  group.name = "set-dressing";
  const built = [];
  const lights = [];
  for (const [id, kit] of Object.entries(SET_KITS)) {
    const at = places[id];
    if (!at) continue;
    if (only && !only.includes(id)) continue;
    const g = new THREE.Group();
    g.name = `set-${id}`;
    kit(g, at);
    g.traverse((o) => { if (o.isLight) lights.push(o); });
    group.add(g);
    built.push(id);
  }
  return { group, built, lights };
}
