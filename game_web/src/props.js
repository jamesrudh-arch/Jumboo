// Real props, from the real asset packs.
//
// Every model named here ships in `assets/kenney/` under CC0. The point of this
// module is that nothing in the world is a bare box any more: a car is the authored
// car, a building is the authored building, and a bench is the authored bench.
//
// The packs are Kenney "city" kits: one shared texture atlas per pack, models in
// glTF, authored at roughly 1 unit = 1 m. Two things matter when using them:
//
//   1. The atlas is a *palette* — `colormap.png` holds every colour the pack uses,
//      and the models carry UVs into it. One material per pack, shared by every
//      instance, is what keeps a hundred props cheap.
//   2. Models are authored facing +Z with their origin at the base, which is what
//      the placement code assumes. Anything rotated is rotated explicitly.

import * as THREE from "three";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";

/** Every pack the world draws from, and where it lives. */
export const PACKS = {
  commercial: "city-commercial",
  suburban: "city-suburban",
  roads: "city-roads",
  vehicles: "car",
  building: "building",
  modular: "modular-buildings",
  retro: "retro-urban",
  furniture: "furniture",
  water: "watercraft",
};

const BASE = "./assets/kenney/";

/**
 * What the world needs from each pack.
 *
 * Named explicitly rather than "load everything": the packs total 600 models and
 * loading all of them would cost tens of seconds on a cold start for art that
 * never appears. This list is the working set.
 */
export const NEEDED = {
  commercial: [
    "building-a", "building-b", "building-c", "building-d", "building-e",
    "building-f", "building-g", "building-h", "building-i", "building-j",
    "building-k", "building-l", "building-m", "building-n",
    "building-skyscraper-a", "building-skyscraper-c", "building-skyscraper-e",
    "detail-awning", "detail-awning-wide", "detail-parasol-a", "detail-parasol-b",
  ],
  suburban: [
    "building-type-a", "building-type-b", "building-type-c", "building-type-d",
    "building-type-e", "building-type-f", "building-type-g", "building-type-h",
    "building-type-i", "building-type-j", "building-type-k", "building-type-l",
    "fence-1x3", "fence-2x3", "path-long", "planter", "tree-large", "tree-small",
  ],
  roads: [
    "road-straight", "road-crossing", "road-curve", "road-bend", "road-side",
    "road-square", "road-intersection", "road-roundabout",
    "light-square", "light-curved", "construction-cone", "construction-barrier",
    "bridge-pillar",
  ],
  vehicles: [
    "sedan", "sedan-sports", "suv", "suv-luxury", "taxi", "van", "truck",
    "truck-flat", "delivery", "police", "ambulance", "firetruck", "garbage-truck",
    "tractor", "wheel-default",
  ],
  furniture: [
    "bench", "benchCushion", "table", "chair", "lampRoundFloor", "pottedPlant",
    "trashcan", "bookcaseOpen", "bookcaseClosed", "bedDouble", "bedSingle",
    "kitchenBar", "kitchenStove", "kitchenFridge", "bathroomSink", "toilet",
    "rugRectangle", "tableCoffee", "loungeSofa", "loungeChair", "cabinetBedDrawer",
  ],
  building: [
    "wall", "wall-corner", "wall-doorway-square", "wall-window-square",
    "wall-window-wide-square", "roof-flat-center", "roof-flat-corner",
    "floor", "column", "stairs-open",
  ],
};

/**
 * A loaded pack: one material, one map of ready-to-clone models.
 *
 * `clone(name)` returns a `THREE.Group` whose meshes share the pack material, so
 * instancing a thousand streetlights costs one texture and one material.
 */
export class Pack {
  /**
   * `atlas` is the shared material for packs textured from a palette; `materials`
   * is the per-colour table for packs authored with flat material colours instead
   * (Kenney's furniture pack has no atlas, only named materials like "wood").
   */
  constructor(key, dir, { atlas = null, materials = null } = {}) {
    this.key = key;
    this.dir = dir;
    this.atlas = atlas;
    this.materials = materials;
    this.models = new Map();
    this.failed = [];
  }

  get ready() {
    return this.models.size > 0;
  }

  /** The shared palette material, when this pack has one. */
  get material() {
    return this.atlas;
  }

  has(name) {
    return this.models.has(name);
  }

  names() {
    return [...this.models.keys()];
  }

  size(name) {
    const m = this.models.get(name);
    return m ? m.size.clone() : new THREE.Vector3(1, 1, 1);
  }

  /** Authored height, which is what a skyline is actually measured in. */
  height(name) {
    return this.models.get(name)?.size.y ?? 1;
  }

  /** How far below its pivot a model's lowest point sits, at authored scale. */
  baseDrop(name) {
    return this.models.get(name)?.baseDrop ?? 0;
  }

  /**
   * Seat a placed clone so its lowest point rests on `y`.
   *
   * Every prop that is not a building has to be seated: a crate pivots at its base
   * already, a car pivots 0.3 units above its wheels, a bench pivots at its centre.
   * Guessing puts half of them underground — the first pass sank every parked car
   * half a metre into the road and they read as wrecks.
   */
  seat(mesh, name, y = 0) {
    const drop = this.baseDrop(name);
    mesh.position.y = y - drop * (mesh.scale.y || 1);
    return mesh;
  }

  /** A fresh group. Geometry is shared, so this is cheap. */
  clone(name) {
    const src = this.models.get(name);
    if (!src) return null;
    const g = new THREE.Group();
    for (const part of src.parts) {
      const mesh = new THREE.Mesh(part.geometry, part.material);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      g.add(mesh);
    }
    g.userData.size = src.size.clone();
    g.userData.baseDrop = src.baseDrop;
    g.userData.name = name;
    return g;
  }

