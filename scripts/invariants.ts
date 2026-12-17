// Fuzz check: games where the computer builds and trains but soldiers get random orders a player could
// tap in (each one checked against the plan, like the app does). After every round no two units may share
// a tile and every unit must stand where it may.  npx tsx scripts/invariants.ts [games] [rounds]
import { planAI } from '../src/game/ai';
import { CIV_LIST } from '../src/game/civs';
import { hostile } from '../src/game/diplomacy';
import { newGame } from '../src/game/mapgen';
import { planOneMore, planPreview } from '../src/game/preview';
import { citiesOf, freeVillagers, canEnter, dist, isLand, isNaval, reachable, tileAt, unitAt, unitStats, cargoRoom, neighbors } from '../src/game/rules';
import { clone, resolveRound } from '../src/game/turn';
import * as fs from 'node:fs';
import type { CivId, GameState, Order } from '../src/game/types';

const games = Number(process.argv[2] ?? 12);
const rounds = Number(process.argv[3] ?? 60);
const problems = new Map<string, number>();
const sample = new Map<string, string>();
const note = (k: string, detail: string) => { problems.set(k, (problems.get(k) ?? 0) + 1); if (!sample.has(k)) sample.set(k, detail); };

export function problemsIn(s: GameState): string[] {
  const out: string[] = [];
  const at = new Map<string, string>();
  for (const u of Object.values(s.units)) {
    const k = `${u.x},${u.y}`;
    if (at.has(k)) out.push(`two units on one tile|${k}: ${at.get(k)} + ${u.id}/${u.type}/${u.owner}`);
    else at.set(k, `${u.id}/${u.type}/${u.owner}`);
    const t = tileAt(s, u.x, u.y);
    if (!t) { out.push('unit off map|' + u.id); continue; }
    if (!canEnter(s, u, t)) out.push(`${unitStats(s, u).naval ? 'ship' : 'land unit'} on a tile it cannot enter|${u.type} on ${t.terrain}${t.road ? '+road' : ''} ${k}`);
    if (unitStats(s, u).naval && !isLand(t) && t.road) out.push('ship on a bridge|' + k);
    if (u.hp <= 0) out.push('unit with hp<=0|' + u.type);
  }
  for (const p of s.players) {
    if (!p.alive) { if (Object.values(s.units).some((u) => u.owner === p.id)) out.push('units of a fallen player|' + p.id); continue; }
    const caps = citiesOf(s, p.id).filter((c) => c.isCapital).length;
    if (citiesOf(s, p.id).length && caps !== 1) out.push(`capitals ${caps}|${p.id}`);
    if (freeVillagers(s, p.id) < 0) out.push('more worked buildings than villagers|' + p.id);
  }
  for (const t of s.tiles) {
    const c = t.ownerCity ? s.cities[t.ownerCity] : undefined;
    if (c && (c.owner ?? undefined) !== (t.owner ?? undefined)) out.push(`tile owner differs from its city|${t.x},${t.y}`);
    if (t.building?.worked && !t.owner) out.push(`worked building on no one's land|${t.x},${t.y}`);
  }
  return out;
}

let seed = 7;
const rnd = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
const pick = <T,>(a: T[]): T | undefined => a.length ? a[Math.floor(rnd() * a.length)] : undefined;
const UNIT_KINDS = new Set(['move', 'attack', 'capture', 'embark', 'disembark', 'raid']);

