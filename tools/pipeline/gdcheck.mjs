// Static GDScript gate: parses every script through gdtoolkit's gdparse before a pack is built.
// The engine reports parse errors only at load time, which is already too late to trust a run.
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const bad = [];
function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (e.name === "node_modules" || e.name === ".git" || e.name === ".godot") continue;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) walk(full);
    else if (e.name.endsWith(".gd")) check(full);
  }
}
function check(file) {
  try {
    execFileSync("/tmp/gdt-venv/bin/gdparse", [file], { stdio: "pipe" });
  } catch (e) {
    const msg = (e.stdout?.toString() || "") + (e.stderr?.toString() || "");
    bad.push({ file: path.relative(root, file), msg: msg.split("\n").slice(0, 6).join("\n") });
  }
}
walk(root);
if (bad.length) {
  console.error(`GDSCRIPT PARSE FAILURES: ${bad.length}`);
  for (const b of bad) console.error(`\n${b.file}\n${b.msg}`);
  process.exit(1);
}
console.log("gdscript parse: all clean");
