// Build the downloadable Godot build: a .zip of `game/` plus the cooked call geometry.
//
// The user's own words: "I don't see any game file I can download and run on godot from
// the repo." The project has always been runnable — `game/project.godot`, main scene
// `res://main.tscn` — but the two call models are 32 MB of binary glTF and the cooked
// geometry that stands in for them is generated, not stored (see `.gitignore`). A clone
// therefore runs the identity but not the call. This zip is the whole thing: project,
// assets, cooked recipes, and a copy of the run instructions at the top level.
//
//   node tools/package_game.mjs            -> releases/LEVERAGE-CinderCity-godot.zip
//
// The zip is committed to `releases/` rather than attached to a GitHub release: the
// release-upload host is not reachable from the environment this was built in, and a
// download the user cannot reach is not a deliverable. 36 MB, one file, replaced in
// place when the game changes.
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = path.join(path.dirname(new URL(import.meta.url).pathname), "..");
const gameDir = path.join(root, "game");
const distDir = path.join(root, "dist");
const stage = path.join(distDir, "LEVERAGE-CinderCity");
const zipStaging = path.join(distDir, "LEVERAGE-CinderCity-godot.zip");
const releasesDir = path.join(root, "releases");
const zip = path.join(releasesDir, "LEVERAGE-CinderCity-godot.zip");

// Everything the project needs at runtime, minus the editor's import cache.
const SKIP = new Set([".godot", ".import"]);

function copy(src, dst) {
  fs.mkdirSync(dst, { recursive: true });
  let count = 0;
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    if (SKIP.has(entry.name) || entry.name.endsWith(".import")) continue;
    const from = path.join(src, entry.name);
    const to = path.join(dst, entry.name);
    if (entry.isDirectory()) count += copy(from, to);
    else {
      fs.copyFileSync(from, to);
      count++;
    }
  }
  return count;
}

fs.rmSync(stage, { recursive: true, force: true });
fs.mkdirSync(distDir, { recursive: true });

// The cooked call geometry is generated and gitignored, so it has to be rebuilt before
// it can be shipped. Its absence is the one thing that makes a fresh clone incomplete.
const cookedDir = path.join(gameDir, "asset_records", "call");
const cooked = fs.existsSync(path.join(cookedDir, "pickup.json"));
if (!cooked) {
  console.log("cooked call geometry missing; running tools/cook_call_models.mjs");
  execFileSync("node", [path.join(root, "tools", "cook_call_models.mjs")], { stdio: "inherit" });
}

const files = copy(gameDir, stage);
fs.copyFileSync(path.join(root, "docs", "RUN_IT.md"), path.join(stage, "READ ME FIRST.md"));

fs.rmSync(zipStaging, { force: true });
execFileSync("zip", ["-r", "-q", zipStaging, path.basename(stage)], { cwd: distDir });
fs.mkdirSync(releasesDir, { recursive: true });
fs.copyFileSync(zipStaging, zip);
const bytes = fs.statSync(zip).size;
console.log(`staged ${files} files -> ${path.relative(root, stage)}`);
console.log(`wrote ${path.relative(root, zip)} (${(bytes / 1e6).toFixed(1)} MB)`);
