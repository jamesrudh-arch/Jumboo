// Shoot the game and put the pictures in the repository.
//
//   node tools/shots.mjs            # every shot in the tour
//   node tools/shots.mjs boot       # one named shot, for iterating
//
// Why this is a tool in the repo and not a throwaway script: a picture of the build
// is evidence, and evidence has to be reproducible, dated and committed. Two rules
// follow from that, and they are the two that were broken before.
//
//   1. Every run deletes `docs/previews/` first. A screenshot of a build that no
//      longer exists is worse than no screenshot, because it gets quoted as if it
//      were current.
//   2. The manifest next to the pictures records the commit they were taken from,
//      the viewport, and the numbers the game reported about the scene. If the
//      pictures and the commit ever disagree, the manifest is how you find out.
//
// The browser is the same headless Chromium the rest of the tooling uses, at a phone
// viewport: 393 x 852 at 2x, which is an iPhone 15. A desktop 1280x720 frame of a
// mobile game is a lie about what the game looks like.

import fs from "node:fs";
import { execFileSync, spawn } from "node:child_process";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import zlib from "node:zlib";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");
const OUT = resolve(root, "docs/previews");

// The phone. 393 x 852 is the CSS viewport of an iPhone 15; at 2x the PNG is
// 786 x 1704, which is what a screenshot from the device would be.
const VIEW = { width: 393, height: 852, deviceScaleFactor: 2 };
const PORT = Number(process.env.PORT || 8080);
const URL_BASE = `http://127.0.0.1:${PORT}/`;

const wanted = process.argv[2] ?? "all";

/** Chromium's shared libraries, unpacked once. */
function libPath() {
  const dir = "/tmp/leverage-chromium";
  const marker = resolve(dir, "lib/libnss3.so");
  if (fs.existsSync(marker)) return resolve(dir, "lib");
  const blob = resolve(root, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(blob)) return "";
  fs.mkdirSync(dir, { recursive: true });
  const tar = resolve(dir, "deps.tar");
  fs.writeFileSync(tar, zlib.brotliDecompressSync(fs.readFileSync(blob)));
  execFileSync("tar", ["-xf", tar, "-C", dir]);
  return resolve(dir, "lib");
}

async function startServer() {
  const proc = spawn(process.execPath, ["server.mjs"], { cwd: root, stdio: "ignore" });
  for (let i = 0; i < 80; i++) {
    await new Promise((r) => setTimeout(r, 200));
    try {
      if ((await fetch(URL_BASE, { method: "HEAD" })).ok) return proc;
    } catch { /* not yet */ }
  }
  proc.kill();
  throw new Error("the server did not start");
}

async function open() {
  const puppeteer = (await import("puppeteer-core")).default;
  const chromium = (await import("@sparticuz/chromium")).default;
  const browser = await puppeteer.launch({
    protocolTimeout: 1_800_000,
    args: [
      ...chromium.args,
      "--no-sandbox",
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
      "--disable-dev-shm-usage",
      "--force-device-scale-factor=2",
    ],
    executablePath: await chromium.executablePath(),
    headless: true,
    env: { ...process.env, LD_LIBRARY_PATH: libPath() },
  });
  const page = await browser.newPage();
  await page.setViewport(VIEW);
  const log = [];
  page.on("console", (m) => log.push(m.text()));
  page.on("pageerror", (e) => log.push(`PAGEERROR ${e.message}`));
  return { browser, page, log };
}

/** Wait until the game says it has drawn, not until a guess of a timeout. */
async function settle(page, frames = 30) {
  await page.evaluate(
    (n) => new Promise((done) => {
      let i = 0;
      const tick = () => (++i >= n ? done() : requestAnimationFrame(tick));
      requestAnimationFrame(tick);
    }),
    frames,
  );
}

// ---------------------------------------------------------------------------

const shots = {
  async boot(page) {
    await page.goto(URL_BASE, { waitUntil: "domcontentloaded" });
    await page.waitForSelector("#boot", { timeout: 120_000 });
    // The boot card itself, before the city replaces it.
    await new Promise((r) => setTimeout(r, 350));
    return { name: "00-boot", note: "the boot card, before the canvas takes over" };
  },

  async live(page) {
    await page.goto(URL_BASE, { waitUntil: "networkidle2" });
    await page.waitForFunction(() => window.LEVERAGE?.city?.clock >= 0, { timeout: 300_000, polling: 300 });
    await settle(page, 90);
    return { name: "01-city-live", note: "the street, at the spawn, after the first frames" };
  },
};

async function main() {
  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });

  const commit = (() => {
    try { return execFileSync("git", ["rev-parse", "--short", "HEAD"], { cwd: root }).toString().trim(); }
    catch { return "unknown"; }
  })();

  const server = await startServer();
  const { browser, page, log } = await open();
  const manifest = {
    commit,
    takenAt: new Date().toISOString(),
    viewport: `${VIEW.width}x${VIEW.height} @${VIEW.deviceScaleFactor}x`,
    node: process.version,
    shots: [],
  };

  try {
    const names = wanted === "all" ? Object.keys(shots) : [wanted];
    for (const name of names) {
      if (!shots[name]) throw new Error(`no shot named ${name}`);
      const info = await shots[name](page);
      const file = resolve(OUT, `${info.name}.png`);
      await page.screenshot({ path: file });
      const scene = await page.evaluate(() => {
        const r = window.LEVERAGE?.renderer;
        return {
          fps: r?.fps ?? null,
          pixelRatio: r?.ratio ?? null,
          drawCalls: r?.three?.info?.render?.calls ?? null,
          triangles: r?.three?.info?.render?.triangles ?? null,
          programs: r?.three?.info?.programs?.length ?? null,
          textures: r?.three?.info?.memory?.textures ?? null,
        };
      });
      manifest.shots.push({
        file: `docs/previews/${info.name}.png`,
        note: info.note,
        bytes: fs.statSync(file).size,
        scene,
      });
      console.log(`  ${info.name}.png  ${Math.round(fs.statSync(file).size / 1024)} kB  ${scene.triangles ?? "?"} tris  ${scene.drawCalls ?? "?"} calls`);
    }
    manifest.log = log.filter((l) => /\[|PAGEERROR|Error/.test(l)).slice(0, 30);
  } finally {
    await browser.close().catch(() => {});
    server.kill();
  }

  fs.writeFileSync(resolve(OUT, "manifest.json"), `${JSON.stringify(manifest, null, 2)}\n`);
  const md = [
    "# Preview",
    "",
    `Taken from \`${commit}\` on ${manifest.takenAt} at ${manifest.viewport}, in headless Chromium`,
    "with a software GL stack. Regenerate with `npm run shots`.",
    "",
    "| shot | what it shows | triangles | draw calls |",
    "|---|---|---|---|",
    ...manifest.shots.map((s) => `| [${s.file.split("/").pop()}](${s.file.split("/").pop()}) | ${s.note} | ${s.scene.triangles ?? "—"} | ${s.scene.drawCalls ?? "—"} |`),
    "",
  ].join("\n");
  fs.writeFileSync(resolve(OUT, "README.md"), md);
  console.log(`\n${manifest.shots.length} shot(s) in docs/previews, from ${commit}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
