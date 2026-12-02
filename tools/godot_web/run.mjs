// Runs the REAL game through its real entry scene and saves every frame the engine streams.
//
//   node tools/godot_web/run.mjs [waitMs] [outDir] [--skip] [--w 1280 --h 720]
//
// The other capture scripts all substitute a test scene through `?boot=`, which is exactly
// why the shipped boot could be broken while every test passed. This one launches
// main.tscn, takes no shortcuts, and photographs what a player would see.
//
// Engine-side capture is the only route that works: once the street is live,
// `Page.captureScreenshot` fails with "Internal error" and `canvas.toDataURL` hangs.
import { spawn } from "node:child_process";
import fs from "node:fs";
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";

const args = process.argv.slice(2);
const positional = args.filter((a) => !a.startsWith("--"));
const wait = Number(positional[0] || 90000);
const out = positional[1] || "/tmp/run";
const skip = args.includes("--skip");
const overview = args.includes("--overview");
const movie = args.includes("--movie");
const argVal = (n, d) => {
  const i = args.indexOf(n);
  return i >= 0 ? args[i + 1] : d;
};
const W = Number(argVal("--w", 1280));
const H = Number(argVal("--h", 720));
const port = 8095;

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

const srv = spawn(process.execPath, ["tools/godot_web/serve.mjs"], {
  env: { ...process.env, PORT: String(port) }, stdio: "ignore",
});
await new Promise((r) => setTimeout(r, 1500));

const b = await puppeteer.launch({
  protocolTimeout: 1800000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage", `--window-size=${W},${H}`],
  executablePath: await chromium.executablePath(), headless: true,
  env: { ...process.env, LD_LIBRARY_PATH: "/tmp/chromium-libs/lib:" + (process.env.LD_LIBRARY_PATH || "") },
});
let n = 0;
// Every engine line is streamed to disk as it arrives. Keeping the log only for a final
// dump means one hanging call - `page.screenshot` on a live canvas - loses the entire run,
// which is how a session's worth of evidence disappeared.
const logFile = `${out}/engine.log`;
fs.writeFileSync(logFile, "");
const logStream = fs.createWriteStream(logFile, { flags: "a" });
const p = await b.newPage();
await p.setViewport({ width: W, height: H });
p.on("console", (m) => {
  const t = m.text();
  if (logStream) logStream.write(t + "\n");
  if (t.includes("VIEWPORT name=") && t.includes("b64=")) {
    const buf = Buffer.from(t.slice(t.indexOf("b64=") + 4), "base64");
    const file = `${out}/frame-${String(n++).padStart(2, "0")}.png`;
    fs.writeFileSync(file, buf);
    const label = (t.match(/name=(\S+)/) || [])[1] || "?";
    console.log("saved", file, buf.length, label);
  } else if (/SCRIPT ERROR|Parse Error|THREW|USER WARNING|USER ERROR|Cannot|not a child|MISSION/.test(t)) {
    // Every interesting line is already in engine.log; this just also prints it live.

    console.log("LOG", t.slice(0, 220));
  }
});
await p.goto(`http://127.0.0.1:${port}/city.html?w=${W}&h=${H}${skip ? "&skip=1" : ""}${overview ? "&overview=1" : ""}${movie ? "&movie=1&stop=1" : ""}`,
  { waitUntil: "domcontentloaded", timeout: 300000 });
await new Promise((r) => setTimeout(r, wait));

// With `--movie`, the engine writes frames to its own filesystem. Pull them out before the
// page closes: this is the route that works when the viewport readback stalls, because the
// engine is writing each frame it renders rather than being asked for one at a time.
if (movie) {
  try {
    const frames = await p.evaluate(() => {
      const FS = window.__ENGINE__ && window.__ENGINE__.FS;
      if (!FS) return [];
      let dir = "/frames";
      let names = [];
      try { names = FS.readdir(dir); } catch (e) { return [{ error: String(e) }]; }
      const out = [];
      for (const name of names) {
        if (name === "." || name === "..") continue;
        if (!/\.(png|avi|wav)$/.test(name)) continue;
        const bytes = FS.readFile(dir + "/" + name);
        let binary = "";
        const chunk = 0x8000;
        for (let i = 0; i < bytes.length; i += chunk) {
          binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
        }
        out.push([name, btoa(binary)]);
      }
      return out;
    });
    for (const entry of frames) {
      if (Array.isArray(entry)) {
        const [name, b64] = entry;
        fs.writeFileSync(`${out}/${name}`, Buffer.from(b64, "base64"));
        n += 1;
      } else {
        console.log("movie frames unavailable:", entry.error);
      }
    }
    console.log(`extracted ${n} movie frames`);
  } catch (e) {
    console.log("movie extraction failed:", e.message);
  }
}

await new Promise((r) => setTimeout(r, 300));
if (logStream) logStream.end();
console.log(`\n${n} frames -> ${logFile}`);
await b.close();
srv.kill();
process.exit(0);
