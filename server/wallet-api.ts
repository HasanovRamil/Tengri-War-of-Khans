// Qut through the server: the wallet, the login calendar, a Play pack (once per token), a chest (closed by
// country), the weekly rotation, an itch.io pack. npx tsx wallet-api.ts
import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 3994;
const base = `http://127.0.0.1:${PORT}`;
const SECRET = 'itch-wallet-secret';
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-wallet-'));
const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ITCH_SECRET: SECRET, ITCH_GAME_URL: 'https://example.itch.io/tengri' },
  stdio: 'inherit',
});
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitHealthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
async function raw(method: string, p: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...headers, ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const text = await r.text();
  let json: any = text;
  try { json = JSON.parse(text); } catch { /* html */ }
  return { status: r.status, json };
}
async function call(method: string, p: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const r = await raw(method, p, token, body, headers);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${JSON.stringify(r.json)}`);
  return r.json;
}
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
const b64url = (b: Buffer | string) => Buffer.from(b).toString('base64url');
const jwt = (payload: object) => {
  const head = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify(payload));
  return `${head}.${body}.${b64url(crypto.createHmac('sha256', SECRET).update(`${head}.${body}`).digest())}`;
};
const AZ = { 'CF-IPCountry': 'AZ' };

try {
  await waitHealthy();
  const st = await call('POST', '/api/auth/register', undefined, { username: 'Qutcu', email: 'qut@example.com', password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
  const me = await call('POST', '/api/auth/register/verify', undefined, { email: 'qut@example.com', code: st.devCode });
  const T = me.token;

  let w = await call('GET', '/api/wallet', T, undefined, AZ);
  check(w.qut === 0 && w.level === 1 && w.rotation.civs.length === 3 && w.chests.list.length === 3, 'a new account: 0 Qut, level 1, three rotation states, three chests');
  check(w.chests.blocker === '', 'chests are open in Azerbaijan for an adult');

  const d = await call('POST', '/api/wallet/daily', T, {}, AZ);
  check(d.wallet.qut === 10 && d.wallet.daily.claimedToday, 'day 1 of the calendar: +10 Qut');
  check((await raw('POST', '/api/wallet/daily', T, {}, AZ)).status === 400, 'the day is taken once');

  check((await raw('POST', '/api/wallet/chest', T, { id: 'small' }, AZ)).status === 400, 'no chest without the Qut');

  // a Play pack (no Play service account in tests: accepted unchecked), credited once per token
  const p1 = await call('POST', '/api/wallet/purchase', T, { productId: 'qut_1000', purchaseToken: 'tok-1' }, AZ);
  check(p1.credited && p1.wallet.qut === 1010, 'a 1,000 Qut pack');
  const p2 = await call('POST', '/api/wallet/purchase', T, { productId: 'qut_1000', purchaseToken: 'tok-1' }, AZ);
  check(!p2.credited && p2.wallet.qut === 1010, 'the same purchase twice: credited once');
  check((await raw('POST', '/api/wallet/purchase', T, { productId: 'king_ottoman_1', purchaseToken: 'tok-2' }, AZ)).status === 400, 'a ruler is not a Qut pack');

  check((await raw('POST', '/api/wallet/chest', T, { id: 'small' }, { 'CF-IPCountry': 'BE' })).status === 400, 'paid chests are closed in Belgium');
  const c = await call('POST', '/api/wallet/chest', T, { id: 'small' }, AZ);
  const drop = c.result.drops[0];
  check(c.wallet.qut === 510 && drop && c.wallet.owned.includes(`${drop.civId}:${drop.level}`), 'a small chest: one ruler on the account');
  const meNow = await call('GET', '/api/me', T);
  check(meNow.owned.includes(`${drop.civId}:${drop.level}`), 'the account (and so every phone) holds it');

  check((await raw('POST', '/api/wallet/rotation', T, { civId: w.rotation.civs[0] }, AZ)).status === 400, 'the rotation ruler needs its Qut');

  // itch: a link for the pack, then itch's redeem
  const link = await call('POST', '/api/store/itch-url', T, { productId: 'qut_500' }, AZ);
  check(String(link.url).includes('external_product_id=qut_500'), 'itch link for a Qut pack');
  const meta = decodeURIComponent(String(link.url).split('metadata=')[1]);
  const red = await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 77, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ);
  check(red.status === 200, 'itch redeem accepted');
  w = await call('GET', '/api/wallet', T, undefined, AZ);
  check(w.qut === 1010, 'itch pack credited');
  const again = await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 77, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ);
  check(again.status === 200 && w.qut === (await call('GET', '/api/wallet', T, undefined, AZ)).qut, 'the same itch payment twice: credited once');

  const ex = await call('GET', '/api/me/export', T);
  check(ex.qut && ex.qut.qut === 1010, 'the data export holds the Qut wallet');
  console.log('WALLET_API_OK');
} finally {
  srv.kill('SIGTERM');
}
