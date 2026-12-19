// Conformance fixtures: the TS engine plays fixed games and records, round by round, the computer's
// orders and a hash of the whole state. The Godot engine (godot/engine/*.gd) must give the same.
//
//   npx tsx scripts/conformance.ts            write godot/tests/conformance/games.json
//   npx tsx scripts/conformance.ts dump G R   print the canonical state of game G after round R (R=0: new game)
//
// Canonical form (same in godot/engine/canon.gd): object keys sorted, null/undefined left out,
// whole numbers without a fraction, other numbers with 6 decimals.
import roster from '../shared/roster.json';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

import { planAI } from '../src/game/ai';
import { applySummary, evaluate, gameSummary, newTracker, trackRound, type Tracker } from '../src/game/achievements';
import { hostile, relation } from '../src/game/diplomacy';
import { CIV_LIST } from '../src/game/civs';
import { newGame, type NewGameOptions } from '../src/game/mapgen';
import { clone, resolveRound } from '../src/game/turn';
import { planOneMore } from '../src/game/preview';
import { buildableHere, dist, raidTargets, reachable, unitAt } from '../src/game/rules';
import type { CivId, Difficulty, GameState, MapType, Order } from '../src/game/types';

export function canon(v: unknown): string {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'number') return Number.isInteger(v) ? String(v) : v.toFixed(6);
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  if (typeof v === 'string') return JSON.stringify(v);
  if (Array.isArray(v)) return '[' + v.map(canon).join(',') + ']';
  const o = v as Record<string, unknown>;
  const keys = Object.keys(o).filter((k) => o[k] !== null && o[k] !== undefined).sort();
  return '{' + keys.map((k) => JSON.stringify(k) + ':' + canon(o[k])).join(',') + '}';
}
// Replay boundary events are presentation metadata, not gameplay state for conformance hashes.
const hash = (v: GameState) => crypto.createHash('sha256').update(canon({
  ...v,
  lastEvents: v.lastEvents.filter((event) => event.kind !== 'movementBoundary'),
})).digest('hex').slice(0, 16);

const TYPES: MapType[] = ['pangea', 'continents', 'archipelago', 'lakes', 'drylands', 'waterWorld'];
const DIFFS: Difficulty[] = ['easy', 'normal', 'hard', 'khagan'];
const ids = CIV_LIST.map((c) => c.id as CivId);

/** Diplomacy modes over the set: Sadə, İttifaq, İttifaqsız in turn */
const MODE = (g: number): Partial<NewGameOptions> => (g % 3 === 1 ? { diplomacyMode: 'alliance' } : g % 3 === 2 ? { diplomacyMode: 'noAlliance' } : {});

/** The fixed games: every map type, difficulty and (over the set) every state */
function games(): { opts: NewGameOptions; rounds: number; messy?: boolean }[] {
  const out: { opts: NewGameOptions; rounds: number; messy?: boolean }[] = [];
  for (let g = 0; g < 14; g++) {
    const n = 3 + (g % 6);
    const players = Array.from({ length: n }, (_, i) => ({ civId: ids[(g * 4 + i) % ids.length], isAI: true, ruler: (g + i) % 3 }));
    out.push({
      opts: { seed: 7000 + g * 31, size: 12 + (g % 3) * 4, mapType: TYPES[g % TYPES.length], difficulty: DIFFS[g % DIFFS.length], winMode: g % 5 === 4 ? 'conquest' : 'score', players, ...MODE(g) },
      rounds: 40,
    });
  }
  // longer games on bigger maps (late game: gunpowder, big ships), with a scripted person in seat 0
  for (let g = 0; g < 4; g++) {
    const players = Array.from({ length: 5 + g * 2 }, (_, i) => ({ civId: ids[(g * 13 + i * 3) % ids.length], isAI: i !== 0, ruler: (g + i) % 3 }));
    out.push({ opts: { seed: 9100 + g * 17, size: 20 + (g % 2) * 6, mapType: TYPES[(g * 2 + 1) % TYPES.length], difficulty: DIFFS[(g + 1) % DIFFS.length], players, ...MODE(g) }, rounds: 70 });
  }
  // games where every seat taps soldiers about at random (each order checked on the plan, as the app does),
  // also sending two of them to one tile: the paths the computer's own plans never take
  const MESSY: CivId[][] = [['greatHuns', 'seljuk', 'saka', 'mughal'], ['afshar', 'macedon', 'russia', 'mongols'], ['france', 'prussia', 'akkoyunlu', 'uyghur']];
  for (let g = 0; g < 3; g++) {
    const players = MESSY[g].map((civId, i) => ({ civId, isAI: false, ruler: (g + i) % 3 }));
    out.push({ opts: { seed: 9600 + g * 23, size: 14 + g * 2, mapType: TYPES[(g * 3) % TYPES.length], difficulty: DIFFS[g % DIFFS.length], players, ...MODE(g) }, rounds: 45, messy: true });
  }
  // the 10+1 army: every seat led by a roster ruler (old and new ones), with its own 11th soldier
  const ROSTER_RULERS = (roster as unknown as { rulers: { id: string; civId: string; unitType?: string }[] }).rulers.filter((r) => r.unitType && ids.includes(r.civId as CivId));
  for (let g = 0; g < 4; g++) {
    const players = Array.from({ length: 4 + g }, (_, i) => {
      const r = ROSTER_RULERS[(g * 89 + i * 37) % ROSTER_RULERS.length];
      return { civId: r.civId as CivId, isAI: true, rulerId: r.id };
    }).filter((p, i, all) => all.findIndex((o) => o.civId === p.civId) === i);
    out.push({ opts: { seed: 9900 + g * 29, size: 16 + (g % 2) * 4, mapType: TYPES[(g * 2) % TYPES.length], difficulty: DIFFS[(g + 2) % DIFFS.length], players, ...MODE(g) }, rounds: 60 });
  }
  return out;
}

