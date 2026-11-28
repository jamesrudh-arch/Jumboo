// Render the asset inspector to PNGs.
//
// Why this exists: every claim about an asset in this repo has to be backed by a
// picture, and a file listing is not a picture. This drives the repo's own headless
// Chromium (see browser-smoke.mjs for why that binary and not a downloaded one),
// waits for the inspector to report ready, and writes a screenshot per scene.
//
//   node tools/shoot-assets.mjs                # all scenes
//   node tools/shoot-assets.mjs fauna street   # named scenes only
//
// Output: docs/previews/assets/<scene>.png (and .webp-adjacent -small.png)

import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
import fs from "node:fs";
import zlib from "node:zlib";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(here, "..");
const OUT = resolve(web, "docs/previews/assets");
const BASE = process.env.BASE_URL ?? "http://127.0.0.1:8080/";

function unshareLibraries() {
  const target = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(target, "lib/libnss3.so"))) return resolve(target, "lib");
  const bundle = resolve(web, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(bundle)) return null;
  fs.mkdirSync(target, { recursive: true });
  const tar = zlib.brotliDecompressSync(fs.readFileSync(bundle));
  fs.writeFileSync(resolve(target, "deps.tar"), tar);
  const { execFileSync } = require("node:child_process");
  execFileSync("tar", ["-xf", resolve(target, "deps.tar"), "-C", target]);
  return resolve(target, "lib");
}

const scenes = process.argv.slice(2).filter((a) => !a.startsWith("-"));
const want = scenes.length ? scenes : ["fauna", "characters", "street", "anim"];

fs.mkdirSync(OUT, { recursive: true });

const libDir = unshareLibraries();
const browser = await puppeteer.launch({
  protocolTimeout: 600000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, ...(libDir ? { LD_LIBRARY_PATH: libDir } : {}) },
});

let failures = 0;
for (const scene of want) {
  const page = await browser.newPage();
  await page.setViewport({ width: 1600, height: 1000, deviceScaleFactor: 1 });
  const errors = [];
  const missing = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  page.on("response", (r) => {
    if (r.status() >= 400) missing.push(`${r.status()} ${r.url().split("/").slice(-1)[0]}`);
  });
  const extra = process.env.QUERY ? `&${process.env.QUERY}` : "";
  const url = `${BASE}assets.html?scene=${scene}&shot=1${extra}`;
  console.log(`\n== ${scene}`);
  await page.goto(url, { waitUntil: "domcontentloaded", timeout: 300000 });
  try {
    await page.waitForFunction(() => window.__assetInspector?.ready === true,
      { timeout: 420000, polling: 500 });
  } catch (e) {
    console.log("  FAIL: inspector never reported ready");
    console.log("  errors:", errors.slice(0, 4).join(" | ") || "(none)");
    console.log("  http:", missing.slice(0, 4).join(", ") || "(none)");
    failures++;
    await page.close();
    continue;
  }
  const info = await page.evaluate(() => window.__assetInspector);
  // one more frame so shadows and the tone mapper have settled
  await new Promise((r) => setTimeout(r, 900));
  const file = resolve(OUT, `${scene}${process.env.SUFFIX ?? ""}.png`);
  await page.screenshot({ path: file });
  console.log(`  ${info.title}`);
  console.log(`  ${info.stats.length} items, ${info.tris} triangles total -> ${file}`);
  for (const s of info.stats) console.log(`    ${String(s.name).padEnd(34)} ${s.tris}△`);
  if (errors.length) { console.log("  page errors:", errors.slice(0, 3).join(" | ")); failures++; }
  await page.close();
}

await browser.close();
console.log(failures ? `\n${failures} scene(s) failed` : "\nall scenes rendered");
process.exit(failures ? 1 : 0);
