// Boot the REAL entry scene (main.tscn) and screenshot it over time.
//
// Every other capture script uses `?boot=` to swap in a test scene, which is exactly the
// path that works - and it hid the fact that the real entry scene showed nothing on a
// device. This captures what a player actually sees from launch: the studio mark, the
// wordmark, the phone call, then the street.
//
// Usage: node tools/godot_web/shoot_boot.mjs --out DIR [--w 1280 --h 720] [--times 3,8,20,45]
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { spawn } from "node:child_process";
import fs from "node:fs";
import { resolve } from "node:path";

const a = process.argv.slice(2);
const opt = (n, d) => {
  const i = a.indexOf(n);
  return i >= 0 ? a[i + 1] : d;
};
const W = Number(opt("--w", 1280));
const H = Number(opt("--h", 720));
const outDir = resolve(opt("--out", "/tmp/boot"));
const times = opt("--times", "3,8,15,25,40,55").split(",").map(Number);
const maxMs = Number(opt("--max", 240000));
const page = opt("--page", "napi.html");
const extra = opt("--query", "");
fs.mkdirSync(outDir, { recursive: true });

const srv = spawn(process.execPath, [resolve("tools/godot_web/serve.mjs")], {
  env: { ...process.env, PORT: "8093" },
  stdio: "ignore",
});
await new Promise((r) => setTimeout(r, 1200));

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
const logs = [];
p.on("console", (m) => logs.push(m.text()));
p.on("pageerror", (e) => logs.push("PAGEERR " + e.message));
await p.goto(`http://127.0.0.1:8093/${page}?w=${W}&h=${H}${extra}`, {
  waitUntil: "domcontentloaded",
  timeout: 300000,
});

const t0 = Date.now();
for (const at of times) {
  while (Date.now() - t0 < at * 1000) await new Promise((r) => setTimeout(r, 250));
  if (Date.now() - t0 > maxMs) break;
  const file = resolve(outDir, `boot-${String(at).padStart(2, "0")}s.png`);
  await p.screenshot({ path: file, captureBeyondViewport: false });
  console.log(`shot t=${at}s -> ${file}`);
}

// Report what the page said: a blank screen with a silent log is a different fault from a
// blank screen with a parse error, and the difference is the whole diagnosis.
const relevant = logs.filter((l) =>
  /CLOCK|OPENING|CALL|ERROR|error|rejection|staged|fail/i.test(l));
console.log("--- log tail ---");
for (const l of relevant.slice(-28)) console.log(l.slice(0, 220));

await b.close();
srv.kill();
