import { buildApp } from './app.ts';
import { config } from './config.ts';
import { openDb } from './db.ts';

const db = openDb(config.dbPath);
const app = buildApp(db, config);

try {
  await app.listen({ port: config.port, host: config.host });
} catch (err) {
  app.log.error(err);
  process.exit(1);
}
