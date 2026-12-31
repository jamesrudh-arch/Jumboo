import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { chromium } from 'playwright';

const [url, outputDir] = process.argv.slice(2);
if (!url || !outputDir) throw new Error('usage: m01-browser-launch-capture.mjs <export-url> <output-dir>');
await fs.mkdir(outputDir, { recursive: true });
const browser = await chromium.launch({
  headless: true,
  args: ['--enable-webgl', '--ignore-gpu-blocklist', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'],
});
const errors = [];
const profileResults = [];
const profiles = [
  { name: 'portrait-390x844', viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  { name: 'portrait-375x812', viewport: { width: 375, height: 812 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  { name: 'portrait-393x852', viewport: { width: 393, height: 852 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  { name: 'landscape-812x375', viewport: { width: 812, height: 375 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  { name: 'landscape-844x390', viewport: { width: 844, height: 390 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true },
  { name: 'desktop-1280x720', viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1, isMobile: false, hasTouch: false },
];

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const safeName = value => value.replace(/[^a-z0-9_-]+/gi, '-').toLowerCase();
const stateLine = (logs, marker, from = 0) => {
  for (let i = logs.length - 1; i >= from; i--) if (logs[i].includes(marker)) return logs[i];
  return '';
};
async function waitLog(logs, marker, from = 0, timeoutMs = 12000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const line = stateLine(logs, marker, from);
    if (line) return line;
    await sleep(40);
  }
  throw new Error(`Timed out waiting for browser log ${marker}; tail=${JSON.stringify(logs.slice(-20))}`);
}
async function waitLogMatching(logs, marker, predicate, from = 0, timeoutMs = 12000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    for (let i = logs.length - 1; i >= from; i--) {
      if (logs[i].includes(marker) && predicate(logs[i])) return logs[i];
    }
    await sleep(40);
  }
  throw new Error(`Timed out waiting for matching browser log ${marker}; tail=${JSON.stringify(logs.slice(-20))}`);
}
function parseRect(line) {
  const match = line.match(/rect=\[P: \(([-\d.]+), ([-\d.]+)\), S: \(([-\d.]+), ([-\d.]+)\)\] viewport=\(([-\d.]+), ([-\d.]+)\)/);
  if (!match) throw new Error(`Could not parse game UI target rectangle: ${line}`);
  return { x: Number(match[1]), y: Number(match[2]), width: Number(match[3]), height: Number(match[4]), viewportWidth: Number(match[5]), viewportHeight: Number(match[6]) };
}
function parseTuple(line, name) {
  const match = line.match(new RegExp(`${name}=\\(([-\\d.]+),\\s*([-\\d.]+)(?:,\\s*([-\\d.]+))?\\)`));
  if (!match) throw new Error(`Could not parse ${name} from gameplay telemetry: ${line}`);
  return match.slice(1).filter(value => value !== undefined).map(Number);
}
function parseChoiceIds(line) {
  const match = line.match(/choice_ids=(\[[^\]]*\])/);
  return match ? JSON.parse(match[1]) : [];
}
function matchesViewport(line, width, height) {
  const match = line.match(/viewport=\(([-\d.]+), ([-\d.]+)\)/);
  return Boolean(match && Math.abs(Number(match[1]) - width) < 0.5 && Math.abs(Number(match[2]) - height) < 0.5);
}
function toCssPoint(rect, canvas, xFraction = 0.5, yFraction = 0.5) {
  const sx = canvas.cssWidth / rect.viewportWidth;
  const sy = canvas.cssHeight / rect.viewportHeight;
  return { x: canvas.cssX + (rect.x + rect.width * xFraction) * sx, y: canvas.cssY + (rect.y + rect.height * yFraction) * sy, width: rect.width * sx, height: rect.height * sy };
}
async function tap(page, profile, x, y) {
  if (profile.hasTouch) await page.touchscreen.tap(x, y);
  else await page.mouse.click(x, y);
}
async function dragTouch(page, from, to, holdMs = 350) {
  const session = await page.context().newCDPSession(page);
  try {
    await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y, id: 1, radiusX: 4, radiusY: 4, force: 1 }] });
    await sleep(60);
    await session.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: to.x, y: to.y, id: 1, radiusX: 4, radiusY: 4, force: 1 }] });
    await sleep(holdMs);
    await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  } finally {
    await session.detach();
  }
}
async function cancelTouch(page, from, to) {
  // Godot's Web input bridge can normalize a browser touchcancel to a ScreenTouch release with
  // canceled=false. Observe the trusted DOM event as well as the game-side release; do not infer a
  // cancel merely from calling CDP or weaken the assertion to an unobserved release.
  await page.evaluate(() => {
    window.__m01TouchCancelEvents = [];
    window.addEventListener('touchcancel', event => {
      window.__m01TouchCancelEvents.push({
        type: event.type,
        isTrusted: event.isTrusted,
        changedTouches: event.changedTouches.length,
        timeStamp: event.timeStamp,
      });
    }, { capture: true, once: true });
  });
  const session = await page.context().newCDPSession(page);
  try {
    await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y, id: 21, radiusX: 4, radiusY: 4, force: 1 }] });
    await sleep(60);
    await session.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: to.x, y: to.y, id: 21, radiusX: 4, radiusY: 4, force: 1 }] });
    await sleep(100);
    await session.send('Input.dispatchTouchEvent', { type: 'touchCancel', touchPoints: [] });
    return await page.evaluate(() => window.__m01TouchCancelEvents);
  } finally {
    await session.detach();
  }
}
async function interactWhileStickHeld(page, stickCenter, stickTarget, usePoint) {
  const session = await page.context().newCDPSession(page);
  const point = (x, y, id) => ({ x, y, id, radiusX: 4, radiusY: 4, force: 1 });
  try {
    await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [point(stickCenter.x, stickCenter.y, 41)] });
    await sleep(60);
    await session.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [point(stickTarget.x, stickTarget.y, 41)] });
    await sleep(80);
    // Add a second real finger on USE while keeping the joystick finger down. The active stick
    // should be canceled by the game's modal transition, not by a synthetic state reset.
    await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [
      point(stickTarget.x, stickTarget.y, 41), point(usePoint.x, usePoint.y, 42),
    ] });
    await sleep(120);
    await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  } finally {
    await session.detach();
  }
}
async function simultaneousTouch(page, pointsStart, pointsMove, holdMs = 300) {
  const session = await page.context().newCDPSession(page);
  const makePoints = points => points.map(point => ({ ...point, radiusX: 4, radiusY: 4, force: 1 }));
  try {
    await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: makePoints(pointsStart) });
    await sleep(60);
    await session.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: makePoints(pointsMove) });
    await sleep(holdMs);
    await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  } finally {
    await session.detach();
  }
}
async function capture(page, dir, name) {
  const file = path.join(dir, `${name}.png`);
  await page.screenshot({ path: file, animations: 'disabled', waitForFonts: false, timeout: 60000 });
  return path.basename(file);
}
function verifyInBounds(name, rect, width, height) {
  assert(rect.width > 0 && rect.height > 0 && rect.x >= -0.5 && rect.y >= -0.5 && rect.x + rect.width <= width + 0.5 && rect.y + rect.height <= height + 0.5,
    `${name} is in logical viewport bounds ${JSON.stringify(rect)} screen=${width}x${height}`);
}

