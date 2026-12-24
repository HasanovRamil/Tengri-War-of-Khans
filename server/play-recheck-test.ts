// Purchases accepted before Google could be asked are checked again: the same data directory is started first without
// the service account, then with one that points at a fake Google. npx tsx play-recheck-test.ts
import { spawn, type ChildProcess } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import type { AddressInfo } from 'node:net';
import privacy from '../shared/privacy.json';

const PORT = 3989;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-recheck-'));
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

let down = true;
const google = http.createServer((req, res) => {
  const send = (status: number, body: object) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
  if (req.url === '/token') return send(200, { access_token: 'fake', expires_in: 3600 });
  // the release track (server/play-live.ts): 2436 was just sent for review, and the API already calls it completed
  if (req.url?.endsWith('/edits') && req.method === 'POST') return send(200, { id: 'e1' });
  if (req.url?.endsWith('/edits/e1/tracks/production')) return send(200, { track: 'production', releases: [{ status: 'completed', versionCodes: ['2436'] }] });
  if (req.url?.endsWith('/edits/e1') && req.method === 'DELETE') return send(204, {});
  if (!req.url?.includes('/purchases/products/')) return send(404, {});
  if (down) return send(403, {});
  if (req.url.endsWith('/tok-paid')) return send(200, { purchaseState: 0, orderId: 'GPA.1111-2222-3333-45980' });
  if (req.url.endsWith('/tok-canceled')) return send(200, { purchaseState: 1 });
  return send(404, {});
});
await new Promise<void>((r) => google.listen(0, '127.0.0.1', r));
const gurl = `http://127.0.0.1:${(google.address() as AddressInfo).port}`;
const saFile = path.join(dir, 'sa.json');
const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
fs.writeFileSync(saFile, JSON.stringify({ client_email: 'test@example.com', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }), token_uri: `${gurl}/token` }));

let srv: ChildProcess | undefined;
async function start(play: boolean) {
  srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
    env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'boss@example.com', MODERATOR_EMAILS: 'mod@example.com', ADMIN_PATH: crypto.randomBytes(24).toString('hex'), ANALYTICS_CACHE_MS: '0', PLAY_ORDERS_API: '0', PLAY_API_BASE: gurl, GOOGLE_PLAY_PACKAGE: play ? 'net.test' : '', GOOGLE_SERVICE_ACCOUNT_FILE: play ? saFile : '' },
    stdio: 'inherit',
  });
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
const stop = () => new Promise<void>((r) => { if (!srv || srv.exitCode !== null) return r(); srv.once('exit', () => r()); srv.kill('SIGTERM'); });
async function raw(method: string, p: string, token?: string, body?: unknown) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, json: (await r.json().catch(() => ({}))) as any };
}
async function account(username: string, email: string): Promise<string> {
  const st = await raw('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 1995, birthMonth: 1 });
  return (await raw('POST', '/api/auth/register/verify', undefined, { email, code: st.json.devCode })).json.token;
}
const RECHECK = '/api/admin/analytics/purchases/recheck';
const LIST = '/api/admin/analytics/purchases?range=today';

try {
  await start(false);
  const boss = await account('Boss', 'boss@example.com');
  const mod = await account('Moder', 'mod@example.com');
  const pl = await account('Oyuncu', 'player@example.com');
  for (const t of ['tok-paid', 'tok-canceled', 'tok-unknown']) check((await raw('POST', '/api/wallet/purchase', pl, { productId: 'qut_500', purchaseToken: t })).json.credited === true, `${t} accepted without Google`);
  check((await raw('GET', LIST, boss)).json.stats.purchases.unverified.count === 3, 'all three are unverified');
  check((await raw('POST', RECHECK, boss, {})).status === 409, 'without the service account the button says it is not configured');
  await sleep(1500);
  await stop();

  await start(true);
  check((await raw('GET', '/api/admin/analytics/me', boss)).json.play === true, 'the panel sees Play as connected');
  let av: any = {};
  for (let i = 0; i < 40 && !av.play?.checkedAt; i++) { await sleep(250); av = (await raw('GET', '/api/admin/app-version', boss)).json; }
  check(av.play?.error === '' && av.play?.pending === 2436, 'the track is read and 2436 waits (maybe still in review)');
  check((await raw('GET', '/api/app-version')).json.android === 0, 'players are not told about a build Play does not offer yet');
  check((await raw('POST', RECHECK, mod, {})).status === 403 && (await raw('POST', RECHECK, pl, {})).status === 403, 'only a super admin may recheck');
  const qut = (await raw('GET', '/api/me', pl)).json;
  check((await raw('POST', RECHECK, boss, {})).status === 502, 'a refusal by Google is an error, not a verdict');
  check((await raw('GET', LIST, boss)).json.stats.purchases.unverified.count === 3, 'and changes nothing');
  down = false;
  const r = (await raw('POST', RECHECK, boss, {})).json;
  check(r.checked === 3 && r.verified === 1 && r.notPaid === 1 && r.notFound === 1 && r.left === 2, 'one paid, one cancelled, one unknown');
  const p = (await raw('GET', LIST, boss)).json;
  check(p.stats.purchases.count === 1 && p.stats.purchases.unverified.count === 2, 'the paid one is revenue now');
  check(JSON.stringify((await raw('GET', '/api/me', pl)).json.wallet) === JSON.stringify(qut.wallet), "the player's wallet is unchanged");
  await sleep(1500);
  await stop();
  await start(true);
  check((await raw('GET', LIST, boss)).json.stats.purchases.unverified.count === 2, 'it stays verified after a restart');
  console.log('PLAY_RECHECK_OK');
} finally {
  await stop();
  google.close();
  fs.rmSync(dir, { recursive: true, force: true });
}
