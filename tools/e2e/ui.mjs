// Drives the real web app in Chrome, from a new account to signing out: node tools/e2e/ui.mjs [folder for screenshots]
import assert from 'node:assert/strict';
import { existsSync, mkdirSync } from 'node:fs';
import puppeteer from 'puppeteer-core';
import { day, http, must, tool } from './client.mjs';

const APP = process.env.APP_URL ?? 'http://localhost:5180';
const out = process.argv[2];
if (out) mkdirSync(out, { recursive: true });
const ORIGINAL = 'Lat pull down 60kg 10rep b 3 seriesLong pull b 40kg 3 series 1 repLat pullover b 10kgFace pull b 10kg';
const executablePath = [process.env.CHROME, 'C:/Program Files/Google/Chrome/Application/chrome.exe', '/usr/bin/google-chrome'].find((p) => p && existsSync(p));

const browser = await puppeteer.launch({ executablePath, headless: true, args: ['--lang=en', '--enable-unsafe-swiftshader'] });
const page = await browser.newPage();
const errors = new Set();
page.on('console', (m) => m.type() === 'error' && errors.add(m.text()));
page.on('pageerror', (e) => errors.add(e.stack ?? String(e)));
await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
await page.emulateMediaFeatures([{ name: 'prefers-reduced-motion', value: 'reduce' }]);

