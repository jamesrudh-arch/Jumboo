import fs from 'node:fs/promises';
import path from 'node:path';
import { chromium } from 'playwright';

const [url, outputDir] = process.argv.slice(2);
if (!url || !outputDir) throw new Error('usage: capture.mjs <export-url> <output-dir>');
await fs.mkdir(outputDir, { recursive: true });
const browser = await chromium.launch({
  headless: true,
  args: ['--enable-webgl', '--ignore-gpu-blocklist', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'],
});
const errors = [];
const captures = [];
try {
  for (const profile of [
    { name: 'desktop-1280x720', viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 },
    { name: 'narrow-mobile-390x844-emulated', viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  ]) {
    const { name, ...contextOptions } = profile;
    const context = await browser.newContext(contextOptions);
    const page = await context.newPage();
    page.on('console', message => {
      const record = { profile: profile.name, type: message.type(), text: message.text() };
      console.log('BROWSER_CONSOLE', JSON.stringify(record));
      if (message.type() === 'error') errors.push(record);
    });
    page.on('pageerror', error => {
      const record = { profile: profile.name, type: 'pageerror', text: error.stack || String(error) };
      console.log('BROWSER_PAGE_ERROR', JSON.stringify(record));
      errors.push(record);
    });
    page.on('requestfailed', request => {
      const record = { profile: profile.name, type: 'requestfailed', url: request.url(), error: request.failure()?.errorText };
      console.log('BROWSER_REQUEST_FAILED', JSON.stringify(record));
      errors.push(record);
    });
    const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 120_000 });
    if (!response?.ok()) throw new Error(`${profile.name}: export page response was ${response?.status()}`);
    // Wait for Godot's own loading overlay to be removed, rather than sleeping for a fixed duration.
    await page.waitForFunction(() => {
      const canvas = document.querySelector('#canvas');
      return canvas && canvas.width > 0 && canvas.height > 0 && !document.querySelector('#status');
    }, { timeout: 180_000 });
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    const metadata = await page.evaluate(() => ({
      title: document.title,
      viewport: { width: innerWidth, height: innerHeight, devicePixelRatio },
      canvas: (() => { const c = document.querySelector('#canvas'); return c ? { width: c.width, height: c.height, cssWidth: c.getBoundingClientRect().width, cssHeight: c.getBoundingClientRect().height } : null; })(),
      webgl: (() => { const c = document.querySelector('#canvas'); const gl = c?.getContext('webgl2') || c?.getContext('webgl'); return gl ? gl.getParameter(gl.VERSION) : 'unavailable-or-context-owned-by-engine'; })(),
      userAgent: navigator.userAgent,
    }));
    if (!metadata.canvas || metadata.canvas.cssWidth <= 0 || metadata.canvas.cssHeight <= 0) throw new Error(`${profile.name}: rendered canvas is not visible`);
    const image = path.join(outputDir, `${profile.name}.png`);
    await page.screenshot({ path: image, animations: 'disabled', timeout: 120_000 });
    captures.push({ profile: profile.name, image: path.basename(image), ...metadata });
    await fs.writeFile(path.join(outputDir, `${profile.name}.json`), `${JSON.stringify(metadata, null, 2)}\n`);
    await context.close();
  }
} finally {
  await browser.close();
}
await fs.writeFile(path.join(outputDir, 'browser-errors.json'), `${JSON.stringify(errors, null, 2)}\n`);
await fs.writeFile(path.join(outputDir, 'capture-summary.json'), `${JSON.stringify({ classification: 'automated exported-browser launch/canvas capture only; not mission-playthrough, human visual review, physical mobile, or human audio qualification', captures, errorCount: errors.length }, null, 2)}\n`);
if (errors.length) throw new Error(`Browser capture recorded ${errors.length} runtime/request error(s); inspect browser-errors.json`);
console.log('CAPTURE_SUMMARY', JSON.stringify(captures));
