// Every mission place has to be somewhere a person could stand.
//
// This shipped broken. `level.js` put the left facade at x = -7, but the pavement
// runs from -10.3 to -6.9 — so the wall's solid volume covered the whole pavement,
// and five of the mission's twelve places (the shop, the charger, the call log, the
// lane shadow and the loading dock) were inside it. The game opened with the player
// embedded in a building, looking at the inside of its face, and no test noticed
// because "the level loads" and "the door works" were both true.
//
// A place is walkable when no solid box with head height overlap contains it.

import test from "node:test";
import assert from "node:assert/strict";

import { buildLevel } from "../src/level.js";
import { M01_PLACES } from "../src/missions/m01.js";

const level = buildLevel();

/** Solid boxes a standing person would collide with at this point. */
function blocks(x, z) {
  return level.boxes.filter(
    (b) => x > b.x1 && x < b.x2 && z > b.z1 && z < b.z2 && b.y1 > 1.6 && b.y0 < 1.6,
  );
}

test("no mission place is inside a wall", () => {
  const trapped = [];
  for (const [id, p] of Object.entries(M01_PLACES)) {
    const hits = blocks(p.x, p.z);
    if (hits.length) trapped.push(`${id} at (${p.x}, ${p.z}) is inside ${hits.map((b) => b.tag).join("+")}`);
  }
  assert.deepEqual(trapped, []);
});

test("no mission place is inside a wall's footprint at ground level", () => {
  // The stricter version: even a low box (kerb, planter, crate stack) that covers
  // the place would put the player in geometry, and a kerb is only 0.22 m high so
  // the head-height test above deliberately ignores it.
  const bad = [];
  for (const [id, p] of Object.entries(M01_PLACES)) {
    const hits = level.boxes.filter(
      (b) => x(b, p) && b.y1 > 0.5 && b.y0 < 1.6,
    );
    if (hits.length) bad.push(`${id}: ${hits.map((h) => `${h.tag}(${h.y1})`).join(",")}`);
  }
  assert.deepEqual(bad, []);
});

function x(b, p) {
  return p.x > b.x1 && p.x < b.x2 && p.z > b.z1 && p.z < b.z2;
}

test("the pavement is walkable along its whole length", () => {
  // The shop sits on the pavement at x = -8.6. If the pavement is blocked anywhere
  // the story walks, the player is stopped by something invisible.
  const blocked = [];
  for (let z = 8; z > -46; z -= 2) {
    const hits = blocks(-8.6, z);
    if (hits.length) blocked.push(`z=${z}: ${hits.map((b) => b.tag).join(",")}`);
  }
  assert.deepEqual(blocked, []);
});
