#!/usr/bin/env node
// Run a scene in the real Godot 4.7.2 web runtime and capture what actually happened.
//
// Evidence comes out two ways: the engine's own stdout, and PNGs decoded from frames the running
// game encoded itself (Marshalls.raw_to_base64 of a viewport image). No frame here is synthesised,
// composited, or taken from anything other than the live engine viewport.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire('/home/user/.cache/browser-test/');
const puppeteer = require('puppeteer-core');
const chromium = require('@sparticuz/chromium');

const args = process.argv.slice(2);
const scene = args[0] ?? 'main.tscn';
const timeoutMs = Number(args[1] ?? 120000);
const flags = args.slice(2);
const shotsDir = process.env.SHOTS_DIR ?? '/tmp/shots';
const PORT = Number(process.env.PROBE_PORT ?? (8400 + (process.pid % 90)));
const ROOT = resolve('tools/godot_web');

mkdirSync(shotsDir, { recursive: true });
mkdirSync('/tmp/probe', { recursive: true });
if (!existsSync(join(ROOT, 'game.pck'))) {
  console.error('missing game.pck — run tools/pipeline/build_pack.mjs');
  process.exit(2);
}

const server = spawn('node', [join(ROOT, 'serve.mjs')], {
  env: { ...process.env, PROBE_PORT: String(PORT), WEB_ROOT: ROOT },
  stdio: ['ignore', 'pipe', 'pipe'],
});
// A leaked server from an aborted run holds the port and makes every later run fail with a
// misleading "server did not start". Always tear it down, and surface its stderr.
const cleanup = () => { try { server.kill('SIGKILL'); } catch {} };
process.on('exit', cleanup);
process.on('uncaughtException', (e) => { cleanup(); console.error(e); process.exit(1); });
process.on('SIGINT', () => { cleanup(); process.exit(130); });

await new Promise((res, rej) => {
  const t = setTimeout(() => { cleanup(); rej(new Error(`server did not start on ${PORT}`)); }, 10000);
  server.stdout.on('data', (d) => { if (String(d).includes('LISTEN')) { clearTimeout(t); res(); } });
  server.stderr.on('data', (d) => process.stderr.write(String(d)));
});

const url = `http://127.0.0.1:${PORT}/boot.html?scene=${encodeURIComponent(scene)}`
  + flags.map((f) => '&' + f.replace(/^--/, '')).join('');

const exe = await chromium.executablePath();
const browser = await puppeteer.launch({
  // Do not add --use-gl or --use-angle: this build already ships a working GL stack (WebGL 2.0,
  // verified) and forcing a different backend crashes the browser process on launch.
  args: [...chromium.args, '--disable-dev-shm-usage', '--mute-audio', '--window-size=1280,720'],
  executablePath: exe,
  headless: true,
  // The engine runs a blocking main loop on the page thread once started, so a CDP call made
  // while a frame is in flight can exceed the default protocol timeout.
  protocolTimeout: 600000,
});

const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 720, deviceScaleFactor: 1 });
const logs = [];
page.on('console', (m) => logs.push(m.text()));
page.on('pageerror', (e) => logs.push('PAGEERR ' + e.message));

await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 });

// Wait for the engine to finish, or for the deadline. The scene quits itself when done.
const deadline = Date.now() + timeoutMs;
let finished = false;
while (Date.now() < deadline) {
  const st = await page.evaluate(() => ({ ready: !!window.__ready, failed: !!window.__failed }));
  if (st.failed) break;
  const quit = logs.some((l) => /\bBOOT ok\b|\bDONE\b|SHOT_B64/.test(l));
  if (quit) { finished = true; break; }
  await new Promise((r) => setTimeout(r, 250));
}
await new Promise((r) => setTimeout(r, 600));

writeFileSync('/tmp/probe/last.log', logs.join('\n'), 'utf8');

let n = 0;
for (const line of logs) {
  const lab = line.match(/SHOTLABEL\s+(\S+)/);
  if (lab) console.log('label', lab[1]);
  const m = line.match(/SHOT_B64\s+([A-Za-z0-9+/=]+)/);
  if (!m) continue;
  const buf = Buffer.from(m[1], 'base64');
  const p = join(shotsDir, `shot-${String(n).padStart(2, '0')}.png`);
  writeFileSync(p, buf);
  console.log('saved', p, buf.length + ' bytes');
  n++;
}

// A browser-level screenshot as well: it proves the frame reached the page, which an in-engine
// encode alone does not.
try {
  const shot = join(shotsDir, 'page.png');
  await page.screenshot({ path: shot });
  console.log('saved', shot);
} catch { /* not fatal */ }

await browser.close();
cleanup();

const engineLines = logs.filter((l) => /^(BOOT|ERR|MISSING|WARN|SCRIPT)/.test(l));
if (engineLines.length) console.log(engineLines.slice(0, 40).join('\n'));
console.log(`probe finished=${finished} shots=${n}`);
if (n === 0) {
  const tail = logs.slice(-25).join('\n');
  if (tail) console.error('--- last log lines ---\n' + tail);
  process.exitCode = 1;
}
