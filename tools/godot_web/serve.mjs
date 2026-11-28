// Serves the project to the WASM engine: a fresh .pck plus the harness page.
//
// The .pck is rebuilt by tools/package_godot.mjs. Serving it from a directory keeps
// the harness independent of the export templates, which are not available offline.
import http from "node:http";
import fs from "node:fs";
import path from "node:path";

const root = path.resolve(new URL(".", import.meta.url).pathname, "../..");
const port = Number(process.env.PORT || 8091);

const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".json": "application/json",
  ".png": "image/png",
};

http
  .createServer((req, res) => {
    const url = new URL(req.url, "http://x");
    let rel = decodeURIComponent(url.pathname);
    if (rel === "/") rel = "/boot.html";
    // Two roots: the harness for the page and the pack, the game for its pack.
    const candidates = [
      path.join(root, "tools/godot_web", rel),
      path.join(root, rel),
    ];
    const file = candidates.find((p) => fs.existsSync(p) && fs.statSync(p).isFile());
    if (!file) {
      res.writeHead(404, { "content-type": "text/plain" });
      res.end("not found: " + rel);
      return;
    }
    const type = types[path.extname(file)] || "application/octet-stream";
    res.writeHead(200, {
      "content-type": type,
      // The WASM engine needs these to instantiate at full speed.
      "cross-origin-opener-policy": "same-origin",
      "cross-origin-embedder-policy": "require-corp",
      "cache-control": "no-store",
    });
    fs.createReadStream(file).pipe(res);
  })
  .listen(port, "0.0.0.0", () => {
    console.log(`godot harness on http://0.0.0.0:${port}/`);
  });
