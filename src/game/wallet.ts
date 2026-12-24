// Qut: the store's currency, kept on the server with the account (never in the app). The server runs every
// action below inside one database transaction (server/economy.ts).
// What it buys and what pays it, all from shared/store.json → qut:
//   - Qut packs: Google Play consumables / itch.io sub-products  qut_<amount>
//   - chests: one ruler each (shop: Standart 500, Nadir 1 200, Epik 2 500). First the rarity by the chest's
//     odds, then any ruler of it on sale. A ruler the account already has comes as duplicate Qut by rarity.
//     The odds are shown before paying. Paid chests are closed in chestBanCountries and for minors.
//   - rulers for Qut (shared/roster.json): Standart, Nadir and Epik by fame tier; a whole state's
//     collection at once; the weekly sale of three Epic rulers
//   - free: the starter chest, the 365-day login streak (missed days restorable for Qut within a few
//     days), rewarded videos (confirmed by the ad network to the server), levels, daily missions,
//     online games that qualify, and the weekly leaderboard
// Every function here is pure: the server gives the time and the dice.
import store from '../../shared/store.json';
import type { Entitlements } from './store';
import { COLLECTIONS, RARITIES, ROSTER, RULER_BY_ID, SHOP_CONFIG, collectionOf, directSale, giveRuler, onSale, ownsRuler, priceOf, type Rarity, type RosterRuler } from './roster';

export interface QutPack { id: string; qut: number; bonus: number; usd: number; best?: boolean; popular?: boolean }
export interface Chest { id: string; cost: number; rulers: number; odds: number[]; popular?: boolean; epicAtLeast?: number; fresh?: boolean }
export interface Mission { id: string; stat: string; target: number; qut: number; text: string }

const Q = (store as unknown as { qut: {
  packs: QutPack[]; chests: Chest[]; chestBanCountries: string[]; chestMinAge: number; starterChest: string; starterOdds?: number[]; starterRulers?: number;
  rotation: { count: number; rarity: Rarity; discount: number };
  weeklyChest: { cost: number; size: Record<Rarity, number>; weights?: Partial<Record<Rarity, number>>; rotationFrom?: string };
  streak: {
    days: { qut?: number; chest?: string }[];
    after: { from: number; to: number; qut: number }[];
    monthly: { every: number; chests: string[] };
    milestones: Record<string, { qut?: number; chest?: string }>;
    xp: number;
    restore: { windowDays: number; base: number; perDay: number; cap: number };
  };
  video: { qut: number; perDay: number }; level: { xpPerLevel: number; qut: number };
  online: { win: number; loss: number; perDay: number; perOpponentPerDay: number; minRounds: number; minMinutes: number; minOwnRoundsShare: number; surrenderMinMinutes: number };
  invite: { qut: number; days: number; maxRewards: number };
  leaderboard: { win: number; loss: number; rewards: { from: number; to: number; qut: number }[]; participation: { minGames: number; qut: number }; show: number };
  xp: { played: number; won: number; perRound: number; maxRounds: number; perKill: number; maxKills: number };
  missions: Mission[]; missionsPerDay: number; dayOffsetHours: number;
} }).qut;
export const QUT = Q;
export const RARITY = ['Standart', 'Nadir', 'Epik'];

export interface Wallet {
  qut: number;
  /** all XP ever earned */
  xp: number;
  /** the highest level whose reward was taken (level 1 has none) */
  levelPaid: number;
  /** the login streak: its length and the Baku day number of the last claim */
  streak?: { count: number; last: number };
  /** when the starter chest was opened */
  starter?: number;
  /** this week's chest: the rulers already drawn from it */
  weekly?: { week: number; opened: string[] };
  /** today's online games that paid Qut, and how many of them against each opponent */
  online?: { day: string; n: number; vs: Record<string, number> };
  /** this week's leaderboard line, and last week's until it is paid */
  lb?: { week: number; pts: number; games: number; wins: number };
  lbPrev?: { week: number; pts: number; games: number; wins: number };
  video?: { day: string; n: number };
  missions?: { day: string; progress: Record<string, number>; claimed: string[] };
  /** rulers that came from Qut (chests, purchases for Qut, free chests): kept when a store purchase is refunded */
  rulers?: string[];
  /** the last moves, newest last (support and refunds) */
  log?: { at: number; what: string; qut: number; note?: string }[];
}

export function ensureWallet(u: { wallet?: Wallet }): Wallet {
  const w = (u.wallet ??= { qut: 0, xp: 0, levelPaid: 1 });
  w.qut ??= 0;
  w.xp ??= 0;
  w.levelPaid ??= 1;
  return w;
}

function log(w: Wallet, at: number, what: string, qut: number, note?: string) {
  (w.log ??= []).push(note ? { at, what, qut, note } : { at, what, qut });
  if (w.log.length > 80) w.log.splice(0, w.log.length - 80);
}

// ---------- time (Baku) ----------

const DAY = 86_400_000;
const shift = () => Q.dayOffsetHours * 3_600_000;
/** "2026-12-19": the Baku calendar day */
export const dayKey = (now: number) => new Date(now + shift()).toISOString().slice(0, 10);
/** Days since 1970-01-01 (Baku) */
export const dayNumber = (now: number) => Math.floor((now + shift()) / DAY);
/** Weeks from Monday to Monday (1970-01-01 was a Thursday) */
export const weekNumber = (now: number) => Math.floor((dayNumber(now) + 3) / 7);
/** When the week of `now` ends (ms) */
export const weekEnds = (now: number) => ((weekNumber(now) + 1) * 7 - 3) * DAY - shift();
/** When the day of `now` ends (ms) */
export const dayEnds = (now: number) => (dayNumber(now) + 1) * DAY - shift();

