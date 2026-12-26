// What keeps the server light under a crowd must not weaken it: password tries sent all at once still meet the lock,
// and a player's draft is saved without making everybody else download the game again.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 3994;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-busy-'));
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'admin@example.com' },
  stdio: 'inherit',
});
let srv = startServer();
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitHealthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
async function raw(method: string, p: string, token?: string, body?: unknown) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, json: await r.json() };
}
async function call(method: string, p: string, token?: string, body?: unknown) {
  const r = await raw(method, p, token, body);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${JSON.stringify(r.json)}`);
  return r.json;
}
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
const count = (rs: { status: number }[], status: number) => rs.filter((r) => r.status === status).length;

try {
  await waitHealthy();
  const signup = async (username: string, email: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const admin = await signup('Xaqan', 'admin@example.com');
  const a = await signup('Birinci', 'a@example.com');
  const b = await signup('Ikinci', 'b@example.com');
  for (const p of [a, b]) await call('POST', `/api/admin/users/${p.user.id}/premium`, admin.token, { premium: true });

  // the lock: 30 wrong passwords at the same moment are 8 tries, not 30
  const tries = await Promise.all(Array.from({ length: 30 }, () => raw('POST', '/api/auth/login', undefined, { login: 'birinci', password: 'yanlis' })));
  check(count(tries, 401) === 8 && count(tries, 429) === 22, `wrong passwords sent at once meet the lock (${count(tries, 401)} checked, ${count(tries, 429)} refused)`);
  check((await raw('POST', '/api/auth/login', undefined, { login: 'birinci', password: 'parol123' })).status === 429, 'and the account stays locked');
  const crowd = await Promise.all(Array.from({ length: 6 }, () => raw('POST', '/api/auth/login', undefined, { login: 'ikinci', password: 'parol123' })));
  check(count(crowd, 200) === 6 && crowd.every((r) => r.json.token === b.token), 'right passwords sent at once all sign in');

  // the same for a hidden room's password
  const hidden = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0, password: 'otaq1' });
  const doors = await Promise.all(Array.from({ length: 20 }, () => raw('POST', `/api/rooms/${hidden.id}/unlock`, b.token, { password: 'yanlis' })));
  check(count(doors, 403) === 8 && count(doors, 429) === 12, 'wrong room passwords sent at once meet the lock');
  check((await raw('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0, password: 'abc' })).status === 400, 'a room password that is too short is refused');

  // a draft is saved, and nobody downloads the game again because of it
  const g = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0 });
  await call('POST', '/api/games/join', b.token, { code: g.code, civId: 'rome' });
  await call('POST', `/api/games/${g.id}/start`, a.token);
  const s = await call('GET', `/api/games/${g.id}/state`, b.token);
  const draft = [{ kind: 'research', techId: 'test' }];
  await call('POST', `/api/games/${g.id}/orders/draft`, a.token, { round: s.view.round, orders: draft });
  check((await call('GET', `/api/games/${g.id}/state?rev=${s.rev}`, b.token)).unchanged === true, "a draft does not make the other player's app download the game");
  check(JSON.stringify((await call('GET', `/api/games/${g.id}/state`, a.token)).draftOrders) === JSON.stringify(draft), 'its own player gets it back');
  await sleep(1500);
  const exited = new Promise((r) => srv.once('exit', r));
  srv.kill('SIGKILL');
  await exited;
  srv = startServer();
  await waitHealthy();
  check(JSON.stringify((await call('GET', `/api/games/${g.id}/state`, a.token)).draftOrders) === JSON.stringify(draft), 'also after the server went down');
  await call('POST', `/api/games/${g.id}/orders`, a.token, { round: s.view.round, orders: [] });
  check((await call('GET', `/api/games/${g.id}/state?rev=${s.rev}`, b.token)).unchanged !== true, 'orders really sent are still announced');
  console.log('BUSY OK');
} catch (e) {
  console.error('BUSY FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
