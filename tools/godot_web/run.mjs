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
// Capture the opening itself, from its first frame. Without this the normal capture settle
// passes the studio mark and the title, and a run of the real boot shows only the warehouse.
const opening = args.includes("--opening");
const nocap = args.includes("--nocap");
// Readback budget. The engine's framebuffer readback has to finish inside the run before
// anything is written, and on the software rasteriser that ceiling is around a 640x360
// surface. Larger captures produce a clean log and zero frames, which reads exactly like a
// broken build - hence the clamp and the warning.
const overview = args.includes("--overview");
const tour = args.includes("--tour");
const tourB = args.includes("--tour-b");
const tourMenu = args.includes("--tour-menu");
const tourMission = args.includes("--tour-mission");
const argVal = (n, d) => {
  const i = args.indexOf(n);
  return i >= 0 ? args[i + 1] : d;
};
const W = Number(argVal("--w", 1280));
const H = Number(argVal("--h", 720));
const CAP_W = 640;
const scale = Math.min(1, CAP_W / W);
const CW = Math.round(W * scale);
const CH = Math.round(H * scale);
if (scale < 1) console.log(`note: clamping ${W}x${H} to ${CW}x${CH} for capture`);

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
await p.goto(`http://127.0.0.1:${port}/city.html?w=${CW}&h=${CH}${skip ? "&skip=1" : ""}${overview ? "&overview=1" : ""}${tour ? "&tour=1" : ""}${tourB ? "&tourb=1" : ""}${tourMenu ? "&tourmenu=1" : ""}${tourMission ? "&tourmission=1" : ""}${opening ? "&opening=1" : ""}${nocap ? "&nocap=1" : ""}`,
  { waitUntil: "domcontentloaded", timeout: 300000 });
await new Promise((r) => setTimeout(r, wait));

await new Promise((r) => setTimeout(r, 300));
if (logStream) logStream.end();
console.log(`\n${n} frames -> ${logFile}`);
await b.close();
srv.kill();
process.exit(0);
