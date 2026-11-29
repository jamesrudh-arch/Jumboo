import puppeteer from "puppeteer-core";
import chromium from "@sparticuz/chromium";
const [,, outPrefix, wArg, hArg, ...rest] = process.argv;
const W=Number(wArg||540), H=Number(hArg||960);
const times = (rest[0]||"1,2,3,4").split(",").map(Number);
const b = await puppeteer.launch({protocolTimeout:1800000, args:[...chromium.args,"--no-sandbox","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader","--disable-dev-shm-usage","--autoplay-policy=no-user-gesture-required",`--window-size=${W},${H}`], executablePath: await chromium.executablePath(), headless:true, env:{...process.env, LD_LIBRARY_PATH:"/tmp/chromium-libs/lib:"+(process.env.LD_LIBRARY_PATH||"")}});
const p = await b.newPage();
await p.setViewport({width:W,height:H,deviceScaleFactor:1});
p.on("console", m=>{ const t=m.text(); if(/frames pumped|engine running|DIAG|ERROR|threw/.test(t)) console.log(t.slice(0,200)); });
await p.goto(`http://127.0.0.1:8091/napi.html?w=${W}&h=${H}`,{waitUntil:"domcontentloaded",timeout:300000});
await p.waitForFunction(()=>window.__HARNESS_LOG__?.some(l=>/pump started/.test(l)),{timeout:600000,polling:500}).catch(()=>console.log("! no pump"));
const t0=Date.now(); let i=0;
for (const at of times) {
  const wait = at*1000-(Date.now()-t0);
  if (wait>0) await new Promise(r=>setTimeout(r,wait));
  const f = `${outPrefix}-${String(i).padStart(2,"0")}-t${at}.png`;
  await p.screenshot({path:f});
  const st = await p.evaluate(()=>({frames:window.__FRAME_COUNT__, log:window.__HARNESS_LOG__.filter(l=>/frames pumped/.test(l)).slice(-1)}));
  console.log("shot",f,"raf",st.frames, st.log.join(""));
  i++;
}
await b.close();
