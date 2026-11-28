// The opening: identity, title, and the first call.
//
// The order is fixed by the production documents and is not negotiable:
//
//     studio identity -> title reveal -> the call -> warehouse and city
//
// What existed before this file was a title card with a button on it. There was no
// identity, no reveal, and no call at all: the approved 24.4 second conversation
// (`brand/intro/call_audio`) had never been copied into the game, so the only voice
// in the product was none.
//
// The audio is placed from `dialogue_timeline.json`, which is sample-accurate and
// carries the mix hash. Lines are scheduled on the Web Audio clock at their exact
// offsets rather than chained with setTimeout, so the alternation between Marcus and
// his brother cannot drift, and a paused tab resumes in the right place instead of
// running the conversation out of sync with itself.
//
// Everything here is skippable and everything here is captioned. A player who cannot
// hear it still reads the whole conversation; a player who has seen it can press Esc.

import * as THREE from "three";

export const STUDIO = {
  name: "TIDALWORKS",
  line: "a studio in the port",
};

/** The call, in subtitle order. Matches `dialogue_timeline.json` one for one. */
export const CALL_LINES = [
  { speaker: "MARCUS", text: "Hey. You all right?", file: "marcus_01.wav" },
  { speaker: "BROTHER", text: "Marcus, listen to me. I think someone's following me.", file: "brother_01.wav" },
  { speaker: "MARCUS", text: "Where are you?", file: "marcus_02.wav" },
  { speaker: "BROTHER", text: "I don't know. I thought I lost them, but they're here. Marcus, don't come looking for me.", file: "brother_02.wav" },
  { speaker: "MARCUS", text: "What? Tell me what you can see. I'll come get you.", file: "marcus_03.wav" },
  { speaker: "BROTHER", text: "Wait. Someone's at the door. I have to go.", file: "brother_03.wav" },
  { speaker: "MARCUS", text: "No, wait. Stay on the line. Hello?", file: "marcus_04.wav" },
];

const CALL_DIR = "./assets/audio/call/";

/**
 * Decode the approved call and hold every line ready to schedule.
 *
 * Decoding up front matters: the lines are placed by sample offset, so a line that
 * is still being fetched when its cue arrives would either be dropped or played
 * late, and the whole point of the timeline is that it does not drift.
 */
export async function loadCall(ctx) {
  const timeline = await fetch(`${CALL_DIR}dialogue_timeline.json`).then((r) => {
    if (!r.ok) throw new Error(`call timeline ${r.status}`);
    return r.json();
  });
  const rate = timeline.sample_rate_hz || ctx.sampleRate;
  const events = timeline.events ?? [];
  const buffers = new Map();
  await Promise.all(
    events.map(async (ev) => {
      if (buffers.has(ev.file)) return;
      const res = await fetch(`${CALL_DIR}${ev.file}`);
      if (!res.ok) throw new Error(`call line ${ev.file} ${res.status}`);
      const bytes = await res.arrayBuffer();
      buffers.set(ev.file, await ctx.decodeAudioData(bytes));
    }),
  );
  return {
    timeline,
    rate,
    events,
    buffers,
    durationSec: (timeline.mix_samples || 0) / rate,
  };
}

/**
 * Play the call, reporting each line as it starts so the caller can caption it.
 *
 * Returns { done, stop } — `done` resolves when the last line has finished or the
 * call is stopped, so the intro can wait on it without polling.
 */
