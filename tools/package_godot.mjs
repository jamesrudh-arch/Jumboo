// Package game/ into a Godot .pck that the WASM engine can mount.
//
// There is no export template in this environment, so the pack is written by hand
// from the documented PCK format: a header, a 16-byte-aligned file index, then the
// file bodies. Keeping it here (rather than relying on `godot --export-pack`) means
// the harness can be rebuilt from source at any time, on any machine, with no engine
// binary — which is exactly the constraint this build has to survive.
import fs from "node:fs";
import path from "node:path";

export const PCK_MAGIC = 0x43504447; // "GDPC"
const PACK_FORMAT_VERSION = 2;
const PACK_FILE_ENCRYPTED = 1;

/** Godot loads imported resources first; shipping the source art is the fallback. */
function collect(dir, base = dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    const rel = path.relative(base, full).split(path.sep).join("/");
    if (entry.isDirectory()) {
      // The editor's import cache is machine-specific and huge; the scripts read
      // the source .glb/.wav directly when no imported resource exists.
      if (entry.name === ".godot") continue;
      // No engine in this environment has a glTF importer, so the harness cannot load
      // these anyway; the cooked records under asset_records/ are what it reads. Ship
      // the scanned cast in the downloadable zip (where a stock editor imports glTF and
      // the raw rigs matter) but not into the harness pack, which has a hard staging
      // ceiling around 65 MB of bytes.
      if (entry.name === "cast_glb_only") continue;
      collect(full, base, out);
    } else if (!entry.name.endsWith(".import")) {
      // Source glTF is editor food. Nothing in the harness can read it: this engine
      // build ships without the glTF module, so every model is loaded from the cooked
      // records under asset_records/. Shipping the .glb files anyway put the pack over
      // 120 MB, and the engine's staging ceiling is around that figure - which is why
      // files sorted late in the index (the intro audio, among others) failed to open
      // with "Can't open file from path", on a file that was demonstrably in the pack.
      if (entry.name.endsWith(".glb")) continue;
      out.push({ rel, full, size: fs.statSync(full).size });
    }
  }
  return out;
}

export function buildPack(projectDir, outFile, { verbose = false } = {}) {
  const files = collect(projectDir).sort((a, b) => (a.rel < b.rel ? -1 : 1));
  const enc = new TextEncoder();

  let offset = 0;
  const index = [];
  const bodies = [];
  for (const f of files) {
    const data = fs.readFileSync(f.full);
    const nameBytes = enc.encode(f.rel);
    const padded = nameBytes.length + 1; // NUL terminated
    index.push({ ...f, data, nameBytes, padded });
    bodies.push(data);
    offset += padded + data.length;
  }

  // Header: magic, version, engine version triple, pack version triple, reserved.
  const header = Buffer.alloc(4 + 4 + 12 + 12 + 4 + 16 * 4);
  let p = 0;
  header.writeUInt32LE(PCK_MAGIC, p); p += 4;
  header.writeUInt32LE(PACK_FORMAT_VERSION, p); p += 4;
  // Written as majors/minors for 4.4.1 — the format only changes on a major.
  for (const v of [4, 4, 1, 4, 4, 1]) { header.writeUInt32LE(v, p); p += 4; }
  header.writeUInt32LE(0, p); p += 4; // pack flags
  // The engine reserves 16 file-offset fields; they stay zero for the index path.
  const headerLen = p + 16 * 4;

  // Each index entry is a NUL-terminated path, then the 64-bit offset and size.
  const entrySize = (f) => f.nameBytes.length + 1 + 8 + 8;
  const indexLen = index.reduce((n, f) => n + entrySize(f), 0);
  const indexData = Buffer.alloc(indexLen);

  let q = 0;
  for (const f of index) {
    indexData.write(f.nameBytes.toString("latin1"), q, "latin1"); q += f.nameBytes.length;
    indexData.writeUInt8(0, q); q += 1;
  }

  // Bodies begin 16-byte aligned after the header and the index.
  const align = (n) => (n + 15) & ~15;
  const dataStart = align(headerLen + indexLen);

  let cursor = dataStart;
  const offsets = [];
  q = 0;
  for (const f of index) {
    offsets.push(cursor);
    q += f.nameBytes.length + 1;
    indexData.writeBigUInt64LE(BigInt(cursor), q); q += 8;
    indexData.writeBigUInt64LE(BigInt(f.data.length), q); q += 8;
    cursor += f.data.length;
  }

  const parts = [header, indexData];
  if (dataStart > headerLen + indexLen) parts.push(Buffer.alloc(dataStart - headerLen - indexLen));
  for (const f of index) parts.push(f.data);

  const pack = Buffer.concat(parts);
  // Running offset lives in the header's reserved fields only for newer formats;
  // writing it keeps third-party readers happy and costs nothing.
  fs.mkdirSync(path.dirname(outFile), { recursive: true });
  fs.writeFileSync(outFile, pack);
  if (verbose) {
    for (let i = 0; i < index.length; i++) {
      console.log(`  ${String(index[i].data.length).padStart(9)}  ${index[i].rel}`);
    }
  }
  return { count: index.length, bytes: pack.length, files: index.map((f) => f.rel) };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const projectDir = path.resolve(process.cwd(), "game");
  const out = path.resolve("tools/godot_web/game.pck");
  const r = buildPack(projectDir, out, { verbose: process.argv.includes("--verbose") });
  console.log(`packed ${r.count} files, ${(r.bytes / 1e6).toFixed(2)} MB -> ${out}`);
}
