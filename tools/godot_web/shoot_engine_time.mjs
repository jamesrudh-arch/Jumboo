// Shoot the opening against ENGINE time, not wall time.
//
// The engine is pumped with fixed deltas, so its clock runs several times faster than
// the wall clock in this harness. Pairing screenshots with wall-clock seconds therefore
// catches whatever the pass happens to be doing, not the moment asked for. This script
// watches the CLOCK lines the intro prints and takes each shot when the engine reports
// the wanted time.
//
// Usage: node tools/godot_web/shoot_engine_time.mjs --out dir --w 720 --h 1280 --at 1.5,3.0,4.2,5.2,6.5
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import fs from "node:fs";
import { resolve } from "node:path";

const a = process.argv.slice(2);
const opt = (n, d) => { const i = a.indexOf(n); return i >= 0 ? a[i + 1] : d; };
const W = Number(opt("--w", 720)), H = Number(opt("--h", 1280));
const outDir = resolve(opt("--out", "/tmp/shots"));
const wanted = opt("--at", "1.5,3.0,4.2,5.2,6.5").split(",").map(Number);
const maxMs = Number(opt("--max", 600000));
fs.mkdirSync(outDir, { recursive: true });

const b = await puppeteer.launch({
  protocolTimeout: 1800000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage",
    "--autoplay-policy=no-user-gesture-required", `--window-size=${W},${H}`],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, LD_LIBRARY_PATH: "/tmp/chromium-libs/lib:" + (process.env.LD_LIBRARY_PATH || "") },
});
const p = await b.newPage();
await p.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
p.on("pageerror", () => {});

await p.goto(`http://127.0.0.1:8091/napi.html?w=${W}&h=${H}`, { waitUntil: "domcontentloaded", timeout: 300000 });
await p.waitForFunction(() => window.__HARNESS_LOG__?.some((l) => /pump started|iteration threw/.test(l)), { timeout: 600000, polling: 250 });
if (await p.evaluate(() => window.__HARNESS_LOG__.some((l) => /iteration threw/.test(l)))) {
  console.log("! pump failed:", await p.evaluate(() => window.__HARNESS_LOG__.filter((l) => /threw/.test(l))));
}

// The engine prints its own clock; read it back on every poll.
const seen = new Set();
const t0 = Date.now();
let i = 0;
while (i < wanted.length && Date.now() - t0 < maxMs) {
  // Engine prints arrive prefixed ("OUT: CLOCK ident 1.20"), so match the marker.
  const clocks = await p.evaluate(() => window.__HARNESS_LOG__.filter((l) => l.includes("CLOCK ")));
  // Latest clock line for each phase, in order.
  for (const line of clocks) {
    if (seen.has(line)) continue;
    seen.add(line);
    const parts = line.trim().split(/\s+/);
    const at = parts.indexOf("CLOCK");
    const phase = parts[at + 1];
    const value = parts[at + 2];
    const t = Number(value);
    if (t + 0.05 < wanted[i]) continue;
    const file = resolve(outDir, `${String(i).padStart(2, "0")}-${phase}-${value}s.png`);
    await p.screenshot({ path: file, captureBeyondViewport: false });
    console.log(`shot ${String(i).padStart(2, "0")} phase=${phase} engine_t=${value}s -> ${file}`);
    i++;
    if (i >= wanted.length) break;
  }
  await new Promise((r) => setTimeout(r, 60));
}
if (i < wanted.length) console.log(`! only captured ${i}/${wanted.length} before the deadline`);
const tail = await p.evaluate(() => window.__HARNESS_LOG__.filter((l) => !l.startsWith("CLOCK")).slice(-12));
console.log("--- engine ---");
for (const l of tail) console.log("  " + l);
await b.close();
console.log("DONE");
