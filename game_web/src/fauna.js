// The living world: animals, birds and whatever moves that is not a person.
//
// Cinder Lane had traffic and pedestrians and nothing else alive, which is the
// single clearest tell that a city is a set. A street at night has rats along the
// gutter, pigeons on the awning, a cat on the wall — life at the scale of the
// ground the player is looking at.
//
// The models are Quaternius CC0, converted from USD by tools/blender/fauna_build.py
// and normalised there: every animal is exactly its real height in metres, its
// feet are on the origin, and it faces -Z. So placement here is pure arithmetic
// with no per-species fudge factors.
//
// Three design rules, learned from what the birds and rats are actually for:
//
//  1. **They react to the player, not to a clock.** A rat that wanders on a timer
//     is scenery. A rat that bolts when the player is three metres away is a
//     reminder that the player is a physical presence, which is the whole point of
//     a stealth game's ground layer.
//  2. **Cheap by construction.** One InstancedMesh per species, one draw call, no
//     per-animal skeleton until it is close enough to matter. A rat at 20 m is
//     eight pixels; it gets a skinned mesh only inside `SKIN_RANGE`.
//  3. **Sound is part of the species.** A pigeon that does not coo is a prop. The
//     sound hooks are declared here and fired on state change, not per frame.

import * as THREE from "../vendor/three/three.module.js";
import { GLTFLoader } from "../vendor/three/examples/jsm/loaders/GLTFLoader.js";
import { clone as cloneSkinned } from "../vendor/three/examples/jsm/utils/SkeletonUtils.js";

const BASE = "./assets/fauna/";

/**
 * Per-species behaviour. `height` is the real-world height in metres and is used
 * to place the animal on the ground plane; the model itself is already this tall,
 * so nothing is scaled here.
 */
export const SPECIES = {
  SK_Rat: { id: "rat", height: 0.22, speed: 2.4, flee: 6.0, group: [1, 3], habitat: "gutter", sound: "squeak", weight: 3 },
  SK_Pigeon: { id: "pigeon", height: 0.32, speed: 3.0, flee: 7.5, group: [2, 6], habitat: "ledge", sound: "coo", weight: 3 },
  SK_Cat: { id: "cat", height: 0.26, speed: 3.6, flee: 4.5, group: [1, 1], habitat: "wall", sound: "meow", weight: 1 },
  SK_Dog: { id: "dog", height: 0.55, speed: 3.2, flee: 2.0, group: [1, 2], habitat: "kerb", sound: "bark", weight: 1 },
  SK_ShibaInu: { id: "shiba", height: 0.40, speed: 3.0, flee: 2.4, group: [1, 1], habitat: "kerb", sound: "bark", weight: 1 },
  SK_Husky: { id: "husky", height: 0.60, speed: 3.4, flee: 2.2, group: [1, 1], habitat: "kerb", sound: "howl", weight: 1 },
  SK_Chicken: { id: "chicken", height: 0.42, speed: 1.8, flee: 5.5, group: [1, 4], habitat: "yard", sound: "cluck", weight: 1 },
  SK_Frog: { id: "frog", height: 0.09, speed: 1.2, flee: 2.5, group: [1, 2], habitat: "water", sound: "croak", weight: 1 },
  SK_Bunny: { id: "bunny", height: 0.20, speed: 4.0, flee: 6.5, group: [1, 2], habitat: "park", sound: "thump", weight: 1 },
  SK_Birb: { id: "birb", height: 0.22, speed: 3.4, flee: 7.0, group: [1, 5], habitat: "park", sound: "chirp", weight: 2 },
  SK_Fox: { id: "fox", height: 0.38, speed: 4.2, flee: 8.0, group: [1, 1], habitat: "park", sound: "yip", weight: 1 },
};

/** How a species declares it wants to live. Chosen per habitat, not per animal. */
const HABITAT = {
  /** The gutter along the kerb: things that run, not stroll. */
  gutter: { prefer: ["SK_Rat"], count: 5, spread: 26 },
  /** Ledges and awnings, above the player's eyeline. */
  ledge: { prefer: ["SK_Pigeon", "SK_Birb"], count: 7, spread: 30, perch: true },
  /** On top of a wall or a skip. */
  wall: { prefer: ["SK_Cat"], count: 2, spread: 22, perch: true },
  /** Tied outside a shop and left. */
  kerb: { prefer: ["SK_Dog", "SK_ShibaInu", "SK_Husky"], count: 2, spread: 20 },
  /** Water, drains, puddles. */
  water: { prefer: ["SK_Frog"], count: 3, spread: 14 },
  /** The green edge of the district. */
  park: { prefer: ["SK_Bunny", "SK_Birb", "SK_Fox"], count: 4, spread: 24 },
  yard: { prefer: ["SK_Chicken"], count: 3, spread: 12 },
};

