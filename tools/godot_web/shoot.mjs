// Shoot the opening from the real engine at a set of times.
// Usage: node tools/godot_web/shoot.mjs --w 720 --h 1280 --out docs/previews/opening/pass --at 0.4,1.0,2.0,3.4,4.4,5.4,6.3,7.2
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import fs from "node:fs";
import { resolve } from "node:path";

const a = process.argv.slice(2);
const opt = (n, d) => { const i = a.indexOf(n); return i >= 0 ? a[i + 1] : d; };
const W = Number(opt("--w", 720)), H = Number(opt("--h", 1280));
const outDir = resolve(opt("--out", "docs/previews/opening/pass"));
const times = opt("--at", "0.4,1.0,2.0,3.4,4.4,5.4,6.3,7.2").split(",").map(Number);
const bootWait = Number(opt("--boot", 20000)); // engine boot cost, measured in wall time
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
p.setDefaultTimeout(900000);
p.on("console", (m) => {
  const t = m.text();
  if (/ERR:|THREW|error|Error/.test(t)) console.log("  " + t.slice(0, 300));
  else if (/OUT: (Godot Engine|OpenGL|Build configuration|LEVERAGE)/.test(t)) console.log("  " + t.slice(0, 200));
});
p.on("pageerror", (e) => console.log("PAGEERR:", String(e).slice(0, 200)));

console.log(`open ${W}x${H}`);
await p.goto(`http://127.0.0.1:8091/pass.html?w=${W}&h=${H}`, { waitUntil: "domcontentloaded", timeout: 300000 });
await p.waitForFunction(() => window.__HARNESS_LOG__?.some((l) => /engine running/.test(l)), { timeout: 900000, polling: 500 })
  .catch(() => console.log("! engine did not report running"));
console.log(`engine up; letting the opening settle ${bootWait} ms, then shooting`);
await new Promise((r) => setTimeout(r, bootWait));

// Whatever the clock says, the pass is what we came for: shoot it in order.
const t0 = Date.now();
let i = 0;
for (const at of times) {
  const wait = at * 1000 - (Date.now() - t0);
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  const file = resolve(outDir, `${String(i).padStart(2, "0")}-t${at.toFixed(1)}s.png`);
  await p.screenshot({ path: file, captureBeyondViewport: false });
  const frames = await p.evaluate(() => window.__FRAME_COUNT__ ?? -1).catch(() => -1);
  console.log(`shot ${String(i).padStart(2, "0")} t=${at}s frames=${frames}`);
  i++;
}
await b.close();
console.log("DONE");
