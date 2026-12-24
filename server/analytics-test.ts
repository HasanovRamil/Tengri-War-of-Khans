// Admin analytics without a server: installations, sessions, events, purchases, ad revenue, chests, rulers, the
// audit log and roles, on an in-memory economy file. npx tsx analytics-test.ts
import { DatabaseSync } from 'node:sqlite';
import { Economy } from './economy';
import { admobConfig, fetchAdmobReport, moneyMicros, parseOrder } from './revenue-sources';
import { SiteCounter, isWebGameStart } from './site-counts';
import { Analytics, SITE_KEYS, CATEGORIES, CATEGORY_SQL, Clock, SESSION_TIMEOUT_MS, acquisitionOf, adRevenueFromCsv, categoryOf, normDay, parseCsv, purchaseCategory, toCsv, type RulerInfo } from './analytics';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const throws = (fn: () => unknown) => { try { fn(); return false; } catch { return true; } };

const T0 = Date.UTC(2026, 11, 20, 8, 0, 0); // 2026-12-20 12:00 in Baku
const econ = new Economy(':memory:');
const db = econ.db as DatabaseSync;
const A = new Analytics(db, { utcOffsetMin: 240 });

// ---------- migrations ----------
check(A.migrate().length === 0, 'migrations run once: a second start applies nothing');
check((db.prepare(`SELECT COUNT(*) AS n FROM schema_migrations`).get() as { n: number }).n === 3, 'the migrations are recorded');

// ---------- the ledger's categories: SQL and TypeScript agree ----------
const kinds = ['pack:qut_500', 'refund:qut_500', 'video', 'admin:qut', 'admin:gift', 'migrate', 'chest:standard', 'chest:weekly', 'duplicate', 'starter:chest', 'streak:7:chest', 'ruler', 'collection:Mongol',
  'streak:restore', 'promo', 'starter:chest-qut', 'online:win', 'online:loss', 'level:3', 'mission:play3', 'leaderboard:2900', 'streak:3', 'wallet:chest:ruler+', 'play:ruler-', 'something-new'];
for (const k of kinds) {
  const sql = (db.prepare(`SELECT ${CATEGORY_SQL} AS c FROM (SELECT ? AS kind)`).get(k) as { c: string }).c;
  check(sql === categoryOf(k) && (CATEGORIES as readonly string[]).includes(sql), `ledger kind ${k} -> ${sql} in SQL and TypeScript`);
}
check(categoryOf('video') === 'ad' && categoryOf('pack:qut_500') === 'purchase' && categoryOf('chest:rare') === 'chest' && categoryOf('ruler') === 'ruler' && categoryOf('admin:qut') === 'admin' && categoryOf('online:win') === 'gameplay' && categoryOf('promo') === 'event' && categoryOf('refund:qut_500') === 'refund', 'the spec\'s transaction types map to categories');
check(acquisitionOf('wallet:chest') === 'chest' && acquisitionOf('wallet:ruler') === 'store_qut' && acquisitionOf('play') === 'real_money' && acquisitionOf('admin:gift') === 'admin' && acquisitionOf('migrate') === 'legacy', 'ruler acquisition sources');

// ---------- installations: scenarios A–E ----------
const INST = 'inst-aaaaaaaaaaaa';
const INST2 = 'inst-bbbbbbbbbbbb';
const dev = { platform: 'Android', manufacturer: 'samsung', model: 'SM-A515F', os: '13', app: '1.0.2327', screen: '1080x2400', locale: 'az' };
let r = A.ingest({ installationId: INST, sessionId: 'sess-1-aaaaaaaa', device: dev, events: [{ id: 'ev-00000001', name: 'app_open', at: T0 }] }, { country: 'AZ', now: T0 });
check('accepted' in r && r.accepted === 1, 'A: an anonymous installation is recorded with its first event');
let inst = db.prepare('SELECT * FROM installations WHERE installation_id = ?').get(INST) as Record<string, any>;
check(inst.auth_state === 'anonymous' && inst.model === 'SM-A515F' && inst.country === 'AZ' && inst.session_count === 1, 'A: device fields, the country and one session are kept; the installation is anonymous');
check(!('imei' in inst) && !('mac' in inst), 'no hardware identifiers are kept');

r = A.ingest({ installationId: INST, sessionId: 'sess-1-aaaaaaaa', events: [{ id: 'ev-00000001', name: 'app_open', at: T0 }] }, { now: T0 + 1000 });
check('accepted' in r && r.accepted === 0 && r.duplicates === 1, 'the same event sent twice is stored once');
check((db.prepare('SELECT session_count AS n FROM installations WHERE installation_id = ?').get(INST) as { n: number }).n === 1, 'a repeated batch does not add a session');
r = A.ingest({ installationId: INST, events: [{ id: 'ev-bad-0001', name: 'give_me_qut', at: T0 }, { id: 'x', name: 'app_open' }] }, { now: T0 });
check('rejected' in r && r.rejected === 2 && r.accepted === 0, 'unknown events and bad event ids are refused');
check('error' in A.ingest({ installationId: 'short', events: [] }, { now: T0 }), 'a malformed installation id is refused');
check('error' in A.ingest({ installationId: INST, events: new Array(101).fill({}) }, { now: T0 }), 'more than 100 events in one batch is refused');

