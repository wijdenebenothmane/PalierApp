// Runs Palier on this computer: database, API and web app. `node tools/start.mjs`, then Ctrl+C to stop.
import { execSync, spawn } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createKeys } from './keys.mjs';

const root = resolve(fileURLToPath(new URL('..', import.meta.url)));
const at = (...p) => join(root, ...p);
const URL_ = 'http://localhost:5180';
const run = (command, cwd) => execSync(command, { cwd, stdio: 'inherit' });
const open = (port) => new Promise((done) => {
  const socket = connect(port, '127.0.0.1', () => { socket.destroy(); done(true); }).on('error', () => done(false));
});
const children = [];
const stop = () => { children.forEach((c) => c.kill()); process.exit(); };
process.on('SIGINT', stop);

if (await open(5180)) {
  console.log(`Port 5180 is already in use: Palier may be running at ${URL_}`);
  process.exit(1);
}
const local = at('src/Palier.Api/appsettings.Local.json');
if (!existsSync(local)) {
  const k = createKeys();
  writeFileSync(local, JSON.stringify({ Push: { PublicKey: k.pushPublic, PrivateKey: k.pushPrivate, Subject: 'https://localhost' }, Jobs: { Key: 'local-job-key' } }, null, 2));
}
if (!existsSync(at('tools/devdb/node_modules'))) run('npm install --no-audit --no-fund', at('tools/devdb'));
if (!existsSync(at('app/build/web/main.dart.js')) || process.argv.includes('--build')) {
  run('flutter build web --release --no-wasm-dry-run --no-web-resources-cdn', at('app'));
}

if (!(await open(5433))) {
  children.push(spawn(process.execPath, ['devdb.mjs'], { cwd: at('tools/devdb'), stdio: 'ignore' }));
  for (let i = 0; i < 120 && !(await open(5433)); i++) await new Promise((r) => setTimeout(r, 500));
}
const api = spawn('dotnet', ['run', '--no-launch-profile', '--project', at('src/Palier.Api')], {
  cwd: root, stdio: 'inherit',
  env: { ...process.env, ASPNETCORE_ENVIRONMENT: 'Development', ASPNETCORE_URLS: URL_, ASPNETCORE_WEBROOT: at('app/build/web') },
});
api.on('exit', stop);
children.push(api);
for (let i = 0; i < 240 && !(await open(5180)); i++) await new Promise((r) => setTimeout(r, 500));
console.log(`\nPalier is running: ${URL_}\n`);
