// What is actually in front of the camera?
//
// Raycasts a grid through the live gameplay camera and reports every hit with its
// ancestry, size and colour. Also grabs frames as canvas data URLs, which is far
// faster than a CDP screenshot on a software rasteriser.
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { createRequire } from "node:module";
import fs from "node:fs";
import zlib from "node:zlib";
import { resolve } from "node:path";

const require = createRequire(import.meta.url);
const here = new URL("../", import.meta.url).pathname;

function libs() {
  const d = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(d, "lib/libnss3.so"))) return resolve(d, "lib");
  const b = resolve(here, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(b)) return null;
  fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(resolve(d, "deps.tar"), zlib.brotliDecompressSync(fs.readFileSync(b)));
  require("node:child_process").execFileSync("tar", ["-xf", resolve(d, "deps.tar"), "-C", d]);
  return resolve(d, "lib");
}

const lib = libs();
const browser = await puppeteer.launch({
  protocolTimeout: 900000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, ...(lib ? { LD_LIBRARY_PATH: lib } : {}) },
});
const page = await browser.newPage();
await page.setViewport({ width: 800, height: 500, deviceScaleFactor: 1 });
page.setDefaultTimeout(240000);
await page.goto(process.env.BASE_URL ?? "http://127.0.0.1:8080/", { waitUntil: "domcontentloaded", timeout: 300000 });
await page.waitForFunction(() => window.LEVERAGE?.state?.ready === true, { timeout: 600000, polling: 1000 });
await page.evaluate(() => {
  const b = [...document.querySelectorAll("button")].find((n) => /begin/i.test(n.textContent || ""));
  if (b) b.click();
});
await new Promise((r) => setTimeout(r, 3000));

const hits = await page.evaluate(() => {
  const L = window.LEVERAGE;
  const THREE = L.THREE;
  const cam = L.camera;
  cam.updateMatrixWorld();
  const rc = new THREE.Raycaster();
  const out = [];
  // NDC grid, concentrated on the lower half where the green is.
  for (const ndcY of [0.1, -0.2, -0.5, -0.8]) {
    for (const ndcX of [-0.8, -0.4, 0, 0.4, 0.8]) {
      rc.setFromCamera({ x: ndcX, y: ndcY }, cam);
      rc.far = 200;
      const list = rc.intersectObjects(L.scene.children, true)
        .filter((h) => { for (let p = h.object; p; p = p.parent) if (!p.visible) return false; return true; });
      const h = list[0];
      if (!h) { out.push({ ndcX, ndcY, none: true }); continue; }
      const chain = [];
      for (let p = h.object; p && chain.length < 4; p = p.parent) chain.push(p.name || p.type);
      const bb = new THREE.Box3().setFromObject(h.object);
      out.push({
        ndcX, ndcY,
        dist: +h.distance.toFixed(1),
        point: h.point.toArray().map((v) => +v.toFixed(1)),
        chain,
        size: bb.getSize(new THREE.Vector3()).toArray().map((v) => +v.toFixed(1)),
        min: bb.min.toArray().map((v) => +v.toFixed(1)),
        col: h.object.material?.color?.getHexString?.(),
        geo: h.object.geometry?.type,
      });
    }
  }
  return out;
});

for (const h of hits) {
  if (h.none) { console.log(h.ndcX, h.ndcY, "nothing"); continue; }
  console.log(
    `${String(h.ndcX).padStart(5)} ${String(h.ndcY).padStart(5)}  d=${String(h.dist).padStart(6)}`,
    `pt=${JSON.stringify(h.point)}`.padEnd(22),
    `chain=${h.chain.filter(Boolean).join("<")}`.padEnd(42),
    `size=${JSON.stringify(h.size)}`.padEnd(24),
    `y=${h.min?.[1]}`, `col=${h.col}`, h.geo,
  );
}

// Frames as data URLs: no CDP screenshot round trip.
const shots = await page.evaluate(() => {
  const L = window.LEVERAGE;
  const gl = L.renderer;
  gl.render(L.scene, L.camera);
  return { url: gl.domElement.toDataURL("image/png") };
});
const outDir = resolve(here, "../docs/shots/stage6-rebuild");
fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(resolve(outDir, "probe-view.png"), Buffer.from(shots.url.split(",")[1], "base64"));
console.log("wrote probe-view.png");

await browser.close();
