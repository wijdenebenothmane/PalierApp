// Turns reminders on in a real Chrome and waits for the notification to arrive through Google's push service.
// node tools/e2e/push.mjs   (needs the internet; HEADED=1 shows the window)
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import puppeteer from 'puppeteer-core';
import { day, http, must } from './client.mjs';

const APP = process.env.APP_URL ?? 'http://localhost:5180';
const executablePath = [process.env.CHROME, 'C:/Program Files/Google/Chrome/Application/chrome.exe', '/usr/bin/google-chrome'].find((p) => p && existsSync(p));
const email = `push-${Date.now()}@example.com`, password = 'push-test-1';
// Reminders keep quiet at night, so this user lives where it is noon. (Etc/GMT+3 means three hours behind.)
const behind = new Date().getUTCHours() - 12;
const timeZone = behind === 0 ? 'Etc/UTC' : `Etc/GMT${behind > 0 ? '+' : ''}${behind}`;
const { accessToken: token } = await must('POST', '/api/auth/register', { email, password, displayName: 'Push', language: 'en', timeZone });
const [lat] = await must('GET', '/api/exercises?search=lat%20pulldown', undefined, token);
await must('PUT', `/api/workouts/${day(-15)}`, { exercises: [{ exerciseId: lat.id, sets: [{ weightKg: 60, reps: 10 }] }] }, token);
await must('PUT', `/api/workouts/${day(-1)}`, { exercises: [{ exerciseId: lat.id, sets: [{ weightKg: 60, reps: 11 }] }] }, token);

const browser = await puppeteer.launch({ executablePath, headless: process.env.HEADED !== '1', args: ['--window-size=420,900', '--no-first-run'] });
try {
  await browser.defaultBrowserContext().overridePermissions(APP, ['notifications']);
  const page = await browser.newPage();
  await page.goto(APP, { waitUntil: 'networkidle0' });
  const { publicKey } = await must('GET', '/api/push/key', undefined, token);
  const subscription = await page.evaluate(async (publicKey) => {
    await navigator.serviceWorker.register('push-sw.js');
    const registration = await navigator.serviceWorker.ready;
    const s = await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: publicKey });
    const { endpoint, keys } = s.toJSON();
    return { endpoint, ...keys };
  }, publicKey);
  await must('POST', '/api/push/subscribe', subscription, token);
  console.log('  ok    subscribed with', new URL(subscription.endpoint).host);

  const shown = async (match) => {
    for (let i = 0; i < 80; i++) {
      const found = await page.evaluate(async () => (await (await navigator.serviceWorker.ready).getNotifications()).map((n) => ({ title: n.title, body: n.body, url: n.data?.url })));
      const hit = found.find((n) => match(n));
      if (hit) return hit;
      await new Promise((r) => setTimeout(r, 250));
    }
    throw new Error('No notification arrived in 20 seconds');
  };
  const run = await http('POST', '/api/jobs/reminders', undefined, undefined, { 'X-Job-Key': process.env.JOB_KEY ?? 'local-job-key' });
  assert.equal(run.status, 200, JSON.stringify(run.data));
  assert.ok(run.data.usersNotified >= 1, JSON.stringify(run.data));
  const reminder = await shown((n) => n.title.includes('Lat pulldown'));
  assert.match(reminder.title, /62\.5 kg/);
  assert.equal(reminder.url, `/exercise/${lat.id}`);
  console.log(`  ok    received "${reminder.title}" / "${reminder.body}"`);

  await http('POST', '/api/jobs/reminders', undefined, undefined, { 'X-Job-Key': process.env.JOB_KEY ?? 'local-job-key' }).then((r) => assert.equal(r.data.usersNotified, 0));
  console.log('  ok    not sent twice the same day');
} finally {
  await browser.close();
}