export function playCall(ctx, audio, call, { onLine, destination } = {}) {
  const t0 = ctx.currentTime + 0.45; // a beat after the ringing stops
  const out = destination ?? audio?.master ?? ctx.destination;
  const nodes = [];
  let stopped = false;
  const timers = [];

  const startedAt = t0 * 1000 - performance.now();
  for (let i = 0; i < call.events.length; i++) {
    const ev = call.events[i];
    const at = t0 + ev.start_sample / call.rate;
    const src = ctx.createBufferSource();
    src.buffer = call.buffers.get(ev.file);
    const gain = ctx.createGain();
    // A phone earpiece: band-limited and thin, so it reads as coming down a line
    // rather than as someone standing in the room.
    const hp = ctx.createBiquadFilter();
    hp.type = "highpass";
    hp.frequency.value = 320;
    const lp = ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = 3400;
    gain.gain.value = 0.9;
    src.connect(hp).connect(lp).connect(gain).connect(out);
    src.start(at);
    nodes.push(src, gain, hp, lp);

    const line = CALL_LINES[i];
    if (line) {
      const delay = Math.max(0, at * 1000 - performance.now() + startedAt);
      timers.push(setTimeout(() => { if (!stopped) onLine?.(line, i); }, delay));
    }
  }

  const endMs = (t0 + call.durationSec) * 1000 - performance.now();
  const done = new Promise((resolve) => {
    timers.push(setTimeout(() => resolve(), Math.max(0, endMs)));
  });

  const stop = () => {
    if (stopped) return;
    stopped = true;
    for (const t of timers) clearTimeout(t);
    for (const n of nodes) { try { n.stop?.(); n.disconnect?.(); } catch { /* already gone */ } }
  };

  return { done, stop };
}

/**
 * The intro sequence.
 *
 * A DOM overlay for the type, a WebGL camera move for the reveal, and the call
 * underneath both. It owns its own timeline because the alternative — driving a
 * cinematic from the gameplay loop — couples the opening to the simulation and makes
 * "skip the intro" mean "half-started world".
 */
export class Intro {
  constructor({ scene, camera, audio, onDone, onPhase = null, root = null } = {}) {
    this.scene = scene;
    this.camera = camera;
    this.audio = audio;
    this.onDone = onDone;
    // Called with the phase name as each part of the opening comes on. The order of
    // these calls *is* the opening, so it is observable rather than implied.
    this.onPhase = onPhase;
    // Resolved lazily so the module can be imported and unit-tested without a DOM.
    this.root = root;
    this.call = null;
    this.playing = null;
    this.finished = false;
    this.el = null;
    this.abort = new AbortController();
    // Playback rate for the opening's own waits. 1 is the authored pace; a
    // capture tool or a very slow device can slow it without touching the timings
    // in the source, which stay the approved ones.
    this.timeScale = 1;
  }

  build() {
    // Idempotent. `run()` calls this, and a caller may already have built the
    // overlay to inspect it; building twice used to stack two copies of the whole
    // opening on top of each other.
    if (this.el) return this.el;
    this.root ??= globalThis.document;
    if (!this.root) throw new Error("intro needs a document");
    const el = this.root.createElement("div");
    el.className = "lv-intro";
    el.setAttribute("role", "dialog");
    el.setAttribute("aria-label", "Opening");
    el.innerHTML = `
      <div class="lv-intro-stage">
        <section class="lv-intro-studio" data-phase="studio">
          <p class="lv-studio-name">${STUDIO.name}</p>
          <p class="lv-studio-line">${STUDIO.line}</p>
        </section>
        <section class="lv-intro-title" data-phase="title">
          <p class="lv-kicker">Cinder City &middot; Night Shift</p>
          <h1 class="lv-wordmark">LEVERAGE</h1>
        </section>
        <section class="lv-intro-call" data-phase="call" hidden>
          <div class="lv-call-card">
            <p class="lv-call-status"><span class="lv-call-dot"></span>Incoming call</p>
            <p class="lv-call-number">Unknown number</p>
            <div class="lv-call-timer" data-field="timer">0:00</div>
          </div>
          <div class="lv-call-caption">
            <p class="lv-call-speaker" data-field="speaker"></p>
            <p class="lv-call-line" data-field="line"></p>
          </div>
        </section>
        <button class="lv-intro-skip" type="button">Skip &nbsp;<kbd>Esc</kbd></button>
      </div>`;
    this.root.body.appendChild(el);
    this.el = el;
    this.skip = el.querySelector(".lv-intro-skip");
    this.skip.addEventListener("click", () => this.skipToEnd(), { signal: this.abort.signal });
    this.root.addEventListener("keydown", (e) => {
      if (e.key === "Escape") this.skipToEnd();
    }, { signal: this.abort.signal });
    return el;
  }