// B: the same player registers on this installation; the anonymous session becomes theirs
r = A.ingest({ installationId: INST, sessionId: 'sess-1-aaaaaaaa', events: [{ id: 'ev-00000002', name: 'registration_started', at: T0 + 10_000 }, { id: 'ev-00000003', name: 'registration_completed', at: T0 + 60_000 }] }, { userId: 'u1', now: T0 + 60_000 });
inst = db.prepare('SELECT * FROM installations WHERE installation_id = ?').get(INST) as Record<string, any>;
check(inst.auth_state === 'signed_in' && inst.current_user_id === 'u1', 'B: after sign-up the installation belongs to the account');
check((db.prepare(`SELECT user_id AS u FROM app_sessions WHERE session_id = 'sess-1-aaaaaaaa'`).get() as { u: string }).u === 'u1', 'B: the session that started anonymously is linked to the account');
check((db.prepare(`SELECT COUNT(*) AS n FROM player_events WHERE installation_id = ?`).get(INST) as { n: number }).n === 3, 'B: the anonymous history stays');

// C: logout
A.ingest({ installationId: INST, sessionId: 'sess-1-aaaaaaaa', events: [{ id: 'ev-00000004', name: 'logout', at: T0 + 120_000 }] }, { now: T0 + 120_000 });
inst = db.prepare('SELECT * FROM installations WHERE installation_id = ?').get(INST) as Record<string, any>;
check(inst.auth_state === 'signed_out', 'C: logout marks the installation signed out');
check((db.prepare(`SELECT logged_out_at AS t FROM installation_accounts WHERE installation_id = ? AND user_id = 'u1'`).get(INST) as { t: number }).t === T0 + 120_000, 'C: the account link keeps when it signed out');

// D: another account on the same installation
A.ingest({ installationId: INST, sessionId: 'sess-1-aaaaaaaa', events: [{ id: 'ev-00000005', name: 'login', at: T0 + 180_000 }] }, { userId: 'u2', now: T0 + 180_000 });
const links = db.prepare(`SELECT user_id AS u FROM installation_accounts WHERE installation_id = ? ORDER BY first_at`).all(INST) as { u: string }[];
check(links.map((x) => x.u).join() === 'u1,u2', 'D: both accounts stay linked to the installation');
check((db.prepare('SELECT current_user_id AS u FROM installations WHERE installation_id = ?').get(INST) as { u: string }).u === 'u2', 'D: the current account is the newer one');
check((db.prepare(`SELECT COUNT(*) AS n FROM player_events WHERE user_id = 'u1'`).get() as { n: number }).n === 2, "D: u1's events stay u1's");

// E: the same account on a second device (PC)
A.ingest({ installationId: INST2, sessionId: 'sess-2-bbbbbbbb', device: { platform: 'Windows', os: '10', app: '1.0.2327', screen: '1920x1080' }, events: [{ id: 'ev-10000001', name: 'app_open', at: T0 + 3600_000 }] }, { userId: 'u1', now: T0 + 3600_000 });
const s1 = A.playerSummary('u1', T0 + 3600_000);
check(s1.devices.length === 2 && s1.devices.some((d: Record<string, any>) => d.platform === 'Windows') && s1.devices.some((d: Record<string, any>) => d.platform === 'Android'), 'E: one account, two installations on two platforms');
A.linkAccount(INST2, 'u1', 'seen', T0 + 3601_000);
check((db.prepare(`SELECT COUNT(*) AS n FROM installation_accounts WHERE user_id = 'u1'`).get() as { n: number }).n === 2, 'a signed-in request links once, no duplicate link rows');

// ---------- sessions: heartbeats and the timeout ----------
A.ingest({ installationId: INST2, sessionId: 'sess-2-bbbbbbbb', events: [1, 2, 3].map((i) => ({ id: `hb-0000000${i}`, name: 'heartbeat', at: T0 + 3600_000 + i * 60_000, data: { seconds: 60 } })) }, { userId: 'u1', now: T0 + 3600_000 + 180_000 });
A.ingest({ installationId: INST2, sessionId: 'sess-2-bbbbbbbb', events: [{ id: 'hb-00000099', name: 'heartbeat', at: T0 + 3600_000 + 200_000, data: { seconds: 99999 } }] }, { userId: 'u1', now: T0 + 3600_000 + 200_000 });
let sess = db.prepare(`SELECT * FROM app_sessions WHERE session_id = 'sess-2-bbbbbbbb'`).get() as Record<string, any>;
check(sess.heartbeats === 4 && sess.active_seconds === 180 + 120, 'heartbeats add their seconds, at most 120 each');
A.sweepSessions(T0 + 3600_000 + 200_000 + 60_000);
check((db.prepare(`SELECT ended_at AS e FROM app_sessions WHERE session_id = 'sess-2-bbbbbbbb'`).get() as { e: number | null }).e === null, 'a session with a recent heartbeat stays open');
check(A.sweepSessions(T0 + 3600_000 + 200_000 + SESSION_TIMEOUT_MS + 1) >= 1, 'a session with no heartbeat for 5 minutes is closed by the sweep');
sess = db.prepare(`SELECT * FROM app_sessions WHERE session_id = 'sess-2-bbbbbbbb'`).get() as Record<string, any>;
check(sess.ended_at === T0 + 3600_000 + 200_000 && sess.end_reason === 'timeout', 'a timed-out session ends at its last heartbeat, not when the sweep ran');
A.ingest({ installationId: INST2, sessionId: 'sess-2-bbbbbbbb', events: [{ id: 'hb-00000100', name: 'app_foreground', at: T0 + 3600_000 + 600_000 }] }, { userId: 'u1', now: T0 + 3600_000 + 600_000 });
check((db.prepare(`SELECT ended_at AS e FROM app_sessions WHERE session_id = 'sess-2-bbbbbbbb'`).get() as { e: number | null }).e === null, 'back in the foreground: a timed-out session of the same app run opens again');
A.ingest({ installationId: INST2, sessionId: 'sess-2-bbbbbbbb', events: [{ id: 'hb-00000101', name: 'session_ended', at: T0 + 3600_000 + 660_000, data: { seconds: 30 } }] }, { userId: 'u1', now: T0 + 3600_000 + 660_000 });
check((db.prepare(`SELECT end_reason AS r FROM app_sessions WHERE session_id = 'sess-2-bbbbbbbb'`).get() as { r: string }).r === 'client', 'session_ended closes the session');
const futureAt = A.ingest({ installationId: INST2, sessionId: 'sess-3-cccccccc', events: [{ id: 'ev-future-01', name: 'app_open', at: T0 + 365 * 86_400_000 }] }, { now: T0 });
check('accepted' in futureAt && (db.prepare(`SELECT at FROM player_events WHERE event_id = 'ev-future-01'`).get() as { at: number }).at === T0, 'an implausible client time is replaced by the receive time');

