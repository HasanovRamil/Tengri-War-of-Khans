// End-to-end check: two players create/join/start a game and play a few rounds.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { planAI } from '../src/game/ai';
import { newGame, type NewGameOptions } from '../src/game/mapgen';
import { FREE_LEVEL1, SALE_HOLD, SALE_HOLD_TEXT, buyBlocker, parseProduct } from '../src/game/store';
import { turnOrder } from '../src/game/order';
import { resolveRound } from '../src/game/turn';
import type { Order } from '../src/game/types';

const PORT = 3999;
const base = `http://127.0.0.1:${PORT}`;

function checkKingdomOffers() {
  const all = parseProduct('pack_ottoman_all')!;
  const twoThree = parseProduct('pack_ottoman_23')!;
  const cases: [string, string[], boolean][] = [
    ['no rulers owned', [], true],
    ['only level 1 owned', ['ottoman:1'], true],
    ['levels 2 and 3 owned', ['ottoman:2', 'ottoman:3'], true],
    ['levels 1 and 3 owned', ['ottoman:1', 'ottoman:3'], true],
    ['levels 1 and 2 owned', ['ottoman:1', 'ottoman:2'], false],
  ];
  for (const [name, owned, visible] of cases) {
    const actual = buyBlocker({ owned }, all) === undefined;
    if (actual !== visible) throw new Error(`kingdom offer rule failed: ${name}`);
    console.log('ok: kingdom offer —', name);
  }
  if (buyBlocker({ owned: ['ottoman:1'] }, twoThree) !== undefined) throw new Error('2+3 bundle should be available after level 1');
  if (buyBlocker({ owned: ['ottoman:1', 'ottoman:3'] }, twoThree) !== undefined) throw new Error('kingdom bundle should remain visible when level 2 is missing, even if level 3 is owned');
  if (buyBlocker({ owned: ['ottoman:1', 'ottoman:2'] }, twoThree) === undefined) throw new Error('kingdom bundle must be hidden when levels 1 and 2 are owned');
  // a paused sale: nobody new can buy, an owner keeps what he has
  for (const civ of SALE_HOLD) {
    // a free level 1 stays free: the pause then shows on level 2
    const lvl = FREE_LEVEL1.includes(civ) ? 2 : 1;
    const one = parseProduct(`king_${civ.toLowerCase()}_${lvl}`)!;
    if (buyBlocker({ owned: [] }, one) !== SALE_HOLD_TEXT) throw new Error(`sale of ${civ} should be paused`);
    if (buyBlocker({ owned: [`${civ}:${lvl}`] }, one) !== 'Bu artıq səndədir') throw new Error(`an owner of ${civ} keeps it`);
  }
  console.log('ok: paused sales', SALE_HOLD.join(', ') || '(none)');
}
checkKingdomOffers();
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-'));
// node itself, not npx: npx is a .cmd file on Windows and spawn() cannot start it
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], { env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'ramil@example.com', ITCH_SECRET: 'itch-test-secret', ITCH_GAME_URL: 'https://example.itch.io/tengri' }, stdio: 'inherit' });
let srv = startServer();
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitHealthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}

/** An offline game played here the way the app plays it: the person's orders plus the computer's */
function offlineRecord(opts: NewGameOptions, maxRounds = 300) {
  let s = newGame(opts);
  const orders: Order[][] = [];
  for (let r = 0; r < maxRounds && !s.over; r++) {
    const all: Record<string, Order[]> = {};
    for (const p of s.players) if (p.alive) all[p.id] = planAI(s, p.id);
    orders.push(all.p0 ?? []);
    s = resolveRound(s, all);
  }
  return { record: { opts, orders }, over: s.over };
}

async function call(method: string, p: string, token?: string, body?: unknown) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const j = await r.json();
  if (!r.ok) throw new Error(`${method} ${p}: ${JSON.stringify(j)}`);
  return j;
}

