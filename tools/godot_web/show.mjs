// Renders a showcase scene and saves every frame the engine streams back.
//
//   node tools/godot_web/show.mjs [waitMs] [showcase-kinds] [outDir]
//
// The full city is far too slow to iterate on under the software rasteriser (about one
// frame a minute), so anything that can be judged on its own - a car, a building facade,
// an animal - gets a showcase instead.
import { spawn } from "node:child_process";
import fs from "node:fs";
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";

const wait = Number(process.argv[2] || 45000);
const kinds = process.argv[3] || "saloon,hatch,van";
const out = process.argv[4] || "/tmp/show";
const port = 8089;
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

const srv = spawn(process.execPath, ["tools/godot_web/serve.mjs"], {
  env: { ...process.env, PORT: String(port) }, stdio: "ignore",
});
await new Promise((r) => setTimeout(r, 1500));
const b = await puppeteer.launch({
  protocolTimeout: 1800000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  executablePath: await chromium.executablePath(), headless: true,
  env: { ...process.env, LD_LIBRARY_PATH: "/tmp/chromium-libs/lib:" + (process.env.LD_LIBRARY_PATH || "") },
});
const p = await b.newPage();
await p.setViewport({ width: 1280, height: 720 });
let n = 0;
p.on("console", (m) => {
  const t = m.text();
  if (t.includes("SHOWCASE bytes=") && t.includes("b64=")) {
    const buf = Buffer.from(t.slice(t.indexOf("b64=") + 4), "base64");
    const file = `${out}/shot-${String(n++).padStart(2, "0")}.png`;
    fs.writeFileSync(file, buf);
    console.log("saved", file, buf.length);
  } else if (/SCRIPT ERROR|Parse Error|THREW|entry /.test(t)) {
    console.log(t.slice(0, 200));
  }
});
await p.goto(`http://127.0.0.1:${port}/showcase.html?showcase=${kinds}`,
  { waitUntil: "domcontentloaded", timeout: 300000 });
await new Promise((r) => setTimeout(r, wait));
await b.close();
srv.kill();
process.exit(0);