// ---------- the Qut economy (real ledger rows through the economy's transactions) ----------
const acct = (id: string) => ({ id, wallet: { qut: 0, xp: 0, levelPaid: 1 }, owned: [] as string[] });
const u1 = acct('u1');
const u2 = acct('u2');
econ.attach(u1, T0 - 86_400_000);
econ.attach(u2, T0 - 86_400_000);
const move = (u: ReturnType<typeof acct>, kind: string, delta: number, note?: string, at = T0, owned?: string[]) =>
  econ.tx(u, { kind: kind.split(':')[0] === 'chest' ? 'wallet:chest' : kind === 'ruler' ? 'wallet:ruler' : kind }, (d) => {
    d.wallet.qut += delta;
    (d.wallet.log ??= []).push({ at, what: kind, qut: delta, note });
    if (owned) d.owned.push(...owned);
    return {};
  }, at);
move(u1, 'pack:qut_3000', 3000, 'play', T0);
move(u1, 'video', 25, undefined, T0 + 1000);
move(u1, 'video', 25, undefined, T0 + 2000);
move(u1, 'online:win', 100, 'g1', T0 + 3000);
move(u1, 'admin:qut', 500, 'boss@example.com', T0 + 4000);
move(u1, 'chest:standard', -500, 'mongol.r1,mongol.r2', T0 + 5000, ['mongol.r1']);
econ.tx(u1, { kind: 'wallet:chest' }, (d) => { d.wallet.qut += 250; (d.wallet.log ??= []).push({ at: T0 + 5000, what: 'duplicate', qut: 250, note: 'mongol.r2' }); return {}; }, T0 + 5000);
move(u1, 'ruler', -6000 + 6000 - 1000, 'oguz.r9', T0 + 6000, ['oguz.r9']);
move(u2, 'video', 25, undefined, T0 + 7000);
move(u2, 'starter:chest', 0, 'standard:mongol.r1,mongol.r3,oguz.r4', T0 + 8000, ['mongol.r1', 'mongol.r3', 'oguz.r4']);
check(econ.audit('u1').ok && econ.audit('u2').ok, 'ledger integrity: balances equal the sum of their rows');

const eco = A.economy(0, T0 + 86_400_000);
check(eco.supply === u1.wallet.qut + u2.wallet.qut, 'coin supply = the sum of all balances');
check(eco.fromAds === 75 && eco.fromPurchases === 3000 && eco.fromGameplay === 100 && eco.fromAdmins === 500, 'Qut earned by ads, purchases, gameplay and admins');
check(eco.onChests === 500 && eco.onRulers === 1000 && eco.duplicateCompensation === 250, 'Qut spent on chests and rulers; duplicate compensation counted');
check(eco.earned - eco.spent === eco.supply, 'earned minus spent equals the supply (all balances started at 0)');

const led = A.playerLedger('u1', { limit: 3 });
check(led.rows.length === 3 && led.rows[0].previousBalance + led.rows[0].amount === led.rows[0].newBalance && led.next !== null, 'player ledger: newest first, previous + amount = new balance, a next page');
const page2 = A.playerLedger('u1', { before: led.next!, limit: 50 });
check(page2.rows.every((x) => x.id < led.next!) && page2.rows.length > 0, 'the next page starts after the last row');
check(A.playerLedger('u1', { category: 'ad' }).rows.length === 2 && A.playerLedger('u1', { category: 'ad' }).rows.every((x) => x.type === 'video'), 'filter by transaction type');
check(A.playerLedger('u1', { from: T0 + 3500, to: T0 + 5500 }).rows.every((x) => x.at >= T0 + 3500 && x.at < T0 + 5500), 'filter by date');

const ps = A.playerSummary('u1', T0 + 10_000);
check(ps.ads.rewardedToday === 2 && ps.ads.rewardedLifetime === 2 && ps.ads.qutFromAds === 50, 'per-player ads: today and lifetime from the rewards that paid');