try {
  await waitHealthy();
  const signup = async (username: string, email: string, password: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password, consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    let wrong = '';
    try { await call('POST', '/api/auth/register/verify', undefined, { email, code: '000000' }); } catch (e) { wrong = String(e); }
    if (!wrong.includes('Kod səhvdir')) throw new Error('wrong code accepted');
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const expectFail = async (what: string, fn: () => Promise<unknown>, text: string) => {
    let err = '';
    try { await fn(); } catch (e) { err = String(e); }
    if (!err.includes(text)) throw new Error(`${what}: expected "${text}", got ${err || 'success'}`);
    console.log('ok:', what);
  };
  await expectFail('old name-only signup gone', () => call('POST', '/api/register', undefined, { name: 'X' }), 'Error');
  await expectFail('fake token rejected', () => call('GET', '/api/games', 'fake'), 'Qeydiyyat');
  await expectFail('short password', () => call('POST', '/api/auth/register', undefined, { username: 'Ramil', email: 'r@example.com', password: '123' }), 'Şifrə');
  await expectFail('bad username', () => call('POST', '/api/auth/register', undefined, { username: 'a b', email: 'r@example.com', password: '123456' }), 'İstifadəçi adı');
  const a = await signup('Ramil', 'ramil@example.com', 'gizli123');
  const b = await signup('Dost', 'dost@example.com', 'parol456');
  const online = await call('GET', '/api/online');
  if (typeof online.players !== 'number' || online.players < 0 || Object.keys(online).length !== 1) throw new Error('online count: ' + JSON.stringify(online));
  await expectFail('username taken (any case)', () => call('POST', '/api/auth/register', undefined, { username: 'RAMIL', email: 'x@example.com', password: '123456' }), 'tutulub');
  await expectFail('email taken', () => call('POST', '/api/auth/register', undefined, { username: 'Yeni', email: 'ramil@example.com', password: '123456' }), 'artıq hesab');
  await expectFail('wrong password', () => call('POST', '/api/auth/login', undefined, { login: 'ramil', password: 'yanlis' }), 'səhvdir');
  const byName = await call('POST', '/api/auth/login', undefined, { login: 'ramil', password: 'gizli123' });
  const byMail = await call('POST', '/api/auth/login', undefined, { login: 'RAMIL@example.com', password: 'gizli123' });
  console.log('login by username / e-mail:', byName.user.id === a.user.id, byMail.user.id === a.user.id);
  const rs = await call('POST', '/api/auth/reset', undefined, { email: 'ramil@example.com' });
  const reset = await call('POST', '/api/auth/reset/verify', undefined, { email: 'ramil@example.com', code: rs.devCode, password: 'yeni789' });
  await expectFail('old token dead after reset', () => call('GET', '/api/games', a.token), 'Qeydiyyat');
  await expectFail('old password dead after reset', () => call('POST', '/api/auth/login', undefined, { login: 'ramil', password: 'gizli123' }), 'səhvdir');
  a.token = reset.token;
  // e-mail checks before a code is mailed
  await expectFail('gmail typo', () => call('POST', '/api/auth/register', undefined, { username: 'Yazi', email: 'yazi.sehv@gmial.com', password: '123456' }), 'yazi.sehv@gmail.com');
  await expectFail('impossible gmail name', () => call('POST', '/api/auth/register', undefined, { username: 'Qisa', email: 'abc@gmail.com', password: '123456' }), 'Gmail');
  await expectFail('throwaway mail', () => call('POST', '/api/auth/register', undefined, { username: 'Atma', email: 'x@mailinator.com', password: '123456' }), 'birdəfəlik');
  // changing the username and the e-mail from the profile
  const c0 = await signup('Deyis', 'deyis@example.com', 'parol000');
  await expectFail('username change: taken', () => call('POST', '/api/me/username', c0.token, { username: 'dost' }), 'tutulub');
  const renamed = await call('POST', '/api/me/username', c0.token, { username: 'Deyisen' });
  if (renamed.user.name !== 'Deyisen') throw new Error('rename failed');
  await call('POST', '/api/auth/login', undefined, { login: 'deyisen', password: 'parol000' });
  await expectFail('old username freed', () => call('POST', '/api/auth/login', undefined, { login: 'deyis', password: 'parol000' }), 'səhvdir');
  await expectFail('email change: wrong password', () => call('POST', '/api/me/email', c0.token, { email: 'yeni@example.com', password: 'yox' }), 'Şifrə səhvdir');
  await expectFail('email change: taken', () => call('POST', '/api/me/email', c0.token, { email: 'dost@example.com', password: 'parol000' }), 'artıq hesab');
  await expectFail('email change: typo', () => call('POST', '/api/me/email', c0.token, { email: 'deyisen1@gmail.con', password: 'parol000' }), 'gmail.com');
  const ec = await call('POST', '/api/me/email', c0.token, { email: 'yeni@example.com', password: 'parol000' });
  await expectFail('email change: wrong code', () => call('POST', '/api/me/email/verify', c0.token, { code: '000000' }), 'Kod səhvdir');
  await call('POST', '/api/me/email/verify', c0.token, { code: ec.devCode });
  const me0 = await call('GET', '/api/me', c0.token);
  if (me0.email !== 'yeni@example.com') throw new Error('email not changed');
  await call('POST', '/api/auth/login', undefined, { login: 'yeni@example.com', password: 'parol000' });
  await expectFail('old email freed', () => call('POST', '/api/auth/login', undefined, { login: 'deyis@example.com', password: 'parol000' }), 'səhvdir');
  console.log('ok: username and e-mail change');
  // store: a paid ruler is closed until bought or gifted; free level 1 is open; premium opens all
  await expectFail('paid ruler closed', () => call('POST', '/api/games', b.token, { civId: 'ottoman', ruler: 0, sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 }), 'hökmdar');
  await expectFail('online needs one bought ruler', () => call('POST', '/api/games', b.token, { civId: 'mamluk', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 }), 'ən azı bir hökmdar');
  await call('POST', '/api/store/purchase', b.token, { productId: 'king_ottoman_1', purchaseToken: 'tok-1' });
  // a new account has no free 1st rulers (it starts from the starter chest): the old free states stay closed
  await expectFail('no free 1st ruler for a new account', () => call('POST', '/api/games', b.token, { civId: 'mamluk', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 }), 'səndə yoxdur');
  const first = await call('POST', '/api/games', b.token, { civId: 'ottoman', ruler: 0, sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
  if (first.seats?.[0] && first.seats[0].ruler !== undefined && first.seats[0].ruler !== 0) throw new Error('the bought ruler should sit');
  console.log('ok: after one purchase, online opens with that ruler; no free rulers for new accounts');
  await expectFail('level 3 not owned after buying level 1', () => call('POST', '/api/games', b.token, { civId: 'ottoman', ruler: 2, sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 }), 'səndə yoxdur');
  const bought = await call('POST', '/api/store/purchase', b.token, { productId: 'pack_ottoman_23', purchaseToken: 'tok-2' });
  if (!bought.owned.includes('ottoman:3')) throw new Error('pack 2+3 not granted');
  console.log('ok: purchases grant levels');
  // the 10+1 army: a seat takes an owned roster ruler of its state (Yavuz = the old ottoman:1), never one not owned
  {
    const seat = await call('POST', `/api/games/${first.id}/seat`, b.token, { civId: 'ottoman', rulerId: 'ottoman.yavuz-sultan-selim' });
    const me = seat.seats.find((x: any) => x.isYou);
    if (me.rulerId !== 'ottoman.yavuz-sultan-selim' || me.ruler !== 0) throw new Error(`roster ruler should sit: ${JSON.stringify(me)}`);
    await expectFail('a roster ruler not owned', () => call('POST', `/api/games/${first.id}/seat`, b.token, { civId: 'ottoman', rulerId: 'ottoman.osman-qazi' }), 'səndə yoxdur');
    await expectFail('a roster ruler of another state', () => call('POST', `/api/games/${first.id}/seat`, b.token, { civId: 'rome', rulerId: 'ottoman.yavuz-sultan-selim' }), 'səndə yoxdur');
    console.log('ok: a seat leads with an owned roster ruler (10+1 army)');
  }
  // Play Integrity: with no service account configured, the endpoint answers configured:false (never blocks)
  {
    const iv = await call('POST', '/api/integrity', b.token, { token: 'dummy' });
    if (iv.ok !== true || iv.configured !== false) throw new Error('integrity endpoint should answer configured:false when unset');
    await expectFail('integrity needs auth', () => call('POST', '/api/integrity', undefined, { token: 'x' }), 'Qeydiyyat');
    console.log('ok: Play Integrity endpoint (not configured → never blocks)');
  }
  let sign79 = '';
  // itch.io: the game gets a purchase link, itch calls back with a signed JWT, the level is granted once
  {
    const crypto = await import('node:crypto');
    const sign = (o: object) => {
      const h = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
      const b = Buffer.from(JSON.stringify(o)).toString('base64url');
      return `${h}.${b}.${crypto.createHmac('sha256', 'itch-test-secret').update(`${h}.${b}`).digest('base64url')}`;
    };
    const link = await call('POST', '/api/store/itch-url', b.token, { productId: 'king_rome_1' });
    const meta = decodeURIComponent(new URL(link.url).searchParams.get('metadata')!);
    if (!link.url.includes('external_product_id=king_rome_1')) throw new Error('itch link without product');
    const metaPayload = JSON.parse(Buffer.from(meta.split('.')[1], 'base64url').toString());
    const jwt = sign({ purchase_id: 77, external_id: 'king_rome_1', metadata: metaPayload, exp: Math.floor(Date.now() / 1000) + 600 });
    const r1 = await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(jwt));
    if (!r1.ok || !(await call('GET', '/api/me', b.token)).owned.includes('rome:1')) throw new Error('itch purchase not granted');
    const r2 = await (await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(jwt))).text();
    if (!r2.includes('Artıq alınıb')) throw new Error('itch purchase claimed twice');
    const forged = jwt.slice(0, -4) + 'AAAA';
    if ((await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(forged))).status !== 400) throw new Error('forged itch JWT accepted');
    console.log('ok: itch.io purchase link, redeem once, forged rejected');
    // country prices: the market comes from the country, a cheaper sub-product than the link's gets nothing
    // on itch the Turkic states (Azerbaijan included) pay the standard price, every other country +50%
    const mk = await (await fetch(base + '/api/store/market', { headers: { 'cf-ipcountry': 'AZ' } })).json();
    if (mk.market !== 'world') throw new Error('itch market for AZ is not the standard one');
    const hi = await (await fetch(base + '/api/store/market', { headers: { 'cf-ipcountry': 'US' } })).json();
    if (hi.market !== 'high') throw new Error('itch market not from country');
    for (const [c, want] of [['TR', 'world'], ['KZ', 'world'], ['BR', 'high'], ['DE', 'high']]) {
      const m = await (await fetch(base + '/api/store/market', { headers: { 'cf-ipcountry': c } })).json();
      if (m.market !== want) throw new Error(`itch market for ${c}: ${m.market}, want ${want}`);
    }
    const us = await (await fetch(base + '/api/store/itch-url', { method: 'POST', headers: { 'content-type': 'application/json', authorization: `Bearer ${b.token}`, 'cf-ipcountry': 'US' }, body: JSON.stringify({ productId: 'king_rome_2' }) })).json();
    if (!us.url.includes('external_product_id=king_rome_2_high')) throw new Error('itch link not for the high market');
    const usMeta = JSON.parse(Buffer.from(decodeURIComponent(new URL(us.url).searchParams.get('metadata')!).split('.')[1], 'base64url').toString());
    const cheap = sign({ purchase_id: 78, external_id: 'king_rome_2', metadata: usMeta, exp: Math.floor(Date.now() / 1000) + 600 });
    if ((await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(cheap))).status !== 400) throw new Error('cheaper itch sub-product accepted');
    if ((await call('GET', '/api/me', b.token)).owned.includes('rome:2')) throw new Error('cheaper itch sub-product granted');
    const fair = sign79 = sign({ purchase_id: 79, external_id: 'king_rome_2_high', metadata: usMeta, exp: Math.floor(Date.now() / 1000) + 600 });
    const r3 = await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(fair));
    if (!r3.ok || !(await call('GET', '/api/me', b.token)).owned.includes('rome:2')) throw new Error('itch high-market purchase not granted');
    console.log('ok: itch.io country prices, cheaper sub-product rejected');
  }
  const meB = await call('GET', '/api/me', b.token);
  await call('POST', `/api/admin/users/${meB.id}/gift`, a.token, { civId: 'mongols', level: 'all' });
  // a refunded purchase: its level leaves the account, other purchases and gifts stay
  await expectFail('non-admin cannot refund', () => call('POST', `/api/admin/users/${meB.id}/refund`, b.token, { token: 'itch:79' }), 'Admin');
  await call('POST', `/api/admin/users/${meB.id}/refund`, a.token, { token: 'itch:79' });
  {
    const own = (await call('GET', '/api/me', b.token)).owned as string[];
    if (own.includes('rome:2') || !own.includes('rome:1') || !own.includes('mongols:3')) throw new Error('refund took the wrong levels ' + own.join(','));
    const adm = await call('GET', `/api/admin/users/${meB.id}`, a.token);
    if (!adm.purchases.find((x: { token: string; revoked?: number }) => x.token === 'itch:79')?.revoked) throw new Error('refund not marked');
    // the same purchase cannot be redeemed again after the refund
    await fetch(base + '/api/store/itch-redeem?jwt=' + encodeURIComponent(sign79));
    if ((await call('GET', '/api/me', b.token)).owned.includes('rome:2')) throw new Error('refunded itch purchase redeemed again');
  }
  console.log('ok: refund takes the purchase back');
  await expectFail('non-admin cannot gift', () => call('POST', `/api/admin/users/${meB.id}/gift`, b.token, { civId: 'rome', level: 1 }), 'Admin');
  const meA = await call('GET', '/api/me', a.token);
  for (const id of [meA.id, meB.id]) await call('POST', `/api/admin/users/${id}/premium`, a.token, { premium: true });
  if (!(await call('GET', '/api/me', b.token)).premium) throw new Error('premium not set');
  await call('POST', '/api/me/session', b.token); await call('POST', '/api/me/ping', b.token, { seconds: 60 }); await call('POST', '/api/me/offline-game', b.token);
  const au = (await call('GET', '/api/admin/users', a.token)).find((x: { id: string }) => x.id === meB.id);
  if (au.sessions !== 1 || au.seconds !== 60 || au.offlineGames !== 1 || !au.premium) throw new Error('usage not counted ' + JSON.stringify(au));
  console.log('ok: gift, premium, usage counters');
  // reset: every player's Premium and admin gifts go (bought rulers stay); admins keep Premium
  {
    await call('POST', `/api/admin/users/${meB.id}/gift`, a.token, { civId: 'rome', level: 1 });
    const plan = await call('GET', '/api/admin/reset-gifts', a.token);
    const rb = plan.rows.find((r: any) => r.id === meB.id);
    if (!rb || !rb.premium || !rb.goes.includes('mongols:3') || rb.goes.includes('rome:1') || plan.rows.some((r: any) => r.id === meA.id)) throw new Error('reset plan wrong ' + JSON.stringify(rb));
    await expectFail('non-admin cannot reset', () => call('POST', '/api/admin/reset-gifts', b.token, { confirm: 'SIFIRLA' }), 'Admin');
    await expectFail('reset needs the word', () => call('POST', '/api/admin/reset-gifts', a.token, {}), 'SIFIRLA');
    const before = (await call('GET', '/api/me', b.token)).owned as string[];
    await call('POST', '/api/admin/reset-gifts', a.token, { confirm: 'SIFIRLA' });
    const after = await call('GET', '/api/me', b.token);
    if (after.premium || after.owned.some((k: string) => k.startsWith('mongols:')) || !after.owned.includes('rome:1') || !before.includes('rome:1')) throw new Error('reset wrong ' + JSON.stringify(after.owned));
    if (!(await call('GET', '/api/me', a.token)).premium) throw new Error('admin lost premium');
    if ((await call('GET', '/api/admin/reset-gifts', a.token)).players !== 0) throw new Error('reset left something');
    // give B Premium again for the rest of the test
    await call('POST', `/api/admin/users/${meB.id}/premium`, a.token, { premium: true });
  }
  console.log('ok: reset of Premium and gifts');
  // update notice: the build on Google Play is set by an admin and read by every game
  if ((await call('GET', '/api/app-version')).android !== 0) throw new Error('Play build should start at 0');
  await expectFail('non-admin cannot set the Play build', () => call('POST', '/api/admin/app-version', b.token, { android: 5 }), 'Admin');
  await call('POST', '/api/admin/app-version', a.token, { android: 2117 });
  if ((await call('GET', '/api/app-version')).android !== 2117) throw new Error('Play build not saved');
  console.log('ok: app version (update notice)');
  // the mailbox: the welcome letter, an admin's Qut gift taken once, a reward cannot be deleted before
  const box0 = await call('GET', '/api/mail', b.token);
  if (!box0.mail.some((m: any) => m.kind === 'system' && m.key && m.params?.name) || box0.unread < 1) throw new Error('welcome letter missing ' + JSON.stringify(box0));
  await expectFail('mail: only admins send', () => call('POST', '/api/admin/mail', b.token, { to: 'all', title: 'x' }), 'Admin');
  const bid = (await call('GET', '/api/me', b.token)).id;
  await call('POST', '/api/admin/mail', a.token, { to: bid, title: 'Bağışla', body: 'Server xətası üçün', qut: 150 });
  const box1 = await call('GET', '/api/mail', b.token);
  const gift = box1.mail.find((m: any) => m.title === 'Bağışla');
  if (!gift || gift.kind !== 'reward' || gift.qut !== 150 || box1.rewards !== 1) throw new Error('gift letter wrong ' + JSON.stringify(box1));
  await expectFail('mail: reward not deleted before taken', () => call('POST', '/api/mail/delete', b.token, { id: gift.id }), 'mükafatı götür');
  const before = (await call('GET', '/api/wallet', b.token)).qut;
  const took = await call('POST', '/api/mail/claim', b.token, { id: gift.id });
  if (took.got !== 150 || took.wallet.qut !== before + 150) throw new Error('claim did not credit ' + JSON.stringify(took.wallet?.qut) + ' vs ' + before);
  await expectFail('mail: taken once', () => call('POST', '/api/mail/claim', b.token, { id: gift.id }), 'mükafat yoxdur');
  const all = await call('POST', '/api/mail/claim-all', b.token);
  if (all.got !== 0) throw new Error('claim-all took again');
  const del = await call('POST', '/api/mail/delete', b.token, { id: gift.id });
  if (del.mail.some((m: any) => m.id === gift.id)) throw new Error('letter not deleted');
  console.log('ok: mailbox');
  // waiting room: change my state and ruler, the host changes the settings, add a friend, leave
  const room = await call('POST', '/api/games', a.token, { civId: 'mamluk', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0 });
  await call('POST', '/api/games/join', b.token, { code: room.code, civId: 'aztec' });
  await expectFail('seat: state taken', () => call('POST', `/api/games/${room.id}/seat`, b.token, { civId: 'mamluk' }), 'artıq seçilib');
  const moved = await call('POST', `/api/games/${room.id}/seat`, b.token, { civId: 'zulu', ruler: 0 });
  if (!moved.seats.some((x: any) => x.isYou && x.civId === 'zulu' && x.ruler === 0)) throw new Error('seat change failed');
  await expectFail('settings: only the host', () => call('POST', `/api/games/${room.id}/settings`, b.token, { maxHumans: 4 }), 'yalnız');
  const set = await call('POST', `/api/games/${room.id}/settings`, a.token, { maxHumans: 4, mapType: 'archipelago' });
  if (set.settings.maxHumans !== 4 || set.settings.mapType !== 'archipelago' || set.settings.sizeId !== 'small') throw new Error('settings change failed');
  const seen = await call('GET', `/api/games/${room.id}`, a.token);
  if (!seen.seats.some((x: any) => x.isYou && x.host)) throw new Error('host state missing ' + JSON.stringify(seen.seats));
  // "Hazıram" and the quick messages: a preset phrase or an emoji by index, never free text
  const rdy = await call('POST', `/api/games/${room.id}/ready`, b.token, { ready: true });
  if (!rdy.seats.some((x: any) => x.isYou && x.ready) || !rdy.seats.some((x: any) => x.host && x.ready)) throw new Error('ready failed ' + JSON.stringify(rdy.seats));
  const unr = await call('POST', `/api/games/${room.id}/ready`, b.token, { ready: false });
  if (unr.seats.some((x: any) => x.isYou && x.ready)) throw new Error('unready failed');
  const said = await call('POST', `/api/games/${room.id}/say`, b.token, { kind: 'p', i: 0 });
  if (said.talk?.length !== 1 || said.talk[0].kind !== 'p' || said.talk[0].i !== 0 || !said.talk[0].isYou) throw new Error('say failed ' + JSON.stringify(said.talk));
  await expectFail('say: too soon', () => call('POST', `/api/games/${room.id}/say`, b.token, { kind: 'e', i: 1 }), 'gözlə');
  await expectFail('say: no free text', () => call('POST', `/api/games/${room.id}/say`, a.token, { kind: 'p', i: 99 }), 'mesaj yoxdur');
  await expectFail('say: no free text (text)', () => call('POST', `/api/games/${room.id}/say`, a.token, { text: 'salam' }), 'mesaj yoxdur');
  const heard = await call('POST', `/api/games/${room.id}/say`, a.token, { kind: 'e', i: 3 });
  if (heard.talk?.length !== 2 || heard.talk[1].kind !== 'e' || JSON.stringify(heard.talk).includes('userId')) throw new Error('talk list wrong ' + JSON.stringify(heard.talk));
  console.log('ok: ready / quick messages');
  await call('POST', `/api/games/${room.id}/leave`, b.token);
  if ((await call('GET', `/api/games/${room.id}`, a.token)).seats.length !== 1) throw new Error('leave failed');
  if ((await call('GET', `/api/games/${room.id}`, a.token)).talk.length !== 1) throw new Error('quick messages of who left stayed');
  // the room takes as many people as the map (bots included): small 4, massive 16
  const big = await call('POST', '/api/games', a.token, { civId: 'rome', sizeId: 'massive', aiCount: 0, maxHumans: 16, turnSeconds: 0 });
  if (big.settings.maxHumans !== 16) throw new Error('massive map should take 16 people, got ' + big.settings.maxHumans);
  const tiny = await call('POST', '/api/games', a.token, { civId: 'persia', sizeId: 'small', aiCount: 0, maxHumans: 9, turnSeconds: 0 });
  if (tiny.settings.maxHumans !== 4) throw new Error('small map should take 4 people, got ' + tiny.settings.maxHumans);
  await call('POST', `/api/games/${big.id}/leave`, a.token);
  await call('POST', `/api/games/${tiny.id}/leave`, a.token);
  console.log('ok: room size by map');
  console.log('ok: room seat / settings / leave');
  const g = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
  // private by default: not in the open lobby
  if ((await call('GET', '/api/lobby', b.token)).some((x: { id: string }) => x.id === g.id)) throw new Error('private game listed in the lobby');
  const pub = await call('POST', '/api/games', a.token, { civId: 'mongols', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0, visibility: 'public' });
  const open = await call('GET', '/api/lobby', b.token);
  if (!open.some((x: { id: string; host: string }) => x.id === pub.id && x.host)) throw new Error('public game missing from the lobby');
  if ((await call('GET', '/api/lobby', a.token)).some((x: { id: string }) => x.id === pub.id)) throw new Error('own game listed in my lobby');
  await call('POST', '/api/games/join', b.token, { code: pub.code, civId: 'china' });
  if ((await call('GET', '/api/lobby', b.token)).some((x: { id: string }) => x.id === pub.id)) throw new Error('full game still listed');
  console.log('ok   open lobby: public listed, private and full hidden');
  // the games list: a hidden room with a name and a password shows with a lock and no code
  let nameErr = '';
  try { await call('POST', '/api/games', a.token, { civId: 'egypt', sizeId: 'small', maxHumans: 2, name: 'x<script>', visibility: 'public' }); } catch (e) { nameErr = String(e); }
  if (!nameErr.includes('Otaq adı')) throw new Error('a room name with <> should be refused: ' + nameErr);
  let passErr = '';
  try { await call('POST', '/api/games', a.token, { civId: 'egypt', sizeId: 'small', maxHumans: 2, visibility: 'private', password: 'abc' }); } catch (e) { passErr = String(e); }
  if (!passErr.includes('şifrəsi')) throw new Error('a 3-letter room password should be refused: ' + passErr);
  const hid = await call('POST', '/api/games', a.token, { civId: 'egypt', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0, visibility: 'private', name: '  Bozqurdlar   1 ', password: 'qurd123' });
  if (hid.settings.name !== 'Bozqurdlar 1' || !hid.locked || 'passHash' in hid) throw new Error('hidden room summary wrong: ' + JSON.stringify(hid));
  const roomList = await call('GET', '/api/rooms', b.token);
  const lr = roomList.find((x: { id: string }) => x.id === hid.id);
  if (!lr || !lr.locked || lr.code || lr.name !== 'Bozqurdlar 1' || lr.seats !== 1 || JSON.stringify(lr).includes('scrypt')) throw new Error('hidden room in the list wrong: ' + JSON.stringify(lr));
  if (roomList.some((x: { id: string }) => x.id === g.id)) throw new Error('a hidden room without a password must stay off the list');
  if ((await call('GET', '/api/lobby', b.token)).some((x: { id: string }) => x.id === hid.id)) throw new Error('hidden room in the old open lobby');
  let wrong = '';
  try { await call('POST', `/api/rooms/${hid.id}/unlock`, b.token, { password: 'qurd12' }); } catch (e) { wrong = String(e); }
  if (!wrong.includes('səhvdir')) throw new Error('a wrong room password should be refused: ' + wrong);
  const un = await call('POST', `/api/rooms/${hid.id}/unlock`, b.token, { password: 'qurd123' });
  if (un.code !== hid.code) throw new Error('the right password should answer the room code');
  // the host opens the room: the lock goes, the code shows
  const opened = await call('POST', `/api/games/${hid.id}/settings`, a.token, { visibility: 'public' });
  if (opened.locked) throw new Error('a public room keeps no password');
  const lr2 = (await call('GET', '/api/rooms', b.token)).find((x: { id: string }) => x.id === hid.id);
  if (!lr2 || lr2.locked || lr2.code !== hid.code) throw new Error('an opened room should show its code: ' + JSON.stringify(lr2));
  await call('POST', `/api/games/${hid.id}/leave`, a.token);
  console.log('ok   games list: names, hidden rooms with a password, unlock, opening a room');
  // a room that allows the same state twice: both sit with it, the game starts, the colours differ
  const same = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0, sameCivs: true, visibility: 'public' });
  if (!same.settings.sameCivs) throw new Error('sameCivs not kept');
  await call('POST', '/api/games/join', b.token, { code: same.code, civId: 'ottoman' });
  let sameErr = '';
  try { await call('POST', `/api/games/${same.id}/settings`, a.token, { sameCivs: false }); } catch (e) { sameErr = String(e); }
  if (!sameErr.includes('eyni dövlətlə')) throw new Error('each-state-once must wait while two sit with one: ' + sameErr);
  const fullRoom = (await call('GET', '/api/rooms', c0.token)).find((x: { id: string }) => x.id === same.id);
  if (!fullRoom || !fullRoom.full) throw new Error('a full waiting room should be listed as full: ' + JSON.stringify(fullRoom));
  await call('POST', `/api/games/${same.id}/start`, a.token);
  const ss = await call('GET', `/api/games/${same.id}/state`, a.token);
  const twins = ss.view.players.filter((p: { civId: string }) => p.civId === 'ottoman');
  if (twins.length !== 2 || twins[0].color === twins[1].color) throw new Error('two Ottoman players with their own colours expected: ' + JSON.stringify(twins.map((p: { color: string }) => p.color)));
  if (ss.view.players.some((p: { civId: string; isAI: boolean }) => p.isAI && p.civId === 'ottoman')) throw new Error('the computer took a state already taken');
  const started = (await call('GET', '/api/rooms', c0.token)).find((x: { id: string }) => x.id === same.id);
  if (!started || started.status !== 'playing' || started.code) throw new Error('a started game should be listed as being played, without its code: ' + JSON.stringify(started));
  console.log('ok   same state twice: allowed by the room, own colours; full and started rooms listed');
  console.log('code', g.code);
  let err = '';
  try { await call('POST', '/api/games/join', b.token, { code: g.code, civId: 'ottoman' }); } catch (e) { err = String(e); }
  console.log('same civ rejected:', err.includes('artıq seçilib'));
  await call('POST', '/api/games/join', b.token, { code: g.code, civId: 'safavid' });
  await call('POST', `/api/games/${g.id}/start`, a.token);
  for (let round = 1; round <= 4; round++) {
    const sa = await call('GET', `/api/games/${g.id}/state`, a.token);
    const sb = await call('GET', `/api/games/${g.id}/state`, b.token);
    if (sa.view.round !== round) throw new Error('round mismatch ' + sa.view.round);
    // fog: player A must not see B's resources
    const pb = sa.view.players.find((p: { id: string }) => p.id === sb.me);
    if (pb.resources.food !== 0) throw new Error('rival resources leaked');
    const king = Object.values(sa.view.units).find((u: any) => u.owner === sa.me && u.type === 'king') as any;
    await call('POST', `/api/games/${g.id}/orders`, a.token, { round, orders: round === 1 ? [{ kind: 'trainVillager', cityId: Object.values(sa.view.cities).find((c: any) => c.owner === sa.me)!['id'] }] : [] });
    const mid = await call('GET', `/api/games/${g.id}/state`, a.token);
    console.log(`round ${round}: A submitted=${mid.submitted}, waiting for`, mid.waitingFor, 'king at', king?.x, king?.y);
    if (round === 1) {
      // take the orders back, then send them again
      const back = await call('POST', `/api/games/${g.id}/orders/withdraw`, a.token, { round });
      const undone = await call('GET', `/api/games/${g.id}/state`, a.token);
      if (back.orders.length !== 1 || undone.submitted) throw new Error('withdraw did not return the orders');
      console.log('  withdraw ok: orders back, submitted =', undone.submitted);
      await call('POST', `/api/games/${g.id}/orders`, a.token, { round, orders: back.orders });
    }
    await call('POST', `/api/games/${g.id}/orders`, b.token, { round, orders: [] });
    const after = await call('GET', `/api/games/${g.id}/state?since=${round}`, a.token);
    console.log(`  -> now round ${after.view.round}, replay frames ${after.replay?.frames.length}, villagers ${after.view.players.find((p: any) => p.id === after.me).villagers}`);
  }
  const list = await call('GET', '/api/games', b.token);
  console.log('B games', list.length, list[0].status, 'yourTurn', list[0].yourTurn);
  // friends: request, accept, invite to a lobby game, profile numbers
  await expectFail('unknown friend', () => call('POST', '/api/friends/request', a.token, { name: 'yoxdur' }), 'tapılmadı');
  await expectFail('self friend', () => call('POST', '/api/friends/request', a.token, { name: 'ramil' }), 'Özünü');
  await call('POST', '/api/friends/request', a.token, { name: 'dost' });
  const fb = await call('GET', '/api/friends', b.token);
  if (fb.incoming.length !== 1 || fb.incoming[0].name !== 'Ramil') throw new Error('request not delivered');
  await call('POST', '/api/friends/accept', b.token, { id: fb.incoming[0].id });
  const fa = await call('GET', '/api/friends', a.token);
  if (fa.friends.length !== 1 || !fa.friends[0].online) throw new Error('friendship not made');
  const lob = await call('POST', '/api/games', a.token, { civId: 'rome', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0, mapType: 'archipelago', winMode: 'conquest' });
  await call('POST', `/api/games/${lob.id}/invite`, a.token, { friendId: fa.friends[0].id });
  const inv = await call('GET', '/api/friends', b.token);
  if (inv.invites.length !== 1 || inv.invites[0].code !== lob.code) throw new Error('invite missing');
  await call('POST', '/api/games/join', b.token, { code: lob.code, civId: 'china' });
  if ((await call('GET', '/api/friends', b.token)).invites.length) throw new Error('invite not cleared after joining');
  const me = await call('GET', '/api/me', a.token);
  console.log('friends ok, profile', me.stats);
  await call('POST', '/api/friends/remove', b.token, { id: fb.incoming[0].id });
  if ((await call('GET', '/api/friends', a.token)).friends.length) throw new Error('friend not removed');
  console.log('ok: friends + invites');
  // team mode: two humans in one alliance against the computer
  const tg = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0, teamSize: 2 });
  if (tg.settings.teamSize !== 2 || tg.teams !== 1) throw new Error('team mode not set');
  await call('POST', '/api/games/join', b.token, { code: tg.code, civId: 'safavid' });
  const picked = await call('POST', `/api/games/${tg.id}/team`, b.token, { team: 0 });
  if (picked.seats.find((x: any) => x.isYou).team !== 0) throw new Error('team pick lost');
  await expectFail('no such team', () => call('POST', `/api/games/${tg.id}/team`, b.token, { team: 5 }), 'yoxdur');
  await call('POST', `/api/games/${tg.id}/start`, a.token);
  const ts = await call('GET', `/api/games/${tg.id}/state`, a.token);
  const rels = ts.view.diplomacy?.relations ?? {};
  const humansIds = ts.view.players.filter((p: any) => !p.isAI).map((p: any) => p.id).sort();
  if (rels[humansIds.join('|')] !== 'alliance') throw new Error('teammates not allied: ' + JSON.stringify(rels));
  console.log('ok: team mode');
  // diplomacy modes: İttifaqsız drops teams; İttifaq starts with Elçilik and Andlaşma
  const ng = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0, teamSize: 2, diplomacyMode: 'noAlliance' });
  if (ng.settings.diplomacyMode !== 'noAlliance' || ng.settings.teamSize) throw new Error('İttifaqsız: mode not set or teams kept');
  const ag = await call('POST', '/api/games', a.token, { civId: 'ottoman', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0, diplomacyMode: 'alliance' });
  await call('POST', '/api/games/join', b.token, { code: ag.code, civId: 'safavid' });
  await call('POST', `/api/games/${ag.id}/start`, a.token);
  const av = (await call('GET', `/api/games/${ag.id}/state`, a.token)).view;
  if (av.diplomacyMode !== 'alliance' || !av.players.find((p: any) => !p.isAI).techs?.includes('covenant')) throw new Error('İttifaq: alliance techs not open');
  console.log('ok: diplomacy modes');
  // turn order rolled by the server, the same for everyone, fixed all game
  const og = await call('POST', '/api/games', a.token, { civId: 'rome', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
  await call('POST', '/api/games/join', b.token, { code: og.code, civId: 'china' });
  await call('POST', `/api/games/${og.id}/start`, a.token);
  const oa = await call('GET', `/api/games/${og.id}/state`, a.token);
  const ob = await call('GET', `/api/games/${og.id}/state`, b.token);
  if (!oa.view.turnOrder || oa.view.turnOrder.length !== 3 || oa.view.turnOrder.join() !== ob.view.turnOrder.join()) throw new Error('turn order missing or different');
  const nums = oa.view.turnOrder.map((id: string) => oa.view.turnDraw[id]);
  if (nums.join() !== '1,2,3' || JSON.stringify(oa.view.turnDraw) !== JSON.stringify(ob.view.turnDraw)) throw new Error('drawn numbers wrong: ' + JSON.stringify(oa.view.turnDraw));
  console.log('ok: server draws the order', oa.view.turnOrder.join(' '), JSON.stringify(oa.view.turnDraw));
  // B goes silent: after 3 rounds (2-second timer) A may hand B's seat to the computer
  await expectFail('replace an active player', () => call('POST', `/api/games/${og.id}/replace-with-bot`, a.token, { playerId: ob.me }), 'hələ oyundadır');
  // play the rest with a short timer so B's silence closes the rounds
  const tg2 = await call('POST', '/api/games', a.token, { civId: 'rome', sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 2 });
  await call('POST', '/api/games/join', b.token, { code: tg2.code, civId: 'china' });
  await call('POST', `/api/games/${tg2.id}/start`, a.token);
  const ta = await call('GET', `/api/games/${tg2.id}/state`, a.token);
  const bId = ta.view.players.find((p: any) => p.id !== ta.me).id;
  for (let r = 1; r <= 3; r++) {
    await call('POST', `/api/games/${tg2.id}/orders`, a.token, { round: r, orders: [] });
    for (let k = 0; k < 40 && (await call('GET', `/api/games/${tg2.id}/state`, a.token)).view.round === r; k++) await sleep(250);
  }
  const awayNow = await call('GET', `/api/games/${tg2.id}/state`, a.token);
  if (!awayNow.away.includes(bId)) throw new Error('silent player not marked away: ' + JSON.stringify(awayNow.away));
  // only the room's owner (A) may do it: B, a joiner, cannot put A out
  await expectFail('a joiner hands the host to the computer', () => call('POST', `/api/games/${tg2.id}/replace-with-bot`, b.token, { playerId: ta.me }), 'yalnız otağı quran');
  await call('POST', `/api/games/${tg2.id}/replace-with-bot`, a.token, { playerId: bId });
  const botted = await call('GET', `/api/games/${tg2.id}/state`, b.token);
  if (botted.view.players.find((p: any) => p.id === bId).controlledBy !== 'bot') throw new Error('seat not handed to the computer');
  await expectFail('bot seat cannot send orders', () => call('POST', `/api/games/${tg2.id}/orders`, b.token, { round: botted.view.round, orders: [] }), 'kompüter idarə edir');
  // with B on the computer the round closes as soon as A sends
  const rr = botted.view.round;
  await call('POST', `/api/games/${tg2.id}/orders`, a.token, { round: rr, orders: [] });
  if ((await call('GET', `/api/games/${tg2.id}/state`, a.token)).view.round !== rr + 1) throw new Error('bot seat still blocks the round');
  await call('POST', `/api/games/${tg2.id}/take-back`, b.token);
  const back = await call('GET', `/api/games/${tg2.id}/state`, b.token);
  if (back.view.players.find((p: any) => p.id === bId).controlledBy !== 'human' || !back.waitingFor.length) throw new Error('take back failed');
  console.log('ok: replace-with-bot + take back');
  // "Təslim ol": the seat goes to the computer for good; when only one person is left playing, they win.
  // Own accounts (not A): A's played-games count is checked further down.
  {
    const s1 = await signup('Besinci', 'besinci@example.com', 'parol555');
    const s2 = await signup('Altinci', 'altinci@example.com', 'parol666');
    const s3 = await signup('Yeddinci', 'yeddinci@example.com', 'parol777');
    for (const [u, k] of [[s1, 'japan'], [s2, 'china'], [s3, 'rome']] as const) await call('POST', '/api/store/purchase', u.token, { productId: `king_${k}_1`, purchaseToken: `tok-${k}` });
    const sg = await call('POST', '/api/games', s1.token, { civId: 'japan', sizeId: 'small', aiCount: 1, maxHumans: 2, turnSeconds: 0 });
    await call('POST', '/api/games/join', s2.token, { code: sg.code, civId: 'china' });
    await call('POST', `/api/games/${sg.id}/start`, s1.token);
    const sa = await call('GET', `/api/games/${sg.id}/state`, s1.token);
    const sb = await call('GET', `/api/games/${sg.id}/state`, s2.token);
    const chk = await call('GET', `/api/games/${sg.id}/surrender`, s2.token);
    if (chk.counts !== false || chk.minMinutes !== 15 || chk.minutesLeft < 14) throw new Error('surrender check at the start: ' + JSON.stringify(chk));
    const r = await call('POST', `/api/games/${sg.id}/surrender`, s2.token);
    if (!r.over) throw new Error('2 people, one surrenders: the game should end');
    const end = await call('GET', `/api/games/${sg.id}/state`, s1.token);
    const bp = end.view.players.find((p: any) => p.id === sb.me);
    if (!end.view.over || end.view.winner !== sa.me || !bp.surrendered || bp.controlledBy !== 'bot') throw new Error('surrender: wrong end ' + JSON.stringify({ over: end.view.over, winner: end.view.winner, b: bp }));
    await expectFail('surrender in a finished game', () => call('POST', `/api/games/${sg.id}/surrender`, s1.token), 'bitib');
    // three people: the first to give up leaves the game going; the second one leaves the winner
    const tg3 = await call('POST', '/api/games', s1.token, { civId: 'japan', sizeId: 'small', aiCount: 0, maxHumans: 3, turnSeconds: 0 });
    await call('POST', '/api/games/join', s2.token, { code: tg3.code, civId: 'china' });
    await call('POST', '/api/games/join', s3.token, { code: tg3.code, civId: 'rome' });
    await call('POST', `/api/games/${tg3.id}/start`, s1.token);
    const ca = await call('GET', `/api/games/${tg3.id}/state`, s3.token);
    const r1 = await call('POST', `/api/games/${tg3.id}/surrender`, s2.token);
    if (r1.over) throw new Error('3 people, one surrenders: the game must go on');
    await expectFail('a surrendered player takes back', () => call('POST', `/api/games/${tg3.id}/take-back`, s2.token), 'Təslim olmusan');
    // a reconnect must not hand a surrendered seat back either
    {
      const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws?token=${s2.token}`);
      await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = () => fail(new Error('websocket failed')); });
      await sleep(300);
      const after = await call('GET', `/api/games/${tg3.id}/state`, s3.token);
      const gaveUp = after.view.players.find((p: any) => p.surrendered);
      ws.close();
      if (!gaveUp || gaveUp.controlledBy !== 'bot') throw new Error('reconnect took a surrendered seat back from the computer');
      console.log('ok: reconnect keeps a surrendered seat with the computer');
    }
    await expectFail('a surrendered seat sends orders', () => call('POST', `/api/games/${tg3.id}/orders`, s2.token, { round: 1, orders: [] }), 'kompüter idarə edir');
    const r2 = await call('POST', `/api/games/${tg3.id}/surrender`, s1.token);
    if (!r2.over) throw new Error('two of three surrendered: the game should end');
    const end3 = await call('GET', `/api/games/${tg3.id}/state`, s3.token);
    if (!end3.view.over || end3.view.winner !== ca.me) throw new Error('the last person playing did not win: ' + end3.view.winner);
    console.log('ok: surrender — seat to the computer for good, the last one playing wins');
  }
  await expectFail('replace yourself', () => call('POST', `/api/games/${og.id}/replace-with-bot`, a.token, { playerId: oa.me }), 'Öz yerini');
  const oc = await call('GET', `/api/games/${og.id}/state`, a.token);
  if (oc.view.turnOrder.join() !== oa.view.turnOrder.join()) throw new Error('turn order changed');
  console.log('ok: order unchanged after 3 rounds; away:', oc.away);
  // Fair turn order online (docs/fair-turn-order.md): the server's saved schedule, the same for every seat,
  // one step per round however often (or however many at once) a round is sent, kept across a restart;
  // a knock-out mid-cycle starts a new schedule and a reconnect never brings that ruler back.
  {
    const fg = await call('POST', '/api/games', a.token, { civId: 'rome', sizeId: 'small', aiCount: 2, maxHumans: 2, turnSeconds: 0 });
    await call('POST', '/api/games/join', b.token, { code: fg.code, civId: 'china' });
    await call('POST', `/api/games/${fg.id}/start`, a.token);
    const heard: Record<string, any[]> = { a: [], b: [] };
    const listen = (who: 'a' | 'b', token: string) => new Promise<WebSocket>((ok, fail) => {
      const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws?token=${token}`);
      ws.onmessage = (e) => { const m = JSON.parse(String(e.data)); if (m.type === 'game' && m.id === fg.id) heard[who].push(m); };
      ws.onopen = () => ok(ws);
      ws.onerror = () => fail(new Error('websocket failed'));
    });
    const wsA = await listen('a', a.token);
    const wsB = await listen('b', b.token);
    const ids = (v: any) => turnOrder(v).map((p) => p.id).join();
    const send = (token: string, round: number) => call('POST', `/api/games/${fg.id}/orders`, token, { round, orders: [] });
    const va = await call('GET', `/api/games/${fg.id}/state`, a.token);
    const vb = await call('GET', `/api/games/${fg.id}/state`, b.token);
    const plan = va.view.turnPlan;
    if (!plan || plan.rows.length !== 8 || JSON.stringify(plan) !== JSON.stringify(vb.view.turnPlan)) throw new Error('fair order: schedule missing or different per seat');
    if (ids(va.view) !== plan.rows[0].join() || ids(vb.view) !== plan.rows[0].join()) throw new Error('fair order: round 1 is not row 1');
    // round 1: A twice, then A and B together, B twice: the round is played once
    await send(a.token, 1);
    await send(a.token, 1);
    await Promise.all([send(b.token, 1), send(b.token, 1), send(a.token, 1)].map((x) => x.catch((e) => e)));
    const v2 = await call('GET', `/api/games/${fg.id}/state`, a.token);
    if (v2.view.round !== 2 || ids(v2.view) !== plan.rows[1].join() || JSON.stringify(v2.view.turnPlan) !== JSON.stringify(plan)) throw new Error(`fair order: duplicate round moved the schedule (round ${v2.view.round})`);
    await expectFail('fair order: a played round sent again is refused', () => send(b.token, 1), 'artıq bitib');
    // round 2: both at once
    await Promise.all([send(a.token, 2), send(b.token, 2)]);
    const v3 = await call('GET', `/api/games/${fg.id}/state`, a.token);
    if (v3.view.round !== 3 || ids(v3.view) !== plan.rows[2].join()) throw new Error('fair order: round 3 is not row 3');
    await sleep(400);
    const lastA = heard.a[heard.a.length - 1], lastB = heard.b[heard.b.length - 1];
    if (!lastA || JSON.stringify(lastA) !== JSON.stringify(lastB) || lastA.round !== 3 || lastA.order.join() !== plan.rows[2].join()) throw new Error('fair order: seats heard different events ' + JSON.stringify([lastA, lastB]));
    if (heard.a.some((m, i) => i > 0 && m.rev <= heard.a[i - 1].rev)) throw new Error('fair order: event numbers do not grow');
    wsA.close();
    wsB.close();
    // restart in the middle of the cycle; meanwhile B loses every city (B is knocked out in round 3), and an
    // older game file loses its schedule (it must get one again on load)
    await sleep(1500);
    const stopped = new Promise((r) => srv.once('exit', r));
    srv.kill();
    await stopped;
    const file = path.join(dir, 'games', `${fg.id}.json`);
    const saved = JSON.parse(fs.readFileSync(file, 'utf8'));
    for (const c of Object.values<any>(saved.state.cities)) if (c.owner === vb.me) c.owner = va.me;
    fs.writeFileSync(file, JSON.stringify(saved));
    const oldFile = path.join(dir, 'games', `${og.id}.json`);
    const oldGame = JSON.parse(fs.readFileSync(oldFile, 'utf8'));
    delete oldGame.state.turnPlan;
    fs.writeFileSync(oldFile, JSON.stringify(oldGame));
    srv = startServer();
    await waitHealthy();
    const back = await call('GET', `/api/games/${fg.id}/state`, a.token);
    if (back.view.round !== 3 || JSON.stringify(back.view.turnPlan) !== JSON.stringify(plan) || ids(back.view) !== plan.rows[2].join()) throw new Error('fair order: not the same after a restart');
    const oldBack = await call('GET', `/api/games/${og.id}/state`, a.token);
    if (!oldBack.view.turnPlan || oldBack.view.turnPlan.start !== oldBack.view.round || ids(oldBack.view) !== oa.view.turnOrder.join()) throw new Error('fair order: older game file did not get its schedule on load');
    await Promise.all([send(a.token, 3), send(b.token, 3)]);
    const v4 = await call('GET', `/api/games/${fg.id}/state`, a.token);
    const due = plan.rows[3].filter((id: string) => id !== vb.me).join();
    const p4 = v4.view.turnPlan;
    if (v4.view.round !== 4 || v4.view.players.find((p: any) => p.id === vb.me).alive || p4.epoch !== 1 || p4.start !== 4 || p4.rows.length !== 6 || p4.rows.some((r: string[]) => r.includes(vb.me)) || ids(v4.view) !== due) throw new Error(`fair order: knock-out mid-cycle wrong: ${JSON.stringify({ round: v4.view.round, epoch: p4.epoch, start: p4.start, order: ids(v4.view), due })}`);
    // B comes back (websocket and take-back): still out of the game and out of the order
    const wsB2 = await listen('b', b.token);
    await sleep(300);
    await call('POST', `/api/games/${fg.id}/take-back`, b.token).catch(() => undefined);
    const v5 = await call('GET', `/api/games/${fg.id}/state`, b.token);
    const bp = v5.view.players.find((p: any) => p.id === vb.me);
    if (bp.alive || ids(v5.view).includes(vb.me)) throw new Error('fair order: reconnect brought a knocked-out ruler back');
    wsB2.close();
    console.log('ok: fair turn order online — same for every seat, duplicate and parallel rounds played once, restart mid-cycle, knock-out starts a new schedule, no return after reconnect, older file gets a schedule');
  }
  // achievements: kept on the server, earned only from games the server played or replayed itself
  {
    const c = await signup('Ucuncu', 'ucuncu@example.com', 'parol789');
    const fresh = await call('GET', '/api/achievements', c.token);
    if (fresh.games !== 0 || Object.keys(fresh.unlocked).length || fresh.queued !== 0) throw new Error('new account has achievements: ' + JSON.stringify(fresh));
    await expectFail('achievements need an account', () => call('GET', '/api/achievements'), 'Qeydiyyat');
    await expectFail('a title not earned', () => call('POST', '/api/achievements/profile', c.token, { title: 'kills_500' }), 'açılmayıb');
    await expectFail('a frame not earned', () => call('POST', '/api/achievements/profile', c.token, { frame: 'legendary' }), 'açılmayıb');
    const opts: NewGameOptions = { seed: 777, size: 12, mapType: 'pangea', winMode: 'score', scoreLimit: 3000, difficulty: 'easy', players: [{ civId: 'ottoman', isAI: false, ruler: 2 }, { civId: 'china', isAI: true, ruler: 0 }] };
    const { record, over } = offlineRecord(opts);
    if (!over) throw new Error('test game did not end');
    await expectFail('offline: ruler not owned', () => call('POST', '/api/achievements/offline', c.token, { record }), 'ruler not owned');
    await expectFail('offline: two people', () => call('POST', '/api/achievements/offline', a.token, { record: { ...record, opts: { ...opts, players: opts.players.map((p) => ({ ...p, isAI: false })) } } }), 'one person only');
    await expectFail('offline: 30-round mode', () => call('POST', '/api/achievements/offline', a.token, { record: { ...record, opts: { ...opts, winMode: 'rounds' } } }), 'bad win mode');
    await expectFail('offline: no record', () => call('POST', '/api/achievements/offline', a.token, {}), 'bad record');
    const statsBefore = (await call('GET', '/api/me', a.token)).stats;
    const sent = await call('POST', '/api/achievements/offline', a.token, { record });
    if (!sent.queued && !sent.duplicate) throw new Error('offline game not taken: ' + JSON.stringify(sent));
    let mine = await call('GET', '/api/achievements', a.token);
    for (let i = 0; i < 120 && !mine.unlocked.played_1; i++) { await sleep(250); mine = await call('GET', '/api/achievements', a.token); }
    if (!mine.unlocked.played_1 || !(mine.progress.played >= 1)) throw new Error('offline game not credited: ' + JSON.stringify(mine).slice(0, 400));
    const again = await call('POST', '/api/achievements/offline', a.token, { record });
    if (!again.duplicate) throw new Error('the same offline game was taken twice');
    const playedOnce = mine.progress.played;
    const statsAfter = (await call('GET', '/api/me', a.token)).stats;
    if (statsAfter.played !== statsBefore.played + 1) throw new Error(`profile did not count the offline game: ${JSON.stringify(statsBefore)} -> ${JSON.stringify(statsAfter)}`);
    // the server's own count of this game: the replay ends the same way as the game played here
    if (mine.queued !== 0) throw new Error('queue not emptied');
    console.log('ok: offline game replayed and credited once,', Object.keys(mine.unlocked).length, 'achievements');
    // persistence: a restart keeps every unlock and its time, and the same game still counts once
    const listBefore = (await call('GET', '/api/games', a.token)).map((g: { id: string; status: string }) => `${g.id}:${g.status}`).sort().join();
    const adminBefore = (await call('GET', '/api/admin/games', a.token)).length;
    // a finished game of other people, on disk only (finished games are not kept in RAM): the admin panel must still list it
    {
      const gd = path.join(dir, 'games');
      const src = fs.readdirSync(gd).find((f) => f.endsWith('.json'))!;
      const old = JSON.parse(fs.readFileSync(path.join(gd, src), 'utf8'));
      fs.writeFileSync(path.join(gd, 'smoke-over.json'), JSON.stringify({ ...old, id: 'smoke-over', code: 'ZZZZ', status: 'over', endedAt: Date.now(), state: undefined, hostId: 'ghost0',
        seats: old.seats.map((x: object, i: number) => ({ ...x, userId: 'ghost' + i })) }));
    }
    const exited = new Promise((r) => srv.once('exit', r));
    srv.kill();
    await exited;
    srv = startServer();
    await waitHealthy();
    // the game list comes from the game index (games-index.json): the same after a restart
    const listAfter = (await call('GET', '/api/games', a.token)).map((g: { id: string; status: string }) => `${g.id}:${g.status}`).sort().join();
    if (listAfter !== listBefore) throw new Error(`game list changed after a restart: ${listBefore} -> ${listAfter}`);
    // the admin panel lists every game on disk, finished ones too (they are not kept in RAM)
    const adminAfter = await call('GET', '/api/admin/games', a.token);
    if (adminAfter.length !== adminBefore + 1 || !adminAfter.some((g: { id: string; status: string }) => g.id === 'smoke-over' && g.status === 'over')) throw new Error(`admin game list after a restart: ${adminBefore} -> ${adminAfter.length}`);
    if (!fs.existsSync(path.join(dir, 'games-index.json'))) throw new Error('games-index.json not written');
    const later = await call('GET', '/api/achievements', a.token);
    for (const [id, at] of Object.entries(mine.unlocked)) if (later.unlocked[id] !== at) throw new Error(`unlock ${id} lost or changed after a restart`);
    if (later.progress.played !== playedOnce) throw new Error('played count changed after a restart');
    const statsLater = (await call('GET', '/api/me', a.token)).stats;
    if (statsLater.played !== statsAfter.played || statsLater.won !== statsAfter.won || statsLater.playing !== statsAfter.playing) throw new Error(`profile numbers changed after a restart: ${JSON.stringify(statsAfter)} -> ${JSON.stringify(statsLater)}`);
    if (!(await call('POST', '/api/achievements/offline', a.token, { record })).duplicate) throw new Error('offline game taken again after a restart');
    const shown = await call('POST', '/api/achievements/profile', a.token, { frame: 'bronze' });
    if (shown.profile.frame !== 'bronze') throw new Error('earned frame not set');
    console.log('ok: achievements kept across a restart, no double credit');
  }
  console.log('SMOKE OK');
} catch (e) {
  console.error('SMOKE FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
