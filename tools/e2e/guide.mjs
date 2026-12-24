// The 3D guide and the GIFs in real Chrome, with animations on, signed in as the demo account (tools/e2e/demo.mjs makes it):
// node tools/e2e/guide.mjs [folder for screenshots]
import assert from 'node:assert/strict';
import { existsSync, mkdirSync } from 'node:fs';
import puppeteer from 'puppeteer-core';

const APP = process.env.APP_URL ?? 'http://localhost:5180';
const out = process.argv[2];
if (out) mkdirSync(out, { recursive: true });
const executablePath = [process.env.CHROME, 'C:/Program Files/Google/Chrome/Application/chrome.exe', '/usr/bin/google-chrome'].find((p) => p && existsSync(p));

const browser = await puppeteer.launch({ executablePath, headless: true, args: ['--lang=en', '--enable-unsafe-swiftshader'] });
const page = await browser.newPage();
const errors = new Set(), gifs = new Set();
page.on('console', (m) => m.type() === 'error' && errors.add(m.text()));
page.on('pageerror', (e) => errors.add(e.stack ?? String(e)));
page.on('request', (r) => r.url().endsWith('.gif') && gifs.add(r.url().split('/').pop()));
await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });

const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const read = () => page.evaluate(() => {
  const host = document.querySelector('flt-semantics-host');
  return `${host?.innerText ?? ''}\n${[...(host?.querySelectorAll('[aria-label]') ?? [])].map((e) => e.getAttribute('aria-label')).join('\n')}`.replaceAll('\u00A0', ' ');
});
async function fail(message) {
  if (out) await page.screenshot({ path: `${out}/guide-failed.png` });
  throw new Error(`${message}\nScreen reads: ${(await read()).slice(0, 1200)}`);
}
async function sees(text, yes = true) {
  for (let i = 0; i < 40; i++) {
    if ((await read()).includes(text) === yes) return;
    await wait(150);
  }
  await fail(`${yes ? 'Not on' : 'Still on'} screen: ${text}`);
}
const find = (label) => page.evaluate((label) => {
  const name = (e) => (e.getAttribute('aria-label') || e.innerText || '').trim();
  const all = [...document.querySelectorAll('flt-semantics-host [aria-label], flt-semantics-host [role=button], flt-semantics-host [role=img], flt-semantics-host [flt-tappable]')];
  const found = all.find((e) => name(e) === label) ?? all.find((e) => name(e).startsWith(label));
  const r = found?.getBoundingClientRect();
  return r && { x: r.x + r.width / 2, y: r.y + r.height / 2, left: r.x, top: r.y, width: r.width, height: r.height };
}, label);
async function tap(label) {
  for (let i = 0; i < 30; i++) {
    const at = await find(label);
    if (at && at.y > 0 && at.y < 844) {
      await page.mouse.click(at.x, at.y);
      return wait(350);
    }
    if (at) {
      await page.mouse.move(195, 400);
      await page.mouse.wheel({ deltaY: Math.max(-500, Math.min(500, at.y - 420)) });
    }
    await wait(200);
  }
  await fail(`No button "${label}"`);
}
const picture = async (a) => Buffer.from(await page.screenshot({ clip: { x: a.left, y: a.top, width: a.width, height: a.height } })).toString('base64');
const shot = (name) => out && page.screenshot({ path: `${out}/guide-${name}.png` });
let passed = 0;
const step = async (name, run) => { await run(); passed++; console.log(`  ok    ${name}`); };

try {
  await page.goto(`${APP}/exercises`, { waitUntil: 'networkidle0' });
  await page.waitForSelector('flt-semantics-placeholder', { timeout: 30000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await wait(700);
  const inputs = await page.$$('input');
  for (const [i, text] of ['demo-en@example.com', 'demo-palier-1'].entries()) {
    await inputs[i].focus();
    await wait(200);
    await page.keyboard.type(text);
  }
  await page.keyboard.press('Enter');
  await sees('Today');
  await tap('Exercises');
  await sees('Yours');

  await step('GIFs play, and only those near the screen are loaded', async () => {
    await wait(1200);
    const row = await find('How to do it: Lat pulldown');
    const seen = new Set();
    for (let i = 0; i < 6; i++) { seen.add(await picture(row)); await wait(230); }
    assert.ok(seen.size >= 3, `the GIF shows ${seen.size} different pictures`);
    assert.ok(gifs.size >= 5 && gifs.size < 30, `${gifs.size} GIFs loaded: ${[...gifs]}`);
    await shot('list');
  });

  await step('touching a GIF opens the 3D guide', async () => {
    await tap('How to do it: Squat');
    await sees('Getting set');
    await sees('Sit down between your heels');
    await sees('The bar is loaded with your next weight');
  });

  let scene;
  await step('the mannequin moves', async () => {
    await wait(600);
    scene = await find('Squat shown in 3D');
    assert.ok(scene, 'no scene');
    const seen = new Set();
    for (let i = 0; i < 5; i++) { seen.add(await picture(scene)); await wait(250); }
    assert.ok(seen.size >= 4, `${seen.size} different pictures`);
    await shot('good');
  });

  await step('it stays smooth', async () => {
    const before = await page.metrics();
    const frames = await page.evaluate(() => new Promise((done) => {
      let n = 0;
      const start = performance.now();
      const next = () => { n++; performance.now() - start < 3000 ? requestAnimationFrame(next) : done(n); };
      requestAnimationFrame(next);
    }));
    const after = await page.metrics(), script = (after.ScriptDuration - before.ScriptDuration) * 1000 / frames;
    console.log(`        ${(frames / 3).toFixed(0)} frames a second without a graphics card, ${script.toFixed(1)} ms of code per frame`);
    // Without a graphics card this includes the drawing itself; the scene alone takes 3 to 4 ms.
    assert.ok(script < 25, `${script} ms per frame`);
  });

  await step('pausing stops it, dragging turns it', async () => {
    await tap('Pause');
    await wait(400);
    const still = await picture(scene);
    await wait(500);
    assert.equal(await picture(scene), still, 'it moves while paused');
    await page.mouse.move(scene.x - 80, scene.y);
    await page.mouse.down();
    for (let i = 1; i <= 8; i++) await page.mouse.move(scene.x - 80 + i * 20, scene.y - i * 3);
    await page.mouse.up();
    await wait(300);
    assert.notEqual(await picture(scene), still, 'dragging does nothing');
    await shot('turned');
    await tap('Turn around');
    await wait(900);
    await shot('turned-again');
  });

  await step('each mistake is shown and explained', async () => {
    await tap('Play');
    for (const [button, title, fix] of [['Mistake 1', 'Knees falling inward', 'Push the knees out'], ['Mistake 2', 'Rounding the back', 'Lift the chest'], ['Mistake 3', 'Heels lifting', 'Keep the whole foot']]) {
      await tap(button);
      await sees(title);
      await sees(fix);
      await sees('Getting set', false);
      await wait(1500);
      await shot(button.toLowerCase().replace(' ', '-'));
    }
    await tap('Good form');
    await sees('Getting set');
  });

  await step('the guide leads to the page of the exercise, which has it too', async () => {
    await tap('Your progress on this exercise');
    await sees('Settings for this exercise');
    await sees('How to do it');
    await shot('exercise-page');
  });

  if (errors.size) throw new Error('The browser reported errors');
  console.log(`\n${passed} passed, no browser errors`);
} catch (e) {
  console.error(e.message, errors.size ? `\nBrowser errors:\n${[...errors].join('\n')}` : '');
  process.exitCode = 1;
} finally {
  await browser.close();
}
