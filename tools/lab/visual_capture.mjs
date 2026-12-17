#!/usr/bin/env node
// Capture real rendered frames of the game from the Godot web runtime.
//
//   node tools/lab/visual_capture.mjs [scene.tscn] [seconds] [shots]
//
// WHY THIS EXISTS. Every prior visual claim in this project was UNVERIFIED because "there is no
// GPU". That was half true: there is no hardware GPU, but the sandbox has a SwiftShader software
// rasteriser, a Godot 4.7.2 wasm32 build, and a Chromium that can reach it. The missing pieces were
// environmental (Chromium could not load libnss3; the harness had no beacon/shot endpoints; the
// project was mirrored into the wasm filesystem one HTTP request per file) and each is now fixed.
//
// WHAT A CAPTURE IS. The PNGs are `canvas.toDataURL()` taken from the live page immediately after
// the engine drew a frame, i.e. pixels that the engine's own renderer produced through WebGL2. They
// are not mock-ups, and they are not taken from a design document.
//
// WHAT IT IS NOT. SwiftShader is a CPU rasteriser: it proves geometry, materials, lighting, skinning
// and composition are correct, and it proves NOTHING about frame rate on a phone. Mobile/Metal
// performance still needs a device (B-02). A frame captured here can differ from Metal in shading
// precision and shadow quality; treat it as strong evidence of appearance, not final.
import { createRequire } from 'node:module';
import { spawn } from 'node:child_process';
import { mkdirSync, readdirSync, existsSync, readFileSync } from 'node:fs';
import { resolve, join } from 'node:path';

const require = createRequire('/home/user/.cache/browser-test/');
const puppeteer = require('puppeteer-core');
const chromium = require('@sparticuz/chromium');

const ROOT = resolve('tools/godot_web');
const scene = process.argv[2] ?? 'main.tscn';
const seconds = Number(process.argv[3] ?? 240);
const shots = Number(process.argv[4] ?? 10);
const OUT = resolve(process.env.SHOTS_DIR ?? '/tmp/shots');
const PORT = Number(process.env.PROBE_PORT ?? 8500);
mkdirSync(OUT, { recursive: true });

// The harness mirrors the project file by file, so the mirror must match the pack it bootstraps.
// A stale mirror is the difference between a black frame and the game.
if (!existsSync(join(ROOT, 'files.json')) || !existsSync(join(ROOT, 'gf'))) {
  console.error('missing files.json or gf/ — run tools/pipeline/sync_web_assets.mjs');
  process.exit(2);
}

const server = spawn('node', [join(ROOT, 'serve.mjs')], {
  env: { ...process.env, PROBE_PORT: String(PORT), PROBE_OUT: OUT, WEB_ROOT: ROOT },
  stdio: ['ignore', 'pipe', 'pipe'],
});
const cleanup = () => { try { server.kill('SIGKILL'); } catch { /* gone */ } };
process.on('exit', cleanup);
await new Promise((res, rej) => {
  const t = setTimeout(() => { cleanup(); rej(new Error(`server did not start on ${PORT}`)); }, 10000);
  server.stdout.on('data', (d) => { if (String(d).includes('LISTEN')) { clearTimeout(t); res(); } });
});

const browser = await puppeteer.launch({
  executablePath: await chromium.executablePath(),
  // libnss3/nspr are not installed system-wide; tools/godot_web/README.md records where they come
  // from and the wrapper that puts them on LD_LIBRARY_PATH.
  args: [...chromium.args, '--disable-dev-shm-usage', '--no-sandbox', '--mute-audio',
    '--enable-unsafe-swiftshader'],
  headless: true,
  protocolTimeout: 900000,
});
const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 720 });
page.on('pageerror', (e) => console.log('PAGEERR', e.message.slice(0, 200)));

const q = new URLSearchParams({
  vendor: 'vendor_gl', headless: '0', frames: '100000', seconds: String(seconds),
  shots: String(shots), shot_interval: '6', scene,
});
await page.goto(`http://127.0.0.1:${PORT}/harness.html?${q}`, {
  waitUntil: 'domcontentloaded', timeout: 60000,
});

const deadline = Date.now() + (seconds + 60) * 1000;
let done = false;
while (Date.now() < deadline) {
  await new Promise((r) => setTimeout(r, 3000));
  try {
    const st = await page.evaluate(() => ({ d: !!window.__done, l: (window.__log ?? []).slice(-3) }));
    if (st.d) { done = true; break; }
  } catch { /* the page can die on OOM; the beacon still has what happened */ }
}
try { await browser.close(); } catch { /* already closed */ }
cleanup();

const beacon = join(OUT, 'beacon.log');
if (existsSync(beacon)) {
  const lines = readFileSync(beacon, 'utf8').split('\n');
  const engine = lines.filter((l) => /^(P |E |SHOT|VISUAL|PCK|pumped|shot)/.test(l));
  console.log(engine.slice(-30).join('\n'));
}
const pngs = readdirSync(OUT).filter((f) => f.endsWith('.png'));
console.log(`CAPTURE done=${done} pngs=${pngs.length} out=${OUT}`);
if (pngs.length === 0) process.exitCode = 1;
