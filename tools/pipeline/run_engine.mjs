#!/usr/bin/env node
/**
 * Run the project in the real Godot web runtime and collect what the engine actually printed.
 *
 * This is the only way to test anything in this environment: there is no Godot editor binary and no
 * desktop build. See docs/ENGINE_STATUS.md for why the runtime is headless-only here.
 *
 * Usage:
 *   node tools/pipeline/run_engine.mjs [--frames N] [--scene res://x.tscn] [--expect "BOOT ok"]
 *
 * Exit code is 0 only when the harness finished AND every --expect string appeared in the engine
 * output. A silent pass is not possible.
 */
import { spawn } from 'node:child_process';
import { readFileSync, writeFileSync, readdirSync, statSync, existsSync, mkdirSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire('/home/user/.cache/browser-test/');
const puppeteer = require('puppeteer-core');
const chromium = require('@sparticuz/chromium');

const REPO = resolve(process.argv[1], '../../..');
const WEB = join(REPO, 'tools/godot_web');
const GAME = join(REPO, 'game');
const ASSETS = join(REPO, 'game/assets/library');
const CONVERTED = join(REPO, 'game/assets_converted');

// ---- args ----
const argv = process.argv.slice(2);
const getArg = (name, def) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : def;
};
const FRAMES = Number(getArg('--frames', 100000));
const SCENE = getArg('--scene', '');
const EXTRA_ARGS = argv.reduce((acc, a, i) => (a === '--engine-arg' ? [...acc, argv[i + 1]] : acc), []);
const EXPECT = argv.reduce((acc, a, i) => (a === '--expect' ? [...acc, argv[i + 1]] : acc), []);
const TIMEOUT = Number(getArg('--timeout', 180000));
const SECONDS = Number(getArg('--seconds', 30));
const VENDOR = getArg('--vendor', 'vendor_gl');
const SHOTS = Number(getArg('--shots', 0));
const SHOT_DIR = getArg('--shot-dir', '/tmp/shots');
const HEADLESS = getArg('--headless', '1');

// ---- write the VFS manifest so the harness knows what to load ----
function walk(root, dir = root, out = []) {
  for (const name of readdirSync(dir).sort()) {
    const full = join(dir, name);
    const st = statSync(full);
    if (st.isDirectory()) walk(root, full, out);
    else out.push(relative(root, full).split('\\').join('/'));
  }
  return out;
}
// Project files (res://) plus candidate assets mounted separately under /assets for the
// import test. Candidates are NOT part of the game tree yet.
const files = walk(GAME).filter((f) => !f.startsWith('assets/') && !f.startsWith('assets_converted/')).sort();
// Only mount what the import test needs. Mounting all 1240 candidates took over 340 s in the
// browser and the run timed out before the engine started, so the list is passed in explicitly.
const ASSET_FILTER = getArg('--assets', '');
let assetFiles = [];
if (ASSET_FILTER) {
  assetFiles = ASSET_FILTER.split(',').map((f) => f.trim()).filter(Boolean);
}
const convDir = join(REPO, 'game/assets_converted');
const converted = existsSync(convDir)
  ? walk(convDir).filter((f) => f.endsWith('.levm')).sort() : [];
writeFileSync(join(WEB, 'files.json'), JSON.stringify({ files, assets: assetFiles, converted }));
const missing = files.filter((f) => !existsSync(join(GAME, f)));
if (missing.length) {
  console.error('MISSING PROJECT FILES:', missing.join(', '));
  process.exit(2);
}

