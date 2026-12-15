// Ordu 10/11/12 balansı: 4 AI, təsadüfi dövlət və hökmdar; hökmdar səviyyəsinə görə qələbə faizi (ədalətli = 25%).
//   npx tsx scripts/ruler-balance.ts [oyun sayı]   (SEED=… başqa toxum)
import { planAI } from '../src/game/ai';
import { CIV_LIST } from '../src/game/civs';
import { MAP_TYPES, newGame } from '../src/game/mapgen';
import { resolveRound } from '../src/game/turn';
import type { CivId, GameState, Order } from '../src/game/types';

const GAMES = Number(process.argv[2] ?? 100);
let rng = Number(process.env.SEED ?? 4242);
const r = () => ((rng = (rng * 1103515245 + 12345) % 2147483648) / 2147483648);
const wins = [0, 0, 0];
const seats = [0, 0, 0];
const civWins: Record<string, [number, number]> = {};
for (let g = 1; g <= GAMES; g++) {
  const civs = [...CIV_LIST].sort(() => r() - 0.5).slice(0, 4).map((c) => c.id as CivId);
  const rulers = civs.map(() => Math.floor(r() * 3));
  const mapType = MAP_TYPES[g % MAP_TYPES.length].id;
  let s: GameState = newGame({ seed: g * 104729, mapType, players: civs.map((civId, i) => ({ civId, isAI: true, ruler: rulers[i] })) });
  while (!s.over) {
    const orders: Record<string, Order[]> = {};
    for (const p of s.players) orders[p.id] = planAI(s, p.id);
    s = resolveRound(s, orders);
  }
  s.players.forEach((p, i) => {
    seats[rulers[i]]++;
    const cw = (civWins[p.civId] ??= [0, 0]);
    cw[1]++;
    if (p.id === s.winner) {
      wins[rulers[i]]++;
      cw[0]++;
    }
  });
}
for (let i = 0; i < 3; i++) console.log(`${i + 1}-ci hökmdar (${10 + i} əsgər): ${((wins[i] / Math.max(1, seats[i])) * 100).toFixed(1)}% qələbə (${wins[i]}/${seats[i]})`);
const rows = Object.entries(civWins).map(([c, [w, n]]) => [c, w / n, n] as const).sort((a, b) => b[1] - a[1]);
console.log('ən güclü:', rows.slice(0, 5).map(([c, f, n]) => `${c} ${(f * 100).toFixed(0)}% (${n})`).join(', '));
console.log('ən zəif:', rows.slice(-5).map(([c, f, n]) => `${c} ${(f * 100).toFixed(0)}% (${n})`).join(', '));