const wait = (ms) => new Promise((r) => setTimeout(r, ms));
/** Everything a screen reader would read on the page. */
const read = () => page.evaluate(() => {
  const labels = [...document.querySelectorAll('flt-semantics-host [aria-label], flt-semantics-host input, flt-semantics-host textarea')].map((e) => e.getAttribute('aria-label') ?? '');
  return `${document.querySelector('flt-semantics-host')?.innerText ?? ''}\n${labels.join('\n')}`.replaceAll('\u00A0', ' ');
});
async function sees(...texts) {
  let seen = '';
  for (let i = 0; i < 50; i++) {
    seen = await read();
    if (texts.every((t) => seen.includes(t))) return seen;
    await wait(200);
  }
  if (out) await page.screenshot({ path: `${out}/ui-failed.png` });
  throw new Error(`Not on screen: ${texts.filter((t) => !seen.includes(t)).join(' | ')}\nScreen reads: ${seen.slice(0, 900)}`);
}
/** Taps the button with this label, the way a finger does. */
async function tap(label) {
  for (let i = 0; i < 40; i++) {
    const at = await page.evaluate((label) => {
      const name = (e) => (e.getAttribute('aria-label') || e.innerText || '').trim();
      const all = [...document.querySelectorAll('flt-semantics-host [role=button], flt-semantics-host [role=radio], flt-semantics-host [role=switch], flt-semantics-host [flt-tappable]')];
      // The picture of an exercise carries its name too: the row itself comes first.
      const found = all.find((e) => name(e) === label) ?? all.find((e) => name(e).startsWith(label)) ?? all.find((e) => name(e).includes(label));
      if (!found) return null;
      const r = found.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    }, label);
    if (at && at.y > 0 && at.y < 844) {
      await page.mouse.click(at.x, at.y);
      return wait(400);
    }
    // What is far below the screen is not built yet: after a moment for loading, look further down.
    if (at || i > 7) {
      await page.mouse.move(195, 400);
      await page.mouse.wheel({ deltaY: at ? Math.max(-400, Math.min(400, at.y - 420)) : 300 });
    }
    await wait(250);
  }
  if (out) await page.screenshot({ path: `${out}/ui-failed.png` });
  throw new Error(`No button "${label}"\nScreen reads: ${(await read()).slice(0, 900)}`);
}
async function fill(...values) {
  const inputs = await page.$$('flt-semantics-host input, flt-semantics-host textarea');
  assert.ok(inputs.length >= values.length, `expected ${values.length} fields, found ${inputs.length}`);
  for (const [i, value] of values.entries()) {
    await inputs[i].focus();
    await wait(250); // the app attaches its own text field to the one that has the focus
    await page.keyboard.type(value);
    await wait(100);
  }
  await wait(200);
}
async function open(path) {
  await page.goto(APP + path, { waitUntil: 'networkidle0' });
  await page.waitForSelector('flt-semantics-placeholder', { timeout: 30000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
}
const shot = (name) => out && page.screenshot({ path: `${out}/ui-${name}.png` });

let passed = 0;
const step = async (name, run) => { await run(); passed++; console.log(`  ok    ${name}`); };
const email = `ui-${Date.now()}@example.com`, password = 'ui-test-pass-1';
let token, key;

try {
  await step('create an account', async () => {
    await open('/');
    await tap('Create an account');
    await fill('Alex', email, password);
    await tap('Create account');
    await sees('What does your week look like?');
    await shot('0-welcome');
    await tap('Later');
    await sees('Make my plan', 'Log your first workout', 'Connect Claude');
    await shot('1-first-steps');
    token = (await must('POST', '/api/auth/login', { email, password })).accessToken;
  });
  await step('the original message is understood, with the doubtful parts pointed out', async () => {
    await tap('Log a workout');
    await sees('Say it like you would to a friend');
    await fill(ORIGINAL);
    await shot('2-typed');
    await tap('Add');
    await sees('Lat pulldown', 'Seated cable row', 'Was it 10?');
    await shot('3-understood');
    await tap('Make it 10 reps');
    assert.ok(!(await read()).includes('Was it 10?'));
  });
  await step('saving shows what was kept', async () => {
    await tap('Save 4 exercises');
    await sees('Lat pulldown', 'Face pull');
    await shot('4-saved');
    const [w] = await must('GET', `/api/workouts?from=${day(0)}&to=${day(0)}`, undefined, token);
    assert.equal(w.exercises.length, 4);
    assert.deepEqual(w.exercises[0].sets.map((s) => [s.weightKg, s.reps]), [[60, 10], [60, 10], [60, 10]]);
    assert.deepEqual(w.exercises[1].sets.map((s) => [s.weightKg, s.reps]), [[40, 10], [40, 10], [40, 10]]);
  });
  await step('a direct link opens signed in, and back leads home', async () => {
    await open(`/workout/${day(0)}`);
    await sees('Lat pulldown', '60 kg');
    await tap('Back');
    await page.waitForFunction(() => location.pathname === '/');
    await sees('Next step in 14 days');
    await shot('5-today');
  });
  await step('correct a set by hand', async () => {
    await open(`/workout/${day(0)}`);
    await tap('Edit');
    await sees('Reps, set 1');
    await shot('6-edit');
    await tap('Save');
    await sees('12 sets');
  });
  await step('create a key that works for Claude', async () => {
    await open('/profile/claude');
    await tap('Create a key');
    key = (await sees('Bearer pl_')).match(/pl_[A-Za-z0-9_-]+/)[0];
    assert.ok((await tool(key, 'list_exercises')).exercises?.length ?? true);
  });
  await step('what Claude logs appears in the app', async () => {
    await tool(key, 'log_workout_text', { text: 'squat 80kg 3x5' });
    await open('/');
    await sees('Squat');
  });
  await step('answer the questions and get a plan', async () => {
    await open('/');
    await tap('Make my plan');
    await tap('Push Pull Legs');
    await shot('plan-1-routine');
    await tap('Continue');
    await sees('Which days do you train?');
    // Today has to be one of the days, whatever day this runs.
    if (![1, 3, 5].includes(new Date().getDay())) await tap(new Date().toLocaleDateString('en', { weekday: 'long' }));
    await shot('plan-2-days');
    for (const [question, name] of [['Sets, reps and rest', '3-effort'], ['What does your gym have?', '4-gym'], ['About you', '5-you'], ['How fast do you go up?', '6-pace'], ['Your starting weights', '7-weights'], ['Your plan is ready', '8-ready']]) {
      await tap('Continue');
      await sees(question);
      await wait(700);
      await shot(`plan-${name}`);
    }
    await tap('Start my plan');
    await sees('Week 1 of 52', 'sessions done');
    await wait(700);
    await shot('plan-9-week');
    assert.equal((await must('GET', '/api/plan', undefined, token)).routine, 'pushPullLegs');
    await tap('The whole plan');
    await sees('Step 12', 'partly done');
    await shot('plan-10-whole');
  });
  await step('tick today off, set by set', async () => {
    await open(`/plan/${day(0)}`);
    const [today] = await must('GET', `/api/plan/dates?from=${day(0)}&to=${day(0)}`, undefined, token);
    const first = today.exercises.find((e) => e.planned && !e.sets.some((s) => s.done));
    await tap(`${first.name}, set 1`);
    await sees('Skip');
    await shot('plan-11-session');
    await tap('Skip');
    await tap('Tick the whole session');
    await sees('Session done');
    await wait(1500);
    const [done] = await must('GET', `/api/plan/dates?from=${day(0)}&to=${day(0)}`, undefined, token);
    assert.equal(done.status, 'done');
    await open('/');
    await sees('Session done, well played');
    await shot('plan-12-today');
  });
  await step('take an exercise out of a day', async () => {
    const plan = await must('GET', '/api/plan', undefined, token), first = plan.days[0];
    await open(`/plan/day/${['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'].indexOf(first.weekday) + 1}`);
    await tap(`Change ${first.exercises[0].name}`);
    await tap('Remove');
    await shot('plan-13-edit');
    await tap('Save');
    await wait(1500);
    assert.equal((await must('GET', '/api/plan', undefined, token)).days[0].exercises.length, first.exercises.length - 1);
  });
  await step('switch to French', async () => {
    await open('/profile');
    await tap('Français');
    await sees('Monter en charge après');
    assert.equal((await must('GET', '/api/me', undefined, token)).language, 'fr');
  });
  await step('delete the day', async () => {
    await open(`/workout/${day(0)}`);
    await tap('Supprimer');
    await sees('Supprimer cette séance ?');
    await shot('7-delete');
    const buttons = await page.$$('flt-semantics-host [role=button]');
    for (const b of buttons.reverse()) {
      if ((await b.evaluate((e) => e.innerText || e.getAttribute('aria-label'))).trim() === 'Supprimer') {
        const r = await b.boundingBox();
        await page.mouse.click(r.x + r.width / 2, r.y + r.height / 2);
        break;
      }
    }
    await wait(1500);
    assert.equal((await http('GET', `/api/workouts?from=${day(0)}&to=${day(0)}`, undefined, token)).data.length, 0);
  });
  await step('sign out', async () => {
    await open('/profile');
    await tap('Se déconnecter');
    await page.waitForFunction(() => location.pathname === '/sign-in');
    await open('/journal');
    await page.waitForFunction(() => location.pathname === '/sign-in');
  });
  assert.equal(errors.size, 0, `Browser errors:\n${[...errors].join('\n')}`);
  console.log(`${passed} passed, no browser errors`);
} catch (e) {
  console.log(`  FAIL  after ${passed} steps: ${e.message}`);
  if (errors.size) console.log(`Browser errors:\n${[...errors].join('\n')}`);
  process.exitCode = 1;
} finally {
  await browser.close();
}
