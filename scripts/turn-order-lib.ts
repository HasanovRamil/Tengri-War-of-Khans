// Fair turn order: checks shared by scripts/rules-test.ts and scripts/turn-order-sim.ts (docs/fair-turn-order.md).
import { drawTurnOrder, dropFromOrder, ensureTurnOrder, seededPick, turnOrder } from '../src/game/order';
import type { GameState, Player } from '../src/game/types';

export interface Fairness {
  /** P1: every ruler takes every place equally often */
  positionBalanced: boolean;
  /** P2: every ruler acts before every other as often as after */
  pairwiseBalanced: boolean;
  /** P3: equal place points (place k = k points); follows from P1 */
  pointsEqual: boolean;
  fair: boolean;
  /** largest gaps: count in one place, "who went first" in one pair, points */
  posGap: number;
  pairGap: number;
  pointsGap: number;
}

/** Fairness of a list of rounds; each round is an order of the same rulers */
export function turnFairness(rows: string[][]): Fairness {
  const ids = rows.length ? [...rows[0]].sort() : [];
  const n = ids.length;
  const at = new Map(ids.map((id, i) => [id, i]));
  const pos = ids.map(() => new Array<number>(n).fill(0));
  const before = ids.map(() => new Array<number>(n).fill(0));
  const points = new Array<number>(n).fill(0);
  for (const row of rows) {
    if (row.length !== n || new Set(row).size !== n || row.some((id) => !at.has(id))) throw new Error('a round is not an order of the same rulers: ' + row.join());
    row.forEach((id, j) => {
      const a = at.get(id)!;
      pos[a][j] += 1;
      points[a] += j + 1;
      for (let k = j + 1; k < n; k++) before[a][at.get(row[k])!] += 1;
    });
  }
  let posGap = 0;
  for (let j = 0; j < n; j++) {
    const col = pos.map((r) => r[j]);
    posGap = Math.max(posGap, Math.max(...col) - Math.min(...col));
  }
  let pairGap = 0;
  for (let a = 0; a < n; a++) for (let b = a + 1; b < n; b++) pairGap = Math.max(pairGap, Math.abs(before[a][b] - before[b][a]));
  const pointsGap = n ? Math.max(...points) - Math.min(...points) : 0;
  const positionBalanced = posGap === 0;
  const pairwiseBalanced = pairGap === 0;
  const pointsEqual = pointsGap === 0;
  return { positionBalanced, pairwiseBalanced, pointsEqual, fair: positionBalanced && pairwiseBalanced && pointsEqual, posGap, pairGap, pointsGap };
}

/** Per ruler, how often they were last in one round and first in the next (a cycle repeats, so it wraps) */
export function doubleMoves(rows: string[][]): Record<string, number> {
  const out: Record<string, number> = Object.fromEntries((rows[0] ?? []).map((id) => [id, 0]));
  rows.forEach((row, t) => {
    const next = rows[(t + 1) % rows.length];
    if (row[row.length - 1] === next[0]) out[next[0]] += 1;
  });
  return out;
}

export interface RulerStats {
  /** lifetime, never reset: rounds played, times first, times last, and the place as a share 0…1 summed (place/(m-1)) */
  lifeRounds: number;
  lifeFirst: number;
  lifeLast: number;
  lifeShareSum: number;
  /** current epoch only: count in each place 0…m-1 */
  epochPlaces: number[];
}

export interface SimStep {
  round: number;
  epoch: number;
  order: string[];
  eliminated?: string;
}

export interface SimResult {
  steps: SimStep[];
  stats: Record<string, RulerStats>;
  /** fairness of each finished cycle (2m rounds) inside each epoch */
  fullCycles: { epoch: number; size: number; fairness: Fairness }[];
  /** worst "who went first" gap seen after any round inside any epoch */
  worstEpochPairGap: number;
  /** an eliminated ruler showed up again, or an alive one was missing */
  wrongRulers: number;
  /** a knock-out changed who was due next (other than the one knocked out) */
  brokenContinuity: number;
}

