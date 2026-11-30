// Turn a SceneTree smoke test into a real scene, so the browser harness can run it.
//
// The wasm build used for capture ignores `--script` on the command line and refuses a
// `.gd` staged as `main.tscn` ("Parse Error: Expected '['" — a .tscn is text scene
// format). A node scene whose root script *is* the test runs as the main scene with no
// argument plumbing at all, so the tests are converted mechanically instead.
//
//   node tools/make_test_scene.mjs            # all of game/tests/*.gd
//   node tools/make_test_scene.mjs provisional_call_smoke
//
// The conversions are the four things a SceneTree test does that a Node cannot:
//   extends SceneTree      -> extends Node
//   _initialize()          -> _ready()
//   root.<x>               -> get_tree().root.<x>
//   await process_frame    -> await get_tree().process_frame
//   quit(n)                -> get_tree().quit(n)
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const dir = path.join(__dirname, "..", "game", "tests");
const out = path.join(dir, "scenes");
const only = process.argv[2];

function convert(src) {
  let s = src;
  s = s.replace(/^extends SceneTree$/m, "extends Node");
  s = s.replace(/^func _initialize\(\)/m, "func _ready()");
  // `root` is a Node member; refuse to convert a test that shadows it.
  if (/^\s*(var|const)\s+root\b/m.test(src)) throw new Error("test declares its own `root`");
  s = s.replace(/(?<![.\w])root\./g, "get_tree().root.");
  s = s.replace(/(?<![.\w])process_frame\b/g, "get_tree().process_frame");
  s = s.replace(/(?<![\w.)])quit\(/g, "get_tree().quit(");
  s = s.replace(/(?<![\w.)])create_timer\(/g, "get_tree().create_timer(");
  return s;
}

function scene(testName, source) {
  // Godot's text scene format: the script is embedded as a sub-resource, so the scene
  // has no external dependency beyond the test's own imports.
  return `[gd_scene load_steps=2 format=3]

[sub_resource type="GDScript" id="GDScript_test"]
script/source = "${source.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"

[node name="Test" type="Node"]
script = SubResource("GDScript_test")
`;
}

fs.mkdirSync(out, { recursive: true });
const names = fs
  .readdirSync(dir)
  .filter((f) => f.endsWith(".gd") && (!only || f === only + ".gd"))
  .sort();

for (const f of names) {
  const src = fs.readFileSync(path.join(dir, f), "utf8");
  const converted = convert(src);
  const target = path.join(out, f.replace(/\.gd$/, ".test.tscn"));
  fs.writeFileSync(target, scene(f, converted));
  console.log("wrote", path.relative(path.join(__dirname, ".."), target));
}
