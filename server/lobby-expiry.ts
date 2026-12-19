// A waiting room nobody starts closes by itself after an hour (here: a few seconds, LOBBY_MAX_SECONDS).
// Started games stay; the people who sat in the room are told why it is gone; invitations to it go away.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 3997;
const base = `http://127.0.0.1:${PORT}`;
const LIMIT_S = 4;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-lobby-'));
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'host@example.com', LOBBY_MAX_SECONDS: String(LIMIT_S) },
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

try {
  await waitHealthy();
  const signup = async (username: string, email: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const host = await signup('Xaqan', 'host@example.com');
  const guest = await signup('Qonaq', 'guest@example.com');
  const friend = await signup('Dostum', 'friend@example.com');
  for (const u of [host, guest, friend]) await call('POST', `/api/admin/users/${u.user.id}/premium`, host.token, { premium: true });
  await call('POST', '/api/friends/request', host.token, { name: 'dostum' });
  await call('POST', '/api/friends/accept', friend.token, { id: host.user.id });

  // room 1: waits and is never started
  const waiting = await call('POST', '/api/games', host.token, { civId: 'ottoman', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0, visibility: 'public' });
  await call('POST', '/api/games/join', guest.token, { code: waiting.code, civId: 'mongols' });
  await call('POST', `/api/games/${waiting.id}/invite`, host.token, { friendId: friend.user.id });
  const seen = await call('GET', `/api/games/${waiting.id}`, host.token);
  check(typeof seen.closesIn === 'number' && seen.closesIn > 0 && seen.closesIn <= LIMIT_S * 1000, 'waiting room says when it closes');
  check((await call('GET', '/api/friends', friend.token)).invites.some((iv: { gameId: string }) => iv.gameId === waiting.id), 'friend has the invitation');
  // room 2: started at once, so it must never be closed for waiting
  const started = await call('POST', '/api/games', host.token, { civId: 'china', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
  await call('POST', `/api/games/${started.id}/start`, host.token);
  check((await call('GET', `/api/games/${started.id}`, host.token)).closesIn === undefined, 'a started game has no closing time');

  await sleep(LIMIT_S * 1000 + 2500);

  const gone = await raw('GET', `/api/games/${waiting.id}`, host.token);
  check(gone.status === 410 && gone.json.closed === true && gone.json.error === 'Oyun {m} dəqiqə ərzində başlamadığı üçün bağlandı' && 'm' in gone.json.params, 'host is told the room closed and why');
  check((await raw('GET', `/api/games/${waiting.id}`, guest.token)).status === 410, 'guest is told too');
  check((await raw('GET', `/api/games/${waiting.id}`, friend.token)).status === 404, 'someone who never sat there just gets "not found"');
  check(!(await call('GET', '/api/games', host.token)).some((x: { id: string }) => x.id === waiting.id), 'closed room left the host\'s game list');
  check(!(await call('GET', '/api/games', guest.token)).some((x: { id: string }) => x.id === waiting.id), 'closed room left the guest\'s game list');
  check(!(await call('GET', '/api/lobby', friend.token)).some((x: { id: string }) => x.id === waiting.id), 'closed room left the open lobby');
  check(!(await call('GET', '/api/friends', friend.token)).invites.some((iv: { gameId: string }) => iv.gameId === waiting.id), 'invitation to the closed room is gone');
  check((await raw('POST', '/api/games/join', friend.token, { code: waiting.code, civId: 'persia' })).status >= 400, 'its code no longer joins');
  check(!fs.existsSync(path.join(dir, 'games', `${waiting.id}.json`)), 'closed room removed from disk');
  check((await call('GET', `/api/games/${started.id}`, host.token)).status === 'playing', 'the started game is still playing');

  // a room that runs out of time while the server is down closes when it starts again
  const late = await call('POST', '/api/games', host.token, { civId: 'persia', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0 });
  await sleep(1500); // its file is saved a moment after the change
  const exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  await sleep(LIMIT_S * 1000 + 500);
  srv = startServer();
  await waitHealthy();
  check(!(await call('GET', '/api/games', host.token)).some((x: { id: string }) => x.id === late.id), 'room that ran out while the server was down is closed on start');
  check((await call('GET', `/api/games/${started.id}`, host.token)).status === 'playing', 'the started game survives the restart');
  console.log('LOBBY EXPIRY OK');
} catch (e) {
  console.error('LOBBY EXPIRY FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
