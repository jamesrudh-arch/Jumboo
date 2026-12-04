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
  ".mjs": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".json": "application/json",
  ".png": "image/png",
};

// The stage manifest is generated per request: a cached copy silently goes stale
// every time a script or asset is added, and the engine then fails to preload a file
// that is sitting right there in the pack.
function stageManifest() {
  const gameDir = path.join(root, "game");
  const walk = (dir, base, out) => {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, e.name);
      // cast_glb_only holds three source scans (25 MB) that only a stock editor can
      // import; the harness has no glTF importer and stages every listed file into
      // MEMFS, so listing them is what blew the staging budget. packaged the same way.
      // `cast_glb_only` is source glTF that nothing in this engine can read; the cooked
      // records under asset_records/ are what the game actually loads. Everything else is
      // staged, including `intro` and `cast` - excluding those two is why the call audio and
      // the whole cast failed to open with "Cannot open file" on a file that was there.
      if (e.isDirectory()) { if (e.name !== ".godot" && e.name !== "cast_glb_only") walk(full, base, out); }
      else if (!e.name.endsWith(".import")) out.push(path.relative(base, full).split(path.sep).join("/"));
    }
    return out;
  };
  return walk(gameDir, gameDir, []).sort();
}

http
  .createServer((req, res) => {
    const url = new URL(req.url, "http://x");
    let rel = decodeURIComponent(url.pathname);
    if (rel === "/files.json") {
      res.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" });
      res.end(JSON.stringify(stageManifest()));
      return;
    }
    if (rel === "/") rel = process.env.HARNESS_PAGE || "/boot.html";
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
