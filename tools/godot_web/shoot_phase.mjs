// Shoot keyed to the CALL SCENE's own clock instead of wall time.
//
// The warehouse made the frame cost much less predictable, so a screenshot at "13
// seconds" no longer lands where it used to. The call scene prints CAMDBG with its own
// elapsed seconds; this waits for those and shoots.
//
// Usage: node tools/godot_web/shoot_phase.mjs --out dir --w 720 --h 1280 --at 2,10,18,26
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import fs from "node:fs";
import { resolve } from "node:path";

const a = process.argv.slice(2);
const opt = (n, d) => { const i = a.indexOf(n); return i >= 0 ? a[i + 1] : d; };
const W = Number(opt("--w", 540)), H = Number(opt("--h", 960));
const outDir = resolve(opt("--out", "/tmp/phase"));
const wanted = opt("--at", "2,10,18,26").split(",").map(Number);
const maxMs = Number(opt("--max", 300000));
// Which printed clock to key on. The call scene prints "CAMDBG t=...", the identity
// prints "CLOCK title 2.61": both carry an elapsed-seconds number, which is what we wait on.
const pattern = opt("--pattern", "CAMDBG");
// Either "CAMDBG t=12 ..." or "CLOCK title 2.61" — both key on elapsed seconds.
const figure = new RegExp(pattern + ".*?(?:t=|\\s)(\\d+(?:\\.\\d+)?)");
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
await p.waitForFunction(() => window.__HARNESS_LOG__?.some((l) => /pump started/.test(l)), { timeout: 600000, polling: 250 });

const t0 = Date.now();
let i = 0;
const seen = new Set();
while (i < wanted.length && Date.now() - t0 < maxMs) {
  const lines = await p.evaluate((pat) => window.__HARNESS_LOG__.filter((l) => l.includes(pat)), pattern);
  for (const line of lines) {
    if (seen.has(line)) continue;
    seen.add(line);
    const m = figure.exec(line);
    if (!m) continue;
    const t = Math.floor(Number(m[1]));
    if (t < wanted[i]) continue;
    const file = resolve(outDir, `${String(i).padStart(2, "0")}-t${t}.png`);
    await p.screenshot({ path: file, captureBeyondViewport: false });
    console.log(`shot t=${t} -> ${file}`);
    console.log("   " + line.slice(0, 160));
    console.log("   " + line.slice(0, 220));
    i++;
    if (i >= wanted.length) break;
  }
  await new Promise((r) => setTimeout(r, 120));
}
if (i < wanted.length) console.log(`! captured ${i}/${wanted.length}`);
await b.close();
