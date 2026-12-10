import type { GameState, Player } from './types';

/**
 * Turn order: drawn by lot once, then rotated among surviving players each round.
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

/** Older saves have no order: make one, once, from the players as they are listed */
export function ensureTurnOrder(s: GameState): void {
  if (!s.turnOrder) s.turnOrder = s.players.filter((p) => p.alive).map((p) => p.id);
}

/** Players who act this round: surviving draw order, rotated left by (round - 1) modulo survivor count. */
export function turnOrder(s: GameState): Player[] {
  const ids = s.turnOrder ?? s.players.map((p) => p.id);
  const out: Player[] = [];
  for (const id of ids) {
    const p = s.players.find((pp) => pp.id === id);
    if (p?.alive) out.push(p);
  }
  // Anyone missing from the saved list is appended deterministically and never skipped.
  for (const p of s.players) if (p.alive && !ids.includes(p.id)) out.push(p);
  if (out.length < 2) return out;
  const offset = Math.max(0, Math.floor((s.round ?? 1) - 1)) % out.length;
  return [...out.slice(offset), ...out.slice(0, offset)];
}

/**
 * A knocked-out ruler leaves the order (called at the end of a round, before the round number grows).
 * The others keep following one another as before. The list is re-anchored so that the rotation goes on
 * from where it was: without it a shorter list would let one ruler start twice in a row, or skip another.
 */
export function dropFromOrder(s: GameState, id: string): void {
  const ids = s.turnOrder;
  if (!ids || !ids.includes(id)) return;
  const at = s.round % ids.length; // next round's starter
  const next = [...ids.slice(at), ...ids.slice(0, at)].filter((x) => x !== id);
  const back = next.length ? (next.length - (s.round % next.length)) % next.length : 0;
  s.turnOrder = [...next.slice(back), ...next.slice(0, back)];
}