/** Soldiers' orders a person might tap in: random, but each one accepted by the plan first */
const UNIT_ORDERS = new Set(['move', 'attack', 'capture', 'embark', 'disembark', 'raid']);
function messyOrders(s: GameState, pid: string): Order[] {
  let n = s.round * 7919 + Number(pid.slice(1)) * 104729 + s.seed;
  const rnd = () => { n = (n * 1103515245 + 12345) % 2147483648; return n / 2147483648; };
  const list = planAI(s, pid).filter((o) => !UNIT_ORDERS.has(o.kind) || rnd() < 0.3);
  let plan = clone(s);
  for (const o of list) plan = planOneMore(plan, pid, o).state;
  const out = [...list];
  const tryOrder = (o: Order) => { const r = planOneMore(plan, pid, o); if (!r.fail) { plan = r.state; out.push(o); } };
  const mine = Object.values(s.units).filter((u) => u.owner === pid).map((u) => u.id).sort();
  const targets: [number, number][] = [];
  for (const id of mine) {
    const u = plan.units[id];
    if (!u) continue;
    const r = rnd();
    const foe = Object.values(plan.units).filter((v) => v.owner !== pid && hostile(plan, pid, v.owner) && dist(u.x, u.y, v.x, v.y) <= 3).sort((a, b) => (a.id < b.id ? -1 : 1))[0];
    if (r < 0.3 && foe) tryOrder({ kind: 'attack', unitId: id, targetId: foe.id, x: foe.x, y: foe.y });
    else if (r < 0.4) tryOrder({ kind: 'capture', unitId: id });
    else if (r < 0.6) {
      // tear up an enemy road or burn a bridge in reach
      const rr = 2;
      const me = plan.units[id];
      if (me)
        for (let y = me.y - rr; y <= me.y + rr; y++)
          for (let x = me.x - rr; x <= me.x + rr; x++)
            if (raidTargets(plan, me, x, y).includes('road')) { tryOrder({ kind: 'raid', unitId: id, x, y, target: 'road' }); y = me.y + rr + 1; break; }
    }
    const v = plan.units[id];
    if (!v || rnd() < 0.2) continue;
    const free = [...reachable(plan, v).keys()].filter((k) => { const [x, y] = k.split(',').map(Number); return !unitAt(plan, x, y); }).sort();
    if (!free.length) continue;
    const [x, y] = rnd() < 0.25 && targets.length ? targets[Math.floor(rnd() * targets.length)] : free[Math.floor(rnd() * free.length)].split(',').map(Number);
    targets.push([x, y]);
    // a second move to a tile another unit already heads for goes in as is: the plan may let it through
    if (plan.units[id] && !free.includes(`${x},${y}`)) out.push({ kind: 'move', unitId: id, x, y });
    else tryOrder({ kind: 'move', unitId: id, x, y });
  }
  out.push(...roadOrders(s, pid));
  return out;
}

/** Roads and bridges (the computer never builds them): enemies tear them up, they mend and get repaired */
function roadOrders(s: GameState, pid: string): Order[] {
  const out: Order[] = [];
  const p = s.players.find((x) => x.id === pid)!;
  if (s.round % 2 !== 0) return out;
  const spot = s.tiles.find((t) => buildableHere(s, p, t).includes('road') && (t.terrain === 'water' || s.round % 2 === 0));
  if (spot) out.push({ kind: 'build', x: spot.x, y: spot.y, building: 'road' });
  const hurt = s.tiles.find((t) => t.owner === pid && t.roadHp !== undefined);
  if (hurt) out.push({ kind: 'repair', x: hurt.x, y: hurt.y });
  return out;
}

/**
 * A person's orders, made up deterministically: the computer's plan, plus answers to the offers
 * they got (yes / no in turn), a war now and then, a market swap, a building torn down, and a few
 * orders that must fail.
 */
