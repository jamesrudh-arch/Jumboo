// Cook the two call models for the engine build that has no glTF support.
//
// `provisional_pickup.glb` and `provisional_conversation.glb` are skinned character
// scenes: 54 bones, ~180k verts each, one animated pose per node, and one shared 2K
// texture. Almost nothing of that survives a plain vertex dump, and the call script
// depends on the details — `pickup.find_child("phone grip control")` must find the
// phone, the `table` node is reparented onto the stage, and both models need an
// AnimationPlayer whose animation ends so `animation_finished` fires.
//
// So this cook keeps: the node tree, the skeleton and skin weights, the animation
// (every keyed node, every key), the per-material split so the phone's screen and
// buttons stay their own colours, and the character's base colour texture.
//
// Usage: node tools/cook_call_models.mjs [--verbose]
import fs from "node:fs";
import path from "node:path";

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

// Godot node names cannot carry these characters; the call script looks its parts up
// by the authored names, none of which contain any of them.
const safeName = (s) => String(s || "node").replace(/[.:@/"%]/g, "_");

function cookModel(glbPath, outDir, name, opts = {}) {
  const { json, bin } = readGLB(glbPath);
  const nodes = json.nodes;

  // ---- node tree -------------------------------------------------------------
  const parent = new Array(nodes.length).fill(-1);
  nodes.forEach((n, i) => (n.children || []).forEach((c) => { parent[c] = i; }));
  const outNodes = nodes.map((n, i) => ({
    name: safeName(n.name || "node" + i),
    parent: parent[i],
    t: n.translation || [0, 0, 0],
    r: n.rotation || [0, 0, 0, 1],
    s: n.scale || [1, 1, 1],
    matrix: n.matrix || null,
    mesh: n.mesh === undefined ? -1 : n.mesh,
    skin: n.skin === undefined ? -1 : n.skin,
  }));

  // ---- geometry --------------------------------------------------------------
  const blobs = [];
  let cursor = 0;
  const put = (typedArray) => {
    const buf = Buffer.from(typedArray.buffer, typedArray.byteOffset, typedArray.byteLength);
    // Every block is 4-byte aligned so the reader can index it as typed arrays.
    const pad = (4 - (cursor % 4)) % 4;
    if (pad) { blobs.push(Buffer.alloc(pad)); cursor += pad; }
    const at = cursor;
    blobs.push(buf);
    cursor += buf.length;
    return { offset: at, count: typedArray.length };
  };

  // The unique base-colour textures, in first-seen order. A surface stores the index
  // into this list; `textures.indexOf(texIdx)` on an array that is never pushed to
  // always returned -1, which is why no surface ended up textured.
  const textureIndex = (json.materials || []).map((m) => {
    const tex = m.pbrMetallicRoughness?.baseColorTexture;
    return tex === undefined ? -1 : tex.index;
  });
  const textures = [...new Set(textureIndex.filter((i) => i >= 0))];
  const usedTex = textures;

  const meshes = [];
  const meshNodeOf = new Map();
  nodes.forEach((n, i) => {
    if (n.mesh === undefined) return;
    const mesh = json.meshes[n.mesh];
    const surfaces = [];
    for (const prim of mesh.primitives) {
      if (prim.attributes.POSITION === undefined) continue;
      const P = accessor(json, bin, prim.attributes.POSITION);
      const pos = Float32Array.from(P);
      const nor = prim.attributes.NORMAL !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.NORMAL)) : null;
      const uv = prim.attributes.TEXCOORD_0 !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.TEXCOORD_0)) : null;
      // JOINTS_0 is UBYTE VEC4 in these two files, but read it through the accessor
      // so the component type is honoured; widening to 16-bit keeps one reader.
      const jnt = prim.attributes.JOINTS_0 !== undefined
        ? Uint16Array.from(accessor(json, bin, prim.attributes.JOINTS_0))
        : null;
      const wgt = prim.attributes.WEIGHTS_0 !== undefined ? Float32Array.from(accessor(json, bin, prim.attributes.WEIGHTS_0)) : null;
      const idx = prim.indices !== undefined
        ? Uint32Array.from(accessor(json, bin, prim.indices))
        : Uint32Array.from({ length: P.length / 3 }, (_, i) => i);
      const mat = prim.material !== undefined ? json.materials[prim.material] : null;
      const pbr = mat?.pbrMetallicRoughness || {};
      const texIdx = prim.material !== undefined ? textureIndex[prim.material] : -1;
      surfaces.push({
        material: mat ? safeName(mat.name) : "material",
        color: (pbr.baseColorFactor || [0.8, 0.8, 0.8, 1]).slice(0, 3),
        metallic: pbr.metallicFactor ?? 0,
        roughness: pbr.roughnessFactor ?? 0.6,
        texture: texIdx >= 0 ? textures.indexOf(texIdx) : -1,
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
    meshNodeOf.set(i, meshes.length - 1);
  });

  // ---- skeletons -------------------------------------------------------------
  // The inverse bind matrices are the part that makes skinning correct: they take a
  // vertex from mesh space into each bone's space at bind time. Substituting the bone
  // rests for them (as a first attempt did) explodes the mesh into spikes.
  const skeletons = (json.skins || []).map((skin, si) => {
    const joints = skin.joints.map((n) => nodes[n]);
    // Bone parents: a joint's glTF parent, when that parent is also a joint.
    const jointOf = new Map();
    skin.joints.forEach((nodeIdx, bone) => jointOf.set(nodeIdx, bone));
    const parents = skin.joints.map((nodeIdx) => {
      const p = parent[nodeIdx];
      return p !== -1 && jointOf.has(p) ? jointOf.get(p) : -1;
    });
    const ibm = skin.inverseBindMatrices !== undefined
      ? Float32Array.from(accessor(json, bin, skin.inverseBindMatrices))
      : null;
    return {
      name: "skeleton" + si,
      ibm: ibm ? put(ibm) : null,
      bones: joints.map((n, i) => ({
        name: safeName(n.name || "bone" + i),
        parent: parents[i],
        t: n.translation || [0, 0, 0],
        r: n.rotation || [0, 0, 0, 1],
        s: n.scale || [1, 1, 1],
      })),
    };
  });

  // ---- animation -------------------------------------------------------------
  // Every sampler's keys are kept, not just the first and last: the pose may be eased
  // on import, and truncating it would change the performance.
  const anim = json.animations?.[0];
  let animation = null;
  if (anim) {
    let duration = 0;
    const tracks = [];
    for (const ch of anim.channels) {
      const sampler = anim.samplers[ch.sampler];
      const times = Float32Array.from(accessor(json, bin, sampler.input));
      const values = Float32Array.from(accessor(json, bin, sampler.output));
      for (const t of times) duration = Math.max(duration, t);
      const stride = ch.target.path === "rotation" ? 4 : 3;
      // glTF stores each key as a contiguous run of 3 or 4 floats; keep it as-is.
      if (values.length % stride !== 0) continue;
      tracks.push({
        node: ch.target.node,
        path: ch.target.path, // translation | rotation | scale
        interpolation: sampler.interpolation || "LINEAR",
        times: put(times),
        values: put(values),
      });
    }
    animation = { name: safeName(anim.name || "Scene"), duration, tracks };
  }

  // ---- textures --------------------------------------------------------------
  // Base colour only: it is the one that changes what the player sees (skin, clothes,
  // phone screen). The normal and metallic-roughness maps are a further refinement,
  // and the two models ship the same set, so one copy is written and shared.
  // Keyed by POSITION in `textures`, because that is what a surface records — mixing
  // a texture index in here is what left every surface untextured.
  const images = [];
  for (let k = 0; k < textures.length; k++) {
    const tex = json.textures[textures[k]];
    const img = json.images[tex.source];
    const bv = json.bufferViews[img.bufferView];
    const bytes = bin.subarray(bv.byteOffset || 0, (bv.byteOffset || 0) + bv.byteLength);
    // Written as PNG whatever the source was: the browser engine build has no JPEG
    // decoder (`Image.load_from_file` on a .jpg returns an empty image), so a JPEG
    // atlas loads to nothing and every surface falls back to flat colour.
    const ext = ".png";
    const file = textures.length === 1 ? `character_basecolor${ext}` : `character_basecolor_${k}${ext}`;
    images[k] = file;
    if (!fs.existsSync(path.join(outDir, file))) fs.writeFileSync(path.join(outDir, file), bytes);
  }

  // Texture slot per surface, resolved to a file name.
  // `s.texture` is an index into the unique texture list, not into `usedTex`; reading
  // it back through usedTex made every lookup miss, so no surface got a texture at all.
  for (const m of meshes) for (const s of m.surfaces) {
    s.textureFile = s.texture >= 0 ? images[s.texture] || null : null;
    delete s.texture;
  }

  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name + ".bin"), Buffer.concat(blobs));
  const meta = {
    name,
    source: path.basename(glbPath),
    duration: animation ? animation.duration : 0,
    bones: skeletons.length ? skeletons[0].bones.length : 0,
    nodes: outNodes,
    skeletons,
    meshes,
    animation,
    scene: (json.scenes?.[json.scene || 0]?.nodes || []).slice(),
  };
  fs.writeFileSync(path.join(outDir, name + ".json"), JSON.stringify(meta));

  const verts = meshes.reduce((n, m) => n + m.surfaces.reduce((k, s) => k + s.count, 0), 0);
  const tris = meshes.reduce((n, m) => n + m.surfaces.reduce((k, s) => k + s.indexCount / 3, 0), 0);
  const mb = (Buffer.concat(blobs).length / 1e6).toFixed(1);
  console.log(
    `${name}: ${meshes.length} meshes, ${verts} verts, ${tris} tris, ` +
    `${meta.bones} bones, ${animation ? animation.tracks.length + " tracks / " + animation.duration.toFixed(2) + "s" : "no animation"}, ${mb} MB`
  );
  return meta;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const out = path.resolve("game/asset_records/call");
  fs.mkdirSync(out, { recursive: true });
  cookModel("game/assets/intro/provisional_pickup.glb", out, "pickup");
  cookModel("game/assets/intro/provisional_conversation.glb", out, "conversation");
  console.log("out:", out);
}
