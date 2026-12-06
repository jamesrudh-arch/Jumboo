// Runs a scene in the real wasm engine and streams console output. Used for capability probes.
import { spawn } from "node:child_process";
import fs from "node:fs";
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";

const args = process.argv.slice(2);
const scene = args[0] || "probe.tscn";
const wait = Number(args[1] || 25000);
const port = 8097;
fs.mkdirSync("/tmp/probe", { recursive: true });
const srv = spawn(process.execPath, ["tools/godot_web/serve.mjs"], {
  env: { ...process.env, PORT: String(port), HARNESS_PAGE: "/boot.html" }, stdio: "ignore",
});
await new Promise((r) => setTimeout(r, 1200));
const b = await puppeteer.launch({
  protocolTimeout: 600000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: await chromium.executablePath(), headless: true,
  env: { ...process.env, LD_LIBRARY_PATH: "/tmp/chromium-libs/lib:" + (process.env.LD_LIBRARY_PATH || "") },
});
const p = await b.newPage();
await p.setViewport({ width: 640, height: 360 });
const lines = [];
let shot = 0;
p.on("console", (m) => {
  const t = m.text();
  lines.push(t);
  if (t.includes("SHOT_B64 ")) {
    const b64 = t.slice(t.indexOf("SHOT_B64 ") + 9).trim();
    const out = `/tmp/shots/shot-${String(shot++).padStart(2, "0")}.png`;
    fs.writeFileSync(out, Buffer.from(b64, "base64"));
    console.log("saved", out);
    return;
  }
  console.log(t);
});
try {
  await p.goto(`http://127.0.0.1:${port}/boot.html?scene=${scene}`, { waitUntil: "domcontentloaded", timeout: 120000 });
} catch (e) { console.log("GOTO-FAIL", e.message); }
await new Promise((r) => setTimeout(r, wait));
await b.close(); srv.kill();
fs.writeFileSync("/tmp/probe/last.log", lines.join("\n"));
process.exit(0);