// ---------- chests and rulers ----------
const catalog: RulerInfo[] = [
  { id: 'mongol.r1', name: 'R1', rarity: 'standard', civId: 'Mongol' },
  { id: 'mongol.r2', name: 'R2', rarity: 'rare', civId: 'Mongol' },
  { id: 'mongol.r3', name: 'R3', rarity: 'standard', civId: 'Mongol' },
  { id: 'oguz.r4', name: 'R4', rarity: 'standard', civId: 'Oguz' },
  { id: 'oguz.r9', name: 'R9', rarity: 'legendary', civId: 'Oguz' },
];
const legacy = new Map([['Oguz:3', 'oguz.r9']]);
const chests = A.chests(catalog, [{ id: 'standard', cost: 500, odds: [74, 21, 4.5, 0.5] }, { id: 'legendary', cost: 4000, odds: [0, 0, 80, 20] }]);
const std = chests.find((c) => c.id === 'standard')!;
check(std.opened === 2 && std.purchases === 1 && std.freeOpenings === 1 && std.qutSpent === 500, 'chest openings: one bought, one free starter, Qut spent');
check(std.rewards === 5 && std.duplicates === 1, 'chest rewards counted from the drops; the duplicate is recognised');
check(std.byRarity.find((x) => x.rarity === 'standard')!.count === 4 && std.byRarity.find((x) => x.rarity === 'rare')!.count === 1, 'rewards by rarity');
check(std.byRarity.find((x) => x.rarity === 'standard')!.actualPercent === 80 && std.byRarity.find((x) => x.rarity === 'standard')!.configuredPercent === 74, 'actual distribution next to the configured odds');
check(chests.find((c) => c.id === 'legendary')!.opened === 0, 'a chest nobody opened shows zero, not missing');

const rs = A.rulers(catalog, legacy);
const r1 = rs.rows.find((x) => x.id === 'mongol.r1')!;
check(r1.owners === 2 && r1.chestDrops === 2 && r1.copies === 2, 'mongol.r1: two owners, two chest drops, two copies');
const r2 = rs.rows.find((x) => x.id === 'mongol.r2')!;
check(r2.owners === 0 && r2.duplicateDrops === 1 && r2.copies === 1, 'mongol.r2 came only as a duplicate: no owner, one copy paid as Qut');
const r9 = rs.rows.find((x) => x.id === 'oguz.r9')!;
check(r9.owners === 1 && r9.storePurchases === 1 && r9.qutRevenue === 1000 && r9.bySource.store_qut === 1, 'oguz.r9 bought for Qut: owner, purchase count, Qut revenue');
check(rs.totals.ownerships === 5 && rs.totals.uniqueOwned === 4, 'ownerships (copies held) and unique rulers owned are counted apart');
check(rs.byRarity.find((x) => x.rarity === 'legendary')!.ownerships === 1, 'legendary ownership');
const coll = A.playerCollection('u1', ['mongol.r1', 'oguz.r9'], new Map(catalog.map((c) => [c.id, c])), legacy);
check(coll.stats.unique === 2 && coll.stats.legendary === 1 && coll.stats.standard === 1 && coll.stats.duplicateDrops === 1, "a player's collection by rarity, with duplicate drops");
check(coll.rulers.find((x) => x.id === 'mongol.r1')!.source === 'chest' && coll.rulers.find((x) => x.id === 'oguz.r9')!.source === 'store_qut', 'each ruler with its source');
check(A.rulers(catalog, legacy, { userIds: new Set(['u2']) }).rows.find((x) => x.id === 'mongol.r1')!.owners === 1, 'the platform / player filter limits owners');

// ---------- purchases and revenue ----------
const buy = (token: string, productId: string, usd: number, at: number, opts: { verified?: boolean; refundedAt?: number; userId?: string; store?: 'play' | 'itch' } = {}) =>
  A.upsertPurchase({ userId: opts.userId ?? 'u1', store: opts.store ?? 'play', productId, token, at, verified: opts.verified ?? true, refundedAt: opts.refundedAt }, { usd, market: 'world' });
check(buy('tok-1', 'qut_3000', 4.99, T0), 'a purchase is recorded');
check(!buy('tok-1', 'qut_3000', 4.99, T0), 'the same token is never recorded twice');
check((db.prepare('SELECT COUNT(*) AS n FROM purchases WHERE token_hash LIKE ?').get('%tok-1%') as { n: number }).n === 0, 'the purchase token itself is not stored');
buy('tok-2', 'king_mongol_3', 2.0, T0 + 1000);
buy('tok-3', 'qut_500', 0.99, T0 + 2000, { verified: false });
buy('tok-4', 'qut_1200', 1.99, T0 + 3000);
check(purchaseCategory('qut_500') === 'coins' && purchaseCategory('pack_mongol_all') === 'rulers' && purchaseCategory('x') === 'other', 'purchase categories');
let rev = A.revenue(A.clock.dayStart(T0), A.clock.dayStart(T0) + 86_400_000);
check(rev.purchases.count === 3 && rev.purchases.grossUsd === 8.98, 'revenue counts completed, verified purchases only (not the unverified one)');
check(rev.purchases.unverified.count === 1, 'unverified purchases are listed apart');
check(rev.purchases.byCategory.coins.grossUsd === 6.98 && rev.purchases.byCategory.rulers.grossUsd === 2, 'coin packs and rulers are separated');
check(rev.purchases.basis === 'estimated' && rev.purchases.platformFeeUsd === 1.35, 'without Google order data the figures are estimates (15% fee)');
// a refund: no longer revenue, counted as a refund on its day
A.upsertPurchase({ userId: 'u1', store: 'play', productId: 'qut_1200', token: 'tok-4', at: T0 + 3000, verified: true, refundedAt: T0 + 86_400_000 + 5000 }, { usd: 1.99, market: 'world' });
rev = A.revenue(A.clock.dayStart(T0), A.clock.dayStart(T0) + 86_400_000);
check(rev.purchases.count === 2 && rev.purchases.grossUsd === 6.99, 'a refunded purchase leaves the revenue');
const revNext = A.revenue(A.clock.dayStart(T0) + 86_400_000, A.clock.dayStart(T0) + 2 * 86_400_000);
check(revNext.purchases.refunds.count === 1 && revNext.purchases.refunds.grossUsd === 1.99, 'the refund shows on the day it happened');
// Google's order makes the figure confirmed
A.setOrder('play', 'tok-1', { state: 'PROCESSED', currency: 'AZN', grossMicros: 8_490_000, taxMicros: 1_290_000, netMicros: 6_120_000 }, T0);
A.setOrder('play', 'tok-2', { state: 'PROCESSED', currency: 'AZN', grossMicros: 3_400_000, taxMicros: 520_000, netMicros: 2_450_000 }, T0);
rev = A.revenue(A.clock.dayStart(T0), A.clock.dayStart(T0) + 86_400_000);
const azn = rev.purchases.confirmed.find((x) => x.currency === 'AZN')!;
check(rev.purchases.basis === 'confirmed' && azn.gross === 11.89 && azn.net === 8.57 && Math.abs((azn.fee ?? 0) - 1.51) < 1e-9, 'confirmed totals per currency: gross, net and the fee (gross - tax - net)');
A.setOrder('play', 'tok-2', { state: 'REFUNDED', currency: 'AZN', grossMicros: 3_400_000 }, T0 + 9000);
check((db.prepare(`SELECT status FROM purchases WHERE product_id = 'king_mongol_3'`).get() as { status: string }).status === 'refunded', "Google's REFUNDED order marks the purchase refunded");
check(A.purchaseList({ status: 'refunded' }).total === 2 && A.purchaseList({ category: 'coins' }).total === 3 && A.purchaseList({ status: 'unverified' }).total === 1, 'purchase list filters');

