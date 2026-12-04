// Cook the Blender-built models into the flattened records this engine build can read.
//
// The wasm build ships without the glTF module: `ClassDB.class_exists("GLTFDocument")` is
// false and a `.glb` on disk cannot be loaded. The identity marks already work around this
// with `tools/cook_brand_geometry.mjs`; this does the same job for the assets built in
// `tools/blender/`, so a model modelled properly in Blender is the model that appears in the
// game rather than a hand-written approximation of it living beside it in GDScript.
//
// Record layout (one binary, one JSON sidecar) is the existing one: all positions, then all
// normals, then all int32 indices; the JSON gives each surface's slice and its material.
//
//   node tools/cook_models.mjs            # cook everything in game/assets/models
import fs from "node:fs";
import path from "node:path";
import { cook } from "./cook_brand_geometry.mjs";

const src = path.resolve("game/assets/models");
const out = path.resolve("game/asset_records/models");

if (!fs.existsSync(src)) {
  console.log(`nothing to cook: ${src} does not exist`);
  process.exit(0);
}
fs.mkdirSync(out, { recursive: true });

const files = fs.readdirSync(src).filter((f) => f.endsWith(".glb"));
if (files.length === 0) {
  console.log(`nothing to cook: no .glb in ${src}`);
  process.exit(0);
}
let ok = 0;
for (const file of files) {
  const name = path.basename(file, ".glb");
  try {
    cook(path.join(src, file), path.join(out, name));
    ok += 1;
  } catch (e) {
    console.error(`FAILED ${file}: ${e.message}`);
    process.exitCode = 1;
  }
}
console.log(`cooked ${ok}/${files.length} models -> ${path.relative(process.cwd(), out)}`);
