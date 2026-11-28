// Capture a tour of the game: every M01 location, in one browser session.
//
// One Chromium launch is expensive here (~40 s under software GL) and each extra
// screenshot is nearly free, so the tour does every place in a single run. This is
// the loop for judging whether a level actually reads on screen.
//
//   node tools/capture.mjs            # all M01 places
//   node tools/capture.mjs market     # one place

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
const errors = [];
page.on("pageerror", (e) => errors.push(String(e).slice(0, 120)));
page.on("console", (m) => {
  const t = m.text();
  if (/^\[(packs|districts)\]/.test(t) || /packs\]|districts\]/.test(t)) console.log(t.slice(0, 300));
});

await page.goto(BASE, { waitUntil: "domcontentloaded", timeout: 300000 });
await page.waitForFunction(() => window.LEVERAGE?.state?.ready === true, { timeout: 400000, polling: 1000 });
await page.waitForFunction(() => !document.getElementById("start").disabled, { timeout: 200000, polling: 500 });
await page.evaluate(() => document.getElementById("start").click());
await page.waitForFunction(() => window.LEVERAGE?.state?.story, { timeout: 120000, polling: 250 });

// Places to look at, in the order the mission visits them.
// Places come from the mission's own table, so this tour cannot drift away from
// where the story actually sends the player.
const TOUR = JSON.parse(process.env.TOUR ?? "null") ?? [
  "shop", "charger", "lane", "market", "van", "alleyEast", "sade", "collectors", "dock",
].map((id) => ({ id }));

const only = process.argv[2];
fs.mkdirSync(SHOTS, { recursive: true });

for (const place of TOUR) {
  if (only && place.id !== only) continue;
  // Teleport from the mission's own place table: it is the single source of truth
  // for where a beat happens and which way a player faces there.
  const where = await page.evaluate((p) => {
    const L = window.LEVERAGE;
    const place = L.M01_PLACES?.[p.id];
    if (!place) return null;
    const yaw = place.yaw ?? 0;
    L.world.player.x = place.x;
    L.world.player.z = place.z;
    L.world.player.yaw = yaw;
    L.world.player.aimYaw = yaw;
    L.world.cameraYaw = yaw;
    return { x: place.x, z: place.z, yaw };
  }, place);
  if (!where) { console.log(`${place.id}: not in M01_PLACES`); continue; }
  // Wait until the camera has actually caught up with the player. Software
  // rendering runs at a handful of frames a second, so a fixed sleep is a coin
  // flip; this polls the real distance instead.
  await page.waitForFunction(
    (p) => {
      const L = window.LEVERAGE;
      const c = L.world.camera;
      return Number.isFinite(c.x) && Math.hypot(c.x - p.x, c.z - p.z) < 9;
    },
    { timeout: 90000, polling: 500 },
    where
  ).catch(() => {});
  await page.waitForFunction(
    (p) => {
      const L = window.LEVERAGE;
      return Math.hypot(L.world.player.x - p.x, L.world.player.z - p.z) < 4;
    },
    { timeout: 60000, polling: 400 },
    where
  ).catch(() => {});
  // The smoothed camera lags the player by design; give it a frame or two to
  // settle at the new place before the shot is taken.
  await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
  const info = await page.evaluate(() => {
    const L = window.LEVERAGE;
    const THREE = L.THREE;
    // The raycast is a convenience, not the point of the tool: some instanced
    // geometry cannot be raycast and throws, which used to kill the whole capture
    // after the screenshot was taken. Fail soft.
    let hits = [];
    try {
      const ray = new THREE.Raycaster();
      const origin = new THREE.Vector3(L.camera.position.x, L.camera.position.y, L.camera.position.z);
      const dir = new THREE.Vector3();
      L.camera.getWorldDirection(dir);
      ray.set(origin, dir);
      ray.far = 60;
      hits = ray.intersectObjects(L.scene.children, true)
        .filter((h) => h.object.visible)
        .slice(0, 3)
        .map((h) => ({
          name: h.object.name || h.object.parent?.name || h.object.type,
          dist: +h.distance.toFixed(1),
        }));
    } catch { hits = []; }
    return {
      forward: hits,
      ambient: +(L.weather?.blend?.ambient ?? 0).toFixed(2),
      packs: L.packs?.counts?.() ?? null,
      packFails: L.packs?.failures?.() ?? null,
      districtGroups: L.districts?.children?.length ?? null,
      lamps: L.cityView?.lampLights?.length ?? null,
      exposure: +L.camera?.toneMappingExposure?.toFixed?.(2) ?? null,
      cam: [
        +(L.camera.position.x || 0).toFixed(1),
        +(L.camera.position.y || 0).toFixed(1),
        +(L.camera.position.z || 0).toFixed(1),
      ],
      yaw: +L.world.player.yaw.toFixed(2),
    };
  });
  const file = resolve(SHOTS, `tour-${place.id}.png`);
  await page.screenshot({ path: file });
  console.log(`${place.id.padEnd(8)} ambient=${info.ambient} yaw=${info.yaw} cam=${info.cam.join(",")}` +
    ` packs=${JSON.stringify(info.packs)} city=${info.districtGroups}`);
  console.log("         ahead:", JSON.stringify(info.forward ?? []));
}

if (errors.length) console.log("PAGE ERRORS:", [...new Set(errors)].slice(0, 3));
console.log("shots in .shots/");
await browser.close();
