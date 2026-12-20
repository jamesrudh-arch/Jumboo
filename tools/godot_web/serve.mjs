#!/usr/bin/env node
// Static file server for the web runtime. Binds 0.0.0.0 so the preview proxy can reach it, and
// sends the headers the engine's SharedArrayBuffer-free build needs.
import { createServer } from 'node:http';
import { readFile, stat, writeFile, mkdir } from 'node:fs/promises';
import { join, extname, resolve, normalize } from 'node:path';

const ROOT = resolve(process.env.WEB_ROOT ?? '.');
const PORT = Number(process.env.PROBE_PORT ?? 8412);
// Where capture evidence lands. The harness POSTs a beacon line per event and a PNG per shot, so
// that a run which crashes the renderer still leaves a record of how far it got. Without these two
// endpoints the harness's beacons 404 silently and a crashed run leaves nothing at all - which is
// exactly how "the browser cannot render" was concluded before: the evidence channel was missing,
// not the capability.
const OUT = resolve(process.env.PROBE_OUT ?? '/tmp/probe');

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.png': 'image/png',
  '.json': 'application/json',
  '.css': 'text/css; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
};

const server = createServer(async (req, res) => {
  // Read a request body to a Buffer, with a generous cap: a 1280x720 PNG is ~1-3 MB.
  const body = async () => {
    const chunks = [];
    let total = 0;
    for await (const c of req) {
      total += c.length;
      if (total > 64 * 1024 * 1024) throw new Error('body too large');
      chunks.push(c);
    }
    return Buffer.concat(chunks);
  };
  try {
    const u = new URL(req.url, 'http://x');
    if (req.method === 'POST' && u.pathname === '/beacon') {
      const text = (await body()).toString('utf8');
      await mkdir(OUT, { recursive: true });
      await writeFile(join(OUT, 'beacon.log'), text + '\n', { flag: 'a' });
      res.writeHead(204).end();
      return;
    }
    if (req.method === 'POST' && u.pathname === '/shot') {
      const raw = (await body()).toString('utf8');
      const m = raw.match(/^data:image\/png;base64,(.*)$/s);
      if (!m) { res.writeHead(400).end('not a png data url'); return; }
      const png = Buffer.from(m[1], 'base64');
      await mkdir(OUT, { recursive: true });
      const tag = (u.searchParams.get('n') ?? 'shot').replace(/[^\w.-]/g, '_');
      await writeFile(join(OUT, `shot-${tag}.png`), png);
      res.writeHead(204).end();
      return;
    }
    const url = new URL(req.url, 'http://x');
    let p = normalize(decodeURIComponent(url.pathname));
    if (p === '/' || p.endsWith('/')) p += 'boot.html';
    const full = join(ROOT, p);
    if (!full.startsWith(ROOT)) { res.writeHead(403).end('no'); return; }
    const st = await stat(full);
    if (st.isDirectory()) { res.writeHead(404).end('dir'); return; }
    const data = await readFile(full);
    res.writeHead(200, {
      'content-type': TYPES[extname(full)] ?? 'application/octet-stream',
      'content-length': data.length,
      'cache-control': 'no-store',
      'cross-origin-opener-policy': 'same-origin',
      'cross-origin-embedder-policy': 'require-corp',
      'cross-origin-resource-policy': 'cross-origin',
    });
    res.end(data);
  } catch {
    res.writeHead(404).end('not found');
  }
});
server.listen(PORT, '0.0.0.0', () => console.log(`LISTEN ${PORT}`));
