// Qut: the store's currency, kept on the server with the account (never in the app).
// What it buys and what pays it, all from shared/store.json → qut:
//   - Qut packs: Google Play consumables / itch.io sub-products  qut_<amount>
//   - royal chests: random rulers. Rarity = ruler level (Sıradan 1, Nadir 2, Epik 3). Only a ruler the
//     account does not hold can come out; when none of a rarity is left another rarity is given, and when
//     none at all is left the Qut of that ruler comes back. The odds are shown in the app before paying.
//     Paid chests are closed in chestBanCountries and for accounts younger than chestMinAge.
//   - the weekly rotation: three states a week (Baku time, Monday 00:00), their 3rd ruler for Qut
//   - free Qut: a 7-day login calendar (day 7 also a free small chest), rewarded videos, levels (XP from
//     games the server credited: online games it played, offline games it replayed) and daily missions
// Every function here is pure: the server gives the time and the dice.
import { CIV_LIST } from './civs';
import store from '../../shared/store.json';
import { FREE_LEVEL1, SALE_HOLD, grant, ownsLevel, type Entitlements } from './store';

export interface QutPack { id: string; qut: number; bonus: number; usd: number; best?: boolean }
export interface Chest { id: string; cost: number; rulers: number; odds: number[]; popular?: boolean; epicAtLeast?: number }
export interface Mission { id: string; stat: string; target: number; qut: number; text: string }

const Q = (store as unknown as { qut: {
  packs: QutPack[]; chests: Chest[]; chestBanCountries: string[]; chestMinAge: number;
  rotation: { count: number; level: number; price: number }; daily: number[]; dailyChest: string; dailyChestQut: number;
  video: { qut: number; perDay: number }; level: { xpPerLevel: number; qut: number };
  xp: { played: number; won: number; perRound: number; maxRounds: number; perKill: number; maxKills: number };
  missions: Mission[]; missionsPerDay: number; dayOffsetHours: number;
} }).qut;
export const QUT = Q;
export const RARITY = ['Sıradan', 'Nadir', 'Epik'];

