#!/usr/bin/env node
// Mirror the runtime project into tools/godot_web/gf and write files.json from what is actually there.
//
// The web harness places the project into the engine's virtual filesystem one file at a time. The
// list it walks used to be hand-written and had gone stale (16 scripts, from before the city and the
// crowd existed), so the harness booted an engine with no scene and produced a black frame. It is
// generated now, from the same tree that is packed, and it excludes the acquired research catalogue
// (assets/library, assets/previews) which the game never loads at runtime and which made the pack
// 213 MB against a 36 MB runtime project.
import { readdir, mkdir, copyFile, stat, writeFile, rm } from 'node:fs/promises';
import { join, relative, dirname } from 'node:path';

const ROOT = process.argv[2] ?? 'game';
const OUT = process.argv[3] ?? 'tools/godot_web/gf';
const SKIP = new Set(['tools', 'node_modules', '.git', '.godot']);
const SKIP_SUB = [join('assets', 'library'), join('assets', 'previews')];

await rm(OUT, { recursive: true, force: true });
const files = [];
let bytes = 0;

async function walk(dir) {
  for (const name of (await readdir(dir)).sort()) {
    const full = join(dir, name);
    const rel = relative(ROOT, full).split('\\').join('/');
    if (SKIP.has(rel.split('/')[0])) continue;
    if (SKIP_SUB.some((s) => rel === s.split('\\').join('/') || rel.startsWith(s.split('\\').join('/') + '/'))) continue;
    const st = await stat(full);
    if (st.isDirectory()) { await walk(full); continue; }
    await mkdir(dirname(join(OUT, rel)), { recursive: true });
    await copyFile(full, join(OUT, rel));
    files.push(rel);
    bytes += st.size;
  }
}
await walk(ROOT);
await writeFile('tools/godot_web/files.json', JSON.stringify({ files, assets: [], converted: [] }));
console.log(`SYNC files=${files.length} MB=${(bytes / 1048576).toFixed(1)}`);
