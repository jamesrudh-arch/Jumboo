// glTF -> OBJ + MTL + PNG for the engine.
//
// Godot 4.7.2 here has no GLTFDocument (proof: docs/evidence/probe/engine-capabilities.txt), so
// .glb cannot be imported. Blender is the authored source of truth for hero assets; this
// converter exists for the large CC0 libraries (4,812 Kenney models, city kits, character rigs)
// which are already in glTF and must reach the engine without a hand pass through Blender.
//
// Output is deliberately plain: one .obj, one .mtl, and the textures it references, all named
// after the source so provenance stays traceable end to end.
import fs from "node:fs";
import path from "node:path";

const COMP = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const NUM = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

export function readGLB(file) {
  const buf = fs.readFileSync(file);
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error("not a glb: " + file);
  let off = 12, json = null, bin = null;
  while (off < buf.length) {
    const len = buf.readUInt32LE(off), type = buf.readUInt32LE(off + 4);
    const data = buf.subarray(off + 8, off + 8 + len);
    if (type === 0x4e4f534a) json = JSON.parse(data.toString("utf8"));
    if (type === 0x004e4942) bin = data;
    off += 8 + len + ((4 - ((8 + len) % 4)) % 4);
  }
  return { json, bin };
}

function accessor(g, bin, i) {
  const acc = g.accessors[i], Arr = COMP[acc.componentType], n = NUM[acc.type];
  const bv = g.bufferViews[acc.bufferView];
  const base = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const stride = bv.byteStride || 0;
  const bytesPer = n * Arr.BYTES_PER_ELEMENT;
  const out = new Float64Array(acc.count * n);
  const view = new DataView(bin.buffer, bin.byteOffset, bin.byteLength);
  const read = (at, k) => {
    switch (acc.componentType) {
      case 5126: return view.getFloat32(at + k * 4, true);
      case 5125: return view.getUint32(at + k * 4, true);
      case 5123: return view.getUint16(at + k * 2, true);
      case 5121: return view.getUint8(at + k);
      case 5122: return view.getInt16(at + k * 2, true);
      default: return view.getInt8(at + k);
    }
  };
  for (let e = 0; e < acc.count; e++) {
    const at = base + (stride ? e * stride : e * bytesPer);
    for (let k = 0; k < n; k++) out[e * n + k] = read(at, k);
  }
  return out;
}

const mul = (a, b) => { const o = new Array(16).fill(0);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let k = 0; k < 4; k++) o[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
  return o; };

function nodeMatrix(node) {
  if (node.matrix) return node.matrix.slice();
  const t = node.translation || [0, 0, 0], r = node.rotation || [0, 0, 0, 1], s = node.scale || [1, 1, 1];
  const [x, y, z, w] = r;
  return [
    (1 - 2 * (y * y + z * z)) * s[0], (2 * (x * y + z * w)) * s[0], (2 * (x * z - y * w)) * s[0], 0,
    (2 * (x * y - z * w)) * s[1], (1 - 2 * (x * x + z * z)) * s[1], (2 * (y * z + x * w)) * s[1], 0,
    (2 * (x * z + y * w)) * s[2], (2 * (y * z - x * w)) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0,
    t[0], t[1], t[2], 1,
  ];
}
const xf = (m, x, y, z) => [
  m[0] * x + m[4] * y + m[8] * z + m[12],
  m[1] * x + m[5] * y + m[9] * z + m[13],
  m[2] * x + m[6] * y + m[10] * z + m[14],
];

