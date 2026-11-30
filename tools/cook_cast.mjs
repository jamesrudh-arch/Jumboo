// Cook the realistic scanned cast for the engine build that has no glTF support.
//
// Why this exists: the browser build this repository runs has
// `ClassDB.class_exists("GLTFDocument") == false` — proven, not assumed
// (`game/tests/capability.gd`). Without a cook the players, enemies and crowd
// cannot be drawn in the browser at all, and the native build sees nothing of the
// retargeted animation work.
//
// The recipe format is the one already established by `cook_call_models.mjs` and
// read by `game/model_recipe.gd`: node tree, skeletons with inverse bind matrices,
// skinned surfaces, per-surface materials and animation tracks. This cook extends
// it in three ways:
//
//   · many animations per file, named after the clip (the retargeted cast has 22)
//   · three texture maps per model instead of one (albedo, normal, ORM), so a
//     realistic body stays realistic instead of collapsing to flat colour
//   · node-level T/R/S, because the retargeted files carry the armature transform
//     on the node rather than baked into the vertices
//
// Usage: node tools/cook_cast.mjs [slug ...]
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";

// Re-encoding matters more than it looks: the source atlases are JPEG, the browser
// engine build has no JPEG decoder, and writing the JPEG bytes under a .png name
// produced a file that loaded as an empty image with no error worth reading. The
// only honest fix is to decode and encode for real. `sharp` is already present for
// the harness's screenshot work, so this needs nothing new.
const require = createRequire(import.meta.url);
let sharp = null;
try {
  sharp = require("/tmp/browser/node_modules/sharp");
} catch {
  try { sharp = require("sharp"); } catch { sharp = null; }
}

const COMP = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const NUM = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

function readGLB(file) {
  const buf = fs.readFileSync(file);
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error("not a glb: " + file);
  let off = 12, json = null, bin = null;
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
    out.set(new Arr(bin.buffer, bin.byteOffset + at, n), e * n);
  }
  return out;
}

