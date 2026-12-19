// A player stays signed in: the token the app saves keeps working for as long as the account lives, also after a
// server restart (an update). Only a real end of the sign-in answers 401 with signedOut (the app then forgets the
// token): a new password, the admin's "sign out everywhere", a deleted account. A wrong password is a 401 without
// signedOut, so the app keeps the saved sign-in.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 3995;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-signed-in-'));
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
async function restart() {
  const exited = new Promise((r) => srv.once('exit', r));
  srv.kill('SIGTERM');
  await exited;
  srv = startServer();
  await waitHealthy();
}

try {
  await waitHealthy();
  const signup = async (username: string, email: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const admin = await signup('Xaqan', 'admin@example.com');
  const me = await signup('Oyuncu', 'player@example.com');

  // the server restarts right after the sign-up (an update): the saved token still works
  await restart();
  check((await call('GET', '/api/me', me.token)).id === me.user.id, 'the sign-up token works after a server restart');
  const login = await call('POST', '/api/auth/login', undefined, { login: 'oyuncu', password: 'parol123' });
  check(login.token === me.token, 'signing in again gives the same token: other devices stay signed in');
  await restart();
  check((await call('GET', '/api/me', me.token)).id === me.user.id, 'and it still works after a second restart');

  // mistakes keep the sign-in
  const wrong = await raw('POST', '/api/auth/login', undefined, { login: 'oyuncu', password: 'yanlis' });
  check(wrong.status === 401 && !wrong.json.signedOut, 'a wrong password at sign-in does not tell the app to sign out');
  const wrongDelete = await raw('POST', '/api/me/delete', me.token, { password: 'yanlis' });
  check(wrongDelete.status === 401 && !wrongDelete.json.signedOut, 'a wrong password when deleting the account does not sign out');
  check((await call('GET', '/api/me', me.token)).id === me.user.id, 'the account still works after the mistakes');

  // a token the server does not know: the app is told to sign out
  const unknown = await raw('GET', '/api/me', 'no-such-token');
  check(unknown.status === 401 && unknown.json.signedOut === true, 'an unknown token is answered with signedOut');

  // a new password signs out every other device
  const st = await call('POST', '/api/auth/reset', undefined, { email: 'player@example.com' });
  const fresh = await call('POST', '/api/auth/reset/verify', undefined, { email: 'player@example.com', code: st.devCode, password: 'yeniparol1' });
  const old = await raw('GET', '/api/me', me.token);
  check(old.status === 401 && old.json.signedOut === true, 'after a new password the old token signs out (signedOut)');
  check((await call('GET', '/api/me', fresh.token)).id === me.user.id, 'the new token works');

  // the admin's "sign out everywhere"
  await call('POST', `/api/admin/users/${me.user.id}/logout`, admin.token);
  const kicked = await raw('GET', '/api/me', fresh.token);
  check(kicked.status === 401 && kicked.json.signedOut === true, "the admin's sign-out ends the sign-in (signedOut)");

  // a deleted account: its token signs out, also after a restart
  const again = await call('POST', '/api/auth/login', undefined, { login: 'player@example.com', password: 'yeniparol1' });
  await call('POST', '/api/me/delete', again.token, { password: 'yeniparol1' });
  const gone = await raw('GET', '/api/me', again.token);
  check(gone.status === 401 && gone.json.signedOut === true, 'a deleted account signs out (signedOut)');
  await sleep(1500);
  await restart();
  const goneLater = await raw('GET', '/api/me', again.token);
  check(goneLater.status === 401 && goneLater.json.signedOut === true, 'and stays signed out after a restart');
  check((await call('GET', '/api/me', admin.token)).id === admin.user.id, "other players' sign-ins are untouched");
  console.log('STAY SIGNED IN OK');
} catch (e) {
  console.error('STAY SIGNED IN FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