// Flatten the node hierarchy into triangles in world space, tagged by material.
export function extract(file) {
  const { json: g, bin } = readGLB(file);
  const tris = []; // { mat, p:[9], uv:[6] }
  const walk = (idx, parent) => {
    const node = g.nodes[idx];
    if (!node) return;
    const world = mul(parent, nodeMatrix(node));
    if (node.mesh !== undefined) {
      for (const prim of g.meshes[node.mesh].primitives) {
        if (prim.attributes.POSITION === undefined) continue;
        if (prim.mode !== undefined && prim.mode !== 4) continue; // triangles only
        const P = accessor(g, bin, prim.attributes.POSITION);
        const UV = prim.attributes.TEXCOORD_0 !== undefined ? accessor(g, bin, prim.attributes.TEXCOORD_0) : null;
        const I = prim.indices !== undefined ? accessor(g, bin, prim.indices) : null;
        const count = I ? I.length : P.length / 3;
        for (let t = 0; t + 2 < count; t += 3) {
          const ia = I ? I[t] : t, ib = I ? I[t + 1] : t + 1, ic = I ? I[t + 2] : t + 2;
          const p = [], uv = [];
          for (const i of [ia, ib, ic]) {
            const w = xf(world, P[i * 3], P[i * 3 + 1], P[i * 3 + 2]);
            p.push(w[0], w[1], w[2]);
            if (UV) uv.push(UV[i * 2], UV[i * 2 + 1]);
          }
          tris.push({ mat: prim.material ?? 0, p, uv: UV ? uv : null });
        }
      }
    }
    for (const c of node.children || []) walk(c, world);
  };
  const scene = g.scenes[g.scene ?? 0];
  for (const n of scene.nodes) walk(n, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  return { g, tris };
}

const fmt = (n) => (Math.abs(n) < 1e-6 ? "0" : n.toFixed(6).replace(/0+$/, "").replace(/\.$/, ""));

export function writeOBJ(file, outDir, opts = {}) {
  const glb = path.resolve(file);
  const { g, tris } = extract(glb);
  const name = path.basename(glb, path.extname(glb));
  fs.mkdirSync(outDir, { recursive: true });

  // Materials: base colour factor + texture reference. glTF PBR -> MTL Kd.
  const mats = (g.materials || []).map((m, i) => {
    const pbr = m.pbrMetallicRoughness || {};
    const bc = pbr.baseColorFactor || [1, 1, 1, 1];
    const texIdx = pbr.baseColorTexture ? pbr.baseColorTexture.index : undefined;
    let mapName = null;
    if (texIdx !== undefined) {
      const tex = g.textures?.[texIdx];
      const img = tex !== undefined ? g.images?.[tex.source] : undefined;
      if (img?.uri) mapName = path.basename(img.uri);
    }
    const alpha = bc[3] < 0.99 ? " -blendu off" : "";
    return { i, kd: bc.slice(0, 3), map: mapName, op: alpha, name: (m.name || `mat${i}`).replace(/\s+/g, "_") };
  });

  let mtl = "# cooked from " + path.basename(glb) + "\n";
  for (const m of mats) {
    mtl += `newmtl ${m.name}\nKd ${m.kd.map(fmt).join(" ")}\nKa 0 0 0\nKs 0.04 0.04 0.04\nNs 8\nillum 2\n`;
    if (m.map) mtl += `map_Kd ${m.map}\n`;
    if (m.op) mtl += `d 0.999\n`;
  }
  fs.writeFileSync(path.join(outDir, name + ".mtl"), mtl);

  // One vertex block per material so faces carry usemtl correctly.
  const byMat = new Map();
  for (const t of tris) {
    if (!byMat.has(t.mat)) byMat.set(t.mat, []);
    byMat.get(t.mat).push(t);
  }
  let obj = `# ${name}\n# source: ${path.basename(glb)}\nmtllib ${name}.mtl\n`;
  let vbase = 1, tbase = 1;
  const bounds = { min: [Infinity, Infinity, Infinity], max: [-Infinity, -Infinity, -Infinity] };
  for (const [mi, list] of [...byMat.entries()].sort((a, b) => a[0] - b[0])) {
    obj += `o ${name}_${mi}\nusemtl ${mats[mi]?.name || "mat" + mi}\n`;
    for (const t of list) {
      for (let k = 0; k < 3; k++) {
        const x = t.p[k * 3], y = t.p[k * 3 + 1], z = t.p[k * 3 + 2];
        obj += `v ${fmt(x)} ${fmt(y)} ${fmt(z)}\n`;
        for (let a = 0; a < 3; a++) {
          bounds.min[a] = Math.min(bounds.min[a], [x, y, z][a]);
          bounds.max[a] = Math.max(bounds.max[a], [x, y, z][a]);
        }
      }
      if (t.uv) for (let k = 0; k < 3; k++) obj += `vt ${fmt(t.uv[k * 2])} ${fmt(t.uv[k * 2 + 1])}\n`;
    }
    for (let f = 0; f < list.length; f++) {
      const a = vbase + f * 3;
      if (list[f].uv) obj += `f ${a}/${tbase + f * 3} ${a + 1}/${tbase + f * 3 + 1} ${a + 2}/${tbase + f * 3 + 2}\n`;
      else obj += `f ${a} ${a + 1} ${a + 2}\n`;
    }
    vbase += list.length * 3;
    if (list[0]?.uv) tbase += list.length * 3;
  }
  fs.writeFileSync(path.join(outDir, name + ".obj"), obj);

  // glTF and Godot both put the UV origin at top-left, so V is passed through unchanged.
  // Copy referenced textures next to the model.
  let copied = 0;
  for (const m of mats) {
    if (!m.map) continue;
    const src = path.join(path.dirname(glb), m.map);
    const alt = path.join(path.dirname(glb), "Textures", m.map);
    const found = fs.existsSync(src) ? src : fs.existsSync(alt) ? alt : null;
    if (found && !fs.existsSync(path.join(outDir, m.map))) fs.copyFileSync(found, path.join(outDir, m.map));
    // Count textures that resolve, not textures newly written: a re-cook over an existing
    // directory must report the same material set as the first cook.
    if (found || fs.existsSync(path.join(outDir, m.map))) copied++;
  }
  const meta = {
    name, source: path.basename(glb), triangles: tris.length,
    materials: mats.length, textures: copied, bounds,
    size: [bounds.max[0] - bounds.min[0], bounds.max[1] - bounds.min[1], bounds.max[2] - bounds.min[2]].map((n) => +n.toFixed(4)),
  };
  fs.writeFileSync(path.join(outDir, name + ".json"), JSON.stringify(meta, null, 1));
  return meta;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const [src, out] = process.argv.slice(2);
  const r = writeOBJ(src, out);
  console.log(`${r.name}: ${r.triangles} tris, ${r.materials} mats, ${r.textures} tex, size ${r.size.join(" x ")}`);
}
