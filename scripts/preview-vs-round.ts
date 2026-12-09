// What a player sees while planning (planPreview) must be what the round does when nobody else acts.
// Players reported: "we killed the enemy king during our turn, but after 'Turu bitir' he was alive and
// had not moved" and "we sent a villager to the captured village, it did not go".
// For many AI games, every round: p0's orders are previewed, then the round is resolved with ONLY p0's
// orders, and the two boards are compared (units alive / hp / place, worked buildings, city owners).
// It also counts "lost orders": orders that work in the preview but fail in the round (there is no rival
// to blame, so there must be no reason). Goal: 0.
// Usage: npx tsx scripts/preview-vs-round.ts [games=30]
//   V=n EV=1   print the first n differing rounds (EV=1: with the round's events)
//   ONLY=text  only differences whose line contains text;  FOE=1: only other players' units
//   WHY=text N=n  print the orders and events of the first n rounds that lost an order failing with text
import { planAI } from '../src/game/ai';
import { CIV_LIST } from '../src/game/civs';
import { MAP_TYPES, newGame } from '../src/game/mapgen';
import { planPreview } from '../src/game/preview';
import { resolveRound } from '../src/game/turn';
import type { CivId, GameState, Order } from '../src/game/types';

const GAMES = Number(process.argv[2] ?? 30);
let rng = 4242;
const r = () => ((rng = (rng * 1103515245 + 12345) % 2147483648) / 2147483648);

function shuffle<T>(a: T[]): T[] {
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function diff(before: GameState, pre: GameState, real: GameState, me: string): string[] {
  const out: string[] = [];
  const ids = new Set([...Object.keys(pre.units), ...Object.keys(real.units)]);
  for (const id of ids) {
    const a = pre.units[id];
    const b = real.units[id];
    // only units that stood on the board before the round (not trained, returned or spawned in it)
    if (!before.units[id]) continue;
    if (!a && b) out.push(`${b.owner} ${b.type} ${id} died in the preview but lives (hp ${b.hp}) at ${b.x},${b.y}`);
    else if (a && !b) {
      // trained this round only in the real round's ids, or killed only for real
      out.push(`${a.owner} ${a.type} ${id} lives in the preview but is gone for real`);
    } else if (a && b) {
      if (a.x !== b.x || a.y !== b.y) out.push(`${a.owner} ${a.type} ${id} at ${a.x},${a.y} in the preview, ${b.x},${b.y} for real`);
      else if (a.hp !== b.hp && a.owner !== me) out.push(`${a.owner} ${a.type} ${id} hp ${a.hp} in the preview, ${b.hp} for real`);
    }
  }
  for (let i = 0; i < pre.tiles.length; i++) {
    const a = pre.tiles[i];
    const b = real.tiles[i];
    const aw = !!a.building?.worked;
    const bw = !!b.building?.worked;
    if (a.owner === me && aw !== bw) out.push(`${a.building?.type ?? b.building?.type} at ${a.x},${a.y}: worked ${aw} in the preview, ${bw} for real`);
    if ((a.building?.type ?? '') !== (b.building?.type ?? '') && a.owner === me) out.push(`tile ${a.x},${a.y}: ${a.building?.type ?? '-'} in the preview, ${b.building?.type ?? '-'} for real`);
  }
  for (const id of Object.keys(pre.cities)) {
    if (pre.cities[id].owner !== real.cities[id]?.owner) out.push(`city ${pre.cities[id].name}: owner ${pre.cities[id].owner} in the preview, ${real.cities[id]?.owner} for real`);
  }
  return out;
}

const kinds: Record<string, number> = {};
const lostWhy: Record<string, number> = {};
let lost = 0;
let shown = 0;
let rounds = 0;
let bad = 0;
for (let g = 1; g <= GAMES; g++) {
  const civs = shuffle([...CIV_LIST]).slice(0, 4).map((c) => c.id as CivId);
  const mapType = MAP_TYPES[g % MAP_TYPES.length].id;
  let s: GameState = newGame({ seed: g * 7919, mapType, players: civs.map((civId) => ({ civId, isAI: true })) });
  while (!s.over && s.round < 60) {
    const orders: Record<string, Order[]> = {};
    for (const p of s.players) orders[p.id] = p.alive ? planAI(s, p.id) : [];
    const me = s.players[0].id;
    if (s.players[0].alive && orders[me].length) {
      rounds++;
      const pv = planPreview(s, me, orders[me]);
      const pre = pv.state;
      const real = resolveRound(s, { [me]: orders[me] });
      // orders that work in the preview but fail in the real round (no rival acted, so no reason)
      const preFails = pv.failed.length;
      const realFails = real.lastEvents.filter((e) => e.kind === 'fail' && e.playerId === me);
      if (realFails.length > preFails) {
        lost += realFails.length - preFails;
        for (const e of realFails) if (e.kind === 'fail') lostWhy[e.text] = (lostWhy[e.text] ?? 0) + 1;
        const why = process.env.WHY;
        if (why && realFails.some((e) => e.kind === 'fail' && e.text.includes(why)) && shown++ < Number(process.env.N ?? 3)) {
          console.log(`
== WHY game ${g} round ${s.round}`);
          orders[me].forEach((o, i) => console.log(`  ${i}${pv.failed.includes(i) ? ' (preview fail)' : ''} ` + JSON.stringify(o)));
          for (const e of real.lastEvents) if (e.kind !== 'movementBoundary' && 'playerId' in e && e.playerId === me && !['research', 'build', 'trainVillager', 'assign', 'upgrade', 'grow', 'income'].includes(e.kind)) console.log('    ev ' + JSON.stringify(e));
        }
      }
      // the round itself grows, pays and heals: compare the preview with the board before endOfRound
      // effects by looking only at what the orders decide (see diff)
      // hp is left out: the end of the round heals units, the preview does not
      const d = diff(s, pre, real, me).filter((x) => !/ hp -?\d+ in the preview/.test(x) && (!process.env.ONLY || x.includes(process.env.ONLY)) && (!process.env.FOE || !x.startsWith(me + " ")));
      if (d.length) {
        bad++;
        for (const line of d) {
          const k = line.replace(/[\w-]+ \d+,\d+|\d+/g, '#').replace(/ (p\d|u\d+|c\d+)\b/g, ' ·');
          kinds[k] = (kinds[k] ?? 0) + 1;
        }
        if (process.env.V && bad <= Number(process.env.V)) {
          console.log(`\n== game ${g} round ${s.round} (${mapType})`);
          for (const line of d) console.log('  ' + line);
          console.log('  orders: ' + JSON.stringify(orders[me]));
          if (process.env.EV) for (const e of real.lastEvents) if (e.kind !== 'movementBoundary') console.log('    ev ' + JSON.stringify(e));
        }
      }
    }
    s = resolveRound(s, orders);
  }
}
console.log(`${rounds} rounds compared, ${bad} with a difference, ${lost} orders lost (fail in the round, not in the preview)`);
for (const [k, n] of Object.entries(lostWhy).sort((a, b) => b[1] - a[1]).slice(0, 12)) console.log('   fail ' + String(n).padStart(5), k);
for (const [k, n] of Object.entries(kinds).sort((a, b) => b[1] - a[1]).slice(0, 25)) console.log(String(n).padStart(5), k);