// ---- beacon server: receives engine output as it happens ----
const PORT = Number(process.env.PROBE_PORT ?? 8501 + (process.pid % 40));
const lines = [];
const serverSrc = `
import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { join, extname, resolve } from 'node:path';
const WEB = ${JSON.stringify(WEB)};
const GAME = ${JSON.stringify(GAME)};
const ASSETS = ${JSON.stringify(ASSETS)};
const CONVERTED = ${JSON.stringify(CONVERTED)};
const PORT = ${PORT};
const TYPES = {'.html':'text/html; charset=utf-8','.js':'text/javascript','.mjs':'text/javascript',
  '.wasm':'application/wasm','.json':'application/json','.pck':'application/octet-stream',
  '.png':'image/png','.svg':'image/svg+xml'};
createServer(async (req, res) => {
  const u = new URL(req.url, 'http://x');
  if (u.pathname === '/shot') {
    let body = '';
    req.setEncoding('utf8');
    req.on('data', c => body += c);
    req.on('end', async () => {
      const b64 = body.startsWith('data:image/png;base64,') ? body.slice(22) : body;
      const node = u.searchParams.get('n') || '1';
      const { writeFile, mkdir } = await import('node:fs/promises');
      await mkdir(${JSON.stringify(SHOT_DIR)}, { recursive: true });
      await writeFile(${JSON.stringify(SHOT_DIR)} + '/shot_' + node + '.png', Buffer.from(b64, 'base64'));
      process.stdout.write('SHOT saved ' + node + '\u0000');
      res.writeHead(204).end();
    });
    return;
  }
  if (u.pathname === '/beacon') {
    let body = '';
    req.on('data', c => body += c);
    req.on('end', () => { process.stdout.write(body + '\\u0000'); res.writeHead(204).end(); });
    return;
  }
  let full;
  // /gf/assets/ must be tested before /gf/, or it is swallowed by the game route.
  if (u.pathname.startsWith('/gf/assets_converted/')) full = join(CONVERTED, u.pathname.slice(21));
  else if (u.pathname.startsWith('/gf/assets/')) full = join(ASSETS, u.pathname.slice(11));
  else if (u.pathname.startsWith('/gf/')) full = join(GAME, u.pathname.slice(4));
  else full = join(WEB, u.pathname === '/' ? '/harness.html' : u.pathname);
  try {
    const st = await stat(full);
    if (st.isDirectory()) throw new Error('dir');
    const data = await readFile(full);
    res.writeHead(200, {
      'content-type': TYPES[extname(full)] || 'application/octet-stream',
      'content-length': data.length,
      'cross-origin-opener-policy': 'same-origin',
      'cross-origin-embedder-policy': 'require-corp',
      'cross-origin-resource-policy': 'cross-origin',
    });
    res.end(data);
  } catch (e) { res.writeHead(404).end('not found'); }
}).listen(PORT, '127.0.0.1', () => console.log('LISTEN ' + PORT));
`;
mkdirSync('/tmp/probe', { recursive: true });
const srvPath = `/tmp/probe/server-${PORT}.mjs`;
writeFileSync(srvPath, serverSrc);
const srv = spawn(process.execPath, [srvPath], { stdio: ['ignore', 'pipe', 'pipe'] });
srv.stdout.on('data', (d) => {
  String(d).split('\u0000').forEach((line) => { if (line.trim()) lines.push(line.trim()); });
});
srv.stderr.on('data', (d) => lines.push('SERVER-ERR ' + String(d).trim()));
await new Promise((r) => setTimeout(r, 700));

const cleanup = () => { try { srv.kill('SIGKILL'); } catch (e) {} };
process.on('exit', cleanup);

// ---- drive the browser ----
const browser = await puppeteer.launch({
  executablePath: await chromium.executablePath(),
  headless: true,
  args: [...chromium.args, '--no-sandbox', '--disable-gpu'],
  protocolTimeout: TIMEOUT + 60000,
  defaultViewport: { width: 1280, height: 720 },
});
const page = await browser.newPage();
const pageErrors = [];
page.on('pageerror', (e) => pageErrors.push(String(e).slice(0, 300)));

let qs = `?frames=${FRAMES}&seconds=${SECONDS}&vendor=${VENDOR}&headless=${HEADLESS}&shots=${SHOTS}`;
if (SCENE) qs += '&scene=' + encodeURIComponent(SCENE);
if (EXTRA_ARGS.length) qs += '&args=' + encodeURIComponent(EXTRA_ARGS.join(' '));
page.goto(`http://127.0.0.1:${PORT}/harness.html${qs}`, {
  waitUntil: 'domcontentloaded', timeout: 60000,
}).catch(() => {});

const started = Date.now();
let done = false;
const shotCount = () => lines.filter((l) => l.startsWith('SHOT saved')).length;
while (Date.now() - started < TIMEOUT) {
  await new Promise((r) => setTimeout(r, 1500));
  if (lines.some((l) => l.includes('harness-done') || l.includes('HARNESS-FAIL'))) {
    // wait for pending screenshots to land
    if (SHOTS === 0 || shotCount() >= SHOTS) { done = true; break; }
  }
}
try { await browser.close(); } catch (e) {}
cleanup();

// ---- report ----
const engineLines = lines.filter((l) => !l.startsWith('LISTEN'));
if (process.env.PROBE_VERBOSE) {
  console.log('--- engine output ---');
  engineLines.forEach((l) => console.log(l));
  console.log('--- end ---');
}

const errors = engineLines.filter((l) =>
  /^(E |BEACON E |SCRIPT ERROR|Parse Error|HARNESS-FAIL|MISSING-FILE|FRAMEERR)/.test(l));
const failedExpect = EXPECT.filter((want) => !engineLines.some((l) => l.includes(want)));

const result = {
  done,
  framesPumped: (engineLines.find((l) => l.startsWith('pumped-')) || '').replace('pumped-', ''),
  vfsFiles: (engineLines.find((l) => l.startsWith('vfs-files')) || '').replace('vfs-files ', ''),
  projectFiles: files.length,
  errors: errors.slice(0, 20),
  errorCount: errors.length,
  pageErrors: pageErrors.slice(0, 5),
  expectedMissing: failedExpect,
  bootLines: engineLines.filter((l) => /BOOT|SCRIPT|autoload|Main|Player|level/i.test(l)).slice(0, 40),
};
console.log(JSON.stringify(result, null, 1));

const ok = done && failedExpect.length === 0 && errors.length === 0;
process.exit(ok ? 0 : 1);
