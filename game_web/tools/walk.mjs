// Capture the real player view, walking the street.
//
// Every earlier attempt to judge the street used a camera I placed by hand, and
// twice that camera ended up inside a parked car or a wall — which says nothing
// about what a player sees. This drives the actual game: Begin, then hold forward
// and capture the chase camera at intervals down the lane.
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { createRequire } from "node:module";
import fs from "node:fs";
import zlib from "node:zlib";
import { resolve } from "node:path";

const require = createRequire(import.meta.url);
const here = new URL("../", import.meta.url).pathname;

function libraries() {
  const dir = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(dir, "lib/libnss3.so"))) return resolve(dir, "lib");
  const br = resolve(here, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(br)) return null;
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(resolve(dir, "deps.tar"), zlib.brotliDecompressSync(fs.readFileSync(br)));
  require("node:child_process").execFileSync("tar", ["-xf", resolve(dir, "deps.tar"), "-C", dir]);
  return resolve(dir, "lib");
}

const libDir = libraries();
const browser = await puppeteer.launch({
  protocolTimeout: 900000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, ...(libDir ? { LD_LIBRARY_PATH: libDir } : {}) },
});

const page = await browser.newPage();
await page.setViewport({ width: 800, height: 500, deviceScaleFactor: 1 });
page.setDefaultTimeout(180000);
page.on("pageerror", (e) => console.log("PAGEERR:", String(e).slice(0, 200)));

const base = process.env.BASE_URL ?? "http://127.0.0.1:8080/";
await page.goto(base, { waitUntil: "domcontentloaded", timeout: 300000 });
await page.waitForFunction(() => window.LEVERAGE?.state?.ready === true, { timeout: 600000, polling: 1000 });

await page.evaluate(() => {
  const b = [...document.querySelectorAll("button")].find((n) => /begin/i.test(n.textContent || ""));
  if (b) b.click();
});
await new Promise((r) => setTimeout(r, 3000));

const out = resolve(here, "../docs/shots/stage6-rebuild");
fs.mkdirSync(out, { recursive: true });

// Walk down the lane in bursts, capturing the chase camera at each stop.
const stops = 4;
for (let i = 0; i < stops; i++) {
  const info = await page.evaluate(() => {
    const L = window.LEVERAGE;
    return {
      x: +L.world.player.x.toFixed(1),
      z: +L.world.player.z.toFixed(1),
      cam: [L.camera.position.x, L.camera.position.y, L.camera.position.z].map((v) => +v.toFixed(1)),
    };
  });
  await page.screenshot({ path: resolve(out, `walk-${i}.png`), captureBeyondViewport: false });
  console.log(`walk-${i}.png  player (${info.x}, ${info.z})  cam ${info.cam.join(",")}`);

  // Hold forward for a while, then stop and let the camera settle.
  await page.evaluate(async () => {
    const L = window.LEVERAGE;
    L.world.setInput({ moveX: 0, moveZ: 1 });
    await new Promise((r) => setTimeout(r, 1100));
    L.world.setInput({ moveX: 0, moveZ: 0 });
  });
  await new Promise((r) => setTimeout(r, 600));
}

await browser.close();