// ---------- ad revenue: only provider reports ----------
check(rev.ads.available === false && rev.ads.usd === 0, 'with no AdMob report there is no ad revenue (impressions are never turned into money)');
const csv = 'Date,Ad unit,Country,Estimated earnings (USD),Impressions,Clicks\n2026-12-20,Rewarded,AZ,"1,234.50",1000,3\n20261219,Rewarded,TR,0.80,400,0\nbad,Rewarded,AZ,1,1,1\n';
const parsed = adRevenueFromCsv(csv);
check(parsed.rows.length === 2 && parsed.skipped === 1 && parsed.rows[0].earningsMicros === 1_234_500_000 && parsed.rows[0].currency === 'USD' && parsed.rows[1].day === '2026-12-19', 'AdMob CSV: quoted thousands, the currency from the header, a bad row skipped');
check(adRevenueFromCsv('Date,Earnings,Impressions\n2026-12-20,1.00,10\n').rows.length === 0, 'no currency anywhere: the row is skipped, not guessed');
check(A.importAdRevenue(parsed.rows, 'import', 'boss').saved === 2, 'import saves the rows');
A.importAdRevenue([{ ...parsed.rows[0], earningsMicros: 1_300_000_000 }], 'admob_api', null);
check((db.prepare('SELECT COUNT(*) AS n FROM ad_revenue_reports').get() as { n: number }).n === 2, 'the same day / unit / country again replaces the row (no double counting)');
rev = A.revenue(A.clock.dayStart(T0), A.clock.dayStart(T0) + 86_400_000);
check(rev.ads.usd === 1300 && rev.ads.reported[0].ecpm === 1300, 'ad revenue and eCPM come from the report');
check(A.importAdRevenue([{ day: '2026-13-45x', currency: 'USD', earningsMicros: 1 }, { day: '2026-12-20', currency: 'US', earningsMicros: 1 }, { day: '2026-12-20', currency: 'USD', earningsMicros: -5 }], 'import', null).skipped === 3, 'bad dates, currencies and negative earnings are refused');
A.ingest({ installationId: INST, sessionId: 'sess-4-dddddddd', events: [
  { id: 'ad-00000001', name: 'ad_request', at: T0 }, { id: 'ad-00000002', name: 'ad_load_failed', at: T0, data: { code: 3 } }, { id: 'ad-00000003', name: 'ad_impression', at: T0 },
  { id: 'ad-00000004', name: 'ad_rewarded_start', at: T0 }, { id: 'ad-00000005', name: 'ad_rewarded_complete', at: T0 }, { id: 'ad-00000006', name: 'ad_paid', at: T0, data: { valueMicros: 12000, currency: 'USD', precision: 1, junk: 'x' } },
] }, { userId: 'u2', now: T0 });
const ads = A.ads(A.clock.dayStart(T0), A.clock.dayStart(T0) + 86_400_000, T0);
check(ads.clientEvents.requests === 1 && ads.clientEvents.failedRequests === 1 && ads.clientEvents.impressions === 1 && ads.clientEvents.rewardedStarts === 1 && ads.clientEvents.rewardedCompletions === 1, 'ad impressions, starts, completions and failures are counted apart');
check(ads.rewardsGranted.count === 3 && ads.rewardsGranted.qut === 75, 'rewards granted come from the server-verified ledger, not from the app');
check(ads.impressionLevelEstimate[0].value === 0.012 && ads.reportedRevenue.usd === 1300, 'impression-level value is shown apart as an estimate; reported revenue stays the report');
check(!String((db.prepare(`SELECT data FROM player_events WHERE event_id = 'ad-00000006'`).get() as { data: string }).data).includes('junk'), 'unknown event fields are dropped');

