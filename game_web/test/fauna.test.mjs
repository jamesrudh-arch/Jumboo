// The living world, as rules rather than as meshes.
//
// The models are files; what can actually go wrong is behaviour, and behaviour is
// testable without a browser or a GPU. These lock the three properties that make
// the living layer read as alive rather than as scenery:
//
//   1. Animals are placed at every habitat, not clustered in one corner.
//   2. A player who gets close startles them, and a *running* player startles
//      them from further away than a crouched one.
//   3. A population is deterministic: the same seed gives the same rats in the
//      same gutters, so a bug report is reproducible.

import test from "node:test";
import assert from "node:assert/strict";
import { Fauna, SPECIES, mulberry32 } from "../src/fauna.js";

/**
 * A stand-in for loadFauna()'s kit. Real models are not needed to test behaviour,
 * and not loading 20 GLBs is what keeps the suite fast.
 */
function fakeKit(names = ["SK_Rat", "SK_Pigeon", "SK_Cat", "SK_Dog", "SK_Frog", "SK_Bunny"]) {
  const models = new Map(names.map((n) => [n, {
    name: n,
    spec: SPECIES[n],
    scene: null,
    clips: [],
    size: { x: 1, y: SPECIES[n].height, z: 1 },
    measuredHeight: SPECIES[n].height,
  }]));
  const HABITAT = {
    gutter: { prefer: ["SK_Rat"], count: 5, spread: 26 },
    ledge: { prefer: ["SK_Pigeon"], count: 7, spread: 30, perch: true },
    wall: { prefer: ["SK_Cat"], count: 2, spread: 22, perch: true },
    kerb: { prefer: ["SK_Dog"], count: 2, spread: 20 },
    water: { prefer: ["SK_Frog"], count: 3, spread: 14 },
    park: { prefer: ["SK_Bunny"], count: 4, spread: 24 },
  };
  return {
    models,
    has: (n) => models.has(n),
    raw: (n) => models.get(n) ?? null,
    size: () => ({ x: 1, y: 1, z: 1, clone: () => ({ x: 1, y: 1, z: 1 }) }),
    make: () => null,
    forHabitat: (h) => (HABITAT[h]?.prefer ?? []).filter((n) => models.has(n)),
    habitats: HABITAT,
  };
}

function spots(n = 40) {
  return Array.from({ length: n }, (_, i) => [((i % 8) - 4) * 6, (Math.floor(i / 8) - 2) * 6]);
}

test("every habitat with a model gets animals", () => {
  const f = new Fauna(fakeKit(), { spots: spots(), seed: 1 });
  const census = f.census();
  // 5 rats + 7 pigeons + 2 cats + 2 dogs + 3 frogs + 4 rabbits = 23
  assert.equal(f.count, 23, `expected 23 animals, got ${f.count}: ${JSON.stringify(census)}`);
  assert.ok(census.rat >= 5, "the gutters have rats");
  assert.ok(census.pigeon >= 7, "the ledges have pigeons");
  assert.ok(census.frog >= 3, "the drains have frogs");
});

test("nothing is populated when there are no spots to stand on", () => {
  const f = new Fauna(fakeKit(), { spots: [] });
  assert.equal(f.count, 0, "an empty district has no life, and must not invent some");
});

test("a crouched player is not heard as far as a running one", () => {
  const quiet = new Fauna(fakeKit(), { spots: spots(), seed: 7, groundAt: () => 0 });
  const loud = new Fauna(fakeKit(), { spots: spots(), seed: 7, groundAt: () => 0 });

  // Stand still for a while so everyone settles, then approach from 12 m.
  for (let i = 0; i < 60; i++) {
    quiet.update(1 / 60, { x: 999, z: 999, noise: 0 });
    loud.update(1 / 60, { x: 999, z: 999, noise: 0 });
  }
  const player = { x: 0, z: 0 };

  let quietFled = 0;
  let loudFled = 0;
  for (let i = 0; i < 30; i++) {
    quiet.update(1 / 60, { ...player, noise: 0 });
    loud.update(1 / 60, { ...player, noise: 1 });
  }
  for (const a of quiet.animals) if (a.state === "flee") quietFled++;
  for (const a of loud.animals) if (a.state === "flee") loudFled++;

  assert.ok(loudFled >= quietFled,
    `a running player must alarm at least as many animals (quiet ${quietFled}, loud ${loudFled})`);
  assert.ok(loudFled > 0, "standing in the middle of the block startles something");
});

test("an animal near the player bolts directly away from them", () => {
  const f = new Fauna(fakeKit(), { spots: [[2, 0]], seed: 3, groundAt: () => 0 });
  // put a single rat at +x of the origin and walk into it
  const rat = f.animals.find((a) => a.spec.id === "rat") ?? f.animals[0];
  rat.x = 2; rat.z = 0; rat.home = [2, 0, 0]; rat.state = "idle"; rat.timer = 0;
  f.update(1 / 60, { x: 0, z: 0, noise: 1 });
  assert.equal(rat.state, "flee");
  // +x is sin(yaw)=+1, so yaw should be near +90 degrees, not toward the player
  const away = Math.abs(Math.sin(rat.yaw)) > 0.5 && Math.sin(rat.yaw) > 0;
  assert.ok(away, `rat should flee to +x, yaw=${(rat.yaw * 180 / Math.PI).toFixed(1)}deg`);
});

test("populations are deterministic for a seed", () => {
  const a = new Fauna(fakeKit(), { spots: spots(), seed: 99 });
  const b = new Fauna(fakeKit(), { spots: spots(), seed: 99 });
  const c = new Fauna(fakeKit(), { spots: spots(), seed: 100 });
  const sig = (f) => f.animals.map((x) => `${x.name}:${x.x.toFixed(2)},${x.z.toFixed(2)}`).join("|");
  assert.equal(sig(a), sig(b), "same seed, same street");
  assert.notEqual(sig(a), sig(c), "a different seed is a different street");
});

test("animals do not wander off the block", () => {
  const f = new Fauna(fakeKit(), { spots: [[0, 0]], seed: 5, groundAt: () => 0 });
  for (let i = 0; i < 2000; i++) {
    f.update(1 / 30, { x: 500, z: 500, noise: 0 });
  }
  for (const a of f.animals) {
    const d = Math.hypot(a.x - a.home[0], a.z - a.home[2]);
    assert.ok(d < 60, `${a.name} drifted ${d.toFixed(1)} m from home`);
  }
});

test("the prng is uniform enough to pick species with", () => {
  const rng = mulberry32(1234);
  const buckets = [0, 0, 0, 0, 0];
  for (let i = 0; i < 10000; i++) buckets[Math.floor(rng() * 5)]++;
  for (const b of buckets) {
    assert.ok(b > 1600 && b < 2400, `bucket ${b} is outside 20% +/- 4%`);
  }
});
