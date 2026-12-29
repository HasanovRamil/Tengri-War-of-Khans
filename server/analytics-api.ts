// The admin analytics through the server: collection off and on, installations and sign-in, events once, roles
// (player / moderator / super admin), the audit log, controlled Qut changes, purchases and refunds, ad rewards and
// imported ad revenue, chests, rulers, reports and CSV, erasure. npx tsx analytics-api.ts
import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';

const PORT = 3996;
const base = `http://127.0.0.1:${PORT}`;
const SECRET = 'itch-analytics-secret';
const ADMIN_PATH = crypto.randomBytes(24).toString('hex');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-analytics-'));
const adKey = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
const ADMOB_TEST_KEYS = JSON.stringify({ keys: [{ keyId: 7, pem: adKey.publicKey.export({ type: 'spki', format: 'pem' }) }] });
const adCallback = (userId: string, tx: string) => {
  const data = `ad_network=5450213213286189855&ad_unit=1234&custom_data=${userId}&reward_amount=10&reward_item=qut&timestamp=${Date.now()}&transaction_id=${tx}`;
  const sig = crypto.sign('sha256', Buffer.from(data), adKey.privateKey).toString('base64url');
  return `/api/ads/ssv?${data}&signature=${sig}&key_id=7`;
};
const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, ADMOB_TEST_KEYS, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ITCH_SECRET: SECRET, ITCH_GAME_URL: 'https://example.itch.io/tengri', ADMIN_EMAILS: 'boss@example.com', ADMIN_PATH, MODERATOR_EMAILS: 'mod@example.com', ANALYTICS_CACHE_MS: '0', GOOGLE_PLAY_PACKAGE: '', GOOGLE_SERVICE_ACCOUNT_FILE: '' },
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
  try { json = JSON.parse(text); } catch { /* csv / html */ }
  return { status: r.status, json, text, type: r.headers.get('content-type') ?? '' };
}
async function call(method: string, p: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const r = await raw(method, p, token, body, headers);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${r.status} ${JSON.stringify(r.json)}`);
  return r.json;
}
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const b64url = (b: Buffer | string) => Buffer.from(b).toString('base64url');
const jwt = (payload: object) => {
  const head = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify(payload));
  return `${head}.${body}.${b64url(crypto.createHmac('sha256', SECRET).update(`${head}.${body}`).digest())}`;
};
const AZ = { 'CF-IPCountry': 'AZ' };
async function account(username: string, email: string) {
  const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 1995, birthMonth: 1 });
  const me = await call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  return { token: me.token as string, id: me.user.id as string };
}
const INST = 'inst-test-000000000001';
const INST2 = 'inst-test-000000000002';

try {
  await waitHealthy();
  const boss = await account('Boss', 'boss@example.com');
  const mod = await account('Moder', 'mod@example.com');
  const pl = await account('Oyuncu', 'player@example.com');
  const pl2 = await account('Oyuncu2', 'player2@example.com');

  // ---------- off by default ----------
  check((await call('GET', '/api/t/config')).collect === false, 'collection is off until an admin turns it on');
  const off = await call('POST', '/api/t/events', undefined, { installationId: INST, events: [{ id: 'evt-00000001', name: 'app_open' }] });
  check(off.collect === false && off.accepted === 0, 'while off, events are not stored');

  // ---------- who may see what ----------
  check((await raw('GET', '/api/admin/analytics/overview')).status === 401, 'nobody signed in: 401');
  check((await raw('GET', '/api/admin/analytics/overview', pl.token)).status === 403, 'a player gets 403 from the analytics');
  check((await raw('GET', '/api/admin/analytics/players', pl.token)).status === 403 && (await raw('GET', `/api/admin/analytics/players/${pl.id}`, pl.token)).status === 403, 'a player cannot read player profiles');
  check((await raw('GET', `/${ADMIN_PATH}/analytics`)).status === 200, 'the analytics page itself opens at the private path (the data needs a staff token)');
  check((await raw('GET', '/admin/analytics')).status === 404, 'the old public /admin/analytics answers 404');
  const meMod = await call('GET', '/api/admin/analytics/me', mod.token);
  check(meMod.role === 'moderator' && !meMod.perms.includes('finance.view'), 'a moderator from MODERATOR_EMAILS has the moderator role');
  check((await raw('POST', '/api/admin/analytics/settings', mod.token, { collect: true })).status === 403, 'a moderator cannot change settings');
  check((await raw('GET', '/api/admin/stats', mod.token)).status === 403 && (await raw('POST', `/api/admin/users/${pl.id}/qut`, mod.token, { qut: 5 })).status === 403, "a moderator cannot use the old admin actions (gifts, bans…)");

  const set = await call('POST', '/api/admin/analytics/settings', boss.token, { collect: true, reason: 'privacy policy updated' });
  check(set.collect === true && (await call('GET', '/api/t/config')).collect === true, 'the super admin turns collection on');

  // ---------- installations ----------
  const dev = { platform: 'Android', manufacturer: 'samsung', model: 'SM-A515F', os: '13', app: '1.0.2400', screen: '1080x2400', locale: 'az' };
  let r = await call('POST', '/api/t/events', undefined, { installationId: INST, sessionId: 'sess-test-0001', device: dev, events: [{ id: 'evt-00000001', name: 'app_open', at: Date.now() }, { id: 'evt-00000002', name: 'registration_started' }] }, AZ);
  check(r.accepted === 2, 'an anonymous installation sends events');
  r = await call('POST', '/api/t/events', undefined, { installationId: INST, sessionId: 'sess-test-0001', events: [{ id: 'evt-00000001', name: 'app_open' }] });
  check(r.accepted === 0 && r.duplicates === 1, 'the same event again is not stored twice');
  check((await raw('POST', '/api/t/events', undefined, { installationId: 'x', events: [] })).status === 400, 'a malformed installation id is refused');
  r = await call('POST', '/api/t/events', pl.token, { installationId: INST, sessionId: 'sess-test-0001', events: [{ id: 'evt-00000003', name: 'registration_completed' }, { id: 'evt-00000004', name: 'heartbeat', data: { seconds: 60 } }] });
  check(r.accepted === 2, 'after sign-up the same installation sends signed in');
  await call('GET', '/api/wallet', pl.token, undefined, { ...AZ, 'X-Installation-Id': INST2 });
  await call('POST', '/api/t/events', pl.token, { installationId: INST2, sessionId: 'sess-test-0002', device: { platform: 'Windows', os: '11', app: '1.0.2400' }, events: [{ id: 'evt-10000001', name: 'app_open' }] });
  let prof = await call('GET', `/api/admin/analytics/players/${pl.id}`, boss.token);
  check(prof.devices.length === 2 && prof.devices.some((d: any) => d.platform === 'Windows') && prof.devices.some((d: any) => d.model === 'SM-A515F'), 'one account on two devices');
  await call('POST', '/api/t/events', pl.token, { installationId: INST, sessionId: 'sess-test-0001', events: [{ id: 'evt-00000005', name: 'logout' }] });
  await call('POST', '/api/t/events', pl2.token, { installationId: INST, sessionId: 'sess-test-0003', events: [{ id: 'evt-00000006', name: 'login' }] });
  const prof2 = await call('GET', `/api/admin/analytics/players/${pl2.id}`, boss.token);
  prof = await call('GET', `/api/admin/analytics/players/${pl.id}`, boss.token);
  check(prof2.devices.length === 1 && prof2.devices[0].current === 1 && prof.devices.find((d: any) => d.model === 'SM-A515F').loggedOutAt > 0, 'a second account on the phone: the first keeps its history, signed out');

  // ---------- Qut: ad rewards, an itch pack, a chest ----------
  for (const tx of ['tx-a1', 'tx-a2', 'tx-a2']) await call('GET', adCallback(pl.id, tx));
  const link = await call('POST', '/api/store/itch-url', pl.token, { productId: 'qut_500' }, AZ);
  const meta = decodeURIComponent(String(link.url).split('metadata=')[1]);
  check((await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 501, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ)).status === 200, 'an itch Qut pack is paid');
  await raw('GET', `/api/store/itch-redeem?jwt=${jwt({ purchase_id: 501, external_id: 'qut_500', metadata: meta })}`, undefined, undefined, AZ);
  // a Play pack while Play is not configured: credited but unverified (not revenue)
  await call('POST', '/api/wallet/purchase', pl2.token, { productId: 'qut_1200', purchaseToken: 'play-token-unverified-1' }, AZ);
  const opened = await call('POST', '/api/shop/crate', pl.token, { id: 'standard' }, AZ);
  check(opened.result.drops.length === 1, 'the player opens a Standard chest');

  // ---------- the dashboard ----------
  const ov = await call('GET', '/api/admin/analytics/overview', boss.token);
  check(ov.players.registered === 4 && ov.players.newToday === 4 && ov.players.installations === 2, 'registered players, new today, installations');
  check(ov.players.platforms.some((p: any) => p.platform === 'Android') && ov.players.platforms.some((p: any) => p.platform === 'Windows'), 'platforms');
  check(ov.economy.fromAds === 20 && ov.economy.fromPurchases === 500 + 1200 && ov.economy.onChests === 500, 'Qut from ads (each ad transaction once), purchases and chests');
  check(ov.finance.today.purchases.count === 1 && ov.finance.today.purchases.grossUsd === 0.99 && ov.finance.today.purchases.unverified.count === 1, "today's sales: the verified itch pack at its list price; the unverified Play pack apart");
  check(ov.finance.today.ads.available === false && ov.finance.today.ads.usd === 0, 'no ad revenue without a report');
  const ovMod = await call('GET', '/api/admin/analytics/overview', mod.token);
  check(ovMod.finance === null && ovMod.players.registered === 4, 'a moderator sees players, not money');

  // ---------- players ----------
  // time in the app: the account's own counter, with collection on or off
  await call('POST', '/api/me/ping', pl2.token, { seconds: 60 });
  await call('POST', '/api/me/ping', pl2.token, { seconds: 60 });
  const byTime = await call('GET', '/api/admin/analytics/players?sort=playtime', boss.token);
  check(byTime.rows[0].id === pl2.id && byTime.rows[0].playtimeSeconds === 120 && byTime.rows[1].playtimeSeconds === 0, 'the players list shows the time in the app and sorts by it');
  const ovTime = (await call('GET', '/api/admin/analytics/overview', boss.token)).players;
  check(ovTime.accountPlaytimeSeconds === 120 && ovTime.accountsWithPlaytime === 1, 'the overview adds up the time in the app');
  const list = await call('GET', '/api/admin/analytics/players?q=oyuncu&sort=qut', boss.token);
  check(list.total === 2 && list.rows[0].email && list.rows.some((x: any) => x.adsWatched === 2), 'player search, sort and ads watched');
  const listMod = await call('GET', '/api/admin/analytics/players?q=oyuncu', mod.token);
  check(listMod.rows.every((x: any) => x.email === undefined && x.spentUsd === 0), 'a moderator sees no e-mail or spending');
  prof = await call('GET', `/api/admin/analytics/players/${pl.id}`, boss.token);
  check(prof.finance.ads.rewardedLifetime === 2 && prof.finance.ads.qutFromAds === 20 && prof.finance.money.purchases === 1 && prof.finance.money.listUsd === 0.99, 'profile: ads and money');
  check(prof.collection.stats.unique >= 1 && prof.collection.rulers.some((x: any) => x.source === 'chest'), 'profile: the chest ruler with its source');
  const profMod = await call('GET', `/api/admin/analytics/players/${pl.id}`, mod.token);
  check(profMod.finance.money === null && profMod.info.email === undefined && profMod.devices.every((d: any) => String(d.installationId).endsWith('…')), 'a moderator: no payment details, no e-mail, shortened installation ids');
  const tx = await call('GET', `/api/admin/analytics/players/${pl.id}/transactions?category=ad`, boss.token);
  check(tx.rows.length === 2 && tx.rows.every((x: any) => x.type === 'video' && x.newBalance === x.previousBalance + x.amount), 'transaction history filtered by type, balances before and after');

  // ---------- controlled Qut changes and the audit log ----------
  const K = { 'Idempotency-Key': 'adjust-test-0001' };
  check((await raw('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: 100 }, K)).status === 400, 'a Qut change needs a reason');
  check((await raw('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: 100, reason: 'compensation' })).status === 400, 'a Qut change needs an idempotency key');
  check((await raw('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, mod.token, { delta: 100, reason: 'x y z' }, K)).status === 403, 'a moderator cannot change Qut');
  const adj = await call('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: 100, reason: 'server outage compensation' }, K);
  const adj2 = await call('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: 100, reason: 'server outage compensation' }, K);
  check(adj.after === adj.before + 100 && adj2.replayed === true && (await call('GET', '/api/wallet', pl.token, undefined, AZ)).qut === adj.after, 'the same request twice changes the balance once');
  check((await raw('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: -999_999, reason: 'take back' }, { 'Idempotency-Key': 'adjust-test-0002' })).json.error === 'insufficient_balance', 'a balance never goes below zero');
  const take = await call('POST', `/api/admin/analytics/players/${pl.id}/qut-adjust`, boss.token, { delta: -40, reason: 'duplicate grant' }, { 'Idempotency-Key': 'adjust-test-0003' });
  check(take.after === adj.after - 40, 'a controlled debit');
  await call('POST', `/api/admin/users/${pl2.id}/qut`, boss.token, { qut: 77, reason: 'birthday' }, { 'Idempotency-Key': 'gift-test-00001' });
  const audit = await call('GET', `/api/admin/analytics/audit?target=${pl.id}`, boss.token);
  check(audit.rows.filter((x: any) => x.action === 'qut.adjust').length === 2 && audit.rows.some((x: any) => x.previousValue.qut === adj.before && x.newValue.qut === adj.after && x.reason === 'server outage compensation'), 'each Qut change is in the audit log once, with before, after and the reason');
  const audit2 = await call('GET', `/api/admin/analytics/audit?target=${pl2.id}`, boss.token);
  const gift = audit2.rows.find((x: any) => x.action === 'POST /users/:id/qut');
  check(!!gift && gift.newValue.after.qut === gift.previousValue.qut + 77 && gift.reason === 'birthday' && gift.status === 200, 'the old gift action is audited too, with before and after');
  check((await raw('GET', '/api/admin/analytics/audit', mod.token)).status === 403, 'a moderator cannot read the audit log');
  await call('POST', '/api/admin/users/create', boss.token, { name: 'Test', username: 'tester1', email: 't1@example.com', password: 'secret123' });
  const created = (await call('GET', '/api/admin/analytics/audit?action=create', boss.token)).rows[0];
  check(created.newValue.request.password === '[hidden]', 'passwords never reach the audit log');

  // ---------- staff ----------
  await call('POST', '/api/admin/analytics/staff', boss.token, { email: 'player2@example.com', role: 'moderator' });
  check((await call('GET', '/api/admin/analytics/me', pl2.token)).role === 'moderator', 'a super admin gives the moderator role in the panel');
  check((await raw('POST', '/api/admin/analytics/staff', boss.token, { email: 'boss@example.com', remove: true })).status === 409, "the env's super admin cannot be removed from the panel");
  await call('POST', '/api/admin/analytics/staff', boss.token, { email: 'player2@example.com', remove: true });
  check((await raw('GET', '/api/admin/analytics/me', pl2.token)).status === 403, 'the role taken back: no access');

  // ---------- money ----------
  const pur = await call('GET', '/api/admin/analytics/purchases?range=today', boss.token);
  check(pur.total === 2 && pur.rows.some((x: any) => x.verification === 'unverified') && pur.rows.every((x: any) => !('token' in x)), 'purchases list: both, the unverified one marked, no tokens');
  check((await raw('GET', '/api/admin/analytics/purchases?range=today', mod.token)).status === 403, 'a moderator cannot see purchases');
  const itchToken = 'itch:501';
  await call('POST', `/api/admin/users/${pl.id}/refund`, boss.token, { token: itchToken });
  const pur2 = await call('GET', '/api/admin/analytics/purchases?range=today&status=refunded', boss.token);
  check(pur2.total === 1 && pur2.stats.purchases.count === 0 && pur2.stats.purchases.refunds.count === 1, 'a refunded purchase leaves the revenue and is listed as a refund');
  // ad revenue only from the provider's report
  const csv = `Date,Ad unit,Country,Estimated earnings (USD),Impressions\n${new Date(Date.now() + 4 * 3600_000).toISOString().slice(0, 10)},Rewarded,AZ,2.50,1000\n`;
  check((await raw('POST', '/api/admin/analytics/ad-revenue/import', mod.token, { csv })).status === 403, 'a moderator cannot import revenue');
  const imp = await call('POST', '/api/admin/analytics/ad-revenue/import', boss.token, { csv });
  check(imp.saved === 1, 'an AdMob CSV is imported');
  const ads = await call('GET', '/api/admin/analytics/ads?range=today', boss.token);
  check(ads.rewardsGranted.count === 2 && ads.rewardsGranted.qut === 20 && ads.reportedRevenue.usd === 2.5 && ads.reportedRevenue.reported[0].ecpm === 2.5, 'ads: rewards granted from the verified callbacks, revenue and eCPM from the report');
  check((await raw('POST', '/api/admin/analytics/ad-revenue/sync', boss.token, {})).status === 409, 'the AdMob API sync says it is not configured');
  const rep = await call('GET', '/api/admin/analytics/reports?range=today', boss.token);
  check(rep.days.length === 1 && rep.totals.adsUsd === 2.5 && rep.totals.coinPacksUsd === 0 && rep.totals.refundsUsd === 0.99, 'the daily report: ads, no sale left, the refund');
  const csvOut = await raw('GET', '/api/admin/analytics/reports?range=last7&format=csv', boss.token);
  check(csvOut.type.includes('text/csv') && csvOut.text.startsWith('day,adsUsd,') && csvOut.text.split('\r\n').length >= 8, 'CSV export');
  check((await raw('GET', '/api/admin/analytics/reports?range=custom&from=2026-12-10&to=2026-12-01', boss.token)).status === 400, 'a bad date range is refused');

  // ---------- chests, rulers, the economy ----------
  const ch = await call('GET', '/api/admin/analytics/chests?range=today', boss.token);
  const std = ch.chests.find((c: any) => c.id === 'standard');
  check(std.purchases === 1 && std.qutSpent === 500 && std.rewards === 1 && std.byRarity.find((x: any) => x.rarity === 'standard').configuredPercent > 0, 'chest analytics: one bought, its Qut, its reward, the configured odds beside');
  const rul = await call('GET', '/api/admin/analytics/rulers?platform=Android', boss.token);
  check(rul.totals.rulers > 500 && rul.mostPopular[0].owners >= 1 && rul.byRarity.length === 4, 'ruler analytics with the platform filter');
  const eco = await call('GET', '/api/admin/analytics/economy?range=today', boss.token);
  check(eco.period.supply === eco.lifetime.supply && eco.richest.length > 0, 'the economy page');

  // ---------- the website's counters ----------
  {
    const web = path.join(dir, 'desktop', 'godot', 'web');
    fs.mkdirSync(web, { recursive: true });
    fs.writeFileSync(path.join(web, 'index.html'), '<!doctype html><title>web game</title><script src="index.js"></script>');
    fs.writeFileSync(path.join(web, 'index.pck'), 'PACK');
    const hit = (k: string, h: Record<string, string> = {}) => fetch(`${base}/api/site/hit?k=${k}`, { method: 'POST', headers: h });
    const first = await hit('google_play');
    check(first.status === 204, 'a click is answered with no content');
    await hit('google_play');
    await hit('visit');
    await hit('itch');
    await hit('nonsense');
    await hit('windows', { 'Sec-Fetch-Site': 'cross-site' });
    const bare = await fetch(`${base}/tengriwarofkhans`, { redirect: 'manual' });
    check(bare.status === 301 && bare.headers.get('location') === 'tengriwarofkhans/', 'the web game without the slash moves to the slash (its files are relative)');
    const page = await fetch(`${base}/tengriwarofkhans/`);
    check(page.status === 200 && (await page.text()).includes('web game') && page.headers.get('cross-origin-embedder-policy') === 'require-corp', 'the web game page is served with its isolation headers');
    const pck = await fetch(`${base}/tengriwarofkhans/index.pck`);
    check(pck.status === 200 && (await pck.text()) === 'PACK', 'the game pack is served');
    await fetch(`${base}/tengriwarofkhans/index.pck`);
    check((await raw('GET', '/api/admin/analytics/site?range=today')).status === 401, 'the website counts need a sign-in');
    check((await raw('GET', '/api/admin/analytics/site?range=today', pl2.token)).status === 403, 'a player cannot read the website counts');
    const site = await call('GET', '/api/admin/analytics/site?range=today', mod.token);
    const T = site.totals;
    check(T.google_play === 1 && T.visit === 1 && T.itch === 1 && T.windows === 0 && T.web_play === 1 && T.mac === 0 && site.daily.length === 1, 'website counts: one per address, a cross-site click and unknown keys are not counted, the game start is counted once');
    check((await raw('GET', '/api/admin/analytics/site?range=nope', boss.token)).status === 400, 'a bad range is refused');
  }

  // ---------- erasure and the data export ----------
  const exp = await call('GET', '/api/me/export', pl.token);
  check(Array.isArray(exp.devicesAndSessions.installations) && exp.devicesAndSessions.installations.length === 2, "the player's data export lists the installations");
  await call('POST', '/api/me/delete', pl.token, { password: 'parol123' });
  const ovAfter = await call('GET', '/api/admin/analytics/overview', boss.token);
  check(ovAfter.players.registered === 4, 'the deleted account is gone from the counts (4 = boss, mod, player2, tester)');
  check((await raw('GET', `/api/admin/analytics/players/${pl.id}`, boss.token)).status === 404, 'its profile is gone');

  // turning collection off stops storing again
  await call('POST', '/api/admin/analytics/settings', boss.token, { collect: false });
  check((await call('POST', '/api/t/events', undefined, { installationId: INST, events: [{ id: 'evt-99999999', name: 'app_open' }] })).accepted === 0, 'off again: nothing is stored');
  console.log('ANALYTICS_API_OK');
} finally {
  srv.kill('SIGTERM');
}
