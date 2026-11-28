// Boot the real Godot engine (WASM) against this project and report what it does.
//
// This exists because the only honest way to judge the opening is to run it. The
// engine is a genuine Godot 4.7.2 build compiled to wasm32; it renders through
// WebGL2 in headless Chromium with SwiftShader, so a frame from here is a frame the
// player would see, minus device-specific timing.
//
// Usage:
//   node tools/godot_harness.mjs --shots docs/shots/x --at 1.5,4.0,12
//   node tools/godot_harness.mjs --script res://tests/identity_smoke.gd
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { createRequire } from "node:module";
import fs from "node:fs";
import zlib from "node:zlib";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, "../..");

function libs() {
  const d = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(d, "lib/libnss3.so"))) return resolve(d, "lib");
  const b = resolve(repo, "game_web/node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(b)) return null;
  fs.mkdirSync(resolve(d, "lib"), { recursive: true });
  fs.writeFileSync(resolve(d, "deps.tar"), zlib.brotliDecompressSync(fs.readFileSync(b)));
  require("node:child_process").execFileSync("tar", ["-xf", resolve(d, "deps.tar"), "-C", resolve(d, "lib")]);
  return resolve(d, "lib");
}

const args = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : dflt;
};
const shotDir = opt("--shots", null);
const times = (opt("--at", "0.5,2.0,3.5,5.0,7.0,10.0,14.0,20.0,30.0") || "").split(",").map(Number);
const runScript = opt("--script", null);
const url = opt("--url", "http://127.0.0.1:8091/");
const totalMs = Number(opt("--total", "0")) || Math.max(...times) * 1000 + 3000;

const lib = libs();
const browser = await puppeteer.launch({
  protocolTimeout: 1800000,
  args: [
    ...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage",
    "--autoplay-policy=no-user-gesture-required", "--window-size=980,560",
  ],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, ...(lib ? { LD_LIBRARY_PATH: lib } : {}) },
});
const page = await browser.newPage();
await page.setViewport({ width: 960, height: 540, deviceScaleFactor: 1 });
page.setDefaultTimeout(600000);
page.on("console", (m) => {
  const t = m.text();
  if (!/^\[engine\] (engine ready|pack)/.test(t)) console.log("PAGE:", t.slice(0, 300));
});
page.on("pageerror", (e) => console.log("PAGEERR:", String(e).slice(0, 300)));

if (shotDir) fs.mkdirSync(resolve(repo, shotDir), { recursive: true });

await page.goto(url, { waitUntil: "domcontentloaded", timeout: 300000 });
// The engine takes a while to instantiate in software; wait for the harness log.
await page
  .waitForFunction(() => window.__HARNESS_LOG__?.some((l) => /engine ready/.test(l)) || window.__HARNESS_LOG__?.some((l) => /error|Error|abort/.test(l)), {
    timeout: 900000, polling: 500,
  })
  .catch(() => {});

const t0 = Date.now();
let shotIndex = 0;
for (const at of times) {
  const wait = at * 1000 - (Date.now() - t0);
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  const frames = await page.evaluate(() => window.__FRAME_COUNT__ ?? -1).catch(() => -1);
  const logs = await page.evaluate(() => window.__HARNESS_LOG__.slice(0, 40)).catch(() => []);
  if (shotDir) {
    const name = `${String(shotIndex).padStart(2, "0")}-t${at}s.png`;
    await page.screenshot({ path: resolve(repo, shotDir, name), captureBeyondViewport: false });
    console.log(`shot ${name} frames=${frames}`);
    shotIndex += 1;
  }
  if (logs.length && shotIndex === 1) console.log("LOGS:\n" + logs.map((l) => "  " + l).join("\n"));
}
const final = await page.evaluate(() => window.__HARNESS_LOG__ ?? []).catch(() => []);
console.log("--- engine log ---");
for (const l of final.slice(0, 80)) console.log(" ", l);
const info = await page.evaluate(() => window.__HARNESS_INFO__ ?? null).catch(() => null);
if (info) console.log("INFO:", JSON.stringify(info));
await browser.close();
