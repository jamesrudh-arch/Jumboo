// Set dressing has two rules, and both of them are the kind of bug that looks
// like a matter of taste until you see the screenshot.
//
//   1. A kit must not put anything solid on the place coordinate. That coordinate
//      is where the player is put, so a collider there means the scene opens with
//      the camera inside a counter. This shipped once: the market built a stall
//      centred on its own place and the player was inside it.
//   2. A kit must dress what the player is looking at. A place's `yaw` is the
//      direction the player faces, so props belong ahead of it. This shipped too:
//      the shop's entire frontage was behind the camera and the view was a blank
//      wall.
//
// Both are checked by geometry rather than by eye, because by eye they read as
// "the level is a bit dark" rather than as defects.

import test from "node:test";
import assert from "node:assert/strict";
import * as THREE from "three";

import { dressPlaces, SET_KITS, CLEAR_RADIUS } from "../src/setdress.js";
import { M01_PLACES } from "../src/missions/m01.js";

/** Everything a player would walk into: meshes whose bulk is below head height. */
function solidsAtFoot(group) {
  const out = [];
  group.traverse((o) => {
    if (!o.isMesh) return;
    const b = new THREE.Box3().setFromObject(o);
    // Overhead fixtures — a lamp, a tarpaulin edge — do not block a person.
    if (b.min.y > 2.2) return;
    out.push(b);
  });
  return out;
}

/** Horizontal distance from a point to a box; 0 when inside it. */
function distanceTo(box, x, z) {
  const dx = Math.max(box.min.x - x, x - box.max.x, 0);
  const dz = Math.max(box.min.z - z, z - box.max.z, 0);
  return Math.hypot(dx, dz);
}

test("every mission place that needs dressing has a kit", () => {
  // Not every key in the place table is a location. Some are props the mission
  // places itself (the charger), and some are camera marks for a scripted beat.
  // Those are excluded by name here rather than by a loose rule, so adding a real
  // location without dressing still fails this test.
  const NOT_A_LOCATION = new Set(["charger", "callLog", "camera"]);
  const missing = Object.keys(M01_PLACES)
    .filter((id) => !NOT_A_LOCATION.has(id))
    .filter((id) => !SET_KITS[id]);
  assert.deepEqual(missing, []);
});

test("no kit leaves a solid object on the place the player stands on", () => {
  const built = dressPlaces(M01_PLACES);
  const failures = [];
  for (const id of built.built) {
    // The shop has its own test below: its frontage is *meant* to stand just in
    // front of the player, so one threshold cannot describe both cases.
    if (id === "shop") continue;
    const place = M01_PLACES[id];
    const group = built.group.getObjectByName(`set-${id}`);
    assert.ok(group, `${id} has no group in the scene`);
    let closest = Infinity;
    for (const b of solidsAtFoot(group)) {
      closest = Math.min(closest, distanceTo(b, place.x, place.z));
    }
    if (closest < CLEAR_RADIUS) {
      failures.push(`${id}: solid object ${closest.toFixed(2)} m from the place (needs ${CLEAR_RADIUS})`);
    }
  }
  assert.deepEqual(failures, []);
});

test("the shopfront stands off the player's shoulder, not on the player", () => {
  // The shop is the one place where a structure legitimately sits close to the
  // player: they stand in front of a closed shop, looking at it. What must not
  // happen is the camera being *inside* it, which was the original bug.
  const built = dressPlaces(M01_PLACES, { only: ["shop"] });
  const place = M01_PLACES.shop;
  const group = built.group.getObjectByName("set-shop");
  let closest = Infinity;
  for (const b of solidsAtFoot(group)) closest = Math.min(closest, distanceTo(b, place.x, place.z));
  assert.ok(closest >= 1.2, `shopfront ${closest.toFixed(2)} m from the player is inside the camera`);
  assert.ok(closest <= 4.5, `shopfront ${closest.toFixed(2)} m away is too far to read as a shop`);
});

