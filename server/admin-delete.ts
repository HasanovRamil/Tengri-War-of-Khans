// An admin deletes an account from the admin panel. The panel asks "Dəqiq silmək istəyirsən?" first and only
// then sends the account's id back as `confirm`; the server deletes nothing without it. Admins cannot be deleted,
// other people cannot do it, and the account is gone for good: its sign-in, its lobby seats, its friend links and
// invitations; in a running game its empire is played by the computer. The deletion survives a restart.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 3996;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-admin-delete-'));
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

try {
  await waitHealthy();
  const signup = async (username: string, email: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const admin = await signup('Xaqan', 'admin@example.com');
  const victim = await signup('Silinen', 'victim@example.com');
  const other = await signup('Qalan', 'other@example.com');
  for (const u of [victim, other]) await call('POST', `/api/admin/users/${u.user.id}/premium`, admin.token, { premium: true });
  const vid = victim.user.id;

  // the victim is a friend of "Qalan", hosts a waiting room Qalan sits in, invited Qalan to another room, and plays a running game with Qalan
  await call('POST', '/api/friends/request', victim.token, { name: 'qalan' });
  await call('POST', '/api/friends/accept', other.token, { id: vid });
  const lobby = await call('POST', '/api/games', victim.token, { civId: 'ottoman', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0 });
  await call('POST', '/api/games/join', other.token, { code: lobby.code, civId: 'mongols' });
  const invited = await call('POST', '/api/games', victim.token, { civId: 'persia', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0 });
  await call('POST', `/api/games/${invited.id}/invite`, victim.token, { friendId: other.user.id });
  const lone = await call('POST', '/api/games', victim.token, { civId: 'china', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0 });
  const running = await call('POST', '/api/games', victim.token, { civId: 'rome', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
  await call('POST', '/api/games/join', other.token, { code: running.code, civId: 'persia' });
  await call('POST', `/api/games/${running.id}/start`, victim.token);
  check((await call('GET', '/api/friends', other.token)).invites.some((iv: { gameId: string }) => iv.gameId === invited.id), 'Qalan has the invitation before');

  // a report from the lobby seat: Qalan reports the victim's name; the admin replaces it with an anonymous one
  check((await call('POST', '/api/report', other.token, { gameId: running.id, seat: 0, reason: 'name' })).ok === true, 'a report by game seat is filed');
  const reps = await call('GET', '/api/admin/reports', admin.token);
  check(reps.length === 1 && reps[0].targetId === vid && reps[0].status === 'open', 'the admin sees the open report');
  const renamed = await call('POST', `/api/admin/reports/${reps[0].id}`, admin.token, { action: 'rename' });
  check(/^Oyuncu\d{6}$/.test(renamed.name) && (await call('GET', `/api/admin/users/${vid}`, admin.token)).username === renamed.name, 'rename gives an anonymous name');
  check((await call('GET', '/api/admin/reports', admin.token))[0].status === 'done', 'the report is closed');
  await call('POST', `/api/admin/users/${vid}/username`, admin.token, { username: 'Silinen' }).catch(() => call('POST', '/api/me/username', victim.token, { username: 'Silinen' }));

  // the panel shows who it is about (name, username, e-mail) and that it is not an admin
  const card = await call('GET', `/api/admin/users/${vid}`, admin.token);
  check(card.username === 'Silinen' && card.email === 'victim@example.com' && card.admin === false, 'admin card names the account');

  // guards: nobody else, no deletion without the confirmation, never an admin
  check((await raw('POST', `/api/admin/users/${vid}/delete`, other.token, { confirm: vid })).status === 403, 'a player cannot delete accounts');
  check((await raw('POST', `/api/admin/users/${vid}/delete`, undefined, { confirm: vid })).status === 401, 'nobody signed out can delete accounts');
  check((await raw('POST', `/api/admin/users/${vid}/delete`, admin.token)).status === 400, 'no confirmation: nothing deleted');
  check((await raw('POST', `/api/admin/users/${vid}/delete`, admin.token, { confirm: other.user.id })).status === 400, 'confirmation for another account: nothing deleted');
  check((await call('GET', '/api/me', victim.token)).id === vid, 'the account still works after refused requests');
  const self = await raw('POST', `/api/admin/users/${admin.user.id}/delete`, admin.token, { confirm: admin.user.id });
  check(self.status === 400 && self.json.error === 'Admin hesabını silmək olmaz', 'an admin account cannot be deleted');
  check((await raw('POST', '/api/admin/users/nobody/delete', admin.token, { confirm: 'nobody' })).status === 404, 'unknown account: not found');

  // the real deletion
  await call('POST', `/api/admin/users/${vid}/delete`, admin.token, { confirm: vid });
  const checkGone = async (when: string) => {
    check((await raw('GET', '/api/me', victim.token)).status === 401, `${when}: the old sign-in no longer works`);
    check((await raw('POST', '/api/auth/login', undefined, { login: 'silinen', password: 'parol123' })).status === 401, `${when}: cannot sign in with the password`);
    check(!(await call('GET', '/api/admin/users', admin.token)).some((x: { id: string }) => x.id === vid), `${when}: gone from the admin list`);
    check((await raw('GET', `/api/admin/users/${vid}`, admin.token)).status === 404, `${when}: admin card is gone`);
    const fr = await call('GET', '/api/friends', other.token);
    check(!fr.friends.some((f: { id: string }) => f.id === vid), `${when}: gone from friend lists`);
    check(!fr.invites.some((iv: { gameId: string }) => iv.gameId === invited.id), `${when}: invitations from the account are gone`);
    const room = await call('GET', `/api/games/${lobby.id}`, other.token);
    check(room.seats.length === 1 && room.seats[0].isYou && room.seats[0].host, `${when}: left the waiting room, Qalan hosts it now`);
    check((await raw('GET', `/api/games/${lone.id}`, admin.token)).status === 404 && !fs.existsSync(path.join(dir, 'games', `${lone.id}.json`)), `${when}: a waiting room with nobody left is removed`);
    const g = await call('GET', `/api/admin/games/${running.id}`, admin.token);
    check(g.status === 'playing' && g.players.length === 3 && g.players.filter((p: { isAI: boolean }) => p.isAI).length === 2, `${when}: the running game goes on, the computer plays the empire`);
    const view = await call('GET', `/api/games/${running.id}`, other.token);
    check(view.seats.some((s: { name: string }) => s.name === 'Silinmiş oyunçu') && !view.seats.some((s: { name: string }) => s.name === 'Silinen'), `${when}: the running game shows "Silinmiş oyunçu"`);
  };
  await checkGone('right away');

  // it stays deleted after a restart (users.json and the game files were written)
  await sleep(1500);
  const exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  srv = startServer();
  await waitHealthy();
  await checkGone('after a restart');

  // the e-mail and the username are free again: someone can sign up with them as a brand-new account
  const again = await signup('Silinen', 'victim@example.com');
  check(again.user.id !== vid, 'the e-mail and username can make a new, separate account');
  console.log('ADMIN DELETE OK');
} catch (e) {
  console.error('ADMIN DELETE FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
