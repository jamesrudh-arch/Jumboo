// Capture the opening: identity, title, and the call with its captions.
//
// The call's audio is scheduled on the Web Audio clock, which is suspended until a
// user gesture in a headless browser — so this also proves the caption path works
// when the context cannot start, which is exactly the fallback a muted player gets.
import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
import { createRequire } from "node:module";
import fs from "node:fs";
import zlib from "node:zlib";
import { resolve } from "node:path";

const require = createRequire(import.meta.url);
const here = new URL("../", import.meta.url).pathname;

function libs() {
  const d = "/tmp/chromium-libs";
  if (fs.existsSync(resolve(d, "lib/libnss3.so"))) return resolve(d, "lib");
  const b = resolve(here, "node_modules/@sparticuz/chromium/bin/al2023.tar.br");
  if (!fs.existsSync(b)) return null;
  fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(resolve(d, "deps.tar"), zlib.brotliDecompressSync(fs.readFileSync(b)));
  require("node:child_process").execFileSync("tar", ["-xf", resolve(d, "deps.tar"), "-C", d]);
  return resolve(d, "lib");
}

const lib = libs();
const browser = await puppeteer.launch({
  protocolTimeout: 900000,
  args: [...chromium.args, "--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader", "--disable-dev-shm-usage", "--autoplay-policy=no-user-gesture-required"],
  executablePath: await chromium.executablePath(),
  headless: true,
  env: { ...process.env, ...(lib ? { LD_LIBRARY_PATH: lib } : {}) },
});
const page = await browser.newPage();
await page.setViewport({ width: 900, height: 560, deviceScaleFactor: 1 });
page.setDefaultTimeout(240000);
page.on("console", (m) => {
  const t = m.text();
  if (/^\[(intro|packs|districts)\]/i.test(t)) console.log("LOG:", t.slice(0, 200));
});
page.on("pageerror", (e) => console.log("PAGEERR:", String(e).slice(0, 200)));

await page.goto(process.env.BASE_URL ?? "http://127.0.0.1:8080/", { waitUntil: "domcontentloaded", timeout: 300000 });
await page.waitForFunction(() => window.LEVERAGE?.state?.ready === true, { timeout: 600000, polling: 1000 });

const out = resolve(here, "../docs/shots/stage7-intro");
fs.mkdirSync(out, { recursive: true });

// Slow the opening down *before* it starts. Each screenshot costs several seconds
// on a software rasteriser, so photographing a 28-second sequence at real speed just
// catches whatever frame happens to be up when the capture lands.
await page.evaluate(() => {
  window.__INTRO_DEBUG__ = { timeScale: 6, captionsOnly: true };
  const b = [...document.querySelectorAll("button")].find((n) => /begin/i.test(n.textContent || ""));
  if (b) b.click();
});

const grab = async (name, label) => {
  await page.screenshot({ path: resolve(out, name), captureBeyondViewport: false });
  const cap = await page.evaluate(() => {
    const line = document.querySelector('.lv-call-line')?.textContent ?? "";
    const who = document.querySelector('.lv-call-speaker')?.textContent ?? "";
    const phase = [...document.querySelectorAll('[data-phase]')]
      .filter((n) => n.classList.contains('is-on') || !n.hidden)
      .map((n) => n.dataset.phase);
    return { who, line, phase };
  });
  console.log(`${name}  [${label}]  phase=${cap.phase.join(",")}  ${cap.who}: ${cap.line.slice(0, 60)}`);
};

// Each screenshot costs several seconds on this rasteriser, so the opening is put
// into slow motion first. It is the same authored sequence at 8x, which is the only
// way to photograph it on a software renderer without the frames racing past.
const phaseOf = async () => page.evaluate(() => ({
  studio: document.querySelector('.lv-intro-studio')?.classList.contains('is-on') ?? false,
  title: document.querySelector('.lv-intro-title')?.classList.contains('is-on') ?? false,
  call: !(document.querySelector('.lv-intro-call')?.hidden ?? true),
  speaker: document.querySelector('.lv-call-speaker')?.textContent ?? "",
  line: document.querySelector('.lv-call-line')?.textContent ?? "",
}));

const waitFor = async (fn, timeoutMs = 60000) => {
  const t0 = Date.now();
  while (Date.now() - t0 < timeoutMs) {
    if (await fn()) return true;
    await new Promise((r) => setTimeout(r, 120));
  }
  return false;
};

// 1. Studio identity.
await waitFor(async () => (await phaseOf()).studio);
await grab("10-studio-identity.png", "studio identity");
// 2. Title.
await waitFor(async () => (await phaseOf()).title);
await grab("11-title-reveal.png", "title reveal");
// 3. The call, sampled as the captions advance.
await waitFor(async () => (await phaseOf()).call);
await waitFor(async () => (await phaseOf()).line.length > 0);
await grab("12-call-marcus.png", "call, Marcus opens");
await waitFor(async () => (await phaseOf()).speaker === "BROTHER");
await grab("13-call-brother.png", "call, brother");
await waitFor(async () => (await phaseOf()).speaker === "MARCUS" && (await phaseOf()).line.startsWith("No, wait"));
await grab("14-call-last-line.png", "call, last line");
// 4. Back to the lane.
await waitFor(async () => !document.querySelector('.lv-intro'), 120000);
const after = await page.evaluate(() => ({
  started: window.LEVERAGE.state.started,
  intro: !!document.querySelector('.lv-intro'),
  player: [window.LEVERAGE.world.player.x, window.LEVERAGE.world.player.z],
}));
console.log("after:", JSON.stringify(after));
await page.screenshot({ path: resolve(out, "15-lane-control.png"), captureBeyondViewport: false });
console.log("wrote 15-lane-control.png");

await browser.close();