// ---------- overview ----------
const accounts = [
  { id: 'u1', email: 'a@x', createdAt: T0 - 5 * 86_400_000, lastSeen: T0 + 10_000, usage: { sessions: 4 } },
  { id: 'u2', email: 'b@x', createdAt: T0 - 60_000, lastSeen: T0 },
  { id: 'u3', email: 'c@x', createdAt: T0 - 40 * 86_400_000, lastSeen: T0 - 20 * 86_400_000, banned: true },
];
A.ingest({ installationId: 'inst-cccccccccccc', sessionId: 'sess-9-eeeeeeee', device: { platform: 'Web' }, events: [{ id: 'ev-20000001', name: 'app_open', at: T0 }] }, { now: T0 });
const ov = A.overview(accounts, T0 + 20_000);
check(ov.players.registered === 3 && ov.players.newToday === 1 && ov.players.returningToday === 1, 'registered, new today and returning today');
check(ov.players.installations === 3 && ov.players.anonymousInstallations === 1, 'installations and installations nobody signed in to');
check(ov.players.dau === 3 && ov.players.dauAccounts === 2 && ov.players.wauAccounts === 2 && ov.players.mau === 4 && ov.players.mauAccounts === 3, 'DAU counts active accounts plus anonymous installations; an account last seen 20 days ago counts in MAU, not WAU');
check(ov.players.platforms.some((p: Record<string, any>) => p.platform === 'Android') && ov.players.platforms.some((p: Record<string, any>) => p.platform === 'Windows'), 'players by platform');
check(ov.finance.payingUsers === 1 && ov.finance.payingPercent === 33.33, 'paying users and their share');
check(ov.finance.today.ads.usd === 1300, "today's ad revenue from the report");

// ---------- the financial report ----------
const fr = A.financialReport({ name: 'custom', from: A.clock.dayStart(T0) - 86_400_000, to: A.clock.dayStart(T0) + 2 * 86_400_000 });
check(fr.days.length === 3 && fr.days[1].coinPacksUsd === 4.99 && fr.days[2].refundsUsd === 1.99 && fr.days[0].adsUsd === 0.8, 'daily rows: coin packs, refunds and ads on their own days');
check(fr.totals.adsUsd === 1300.8 && fr.totals.grossUsd === Math.round((1300.8 + 4.99) * 100) / 100, 'range totals add up without double counting');
const c = new Clock(240);
const yd = c.range('yesterday', T0) as { from: number; to: number };
check(yd.to - yd.from === 86_400_000 && c.day(yd.from) === '2026-12-19', 'yesterday in Baku time');
check('error' in c.range('custom', T0, '2026-12-10', '2026-12-01') && 'error' in c.range('nope', T0), 'bad ranges are refused');
check(c.day((c.range('prev_month', T0) as { from: number }).from) === '2026-11-01', 'the previous month starts on the 1st');
check(toCsv(['a', 'b'], [['=SUM(A1)', 'x,y'], [-3.5, null]]) === "a,b\r\n'=SUM(A1),\"x,y\"\r\n-3.5,\r\n", 'CSV export quotes commas and defuses formulas');
check(normDay('20.12.2026') === '2026-12-20' && normDay('12/20/2026') === '2026-12-20' && normDay('x') === undefined, 'dates in common formats');
check(parseCsv('a;b\n"1";"2"\n').length === 2, 'semicolon CSV');

// ---------- roles and the audit log ----------
A.setRole('Mod@Example.com', 'moderator', 'boss@example.com');
check(A.roleOf('mod@example.com') === 'moderator' && A.roleOf('nobody@example.com') === undefined, 'a moderator role, e-mail case ignored');
check(A.removeRole('mod@example.com') && A.roleOf('mod@example.com') === undefined, 'a role can be removed');
const id = A.audit({ adminId: 'boss', adminEmail: 'boss@example.com', role: 'super', action: 'POST /api/admin/users/:id/qut', targetUser: 'u1', previousValue: { qut: 0 }, newValue: { qut: 500 }, reason: 'test', status: 200 });
check(A.auditList({ target: 'u1' }).rows[0].newValue.qut === 500, 'an audit entry keeps the previous and new value');
check(throws(() => db.prepare('UPDATE admin_audit_logs SET reason = ? WHERE id = ?').run('x', id)) && throws(() => db.prepare('DELETE FROM admin_audit_logs').run()), 'the audit log cannot be changed or deleted');

// ---------- settings, erasure ----------
check(!A.collecting(), 'collection is off until an admin turns it on');
A.setSetting('collect', '1', 'boss');
check(A.collecting(), 'collection on');
A.forgetUser('u1');
check((db.prepare(`SELECT COUNT(*) AS n FROM installation_accounts WHERE user_id = 'u1'`).get() as { n: number }).n === 0 && (db.prepare(`SELECT COUNT(*) AS n FROM player_events WHERE user_id = 'u1'`).get() as { n: number }).n === 0, 'a deleted account loses its device links and events');
check((db.prepare(`SELECT COUNT(*) AS n FROM purchases WHERE user_id = 'deleted'`).get() as { n: number }).n >= 3, 'its sales stay in the revenue, without the account id');
check(A.prune(T0 + 400 * 86_400_000) > 0, 'events older than the retention are deleted');
check((db.prepare('SELECT COUNT(*) AS n FROM app_sessions WHERE started_at < ?').get(T0 + 5 * 86_400_000) as { n: number }).n === 0 && (db.prepare('SELECT COUNT(*) AS n FROM installations WHERE last_seen < ?').get(T0 + 5 * 86_400_000) as { n: number }).n === 0, 'sessions and idle installations older than the retention go too (privacy rules v4: at most 13 months)');

