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
// an ad network key of our own: the server checks the callback's signature with it
const adKey = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
const ADMOB_TEST_KEYS = JSON.stringify({ keys: [{ keyId: 42, pem: adKey.publicKey.export({ type: 'spki', format: 'pem' }) }] });
const adCallback = (userId: string, tx: string) => {
  const data = `ad_network=5450213213286189855&ad_unit=1234&custom_data=${userId}&reward_amount=10&reward_item=qut&timestamp=${Date.now()}&transaction_id=${tx}`;
  const sig = crypto.sign('sha256', Buffer.from(data), adKey.privateKey).toString('base64url');
  return `/api/ads/ssv?${data}&signature=${sig}&key_id=42`;
};
const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, ADMOB_TEST_KEYS, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ITCH_SECRET: SECRET, ITCH_GAME_URL: 'https://example.itch.io/tengri', ADMIN_EMAILS: 'boss@example.com' },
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
  check(w.qut === 0 && w.level === 1 && w.rotation.rulers.length === 3 && w.chests.list.length === 4 && w.starter.available, 'a new account: 0 Qut, level 1, three Epic or Legendary rulers on sale, four chests, a starter chest');
  check(w.chests.blocker === '', 'chests are open in Azerbaijan for an adult');

  const sc = await call('POST', '/api/wallet/starter', T, {}, AZ);
  check(sc.result.drops.length === 3 && sc.result.drops.every((d: { rarity: string }) => d.rarity === 'standard') && sc.wallet.qut === 0 && !sc.wallet.starter.available, 'the starter chest: three Standard rulers, free, once');
  check((await raw('POST', '/api/wallet/starter', T, {}, AZ)).status === 400, 'the starter chest opens once');

  const d = await call('POST', '/api/wallet/daily', T, {}, AZ);
  check(d.wallet.qut === 10 && d.wallet.streak.claimedToday && d.wallet.streak.count === 1, 'day 1 of the streak: +10 Qut');
  check((await raw('POST', '/api/wallet/daily', T, {}, AZ)).status === 400, 'the day is taken once');

  check((await raw('POST', '/api/wallet/chest', T, { id: 'standard' }, AZ)).status === 400, 'no chest without the Qut');
  check((await raw('POST', '/api/wallet/video', T, {}, AZ)).status === 403, 'the app alone cannot claim a video reward');
  const meId = (await call('GET', '/api/me', T)).id;
  const forged = adCallback(meId, 'tx-forged').replace(/signature=[^&]+/, 'signature=AAAA');
  check((await raw('GET', forged, undefined, undefined, AZ)).status === 403, 'an ad callback with a wrong signature pays nothing');
  const v1 = await call('GET', adCallback(meId, 'tx-1'), undefined, undefined, AZ);
  const v2 = await call('GET', adCallback(meId, 'tx-1'), undefined, undefined, AZ);
  check(v1.credited && !v2.credited, 'a signed ad callback pays 10 Qut, the same transaction once');
  for (let i = 2; i <= 11; i++) await call('GET', adCallback(meId, `tx-${i}`), undefined, undefined, AZ);
  const vw = await call('GET', '/api/wallet', T, undefined, AZ);
  check(vw.video.n === 10 && vw.qut === 110, 'ten videos a day at most: 100 Qut');

  // a Play pack (no Play service account in tests: accepted unchecked), credited once per token
  const p1 = await call('POST', '/api/wallet/purchase', T, { productId: 'qut_1200', purchaseToken: 'tok-1' }, AZ);
  check(p1.credited && p1.wallet.qut === 1310, 'a 1,200 Qut pack');
  const p2 = await call('POST', '/api/wallet/purchase', T, { productId: 'qut_1200', purchaseToken: 'tok-1' }, AZ);
  check(!p2.credited && p2.wallet.qut === 1310, 'the same purchase twice: credited once');
  check((await raw('POST', '/api/wallet/purchase', T, { productId: 'king_ottoman_1', purchaseToken: 'tok-2' }, AZ)).status === 400, 'a ruler is not a Qut pack');

  check((await raw('POST', '/api/wallet/chest', T, { id: 'standard' }, { 'CF-IPCountry': 'BE' })).status === 400, 'paid chests are closed in Belgium');
  // the same request twice (a lost answer): one chest, one charge
  const key = { ...AZ, 'Idempotency-Key': 'chest-0001-abcd' };
  const c = await call('POST', '/api/shop/crate', T, { id: 'standard' }, key);
  const c2 = await call('POST', '/api/shop/crate', T, { id: 'standard' }, key);
  const drop = c.result.drops[0];
  check(c.wallet.qut === 810 + c.result.dupQut && drop && c.wallet.owned.includes(drop.rulerId), 'a standard chest: 500 Qut, one ruler on the account');
  check(c2.replayed && c2.wallet.qut === c.wallet.qut && c2.result.drops[0].rulerId === drop.rulerId, 'the same request again: the first answer, no second charge');
  const meNow = await call('GET', '/api/me', T);
  check(meNow.owned.includes(drop.rulerId), 'the account (and so every phone) holds it');
  // two chests at once on Qut for one: exactly one opens. A ruler the account already has pays Qut back
  // (result.dupQut), and that refund can pay for the next chest (the test used to fail whenever a chest dropped a
  // duplicate). So a second chest counts as correct only when a refund really paid for it, and either way each
  // chest that opened is charged exactly once.
  const crate = (k: string) => raw('POST', '/api/shop/crate', T, { id: 'standard' }, { ...AZ, 'Idempotency-Key': k });
  const qNow = (await call('GET', '/api/wallet', T, undefined, AZ)).qut as number;
  check(qNow >= 500, 'enough Qut for a chest');
  const both = await Promise.all([crate('chest-0002-abcd'), crate('chest-0003-abcd')]);
  const openedTwo = both.filter((r) => r.status === 200);
  const refunds = openedTwo.map((r) => r.json.result.dupQut as number);
  const qAfter = (await call('GET', '/api/wallet', T, undefined, AZ)).qut as number;
  check(openedTwo.length === 1 || (openedTwo.length === 2 && (qNow >= 1000 || refunds.some((d) => qNow - 500 + d >= 500))), 'two chests at once on Qut for one: exactly one opens (a second only when the balance or the first one\'s refund paid for it)');
  check(qAfter === qNow - 500 * openedTwo.length + refunds.reduce((a, d) => a + d, 0) && qAfter >= 0, 'each chest that opened is charged once, the balance never below 0');

  const rulers = await call('GET', '/api/rulers', T);
  check(rulers.length === 602 && rulers.some((r: any) => r.owned), 'the roster with prices and what is owned');
  const cols = await call('GET', '/api/collections', T);
  check(cols.length === 57 && cols.every((x: any) => typeof x.cost === 'number'), 'collections with their completion cost');
  check((await raw('POST', '/api/wallet/rotation', T, { rulerId: w.rotation.rulers[0].id }, AZ)).status === 400, 'the weekly Epic needs its Qut');
  check((await raw('POST', '/api/shop/ruler', T, { rulerId: drop.rulerId }, AZ)).status === 400, 'an owned ruler cannot be bought');
  const lb = await call('GET', '/api/leaderboard', T);
  check(Array.isArray(lb.rows) && lb.rewards.length === 6 && lb.rewards[1].qut === 750, 'the weekly leaderboard with its prizes');
  const led = await call('GET', '/api/wallet/ledger', T);
  check(led.rows.length >= 3 && led.rows.some((r: any) => r.kind === 'chest:standard' && r.delta === -500), 'the Qut history has every move');

  // itch: a link for the pack, then itch's redeem
  w = await call('GET', '/api/wallet', T, undefined, AZ);
  const qBefore = w.qut;
  const link = await call('POST', '/api/store/itch-url', T, { productId: 'qut_500' }, AZ);
  check(String(link.url).includes('external_product_id=qut_500'), 'itch link for a Qut pack');
  const meta = decodeURIComponent(String(link.url).split('metadata=')[1]);
  const red = await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 77, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ);
  check(red.status === 200, 'itch redeem accepted');
  w = await call('GET', '/api/wallet', T, undefined, AZ);
  check(w.qut === qBefore + 500, 'itch pack credited');
  const again = await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 77, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ);
  check(again.status === 200 && w.qut === (await call('GET', '/api/wallet', T, undefined, AZ)).qut, 'the same itch payment twice: credited once');

  const ex = await call('GET', '/api/me/export', T);
  check(ex.qut && ex.qut.qut === qBefore + 500, 'the data export holds the Qut wallet');
  check(Array.isArray(ex.qutLedger) && ex.qutLedger.length >= 4 && ex.qutLedger.reduce((a: number, r: any) => a + r.delta, 0) === ex.qut.qut, 'the data export holds the whole Qut history, adding up to the balance');
  // promo codes: the admin makes them, each account uses one once, within its count and dates
  const reg = async (name: string, email: string) => {
    const s0 = await call('POST', '/api/auth/register', undefined, { username: name, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return (await call('POST', '/api/auth/register/verify', undefined, { email, code: s0.devCode })).token as string;
  };
  const A = await reg('Boss', 'boss@example.com');
  const U2 = await reg('Ikinci', 'ikinci@example.com');
  check((await raw('POST', '/api/admin/promos', T, { code: 'INSTA100', qut: 100 })).status === 403, 'only an admin makes promo codes');
  await call('POST', '/api/admin/promos', A, { code: 'insta100', qut: 100, maxUses: 1, note: 'Instagram' });
  await call('POST', '/api/admin/promos', A, { code: 'LATER', qut: 50, starts: Date.now() + 86_400_000 });
  await call('POST', '/api/admin/promos', A, { code: 'OLD', qut: 50, ends: Date.now() - 1000 });
  check((await raw('POST', '/api/admin/promos', A, { code: 'X', qut: 10 })).status === 400 && (await raw('POST', '/api/admin/promos', A, { code: 'BIG', qut: 0 })).status === 400, 'a bad code or amount is refused');
  w = await call('GET', '/api/wallet', T, undefined, AZ);
  const q0 = w.qut;
  const pr = await call('POST', '/api/wallet/promo', T, { code: ' Insta100 ' }, AZ);
  check(pr.result.qut === 100 && pr.wallet.qut === q0 + 100, 'a promo code adds its Qut (any case, spaces trimmed)');
  check((await raw('POST', '/api/wallet/promo', T, { code: 'INSTA100' }, AZ)).status === 409, 'the same code twice on one account: refused');
  check((await raw('POST', '/api/wallet/promo', U2, { code: 'INSTA100' }, AZ)).json.error === 'Bu kupon tükənib', 'a code with 1 use left none for the next account');
  check((await raw('POST', '/api/wallet/promo', U2, { code: 'LATER' }, AZ)).json.error === 'Bu kupon hələ aktiv deyil', 'a code before its start date');
  check((await raw('POST', '/api/wallet/promo', U2, { code: 'OLD' }, AZ)).json.error === 'Bu kuponun vaxtı bitib', 'a code after its end date');
  check((await raw('POST', '/api/wallet/promo', U2, { code: 'NOPE' }, AZ)).status === 404, 'an unknown code');
  await call('POST', '/api/admin/promos', A, { code: 'LATER', qut: 50, disabled: true });
  const list = await call('GET', '/api/admin/promos', A);
  check(list.find((p: any) => p.code === 'INSTA100').uses === 1 && list.find((p: any) => p.code === 'LATER').disabled, 'the admin sees uses and can turn a code off');
  const who = await call('GET', '/api/admin/promos/insta100/uses', A);
  check(who.length === 1 && who[0].userId === meId && who[0].username && who[0].at > 0, 'the admin sees who used a code and when');
  check((await raw('GET', '/api/admin/promos/INSTA100/uses', T)).status === 403 && (await raw('GET', '/api/admin/promos/NOPE/uses', A)).status === 404, 'only an admin, only a code that exists');
  const led2 = await call('GET', '/api/wallet/ledger', T);
  check(led2.rows.some((r: any) => r.kind === 'promo' && r.delta === 100 && r.note === 'INSTA100'), 'the promo is on the Qut history');
  // the letter about unused codes: only codes that work now, only to who has not used them, once
  await call('POST', '/api/admin/promos', A, { code: 'FRESH', qut: 70 });
  await call('POST', '/api/wallet/promo', T, { code: 'FRESH' }, AZ);
  check((await raw('POST', '/api/admin/promos/remind', T, {})).status === 403, 'only an admin sends the coupon letter');
  const dry = await call('POST', '/api/admin/promos/remind', A, { dry: true });
  const letters = async (t: string) => (await call('GET', '/api/mail', t)).mail.filter((m: any) => String(m.bodyKey).includes('{codes}'));
  check(dry.codes.join() === 'FRESH' && dry.sent >= 1 && (await letters(U2)).length === 0, 'the count alone sends nothing and names only the open codes');
  check((await call('POST', '/api/admin/promos/remind', A, {})).sent === dry.sent, 'the letter goes to those counted');
  check((await letters(U2)).length === 1 && (await letters(U2))[0].params.codes === 'FRESH' && (await letters(U2))[0].params.qut === 70 && (await letters(T)).length === 0, 'who has used every code gets no letter');
  check((await call('POST', '/api/admin/promos/remind', A, {})).sent === 0, 'the same letter is not sent twice');
  for (let i = 0; i < 9; i++) await raw('POST', '/api/wallet/promo', U2, { code: `GUESS${i}` }, AZ);
  check((await raw('POST', '/api/wallet/promo', U2, { code: 'GUESSX' }, AZ)).status === 429, 'ten wrong codes an hour at most');
  // an admin gives any amount of Qut straight to one player: no letter to take, a double click pays once
  const u2Id = (await call('GET', '/api/me', U2)).id;
  const g0 = (await call('GET', '/api/wallet', U2, undefined, AZ)).qut;
  check((await raw('POST', `/api/admin/users/${u2Id}/qut`, T, { qut: 100 })).status === 403, 'only an admin gives Qut');
  check((await raw('POST', `/api/admin/users/${u2Id}/qut`, undefined, { qut: 100 })).status === 401, 'nobody signed out gives Qut');
  for (const bad of [0, -5, 2.5, 1_000_001, 'abc', '', null, '1e3'])
    check((await raw('POST', `/api/admin/users/${u2Id}/qut`, A, { qut: bad })).status === 400, `a bad amount is refused (${JSON.stringify(bad)})`);
  check((await raw('POST', '/api/admin/users/nobody/qut', A, { qut: 10 })).status === 404, 'an unknown player: not found');
  check((await call('GET', '/api/wallet', U2, undefined, AZ)).qut === g0, 'refused gifts paid nothing');
  const KEY = { 'Idempotency-Key': 'adminqut-test-0001' };
  const gift = await call('POST', `/api/admin/users/${u2Id}/qut`, A, { qut: 250000 }, KEY);
  check(gift.qut === 250000 && gift.balance === g0 + 250000, 'the gift lands in the wallet at once, far above the letter limit');
  const again2 = await call('POST', `/api/admin/users/${u2Id}/qut`, A, { qut: 250000 }, KEY);
  check(again2.replayed === true && (await call('GET', '/api/wallet', U2, undefined, AZ)).qut === g0 + 250000, 'the same click twice (same key): paid once');
  await call('POST', `/api/admin/users/${u2Id}/qut`, A, { qut: '1000000' });
  check((await call('GET', '/api/wallet', U2, undefined, AZ)).qut === g0 + 1_250_000, 'the top amount, also as text, is given');
  check((await call('GET', `/api/admin/users/${u2Id}`, A)).qut === g0 + 1_250_000, 'the admin card shows the balance');
  // the admin card's history: each ruler once, by name, with where it came from; the ledger with names
  const opened = await call('POST', '/api/shop/crate', U2, { id: 'standard' }, AZ);
  const cdrop = opened.result.drops[0];
  const card = await call('GET', `/api/admin/users/${u2Id}`, A);
  const mine = card.rulers.filter((r: any) => r.id === cdrop.rulerId);
  check(cdrop.duplicate || (mine.length === 1 && mine[0].source === 'wallet:crate' && mine[0].at > 0 && typeof mine[0].name === 'string' && !mine[0].name.includes('.')), 'the admin card lists a chest ruler once, by name, from the chest');
  check(card.rulers.length === new Set(card.rulers.map((r: any) => r.id)).size, 'no ruler twice on the admin card');
  const row = card.ledger.find((l: any) => l.kind === 'chest:standard');
  check(!!row && row.delta === -500 && !String(row.note).includes(cdrop.rulerId), 'the admin history shows the chest, its price and the ruler by name');
  const led3 = await call('GET', '/api/wallet/ledger', U2);
  check(led3.rows.filter((r: any) => r.kind === 'admin:qut').length === 2 && led3.rows.some((r: any) => r.kind === 'admin:qut' && r.delta === 250000 && r.note === 'boss@example.com'), 'each gift is on the Qut history once, with the admin who gave it');
  const box = await call('GET', '/api/mail', U2);
  const notes = box.mail.filter((m: any) => m.key === 'Sənə {qut} Qut hədiyyə gəldi');
  check(notes.length === 2 && notes.every((m: any) => m.kind === 'system' && !m.qut) && notes.some((m: any) => m.params.qut === 250000), 'the player gets a note for each gift, with nothing to take twice');
  const selfId = (await call('GET', '/api/me', A)).id;
  check((await call('POST', `/api/admin/users/${selfId}/qut`, A, { qut: 5 })).qut === 5, 'an admin can give Qut to their own account too');
  console.log('WALLET_API_OK');
} finally {
  srv.kill('SIGTERM');
}
