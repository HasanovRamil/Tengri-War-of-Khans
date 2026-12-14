// Achievements on the server: the only place they are granted.
//
// - Online games: the server resolves every round itself, so it counts them as they are played
//   (trackRound), grants what is reached during the game and credits the whole game once at its end.
// - Offline games: the app sends the game's settings and the person's orders, round by round. The server
//   plays the game again from the same seed (the computer's orders are made here, exactly as the app made
//   them) and credits what this replay gives. A made-up claim cannot pass: only orders the rules accept
//   change the game.
// - Every game is credited once (its key is kept), and unlocks are never taken back.
// Rewards are cosmetic only (medals, badges, titles, frames); nothing here touches a game.
import crypto from 'node:crypto';

import { planAI } from '../src/game/ai';
import {
  ACH,
  ACH_BY_ID,
  applySummary,
  cosmetics,
  evaluate,
  gameSummary,
  newTracker,
  trackRound,
  type GameSummary,
  type Progress,
  type Tracker,
} from '../src/game/achievements';
import { CIVS } from '../src/game/civs';
import { DIFFICULTIES, MAP_SIZES, MAP_TYPES, MAX_ROUNDS_OPEN, newGame, SCORE_LIMITS, WIN_MODES, type NewGameOptions } from '../src/game/mapgen';
import { RENAMED_CIVS } from '../src/game/store';
import { resolveRound } from '../src/game/turn';
import type { CivId, GameState, Order } from '../src/game/types';

export interface AccountAch {
  /** per stat: a number (sum / max) or the different values seen (set) */
  progress: Progress;
  /** achievement id → when it was unlocked (ms) */
  unlocked: Record<string, number>;
  /** games already credited (online:<id>, offline:<hash>), newest last */
  games: string[];
  /** cosmetics the player shows on the profile (only ones they have earned) */
  profile?: { title?: string; frame?: string };
}

export function ensureAch(u: { ach?: AccountAch }): AccountAch {
  const a = (u.ach ??= { progress: {}, unlocked: {}, games: [] });
  a.progress ??= {};
  a.unlocked ??= {};
  a.games ??= [];
  return a;
}

/** Ids reached by this progress that the account does not hold yet: they are unlocked now (never removed) */
function unlockNew(a: AccountAch, progress: Progress, now: number): string[] {
  const fresh = evaluate(progress, Object.keys(a.unlocked));
  for (const id of fresh) a.unlocked[id] = now;
  return fresh;
}

/** Credit one finished (or abandoned) game. Returns the achievements unlocked by it ([] if already credited). */
export function creditGame(a: AccountAch, key: string, sum: GameSummary, now = Date.now()): { fresh: string[]; credited: boolean } {
  if (a.games.includes(key)) return { fresh: [], credited: false };
  a.progress = applySummary(a.progress, sum);
  a.games.push(key);
  // every key is kept: a dropped key would let an old game count again (~40 bytes a game)
  return { fresh: unlockNew(a, a.progress, now), credited: true };
}

/** During an online game: what the account would have with this game so far. Unlocks what it reaches. */
export function creditPartial(a: AccountAch, key: string, partial: GameSummary, now = Date.now()): string[] {
  if (a.games.includes(key)) return [];
  return unlockNew(a, applySummary(a.progress, partial), now);
}

/** What the app gets */
export function snapshot(a: AccountAch | undefined) {
  const acc = a ?? { progress: {}, unlocked: {}, games: [] };
  const ids = Object.keys(acc.unlocked).filter((id) => ACH_BY_ID[id]);
  return {
    version: ACH.version,
    progress: acc.progress,
    unlocked: Object.fromEntries(ids.map((id) => [id, acc.unlocked[id]])),
    games: acc.games.length,
    profile: acc.profile ?? {},
    cosmetics: cosmetics(ids),
  };
}

