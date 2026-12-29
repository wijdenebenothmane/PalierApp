// Photographs every picture of every movement, drawn by the app itself in Chrome. Called by make_pictures.py.
// node film.mjs <folder of the built page> <out folder> <slug,slug,...> <file for the face> [man|woman]
import { createReadStream, existsSync } from 'node:fs';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { extname, join } from 'node:path';

const puppeteer = createRequire(new URL('../e2e/', import.meta.url))('puppeteer-core');
const [root, out, list, face, look] = process.argv.slice(2), who = look ? `${look}:` : '', slugs = list.split(','), across = 4, down = 3, tile = 160, count = Number(process.env.FRAMES ?? 36);
const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json' };
const server = createServer((q, a) => {
  const file = join(root, decodeURIComponent(q.url.split('?')[0]).replace(/\/$/, '/index.html'));
  if (!existsSync(file)) return a.writeHead(404).end();
  a.writeHead(200, { 'Content-Type': types[extname(file)] ?? 'application/octet-stream' });
  createReadStream(file).pipe(a);
}).listen(0);
await new Promise((done) => server.once('listening', done));

// A browser without a screen does not wait for the graphics chip. Reading a point back does, so that no picture is skipped.
function waitForGraphics() {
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
}

const chrome = ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', '/usr/bin/google-chrome', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'].find(existsSync);
const browser = await (puppeteer.default ?? puppeteer).launch({ executablePath: chrome, headless: true, args: ['--enable-gpu', '--ignore-gpu-blocklist'] });
try {
  for (let first = 0; first < slugs.length; first += across * down) {
    const page = await browser.newPage();
    page.on('pageerror', (e) => console.error(String(e)));
    await page.setViewport({ width: across * tile, height: down * tile, deviceScaleFactor: count === 1 ? 3 : 2 });
    await page.evaluateOnNewDocument(waitForGraphics);
    await page.goto(`http://localhost:${server.address().port}/#${who}film:${slugs.slice(first, first + across * down)}`);
    await page.waitForFunction(() => window.ready, { timeout: 60000 });
    for (let f = 0; f < count; f++) {
      await page.evaluate((n) => { window.frame(n); return new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(() => requestAnimationFrame(done)))); }, f);
      await page.screenshot({ path: join(out, `${first / (across * down)}.${String(f).padStart(2, '0')}.png`) });
    }
    await page.close();
  }
  // The face to choose this figure by, 160 pixels wide.
  const page = await browser.newPage(), side = 264;
  await page.setViewport({ width: 400, height: 400, deviceScaleFactor: 160 / side });
  await page.evaluateOnNewDocument(waitForGraphics);
  await page.goto(`http://localhost:${server.address().port}/#${who}barbell-curl:0:22::4.2:head`);
  await page.waitForFunction(() => window.ready, { timeout: 60000 });
  await new Promise((done) => setTimeout(done, 1500));
  await page.screenshot({ path: face, type: 'webp', quality: 88, clip: { x: 62, y: 8, width: side, height: side } });
} finally {
  await browser.close();
  server.close();
}