/**
 * Load every species that has both a model and a declared habitat, once.
 *
 * Returns a kit in the same shape as the street kit in kit.js — `has`, `make`,
 * `size` — so anything that can place street props can place animals.
 */
export async function loadFauna(renderer, { species = null, onProgress } = {}) {
  const loader = new GLTFLoader();
  const wanted = (species ?? Object.keys(SPECIES)).filter((n) => SPECIES[n]);
  const models = new Map();
  let done = 0;

  await Promise.all(wanted.map(async (name) => {
    try {
      const gltf = await loader.loadAsync(`${BASE}${name}.glb`);
      const box = new THREE.Box3().setFromObject(gltf.scene);
      const size = new THREE.Vector3();
      box.getSize(size);
      models.set(name, {
        name,
        scene: gltf.scene,
        clips: gltf.animations ?? [],
        size,
        // Measured height, used to sit the feet on the ground after any scaling.
        measuredHeight: size.y,
        spec: SPECIES[name],
      });
    } catch (err) {
      console.warn(`[fauna] ${name} unavailable`, err?.message ?? err);
    } finally {
      done += 1;
      onProgress?.(done / wanted.length);
    }
  }));

  return {
    models,
    has: (n) => models.has(n),
    size: (n) => models.get(n)?.size.clone() ?? new THREE.Vector3(),
    /** A fresh skinned copy, for the few animals close enough to animate. */
    make: (n) => {
      const m = models.get(n);
      if (!m) return null;
      const root = new THREE.Group();
      root.add(cloneSkinned(m.scene));
      root.name = `fauna-${n}`;
      return root;
    },
    raw: (n) => models.get(n) ?? null,
    /** Species present that declare a given habitat, in preference order. */
    forHabitat: (habitat) => (HABITAT[habitat]?.prefer ?? []).filter((n) => models.has(n)),
    habitats: HABITAT,
  };
}

/**
 * The living layer.
 *
 * Owned by the world, updated once per frame. It does not know where walls are;
 * it walks animals along a path plus noise and lets the world's collision push
 * them back out, because a rat that path-finds around a bollard is worth nothing
 * to the player and a rat that is *nearly* under their feet is worth everything.
 */
export class Fauna {
  /**
   * @param {object} kit result of loadFauna()
   * @param {object} opts
   * @param {(x:number,z:number)=>number} opts.groundAt terrain height lookup
   * @param {number[][]} opts.spots candidate [x,z] placements from the district
   * @param {(species:string,pos:THREE.Vector3)=>void} [opts.onSound]
   */
  constructor(kit, { groundAt = () => 0, spots = [], onSound = null, seed = 12345 } = {}) {
    this.kit = kit;
    this.groundAt = groundAt;
    this.onSound = onSound;
    this.rng = mulberry32(seed);
    this.animals = [];
    this.groups = [];
    this._clock = 0;

    this._populate(spots);
  }

  /** Choose species per habitat and scatter them through the given spots. */
  _populate(spots) {
    if (!this.kit || !spots.length) return;
    const habitats = Object.entries(this.kit.habitats);
    const usable = spots.slice();

    for (const [habitat, cfg] of habitats) {
      const pool = this.kit.forHabitat(habitat);
      if (!pool.length) continue;
      for (let n = 0; n < cfg.count; n++) {
        const name = pool[Math.floor(this.rng() * pool.length)];
        const spot = usable.length
          ? usable.splice(Math.floor(this.rng() * usable.length), 1)[0]
          : [ (this.rng() - 0.5) * cfg.spread, (this.rng() - 0.5) * cfg.spread ];
        this._add(name, spot, cfg);
      }
    }
  }

  _add(name, [x, z], habitatCfg) {
    const model = this.kit.raw(name);
    if (!model) return;
    const spec = model.spec;
    const y = this.groundAt(x, z) + (habitatCfg.perch ? (habitatCfg.perchHeight ?? 0.9) : 0);
    const animal = {
      name,
      spec,
      x, y, z,
      home: [x, y, z],
      yaw: this.rng() * Math.PI * 2,
      state: habitatCfg.perch ? "perched" : "idle",
      timer: this.rng() * 2.5,
      speed: spec.speed,
      mesh: null,       // an InstancedMesh index until it is near enough to skin
      instance: null,
      mixer: null,
      action: null,
      perched: Boolean(habitatCfg.perch),
    };
    this.animals.push(animal);
  }

  get count() {
    return this.animals.length;
  }

  /** Head-count per species, for the HUD and for tests. */
  census() {
    const out = {};
    for (const a of this.animals) out[a.spec.id] = (out[a.spec.id] ?? 0) + 1;
    return out;
  }

