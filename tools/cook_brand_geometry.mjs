// Cook identity .glb geometry into vertex arrays the wasm build can build meshes from.
//
// Why: the Godot build this repository can actually run (the wasm32 one) is compiled
// without glTF support — `ClassDB.class_exists("GLTFDocument")` is false and a .glb on
// disk fails to load. Every approved identity asset is a .glb, so on that build the
// opening cannot draw at all. This converter reads the same .glb the native build
// reads and writes the only thing the wasm build accepts: positions, normals, indices.
//
// Usage: node tools/cook_brand_geometry.mjs
import fs from "node:fs";
import path from "node:path";

function readGLB(file) {
  const buf = fs.readFileSync(file);
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error("not a glb: " + file);
  let off = 12;
  let json = null;
  let bin = null;
  while (off < buf.length) {
    const len = buf.readUInt32LE(off);
    const type = buf.readUInt32LE(off + 4);
    const data = buf.subarray(off + 8, off + 8 + len);
    if (type === 0x4e4f534a) json = JSON.parse(data.toString("utf8"));
    if (type === 0x004e4942) bin = data;
    off += 8 + len + ((4 - ((8 + len) % 4)) % 4);
  }
  return { json, bin };
}

const COMP = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const NUM = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

function accessor(gltf, bin, i) {
  const acc = gltf.accessors[i];
  const Arr = COMP[acc.componentType];
  const n = NUM[acc.type];
  const bv = gltf.bufferViews[acc.bufferView];
  const base = (bv.byteOffset || 0) + (acc.byteOffset || 0);
  const stride = bv.byteStride || 0;
  const out = new Arr(acc.count * n);
  const bytesPer = n * Arr.BYTES_PER_ELEMENT;
  for (let e = 0; e < acc.count; e++) {
    const at = base + (stride ? e * stride : e * bytesPer);
    const view = new Arr(bin.buffer, bin.byteOffset + at, n);
    out.set(view, e * n);
  }
  return out;
}

// Node world transforms, flattened: the .glb hierarchy carries the placement.
function nodeMatrix(gltf, node) {
  if (node.matrix) return node.matrix.slice();
  const t = node.translation || [0, 0, 0];
  const r = node.rotation || [0, 0, 0, 1]; // x,y,z,w
  const s = node.scale || [1, 1, 1];
  const [x, y, z, w] = r;
  const m = [
    (1 - 2 * (y * y + z * z)) * s[0], (2 * (x * y + z * w)) * s[0], (2 * (x * z - y * w)) * s[0], 0,
    (2 * (x * y - z * w)) * s[1], (1 - 2 * (x * x + z * z)) * s[1], (2 * (y * z + x * w)) * s[1], 0,
    (2 * (x * z + y * w)) * s[2], (2 * (y * z - x * w)) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0,
    t[0], t[1], t[2], 1,
  ];
  return m;
}

function mul(a, b) { // column-major, returns a*b
  const o = new Array(16).fill(0);
  for (let c = 0; c < 4; c++)
    for (let r = 0; r < 4; r++)
      for (let k = 0; k < 4; k++) o[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
  return o;
}

function transform(p, m) {
  const [x, y, z] = p;
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12],
    m[1] * x + m[5] * y + m[9] * z + m[13],
    m[2] * x + m[6] * y + m[10] * z + m[14],
  ];
}

