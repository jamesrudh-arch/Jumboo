import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
const page = process.argv[2] || "napi.html?boot=tests/scenes/street.tscn&w=720&h=1280";
const b = await puppeteer.launch({protocolTimeout:1800000, args:[...chromium.args,"--no-sandbox","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader","--disable-dev-shm-usage"], executablePath: await chromium.executablePath(), headless:true, env:{...process.env, LD_LIBRARY_PATH:"/tmp/chromium-libs/lib:"+(process.env.LD_LIBRARY_PATH||"")}});
const p = await b.newPage();
await p.setViewport({width:720,height:1280});
await p.goto("http://127.0.0.1:8091/"+page,{waitUntil:"domcontentloaded",timeout:300000});
const start = Date.now();
let last = 0;
while (Date.now()-start < 900000) {
  await new Promise(r=>setTimeout(r,5000));
  const st = await p.evaluate(() => ({
    n: window.__FRAME_COUNT__, f: window.__HARNESS_LOG__.filter(l=>l.includes("CLOCK street")).length,
    tail: window.__HARNESS_LOG__.filter(l=>l.includes("CLOCK street")).slice(-1)[0] || "",
  }));
  if (st.f > last) { last = st.f; console.log(`frames=${st.n} clocklines=${st.f} ${st.tail}`); }
  if (st.f >= 40) break;
}
await b.close();
