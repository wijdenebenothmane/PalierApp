// Screenshots of every screen, signed in as the demo account, driving the real app through its accessibility tree.
// node tools/e2e/shots.mjs <output folder> [phone|desktop] [light|dark] [en|fr] [path,path...]
import { existsSync, mkdirSync } from 'node:fs';
import puppeteer from 'puppeteer-core';

const [out = 'shots', form = 'phone', scheme = 'light', language = 'en', only] = process.argv.slice(2);
const APP = process.env.APP_URL ?? 'http://localhost:5180';
const email = `demo-${language}@example.com`, password = 'demo-palier-1';
const executablePath = [
  process.env.CHROME,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find((p) => p && existsSync(p));
mkdirSync(out, { recursive: true });

const browser = await puppeteer.launch({ executablePath, headless: true, args: [`--lang=${language}`, '--enable-unsafe-swiftshader'] });
try {
  const page = await browser.newPage();
  const problems = new Set();
  page.on('console', (m) => m.type() === 'error' && problems.add(m.text()));
  page.on('pageerror', (e) => problems.add(String(e)));
  await page.setViewport(form === 'phone'
    ? { width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true }
    : { width: 1360, height: 860 });
  await page.emulateMediaFeatures([{ name: 'prefers-color-scheme', value: scheme }, { name: 'prefers-reduced-motion', value: 'reduce' }]);

  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const shot = async (name) => {
    await page.screenshot({ path: `${out}/${form}-${scheme}-${language}-${name}.png` });
    console.log('shot', name);
  };

  await page.goto(APP, { waitUntil: 'networkidle0' });
  await page.waitForSelector('flt-semantics-placeholder', { timeout: 30000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await wait(800);
  await shot('sign-in');
  const inputs = await page.$$('input');
  if (inputs.length < 2) throw new Error(`Sign-in fields not found (${inputs.length})`);
  await inputs[0].focus();
  await page.keyboard.type(email);
  await inputs[1].focus();
  await page.keyboard.type(password);
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => location.pathname === '/', { timeout: 15000 }).catch(async (e) => { await shot('stuck'); throw e; });
  await wait(2500);
  console.log('today reads:', JSON.stringify(await page.evaluate(() => document.body.innerText.slice(0, 300))));

  const call = async (path, options) => (await fetch(APP + path, options)).json();
  const { accessToken } = await call('/api/auth/login', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email, password }) });
  const board = await call('/api/board', { headers: { Authorization: `Bearer ${accessToken}` } });
  const all = ['/', '/exercises', '/exercise/first', '/journal', '/workout/last', '/progress', '/log', '/profile', '/profile/claude'];

  for (const wanted of only?.split(',') ?? all) {
    const path = wanted.replace('/exercise/first', `/exercise/${board.exercises[0].exerciseId}`).replace('/workout/last', `/workout/${board.lastWorkout.date}`);
    await page.goto(APP + path, { waitUntil: 'networkidle0' });
    await wait(1800);
    const name = wanted === '/' ? 'today' : wanted.slice(1).replaceAll('/', '-');
    await shot(name);
    // The page scrolls inside the canvas: use the wheel to see the rest.
    const { width, height } = page.viewport();
    await page.mouse.move(width * 0.6, height / 2);
    for (let i = 2; i <= 3 && !['/log', '/profile/claude'].includes(wanted); i++) {
      await page.mouse.wheel({ deltaY: height * 0.8 });
      await wait(500);
      await shot(`${name}-${i}`);
    }
  }
  if (problems.size) console.log('BROWSER ERRORS\n' + [...problems].join('\n'));
} finally {
  await browser.close();
}