const safeName = (s) => String(s || "node").replace(/[.:@/"%]/g, "_");

async function cookModel(glbPath, outDir, name) {
  const { json, bin } = readGLB(glbPath);
  const nodes = json.nodes;
  const blobs = [];
  let offset = 0;
  const put = (arr) => {
    const bytes = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength);
    const block = { offset, count: arr.length };
    blobs.push(bytes);
    offset += bytes.length;
    return block;
  };

  // ---- node tree --------------------------------------------------------------
  const parentOf = new Array(nodes.length).fill(-1);
  nodes.forEach((n, i) => (n.children || []).forEach((c) => (parentOf[c] = i)));
  const outNodes = nodes.map((n, i) => {
    // The armature node in the retargeted files carries its placement here, so
    // dropping these would put every body at the origin.
    // `t`/`r`/`s`, matching `cook_call_models.mjs` and what `model_recipe.gd`
    // reads. Writing the glTF spelling (`translation`/`rotation`/`scale`) made the
    // reader fall back to identity for every node - which silently dropped the
    // armature's 0.01 scale and rendered a 180 m tall man.
    return {
      name: safeName(n.name),
      parent: parentOf[i],
      t: (n.translation || [0, 0, 0]).slice(),
      r: (n.rotation || [0, 0, 0, 1]).slice(),
      s: (n.scale || [1, 1, 1]).slice(),
      matrix: n.matrix ? n.matrix.slice() : null,
      mesh: n.mesh === undefined ? -1 : n.mesh,
      skin: n.skin === undefined ? -1 : n.skin,
    };
  });

  // ---- materials and textures -------------------------------------------------
  // Three maps per material, in the conventional PBR order. Base colour is what the
  // player sees; the normal map is what stops a scanned face reading as a mannequin;
  // the ORM map is what stops fabric looking like plastic.
  const textureFiles = new Map(); // texture index -> file name
  const written = new Set();
  async function textureForAsync(texIndex, slot) {
    if (texIndex === undefined || texIndex < 0) return null;
    const key = `${texIndex}:${slot}`;
    if (textureFiles.has(key)) return textureFiles.get(key);
    const tex = json.textures[texIndex];
    const img = json.images[tex.source];
    if (!img || img.bufferView === undefined) return null;
    const bv = json.bufferViews[img.bufferView];
    const bytes = bin.subarray(bv.byteOffset || 0, (bv.byteOffset || 0) + bv.byteLength);
    const file = `${name}_${slot}.png`;
    if (!written.has(file)) {
      if (sharp) {
        const out = await sharp(Buffer.from(bytes)).png({ compressionLevel: 9 }).toBuffer();
        fs.writeFileSync(path.join(outDir, file), out);
      } else {
       // No sharp: write the bytes and say so, rather than silently shipping a
        // file whose name lies about its format.
        console.warn(`  WARNING ${file}: sharp unavailable, bytes written un-re-encoded`);
        fs.writeFileSync(path.join(outDir, file), bytes);
      }
      written.add(file);
    }
    textureFiles.set(key, file);
    return file;
  }

  const meshes = [];
  // Base colour comes off the material's own pbr block. The earlier cook resolved it
  // through a `textureIndex` array that was never populated, which is why the albedo
  // atlas - the whole point of a photogrammetry scan - silently went missing while
  // the normal and ORM maps came through.
  const textureIndex = (json.materials || []).map((m) => m?.pbrMetallicRoughness?.baseColorTexture?.index ?? -1);
  for (let i = 0; i < nodes.length; i++) {
    const n = nodes[i];
    if (n.mesh === undefined) continue;
    const mesh = json.meshes[n.mesh];
    const surfaces = [];
    for (const prim of mesh.primitives) {
      if (prim.attributes.POSITION === undefined) continue;
      const P = accessor(json, bin, prim.attributes.POSITION);
      const pos = Float32Array.from(P);
      const nor = prim.attributes.NORMAL !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.NORMAL)) : null;
      const uv = prim.attributes.TEXCOORD_0 !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.TEXCOORD_0)) : null;
      const jnt = prim.attributes.JOINTS_0 !== undefined ? Uint16Array.from(accessor(json, bin, prim.attributes.JOINTS_0)) : null;
      const wgt = prim.attributes.WEIGHTS_0 !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.WEIGHTS_0)) : null;
      const idx = prim.indices !== undefined
        ? Uint32Array.from(accessor(json, bin, prim.indices))
        : Uint32Array.from({ length: P.length / 3 }, (_, k) => k);
      const mat = prim.material !== undefined ? json.materials[prim.material] : null;
      const pbr = mat?.pbrMetallicRoughness || {};
      const baseIdx = prim.material !== undefined ? textureIndex[prim.material] : -1;
      const normalIdx = mat?.normalTexture?.index ?? -1;
      const ormIdx = pbr.metallicRoughnessTexture?.index ?? -1;
      surfaces.push({
        material: mat ? safeName(mat.name) : "material",
        color: (pbr.baseColorFactor || [1, 1, 1, 1]).slice(0, 3),
        metallic: pbr.metallicFactor ?? 0,
        roughness: pbr.roughnessFactor ?? 0.75,
        textureFile: await textureForAsync(baseIdx, "albedo"),
        normalFile: await textureForAsync(normalIdx, "normal"),
        ormFile: await textureForAsync(ormIdx, "orm"),
        doubleSided: !!mat?.doubleSided,
        count: pos.length / 3,
        indexCount: idx.length,
        blocks: {
          position: put(pos),
          normal: nor ? put(nor) : null,
          uv: uv ? put(uv) : null,
          joints: jnt ? put(jnt) : null,
          weights: wgt ? put(wgt) : null,
          index: put(idx),
        },
      });
    }
    meshes.push({ node: i, name: safeName(mesh.name || "mesh" + meshes.length), skin: n.skin === undefined ? -1 : n.skin, surfaces });
  }

  // ---- skeletons --------------------------------------------------------------
  // Inverse bind matrices are what makes skinning correct: they take a vertex into
  // each bone's space at bind time. Substituting the bone rests for them explodes
  // the mesh into spikes.
  const skeletons = (json.skins || []).map((skin, si) => {
    const joints = skin.joints.map((n) => nodes[n]);
    const names = joints.map((j) => safeName(j.name));
    // Parenthood has to be recorded: a Skeleton3D whose bones have no parents draws
    // nothing, and Godot says so with `p_bone == p_parent`, which names neither the
    // bone nor the file. Walk each joint's node ancestry and find the nearest
    // ancestor that is also a joint, so the chain survives whatever the pack nested.
    const jointIndex = new Map(skin.joints.map((n, k) => [n, k]));
    const parents = skin.joints.map((n) => {
      let at = parentOf[n];
      while (at !== -1) {
        if (jointIndex.has(at)) return jointIndex.get(at);
        at = parentOf[at];
      }
      return -1;
    });
    const rest = joints.map((j) => ({
      t: (j.translation || [0, 0, 0]).slice(),
      r: (j.rotation || [0, 0, 0, 1]).slice(),
      s: (j.scale || [1, 1, 1]).slice(),
    }));
    let ibm = null;
    if (skin.inverseBindMatrices !== undefined) {
      ibm = put(Float32Array.from(accessor(json, bin, skin.inverseBindMatrices)));
    }
    return {
      name: safeName((joints[0] && joints[0].name) || "Skeleton3D"),
      joints: skin.joints.slice(),
      // Bones as objects with parent indices, which is what the reader expects.
      bones: names.map((boneName, k) => ({ name: boneName, parent: parents[k], t: rest[k].t, r: rest[k].r, s: rest[k].s })),
      rest,
      ibm,
    };
  });

  // ---- animations (all of them) -----------------------------------------------
  const animations = [];
  for (const anim of json.animations || []) {
    let duration = 0;
    const tracks = [];
    for (const ch of anim.channels) {
      const sampler = anim.samplers[ch.sampler];
      const times = Float32Array.from(accessor(json, bin, sampler.input));
      const values = Float32Array.from(accessor(json, bin, sampler.output));
      for (const t of times) duration = Math.max(duration, t);
      const stride = ch.target.path === "rotation" ? 4 : 3;
      if (values.length % stride !== 0) continue;
      tracks.push({
        node: ch.target.node,
        path: ch.target.path,
        interpolation: sampler.interpolation || "LINEAR",
        times: put(times),
        values: put(values),
      });
    }
    animations.push({ name: safeName(anim.name || "clip"), duration, tracks });
  }

  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name + ".bin"), Buffer.concat(blobs));
  const meta = {
    name,
    textureDir: "res://asset_records/" + path.basename(outDir) + "/",
    source: path.basename(glbPath),
    duration: animations.length ? Math.max(...animations.map((a) => a.duration)) : 0,
    bones: skeletons.length ? skeletons[0].bones.length : 0,
    nodes: outNodes,
    skeletons,
    meshes,
    animations,
    clips: animations.map((a) => a.name),
    scene: (json.scenes?.[json.scene || 0]?.nodes || []).slice(),
  };
  fs.writeFileSync(path.join(outDir, name + ".json"), JSON.stringify(meta));

  const verts = meshes.reduce((n, m) => n + m.surfaces.reduce((k, s) => k + s.count, 0), 0);
  const tris = meshes.reduce((n, m) => n + m.surfaces.reduce((k, s) => k + s.indexCount / 3, 0), 0);
  const mb = (Buffer.concat(blobs).length / 1e6).toFixed(1);
  console.log(
    `${name}: ${tris} tris, ${verts} verts, ${meta.bones} bones, ` +
    `${animations.length} clips, ${textureFiles.size} maps, ${mb} MB`
  );
  return meta;
}

