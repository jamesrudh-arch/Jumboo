import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
const b = await puppeteer.launch({protocolTimeout:1800000, args:[...chromium.args,"--no-sandbox","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader","--disable-dev-shm-usage"], executablePath: await chromium.executablePath(), headless:true, env:{...process.env, LD_LIBRARY_PATH:"/tmp/chromium-libs/lib:"+(process.env.LD_LIBRARY_PATH||"")}});
const p = await b.newPage();
await p.setViewport({width:540,height:960});
await p.goto("http://127.0.0.1:8091/napi.html?boot=tests/scenes/street.tscn&w=540&h=960",{waitUntil:"domcontentloaded",timeout:300000});
await new Promise(r=>setTimeout(r,60000));
const out = await p.evaluate(() => ({
  tail: window.__HARNESS_LOG__.filter(l=>l.includes("CLOCK street")).slice(-3),
  staged: window.__HARNESS_LOG__.filter(l=>l.includes("staged")),
  errors: window.__HARNESS_LOG__.filter(l=>/ERROR|FAILED/.test(l)).slice(0,5),
}));
console.log(JSON.stringify(out,null,1).slice(0,1500));
await b.close();