// ---------- outside sources: the AdMob report and Google's orders (with a stand-in fetch, no network) ----------
check(admobConfig({}) === undefined && admobConfig({ ADMOB_PUBLISHER_ID: 'pub-1', ADMOB_CLIENT_ID: 'c', ADMOB_CLIENT_SECRET: 's', ADMOB_REFRESH_TOKEN: 'r' })?.publisherId === 'pub-1', 'AdMob API only with all four settings');
const calls: string[] = [];
const fakeFetch = (async (url: string, init?: RequestInit) => {
  calls.push(String(url));
  if (String(url).includes('oauth2')) return new Response(JSON.stringify({ access_token: 'at' }));
  check(JSON.parse(String(init?.body)).reportSpec.dateRange.startDate.day === 18, 'the report asks for the right days');
  return new Response(JSON.stringify([
    { header: { localizationSettings: { currencyCode: 'USD' } } },
    { row: { dimensionValues: { DATE: { value: '20261218' }, AD_UNIT: { value: 'ca-app-pub-1/2' }, COUNTRY: { value: 'AZ' } }, metricValues: { ESTIMATED_EARNINGS: { microsValue: '2500000' }, IMPRESSIONS: { integerValue: '900' } } } },
    { footer: { matchingRowCount: '1' } },
  ]));
}) as typeof fetch;
const rep = await fetchAdmobReport({ publisherId: 'pub-1', clientId: 'c', clientSecret: 's', refreshToken: 'r' }, '2026-12-18', '2026-12-19', fakeFetch);
check(rep.length === 1 && rep[0].day === '2026-12-18' && rep[0].earningsMicros === 2_500_000 && rep[0].impressions === 900 && rep[0].currency === 'USD' && calls.length === 2, 'AdMob network report rows are read');
const o = parseOrder({ state: 'PROCESSED', total: { currencyCode: 'AZN', units: '8', nanos: 490000000 }, tax: { currencyCode: 'AZN', units: '1', nanos: 290000000 }, developerRevenueInBuyerCurrency: { currencyCode: 'AZN', units: '6', nanos: 120000000 } });
check(o.grossMicros === 8_490_000 && o.taxMicros === 1_290_000 && o.netMicros === 6_120_000 && o.currency === 'AZN' && moneyMicros(undefined) === undefined, "Google's order money is read in micros");
// ---------- the website's counters ----------
{
  const day1 = Date.UTC(2026, 11, 21, 19, 30); // 2026-12-21 23:30 in Baku
  const day2 = day1 + 60 * 60_000; // 2026-12-22 00:30 in Baku: the next local day
  const sc = new SiteCounter((k, now) => A.countSite(k, now));
  check(sc.hit('google_play', '1.2.3.4', day1) && !sc.hit('google_play', '1.2.3.4', day1 + 60_000), 'a second click from the same address within 30 minutes is not counted again');
  check(sc.hit('itch', '1.2.3.4', day1) && sc.hit('google_play', '5.6.7.8', day1), 'another card, or another address, is counted');
  check(sc.hit('google_play', '1.2.3.4', day2), 'the same address counts again after 30 minutes');
  check(!sc.hit('evil', '1.2.3.4', day1) && !sc.hit(undefined, '1.2.3.4', day1) && !sc.hit('<script>', '9.9.9.9', day1), 'only the known keys are counted');
  const all = A.site(0, day2 + 86_400_000);
  check(all.totals.google_play === 3 && all.totals.itch === 1 && all.totals.visit === 0 && Object.keys(all.totals).length === SITE_KEYS.length, 'totals per key');
  check(all.daily.length === 2 && all.daily[0].day === '2026-12-21' && all.daily[0].google_play === 2 && all.daily[1].day === '2026-12-22' && all.daily[1].google_play === 1, 'days follow Baku time');
  check(all.since === '2026-12-21', 'the first counted day');
  const one = A.site(A.clock.dayStart(day2), A.clock.dayStart(day2) + 86_400_000);
  check(one.totals.google_play === 1 && one.totals.itch === 0 && one.daily.length === 1, 'a one-day range');
  const cols = db.prepare('PRAGMA table_info(site_counts)').all() as { name: string }[];
  check(cols.map((c) => c.name).join(',') === 'day,key,count', 'the table holds only the day, the key and the number');
  check(isWebGameStart('GET', '/index.pck', undefined) && isWebGameStart('GET', '/index.pck', 'bytes=0-') && !isWebGameStart('GET', '/index.pck', 'bytes=1000-') && !isWebGameStart('GET', '/index.js', undefined) && !isWebGameStart('HEAD', '/index.pck', undefined), 'a web game start is the first request for the game pack');
}