/** A bare game state: only what the order needs */
export function orderState(n: number, seed: number): GameState {
  const players = Array.from({ length: n }, (_, i) => ({ id: `p${i}`, alive: true }) as Player);
  const lot = drawTurnOrder(players.map((p) => p.id), seededPick(seed));
  const s = { players, round: 1, turnOrder: lot.order, turnDraw: lot.draw } as unknown as GameState;
  ensureTurnOrder(s);
  return s;
}

/**
 * Plays only the turn order for `rounds` rounds with the engine's own functions; at each round listed in
 * `knockOuts` one ruler (chosen from the seed) is knocked out at the end of that round, as resolveRound does.
 */
export function simulateEliminations(n: number, seed: number, rounds: number, knockOuts: number[]): SimResult {
  const s = orderState(n, seed);
  const pick = seededPick(seed * 7 + 1);
  const stats: Record<string, RulerStats> = Object.fromEntries(s.players.map((p) => [p.id, { lifeRounds: 0, lifeFirst: 0, lifeLast: 0, lifeShareSum: 0, epochPlaces: new Array<number>(n).fill(0) }]));
  const steps: SimStep[] = [];
  const fullCycles: SimResult['fullCycles'] = [];
  let epochRows: string[][] = [];
  let worstEpochPairGap = 0;
  let wrongRulers = 0;
  let brokenContinuity = 0;
  for (let r = 1; r <= rounds; r++) {
    s.round = r;
    const order = turnOrder(s).map((p) => p.id);
    const alive = s.players.filter((p) => p.alive).map((p) => p.id);
    if (order.length !== alive.length || order.some((id) => !alive.includes(id))) wrongRulers++;
    const m = order.length;
    order.forEach((id, j) => {
      const st = stats[id];
      st.lifeRounds += 1;
      if (j === 0) st.lifeFirst += 1;
      if (j === m - 1) st.lifeLast += 1;
      st.lifeShareSum += m > 1 ? j / (m - 1) : 0;
      st.epochPlaces[j] += 1;
    });
    epochRows.push(order);
    const plan = s.turnPlan!;
    const step: SimStep = { round: r, epoch: plan.epoch, order };
    if (m > 1) {
      worstEpochPairGap = Math.max(worstEpochPairGap, turnFairness(epochRows).pairGap);
      if (epochRows.length % (2 * m) === 0) fullCycles.push({ epoch: plan.epoch, size: m, fairness: turnFairness(epochRows.slice(-2 * m)) });
    }
    if (knockOuts.includes(r) && m > 2) {
      const gone = order[pick(m)];
      s.round = r + 1;
      const due = turnOrder(s).map((p) => p.id).filter((id) => id !== gone);
      s.round = r;
      s.players.find((p) => p.id === gone)!.alive = false;
      dropFromOrder(s, gone);
      s.round = r + 1;
      if (turnOrder(s).map((p) => p.id).join() !== due.join()) brokenContinuity++;
      step.eliminated = gone;
      epochRows = [];
      for (const id of alive) if (id !== gone) stats[id].epochPlaces = new Array<number>(m - 1).fill(0);
    }
    steps.push(step);
  }
  return { steps, stats, fullCycles, worstEpochPairGap, wrongRulers, brokenContinuity };
}

/**
 * A fixed order-only game (7 rulers, knock-outs mid-cycle, two in a row): every round's order as text.
 * godot/tests/run_tests.gd plays the same with godot/engine/order.gd and must get the same sha256.
 */
export function orderTrace(): string {
  const players = ['p0', 'p1', 'p2', 'p3', 'p4', 'p5', 'p6'].map((id) => ({ id, alive: true }) as Player);
  const s = { players, round: 1, turnOrder: ['p3', 'p0', 'p5', 'p1', 'p6', 'p2', 'p4'] } as unknown as GameState;
  ensureTurnOrder(s);
  const drops: Record<number, number> = { 5: 1, 6: 0, 13: 2, 20: 1, 28: 0 };
  let text = '';
  for (let r = 1; r <= 40; r++) {
    s.round = r;
    const order = turnOrder(s).map((p) => p.id);
    text += order.join(',') + ';';
    if (drops[r] !== undefined) {
      const gone = order[drops[r]];
      players.find((p) => p.id === gone)!.alive = false;
      dropFromOrder(s, gone);
    }
  }
  return text + 'epoch' + s.turnPlan!.epoch;
}
