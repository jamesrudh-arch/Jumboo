#!/usr/bin/env node
// Static file server for the web runtime. Binds 0.0.0.0 so the preview proxy can reach it, and
// sends the headers the engine's SharedArrayBuffer-free build needs.
import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { join, extname, resolve, normalize } from 'node:path';

const ROOT = resolve(process.env.WEB_ROOT ?? '.');
const PORT = Number(process.env.PROBE_PORT ?? 8412);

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
  try {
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