try {
  for (const profile of profiles) {
    const name = safeName(profile.name);
    const profileDir = path.join(outputDir, name);
    await fs.mkdir(profileDir, { recursive: true });
    const context = await browser.newContext({
      viewport: profile.viewport,
      deviceScaleFactor: profile.deviceScaleFactor,
      isMobile: profile.isMobile,
      hasTouch: profile.hasTouch,
    });
    const page = await context.newPage();
    const logs = [];
    const captures = [];
    page.on('console', message => {
      const record = { type: message.type(), text: message.text() };
      logs.push(record.text);
      console.log('BROWSER_CONSOLE', JSON.stringify({ profile: profile.name, ...record }));
      if (message.type() === 'error') errors.push({ profile: profile.name, ...record });
    });
    page.on('pageerror', error => {
      const record = { type: 'pageerror', text: error.stack || String(error) };
      logs.push(record.text);
      errors.push({ profile: profile.name, ...record });
      console.log('BROWSER_PAGE_ERROR', JSON.stringify({ profile: profile.name, ...record }));
    });
    page.on('requestfailed', request => {
      const record = { type: 'requestfailed', url: request.url(), error: request.failure()?.errorText };
      errors.push({ profile: profile.name, ...record });
      console.log('BROWSER_REQUEST_FAILED', JSON.stringify({ profile: profile.name, ...record }));
    });

    const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 120000 });
    assert(response?.ok(), `${profile.name}: export page response was ${response?.status()}`);
    await page.waitForFunction(() => {
      const canvas = document.querySelector('#canvas');
      return canvas && canvas.width > 0 && canvas.height > 0 && !document.querySelector('#status');
    }, { timeout: 180000 });
    await waitLog(logs, '[M01_HUD_TARGET] name=ObjectivePanel', 0, 60000);
    await waitLog(logs, '[M01_TOUCH_STATUS]', 0, 60000);
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));

    const metadata = await page.evaluate(() => {
      const c = document.querySelector('#canvas');
      const r = c?.getBoundingClientRect();
      const gl = c?.getContext('webgl2') || c?.getContext('webgl');
      return {
        title: document.title,
        viewport: { width: innerWidth, height: innerHeight, devicePixelRatio, maxTouchPoints: navigator.maxTouchPoints },
        canvas: c && r ? { width: c.width, height: c.height, cssX: r.x, cssY: r.y, cssWidth: r.width, cssHeight: r.height } : null,
        webgl: gl ? gl.getParameter(gl.VERSION) : 'unavailable-or-context-owned-by-engine',
        userAgent: navigator.userAgent,
      };
    });
    assert(metadata.canvas && metadata.canvas.cssWidth > 0 && metadata.canvas.cssHeight > 0, `${profile.name}: visible canvas required`);
    assert(metadata.viewport.width === profile.viewport.width && metadata.viewport.height === profile.viewport.height,
      `${profile.name}: Chromium applied the requested viewport: ${JSON.stringify(metadata.viewport)}`);
    if (profile.hasTouch) assert(metadata.viewport.maxTouchPoints > 0, `${profile.name}: browser context exposes touch points: ${JSON.stringify(metadata.viewport)}`);
    const bounds = { x: metadata.canvas.cssX, y: metadata.canvas.cssY, width: metadata.canvas.cssWidth, height: metadata.canvas.cssHeight };
    const startupUi = stateLine(logs, '[M01_UI_PRESENT]');
    if (startupUi.includes('active=true') && parseChoiceIds(startupUi).length === 0) {
      captures.push(await capture(page, profileDir, '01-opening-dialogue'));
      const openingStart = logs.length;
      let current = startupUi;
      for (let step = 0; step < 8 && current.includes('active=true'); step++) {
        const beforePresentations = logs.filter(line => line.includes('[M01_UI_PRESENT]')).length;
        const tapStart = logs.length;
        await tap(page, profile, bounds.x + bounds.width * 0.5, bounds.y + bounds.height - 42);
        const advanced = await waitLog(logs, '[M01_UI_TAP] status=advanced', tapStart, 5000);
        assert(advanced.includes('before=') && advanced.includes('after='), `${profile.name}: separate startup tap advanced a single dialogue line: ${advanced}`);
        current = advanced;
        const afterPresentations = logs.filter(line => line.includes('[M01_UI_PRESENT]')).length;
        if (current.includes('active=true')) {
          assert(afterPresentations === beforePresentations + 1, `${profile.name}: startup tap presented exactly one next line`);
          await sleep(step === 0 ? 125 : 320);
          if (step === 0) captures.push(await capture(page, profileDir, '01-opening-dialogue-after-separate-tap'));
        } else {
          assert(afterPresentations === beforePresentations, `${profile.name}: closing tap did not create a duplicate dialogue line`);
          await waitLog(logs, '[M01_UI_CLOSED]', openingStart, 5000);
        }
      }
    }
    if (profile.hasTouch) {
      const restoredTouchLayer = await waitLogMatching(logs, '[M01_TOUCH_VISIBILITY]', line => line.includes('visible=true') && line.includes('modal=false'), 0, 5000);
      assert(restoredTouchLayer.includes('modal=false'), `${profile.name}: virtual controls restore after startup dialogue: ${restoredTouchLayer}`);
    }
    captures.push(await capture(page, profileDir, '02-hud-and-controls-launch'));
    const hudTargets = [];
    for (const panel of ['ObjectivePanel', 'EvidencePanel', 'HealthPanel', 'PromptPanel']) {
      hudTargets.push(await waitLog(logs, `[M01_HUD_TARGET] name=${panel}`, 0, 5000));
    }
    const hudGeometry = hudTargets.map(line => {
      const panelName = line.match(/name=(\S+)/)?.[1] || 'unknown';
      const rect = parseRect(line);
      const css = toCssPoint(rect, metadata.canvas, 0, 0);
      const cssRect = { x: css.x, y: css.y, width: rect.width * metadata.canvas.cssWidth / rect.viewportWidth, height: rect.height * metadata.canvas.cssHeight / rect.viewportHeight };
      verifyInBounds(`${profile.name}: ${panelName}`, rect, rect.viewportWidth, rect.viewportHeight);
      return { name: panelName, logical: rect, css: cssRect };
    });
    const inputStart = logs.length;
    const touchLayoutLine = await waitLog(logs, '[M01_TOUCH_STATUS]', 0, 5000);
    assert(touchLayoutLine.includes(`enabled=${profile.hasTouch ? 'true' : 'false'}`), `${profile.name}: touchscreen availability matches browser profile: ${touchLayoutLine}`);

    if (profile.hasTouch) {
      const targetLines = [];
      for (const control of ['StickBase', 'StickKnob', 'Btn_attack', 'Btn_interact', 'Btn_jump', 'Btn_run']) {
        targetLines.push(await waitLog(logs, `[M01_TOUCH_TARGET] name=${control}`, 0, 5000));
      }
      const parsed = targetLines.map(line => {
        const targetName = line.match(/name=(\S+)/)?.[1] || 'unknown';
        const rect = parseRect(line);
        const cssPoint = toCssPoint(rect, metadata.canvas, 0, 0);
        const cssRect = { x: cssPoint.x, y: cssPoint.y, width: rect.width * metadata.canvas.cssWidth / rect.viewportWidth, height: rect.height * metadata.canvas.cssHeight / rect.viewportHeight };
        verifyInBounds(`${profile.name}: ${targetName}`, rect, rect.viewportWidth, rect.viewportHeight);
        const minimum = targetName === 'StickBase' ? 80 : targetName === 'StickKnob' ? 36 : 44;
        assert(cssRect.width >= minimum && cssRect.height >= minimum, `${profile.name}: ${targetName} target is at least ${minimum} CSS px: ${JSON.stringify(cssRect)}`);
        return { name: targetName, logical: rect, css: cssRect };
      });
      captures.push(await capture(page, profileDir, '05-touch-controls-no-dialogue'));

      const base = parsed.find(target => target.name === 'StickBase').css;
      const geometryLine = await waitLog(logs, '[M01_TOUCH_GEOMETRY]', 0, 5000);
      const activeRadius = Number(geometryLine.match(/active_radius=([\d.]+)/)?.[1]);
      assert(Number.isFinite(activeRadius) && activeRadius > 20, `${profile.name}: reported active joystick radius is usable: ${geometryLine}`);
      const cssScaleX = metadata.canvas.cssWidth / metadata.canvas.width;
      const cssScaleY = metadata.canvas.cssHeight / metadata.canvas.height;
      const stickCenter = { x: base.x + base.width / 2, y: base.y + base.height / 2 };
      const joystickCases = [
        { name: 'below-circular-deadzone', x: 0.179, y: 0 },
        { name: 'at-circular-deadzone', x: 0.18, y: 0 },
        { name: 'above-circular-deadzone', x: 0.20, y: 0 },
        { name: 'subaxis-diagonal-over-deadzone', x: 0.14, y: -0.14 },
        { name: 'reproduction-0.395', x: 0.395, y: 0 },
        { name: 'diagonal-response', x: 0.395 / Math.sqrt(2), y: -0.395 / Math.sqrt(2) },
        { name: 'left', x: -0.395, y: 0 }, { name: 'right', x: 0.395, y: 0 },
        { name: 'forward', x: 0, y: -0.395 }, { name: 'back', x: 0, y: 0.395 },
        { name: 'diagonal-forward-left', x: -1 / Math.sqrt(2), y: -1 / Math.sqrt(2) },
        { name: 'maximum-clamped', x: 1.4, y: 0 },
      ];
      const joystickResults = [];
      for (const sample of joystickCases) {
        const sampleStart = logs.length;
        const destination = {
          x: stickCenter.x + sample.x * activeRadius * cssScaleX,
          y: stickCenter.y + sample.y * activeRadius * cssScaleY,
        };
        await dragTouch(page, stickCenter, destination, sample.name === 'reproduction-0.395' || sample.name === 'diagonal-response' ? 520 : 180);
        const drag = await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=drag', line => {
          const match = line.match(/normalized=\(([-\d.]+), ([-\d.]+)\)/);
          return Boolean(match && Math.abs(Number(match[1]) - Math.max(-1, Math.min(1, sample.x))) < 0.015
            && Math.abs(Number(match[2]) - Math.max(-1, Math.min(1, sample.y))) < 0.015);
        }, sampleStart, 5000);
        const vectorMatch = drag.match(/filtered_input=\(([-\d.]+), ([-\d.]+)\) filtered_strength=([\d.]+)/);
        const rawMatch = drag.match(/raw_strength=([\d.]+)/);
        assert(vectorMatch && rawMatch, `${profile.name}/${sample.name}: raw and circularly filtered vectors were observed: ${drag}`);
        const expectedRaw = Math.min(1, Math.hypot(sample.x, sample.y));
        const actualRaw = Number(rawMatch[1]);
        const expectedFiltered = expectedRaw <= 0.18 ? 0 : (expectedRaw - 0.18) / 0.82;
        const filtered = { x: Number(vectorMatch[1]), y: Number(vectorMatch[2]), magnitude: Number(vectorMatch[3]) };
        assert(Math.abs(actualRaw - expectedRaw) < 0.02, `${profile.name}/${sample.name}: raw input magnitude ${actualRaw} matches geometry-relative ${expectedRaw}`);
        assert(Math.abs(filtered.magnitude - expectedFiltered) < 0.025, `${profile.name}/${sample.name}: one circular 0.18 deadzone yields expected strength ${expectedFiltered}: ${drag}`);
        if (sample.name === 'above-circular-deadzone') assert(filtered.magnitude > 0.01, `${profile.name}: displacement above 0.18 exits the deadzone: ${drag}`);
        if (sample.name === 'at-circular-deadzone') assert(filtered.magnitude < 0.01, `${profile.name}: displacement at 0.18 remains neutral: ${drag}`);
        if (sample.name === 'subaxis-diagonal-over-deadzone') {
          assert(filtered.magnitude > 0 && Math.abs(filtered.x) > 0 && Math.abs(filtered.y) > 0,
            `${profile.name}: valid diagonal is retained when both component magnitudes are below 0.18: ${drag}`);
        }
        if (sample.name === 'reproduction-0.395') {
          assert(Math.abs(filtered.x - 0.2622) < 0.025 && Math.abs(filtered.y) < 0.02,
            `${profile.name}: 0.395 reproduction yields proportional filtered input near 0.2622: ${drag}`);
        }
        if (sample.name === 'left' || sample.name === 'right') assert(Math.sign(filtered.x) === Math.sign(sample.x), `${profile.name}: horizontal ${sample.name} direction is preserved: ${drag}`);
        if (sample.name === 'forward' || sample.name === 'back') assert(Math.sign(filtered.y) === Math.sign(sample.y), `${profile.name}: Input.get_vector y polarity is preserved for ${sample.name}: ${drag}`);
        if (['left', 'right', 'forward', 'back'].includes(sample.name)) {
          const actualMove = await waitLogMatching(logs, '[M01_PLAYER_MOVE]', line => {
            const input = line.match(/input=\(([-\d.]+), ([-\d.]+)\)/);
            return input && Math.abs(Number(input[1]) - filtered.x) < 0.015 && Math.abs(Number(input[2]) - filtered.y) < 0.015;
          }, sampleStart, 5000);
          const velocity = actualMove.match(/velocity=\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)/);
          const right = actualMove.match(/view_right=\(([-\d.]+), ([-\d.]+)\)/);
          const forward = actualMove.match(/view_forward=\(([-\d.]+), ([-\d.]+)\)/);
          assert(velocity && right && forward, `${profile.name}/${sample.name}: real velocity and camera basis are recorded: ${actualMove}`);
          const vx = Number(velocity[1]), vz = Number(velocity[3]);
          const directionalDot = sample.name === 'left' || sample.name === 'right'
            ? vx * Number(right[1]) + vz * Number(right[2])
            : vx * Number(forward[1]) + vz * Number(forward[2]);
          const expectedSign = sample.name === 'left' ? -1 : sample.name === 'right' ? 1
            : sample.name === 'forward' ? 1 : -1;
          assert(Math.sign(directionalDot) === expectedSign,
            `${profile.name}: ${sample.name} joystick drag moves along the expected camera-relative world axis (dot=${directionalDot}): ${actualMove}`);
        }
        if (sample.name === 'maximum-clamped') assert(Math.abs(actualRaw - 1) < 0.02 && Math.abs(filtered.magnitude - 1) < 0.02, `${profile.name}: maximum stick displacement clamps to unit magnitude: ${drag}`);
        if (sample.name === 'reproduction-0.395' || sample.name === 'diagonal-response') {
          const matchingMove = await waitLogMatching(logs, '[M01_PLAYER_MOVE]', line => {
            const input = line.match(/input=\(([-\d.]+), ([-\d.]+)\)/);
            return input && Math.abs(Number(input[1]) - filtered.x) < 0.015 && Math.abs(Number(input[2]) - filtered.y) < 0.015;
          }, sampleStart, 5000);
          const speedMatch = matchingMove.match(/velocity=\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)/);
          assert(speedMatch, `${profile.name}/${sample.name}: player velocity is logged during applied input: ${matchingMove}`);
          const actualSpeed = Math.hypot(Number(speedMatch[1]), Number(speedMatch[3]));
          const expectedSpeed = filtered.magnitude * 2.6;
          assert(Math.abs(actualSpeed - expectedSpeed) < 0.20, `${profile.name}/${sample.name}: walking speed is proportional to filtered vector (${actualSpeed} vs ${expectedSpeed} m/s): ${matchingMove}`);
        }
        await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=release', line => line.includes('normalized=(0.0, 0.0)'), sampleStart, 5000);
        joystickResults.push({ name: sample.name, expectedRaw, observedRaw: actualRaw, expectedFiltered, observedFiltered: filtered, log: drag });
      }
      const interruptStart = logs.length;
      const browserCancelEvents = await cancelTouch(page, stickCenter, {
        x: stickCenter.x + activeRadius * 0.42 * cssScaleX,
        y: stickCenter.y - activeRadius * 0.18 * cssScaleY,
      });
      const interruptDrag = await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=drag', line => line.includes('id=21'), interruptStart, 5000);
      const browserCancel = browserCancelEvents.find(event => event.type === 'touchcancel');
      assert(interruptDrag && interruptDrag.includes('id=21') && /raw_strength=0\.[2-9]/.test(interruptDrag),
        `${profile.name}: the canceled finger first drives a real nonzero joystick drag: ${interruptDrag}`);
      assert(browserCancel && browserCancel.isTrusted && browserCancel.changedTouches > 0,
        `${profile.name}: Chromium delivered a trusted DOM touchcancel for the active finger: ${JSON.stringify(browserCancelEvents)}`);
      const interrupted = await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=', line =>
        line.includes('id=21') && (line.includes('phase=cancel') || line.includes('phase=release')), interruptStart, 5000);
      assert(interrupted && interrupted.includes('normalized=(0.0, 0.0)') && interrupted.includes('input_strength=0.0'),
        `${profile.name}: browser touchcancel reaches the game and clears analog actions (Web may normalize cancel to release): ${interrupted}`);
      const cancelTimeMatch = interrupted.match(/monotonic_us=(\d+)/);
      assert(cancelTimeMatch, `${profile.name}: canceled joystick event has monotonic timing: ${interrupted}`);
      const cancelTimeUs = Number(cancelTimeMatch[1]);
      const stoppedAfterCancel = await waitLogMatching(logs, '[M01_PLAYER_MOVE]', line => {
        const moveTime = line.match(/monotonic_us=(\d+)/);
        return line.includes('input=(0.0, 0.0)') && moveTime && Number(moveTime[1]) > cancelTimeUs;
      }, interruptStart, 5000);
      assert(stoppedAfterCancel, `${profile.name}: gameplay input returns to neutral after the canceled drag: ${stoppedAfterCancel}`);
      const dualStart = logs.length;
      const lookCenter = { x: bounds.x + bounds.width * 0.72, y: bounds.y + bounds.height * 0.46 };
      const stickTarget = { x: stickCenter.x + activeRadius * 0.45 * cssScaleX, y: stickCenter.y };
      const lookTarget = { x: lookCenter.x + 36, y: lookCenter.y + 14 };
      await simultaneousTouch(page,
        [{ x: stickCenter.x, y: stickCenter.y, id: 11 }, { x: lookCenter.x, y: lookCenter.y, id: 12 }],
        [{ x: stickTarget.x, y: stickTarget.y, id: 11 }, { x: lookTarget.x, y: lookTarget.y, id: 12 }], 420);
      const dualStick = await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=drag', line => line.includes('id=11'), dualStart, 5000);
      const dualLook = await waitLogMatching(logs, '[M01_TOUCH_LOOK] phase=drag', line => line.includes('id=12'), dualStart, 5000);
      const dualPlayerLook = await waitLogMatching(logs, '[M01_PLAYER_LOOK]', line => line.includes('delta='), dualStart, 5000);
      const dualPlayerMove = await waitLogMatching(logs, '[M01_PLAYER_MOVE]', line => line.includes('input=') && !line.includes('input=(0.0, 0.0)'), dualStart, 5000);
      assert(dualStick && dualLook && dualPlayerLook && dualPlayerMove,
        `${profile.name}: independently assigned simultaneous movement and look fingers reach real controller paths`);
      await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=release', line => line.includes('id=11'), dualStart, 5000);
      await waitLogMatching(logs, '[M01_TOUCH_LOOK] phase=release', line => line.includes('id=12'), dualStart, 5000);
      const stopped = await waitLogMatching(logs, '[M01_PLAYER_MOVE] phase=stopped', line => line.includes('strength=0.00000'), dualStart, 5000);
      const stoppedVelocity = stopped.match(/velocity=\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)/);
      assert(stoppedVelocity && Math.hypot(Number(stoppedVelocity[1]), Number(stoppedVelocity[3])) < 0.06,
        `${profile.name}: actual movement returns to a stable near-zero velocity after release: ${stopped}`);
      const stoppedLogIndex = logs.indexOf(stopped);
      await sleep(300);
      assert(!logs.slice(stoppedLogIndex + 1).some(line => line.includes('[M01_PLAYER_MOVE]')),
        `${profile.name}: player position telemetry remains stable after the stopped transition`);
      captures.push(await capture(page, profileDir, '05-touch-stick-real-movement'));
      if (profile.name === 'portrait-390x844') {
        for (const rotated of [
          { width: 844, height: 390, name: 'landscape' },
          { width: 390, height: 844, name: 'portrait-restored' },
        ]) {
          const resizeStart = logs.length;
          await page.setViewportSize({ width: rotated.width, height: rotated.height });
          const reflow = await waitLog(logs, '[M01_TOUCH_REFLOW]', resizeStart, 8000);
          assert(matchesViewport(reflow, rotated.width, rotated.height), `${profile.name}: rotation reflows virtual controls: ${reflow}`);
          const hudReflow = await waitLog(logs, '[M01_HUD_REFLOW]', resizeStart, 8000);
          assert(matchesViewport(hudReflow, rotated.width, rotated.height), `${profile.name}: rotation reflows HUD: ${hudReflow}`);
          for (const control of ['StickBase', 'StickKnob', 'Btn_interact', 'Btn_attack', 'Btn_jump', 'Btn_run']) {
            const targetLine = await waitLog(logs, `[M01_TOUCH_TARGET] name=${control}`, resizeStart, 5000);
            verifyInBounds(`${profile.name}: ${control} after ${rotated.name}`, parseRect(targetLine), rotated.width, rotated.height);
          }
          const objectiveLine = await waitLog(logs, '[M01_HUD_TARGET] name=ObjectivePanel', resizeStart, 5000);
          verifyInBounds(`${profile.name}: ObjectivePanel after ${rotated.name}`, parseRect(objectiveLine), rotated.width, rotated.height);
        }
        captures.push(await capture(page, profileDir, '05-touch-controls-after-rotation-restored'));
      }

      // The movement/stop qualification legitimately moves Marcus around the room. Walk him back
      // toward the authored phone with the visible stick before testing USE; do not teleport or inject
      // gameplay state. Coordinates are the Interact_Phone transform in game/scenes/ashfield.tscn.
      const phoneWorld = { x: -13.6, z: 7.7 };
      const phoneApproach = [];
      for (let step = 0; step < 4; step++) {
        const currentFocus = stateLine(logs, '[M01_PLAYER_FOCUS]');
        if (currentFocus.includes('target=Interact_Phone')) break;
        const movementLine = [...logs].reverse().find(line =>
          line.includes('[M01_PLAYER_MOVE]') && line.includes('view_right='));
        assert(movementLine, `${profile.name}: live player position and camera basis are available for physical recentering`);
        const position = parseTuple(movementLine, 'position');
        const right = parseTuple(movementLine, 'view_right');
        const forward = parseTuple(movementLine, 'view_forward');
        const dx = phoneWorld.x - position[0];
        const dz = phoneWorld.z - position[2];
        const distance = Math.hypot(dx, dz);
        assert(distance > 0.01, `${profile.name}: phone approach has a measurable world-space direction`);
        const rawMagnitude = 0.55;
        const stickX = (dx * right[0] + dz * right[1]) / distance * rawMagnitude;
        const stickY = -(dx * forward[0] + dz * forward[1]) / distance * rawMagnitude;
        const moveMeters = Math.max(0.18, distance - 0.62);
        const filteredMagnitude = (rawMagnitude - 0.18) / 0.82;
        const holdMs = Math.max(180, Math.min(1200, Math.ceil(moveMeters / (filteredMagnitude * 2.6) * 1000)));
        const approachStart = logs.length;
        await dragTouch(page, stickCenter, {
          x: stickCenter.x + stickX * activeRadius * cssScaleX,
          y: stickCenter.y + stickY * activeRadius * cssScaleY,
        }, holdMs);
        await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=release', line => line.includes('id=1'), approachStart, 5000);
        await waitLogMatching(logs, '[M01_PLAYER_MOVE] phase=stopped', line => line.includes('strength=0.00000'), approachStart, 5000);
        await sleep(120);
        phoneApproach.push({ step, start: position, distance, input: { x: stickX, y: stickY }, holdMs,
          focus: stateLine(logs, '[M01_PLAYER_FOCUS]') });
      }
      const phoneFocus = stateLine(logs, '[M01_PLAYER_FOCUS]');
      assert(phoneFocus.includes('target=Interact_Phone'),
        `${profile.name}: real joystick walk returns Marcus to the phone before touch USE: ${JSON.stringify(phoneApproach)}; ${phoneFocus}`);

      // This is real game input: touch the exported USE button, which dispatches interact through InputMap.
      const use = parsed.find(target => target.name === 'Btn_interact');
      const phoneInteractBefore = logs.filter(line => line.includes('[M01_PLAYER_INTERACT]') && line.includes('target=Interact_Phone')).length;
      const phonePressStart = logs.length;
      const touchPrompt = await waitLogMatching(logs, '[M01_HUD_PROMPT]', line => line.includes('text=USE'), 0, 5000);
      assert(touchPrompt.includes('text=USE'), `${profile.name}: real touch browser presents the matching USE interaction hint: ${touchPrompt}`);
      const usePoint = { x: use.css.x + use.css.width / 2, y: use.css.y + use.css.height / 2 };
      const modalCancelStart = logs.length;
      await interactWhileStickHeld(page, stickCenter, {
        x: stickCenter.x + activeRadius * 0.55 * cssScaleX,
        y: stickCenter.y,
      }, usePoint);
      const phoneInput = await waitLog(logs, '[M01_PLAYER_INTERACT]', phonePressStart, 8000);
      const canceledStickOnModal = await waitLogMatching(logs, '[M01_TOUCH_STICK] phase=modal-cancel',
        line => line.includes('id=41') && line.includes('input_strength=0.0'), modalCancelStart, 5000);
      assert(canceledStickOnModal,
        `${profile.name}: opening the real phone dialogue cancels an already-active joystick and releases movement: ${canceledStickOnModal}`);
      const phoneInteractAfter = logs.filter(line => line.includes('[M01_PLAYER_INTERACT]') && line.includes('target=Interact_Phone')).length;
      assert(phoneInput.includes('target=Interact_Phone') && phoneInteractAfter === phoneInteractBefore + 1,
        `${profile.name}: touch USE activates focused phone exactly once; count=${phoneInteractAfter - phoneInteractBefore}; ${phoneInput}`);
      await waitLog(logs, '[M01_UI_PRESENT]', phonePressStart, 8000);
      captures.push(await capture(page, profileDir, '06-phone-first-dialogue-line'));

      // Advance authored phone dialogue only with independent touches until the real choices appear.
      let choicePresentation = '';
      const advanceIntervalsUs = [];
      let previousTapTimestamp = null;
      let compatibilityEventsCoalesced = 0;
      for (let step = 0; step < 10; step++) {
        choicePresentation = stateLine(logs, '[M01_UI_PRESENT]', phonePressStart);
        if (choicePresentation && parseChoiceIds(choicePresentation).length) break;
        const beforeCount = logs.filter(line => line.includes('[M01_UI_TAP] status=advanced')).length;
        const beforePresentations = logs.filter(line => line.includes('[M01_UI_PRESENT]')).length;
        const tapStart = logs.length;
        await tap(page, profile, bounds.x + bounds.width * 0.5, bounds.y + bounds.height - 42);
        const accepted = await waitLog(logs, '[M01_UI_TAP] status=advanced', tapStart, 5000);
        const afterCount = logs.filter(line => line.includes('[M01_UI_TAP] status=advanced')).length;
        const afterPresentations = logs.filter(line => line.includes('[M01_UI_PRESENT]')).length;
        assert(afterCount === beforeCount + 1 && afterPresentations === beforePresentations + 1,
          `${profile.name}: one dialogue touch advances exactly one authored line`);
        assert(accepted.includes('before=') && accepted.includes('after='), `${profile.name}: tap produced a visible line transition: ${accepted}`);
        const timestamp = Number(accepted.match(/monotonic_us=(\d+)/)?.[1]);
        if (Number.isFinite(timestamp) && previousTapTimestamp !== null) advanceIntervalsUs.push(timestamp - previousTapTimestamp);
        if (Number.isFinite(timestamp)) previousTapTimestamp = timestamp;
        compatibilityEventsCoalesced += logs.slice(tapStart).filter(line => line.includes('status=compatibility-event-coalesced')).length;
        await sleep(step === 0 ? 125 : 320);
        if (step === 1) captures.push(await capture(page, profileDir, '07-phone-dialogue-after-fast-separate-taps'));
      }
      choicePresentation = stateLine(logs, '[M01_UI_PRESENT]', phonePressStart);
      const choiceIds = parseChoiceIds(choicePresentation);
      assert(choiceIds.includes('phone_ask_route') && choiceIds.length === 3, `${profile.name}: authored three-choice phone dialog is visible: ${choicePresentation}`);
      assert(advanceIntervalsUs.length >= 2 && advanceIntervalsUs.every(interval => interval > 0),
        `${profile.name}: independent dialogue taps have increasing measured timestamps: ${JSON.stringify(advanceIntervalsUs)}`);
      const occupancy = await waitLog(logs, '[M01_UI_OCCUPANCY]', phonePressStart, 5000);
      assert(occupancy.includes('hud_visible=[]') && occupancy.includes('touch_visible=false'),
        `${profile.name}: modal dialogue hides HUD and virtual controls: ${occupancy}`);
      captures.push(await capture(page, profileDir, '08-phone-decision-screen'));
      const modalStickStart = logs.length;
      await dragTouch(page, stickCenter, {
        x: stickCenter.x + activeRadius * 0.5 * cssScaleX,
        y: stickCenter.y,
      }, 260);
      const modalMotion = await waitLogMatching(logs, '[M01_PLAYER_MODAL]', line =>
        line.includes('strength=0.00000') && line.includes('move_input=(0.0, 0.0)'), modalStickStart, 5000);
      await sleep(300);
      const modalMovement = logs.slice(modalStickStart).filter(line =>
        line.includes('[M01_PLAYER_MOVE]') && /input=\((?!0\.0, 0\.0)[-\d., ]+\)/.test(line));
      assert(modalMotion && modalMovement.length === 0,
        `${profile.name}: a real attempted drag over the hidden controls produces no modal gameplay movement: ${modalMotion} nonzero=${JSON.stringify(modalMovement)}`);
      captures.push(await capture(page, profileDir, '08-choice-modal-blocks-movement'));

      const guardedBefore = logs.filter(line => line.includes('[M01_UI_GUARD]') && line.includes('background_tap_ignored=1')).length;
      const selectedBefore = logs.filter(line => line.includes('[M01_UI_CHOICE]')).length;
      const backgroundTapStart = logs.length;
      await tap(page, profile, bounds.x + 18, bounds.y + bounds.height - 22);
      await waitLogMatching(logs, '[M01_UI_GUARD]', line => line.includes('background_tap_ignored=1'), backgroundTapStart, 5000);
      const guardedAfter = logs.filter(line => line.includes('[M01_UI_GUARD]') && line.includes('background_tap_ignored=1')).length;
      const selectedAfter = logs.filter(line => line.includes('[M01_UI_CHOICE]')).length;
      assert(guardedAfter > guardedBefore && selectedAfter === selectedBefore,
        `${profile.name}: modal background tap was ignored and left the choice unresolved`);
      captures.push(await capture(page, profileDir, '08-choice-background-tap-still-open'));

      const targetLine = await waitLog(logs, '[M01_UI_CHOICE_TARGET] id=phone_ask_route', 0, 5000);
      const targetRect = parseRect(targetLine);
      const choicePoint = toCssPoint(targetRect, metadata.canvas);
      assert(choicePoint.width >= 44 && choicePoint.height >= 44, `${profile.name}: choice hit target is at least 44 CSS px: ${JSON.stringify(choicePoint)}`);
      const choiceTapStart = logs.length;
      await tap(page, profile, choicePoint.x, choicePoint.y);
      const selection = await waitLog(logs, '[M01_UI_CHOICE] monotonic_us=', choiceTapStart, 5000);
      assert(selection.includes('selected=phone_ask_route'), `${profile.name}: actual phone choice selected: ${selection}`);
      const selectedCount = logs.filter(line => line.includes('[M01_UI_CHOICE]')).length;
      assert(selectedCount === selectedBefore + 1, `${profile.name}: exactly one option was selected`);
      await waitLog(logs, '[M01_UI_PRESENT]', logs.lastIndexOf(selection), 5000).catch(() => {});
      captures.push(await capture(page, profileDir, '09-choice-selected-followup'));
      profileResults.push({ profile, metadata, hudPanels: hudGeometry, touchTargets: parsed, checks: [
        'HUD geometry, touch-target bounds/minimum size, rotation and restoration',
        `real Playwright touch joystick tests across 12 geometry-relative inputs: ${JSON.stringify(joystickResults.map(result => ({ name: result.name, raw: result.observedRaw, filtered: result.observedFiltered })))}`,
        'simultaneous movement/look, modal joystick cancellation, actual movement stop and stabilization verified',
        'real touch USE activated phone once',
        'distinct touch events advanced one dialogue line per tap with ordered timestamps',
        `compatibility-event duplicates coalesced during capture=${compatibilityEventsCoalesced}`,
        'modal background tap preserved choices; real option button selected once',
      ], captures });
    } else {
      // Desktop pointer path: same authored phone flow with actual keyboard and pointer input.
      const phoneInteractBefore = logs.filter(line => line.includes('[M01_PLAYER_INTERACT]') && line.includes('target=Interact_Phone')).length;
      const phonePressStart = logs.length;
      const desktopPrompt = await waitLogMatching(logs, '[M01_HUD_PROMPT]', line => line.includes('text=[E]'), 0, 5000);
      assert(desktopPrompt.includes('text=[E]'), 'desktop browser presents the matching keyboard interaction hint');
      await page.keyboard.press('e');
      await waitLog(logs, '[M01_PLAYER_INTERACT]', phonePressStart, 8000);
      assert(logs.filter(line => line.includes('[M01_PLAYER_INTERACT]') && line.includes('target=Interact_Phone')).length === phoneInteractBefore + 1,
        'desktop E key uses the focused phone interaction exactly once');
      await waitLog(logs, '[M01_UI_PRESENT]', phonePressStart, 8000);
      captures.push(await capture(page, profileDir, '05-phone-first-dialogue-line'));
      for (let step = 0; step < 14; step++) {
        const present = stateLine(logs, '[M01_UI_PRESENT]', phonePressStart);
        if (present && parseChoiceIds(present).length) break;
        const before = logs.filter(line => line.includes('[M01_UI_TAP] status=advanced')).length;
        const beforePresentations = logs.filter(line => line.includes('[M01_UI_PRESENT]')).length;
        const tapStart = logs.length;
        await tap(page, profile, bounds.x + bounds.width * 0.5, bounds.y + bounds.height - 42);
        await waitLog(logs, '[M01_UI_TAP] status=advanced', tapStart, 5000);
        assert(logs.filter(line => line.includes('[M01_UI_TAP] status=advanced')).length === before + 1
          && logs.filter(line => line.includes('[M01_UI_PRESENT]')).length === beforePresentations + 1,
          'desktop pointer advances exactly one dialogue line');
        await sleep(150);
      }
      const presentation = stateLine(logs, '[M01_UI_PRESENT]', phonePressStart);
      assert(parseChoiceIds(presentation).length === 3, `desktop phone choice UI is visible: ${presentation}`);
      captures.push(await capture(page, profileDir, '06-phone-decision-screen'));
      const guardedBefore = logs.filter(line => line.includes('[M01_UI_GUARD]') && line.includes('background_tap_ignored=1')).length;
      const backgroundTapStart = logs.length;
      await tap(page, profile, bounds.x + bounds.width * 0.5, bounds.y + bounds.height * 0.55);
      await waitLogMatching(logs, '[M01_UI_GUARD]', line => line.includes('background_tap_ignored=1'), backgroundTapStart, 5000);
      assert(logs.filter(line => line.includes('[M01_UI_GUARD]') && line.includes('background_tap_ignored=1')).length === guardedBefore + 1,
        'desktop pointer on modal background did not dismiss the choice');
      captures.push(await capture(page, profileDir, '07-choice-background-tap-still-open'));
      const targetLine = await waitLog(logs, '[M01_UI_CHOICE_TARGET] id=phone_ask_route', 0, 5000);
      const point = toCssPoint(parseRect(targetLine), metadata.canvas);
      const choiceTapStart = logs.length;
      await tap(page, profile, point.x, point.y);
      const selection = await waitLog(logs, '[M01_UI_CHOICE] monotonic_us=', choiceTapStart, 5000);
      assert(selection.includes('selected=phone_ask_route'), `desktop button selected phone_ask_route: ${selection}`);
      captures.push(await capture(page, profileDir, '08-choice-selected-followup'));
      profileResults.push({ profile, metadata, hudPanels: hudGeometry, checks: [
        'HUD geometry and focused E interaction', 'distinct pointer taps advanced one dialogue line each',
        'modal background pointer could not dismiss choice; button selected phone_ask_route',
      ], captures });
    }

    await fs.writeFile(path.join(profileDir, 'browser-state.json'), `${JSON.stringify({ profile, metadata, captures, checks: profileResults.at(-1).checks, hudPanels: profileResults.at(-1).hudPanels, touchTargets: profileResults.at(-1).touchTargets || [], relevantGameLogs: logs.filter(line => /\[M01_UI_|\[M01_PLAYER_|\[M01_TOUCH_|\[M01_HUD_/.test(line)) }, null, 2)}\n`);
    await fs.writeFile(path.join(profileDir, 'browser-console.json'), `${JSON.stringify(logs, null, 2)}\n`);
    await context.close();
  }
} finally {
  await browser.close();
}
await fs.writeFile(path.join(outputDir, 'browser-errors.json'), `${JSON.stringify(errors, null, 2)}\n`);
await fs.writeFile(path.join(outputDir, 'capture-summary.json'), `${JSON.stringify({
  classification: 'official Godot Web export + real Playwright touch/pointer UI interaction; automated screenshots require human visual inspection; not physical iPhone acceptance, full M01 playthrough, or eight-minute gameplay',
  profiles: profileResults.map(result => ({ name: result.profile.name, viewport: result.metadata.viewport, canvas: result.metadata.canvas, webgl: result.metadata.webgl, checks: result.checks, captures: result.captures, hudPanels: result.hudPanels, touchTargets: result.touchTargets || [] })),
  errorCount: errors.length,
}, null, 2)}\n`);
if (errors.length) throw new Error(`Browser capture recorded ${errors.length} runtime/request error(s); inspect browser-errors.json`);
console.log('M01_BROWSER_INTERACTION_RESULT PASS profiles=6 real_mobile_touch=5 desktop_pointer=1; visual_review=REQUIRED');
