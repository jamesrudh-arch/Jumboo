// Probe a Chromium DevTools endpoint for real graphics capability.
//
//   node tools/lab/gpu_probe.mjs [--port 9222]
//
// Answers, from inside the page: does WebGL2 come up, what GL string does the driver report,
// can we actually render and read back a pixel, is navigator.gpu present, and does a WebGPU adapter
// and device come up. This decides whether a real Godot web template can present frames here.
import { readFileSync } from 'node:fs';

const port = (process.argv.includes('--port')
  ? process.argv[process.argv.indexOf('--port') + 1] : '9222');

const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = list.find(t => t.type === 'page');
if (!page) throw new Error('no page target');

const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0;
const waiters = new Map();
ws.addEventListener('message', ev => {
  const m = JSON.parse(ev.data);
  if (m.id && waiters.has(m.id)) { waiters.get(m.id)(m); waiters.delete(m.id); }
});
await new Promise(r => ws.addEventListener('open', r));

function send(method, params = {}) {
  const myId = ++id;
  return new Promise(res => { waiters.set(myId, res); ws.send(JSON.stringify({ id: myId, method, params })); });
}

await send('Page.enable');
await send('Runtime.enable');

const probe = `(async () => {
  const out = {};
  const c = document.createElement('canvas');
  c.width = 128; c.height = 128;
  document.body.appendChild(c);

  // --- WebGL2 ---
  let gl = null;
  try { gl = c.getContext('webgl2', { preserveDrawingBuffer: true }); } catch (e) { out.gl2Error = e.message; }
  out.webgl2 = !!gl;
  if (gl) {
    out.glVersion = gl.getParameter(gl.VERSION);
    out.glRenderer = gl.getParameter(gl.RENDERER);
    out.glVendor = gl.getParameter(gl.VENDOR);
    out.glsl = gl.getParameter(gl.SHADING_LANGUAGE_VERSION);
    out.maxTexture = gl.getParameter(gl.MAX_TEXTURE_SIZE);
    out.maxVerts = gl.getParameter(gl.MAX_VERTEX_UNIFORM_VECTORS);
    out.extensions = gl.getSupportedExtensions();
    // render a real triangle and read the centre pixel back
    const vs = gl.createShader(gl.VERTEX_SHADER);
    gl.shaderSource(vs, '#version 300 es\\nin vec2 p; void main(){ gl_Position=vec4(p,0.,1.); }');
    gl.compileShader(vs);
    const fs = gl.createShader(gl.FRAGMENT_SHADER);
    gl.shaderSource(fs, '#version 300 es\\nprecision highp float; out vec4 o; void main(){ o=vec4(1.,0.4,0.,1.); }');
    gl.compileShader(fs);
    const pr = gl.createProgram();
    gl.attachShader(pr, vs); gl.attachShader(pr, fs); gl.linkProgram(pr);
    out.glLinkOk = !!gl.getProgramParameter(pr, gl.LINK_STATUS);
    gl.useProgram(pr);
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1, 3,-1, -1,3]), gl.STATIC_DRAW);
    const loc = gl.getAttribLocation(pr, 'p');
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    gl.viewport(0,0,128,128);
    gl.clearColor(0,0,1,1); gl.clear(gl.COLOR_BUFFER_BIT);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    const px = new Uint8Array(4);
    gl.readPixels(64, 64, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
    out.glPixel = Array.from(px);
    out.glRenderOk = px[0] > 200 && px[1] > 60 && px[1] < 140;
  }

  // --- WebGPU ---
  out.hasGpuApi = typeof navigator.gpu !== 'undefined';
  if (out.hasGpuApi) {
    try {
      const a = await navigator.gpu.requestAdapter();
      out.gpuAdapter = !!a;
      if (a) {
        out.gpuAdapterInfo = a.info ? { vendor: a.info.vendor, arch: a.info.architecture,
                                        device: a.info.device, desc: a.info.description } : null;
        const d = await a.requestDevice();
        out.gpuDevice = !!d;
      }
    } catch (e) { out.gpuError = e.message; }
  }

  // --- 2D canvas (proves compositing works) ---
  const c2 = document.createElement('canvas'); c2.width = 32; c2.height = 32;
  const ctx = c2.getContext('2d');
  ctx.fillStyle = '#0f0'; ctx.fillRect(0,0,32,32);
  const d2 = ctx.getImageData(16,16,1,1).data;
  out.canvas2d = [d2[0], d2[1], d2[2], d2[3]];
  out.userAgent = navigator.userAgent;
  return JSON.stringify(out);
})()`;

const r = await send('Runtime.evaluate', { expression: probe, awaitPromise: true, returnByValue: true });
const val = r.result?.result?.value;
console.log(val ? JSON.stringify(JSON.parse(val), null, 2) : JSON.stringify(r, null, 2));
ws.close();
