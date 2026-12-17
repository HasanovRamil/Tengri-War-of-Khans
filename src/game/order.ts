import type { GameState, Player, TurnPlan } from './types';

/**
 * Turn order: drawn by lot once, then played as a fair schedule (see TurnPlan below).
 * With N rulers (people and computer) the numbers 1…N are shuffled and each ruler gets one;
 * nobody shares a number, so there are no ties. Number 1 acts first.
 */

/** Rulers the computer plays: computer rivals and people whose seat was handed to the computer */
export const isBot = (p: Pick<Player, 'isAI' | 'controlledBy'>) => p.isAI || p.controlledBy === 'bot';

/** A whole number 0…n-1 */
export type LotPick = (n: number) => number;

/** Draws from a seed (local games: the same seed gives the same order; the game's own rng is not touched) */
export function seededPick(seed: number): LotPick {
  let a = (seed ^ 0x9e3779b9) >>> 0;
  return (n) => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return Math.floor((((t ^ (t >>> 14)) >>> 0) / 4294967296) * n);
  };
}

/**
 * Shuffles 1…N (Fisher–Yates) and hands one number to each ruler in list order.
 * `draw[id]` = the number that ruler drew; `order` = ids sorted by that number.
 */
export function drawTurnOrder(ids: string[], pick: LotPick): { order: string[]; draw: Record<string, number> } {
  const nums = ids.map((_, i) => i + 1);
  for (let i = nums.length - 1; i > 0; i--) {
    const j = Math.max(0, Math.min(i, Math.floor(pick(i + 1))));
    [nums[i], nums[j]] = [nums[j], nums[i]];
  }
  const draw: Record<string, number> = Object.fromEntries(ids.map((id, i) => [id, nums[i]]));
  return { order: [...ids].sort((x, y) => draw[x] - draw[y]), draw };
}

/**
 * Fair turn order (docs/fair-turn-order.md). Each "epoch" (the rulers alive between two knock-outs) plays a
 * fixed schedule of 2N rounds, made once and saved in the game: base order rotated by r, then that row
 * reversed, for r = 0…N-1. Over the 2N rounds every ruler takes every place equally often (twice) and every
 * ruler acts before every other exactly N times; after any number of rounds two rulers differ by at most one
 * "who went first", and each ruler is last-then-first (two moves in a row) exactly once per cycle.
 * The round's row is rows[(round - start) mod 2N]: it comes from the round number, so it cannot be advanced
 * twice by the same round. Knocking a ruler out starts a new epoch for the others; nothing is random.
 */
/** The 2N-round mirror schedule for the given base order (2N rows; 1 row for a single ruler) */
export function buildSchedule(base: string[]): string[][] {
  const n = base.length;
  if (n < 2) return [[...base]];
  const rows: string[][] = [];
  for (let r = 0; r < n; r++) {
    const f = [...base.slice(r), ...base.slice(0, r)];
    rows.push(f, [...f].reverse());
  }
  return rows;
}

const sameList = (a: string[] | undefined, b: string[]) => !!a && a.length === b.length && a.every((x, i) => x === b[i]);
const modulo = (a: number, n: number) => ((a % n) + n) % n;

/** Survivors as listed in the lot order, then anyone alive the list misses (never skipped) */
function listed(s: GameState): Player[] {
  const ids = s.turnOrder ?? s.players.map((p) => p.id);
  const out: Player[] = [];
  for (const id of ids) {
    const p = s.players.find((pp) => pp.id === id);
    if (p?.alive) out.push(p);
  }
  for (const p of s.players) if (p.alive && !ids.includes(p.id)) out.push(p);
  return out;
}

/**
 * The saved plan if it still belongs to the stored lot order, otherwise the plan an older save (or a hand-edited
 * order) gets: it starts this round from the order the old rotation gave this round, so nothing jumps.
 */
function planOf(s: GameState): TurnPlan {
  const lot = s.turnOrder ?? s.players.map((p) => p.id);
  const saved = s.turnPlan;
  if (saved && sameList(saved.lot, lot) && saved.rows.length > 0) return saved;
  const round = Math.max(1, Math.floor(s.round ?? 1));
  const alive = listed(s).map((p) => p.id);
  const offset = alive.length ? (round - 1) % alive.length : 0;
  const base = [...alive.slice(offset), ...alive.slice(0, offset)];
  return { lot: [...lot], start: round, epoch: 0, rows: buildSchedule(base) };
}

/** Ids in the order they act in the given round (the plan's row, survivors only, missing survivors last) */
function orderIds(s: GameState, plan: TurnPlan, round: number): string[] {
  const row = plan.rows[modulo(Math.floor(round) - Math.floor(plan.start), plan.rows.length)];
  const alive = listed(s);
  const out = row.filter((id) => alive.some((p) => p.id === id));
  for (const p of alive) if (!out.includes(p.id)) out.push(p.id);
  return out;
}

/** Older saves: make the lot order once (from the player list) and the schedule once (from this round on) */
export function ensureTurnOrder(s: GameState): void {
  if (!s.turnOrder) s.turnOrder = s.players.filter((p) => p.alive).map((p) => p.id);
  const plan = planOf(s);
  if (plan !== s.turnPlan) s.turnPlan = plan;
}

/** Players who act this round, read from the saved schedule (the round number picks the row). */
export function turnOrder(s: GameState): Player[] {
  const ids = orderIds(s, planOf(s), s.round ?? 1);
  return ids.map((id) => s.players.find((p) => p.id === id)!);
}

/**
 * A knocked-out ruler leaves the order (called at the end of a round, before the round number grows).
 * The others start a new schedule (epoch) next round. Its base is the order they would have had next round,
 * so the next starter does not change; the lot order and the drawn numbers stay as drawn.
 */
export function dropFromOrder(s: GameState, id: string): void {
  if (!s.turnOrder || !s.turnOrder.includes(id)) return;
  const round = Math.floor(s.round ?? 1);
  const plan = planOf(s);
  const next = orderIds(s, plan, round + 1).filter((x) => x !== id);
  s.turnOrder = s.turnOrder.filter((x) => x !== id);
  s.turnPlan = { lot: [...s.turnOrder], start: round + 1, epoch: plan.epoch + 1, rows: buildSchedule(next) };
}