// Only the bodies the game actually spawns are cooked into the shipped pack; the
// rest stay in assets/ as sources. A browser pack cannot carry twenty of these.
const argv = process.argv.slice(2);
const outIdx = argv.indexOf("--out");
const srcIdx = argv.indexOf("--src");
const out = path.resolve(outIdx >= 0 ? argv[outIdx + 1] : "game/asset_records/cast");
const srcDir = srcIdx >= 0 ? argv[srcIdx + 1] : "game/assets/characters/cast";
fs.mkdirSync(out, { recursive: true });

const skip = new Set(["--out", "--src"]);
const slugs = argv.filter((a, i) => !skip.has(a) && !skip.has(argv[i - 1]));
if (!slugs.length) slugs.push("marcus", "crowd_m", "crowd_f", "firefighter", "hoodie");

for (const slug of slugs) {
  const candidates = [
    path.join(srcDir, slug + ".glb"),
    path.join("game/assets/characters/cast", slug + ".glb"),
    path.join("assets/characters/cast", slug + ".glb"),
    path.join("game/assets/arsenal/enemies", slug + ".glb"),
  ];
  const src = candidates.find((p) => fs.existsSync(p));
  if (!fs.existsSync(src)) {
    console.log(`${slug}: MISSING at ${src}`);
    continue;
  }
  await cookModel(src, out, slug);
}
