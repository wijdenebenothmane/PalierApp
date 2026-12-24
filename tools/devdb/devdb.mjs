// Local PostgreSQL for development: `npm start`, then Ctrl+C to stop.
// Data lives in .pgdata at the root of the repo; delete that folder to start from scratch.
import EmbeddedPostgres from 'embedded-postgres';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const databaseDir = fileURLToPath(new URL('../../.pgdata', import.meta.url));
const pg = new EmbeddedPostgres({
  databaseDir,
  user: 'postgres',
  password: 'palier-dev',
  port: 5433,
  persistent: true,
  // UTF-8 whatever the Windows code page, and reachable from this computer only.
  initdbFlags: ['--encoding=UTF8', '--locale=C'],
  postgresFlags: ['-c', 'listen_addresses=127.0.0.1'],
  onLog: () => {},
});

const fresh = !existsSync(`${databaseDir}/PG_VERSION`);
if (fresh) await pg.initialise();
await pg.start();
if (fresh) await pg.createDatabase('palier').catch(() => {}); // the API may have created it first
console.log('PostgreSQL ready on 127.0.0.1:5433, database "palier"');

const stop = async () => { await pg.stop(); process.exit(0); };
process.on('SIGINT', stop);
process.on('SIGTERM', stop);
setInterval(() => {}, 1 << 30);