export function cook(file, outBase) {
  const { json, bin } = readGLB(file);
  const surfaces = [];
  const walk = (idx, parent) => {
    const node = json.nodes[idx];
    const world = mul(parent, nodeMatrix(json, node));
    if (node.mesh !== undefined) {
      for (const prim of json.meshes[node.mesh].primitives) {
        if (prim.attributes.POSITION === undefined) continue;
        const P = accessor(json, bin, prim.attributes.POSITION);
        const out = [];
        for (let i = 0; i < P.length; i += 3) out.push(...transform([P[i], P[i + 1], P[i + 2]], world));
        const positions = new Float32Array(out);
        // Normals are optional; a missing set stays missing and the engine computes flat ones.
        let normals = null;
        if (prim.attributes.NORMAL !== undefined) {
          const N = accessor(json, bin, prim.attributes.NORMAL);
          const nm = new Float32Array(N.length);
          for (let i = 0; i < N.length; i += 3) {
            // Rotation+scale only: translation must not touch a direction.
            const [x, y, z] = transform([N[i], N[i + 1], N[i + 2]], [world[0], world[1], world[2], 0, world[4], world[5], world[6], 0, world[8], world[9], world[10], 0, 0, 0, 0, 1]);
            const l = Math.hypot(x, y, z) || 1;
            nm[i] = x / l; nm[i + 1] = y / l; nm[i + 2] = z / l;
          }
          normals = nm;
        }
        let indices = null;
        if (prim.indices !== undefined) indices = Uint32Array.from(accessor(json, bin, prim.indices));
        else { indices = new Uint32Array(P.length / 3); for (let i = 0; i < indices.length; i++) indices[i] = i; }
        const mat = prim.material !== undefined ? json.materials[prim.material] : null;
        const base = mat?.pbrMetallicRoughness?.baseColorFactor || [0.75, 0.75, 0.75, 1];
        surfaces.push({
          name: `${node.name || "mesh"}_${surfaces.length}`,
          count: positions.length / 3,
          color: base.slice(0, 3),
          metallic: mat?.pbrMetallicRoughness?.metallicFactor ?? 0,
          roughness: mat?.pbrMetallicRoughness?.roughnessFactor ?? 0.5,
          hasNormals: !!normals,
        });
      }
    }
    for (const c of node.children || []) walk(c, world);
  };
  const ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const scene = json.scenes[json.scene || 0];
  for (const n of scene.nodes) walk(n, ident);

  // One binary blob, section per surface: positions, normals (if any), indices.
  const chunks = [];
  let vertOffset = 0;
  let idxOffset = 0;
  const meta = { name: path.basename(outBase), verts: 0, indices: 0, has_normals: true, surfaces: [] };
  const positionBytes = [];
  const normalBytes = [];
  const indexBytes = [];
  for (const s of surfaces) {
    s.vertOffset = meta.verts;
    s.idxOffset = meta.indices;
    meta.verts += s.count;
    meta.surfaces.push({ ...s });
  }
  // Re-read per surface to collect the raw arrays in the same order.
  const collected = [];
  const walk2 = (idx, parent) => {
    const node = json.nodes[idx];
    const world = mul(parent, nodeMatrix(json, node));
    if (node.mesh !== undefined) {
      for (const prim of json.meshes[node.mesh].primitives) {
        if (prim.attributes.POSITION === undefined) continue;
        const P = accessor(json, bin, prim.attributes.POSITION);
        const pos = new Float32Array(P.length);
        for (let i = 0; i < P.length; i += 3) {
          const t = transform([P[i], P[i + 1], P[i + 2]], world);
          pos[i] = t[0]; pos[i + 1] = t[1]; pos[i + 2] = t[2];
        }
        let nor = null;
        if (prim.attributes.NORMAL !== undefined) {
          const N = accessor(json, bin, prim.attributes.NORMAL);
          nor = new Float32Array(N.length);
          for (let i = 0; i < N.length; i += 3) {
            const t = transform([N[i], N[i + 1], N[i + 2]], [world[0], world[1], world[2], 0, world[4], world[5], world[6], 0, world[8], world[9], world[10], 0, 0, 0, 0, 1]);
            const l = Math.hypot(t[0], t[1], t[2]) || 1;
            nor[i] = t[0] / l; nor[i + 1] = t[1] / l; nor[i + 2] = t[2] / l;
          }
        }
        const idx = prim.indices !== undefined
          ? Uint32Array.from(accessor(json, bin, prim.indices))
          : Uint32Array.from({ length: P.length / 3 }, (_, i) => i);
        collected.push({ pos, nor, idx });
      }
    }
    for (const c of node.children || []) walk2(c, world);
  };
  for (const n of scene.nodes) walk2(n, ident);

  for (let i = 0; i < collected.length; i++) {
    const { pos, nor, idx } = collected[i];
    meta.surfaces[i].count = pos.length / 3;
    meta.surfaces[i].indexCount = idx.length;
    meta.surfaces[i].indexOffset = meta.indices;
    meta.indices += idx.length;
    positionBytes.push(Buffer.from(pos.buffer));
    if (nor) normalBytes.push(Buffer.from(nor.buffer));
    indexBytes.push(Buffer.from(idx.buffer));
  }
  // Godot wants indexed triangles as int32.
  chunks.push(...positionBytes, ...normalBytes, ...indexBytes);
  fs.writeFileSync(outBase + ".bin", Buffer.concat(chunks));
  fs.writeFileSync(outBase + ".json", JSON.stringify(meta));
  const tris = meta.indices / 3;
  console.log(`${path.basename(outBase)}: ${meta.surfaces.length} surfaces, ${meta.verts} verts, ${tris} tris, ${(Buffer.concat(chunks).length / 1024).toFixed(0)} KB`);
  return meta;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const out = path.resolve("game/assets/brand/cooked");
  fs.mkdirSync(out, { recursive: true });
  cook("game/assets/brand/leverage_wordmark_v2_3d.glb", path.join(out, "wordmark"));
  cook("game/assets/brand/leverage_icon_3d.glb", path.join(out, "icon"));
}
