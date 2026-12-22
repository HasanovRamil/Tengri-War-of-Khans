// The admin panel's private address (server/admin-path.ts): the panel and its analytics open only at ADMIN_PATH,
// /admin and /admin/analytics answer 404, the admin API still needs an admin account, the address is never printed,
// and without a valid ADMIN_PATH the panel is closed everywhere. npx tsx admin-path-test.ts
import { spawn, type ChildProcess } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';
import { ADMIN_PATH_MIN, adminPathFrom } from './admin-path';

const PORT = 3994;
const base = `http://127.0.0.1:${PORT}`;
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

// ---------- the setting itself ----------
const good = crypto.randomBytes(24).toString('hex');
check(adminPathFrom(undefined).path === '' && !adminPathFrom(undefined).error, 'no ADMIN_PATH: the panel is closed, quietly');
check(adminPathFrom(`/${good}/`).path === good, 'slashes around the value are dropped');
check(adminPathFrom(good).depth === 1, 'one part: depth 1');
check(!!adminPathFrom('admin').error && !!adminPathFrom('x'.repeat(ADMIN_PATH_MIN - 1)).error, 'a short value is refused');
check(!!adminPathFrom(`${good}?a`).error && !!adminPathFrom(`${good}.html`).error && !!adminPathFrom(`${good}//x`).error, 'only URL-safe parts with single slashes');
check(!!adminPathFrom('admin/' + good).error && !!adminPathFrom('api/' + good).error && !!adminPathFrom('ramilisaugur/' + good).error, 'it never starts with a public path or the old proxy prefix');
check(adminPathFrom('/team-panel/admin/').path === 'team-panel/admin' && adminPathFrom('team-panel/admin').depth === 2, 'a two-part path like name/admin is accepted');
check(!!adminPathFrom('a1/b2/c3/d4/e5-more').error, 'at most four parts');
check(adminPathFrom('A-b_' + 'c'.repeat(40)).path !== '', 'letters, digits, - and _ are accepted');

// ---------- through the server ----------
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-admin-path-'));
let log = '';
function start(env: Record<string, string>): ChildProcess {
  const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
    env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'boss@example.com', GOOGLE_PLAY_PACKAGE: '', GOOGLE_SERVICE_ACCOUNT_FILE: '', ...env },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  srv.stdout!.on('data', (d) => { log += String(d); process.stdout.write(d); });
  srv.stderr!.on('data', (d) => { log += String(d); process.stderr.write(d); });
  return srv;
}
async function stop(srv: ChildProcess) {
  if (srv.exitCode !== null) return;
  const gone = new Promise((r) => srv.once('exit', r));
  srv.kill('SIGTERM');
  await gone;
}
async function healthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
const get = (p: string, token?: string) => fetch(base + p, { redirect: 'manual', headers: token ? { Authorization: `Bearer ${token}` } : {} });
async function account(username: string, email: string) {
  const post = (p: string, body: unknown) => fetch(base + p, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).then((r) => r.json());
  const st = await post('/api/auth/register', { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 1995, birthMonth: 1 });
  const me = await post('/api/auth/register/verify', { email, code: st.devCode });
  return me.token as string;
}