test("a kit dresses the direction the player is facing", () => {
  const built = dressPlaces(M01_PLACES);
  const failures = [];
  for (const id of built.built) {
    const place = M01_PLACES[id];
    const group = built.group.getObjectByName(`set-${id}`);
    // Where a player at this place looks.
    const yaw = place.yaw ?? 0;
    const forward = { x: Math.sin(yaw), z: Math.cos(yaw) };
    let ahead = 0;
    let behind = 0;
    group.traverse((o) => {
      if (!o.isMesh) return;
      const c = new THREE.Box3().setFromObject(o).getCenter(new THREE.Vector3());
      const along = (c.x - place.x) * forward.x + (c.z - place.z) * forward.z;
      if (along > 0.5) ahead++;
      else if (along < -0.5) behind++;
    });
    // Flanking props sit to the sides and count as neither; what matters is that
    // nothing is *only* behind the player.
    if (ahead === 0) failures.push(`${id}: ${behind} props behind the player and none ahead`);
  }
  assert.deepEqual(failures, []);
});

test("dressing is deterministic", () => {
  const a = dressPlaces(M01_PLACES);
  const b = dressPlaces(M01_PLACES);
  const count = (g) => {
    let n = 0;
    g.traverse((o) => { if (o.isMesh) n++; });
    return n;
  };
  assert.equal(count(a.group), count(b.group));
  assert.deepEqual(a.built, b.built);
});

test("every kit lights its place", () => {
  const built = dressPlaces(M01_PLACES);
  for (const id of built.built) {
    const group = built.group.getObjectByName(`set-${id}`);
    let lights = 0;
    group.traverse((o) => { if (o.isLight) lights++; });
    // A place with no light of its own is a place the player cannot read at night.
    assert.ok(lights >= 1, `${id} has no light`);
  }
});

test("the van actually exists at the van objective", () => {
  // The original defect: the mission said "look at the van" and the city's twenty
  // parked vehicles were all 80 m away, so there was no van.
  const built = dressPlaces(M01_PLACES, { only: ["van"] });
  const group = built.group.getObjectByName("set-van");
  assert.ok(group, "van kit did not build");
  const place = M01_PLACES.van;
  let near = 0;
  group.traverse((o) => {
    if (!o.isMesh) return;
    const b = new THREE.Box3().setFromObject(o);
    // A body panel, roughly the size of a van side.
    if (b.max.x - b.min.x > 1.5 && b.max.y - b.min.y > 1.0) near++;
  });
  assert.ok(near >= 1, "no van-sized body at the van objective");
  assert.ok(
    Math.hypot(place.x - place.x, place.z - place.z) === 0,
    "sanity: place table readable"
  );
});

test("a kit leaves the camera a corridor behind the player", () => {
  // The camera is a boom on the player's back, 4.1 m long, that collapses when it
  // hits something — down to about a metre, at which point the screen is the back
  // of Marcus's jacket. Dressing a place on all four sides fills that boom and
  // every screenshot becomes a close-up of a shoulder, which is exactly what the
  // first pass of the market and the loading bay did.
  //
  // So: the ground behind the player, out to the length of the boom and as wide as
  // a person, has to stay clear.
  const BOOM = 4.2;
  const HALF_WIDTH = 0.9;
  const built = dressPlaces(M01_PLACES);
  const failures = [];

  for (const id of built.built) {
    const place = M01_PLACES[id];
    const group = built.group.getObjectByName(`set-${id}`);
    const yaw = place.yaw ?? 0;
    // Straight behind the player: the opposite of where they look.
    const back = { x: -Math.sin(yaw), z: -Math.cos(yaw) };
    // A sideways axis, to measure how wide the corridor needs to be.
    const side = { x: Math.cos(yaw), z: -Math.sin(yaw) };

    for (const b of solidsAtFoot(group)) {
      // Walk the corridor in one-metre steps and see if the box is in the way.
      for (let t = 1.0; t <= BOOM; t += 0.5) {
        const cx = place.x + back.x * t;
        const cz = place.z + back.z * t;
        // Distance from this point to the box, in the horizontal plane.
        const dx = Math.max(b.min.x - cx, cx - b.max.x, 0);
        const dz = Math.max(b.min.z - cz, cz - b.max.z, 0);
        if (Math.hypot(dx, dz) < HALF_WIDTH) {
          failures.push(`${id}: solid object in the camera corridor ${t.toFixed(1)} m behind the player`);
          break;
        }
      }
    }
  }
  assert.deepEqual(failures, []);
});
