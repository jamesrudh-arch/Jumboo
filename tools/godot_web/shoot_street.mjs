// Screenshot the street at engine-time thresholds.
//
// The other capture scripts key on `window.requestAnimationFrame`, but this engine
// build drives its own main loop and never calls the browser's RAF, so a frame
// counter reads zero forever while the game is visibly running. The game's own
// clock is the only reliable signal, and `CLOCK street <seconds>` already prints it.
//
// Usage: node tools/godot_web/shoot_street.mjs --at 4,12,24 --out /tmp/x [--w 720 --h 1280]
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import fs from "node:fs";
import { resolve } from "node:path";

const a = process.argv.slice(2);
const opt = (n, d) => {
  const i = a.indexOf(n);
  return i >= 0 ? a[i + 1] : d;
};
const W = Number(opt("--w", 720));
const H = Number(opt("--h", 1280));
const outDir = resolve(opt("--out", "/tmp/street"));
const wanted = opt("--at", "4,12,24").split(",").map(Number).sort((x, y) => x - y);
const maxMs = Number(opt("--max", 900000));
fs.mkdirSync(outDir, { recursive: true });

const b = await puppeteer.launch({
  protocolTimeout: 1800000,
  args: [
    ...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage",
    `--window-size=${W},${H}`,
  ],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, LD_LIBRARY_PATH: "/tmp/chromium-libs/lib:" + (process.env.LD_LIBRARY_PATH || "") },
});

const p = await b.newPage();
await p.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
p.on("pageerror", () => {});
await p.goto(`http://127.0.0.1:8091/napi.html?boot=tests/scenes/street.tscn&w=${W}&h=${H}`, {
  waitUntil: "domcontentloaded",
  timeout: 300000,
});

const t0 = Date.now();
let shot = 0;
let lastClock = -1;
while (shot < wanted.length && Date.now() - t0 < maxMs) {
  await new Promise((r) => setTimeout(r, 700));
  const state = await p.evaluate(() => {
    const lines = window.__HARNESS_LOG__.filter((l) => l.includes("CLOCK street"));
    return { line: lines[lines.length - 1] || "", errs: window.__HARNESS_LOG__.filter((l) => /SCRIPT ERROR/.test(l)).slice(0, 2) };
  });
  if (!state.line) continue;
  const m = /CLOCK street ([\d.]+)/.exec(state.line);
  if (!m) continue;
  const clock = Number(m[1]);
  lastClock = clock;
  if (clock < wanted[shot]) continue;
  const file = resolve(outDir, `${String(shot).padStart(2, "0")}-t${Math.floor(clock)}.png`);
  await p.screenshot({ path: file, captureBeyondViewport: false });
  console.log(`shot t=${clock.toFixed(1)} -> ${file}`);
  console.log("   " + state.line.slice(0, 200));
  if (state.errs.length) console.log("   ERR " + state.errs.join(" | ").slice(0, 200));
  shot++;
}

if (shot < wanted.length) console.log(`! captured ${shot}/${wanted.length} (last engine clock ${lastClock})`);
await b.close();
