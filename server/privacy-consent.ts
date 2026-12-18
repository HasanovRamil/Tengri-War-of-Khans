// Sign-up needs the box «Qaydaları oxudum və qəbul edirəm»: the app sends the version of the privacy rules
// (shared/privacy.json) and the server keeps when and which version the player accepted. An account made before
// the rules (or before a newer version) tells the app so on sign-in and in /api/me; /api/me/consent records the
// new acceptance and survives a restart. /privacy shows the same text the game shows.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';

const PORT = 3995;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-privacy-'));
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1' },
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
const V = privacy.version;

try {
  await waitHealthy();
  check(V >= 1, `the rules have a version (${V})`);
  for (const [lang, t] of Object.entries(privacy.texts)) check(t.sections.length === 10 && t.title !== '', `${lang}: a title and 10 sections`);

  // without the box (an old app, or a hand-made request) no code is mailed and no account is made
  const none = await raw('POST', '/api/auth/register', undefined, { username: 'Qaydasiz', email: 'qaydasiz@example.com', password: 'parol123' });
  check(none.status === 400 && String(none.json.error).includes('qaydaları qəbul edin') && !none.json.devCode, 'sign-up without consent is refused');
  const old = await raw('POST', '/api/auth/register', undefined, { username: 'Qaydasiz', email: 'qaydasiz@example.com', password: 'parol123', consentVersion: V - 1 });
  check(old.status === 400, 'sign-up with an older version of the rules is refused');
  // the field checks still answer first, so the player fixes the form before the box
  const bad = await raw('POST', '/api/auth/register', undefined, { username: 'a b', email: 'x@example.com', password: 'parol123' });
  check(String(bad.json.error).includes('İstifadəçi adı'), 'a bad username is still reported first');

  // with the box: the account keeps when and which version was accepted
  const before = Date.now();
  const st = await call('POST', '/api/auth/register', undefined, { username: 'Razi', email: 'razi@example.com', password: 'parol123', consentVersion: V });
  const s = await call('POST', '/api/auth/register/verify', undefined, { email: 'razi@example.com', code: st.devCode });
  check(s.user.consentVersion === V && s.user.privacyVersion === V && s.user.consentAt >= before, 'the new account carries consentVersion and consentAt');
  const me = await call('GET', '/api/me', s.token);
  check(me.consentVersion === V && me.privacyVersion === V, '/api/me reports the accepted version');
  const login = await call('POST', '/api/auth/login', undefined, { login: 'razi', password: 'parol123' });
  check(login.user.consentVersion === V, 'sign-in reports the accepted version');

  // an account from before the rules: the server forgets nothing else, the app asks again
  const st2 = await call('POST', '/api/auth/register', undefined, { username: 'Kohne', email: 'kohne@example.com', password: 'parol123', consentVersion: V });
  const k = await call('POST', '/api/auth/register/verify', undefined, { email: 'kohne@example.com', code: st2.devCode });
  await sleep(1500);
  let exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  const file = path.join(dir, 'users.json');
  const list = JSON.parse(fs.readFileSync(file, 'utf8')) as { id: string; consentAt?: number; consentVersion?: number }[];
  const saved = list.find((u) => u.id === s.user.id);
  check(saved?.consentVersion === V && typeof saved.consentAt === 'number', 'the consent is written to users.json');
  for (const u of list) if (u.id === k.user.id) { delete u.consentAt; delete u.consentVersion; }
  fs.writeFileSync(file, JSON.stringify(list));
  srv = startServer();
  await waitHealthy();
  const kl = await call('POST', '/api/auth/login', undefined, { login: 'kohne', password: 'parol123' });
  check(kl.user.consentVersion === 0 && kl.user.consentAt === null && kl.user.privacyVersion === V, 'an old account signs in with consentVersion 0');
  const wrong = await raw('POST', '/api/me/consent', kl.token, { version: V + 1 });
  check(wrong.status === 400, 'consent to a version that does not exist is refused');
  const noAuth = await raw('POST', '/api/me/consent', undefined, { version: V });
  check(noAuth.status === 401, 'consent needs a sign-in');
  const ok = await call('POST', '/api/me/consent', kl.token, { version: V });
  check(ok.consentVersion === V && ok.consentAt > 0, 'accepting again records the version');
  check((await call('GET', '/api/me', kl.token)).consentVersion === V, '/api/me sees the new consent');

  // it stays after a restart
  await sleep(1500);
  exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  srv = startServer();
  await waitHealthy();
  check((await call('POST', '/api/auth/login', undefined, { login: 'kohne', password: 'parol123' })).user.consentVersion === V, 'the new consent survives a restart');

  // the public page shows the same text as the game, in every language, with the contact address
  const html = await (await fetch(base + '/privacy')).text();
  for (const t of Object.values(privacy.texts)) check(html.includes(t.sections[9].title.replace(/&/g, '&amp;')), `/privacy shows «${t.sections[9].title}»`);
  check(html.includes(privacy.email) && html.includes('GeoLite2') && html.includes('delete-account'), '/privacy has the contact, the GeoLite2 credit and the deletion link');
  check(!html.includes('**'), '/privacy turns **bold** into HTML');
  console.log('PRIVACY CONSENT OK');
} catch (e) {
  console.error('PRIVACY CONSENT FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
