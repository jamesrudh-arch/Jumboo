// The dev and preview server.
//
// A game that is a folder of modules and a folder of GLTF cannot be opened from the
// filesystem: ES modules need a real origin, and GLTF loading needs CORS to be a
// non-issue. So there is a server, and it is deliberately tiny and dependency-free.
//
// Two things about it matter beyond "serve files":
//
//   1. It binds 0.0.0.0 and it does not care about the Host header. The preview in
//      the browser is proxied under a host like 4301-abc.e2b.app, and a server that
//      only answers to localhost looks broken from there.
//   2. `assets/` is mounted at `/assets/`. The art lives at the top of the
//      repository, next to `brand/`, and not inside the code that happens to use it
//      today — the code is replaceable, the art is not. A path alias keeps that
//      true without making the client know about it.

import http from "node:http";
import fs from "node:fs";
import { extname, join, normalize, resolve, sep } from "node:path";
import { createReadStream, statSync } from "node:fs";

const ROOT = resolve(import.meta.dirname);
const PORT = Number(process.env.PORT || 8080);
const HOST = process.env.HOST || "0.0.0.0";

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".glb": "model/gltf-binary",
  ".gltf": "model/gltf+json",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".webp": "image/webp",
  ".ktx2": "image/ktx2",
  ".mp3": "audio/mpeg",
  ".ogg": "audio/ogg",
  ".wav": "audio/wav",
  ".woff2": "font/woff2",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
};

/** Where a URL maps on disk. `/assets/` is the one alias. */
function locate(urlPath) {
  let p = decodeURIComponent(urlPath.split("?")[0]);
  if (p === "/" || p === "") p = "/index.html";
  let file = p.startsWith("/assets/")
    ? join(ROOT, "assets", p.slice("/assets/".length))
    : join(ROOT, p);
  file = normalize(file);
  // Never serve outside the repository, whatever the URL claims.
  if (!file.startsWith(ROOT + sep) && file !== ROOT) return null;
  return file;
}

const server = http.createServer((req, res) => {
  const file = locate(req.url ?? "/");
  if (!file) { res.writeHead(403).end("forbidden"); return; }

  let st;
  try { st = statSync(file); } catch {
    res.writeHead(404, { "content-type": "text/plain" }).end("not found");
    return;
  }
  if (st.isDirectory()) {
    res.writeHead(302, { location: `${req.url.replace(/\/?$/, "/")}index.html` }).end();
    return;
  }

  const type = TYPES[extname(file).toLowerCase()] ?? "application/octet-stream";
  const etag = `W/"${st.size}-${st.mtimeMs}"`;
  if (req.headers["if-none-match"] === etag) { res.writeHead(304).end(); return; }

  res.writeHead(200, {
    "content-type": type,
    "content-length": st.size,
    etag,
    // The model files are tens of megabytes; the browser may as well keep them.
    "cache-control": "public, max-age=300",
    // Explicitly permissive. There is no second origin and no credentials here, and
    // a preview proxy that rewrites headers must not turn a GLB into a CORS error.
    "access-control-allow-origin": "*",
  });
  if (req.method === "HEAD") { res.end(); return; }
  createReadStream(file).pipe(res);
});

server.listen(PORT, HOST, () => {
  console.log(`LEVERAGE on http://${HOST}:${PORT}/`);
});
