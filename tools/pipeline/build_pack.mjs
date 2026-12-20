#!/usr/bin/env node
// Build a .pck for the Godot 4.7.2 runtime without the editor.
//
// There is no Godot editor binary in this environment (see tools/godot_web/README.md), so
// `--export-pack` is unavailable. A .pck is a documented container: a header, a file table, and the
// file payloads. Writing it directly is the difference between having a running game and having
// nothing to run, so it is done here and verified by hash.
//
// Format (Godot 4): PACK_FORMAT_VERSION 2
//   magic u32 = 0x43504447 ("GDPC")
//   pack_version u32, ver_major u32, ver_minor u32, ver_patch u32, pack_flags u32, file_base u64
//   reserved 16 x u32
//   for each file: path_len u32, path (padded to 4), offset u64, size u64, md5[16], flags u32
//   then the payloads at file_base + offset
import { readFileSync, writeFileSync, readdirSync, statSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join, relative, dirname } from 'node:path';

export const PACK_MAGIC = 0x43504447;

/** Walk a directory, returning files relative to it, sorted for determinism. */
export function walk(root, skip = []) {
  const out = [];
  const go = (dir) => {
    for (const name of readdirSync(dir).sort()) {
      const full = join(dir, name);
      const rel = relative(root, full).split('\\').join('/');
      if (skip.some((s) => rel === s || rel.startsWith(s + '/'))) continue;
      const st = statSync(full);
      if (st.isDirectory()) go(full);
      else out.push({ rel, full, size: st.size });
    }
  };
  go(root);
  return out;
}

function pad4(n) { return (4 - (n % 4)) % 4; }

/**
 * Build a pack from a project directory.
 * `projectRoot` must contain project.godot at its root — the engine reads it from the pack root.
 */
export function buildPack(projectRoot, outPath, opts = {}) {
  // `assets/library` is the acquired research catalogue (166 MB of GLB/textures/sfx). Nothing in the
  // game loads it: every runtime path is under assets_converted or assets_skinned. Shipping it made
  // the pack 213 MB, and the wasm heap could not allocate that (measured: `alloc_static` mem null,
  // then "Couldn't load project data"). A device build must not carry the catalogue either.
  const skip = opts.skip ?? ['tools', 'node_modules', '.git', '.godot', 'assets/library',
    'assets/previews'];
  const files = walk(projectRoot, skip).map((f) => {
    const data = readFileSync(f.full);
    // Stored, not compressed: the wasm runtime reads stored entries directly and the whole point
    // is a pack that boots. Compression is a size optimisation to revisit once it runs.
    const md5 = createHash('md5').update(data).digest();
    return { ...f, data, md5 };
  });

  const headerSize = 4 * 6 + 8 + 16 * 4; // 100 bytes
  let tableSize = 0;
  for (const f of files) {
    const nameBytes = Buffer.byteLength(f.rel, 'utf8');
    tableSize += 4 + nameBytes + pad4(nameBytes) + 8 + 8 + 16 + 4;
  }
  const fileBase = headerSize + tableSize;

  const header = Buffer.alloc(headerSize);
  let o = 0;
  header.writeUInt32LE(PACK_MAGIC, o); o += 4;
  header.writeUInt32LE(2, o); o += 4;            // pack format version
  header.writeUInt32LE(4, o); o += 4;            // engine major
  header.writeUInt32LE(7, o); o += 4;            // engine minor
  header.writeUInt32LE(2, o); o += 4;            // engine patch
  header.writeUInt32LE(0, o); o += 4;            // flags: no encryption, no relative base
  header.writeBigUInt64LE(BigInt(fileBase), o); o += 8;
  // 16 reserved u32, zeroed

  const table = [];
  let offset = 0;
  for (const f of files) {
    const nameBuf = Buffer.from(f.rel, 'utf8');
    const entry = Buffer.alloc(4 + nameBuf.length + pad4(nameBuf.length) + 8 + 8 + 16 + 4);
    let p = 0;
    entry.writeUInt32LE(nameBuf.length, p); p += 4;
    nameBuf.copy(entry, p); p += nameBuf.length + pad4(nameBuf.length);
    entry.writeBigUInt64LE(BigInt(offset), p); p += 8;
    entry.writeBigUInt64LE(BigInt(f.data.length), p); p += 8;
    f.md5.copy(entry, p); p += 16;
    entry.writeUInt32LE(0, p); // flags
    table.push(entry);
    offset += f.data.length;
  }

  const body = Buffer.concat(files.map((f) => f.data));
  const pack = Buffer.concat([header, ...table, body]);
  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, pack);
  return {
    path: outPath,
    files: files.length,
    bytes: pack.length,
    fileBase,
    sha256: createHash('sha256').update(pack).digest('hex'),
    entries: files.map((f) => ({ path: f.rel, size: f.data.length, md5: f.md5.toString('hex') })),
  };
}

if (process.argv[1] && process.argv[1].endsWith('build_pack.mjs')) {
  const root = process.argv[2] ?? 'game';
  const out = process.argv[3] ?? 'tools/godot_web/game.pck';
  const r = buildPack(root, out);
  console.log(`PACK files=${r.files} bytes=${r.bytes} sha256=${r.sha256.slice(0, 16)}`);
  console.log(`PACK out=${r.path}`);
}
