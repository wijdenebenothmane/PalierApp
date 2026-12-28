// The 3D guide and the small pictures in real Chrome, with animations on, signed in as the demo account (tools/e2e/demo.mjs makes it):
// node tools/e2e/guide.mjs [folder for screenshots]
// With SOFTWARE=1 the browser has no graphics chip: the guide must fall back to the simpler mannequin, or at least keep working.
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import puppeteer from 'puppeteer-core';
import { must } from './client.mjs';

const APP = process.env.APP_URL ?? 'http://localhost:5180';
const email = 'demo-en@example.com', password = 'demo-palier-1';
// A run that failed half way may have left its figure in the account.
await must('DELETE', '/api/me/figure', undefined, (await must('POST', '/api/auth/login', { email, password })).accessToken);

const out = process.argv[2];
if (out) mkdirSync(out, { recursive: true });
const executablePath = [process.env.CHROME, 'C:/Program Files/Google/Chrome/Application/chrome.exe', '/usr/bin/google-chrome'].find((p) => p && existsSync(p));

const software = !!process.env.SOFTWARE;
const browser = await puppeteer.launch({ executablePath, headless: true, args: ['--lang=en', ...(software ? ['--disable-gpu', '--enable-unsafe-swiftshader'] : ['--enable-gpu', '--ignore-gpu-blocklist'])] });
let page = await browser.newPage();
// Without a screen the browser does not wait for the graphics chip; reading a point back makes it, as a screen would.
if (!software) {
  await page.evaluateOnNewDocument(() => {
    const seen = new Set(), point = new Uint8Array(4);
    for (const Canvas of [HTMLCanvasElement, OffscreenCanvas]) {
      const get = Canvas.prototype.getContext;
      Canvas.prototype.getContext = function (kind, ...rest) {
        const gl = get.call(this, kind, ...rest);
        if (gl && /webgl/.test(kind)) seen.add(gl);
        return gl;
      };
    }
    requestAnimationFrame(function wait() {
      for (const gl of seen) {
        const from = gl.getParameter(gl.READ_FRAMEBUFFER_BINDING);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
        gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, point);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, from);
      }
      requestAnimationFrame(wait);
    });
  });
}
// The small pictures asked for, by who is on them.
const errors = new Set(), pictures = { man: new Set(), woman: new Set(), anatomy: new Set(), anime: new Set() };
const forget = () => Object.values(pictures).forEach((p) => p.clear());
const counted = () => Object.entries(pictures).map(([who, p]) => `${p.size} ${who}`).join(', ');
const asPhone = async (page) => {
  page.on('console', (m) => m.type() === 'error' && errors.add(m.text()));
  page.on('pageerror', (e) => errors.add(e.stack ?? String(e)));
  await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  return page;
};
await asPhone(page);
page.on('request', (r) => {
  const [, who, name] = /moves\/(?:(man|woman|anime)\/)?([a-z-]+\.webp)$/.exec(r.url()) ?? [];
  if (name) pictures[who ?? 'anatomy'].add(name);
});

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
// How much of a part of the screen has the warm colour of skin: the figure of the anatomy is grey, the others are not. And how much is
// green, as the figure is that this test brings.
const looks = async (a) => page.evaluate(async (data) => {
  const image = new Image();
  image.src = `data:image/png;base64,${data}`;
  await image.decode();
  const canvas = new OffscreenCanvas(image.width, image.height), pen = canvas.getContext('2d');
  pen.drawImage(image, 0, 0);
  const { data: p } = pen.getImageData(0, 0, image.width, image.height);
  let warm = 0, green = 0;
  for (let i = 0; i < p.length; i += 4) {
    if (p[i] > 110 && p[i] - p[i + 2] > 45 && p[i + 1] > p[i] * 0.55 && p[i + 1] < p[i] * 0.85) warm++; // not the red or yellow plates
    if (p[i + 1] > p[i] + 50 && p[i + 1] > p[i + 2] + 50) green++;
  }
  return { warm: warm / (p.length / 4), green: green / (p.length / 4) };
}, await picture({ ...a, top: a.top + 60, height: a.height - 60 })); // without the faces to choose from
const shot = (name) => out && page.screenshot({ path: `${out}/guide-${name}.png` });
let passed = 0;
const step = async (name, run) => { await run(); passed++; console.log(`  ok    ${name}`); };
// Starts the app, or starts it again, at one of its pages.
const open = async (path) => {
  await page.goto(`${APP}${path}`, { waitUntil: 'networkidle0' });
  await page.waitForSelector('flt-semantics-placeholder', { timeout: 30000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await wait(900);
};
const signIn = async () => {
  await open('/exercises');
  const inputs = await page.$$('input');
  for (const [i, text] of [email, password].entries()) {
    await inputs[i].focus();
    await wait(200);
    await page.keyboard.type(text);
  }
  await page.keyboard.press('Enter');
  await sees('Today');
};

try {
  await signIn();
  await tap('Exercises');
  await sees('Yours');

  await step('the small pictures play, and only those near the screen are loaded', async () => {
    await wait(1200);
    const row = await find('How to do it: Lat pulldown');
    const seen = new Set();
    for (let i = 0; i < 6; i++) { seen.add(await picture(row)); await wait(230); }
    assert.ok(seen.size >= 3, `the picture shows ${seen.size} different moments`);
    assert.ok(pictures.man.size >= 5 && pictures.man.size < 30 && pictures.anatomy.size + pictures.woman.size + pictures.anime.size === 0, `pictures loaded: ${counted()}`);
    await shot('list');
  });

  await step('touching a picture opens the 3D guide', async () => {
    await tap('How to do it: Squat');
    await sees('Getting set');
    await sees('Sit down between your heels');
    await sees('The bar is loaded with your next weight');
  });

  let scene;
  await step('the 3D view opens', async () => {
    const start = Date.now();
    while ((await read()).includes('Loading the 3D view')) {
      if (Date.now() - start > 90000) await fail('The 3D view never opens');
      await wait(200);
    }
    console.log(`        after ${((Date.now() - start) / 1000).toFixed(1)} s, the first time in this browser`);
  });

  await step('the figure moves', async () => {
    await wait(600);
    scene = await find('Squat shown in 3D');
    assert.ok(scene, 'no scene');
    const seen = new Set();
    for (let i = 0; i < 5; i++) { seen.add(await picture(scene)); await wait(250); }
    assert.ok(seen.size >= 4, `${seen.size} different pictures`);
    await shot('good');
  });

  if (!software) {
    await step('the woman, the grey figure and the anime fighter take over, and the man comes back', async () => {
      const becomes = async (who, is) => {
        let look;
        for (let i = 0; i < 150; i++) {
          if (is(look = await looks(scene))) return look;
          await wait(200);
        }
        await fail(`${who} is not on stage: ${JSON.stringify(look)}`);
      };
      const skin = (l) => l.warm > 0.004, none = (l) => l.warm < 0.001;
      await becomes('Man', skin);
      for (const [who, is] of [['Anatomy', none], ['Woman', skin], ['Anatomy', none], ['Anime', (l) => l.warm > 0.03], ['Anatomy', none], ['Man', skin]]) {
        const start = Date.now();
        await tap(who);
        const { warm } = await becomes(who, is);
        console.log(`        ${who} after ${((Date.now() - start) / 1000).toFixed(1)} s, ${(warm * 100).toFixed(1)}% of the scene is skin`);
        await wait(700);
        await shot(who.toLowerCase());
        const seen = new Set();
        for (let i = 0; i < 5; i++) { seen.add(await picture(scene)); await wait(250); }
        assert.ok(seen.size >= 4, `${who}: ${seen.size} different pictures`);
        assert.ok(pictures[who.toLowerCase()].size >= 1, `the small pictures behind the guide did not change: ${counted()}`);
      }
    });
  }

  await step('it stays smooth', async () => {
    const before = await page.metrics();
    const frames = await page.evaluate(() => new Promise((done) => {
      let n = 0;
      const start = performance.now();
      const next = () => { n++; performance.now() - start < 3000 ? requestAnimationFrame(next) : done(n); };
      requestAnimationFrame(next);
    }));
    const after = await page.metrics(), script = (after.ScriptDuration - before.ScriptDuration) * 1000 / frames;
    console.log(`        ${(frames / 3).toFixed(0)} frames a second ${software ? 'without a graphics chip' : 'on the graphics chip'}, ${script.toFixed(1)} ms of code per frame`);
    assert.ok(frames / 3 > (software ? 8 : 30), `${frames / 3} frames a second`);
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

  await step('who shows the exercises, chosen in the profile, is still there after a restart', async () => {
    for (const who of ['Woman', 'Man']) {
      await open('/profile');
      await tap(who);
      await shot(`profile-${who.toLowerCase()}`);
      forget();
      await open('/exercises');
      await sees('Yours');
      await wait(1200);
      const others = Object.entries(pictures).filter(([name, p]) => name !== who.toLowerCase() && p.size);
      assert.ok(pictures[who.toLowerCase()].size >= 5 && !others.length, counted());
      await shot(`list-${who.toLowerCase()}`);
    }
  });

  if (!software) {
    await step("a figure of one's own comes from a file, follows its owner to another device, and leaves both", async () => {
      // What tools/mannequin/own_figure.py writes. This one is Azren, but in the colours of his map of muscles, mostly green.
      const from = (name) => readFileSync(new URL(`../../app/assets/figure/anime/${name}`, import.meta.url));
      const files = { 'figure.bin': from('figure.bin'), 'colour.webp': from('muscles.webp'), 'skin.webp': from('skin.webp'), 'muscles.webp': from('muscles.webp') };
      const text = Buffer.from(JSON.stringify({ name: 'Test fighter', credits: { author: 'Somebody', license: 'CC-BY-4.0' }, files: Object.fromEntries(Object.entries(files).map(([k, v]) => [k, v.length])) }));
      const size = Buffer.alloc(4);
      size.writeUInt32LE(text.length);
      const folder = mkdtempSync(join(tmpdir(), 'palier-')), good = join(folder, 'fighter.palier'), bad = join(folder, 'holiday.palier');
      const choose = async (path) => {
        // Clear of the edge, where messages appear.
        await page.mouse.move(195, 400);
        for (let i = 0; i < 20 && !((await find('Your own figure'))?.y < 700); i++) {
          await page.mouse.wheel({ deltaY: 200 });
          await wait(250);
        }
        const [chooser] = await Promise.all([page.waitForFileChooser({ timeout: 15000 }), tap('Your own figure')]);
        await chooser.accept([path]);
      };
      const own = (l) => l.green > 0.02 && l.warm < 0.01, azren = (l) => l.warm > 0.03 && l.green < 0.01;
      const inGuide = async (is, what) => {
        await open('/exercises');
        await sees('Yours');
        await tap('How to do it: Squat');
        await sees('Getting set');
        let look;
        for (let i = 0; i < 200; i++) {
          const at = await find('Squat shown in 3D');
          if (at && !(await read()).includes('Loading the 3D view') && is(look = await looks(at))) return look;
          await wait(200);
        }
        await fail(`${what}: ${JSON.stringify(look)}`);
      };
      try {
        writeFileSync(good, Buffer.concat([Buffer.from('PLOF'), size, text, ...Object.values(files)]));
        writeFileSync(bad, from('colour.webp'));
        await open('/profile');
        await choose(bad);
        await sees('This is not a .palier figure');
        await sees('This is not a .palier figure', false);
        await choose(good);
        await sees('Test fighter, by Somebody, CC-BY-4.0');
        await shot('profile-own');
        const look = await inGuide(own, 'The own figure is not on stage');
        console.log(`        ${(look.green * 100).toFixed(1)}% of the scene has its colours`);
        await wait(700);
        await shot('own');
        // On another device, signing in is enough.
        const first = page, elsewhere = await browser.createBrowserContext();
        page = await asPhone(await elsewhere.newPage());
        try {
          await signIn();
          await inGuide(own, 'The own figure has not come along');
          await open('/profile');
          await sees('Test fighter, by Somebody, CC-BY-4.0');
          await tap('Remove');
          await sees('Remove your figure?');
          await tap('Remove');
          await sees('Test fighter', false);
          await inGuide(azren, 'Azren is not back');
        } finally {
          await elsewhere.close();
          page = first;
        }
        await inGuide(azren, 'Removed on the other device, but still on stage here');
        await open('/profile');
        await tap('Man');
      } finally {
        rmSync(folder, { recursive: true, force: true });
      }
    });
  }

  if (errors.size) throw new Error('The browser reported errors');
  console.log(`\n${passed} passed, no browser errors`);
} catch (e) {
  console.error(e.message, errors.size ? `\nBrowser errors:\n${[...errors].join('\n')}` : '');
  process.exitCode = 1;
} finally {
  await browser.close();
}