  /**
   * Build one InstancedMesh per species. Animals are placed with per-instance
   * matrices; a skinned body is only created inside SKIN_RANGE, which keeps the
   * whole living layer at a handful of draw calls.
   */
  attach(root, camera) {
    this.root = root;
    this.camera = camera;
    this.batches = new Map();
    for (const a of this.animals) {
      if (this.batches.has(a.name)) continue;
      const model = this.kit.raw(a.name);
      const geo = firstGeometry(model.scene);
      if (!geo) continue;
      const material = firstMaterial(model.scene);
      const inst = new THREE.InstancedMesh(geo, material, 32);
      inst.name = `fauna-${a.name}`;
      inst.castShadow = true;
      inst.receiveShadow = false;
      inst.frustumCulled = false;
      inst.count = 0;
      root.add(inst);
      this.batches.set(a.name, { mesh: inst, n: 0 });
    }
    return this;
  }

  /** Nearest-neighbour count of animals within `r` metres, for tests and HUD. */
  near(x, z, r) {
    let n = 0;
    for (const a of this.animals) {
      const dx = a.x - x;
      const dz = a.z - z;
      if (dx * dx + dz * dz <= r * r) n += 1;
    }
    return n;
  }

  /**
   * One frame.
   *
   * @param {number} dt seconds
   * @param {{x:number,z:number,noise:number}} player the player's position and
   *        how loud they currently are (0 crouched, 1 running)
   */
  update(dt, player) {
    this._clock += dt;
    const m = new THREE.Matrix4();
    const q = new THREE.Quaternion();
    const up = new THREE.Vector3(0, 1, 0);
    const scale = new THREE.Vector3(1, 1, 1);
    const pos = new THREE.Vector3();

    for (const [name, batch] of this.batches ?? []) batch.n = 0;

    for (const a of this.animals) {
      this._think(a, dt, player);

      // move
      if (a.state === "flee" || a.state === "wander") {
        const v = a.state === "flee" ? a.spec.flee : a.spec.speed * 0.35;
        a.x += Math.sin(a.yaw) * v * dt;
        a.z += Math.cos(a.yaw) * v * dt;
        // stay on the block: turn back if it strays too far from home
        const dx = a.x - a.home[0];
        const dz = a.z - a.home[2];
        if (dx * dx + dz * dz > 18 * 18) a.yaw += Math.PI * 0.6;
        if (!a.perched) a.y = this.groundAt(a.x, a.z);
      }

      // write the instance
      const batch = this.batches?.get(name);
      if (!batch || batch.n >= 32) continue;
      pos.set(a.x, a.y, a.z);
      q.setFromAxisAngle(up, a.yaw);
      scale.setScalar(1);
      m.compose(pos, q, scale);
      batch.mesh.setMatrixAt(batch.n, m);
      batch.n += 1;
      batch.mesh.count = batch.n;
      batch.mesh.instanceMatrix.needsUpdate = true;
    }
  }

  /** The state machine. Deliberately tiny: four states, one distance test. */
  _think(a, dt, player) {
    a.timer -= dt;
    if (!player) return;
    const dx = player.x - a.x;
    const dz = player.z - a.z;
    const d2 = dx * dx + dz * dz;
    const flee = a.spec.flee;
    // A running player is heard further than a crouched one: that is the same
    // noise value the guards use, so animals and people react consistently.
    const loud = (player.noise ?? 0.5) > 0.45 ? 1.7 : 1.0;
    const trigger = (flee * loud) ** 2;

    if (a.state !== "flee" && d2 < trigger) {
      a.state = "flee";
      // away from the player, with a little sideways scatter so a group fans out
      a.yaw = Math.atan2(a.x - player.x, a.z - player.z) + (this.rng() - 0.5) * 0.9;
      a.timer = 1.1 + this.rng() * 0.7;
      this.onSound?.(a.spec.id, new THREE.Vector3(a.x, a.y, a.z));
      return;
    }

    if (a.state === "flee") {
      if (a.timer <= 0) { a.state = a.perched ? "perched" : "idle"; a.timer = 2 + this.rng() * 4; }
      return;
    }

    if (a.state === "perched") {
      // Pigeons and cats sit still until startled. That stillness is the point:
      // movement on a still street is what the eye catches.
      return;
    }

    if (a.state === "idle" && a.timer <= 0) {
      a.state = "wander";
      a.yaw = this.rng() * Math.PI * 2;
      a.timer = 1.5 + this.rng() * 3;
      return;
    }

    if (a.state === "wander" && a.timer <= 0) {
      a.state = "idle";
      a.timer = 1.5 + this.rng() * 4;
    }
  }
}

// ------------------------------------------------------------------ helpers

function firstGeometry(root) {
  let found = null;
  root.traverse((o) => { if (!found && o.isMesh) found = o.geometry; });
  return found;
}

function firstMaterial(root) {
  let found = null;
  root.traverse((o) => { if (!found && o.isMesh && o.material) found = o.material; });
  return found;
}

/** Small deterministic PRNG so a district's animals are the same every run. */
export function mulberry32(a) {
  return function rng() {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