function humanOrders(s: GameState, pid: string): Order[] {
  let plan = clone(s);
  const out: Order[] = [];
  const tryOrder = (o: Order) => { const r = planOneMore(plan, pid, o); if (!r.fail) { plan = r.state; out.push(o); return true; } return false; };
  for (const o of planAI(s, pid)) if (!UNIT_KINDS.has(o.kind) || (o.kind !== 'move' && rnd() < 0.3)) tryOrder(o);
  const mine = Object.values(s.units).filter((u) => u.owner === pid).sort(() => 0).sort((a, b) => (a.id < b.id ? -1 : 1));
  for (let k = mine.length - 1; k > 0; k--) { const j = Math.floor(rnd() * (k + 1)); [mine[k], mine[j]] = [mine[j], mine[k]]; }
  for (const u0 of mine) {
    const u = plan.units[u0.id];
    if (!u) continue;
    const r = rnd();
    const foes = Object.values(plan.units).filter((v) => v.owner !== pid && hostile(plan, pid, v.owner) && dist(u.x, u.y, v.x, v.y) <= 4);
    if (r < 0.35 && foes.length) { const f = pick(foes)!; tryOrder({ kind: 'attack', unitId: u.id, targetId: f.id, x: f.x, y: f.y }); }
    else if (r < 0.45 && tileAt(plan, u.x, u.y)?.cityId) tryOrder({ kind: 'capture', unitId: u.id });
    else if (r < 0.5 && !isNaval(u.type)) {
      const ship = Object.values(plan.units).find((v) => v.owner === pid && isNaval(v.type) && cargoRoom(v) > 0 && dist(u.x, u.y, v.x, v.y) <= 1);
      if (ship) tryOrder({ kind: 'embark', unitId: u.id, shipId: ship.id });
    } else if (r < 0.55 && isNaval(u.type) && u.cargo?.length) {
      const shore = neighbors(plan, u.x, u.y).filter((t) => (isLand(t) || t.road) && !unitAt(plan, t.x, t.y));
      const t = pick(shore);
      if (t) tryOrder({ kind: 'disembark', shipId: u.id, unitId: u.cargo[0].id, x: t.x, y: t.y });
    }
    // and a move, to an empty tile the plan shows in reach (what the app lets the player tap)
    const v = plan.units[u0.id];
    if (v && rnd() < 0.8) {
      const reach = [...reachable(plan, v).keys()].filter((k) => { const [x, y] = k.split(',').map(Number); return !unitAt(plan, x, y); });
      const k = pick(reach);
      if (k) { const [x, y] = k.split(',').map(Number); tryOrder({ kind: 'move', unitId: v.id, x, y }); }
    }
  }
  return out;
}

const n = 4;
let shown = 0;
const dumped = new Set<string>();
for (let g = 0; g < games; g++) {
  const civs = [...CIV_LIST].map((c) => c.id as CivId);
  for (let k = civs.length - 1; k > 0; k--) { const j = Math.floor(rnd() * (k + 1)); [civs[k], civs[j]] = [civs[j], civs[k]]; }
  let s: GameState = newGame({ seed: 1000 + g * 17, size: 14 + (g % 3) * 3, players: civs.slice(0, n).map((civId) => ({ civId, isAI: true })), maxRounds: 999 });
  for (let r = 1; r <= rounds && !s.over; r++) {
    const orders: Record<string, Order[]> = {};
    for (const p of s.players) if (p.alive) orders[p.id] = humanOrders(s, p.id);
    if (r % 7 === 0) for (const p of s.players) { const o = s.players.find((q) => q.id !== p.id && q.alive); if (o && p.alive && rnd() < 0.5) orders[p.id].unshift({ kind: 'declareWar', target: o.id }); }
    if (process.env.PLANCHECK) for (const p of s.players) {
      if (!p.alive) continue;
      const mine = orders[p.id] ?? [];
      const plan = planPreview(s, p.id, mine).state;
      const solo = resolveRound(s, { [p.id]: mine });
      for (const u of Object.values(plan.units)) {
        if (u.owner !== p.id || !s.units[u.id]) continue;
        const v = solo.units[u.id];
        const pos = (x?: { x: number; y: number }) => (x ? `${x.x},${x.y}` : 'dead');
        if (pos(u) !== pos(v)) {
          const fails = solo.lastEvents.filter((e) => e.kind === 'fail' && (e as { unitId?: string }).unitId === u.id).map((e) => (e as { text: string }).text);
          const mineFor = mine.filter((o) => 'unitId' in o && o.unitId === u.id).map((o) => o.kind).join('+');
          const k = `plan≠round: ${mineFor} → ${fails[0] ?? (v ? 'elsewhere' : 'died')}`;
          note(k, `g${g} r${r} ${u.id} ${u.type} plan ${pos(u)} round ${pos(v)}`);
          if (process.env.DUMP && !dumped.has(k)) { dumped.add(k); fs.writeFileSync(`/tmp/mm${dumped.size}.json`, JSON.stringify({ state: s, orders: { [p.id]: mine }, unit: u.id, key: k })); }
        }
      }
      for (const u of Object.values(s.units)) if (u.owner !== p.id && !plan.units[u.id] !== !solo.units[u.id]) note(`plan≠round: enemy ${plan.units[u.id] ? 'killed only in the round' : 'killed only in the plan'}`, `g${g} r${r} ${u.id}`);
    }
    const before = s;
    s = resolveRound(s, orders);
    const bad = problemsIn(s).filter((x) => !problemsIn(before).includes(x));
    for (const b of bad) {
      const [k, d] = b.split('|');
      note(k, `g${g} r${r} ${d}`);
      if (process.env.DUMP && shown < 3) {
        shown++;
        fs.writeFileSync(`/tmp/case${shown}.json`, JSON.stringify({ state: before, orders, problem: b }));
      }
    }
  }
}
for (const [k, v] of problems) console.log(`${k}: ${v}  e.g. ${sample.get(k)}`);
if (!problems.size) console.log('ok: no problems');
