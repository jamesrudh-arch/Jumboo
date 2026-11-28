// The opening sequence, tested without a browser.
//
// The order is a production requirement, not a preference: studio identity, then
// title, then the call, then the lane. A previous build shipped a title card with a
// button and no call at all, so the order is asserted here rather than trusted.
//
// This also pins two behaviours that are easy to lose: the opening is skippable at
// any point, and it always ends exactly once.

import test from "node:test";
import assert from "node:assert/strict";

import { Intro, CALL_LINES, STUDIO, playCall } from "../src/intro.js";

/** A DOM stub with just enough surface for Intro. */
function fakeDom() {
  const listeners = new Map();
  const makeEl = (tag = "div") => {
    const classes = new Set();
    const attrs = new Map();
    const children = [];
    const el = {
      tagName: tag.toUpperCase(),
      hidden: false,
      textContent: "",
      dataset: {},
      style: {},
      children,
      classList: {
        add: (...c) => c.forEach((x) => classes.add(x)),
        remove: (...c) => c.forEach((x) => classes.delete(x)),
        contains: (c) => classes.has(c),
        toString: () => [...classes].join(" "),
      },
      setAttribute: (k, v) => attrs.set(k, v),
      getAttribute: (k) => attrs.get(k) ?? null,
      appendChild: (c) => { c.parentNode = el; children.push(c); return c; },
      remove: () => {
        el.removed = true;
        const siblings = el.parentNode?.children;
        const i = siblings ? siblings.indexOf(el) : -1;
        if (i >= 0) siblings.splice(i, 1);
      },
      addEventListener: (type, fn) => listeners.set(`${tag}:${type}`, fn),
      querySelector: (sel) => {
        const m = /\[data-field="([^"]+)"\]/.exec(sel);
        if (m) { el.fields ??= {}; el.fields[m[1]] ??= makeEl(); return el.fields[m[1]]; }
        const p = /\[data-phase="([^"]+)"\]/.exec(sel);
        if (p) { el.phases ??= {}; el.phases[p[1]] ??= makeEl(); return el.phases[p[1]]; }
        if (sel === ".lv-intro-skip") { el.skipBtn ??= makeEl("button"); return el.skipBtn; }
        return makeEl();
      },
      get offsetWidth() { return 100; },
      innerHTML: "",
      removed: false,
    };
    return el;
  };
  let created = 0;
  const body = makeEl("body");
  const root = {
    body,
    createElement: (t) => { created += 1; return makeEl(t); },
    addEventListener: (type, fn) => listeners.set(`doc:${type}`, fn),
    querySelector: (sel) => body.querySelector(sel),
  };
  root.createdCount = () => created;
  return { root, body, listeners, createdCount: () => created };
}

test("the studio is named and the call has every approved line", () => {
  assert.equal(STUDIO.name, "TIDALWORKS");
  assert.equal(CALL_LINES.length, 7, "seven lines were approved");
  assert.deepEqual(
    CALL_LINES.map((l) => l.speaker),
    ["MARCUS", "BROTHER", "MARCUS", "BROTHER", "MARCUS", "BROTHER", "MARCUS"],
    "the conversation alternates and Marcus has the last word",
  );
  // Every line carries its own audio file: a line without one is a silent gap in a
  // conversation that was approved with sound.
  for (const line of CALL_LINES) assert.match(line.file, /\.wav$/);
  assert.equal(CALL_LINES[0].text, "Hey. You all right?");
});

test("the opening runs identity, then title, then the call, then hands over", async () => {
  const { root, body, createdCount } = fakeDom();
  const seen = [];
  const intro = new Intro({
    scene: null, camera: null, audio: null,
    onPhase: (p) => seen.push(p),
    onDone: () => seen.push("done"),
    root,
  });
  intro.build();
  intro.revealCamera = () => seen.push("camera-move");

  // No audio available: the caption fallback drives the conversation.
  await intro.run();

  const order = seen.filter((s) => ["studio", "title", "call", "done"].includes(s));
  assert.deepEqual(order, ["studio", "title", "call", "done"], "the documented order");
  assert.ok(seen.includes("camera-move"), "the title has a camera move behind it");
  assert.equal(seen.filter((s) => s === "done").length, 1);
  // One overlay was created, it starts its fade, and it is removed when the fade
  // ends. The removal is on a timer by design, so wait for it.
  assert.equal(createdCount(), 1, "only one overlay is ever created");
  const overlay = body.children[0];
  assert.ok(overlay.classList.contains("is-out"), "the overlay starts its fade out");
  await new Promise((r) => setTimeout(r, 800));
  assert.equal(body.children.length, 0, "and it is taken down once the fade ends");
});

test("the opening can be skipped at any point, and ends only once", async () => {
  const { root } = fakeDom();
  let dones = 0;
  const intro = new Intro({ scene: null, camera: null, audio: null, onDone: () => { dones += 1; } });
  intro.root = root;
  intro.build();
  intro.revealCamera = () => {};

  const running = intro.run();
  await new Promise((r) => setTimeout(r, 60));
  intro.skipToEnd();
  intro.skipToEnd(); // a second Esc must not fire onDone again
  await running;

  assert.equal(dones, 1);
  assert.equal(intro.finished, true);
});

test("playCall schedules every line at its sample offset and stops cleanly", () => {
  // A fake AudioContext that records what was scheduled where.
  const scheduled = [];
  const node = () => ({
    connect: (n) => n,
    disconnect: () => {},
    stop: () => {},
    gain: { value: 0 },
    frequency: { value: 0 },
    type: "",
  });
  const ctx = {
    currentTime: 10,
    sampleRate: 44100,
    destination: node(),
    createBufferSource: () => {
      const n = node();
      n.start = (at) => scheduled.push(at);
      return n;
    },
    createGain: node,
    createBiquadFilter: node,
  };
  const call = {
    rate: 44100,
    durationSec: 24,
    buffers: new Map([["a.wav", {}]]),
    events: [
      { file: "a.wav", start_sample: 0 },
      { file: "a.wav", start_sample: 44100 },
      { file: "a.wav", start_sample: 88200 },
    ],
  };
  const handle = playCall(ctx, null, call, {});
  // 0.45 s lead-in, then exact seconds per sample offset.
  assert.equal(scheduled.length, 3);
  assert.ok(Math.abs(scheduled[0] - 10.45) < 1e-6);
  assert.ok(Math.abs(scheduled[1] - 11.45) < 1e-6);
  assert.ok(Math.abs(scheduled[2] - 12.45) < 1e-6);
  handle.stop();
});
