// Photograph the asset catalogue, one shot per pack.
//
//   node tools/shoot-assets.mjs [group ...]
//
// Output: .shots/assets-<group>.png

import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
import fs from "node:fs";
import zlib from "node:zlib";

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(here, "..");
const SHOTS = resolve(web, ".shots");
const BASE = process.env.BASE_URL ?? "http://127.0.0.1:8080/";

function libraries() {
  const target = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(target, "lib/libnss3.so"))) return resolve(target, "lib");
  const bundle = resolve(web, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(bundle)) return null;
  fs.mkdirSync(target, { recursive: true });
  fs.writeFileSync(resolve(target, "deps.tar"), zlib.brotliDecompressSync(fs.readFileSync(bundle)));
  require("node:child_process").execFileSync("tar", ["-xf", resolve(target, "deps.tar"), "-C", target]);
  return resolve(target, "lib");
}

const exe = await chromium.executablePath();
const libDir = libraries();
const browser = await puppeteer.launch({
  protocolTimeout: 600000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: exe, headless: true,
  env: { ...process.env, ...(libDir ? { LD_LIBRARY_PATH: libDir } : {}) },
});

const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 720 });
page.on("pageerror", (e) => console.log("[pageerror]", String(e).slice(0, 200)));
page.on("console", (m) => {
  const t = m.text();
  if (/fail|error|missing/i.test(t)) console.log("[console]", t.slice(0, 200));
});

const url = new URL("assets.html", BASE).href;
await page.goto(url, { waitUntil: "networkidle2", timeout: 300000 });

fs.mkdirSync(SHOTS, { recursive: true });
const requested = process.argv.slice(2);
const buttons = await page.$$eval("#groups button", (bs) => bs.map((b) => b.textContent));
const wanted = requested.length ? requested : buttons;

for (const key of wanted) {
  await page.evaluate((k) => window.showGroup(k), key);
  await page.waitForFunction(() => window.__ready === true, { timeout: 180000, polling: 250 }).catch(() => {});
  // Two frames so the first is not a partially-loaded sheet.
  await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
  const file = resolve(SHOTS, `assets-${key}.png`);
  await page.screenshot({ path: file });
  const info = await page.$eval("#info", (n) => n.textContent);
  console.log(`${key.padEnd(12)} ${info}`);
}

console.log("shots in .shots/");
await browser.close();