export interface Wallet {
  qut: number;
  /** all XP ever earned */
  xp: number;
  /** the highest level whose reward was taken (level 1 has none) */
  levelPaid: number;
  daily?: { count: number; last: string };
  video?: { day: string; n: number };
  missions?: { day: string; progress: Record<string, number>; claimed: string[] };
  /** rulers that came from Qut (chests, rotation, the free chest): kept when a store purchase is refunded */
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

// ---------- the weekly rotation ----------

export function rotationOf(now: number): string[] {
  const r = seeded(weekNumber(now) * 104729 + 3);
  const pool = CIV_LIST.map((c) => c.id as string).filter((id) => !SALE_HOLD.includes(id));
  for (let i = pool.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [pool[i], pool[j]] = [pool[j], pool[i]];
  }
  return pool.slice(0, Q.rotation.count);
}

// ---------- chests ----------

export interface ChestGate { country: string; minor: boolean }

/** Why paid chests are closed for this player ('' = open) */
export function chestBlocker(g: ChestGate): string {
  if (g.country && Q.chestBanCountries.includes(g.country.toUpperCase())) return 'Sandıqlar sənin ölkəndə bağlıdır';
  if (g.minor) return '{age} yaşdan kiçiklər üçün sandıqlar bağlıdır';
  return '';
}

/** Rulers that may still come out of a chest at this level (1..3) */
function candidates(e: Entitlements, level: number): string[] {
  return CIV_LIST.map((c) => c.id as string).filter((id) =>
    !SALE_HOLD.includes(id) && !(level === 1 && FREE_LEVEL1.includes(id)) && !ownsLevel(e, id, level));
}

export interface Drop { civId: string; level: number }

/** Roll a chest's rulers. `rand(n)` gives an integer 0..n-1. Rulers left out (none left) come back as Qut. */
export function rollChest(e: Entitlements, chest: Chest, rand: (n: number) => number): { drops: Drop[]; refund: number } {
  const held: Entitlements = { owned: [...(e.owned ?? [])], premium: e.premium };
  const drops: Drop[] = [];
  let refund = 0;
  const per = Math.floor(chest.cost / chest.rulers);
  for (let i = 0; i < chest.rulers; i++) {
    // the guaranteed Epik: the last ruler is Epik when none came before
    const mustEpic = chest.epicAtLeast && i >= chest.rulers - chest.epicAtLeast && drops.filter((d) => d.level === 3).length < chest.epicAtLeast;
    let rarity = 0;
    if (mustEpic) rarity = 2;
    else {
      let roll = rand(100);
      while (rarity < 2 && roll >= chest.odds[rarity]) { roll -= chest.odds[rarity]; rarity++; }
    }
    // this rarity first, then the nearest ones (lower first)
    const order = [rarity, rarity - 1, rarity + 1, rarity - 2, rarity + 2].filter((r) => r >= 0 && r <= 2);
    let got: Drop | undefined;
    for (const r of order) {
      const c = candidates(held, r + 1);
      if (c.length) { got = { civId: c[rand(c.length)], level: r + 1 }; break; }
    }
    if (!got) { refund += per; continue; }
    drops.push(got);
    grant(held, [got.level], got.civId);
  }
  return { drops, refund };
}

// ---------- actions (each returns an error text, or what happened) ----------

export type Result<T> = { error: string } | T;

function giveRulers(e: Entitlements, w: Wallet, drops: Drop[]) {
  for (const d of drops) {
    grant(e, [d.level], d.civId);
    const k = `${d.civId}:${d.level}`;
    if (!(w.rulers ??= []).includes(k)) w.rulers.push(k);
  }
}

export function openChest(w: Wallet, e: Entitlements, chestId: string, gate: ChestGate, rand: (n: number) => number, now: number): Result<{ drops: Drop[]; refund: number }> {
  const chest = Q.chests.find((c) => c.id === chestId);
  if (!chest) return { error: 'Sandıq tapılmadı' };
  const why = chestBlocker(gate);
  if (why) return { error: why };
  if (w.qut < chest.cost) return { error: 'Qut çatmır' };
  const r = rollChest(e, chest, rand);
  w.qut -= chest.cost - r.refund;
  giveRulers(e, w, r.drops);
  log(w, now, `chest:${chest.id}`, -(chest.cost - r.refund), r.drops.map((d) => `${d.civId}:${d.level}`).join(','));
  return r;
}

export function buyRotation(w: Wallet, e: Entitlements, civId: string, now: number): Result<{ civId: string; level: number }> {
  const level = Q.rotation.level;
  if (!rotationOf(now).includes(civId)) return { error: 'Bu hökmdar bu həftə satışda deyil' };
  if (ownsLevel(e, civId, level)) return { error: 'Bu artıq səndədir' };
  if (w.qut < Q.rotation.price) return { error: 'Qut çatmır' };
  w.qut -= Q.rotation.price;
  giveRulers(e, w, [{ civId, level }]);
  log(w, now, 'rotation', -Q.rotation.price, `${civId}:${level}`);
  return { civId, level };
}

/** The login calendar: one day a Baku day, 1 → 7 and round again. Day 7 adds a free small chest
 *  (where chests are closed, its Qut instead). */
export function claimDaily(w: Wallet, e: Entitlements, gate: ChestGate, rand: (n: number) => number, now: number): Result<{ day: number; qut: number; drops: Drop[] }> {
  const today = dayKey(now);
  if (w.daily?.last === today) return { error: 'Bu günün mükafatı artıq alınıb' };
  const idx = (w.daily?.count ?? 0) % 7;
  let qut = Q.daily[idx];
  let drops: Drop[] = [];
  if (idx === 6) {
    const chest = Q.chests.find((c) => c.id === Q.dailyChest);
    if (chest && !chestBlocker(gate)) {
      const r = rollChest(e, chest, rand);
      drops = r.drops;
      qut += r.refund;
      giveRulers(e, w, drops);
    } else qut += Q.dailyChestQut;
  }
  w.daily = { count: (w.daily?.count ?? 0) + 1, last: today };
  w.qut += qut;
  log(w, now, `daily:${idx + 1}`, qut, drops.map((d) => `${d.civId}:${d.level}`).join(',') || undefined);
  return { day: idx + 1, qut, drops };
}

export function claimVideo(w: Wallet, now: number): Result<{ qut: number; left: number }> {
  const day = dayKey(now);
  if (!w.video || w.video.day !== day) w.video = { day, n: 0 };
  if (w.video.n >= Q.video.perDay) return { error: 'Bu günün videoları bitdi' };
  w.video.n++;
  w.qut += Q.video.qut;
  log(w, now, 'video', Q.video.qut);
  return { qut: Q.video.qut, left: Q.video.perDay - w.video.n };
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
  return {
    qut: wl.qut,
    level,
    xpIn: wl.xp - xpForLevel(level),
    xpNeed: xpForLevel(level + 1) - xpForLevel(level),
    levelReward: Q.level.qut,
    levelPending: Math.max(0, level - wl.levelPaid),
    daily: { next: ((wl.daily?.count ?? 0) % 7) + 1, claimedToday: wl.daily?.last === today, rewards: Q.daily, chest: Q.dailyChest },
    video: { n: wl.video?.day === today ? wl.video.n : 0, perDay: Q.video.perDay, qut: Q.video.qut },
    missions: missionsOf(now).map((m) => ({ id: m.id, text: m.text, target: m.target, qut: m.qut, progress: Math.min(m.target, mDay.progress[m.id] ?? 0), claimed: mDay.claimed.includes(m.id) })),
    rotation: { ends: weekEnds(now), price: Q.rotation.price, level: Q.rotation.level, civs: rotationOf(now) },
    chests: { blocker: chestBlocker(gate), minAge: gate.minAge, list: Q.chests },
    dayEnds: dayEnds(now),
    now,
  };
}