/** A small seeded generator (the rotation and the day's missions are the same for everyone) */
function seeded(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---------- levels ----------

/** XP needed to reach level L from level 1 */
export const xpForLevel = (L: number) => (Q.level.xpPerLevel * L * (L - 1)) / 2;
export function levelOf(xp: number): number {
  let L = 1;
  while (xpForLevel(L + 1) <= xp) L++;
  return L;
}

/** XP of one credited game, from its achievement summary */
export function xpOfGame(sum: Record<string, number | string>): number {
  const n = (k: string) => Math.max(0, Number(sum[k]) || 0);
  const x = Q.xp;
  return x.played * n('played') + x.won * n('won') + x.perRound * Math.min(n('roundsAlive'), x.maxRounds) + x.perKill * Math.min(n('kills'), x.maxKills);
}

/** The day's missions (the same for everyone) */
export function missionsOf(now: number): Mission[] {
  const r = seeded(dayNumber(now) * 7919 + 17);
  const pool = Q.missions.slice();
  for (let i = pool.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [pool[i], pool[j]] = [pool[j], pool[i]];
  }
  return pool.slice(0, Q.missionsPerDay);
}

function todayMissions(w: Wallet, now: number) {
  const day = dayKey(now);
  if (!w.missions || w.missions.day !== day) w.missions = { day, progress: {}, claimed: [] };
  return w.missions;
}

/** A game the server credited: XP and the day's mission progress */
export function addGame(w: Wallet, sum: Record<string, number | string>, now: number): number {
  const xp = xpOfGame(sum);
  w.xp += xp;
  const m = todayMissions(w, now);
  for (const mi of missionsOf(now)) {
    const v = Math.max(0, Number(sum[mi.stat]) || 0);
    if (v) m.progress[mi.id] = (m.progress[mi.id] ?? 0) + v;
  }
  return xp;
}

// ---------- chests (crates) ----------

export interface ChestGate { country: string; minor: boolean }

/** Why paid chests are closed for this player ('' = open) */
export function chestBlocker(g: ChestGate): string {
  if (g.country && Q.chestBanCountries.includes(g.country.toUpperCase())) return 'Sandıqlar sənin ölkəndə bağlıdır';
  if (g.minor) return '{age} yaşdan kiçiklər üçün sandıqlar bağlıdır';
  return '';
}

/** One ruler out of a chest. `duplicate`: the account already had it, so it came as `qut` instead. */
export interface Drop { rulerId: string; civId: string; level?: number; rarity: Rarity; duplicate?: boolean; qut?: number }

const POOL: Partial<Record<Rarity, RosterRuler[]>> = {};
const pool = (rar: Rarity) => (POOL[rar] ??= ROSTER.filter((r) => r.rarity === rar && onSale(r)));

/** Roll a chest: first the rarity by the chest's odds, then any ruler of it on sale, each as likely. A ruler the
 *  account already has is not added twice: it comes as its rarity's duplicate Qut (shop.duplicateQut). */
export function rollChest(e: Entitlements, chest: Chest, rand: (n: number) => number): { drops: Drop[]; dupQut: number } {
  const held: Entitlements = { owned: [...(e.owned ?? [])], premium: e.premium, freeLevel1: e.freeLevel1 };
  const drops: Drop[] = [];
  let dupQut = 0;
  for (let i = 0; i < chest.rulers; i++) {
    // odds in tenths of a percent (0.5% Legendary): one roll over the scaled total
    const odds = RARITIES.map((_, i) => Math.round((chest.odds[i] ?? 0) * 10));
    let roll = rand(odds.reduce((a, b) => a + b, 0));
    let k = 0;
    const last = RARITIES.length - 1;
    while (k < last && roll >= odds[k]) { roll -= odds[k]; k++; }
    // an empty pool (every ruler of a rarity on hold): the nearest rarity
    let rar: Rarity | undefined;
    for (const alt of [k, k - 1, k + 1, k - 2, k + 2, k - 3, k + 3]) if (alt >= 0 && alt <= last && pool(RARITIES[alt]).length) { rar = RARITIES[alt]; break; }
    if (!rar) continue;
    const list = pool(rar);
    let r = list[rand(list.length)];
    // a fresh chest (the starter): a few more tries for a ruler the account does not have yet
    for (let t = 0; chest.fresh && t < 20 && ownsRuler(held, r); t++) r = list[rand(list.length)];
    const level = r.legacy ? Number(r.legacy.split(':')[1]) : undefined;
    if (ownsRuler(held, r)) {
      const q = SHOP_CONFIG.duplicateQut[rar];
      dupQut += q;
      drops.push({ rulerId: r.id, civId: r.civId, level, rarity: rar, duplicate: true, qut: q });
    } else {
      giveRuler(held, r);
      drops.push({ rulerId: r.id, civId: r.civId, level, rarity: rar });
    }
  }
  return { drops, dupQut };
}

// ---------- actions (each returns an error text, or what happened) ----------

export type Result<T> = { error: string } | T;

function giveDrops(e: Entitlements, w: Wallet, drops: Drop[]) {
  for (const d of drops) {
    if (d.duplicate) continue;
    const r = RULER_BY_ID.get(d.rulerId)!;
    giveRuler(e, r);
    // rulers that came from Qut stay when a store purchase of the same old id is refunded
    const k = r.legacy ?? r.id;
    if (!(w.rulers ??= []).includes(k)) w.rulers.push(k);
  }
}

const chestOf = (id: string) => Q.chests.find((c) => c.id === id);

export function openChest(w: Wallet, e: Entitlements, chestId: string, gate: ChestGate, rand: (n: number) => number, now: number): Result<{ drops: Drop[]; dupQut: number }> {
  const chest = chestOf(chestId);
  if (!chest) return { error: 'Sandıq tapılmadı' };
  const why = chestBlocker(gate);
  if (why) return { error: why };
  if (w.qut < chest.cost) return { error: 'Qut çatmır' };
  const r = rollChest(e, chest, rand);
  w.qut -= chest.cost;
  log(w, now, `chest:${chest.id}`, -chest.cost, r.drops.map((d) => d.rulerId).join(','));
  giveDrops(e, w, r.drops);
  if (r.dupQut) { w.qut += r.dupQut; log(w, now, 'duplicate', r.dupQut, r.drops.filter((d) => d.duplicate).map((d) => d.rulerId).join(',')); }
  return r;
}

/** A free chest (login streak, starter): where chests are closed, its price in Qut instead */
function freeChest(w: Wallet, e: Entitlements, chestId: string, gate: ChestGate, rand: (n: number) => number, now: number, why: string, own?: { odds?: number[]; rulers?: number; fresh?: boolean }): { drops: Drop[]; qut: number } {
  const base = chestOf(chestId);
  if (!base) return { drops: [], qut: 0 };
  // a free chest may have odds and a ruler count of its own (the starter chest: 3 Standard rulers);
  // where chests are closed, the chest's Qut value for each ruler
  const rulers = own?.rulers ?? base.rulers;
  const chest: Chest = own ? { ...base, odds: own.odds ?? base.odds, rulers, cost: Math.round(base.cost * rulers / base.rulers), fresh: own.fresh } : base;
  if (chestBlocker(gate)) {
    w.qut += chest.cost;
    log(w, now, `${why}:chest-qut`, chest.cost, chest.id);
    return { drops: [], qut: chest.cost };
  }
  const r = rollChest(e, chest, rand);
  log(w, now, `${why}:chest`, 0, `${chest.id}:${r.drops.map((d) => d.rulerId).join(',')}`);
  giveDrops(e, w, r.drops);
  if (r.dupQut) { w.qut += r.dupQut; log(w, now, 'duplicate', r.dupQut, r.drops.filter((d) => d.duplicate).map((d) => d.rulerId).join(',')); }
  return { drops: r.drops, qut: r.dupQut };
}

/** The starter chest: once per account, a new player's first rulers. Its own odds and count (store.json
 *  starterOdds, starterRulers: 3 different Standard rulers), not those of the chest it looks like. */
export function claimStarter(w: Wallet, e: Entitlements, gate: ChestGate, rand: (n: number) => number, now: number): Result<{ drops: Drop[]; qut: number }> {
  if (w.starter) return { error: 'Başlanğıc sandığı artıq açılıb' };
  w.starter = now;
  return freeChest(w, e, Q.starterChest, gate, rand, now, 'starter', { odds: Q.starterOdds, rulers: Q.starterRulers, fresh: true });
}

// ---------- rulers for Qut ----------

export function buyRuler(w: Wallet, e: Entitlements, rulerId: string, now: number): Result<{ rulerId: string; price: number }> {
  const r = RULER_BY_ID.get(rulerId);
  if (!r) return { error: 'Hökmdar tapılmadı' };
  if (ownsRuler(e, r)) return { error: 'Bu artıq səndədir' };
  if (!onSale(r)) return { error: 'Bu hökmdar hələ satışda deyil' };
  if (!directSale(r)) return { error: 'Bu hökmdar yalnız sandıqdan çıxır' };
  const price = rulerPrice(r, now);
  if (w.qut < price) return { error: 'Qut çatmır' };
  w.qut -= price;
  log(w, now, 'ruler', -price, r.id);
  giveDrops(e, w, [{ rulerId: r.id, civId: r.civId, rarity: r.rarity }]);
  return { rulerId: r.id, price };
}

/** A ruler's price now: the weekly sale takes its discount off */
export function rulerPrice(r: RosterRuler, now: number): number {
  const base = priceOf(r);
  return rotationOf(now).includes(r.id) ? Math.round(base * (1 - (Q.rotation.discount ?? 0))) : base;
}

/** A collection (one state's rulers): what is missing, and what of it can be bought at once (its Epic rulers;
 *  the missing Standard and Rare ones come from crates) */
export function collectionState(e: Entitlements, civId: string, now: number) {
  const all = collectionOf(civId);
  const missing = all.filter((r) => !ownsRuler(e, r));
  const buyable = missing.filter(directSale);
  return {
    civId,
    total: all.length,
    owned: all.length - missing.length,
    missing: missing.map((r) => r.id),
    buyable: buyable.map((r) => r.id),
    cost: buyable.reduce((a, r) => a + rulerPrice(r, now), 0),
  };
}

/** Buy a collection's missing Epic rulers at once. `expect` = the cost the player saw
 *  (a price that changed in between refuses instead of charging something else). */
export function completeCollection(w: Wallet, e: Entitlements, civId: string, expect: number, now: number): Result<{ rulers: string[]; cost: number }> {
  if (!COLLECTIONS.includes(civId)) return { error: 'Kolleksiya tapılmadı' };
  const st = collectionState(e, civId, now);
  if (!st.buyable.length) return { error: 'Bu kolleksiyada alınacaq hökmdar yoxdur' };
  if (st.cost !== expect) return { error: 'Qiymət dəyişib, yenidən bax' };
  if (w.qut < st.cost) return { error: 'Qut çatmır' };
  w.qut -= st.cost;
  log(w, now, `collection:${civId}`, -st.cost, st.buyable.join(','));
  giveDrops(e, w, st.buyable.map((id) => { const r = RULER_BY_ID.get(id)!; return { rulerId: id, civId: r.civId, rarity: r.rarity }; }));
  return { rulers: st.buyable, cost: st.cost };
}

// ---------- the week's chest ----------

/** The week's chest before the rotation below: each week on its own, so a Legendary could come back the next week.
 *  Weeks before qut.weeklyChest.rotationFrom keep it, so a chest that players are already opening never changes. */
function legacyWeek(week: number): Record<Rarity, string[]> {
  const r = seeded(week * 7727 + 11);
  const out = {} as Record<Rarity, string[]>;
  for (const rar of RARITIES) {
    const list = pool(rar).map((x) => x.id);
    for (let i = list.length - 1; i > 0; i--) {
      const j = Math.floor(r() * (i + 1));
      [list[i], list[j]] = [list[j], list[i]];
    }
    out[rar] = list.slice(0, Q.weeklyChest.size[rar]);
  }
  return out;
}

/** The first week of the rotation (qut.weeklyChest.rotationFrom, a Monday in Baku; none = never) */
export const weeklyRotationFrom = (): number =>
  Q.weeklyChest.rotationFrom ? weekNumber(Date.parse(`${Q.weeklyChest.rotationFrom}T12:00:00Z`)) : Infinity;

const shuffled = (ids: string[], r: () => number) => {
  const a = ids.slice();
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
};
const sameSet = (a: string[], b: string[]) => a.length === b.length && a.every((id) => b.includes(id));

/** The Legendaries' order: every Legendary on sale in a shuffled round, none again until all of them came; the next
 *  round is shuffled anew and never starts with the one that ended the last round. */
const LEG_ROUNDS = new Map<string, string[]>();
function legendaryRound(c: number, ids: string[], from: number): string[] {
  const key = `${c}:${ids.length}:${from}`;
  const hit = LEG_ROUNDS.get(key);
  if (hit) return hit;
  const round = shuffled(ids, seeded(c * 6151 + 29));
  const before = c > 0 ? legendaryRound(c - 1, ids, from)[ids.length - 1] : legacyWeek(from - 1).legendary[0];
  if (round.length > 1 && round[0] === before) [round[0], round[1]] = [round[1], round[0]];
  LEG_ROUNDS.set(key, round);
  return round;
}
function legendariesOf(week: number, from: number): string[] {
  const ids = pool('legendary').map((x) => x.id);
  const k = Math.min(Q.weeklyChest.size.legendary ?? 0, ids.length);
  const out: string[] = [];
  for (let i = (week - from) * k; out.length < k; i++) {
    const id = legendaryRound(Math.floor(i / ids.length), ids, from)[i % ids.length];
    if (!out.includes(id)) out.push(id);
  }
  return out;
}

/** Standard, Rare and Epic: by chance each week. Some of last week's rulers can come again, never the very same set. */
const CHANCE_WEEKS = new Map<string, string[]>();
function chanceOf(rar: Rarity, week: number, from: number): string[] {
  const ids = pool(rar).map((x) => x.id);
  const k = Math.min(Q.weeklyChest.size[rar] ?? 0, ids.length);
  const key = (wk: number) => `${rar}:${wk}:${from}:${ids.length}:${k}`;
  // walk forward from the last week worked out (each week is checked against the week before it)
  let wk = week;
  while (wk > from && !CHANCE_WEEKS.has(key(wk - 1))) wk--;
  let prev = wk > from ? CHANCE_WEEKS.get(key(wk - 1))! : legacyWeek(from - 1)[rar];
  for (; wk <= week; wk++) {
    let pick: string[] = [];
    for (let attempt = 0; attempt < 20; attempt++) {
      pick = shuffled(ids, seeded(wk * 7727 + 11 + RARITIES.indexOf(rar) * 104_729 + attempt * 15_485_863)).slice(0, k);
      if (ids.length <= k || !sameSet(pick, prev)) break;
    }
    CHANCE_WEEKS.set(key(wk), pick);
    prev = pick;
  }
  return prev;
}

/** The week's chest: the same rulers for everyone, chosen by the week number. From qut.weeklyChest.rotationFrom
 *  on, the Legendary is new every week (a shuffled round of all of them) and the rest come by chance. */
export function weeklyPool(now: number): string[] {
  const week = weekNumber(now);
  const from = weeklyRotationFrom();
  if (week < from) return RARITIES.flatMap((rar) => legacyWeek(week)[rar]);
  return RARITIES.flatMap((rar) => (rar === 'legendary' ? legendariesOf(week, from) : chanceOf(rar, week, from)));
}

const weeklyOf = (w: Wallet, now: number) => {
  const week = weekNumber(now);
  if (!w.weekly || w.weekly.week !== week) w.weekly = { week, opened: [] };
  return w.weekly;
};

/** The rulers still in this player's chest for the week: the week's rulers not opened yet. A ruler the
 *  player already held before stays in it (eFootball-like): drawn, it pays its duplicate Qut and leaves. */
export function weeklyLeft(w: Wallet, now: number): string[] {
  const opened = w.weekly?.week === weekNumber(now) ? w.weekly.opened : [];
  return weeklyPool(now).filter((id) => !opened.includes(id));
}

/** Each rarity's weight in the week's chest draw (store.json qut.weeklyChest.weights; missing = 1) */
const weeklyWeight = (r: RosterRuler) => (Q.weeklyChest.weights?.[r.rarity] ?? 1);

/** The chance (0…1) that the next opening of the week's chest gives an Epic or Legendary ruler */
export function weeklyEpicChance(left: string[]): number {
  const rs = left.map((id) => RULER_BY_ID.get(id)!);
  const total = rs.reduce((a, r) => a + weeklyWeight(r), 0);
  return total ? rs.filter((r) => r.rarity === 'epic' || r.rarity === 'legendary').reduce((a, r) => a + weeklyWeight(r), 0) / total : 0;
}

/** The chance (0…1) of each rarity at the next opening of the week's chest: it changes with every opening,
 *  so the page shows these before each one */
export function weeklyOdds(left: string[]): Record<Rarity, number> {
  const rs = left.map((id) => RULER_BY_ID.get(id)!);
  const total = rs.reduce((a, r) => a + weeklyWeight(r), 0);
  const of = (k: Rarity) => (total ? rs.filter((r) => r.rarity === k).reduce((a, r) => a + weeklyWeight(r), 0) / total : 0);
  return { standard: of('standard'), rare: of('rare'), epic: of('epic'), legendary: of('legendary') };
}

/** Open the week's chest: one of the rulers still in it, by its rarity's weight (Epics come out later);
 *  it leaves this player's chest for the week. Every ruler of the chest comes out in the end. */
export function openWeekly(w: Wallet, e: Entitlements, gate: ChestGate, rand: (n: number) => number, now: number): Result<{ drop: Drop; left: number; dupQut: number }> {
  const why = chestBlocker(gate);
  if (why) return { error: why };
  const wk = weeklyOf(w, now);
  const left = weeklyLeft(w, now);
  if (!left.length) return { error: 'Bu həftənin sandığı bitdi' };
  if (w.qut < Q.weeklyChest.cost) return { error: 'Qut çatmır' };
  // a weighted pick with the same dice: one roll over the weights' total
  const rs = left.map((id) => RULER_BY_ID.get(id)!);
  const scale = 1000;
  const weights = rs.map((r) => Math.round(weeklyWeight(r) * scale));
  let roll = rand(weights.reduce((a, x) => a + x, 0));
  let k = 0;
  while (roll >= weights[k]) roll -= weights[k++];
  const r = rs[k];
  wk.opened.push(r.id);
  w.qut -= Q.weeklyChest.cost;
  log(w, now, 'chest:weekly', -Q.weeklyChest.cost, r.id);
  const level = r.legacy ? Number(r.legacy.split(':')[1]) : undefined;
  let drop: Drop;
  let dupQut = 0;
  if (ownsRuler(e, r)) {
    dupQut = SHOP_CONFIG.duplicateQut[r.rarity];
    drop = { rulerId: r.id, civId: r.civId, level, rarity: r.rarity, duplicate: true, qut: dupQut };
    w.qut += dupQut;
    log(w, now, 'duplicate', dupQut, r.id);
  } else {
    drop = { rulerId: r.id, civId: r.civId, level, rarity: r.rarity };
    giveDrops(e, w, [drop]);
  }
  return { drop, left: left.length - 1, dupQut };
}

// ---------- the weekly sale (Epic rulers) ----------

export function rotationOf(now: number): string[] {
  const r = seeded(weekNumber(now) * 104729 + 3);
  // the week's sale: Epics and Legendaries (shop.directSale), any of them as likely
  const pool = ROSTER.filter((x) => (x.rarity === Q.rotation.rarity || x.rarity === 'legendary') && onSale(x)).map((x) => x.id);
  for (let i = pool.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [pool[i], pool[j]] = [pool[j], pool[i]];
  }
  return pool.slice(0, Q.rotation.count);
}

export function buyRotation(w: Wallet, e: Entitlements, rulerId: string, now: number) {
  if (!rotationOf(now).includes(rulerId)) return { error: 'Bu hökmdar bu həftə satışda deyil' };
  return buyRuler(w, e, rulerId, now);
}

// ---------- the login streak ----------

type Gift = { qut?: number; chest?: string };
/** What day `n` (1-based) of the streak gives */
export function streakGift(n: number): Gift {
  const S = Q.streak;
  if (n <= S.days.length) return S.days[n - 1];
  const m = S.milestones[String(n)];
  if (m) return m;
  if (n % S.monthly.every === 0) {
    const k = n / S.monthly.every - 2; // day 60 → the first of the list
    return { chest: S.monthly.chests[((k % S.monthly.chests.length) + S.monthly.chests.length) % S.monthly.chests.length] };
  }
  const a = S.after.find((x) => n >= x.from && n <= x.to);
  return { qut: a?.qut ?? 0 };
}

/** The streak as it stands today: `missed` = days since the last claim that were not claimed;
 *  restorable while missed ≤ windowDays, each missed day at `restoreCost`. */
export function streakState(w: Wallet, now: number) {
  const today = dayNumber(now);
  const s = w.streak;
  const R = Q.streak.restore;
  if (!s) return { count: 0, claimedToday: false, missed: 0, restorable: false, restoreCost: 0, next: 1 };
  const missed = Math.max(0, today - s.last - 1);
  const claimedToday = s.last === today;
  const restorable = missed > 0 && missed <= R.windowDays;
  const cost = restoreCost(s.count) * missed;
  const next = claimedToday ? s.count + 1 : missed === 0 ? s.count + 1 : 1;
  return { count: s.count, claimedToday, missed, restorable, restoreCost: restorable ? cost : 0, next };
}

/** Restoring one missed day of a streak `count` days long: base + perDay × count, at most cap */
export const restoreCost = (count: number) => Math.min(Q.streak.restore.cap, Q.streak.restore.base + Q.streak.restore.perDay * count);

/** Pay to keep a streak whose days were missed (within the window): the missed days count as kept */
export function restoreStreak(w: Wallet, expect: number, now: number): Result<{ count: number; cost: number }> {
  const st = streakState(w, now);
  if (!st.missed) return { error: 'Zəncir qırılmayıb' };
  if (!st.restorable) return { error: 'Bərpa müddəti bitib' };
  if (st.restoreCost !== expect) return { error: 'Qiymət dəyişib, yenidən bax' };
  if (w.qut < st.restoreCost) return { error: 'Qut çatmır' };
  w.qut -= st.restoreCost;
  log(w, now, 'streak:restore', -st.restoreCost, `${st.missed}d@${st.count}`);
  // the missed days are covered: the streak goes on as if yesterday was claimed
  w.streak = { count: st.count + st.missed, last: dayNumber(now) - 1 };
  return { count: w.streak.count, cost: st.restoreCost };
}

/** Today's streak gift. A broken streak that could still be restored needs `restart` (so nobody loses a
 *  long streak by tapping too fast); past the window it simply starts again. */
export function claimStreak(w: Wallet, e: Entitlements, gate: ChestGate, rand: (n: number) => number, now: number, restart = false): Result<{ day: number; qut: number; xp: number; drops: Drop[] }> {
  const st = streakState(w, now);
  if (st.claimedToday) return { error: 'Bu günün mükafatı artıq alınıb' };
  if (st.restorable && !restart) return { error: 'Zəncir qırılıb: bərpa et və ya yenidən başla' };
  const day = st.next;
  w.streak = { count: day, last: dayNumber(now) };
  const g = streakGift(day);
  let qut = 0;
  let drops: Drop[] = [];
  if (g.qut) {
    w.qut += g.qut;
    qut += g.qut;
    log(w, now, `streak:${day}`, g.qut);
  }
  if (g.chest) {
    const r = freeChest(w, e, g.chest, gate, rand, now, `streak:${day}`);
    drops = r.drops;
    qut += r.qut;
  }
  w.xp += Q.streak.xp;
  return { day, qut, xp: Q.streak.xp, drops };
}

// ---------- videos (rewarded ads) ----------

/** A rewarded video the ad network confirmed to the server (server-side verification), once per transaction */
export function creditVideo(w: Wallet, now: number): Result<{ qut: number; left: number }> {
  const day = dayKey(now);
  if (!w.video || w.video.day !== day) w.video = { day, n: 0 };
  if (w.video.n >= Q.video.perDay) return { error: 'Bu günün videoları bitdi' };
  w.video.n++;
  w.qut += Q.video.qut;
  log(w, now, 'video', Q.video.qut);
  return { qut: Q.video.qut, left: Q.video.perDay - w.video.n };
}
/** @deprecated the app's own word is not enough: kept for tests and a dev server (ADS_TRUST_CLIENT) */
export const claimVideo = creditVideo;

// ---------- online games: Qut and the weekly leaderboard ----------

/** What the server knows about one person's part in a finished online game */
export interface OnlineResult {
  gameId: string;
  humans: number;
  won: boolean;
  surrendered: boolean;
  /** minutes from the game's start to this person's surrender (surrendered only) */
  surrenderMinutes?: number;
  /** the round they surrendered in (surrendered only): the rounds they could have played */
  surrenderRound?: number;
  rounds: number;
  /** rounds this person sent orders for themselves (not the computer in their place) */
  ownRounds: number;
  minutes: number;
  /** the other people's account ids */
  opponents: string[];
}

/** Why this game pays no Qut ('' = it pays) */
/** A surrender counts as a loss once the game has run surrenderMinMinutes (15); before that it pays nothing */
export const surrenderCounts = (g: Pick<OnlineResult, 'surrendered' | 'surrenderMinutes'>) =>
  !g.surrendered || (g.surrenderMinutes ?? 0) >= Q.online.surrenderMinMinutes;

/** Why this game does not count as really played ('' = it counts): another person in it, no early surrender,
 *  long enough, played in person. The daily limits come on top of this for the game's own Qut (onlineBlocker). */
export function gameBlocker(g: OnlineResult): string {
  const O = Q.online;
  if (g.humans < 2) return 'solo';
  if (!surrenderCounts(g)) return 'surrendered';
  // a surrender is judged by the game up to that moment
  const rounds = g.surrendered ? (g.surrenderRound ?? g.rounds) : g.rounds;
  const minutes = g.surrendered ? (g.surrenderMinutes ?? 0) : g.minutes;
  if (rounds < O.minRounds || minutes < O.minMinutes) return 'short';
  if (g.ownRounds < rounds * O.minOwnRoundsShare) return 'absent';
  return '';
}

export function onlineBlocker(w: Wallet, g: OnlineResult, now: number): string {
  const O = Q.online;
  const played = gameBlocker(g);
  if (played) return played;
  const d = todayOnline(w, now);
  if (O.perDay > 0 && d.n >= O.perDay) return 'daily';
  if (g.opponents.length && g.opponents.every((o) => (d.vs[o] ?? 0) >= O.perOpponentPerDay)) return 'same-opponent';
  return '';
}

function todayOnline(w: Wallet, now: number) {
  const day = dayKey(now);
  if (!w.online || w.online.day !== day) w.online = { day, n: 0, vs: {} };
  return w.online;
}
function thisWeek(w: Wallet, now: number) {
  const week = weekNumber(now);
  if (!w.lb || w.lb.week !== week) {
    if (w.lb && w.lb.week === week - 1) w.lbPrev = w.lb;
    w.lb = { week, pts: 0, games: 0, wins: 0 };
  }
  return w.lb;
}

/** A finished online game: leaderboard points (not for a surrender) and Qut when it qualifies */
export function creditOnline(w: Wallet, g: OnlineResult, now: number): { qut: number; points: number; blocker: string } {
  const lb = thisWeek(w, now);
  let points = 0;
  if (g.surrendered) g = { ...g, won: false };
  if (surrenderCounts(g) && g.humans >= 2) {
    points = g.won ? Q.leaderboard.win : Q.leaderboard.loss;
    lb.pts += points;
    lb.games++;
    if (g.won) lb.wins++;
  }
  const blocker = onlineBlocker(w, g, now);
  if (blocker) return { qut: 0, points, blocker };
  const d = todayOnline(w, now);
  d.n++;
  for (const o of g.opponents) d.vs[o] = (d.vs[o] ?? 0) + 1;
  const qut = g.won ? Q.online.win : Q.online.loss;
  w.qut += qut;
  log(w, now, g.won ? 'online:win' : 'online:loss', qut, g.gameId);
  return { qut, points, blocker: '' };
}

/** The friend invite's Qut (shared/store.json qut.invite): to the new player and to the one who invited them,
 *  on the ledger as invite:invitee / invite:inviter with the other account's id. Who gets it is decided by
 *  server/invites.ts (rewardPlan); the server pays each side once (once-only keys). */
export function creditInvite(w: Wallet, role: 'invitee' | 'inviter', other: string, now: number): { qut: number } {
  const qut = Q.invite.qut;
  w.qut += qut;
  log(w, now, `invite:${role}`, qut, other);
  return { qut };
}

/** A promo code from the admin: its Qut, on the ledger as promo:<CODE> */
export function creditPromo(w: Wallet, code: string, qut: number, now: number): { qut: number } {
  w.qut += qut;
  log(w, now, 'promo', qut, code);
  return { qut };
}

/** The most Qut one admin gift may hold: a guard against a mistyped extra zero, not a game rule */
export const ADMIN_GIFT_MAX_QUT = 1_000_000;

/** Qut an admin gives straight to an account; on the ledger as admin:qut, with who gave it */
export function creditAdminGift(w: Wallet, qut: number, by: string, now: number): { qut: number; balance: number } {
  w.qut += qut;
  log(w, now, 'admin:qut', qut, by || undefined);
  return { qut, balance: w.qut };
}

/** A promo code as typed: trimmed, upper case; null when it cannot be a code.
 *  A Turkish keyboard writes a capital i as "İ" (and "ı" for a dotless one): both read as the plain I. */
export const normPromo = (s: unknown): string | null => {
  const c = String(s ?? '').trim().replace(/[İı]/g, 'I').replace(/\u0307/g, '').toUpperCase();
  return /^[A-Z0-9_-]{3,32}$/.test(c) ? c : null;
};

/** A week's standings from every account's wallet: best points first, then more wins, then fewer games */
export function standings(wallets: { id: string; name: string; w?: Wallet }[], week: number) {
  const rows = wallets
    .map(({ id, name, w }) => ({ id, name, lb: w?.lb?.week === week ? w.lb : w?.lbPrev?.week === week ? w.lbPrev : undefined }))
    .filter((x) => x.lb && x.lb.games > 0)
    .map((x) => ({ id: x.id, name: x.name, pts: x.lb!.pts, games: x.lb!.games, wins: x.lb!.wins }));
  rows.sort((a, b) => b.pts - a.pts || b.wins - a.wins || a.games - b.games || a.id.localeCompare(b.id));
  return rows.map((r, i) => ({ ...r, rank: i + 1 }));
}

/** The Qut a place in the weekly standings pays (with the participation reward when no place pays) */
export function leaderboardPrize(rank: number, games: number): number {
  const L = Q.leaderboard;
  const r = L.rewards.find((x) => rank >= x.from && rank <= x.to);
  if (r) return r.qut;
  return games >= L.participation.minGames ? L.participation.qut : 0;
}

export function payLeaderboard(w: Wallet, week: number, rank: number, games: number, now: number): Result<{ qut: number }> {
  const qut = leaderboardPrize(rank, games);
  if (!qut) return { error: 'Mükafat yoxdur' };
  w.qut += qut;
  log(w, now, `leaderboard:${week}`, qut, `#${rank}`);
  return { qut };
}

export function claimLevel(w: Wallet, now: number): Result<{ level: number; qut: number }> {
  const level = levelOf(w.xp);
  if (w.levelPaid >= level) return { error: 'Yeni səviyyə yoxdur' };
  w.levelPaid++;
  w.qut += Q.level.qut;
  log(w, now, `level:${w.levelPaid}`, Q.level.qut);
  return { level: w.levelPaid, qut: Q.level.qut };
}

export function claimMission(w: Wallet, id: string, now: number): Result<{ qut: number }> {
  const mi = missionsOf(now).find((m) => m.id === id);
  if (!mi) return { error: 'Bu tapşırıq bu gün yoxdur' };
  const m = todayMissions(w, now);
  if (m.claimed.includes(id)) return { error: 'Bu mükafat artıq alınıb' };
  if ((m.progress[id] ?? 0) < mi.target) return { error: 'Tapşırıq hələ bitməyib' };
  m.claimed.push(id);
  w.qut += mi.qut;
  log(w, now, `mission:${id}`, mi.qut);
  return { qut: mi.qut };
}

// ---------- Qut packs ----------

export const parseQutPack = (id: string): QutPack | undefined => Q.packs.find((p) => p.id === id);
export const packQut = (p: QutPack) => p.qut + (p.bonus ?? 0);

export function creditPack(w: Wallet, p: QutPack, now: number, note?: string) {
  w.qut += packQut(p);
  log(w, now, `pack:${p.id}`, packQut(p), note);
}

/** A refunded pack: its Qut leave the balance (it may go below zero) */
export function refundPack(w: Wallet, p: QutPack, now: number) {
  w.qut -= packQut(p);
  log(w, now, `refund:${p.id}`, -packQut(p));
}

// ---------- what the app gets ----------

export function snapshot(w: Wallet | undefined, e: Entitlements, gate: ChestGate & { minAge: number }, now: number) {
  const wl = w ?? { qut: 0, xp: 0, levelPaid: 1 };
  const level = levelOf(wl.xp);
  const today = dayKey(now);
  const mDay = wl.missions?.day === today ? wl.missions : { day: today, progress: {}, claimed: [] };
  const st = streakState(wl, now);
  const onl = wl.online?.day === today ? wl.online : { n: 0 };
  return {
    qut: wl.qut,
    level,
    xpIn: wl.xp - xpForLevel(level),
    xpNeed: xpForLevel(level + 1) - xpForLevel(level),
    levelReward: Q.level.qut,
    levelPending: Math.max(0, level - wl.levelPaid),
    streak: { ...st, gift: streakGift(st.next), upcoming: Array.from({ length: 7 }, (_, i) => ({ day: st.next + i, ...streakGift(st.next + i) })) },
    starter: { available: !wl.starter, chest: Q.starterChest, odds: Q.starterOdds ?? chestOf(Q.starterChest)?.odds, rulers: Q.starterRulers ?? chestOf(Q.starterChest)?.rulers },
    video: { n: wl.video?.day === today ? wl.video.n : 0, perDay: Q.video.perDay, qut: Q.video.qut },
    online: { n: onl.n, perDay: Q.online.perDay, win: Q.online.win, loss: Q.online.loss, surrenderMinMinutes: Q.online.surrenderMinMinutes },
    leaderboard: { week: weekNumber(now), pts: wl.lb?.week === weekNumber(now) ? wl.lb.pts : 0, games: wl.lb?.week === weekNumber(now) ? wl.lb.games : 0 },
    missions: missionsOf(now).map((m) => ({ id: m.id, text: m.text, target: m.target, qut: m.qut, progress: Math.min(m.target, mDay.progress[m.id] ?? 0), claimed: mDay.claimed.includes(m.id) })),
    weekly: { cost: Q.weeklyChest.cost, pool: weeklyPool(now), opened: wl.weekly?.week === weekNumber(now) ? wl.weekly.opened : [], left: weeklyLeft(wl as Wallet, now), epicChance: weeklyEpicChance(weeklyLeft(wl as Wallet, now)), odds: weeklyOdds(weeklyLeft(wl as Wallet, now)) },
    rotation: { ends: weekEnds(now), discount: Q.rotation.discount, rulers: rotationOf(now).map((id) => ({ id, price: rulerPrice(RULER_BY_ID.get(id)!, now) })) },
    chests: { blocker: chestBlocker(gate), minAge: gate.minAge, list: Q.chests, duplicateQut: SHOP_CONFIG.duplicateQut },
    dayEnds: dayEnds(now),
    weekEnds: weekEnds(now),
    now,
  };
}