  /** A clone scaled to a target height in metres. */
  cloneToHeight(name, metres) {
    const g = this.clone(name);
    if (!g) return null;
    const h = g.userData.size.y;
    if (h > 0.001) g.scale.setScalar(metres / h);
    return g;
  }

  /** A clone scaled to a target footprint width in metres. */
  cloneToWidth(name, metres) {
    const g = this.clone(name);
    if (!g) return null;
    const w = g.userData.size.x;
    if (w > 0.001) g.scale.setScalar(metres / w);
    return g;
  }
}

/**
 * Load some packs.
 *
 * Each pack is parsed once: its atlas, then every model in `NEEDED`. Geometry is
 * baked to world space and merged per model so a clone is a handful of meshes
 * rather than a node tree.
 */
export async function loadPacks(keys, { onProgress } = {}) {
  const loader = new GLTFLoader();
  const packs = new Map();
  let done = 0;

  for (const key of keys) {
    const dir = PACKS[key];
    const names = NEEDED[key] ?? [];
    if (!dir) {
      console.warn(`[props] no pack called ${key}`);
      continue;
    }

    // Some packs carry a palette atlas; some are authored with flat material
    // colours and have no texture at all. Try the atlas, fall back to reading the
    // materials out of each model.
    let atlas = null;
    try {
      atlas = await loadAtlas(loader, `${BASE}${dir}/Textures/colormap.png`);
    } catch {
      atlas = null;
    }
    const pack = new Pack(key, dir, { atlas });
    const colourTable = new Map();
    const materialFor = (colour) => {
      const hex = colour.getHexString();
      if (!colourTable.has(hex)) {
        const m = new THREE.MeshStandardMaterial({ color: colour.clone(), roughness: 0.82, metalness: 0.04 });
        m.name = `flat-${hex}`;
        colourTable.set(hex, m);
      }
      return colourTable.get(hex);
    };

    for (const name of names) {
      try {
        const gltf = await loader.loadAsync(`${BASE}${dir}/${name}.glb`);
        gltf.scene.updateMatrixWorld(true);
        const parts = [];
        const box = new THREE.Box3();
        gltf.scene.traverse((o) => {
          if (!o.isMesh) return;
          const geo = o.geometry.clone();
          geo.applyMatrix4(o.matrixWorld);
          // Only what the material uses; anything else would keep per-model
          // attributes alive for nothing.
          for (const attr of Object.keys(geo.attributes)) {
            if (!["position", "normal", "uv"].includes(attr)) geo.deleteAttribute(attr);
          }
          geo.computeBoundingBox();
          box.union(geo.boundingBox);
          const material = atlas ?? materialFor(o.material?.color ?? new THREE.Color(0xcccccc));
          parts.push({ geometry: geo, material });
        });
        if (!parts.length) continue;
        pack.models.set(name, {
          parts,
          size: box.getSize(new THREE.Vector3()),
          box,
          // Distance from the pivot down to the lowest point. Cars in this pack
          // pivot 0.3 units *above* their wheels, so anything that puts the pivot
          // on the road buries half the car in it.
          baseDrop: box.min.y,
        });
      } catch (err) {
        pack.failed.push(name);
        console.warn(`[props] ${key}/${name}: ${err.message}`);
      }
      done++;
      onProgress?.(done, name);
    }

    packs.set(key, pack);
  }

  /**
   * A group of packs with a shared lookup, so callers can ask for a model by name
   * without knowing which pack it came from.
   */
  return {
    packs,
    get(key) {
      return packs.get(key);
    },
    has(name) {
      for (const p of packs.values()) if (p.has(name)) return true;
      return false;
    },
    /** Find the pack that owns a model name, then clone it. */
    make(name) {
      for (const p of packs.values()) {
        if (p.has(name)) return p.clone(name);
      }
      return null;
    },
    makeToHeight(name, metres) {
      for (const p of packs.values()) {
        if (p.has(name)) return p.cloneToHeight(name, metres);
      }
      return null;
    },
    makeToWidth(name, metres) {
      for (const p of packs.values()) {
        if (p.has(name)) return p.cloneToWidth(name, metres);
      }
      return null;
    },
    size(name) {
      for (const p of packs.values()) if (p.has(name)) return p.size(name);
      return new THREE.Vector3(1, 1, 1);
    },
    /** Everything that failed, for a test to assert against. */
    failures() {
      return [...packs.values()].flatMap((p) => p.failed.map((n) => `${p.key}/${n}`));
    },
    counts() {
      return Object.fromEntries([...packs].map(([k, p]) => [k, p.models.size]));
    },
  };
}

/** The shared texture atlas for a pack, with the settings glTF expects. */
function loadAtlas(loader, url) {
  return new Promise((resolve, reject) => {
    new THREE.TextureLoader().load(
      url,
      (t) => {
        t.flipY = false; // glTF UV convention
        t.colorSpace = THREE.SRGBColorSpace;
        // The atlas is a palette of flat cells; nearest sampling keeps the edges
        // of a colour cell from bleeding into its neighbour.
        t.magFilter = THREE.NearestFilter;
        t.minFilter = THREE.LinearMipmapLinearFilter;
        t.anisotropy = 4;
        resolve(
          new THREE.MeshStandardMaterial({
            map: t,
            roughness: 0.86,
            metalness: 0.04,
          }),
        );
      },
      undefined,
      (err) => reject(new Error(`atlas failed to load: ${url} (${err?.type ?? "error"})`)),
    );
  });
}