// ---------- behaviour: session length, where players leave, screens, modes, the lesson, who comes back ----------
{
  const e2 = new Economy(':memory:');
  const B = new Analytics(e2.db as DatabaseSync, { utcOffsetMin: 240 });
  B.setSetting('collect', '1', 'test', T0);
  const D = 86_400_000, M = 60_000;
  let n = 0;
  const ev = (name: string, at: number, data?: Record<string, unknown>) => ({ id: `bev-${String(++n).padStart(8, '0')}`, name, at, data });
  const send = (inst: string, sid: string, at: number, events: ReturnType<typeof ev>[]) => B.ingest({ installationId: inst, sessionId: sid, device: { platform: 'Android', app: '1.0' }, events }, { now: at });
  // player 1, day 0: home 2 min, the lesson to step 3 then closed, 2 min in the background, the setup screen, a game left at round 4
  const P1 = 'inst-beh-111111', P2 = 'inst-beh-222222';
  send(P1, 'sess-beh-1-a', T0 + 20 * M, [
    ev('app_open', T0), ev('screen', T0, { name: 'home' }),
    ev('screen', T0 + 2 * M, { name: 'game' }), ev('game_start', T0 + 2 * M, { mode: 'ai' }),
    ev('tutorial_step', T0 + 2 * M, { step: 'intro', n: 0 }), ev('tutorial_step', T0 + 3 * M, { step: 'king', n: 1 }), ev('tutorial_step', T0 + 4 * M, { step: 'move', n: 2 }),
    ev('tutorial_end', T0 + 5 * M, { step: 'move', n: 2, done: 0 }),
    ev('heartbeat', T0 + 5 * M, { seconds: 60 }), ev('heartbeat', T0 + 6 * M, { seconds: 60 }),
    ev('app_background', T0 + 6 * M, { seconds: 0 }), ev('app_foreground', T0 + 8 * M),
    ev('screen', T0 + 8 * M, { name: 'setup' }), ev('screen', T0 + 9 * M, { name: 'game' }), ev('game_start', T0 + 9 * M, { mode: 'hotseat' }),
    ev('heartbeat', T0 + 9 * M, { seconds: 60 }), ev('game_leave', T0 + 12 * M, { mode: 'hotseat', rounds: 4 }),
    ev('session_ended', T0 + 12 * M, { seconds: 120 }),
  ]);
  const s1 = (e2.db as DatabaseSync).prepare(`SELECT last_screen AS l FROM app_sessions WHERE session_id = 'sess-beh-1-a'`).get() as { l: string };
  check(s1.l === 'game:hotseat', 'a session keeps where it was last (inside a game: its mode)');
  // player 1 comes back on day 1 and wins a game; player 2 is new on day 0, opens the app for 30 s and is gone
  send(P1, 'sess-beh-1-b', T0 + D + 10 * M, [ev('app_open', T0 + D), ev('screen', T0 + D, { name: 'game' }), ev('game_start', T0 + D, { mode: 'ai' }), ev('heartbeat', T0 + D + M, { seconds: 60 }), ev('game_end', T0 + D + 2 * M, { mode: 'ai', result: 'won', rounds: 30 }), ev('session_ended', T0 + D + 2 * M, { seconds: 60 })]);
  send(P2, 'sess-beh-2-a', T0 + 30_000, [ev('app_open', T0), ev('screen', T0, { name: 'home' })]);
  const b = B.behavior(B.clock.dayStart(T0), B.clock.dayStart(T0) + 2 * D, T0 + D + 20 * M);
  check(b.sessions.count === 3 && b.sessions.players === 2, 'sessions and players in the period');
  check(b.sessions.buckets.find((x) => x.key === 'lt1')!.sessions === 1 && b.sessions.buckets.find((x) => x.key === '5_15')!.sessions === 1, 'session lengths fall in their buckets (a killed app counts its last event)');
  check(b.exits.some((x) => x.place === 'home' && x.sessions === 1) && b.exits.some((x) => x.place === 'game:hotseat'), 'where the ended sessions were last');
  check(b.quickExits.length === 1 && b.quickExits[0].place === 'home', 'sessions shorter than a minute and where they ended');
  const home = b.screens.find((x) => x.name === 'home')!, setup = b.screens.find((x) => x.name === 'setup')!, game = b.screens.find((x) => x.name === 'game')!;
  check(home.players === 2 && home.opens === 2, 'screen opens and players');
  check(setup.minutes === 1, 'the time on a screen is its foreground time');
  check(game.minutes === 4 + 3 + 2, 'time in the background is not counted');
  const ai = b.modes.find((x) => x.mode === 'ai')!, hs = b.modes.find((x) => x.mode === 'hotseat')!;
  check(ai.started === 2 && ai.won === 1 && hs.started === 1 && hs.left === 1 && hs.avgRoundsLeft === 4, 'games begun, won and left per mode');
  check(b.tutorial.started === 1 && b.tutorial.finished === 0 && b.tutorial.steps.length === 3 && b.tutorial.closedAt[0].step === 'move', 'the lesson: steps reached and where it was closed');
  check(b.funnel.find((x) => x.key === 'installed')!.players === 2 && b.funnel.find((x) => x.key === 'tutorial_started')!.players === 1 && b.funnel.find((x) => x.key === 'came_back')!.players === 1, 'the funnel of new installations');
  check(b.retention.d1.eligible === 2 && b.retention.d1.back === 1 && b.retention.d1.percent === 50 && b.retention.d7.eligible === 0, 'day-1 retention; day 7 has not come yet');
  check(b.retention.cohorts[0].installs === 2 && b.retention.cohorts[0].d1 === 50 && b.retention.cohorts[0].d7 === null, 'retention per first day');
  const off = B.ingest({ installationId: P2, sessionId: 'sess-beh-2-a', events: [ev('screen', T0, { name: 'home', secret: 'x' })] }, { now: T0 });
  check('accepted' in off && (e2.db as DatabaseSync).prepare(`SELECT data FROM player_events WHERE event_id = ?`).get(`bev-${String(n).padStart(8, '0')}`) !== undefined, 'a screen event is stored');
  check(!JSON.stringify(B.behavior(0, T0 + 2 * D, T0 + D)).includes('secret'), 'fields an event does not know are dropped');
}

console.log('analytics-test: all passed');
