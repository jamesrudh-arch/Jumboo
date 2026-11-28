// Scene inventory + top-down render.
//
// The street was drawn twice: once as extruded boxes from `cityview.js` and once
// as authored models. Hiding the boxes was not enough — they still existed in the
// scene graph and still cost fill rate. This tool says exactly what is in the
// scene, so the purged build can be checked against it.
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
await page.setViewport({ width: 960, height: 600, deviceScaleFactor: 1 });
page.setDefaultTimeout(180000);
page.on("console", (m) => {
  const t = m.text();
  if (/^\[(packs|districts|kit)\]/.test(t)) console.log(t.slice(0, 240));
});

const base = process.env.BASE_URL ?? "http://127.0.0.1:8080/";
await page.goto(base, { waitUntil: "domcontentloaded", timeout: 300000 });
await page.waitForFunction(() => window.LEVERAGE?.state?.ready === true, { timeout: 600000, polling: 1000 });

// The title card covers the street; dismiss it so the captures show the world.
await page.evaluate(() => {
  const b = [...document.querySelectorAll("button")].find((n) => /begin/i.test(n.textContent || ""));
  if (b) b.click();
});
await new Promise((r) => setTimeout(r, 2500));

const report = await page.evaluate(() => {
  const L = window.LEVERAGE;
  const THREE = L.THREE;
  const rows = [];
  const walk = (obj, depth, path) => {
    if (depth > 2) return;
    let tris = 0, meshes = 0;
    obj.traverse((o) => {
      if (!o.isMesh) return;
      meshes++;
      const g = o.geometry;
      const n = g?.index ? g.index.count / 3 : (g?.attributes?.position?.count ?? 0) / 3;
      tris += n * (o.isInstancedMesh ? o.count : 1);
    });
    if (meshes) rows.push({ path: path || "(scene)", meshes, tris: Math.round(tris), visible: obj.visible });
    for (const c of obj.children) if (c.children?.length || c.isMesh) walk(c, depth + 1, path ? `${path}/${c.name || c.type}` : (c.name || c.type));
  };
  walk(L.scene, 0, "");
  // Tree sizes, measured rather than assumed.
  const trees = [];
  L.scene.traverse((o) => {
    if (!/^kit-tree-/.test(o.name || "")) return;
    const b = new THREE.Box3().setFromObject(o);
    const sz = b.getSize(new THREE.Vector3());
    trees.push({ name: o.name, count: o.count ?? 1, w: +sz.x.toFixed(1), h: +sz.y.toFixed(1), y: +b.min.y.toFixed(2) });
  });
  // Do the authored buildings stay inside the lane's clear corridor?
  const laneVol = new THREE.Box3(new THREE.Vector3(-13.5, 0, -53), new THREE.Vector3(13.5, 30, 13));
  const intruders = [];
  L.scene.traverse((o) => {
    if (!/^frontage-|^district-|^civic/.test(o.name || "")) return;
    if (o.parent?.name === "lane-frontage" && !/^frontage-/.test(o.name || "")) return;
    const b = new THREE.Box3().setFromObject(o);
    if (!b.intersectsBox(laneVol)) return;
    if (/^frontage-/.test(o.name || "")) return; // frontage is meant to line the lane
    intruders.push({ name: o.name, min: b.min.toArray().map((v) => +v.toFixed(1)), max: b.max.toArray().map((v) => +v.toFixed(1)) });
  });
  // What is directly under the player, and what is the near ground?
  const down = new THREE.Raycaster(new THREE.Vector3(-8.6, 4, -14), new THREE.Vector3(0, -1, 0), 0.1, 20);
  const under = down.intersectObjects(L.scene.children, true)
    .filter((h) => { for (let p = h.object; p; p = p.parent) if (!p.visible) return false; return true; })
    .slice(0, 4)
    .map((h) => ({ d: +h.distance.toFixed(2), y: +h.point.y.toFixed(2), name: h.object.name || h.object.type, parent: h.object.parent?.name, gparent: h.object.parent?.parent?.name, col: h.object.material?.color?.getHexString?.() }));
  // Everything big and green in the whole scene.
  const greens = [];
  L.scene.traverse((o) => {
    if (!o.isMesh) return;
    const c = o.material?.color;
    if (!c) return;
    const { r, g, b } = c;
    if (g > r * 1.25 && g > b * 1.25 && g > 0.12) {
      const bb = new THREE.Box3().setFromObject(o);
      const sz = bb.getSize(new THREE.Vector3());
      greens.push({ name: o.name || o.type, parent: o.parent?.name, color: c.getHexString(), size: sz.toArray().map((v) => +v.toFixed(1)), minY: +bb.min.y.toFixed(2) });
    }
  });
  const lights = [];
  L.scene.traverse((o) => { if (o.isLight) lights.push({ type: o.type, intensity: +o.intensity?.toFixed(2), y: +o.position.y.toFixed(1) }); });

  return {
    trees, lights, intruders, under, greens,
    rows: rows.sort((a, b) => b.tris - a.tris).slice(0, 40),
    packs: L.packs?.counts?.() ?? null,
    districts: L.districts?.children?.map((c) => ({ name: c.name, kids: c.children.length })) ?? null,
  };
});

console.log("\n--- biggest contributors ---");
for (const r of report.rows) console.log(`${String(r.tris).padStart(8)}  ${r.visible ? " " : "H"}  ${r.path}`);
console.log("\nunder player:", JSON.stringify(report.under));
console.log("\ngreen meshes:", report.greens.length, JSON.stringify(report.greens.slice(0, 10)));
console.log("\nlane intruders:", report.intruders.length, JSON.stringify(report.intruders.slice(0, 6)));
console.log("\ntrees:", JSON.stringify(report.trees));
console.log("lights:", JSON.stringify(report.lights));
console.log("\npacks:", JSON.stringify(report.packs));
console.log("districts:", JSON.stringify(report.districts));

// Top-down of the playable lane, plus an eye-level view down the street.
const shots = [
  { name: "top", pos: [-4, 95, -18], look: [-4, 0, -20] },
  { name: "lane", pos: [-8.6, 1.7, 6], look: [-6, 1.5, -40] },
  { name: "kerb", pos: [0, 1.7, -12], look: [-10, 2.2, -34] },
];
for (const s of shots) {
  await page.evaluate((s) => {
    const L = window.LEVERAGE;
    L.state.paused = true;
    const cam = L.camera;
    cam.position.set(...s.pos);
    cam.lookAt(...s.look);
    cam.updateMatrixWorld();
    // render() defers to this instead of the player boom.
    L.state.freeCamera = cam;
    // Let the game's own loop draw; just move the camera and unpause the weather.
    L.camera.position.set(...s.pos);
    L.camera.lookAt(...s.look);
    L.camera.updateMatrixWorld();
  }, s);
  await new Promise((r) => setTimeout(r, 400));
  fs.mkdirSync(resolve(here, ".shots"), { recursive: true });
  await page.screenshot({ path: resolve(here, ".shots", `inspect-${s.name}.png`), captureBeyondViewport: false });
  console.log("shot:", `.shots/inspect-${s.name}.png`);
}

await browser.close();