let srv = start({ ADMIN_PATH: good });
try {
  await healthy();
  for (const p of ['/admin', '/admin/', '/admin/analytics', '/ADMIN']) check((await get(p)).status === 404, `${p} answers 404`);
  const bare = await get('/');
  const home = await bare.text();
  check(bare.status === 200 && home.includes('TENGRI') && !home.includes('data-admin-panel'), 'the bare address is the official website, not a redirect (no loop when the domain reaches the server directly)');
  check((await get('/styles.css')).status === 200 && (await get('/i18n.js')).status === 200 && (await get('/robots.txt')).status === 200 && (await get('/sitemap.xml')).status === 200, 'the website files are served');
  check((await get('/README.md')).status === 404 && (await get('/readme.md')).status === 404, 'the website README is not served');
  check(!(await (await get('/sitemap.xml')).text()).includes(good), 'the sitemap does not carry the panel address');

  const noSlash = await get(`/${good}`);
  check(noSlash.status === 301 && noSlash.headers.get('location') === `${good}/`, 'the private path without "/" gets it added (relative, so a proxy prefix stays)');
  const panel = await get(`/${good}/`);
  const html = await panel.text();
  check(panel.status === 200 && html.includes('data-admin-panel="unified"') && html.includes('data-admin-depth="1"'), 'the panel opens at the private path and knows its depth');
  check(panel.headers.get('cache-control') === 'no-store' && panel.headers.get('x-robots-tag')?.includes('noindex') === true && panel.headers.get('referrer-policy') === 'no-referrer' && panel.headers.get('x-frame-options') === 'DENY', 'the panel is never cached, indexed, framed or sent on as a referrer');
  check(!html.includes(good), 'the page itself does not carry the address');
  const an = await get(`/${good}/analytics`);
  check(an.status === 200 && (await an.text()) === html && an.headers.get('x-robots-tag')?.includes('noindex') === true, 'the old analytics address opens the same one panel (old bookmarks keep working)');
  check((await get(`/${good}x/`)).status === 404 && (await get(`/${good.slice(0, -1)}/`)).status === 404, 'a near miss of the address answers 404');

  // the admin API keeps its own sign-in and e-mail check
  check((await get('/api/admin/me')).status === 401, 'admin API, nobody signed in: 401');
  const player = await account('Oyuncu', 'player@example.com');
  check((await get('/api/admin/me', player)).status === 403 && (await get('/api/admin/analytics/overview', player)).status === 403, 'admin API, a player: 403');
  const boss = await account('Boss', 'boss@example.com');
  check((await get('/api/admin/me', boss)).status === 200, 'admin API, an account from ADMIN_EMAILS: allowed');

  // the public pages the website links to are still here
  for (const p of ['/privacy', '/terms', '/contact', '/delete-account', '/my-data']) check((await get(p)).status === 200, `${p} opens`);
  const terms = await (await get('/terms')).text();
  check(terms.includes(privacy.texts.en.title), 'Terms of Service is the existing rules text (no new wording)');
  check((await get('/windows')).status === 302 && (await get('/mac')).headers.get('location')?.includes('mac-latest') === true, '/windows and /mac still point to the downloads');
  check((await get('/windows')).headers.get('location') === 'desktop/godot/Tengri-Setup.exe', '/windows without a version.json: the installer next to it, as before');
  const rel = 'https://github.com/HasanovRamil/Tengri-War-of-Khans/releases/download/windows-latest/Tengri-Setup.exe';
  fs.mkdirSync(path.join(dir, 'desktop', 'godot'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'desktop', 'godot', 'version.json'), JSON.stringify({ build: 2400, installer: rel }));
  check((await get('/windows')).headers.get('location') === rel, '/windows: the installer on the release windows-latest that version.json names');
  fs.writeFileSync(path.join(dir, 'desktop', 'godot', 'version.json'), JSON.stringify({ build: 2400, installer: 'https://example.com/x.exe' }));
  check((await get('/windows')).headers.get('location') === 'desktop/godot/Tengri-Setup.exe', '/windows never sends players to another site');
  fs.rmSync(path.join(dir, 'desktop'), { recursive: true });
  const unknown = await get('/api/no-such-thing');
  check(unknown.status === 404 && (await unknown.json()).error === 'Tapılmadı', 'an unknown API path answers JSON 404');
  check(!log.includes(good), 'the private path is never printed in the log');
  check(log.includes('admin panel: on'), 'the start line says the panel is on');
} finally {
  await stop(srv);
}

// a two-part path (name/admin): the panel, its analytics and the "/" redirect work, the parts alone do not
log = '';
srv = start({ ADMIN_PATH: '/team-panel-x/admin/' });
try {
  await healthy();
  const r = await get('/team-panel-x/admin');
  check(r.status === 301 && r.headers.get('location') === 'admin/', 'name/admin without "/" gets it added (relative to its last part)');
  const p2 = await get('/team-panel-x/admin/');
  const h2 = await p2.text();
  check(p2.status === 200 && h2.includes('data-admin-depth="2"'), 'the panel opens at name/admin/ and knows it has two parts');
  check((await get('/team-panel-x/admin/analytics')).status === 200, 'the analytics open at name/admin/analytics');
  check((await get('/team-panel-x/')).status === 404 && (await get('/admin')).status === 404 && (await get('/team-panel-x/admin/x')).status === 404, 'a part of the path, /admin or more than the path: 404');
  check(!log.includes('team-panel-x'), 'the path is not printed in the log');
} finally {
  await stop(srv);
}

// without a valid ADMIN_PATH the panel is closed everywhere and the reason is printed
log = '';
srv = start({ ADMIN_PATH: 'short' });
try {
  await healthy();
  check((await get('/short/')).status === 404 && (await get('/admin')).status === 404 && (await get(`/${good}/`)).status === 404, 'an unusable ADMIN_PATH: no panel at all');
  check(log.includes('Admin panel closed') && log.includes('admin panel: closed'), 'the log says why the panel is closed');
  check((await get('/api/health')).status === 200, 'the game API keeps working');
} finally {
  await stop(srv);
  fs.rmSync(dir, { recursive: true, force: true });
}
console.log('admin path: all checks passed');