function personOrders(s: GameState, pid: string): Order[] {
  const out = planAI(s, pid);
  const p = s.players.find((x) => x.id === pid)!;
  for (const o of s.diplomacy?.offers ?? []) if (o.to === pid) out.push({ kind: 'respond', offerId: o.id, accept: (s.round + o.id.length) % 2 === 0 });
  const other = s.players.find((x) => x.alive && x.id !== pid && (p.met ?? []).includes(x.id));
  if (other && s.round % 9 === 0) out.push({ kind: 'declareWar', target: other.id });
  if (other && s.round % 7 === 0) out.push({ kind: 'offer', to: other.id, give: { gold: 1 }, want: {}, treaty: 'peace' });
  if (s.round % 5 === 0) out.push({ kind: 'exchange', give: 'wood', get: 'gold' });
  // now and then tear down one of our buildings (the city loses its growth), and try one that isn't ours
  if (s.round % 11 === 0) {
    const mine = s.tiles.find((t) => t.owner === pid && t.building);
    if (mine) out.push({ kind: 'demolish', x: mine.x, y: mine.y });
    const theirs = s.tiles.find((t) => t.owner && t.owner !== pid && t.building);
    if (theirs) out.push({ kind: 'demolish', x: theirs.x, y: theirs.y });
  }
  // now and then cut down a forest of ours, and try one that isn't ours
  if (s.round % 6 === 3) {
    const wood = s.tiles.find((t) => t.owner === pid && t.terrain === 'forest' && !t.building && !t.cityId);
    if (wood) out.push({ kind: 'clearForest', x: wood.x, y: wood.y });
    const notOurs = s.tiles.find((t) => t.terrain === 'forest' && t.owner !== pid);
    if (notOurs) out.push({ kind: 'clearForest', x: notOurs.x, y: notOurs.y });
  }
  out.push(...roadOrders(s, pid));
  out.push({ kind: 'move', unitId: 'nope', x: 0, y: 0 }, { kind: 'research', techId: 'gunpowder' }, { kind: 'respond', offerId: 'o0', accept: true });
  return out;
}

function play(opts: NewGameOptions, rounds: number, upTo?: number, messy = false) {
  let s: GameState = newGame(opts);
  const log: { orders: Record<string, Order[]>; hash: string }[] = [];
  const tr: Tracker = newTracker();
  if (upTo === 0) return { s, log, start: hash(s), tr };
  const start = hash(s);
  for (let r = 0; r < rounds && !s.over; r++) {
    const orders: Record<string, Order[]> = {};
    for (const p of s.players) if (p.alive) orders[p.id] = messy ? messyOrders(s, p.id) : p.isAI ? planAI(s, p.id) : personOrders(s, p.id);
    // Exercise reciprocal declarations in the cross-engine fixture, not only one-sided war.
    if (s.round % 13 === 0) {
      const pair = s.players.filter((p) => p.alive).slice(0, 2);
      if (pair.length === 2 && relation(s, pair[0].id, pair[1].id) !== 'war') {
        (orders[pair[0].id] ??= []).push({ kind: 'declareWar', target: pair[1].id });
        (orders[pair[1].id] ??= []).push({ kind: 'declareWar', target: pair[0].id });
      }
    }
    const before = s;
    s = resolveRound(s, orders);
    trackRound(tr, before, s);
    log.push({ orders, hash: hash(s) });
    if (upTo !== undefined && r + 1 >= upTo) break;
  }
  return { s, log, start, tr };
}

/** Achievements: what the whole game gave every player, and what that unlocks (tests/conformance.gd compares) */
export function achievementCheck(s: GameState, tr: Tracker): string {
  const humans = s.players.filter((p) => !p.isAI).length;
  const out: Record<string, unknown> = { tracker: tr };
  for (const p of s.players) {
    const sum = gameSummary(tr, s, p.id, { online: p.id === 'p1', humans, finished: true });
    const progress = applySummary({}, sum);
    out[p.id] = { sum, progress, unlocked: evaluate(progress, []) };
  }
  return canon(out);
}

if (process.argv[2] === 'dump') {
  const g = games()[Number(process.argv[3])];
  const { s } = play(g.opts, g.rounds, Number(process.argv[4]), g.messy);
  console.log(canon(s));
} else {
  const out = games().map(({ opts, rounds, messy }) => {
    const { s, log, start, tr } = play(opts, rounds, undefined, messy);
    return { opts, start, rounds: log, ach: crypto.createHash('sha256').update(achievementCheck(s, tr)).digest('hex').slice(0, 16) };
  });
  const file = path.join(__dirname, '..', 'godot', 'tests', 'conformance', 'games.json');
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(out));
  const total = out.reduce((a, g) => a + g.rounds.length, 0);
  console.log(`${out.length} games, ${total} rounds → ${path.relative(process.cwd(), file)} (${(fs.statSync(file).size / 1024).toFixed(0)} KB)`);
}