  async run() {
    this.build();
    const el = this.el;
    const wait = (ms) => new Promise((r) => {
      const t = setTimeout(r, ms * this.timeScale);
      this.abort.signal.addEventListener("abort", () => { clearTimeout(t); r(); }, { once: true });
    });

    // 1. Studio identity. Short, quiet, and the only place the studio is named.
    this.onPhase?.("studio");
    el.querySelector('[data-phase="studio"]').classList.add("is-on");
    await wait(1900);
    el.querySelector('[data-phase="studio"]').classList.remove("is-on");

    // 2. Title reveal. The camera eases back over the lane while the wordmark lands.
    const title = el.querySelector('[data-phase="title"]');
    this.onPhase?.("title");
    title.classList.add("is-on");
    this.revealCamera();
    await wait(2200);

    // 3. The call.
    const callPhase = el.querySelector('[data-phase="call"]');
    this.onPhase?.("call");
    callPhase.hidden = false;
    callPhase.classList.add("is-on");
    title.classList.add("is-behind");

    const speakerEl = el.querySelector('[data-field="speaker"]');
    const lineEl = el.querySelector('[data-field="line"]');
    const timerEl = el.querySelector('[data-field="timer"]');

    const ringStart = performance.now();
    const timer = setInterval(() => {
      const s = Math.floor((performance.now() - ringStart) / 1000);
      timerEl.textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
    }, 250);

    if (this.call && this.audio?.ctx && !this.captionsOnly) {
      this.playing = playCall(this.audio.ctx, this.audio, this.call, {
        onLine: (line) => {
          speakerEl.textContent = line.speaker;
          lineEl.textContent = line.text;
          lineEl.classList.remove("is-new");
          // Force a reflow so the class re-triggers the fade for every line.
          void lineEl.offsetWidth;
          lineEl.classList.add("is-new");
        },
      });
      await this.playing.done;
    } else {
      // No decoded audio (a blocked context, a missing file): still run the
      // conversation as captions on the approved timings, so the opening is never
      // silent *and* wordless. The subtitles are the backup, not a substitute.
      const rate = this.call?.rate ?? 44100;
      for (let i = 0; i < CALL_LINES.length; i++) {
        const ev = this.call?.events?.[i];
        const prev = this.call?.events?.[i - 1]?.end_sample ?? 0;
        const next = ev?.start_sample ?? prev;
        await wait(Math.max(300, ((next - prev) / rate) * 1000));
        speakerEl.textContent = CALL_LINES[i].speaker;
        lineEl.textContent = CALL_LINES[i].text;
      }
      await wait(1400);
    }
    clearInterval(timer);
    this.playing?.stop();
    this.playing = null;

    // 4. Out.
    el.classList.add("is-out");
    await wait(700);
    this.finish();
  }

  /** Ease the camera back from the lane so the reveal has something behind it. */
  revealCamera() {
    if (!this.camera || typeof requestAnimationFrame !== "function") return;
    const from = this.camera.position.clone();
    const to = new THREE.Vector3(from.x - 3.4, from.y + 1.5, from.z + 9);
    const start = performance.now();
    const step = () => {
      if (this.finished) return;
      const t = Math.min(1, (performance.now() - start) / 4200);
      const e = 1 - Math.pow(1 - t, 3);
      this.camera.position.lerpVectors(from, to, e);
      this.camera.lookAt(-2, 1.3, -18);
      if (t < 1) requestAnimationFrame(step);
      else this.freeCam = false;
    };
    this.freeCam = true;
    requestAnimationFrame(step);
  }

  skipToEnd() {
    this.playing?.stop();
    this.playing = null;
    this.abort.abort();
    this.finish();
  }

  finish() {
    if (this.finished) return;
    this.finished = true;
    this.el?.classList.add("is-out");
    setTimeout(() => this.el?.remove(), 500);
    this.onDone?.();
  }
}