/** Pick a title and frame to show. Only cosmetics this account has earned; '' takes one off. */
export function setProfile(a: AccountAch, body: { title?: unknown; frame?: unknown }): string | null {
  const have = cosmetics(Object.keys(a.unlocked));
  const p = (a.profile ??= {});
  if (body.title !== undefined) {
    const t = String(body.title ?? '');
    if (t !== '' && !have.titles.includes(t)) return 'Bu ad hələ açılmayıb';
    if (t === '') delete p.title;
    else p.title = t;
  }
  if (body.frame !== undefined) {
    const f = String(body.frame ?? '');
    if (f !== '' && !have.frames.includes(f)) return 'Bu çərçivə hələ açılmayıb';
    if (f === '') delete p.frame;
    else p.frame = f;
  }
  return null;
}

// ---------- online games ----------

/** The tracker of an online game (kept in the game's file) */
export interface OnlineAch {
  tracker: Tracker;
  /** rounds counted (a game that was running before achievements existed starts late) */
  from: number;
}

export function onlineTrack(g: { ach?: OnlineAch }, before: GameState, after: GameState): void {
  g.ach ??= { tracker: newTracker(), from: before.round };
  trackRound(g.ach.tracker, before, after);
}

/** The summary of an online seat. finished = the game was played to a winner (a game everyone left is not). */
export function onlineSummary(g: { ach?: OnlineAch; seats: unknown[] }, s: GameState, pid: string, finished: boolean): GameSummary {
  return gameSummary(g.ach?.tracker ?? null, s, pid, { online: true, humans: g.seats.length, finished });
}

// ---------- offline games: replayed from their orders ----------

export interface OfflineRecord {
  v?: number;
  opts: NewGameOptions;
  /** the person's orders, one list per round played */
  orders: Order[][];
}

/** Limits on what an offline record may hold */
export const MAX_RECORD_BYTES = 3_000_000;
export const MAX_ORDERS_PER_ROUND = 400;

export type Owns = (civId: string, level: number) => boolean;

const int = (v: unknown): number | undefined => (typeof v === 'number' && Number.isInteger(v) ? v : undefined);

/**
 * Check a record and rebuild its settings from known fields only. Returns the clean record
 * (with the person's seat id) or an error. `owns` = may this account lead this ruler.
 */
export function checkRecord(raw: unknown, owns: Owns): { rec: OfflineRecord; pid: string } | { error: string } {
  if (!raw || typeof raw !== 'object') return { error: 'bad record' };
  const r = raw as { opts?: Record<string, unknown>; orders?: unknown };
  const o = r.opts;
  if (!o || typeof o !== 'object') return { error: 'bad opts' };
  const seed = int(o.seed);
  if (seed === undefined || seed < 0 || seed >= 2 ** 31) return { error: 'bad seed' };
  const size = int(o.size);
  const map = MAP_SIZES.find((m) => m.size === size);
  if (!map) return { error: 'bad size' };
  const mapType = MAP_TYPES.find((m) => m.id === o.mapType)?.id;
  if (!mapType) return { error: 'bad map type' };
  // the app offers these two; 'rounds' (30 turns, then the best score wins) is not played offline
  const winMode = WIN_MODES.find((m) => m.id === o.winMode)?.id;
  if (!winMode) return { error: 'bad win mode' };
  const scoreLimit = int(o.scoreLimit);
  if (scoreLimit !== undefined && !(SCORE_LIMITS as number[]).includes(scoreLimit)) return { error: 'bad score limit' };
  const difficulty = DIFFICULTIES.find((d) => d.id === o.difficulty)?.id;
  if (!difficulty) return { error: 'bad difficulty' };
  const dm = o.diplomacyMode;
  if (dm !== undefined && dm !== null && dm !== '' && dm !== 'simple' && dm !== 'alliance' && dm !== 'noAlliance') return { error: 'bad diplomacy mode' };
  if (!Array.isArray(o.players) || o.players.length < 2 || o.players.length > map.maxRivals + 1) return { error: 'bad players' };
  const players: NewGameOptions['players'] = [];
  const civs = new Set<string>();
  let pid = '';
  for (let i = 0; i < o.players.length; i++) {
    const p = o.players[i] as Record<string, unknown>;
    if (!p || typeof p !== 'object') return { error: 'bad player' };
    const civId = RENAMED_CIVS[String(p.civId)] ?? String(p.civId);
    if (!CIVS[civId as CivId] || civs.has(civId)) return { error: 'bad civ' };
    civs.add(civId);
    const ruler = p.ruler === undefined || p.ruler === null ? undefined : int(p.ruler);
    if (ruler !== undefined && (ruler < 0 || ruler > 2)) return { error: 'bad ruler' };
    const isAI = p.isAI === true;
    if (!isAI) {
      if (pid) return { error: 'one person only' };
      pid = `p${i}`;
      if (!owns(civId, (ruler ?? 0) + 1)) return { error: 'ruler not owned' };
    }
    const name = typeof p.name === 'string' ? p.name.slice(0, 32) : undefined;
    players.push({ civId: civId as CivId, isAI, ruler, ...(name ? { name } : {}) });
  }
  if (!pid) return { error: 'no person' };
  if (!Array.isArray(r.orders)) return { error: 'bad orders' };
  if (r.orders.length < 1 || r.orders.length > MAX_ROUNDS_OPEN) return { error: 'bad rounds' };
  for (const round of r.orders) {
    if (!Array.isArray(round) || round.length > MAX_ORDERS_PER_ROUND) return { error: 'bad round' };
    for (const ord of round) if (!ord || typeof ord !== 'object' || typeof (ord as { kind?: unknown }).kind !== 'string') return { error: 'bad order' };
  }
  const opts: NewGameOptions = { seed, size, mapType, winMode, difficulty, players };
  if (scoreLimit !== undefined) opts.scoreLimit = scoreLimit;
  if (dm === 'alliance' || dm === 'noAlliance') opts.diplomacyMode = dm;
  return { rec: { v: 1, opts, orders: r.orders as Order[][] }, pid };
}

/** The key that makes one offline game count once: a hash of its settings and orders */
export function recordKey(rec: OfflineRecord): string {
  return 'offline:' + crypto.createHash('sha256').update(JSON.stringify({ opts: rec.opts, orders: rec.orders })).digest('hex').slice(0, 32);
}

const tick = () => new Promise<void>((r) => setImmediate(r));

/**
 * Play the game again from its record. The computer's orders are made here (planAI, as the app does);
 * the person's orders come from the record. Yields to the event loop between steps so online games
 * keep running. finished = the replay reached the end of the game.
 */
export async function replayRecord(rec: OfflineRecord, pid: string): Promise<{ state: GameState; tracker: Tracker; finished: boolean }> {
  let s = newGame(rec.opts);
  const tracker = newTracker();
  for (const mine of rec.orders) {
    if (s.over) break;
    const all: Record<string, Order[]> = {};
    for (const p of s.players) {
      if (!p.alive || !p.isAI) continue;
      all[p.id] = planAI(s, p.id);
      await tick();
    }
    all[pid] = mine;
    const before = s;
    s = resolveRound(s, all);
    trackRound(tracker, before, s);
    await tick();
  }
  return { state: s, tracker, finished: s.over };
}

export function offlineSummary(r: { state: GameState; tracker: Tracker; finished: boolean }, pid: string): GameSummary {
  return gameSummary(r.tracker, r.state, pid, { online: false, humans: 1, finished: r.finished });
}

/**
 * The profile's numbers. Online games are counted from the games themselves (all of them, also the ones no longer in
 * memory); offline games from what the server credited after replaying them (played and won minus their online part).
 */
export function profileStats(
  mine: { status: string; seats: { userId: string }[]; state?: { winner?: string | null; winners?: string[] } | null }[],
  userId: string,
  a: AccountAch | undefined,
): { played: number; won: number; playing: number } {
  let played = 0;
  let won = 0;
  let playing = 0;
  for (const g of mine) {
    const i = g.seats.findIndex((s) => s.userId === userId);
    if (i < 0) continue;
    if (g.status === 'playing') playing++;
    if (g.status !== 'over' || !g.state) continue;
    played++;
    const pid = `p${i}`;
    if (g.state.winner === pid || g.state.winners?.includes(pid)) won++;
  }
  const num = (k: string): number => {
    const v = a?.progress[k];
    return typeof v === 'number' && Number.isFinite(v) ? v : 0;
  };
  played += Math.max(0, num('played') - num('onlinePlayed'));
  won += Math.max(0, num('won') - num('onlineWon'));
  return { played, won, playing };
}
