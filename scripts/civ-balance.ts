// Dövlətlərin balansı: 4 AI, təsadüfi dövlətlər; hər dövlətin qələbə sayı JSON kimi yazılır (ədalətli pay = 25%).
//   npx tsx scripts/civ-balance.ts <ilk oyun> <son oyun> <çıxış.json>
import { writeFileSync } from 'node:fs';
import { planAI } from '../src/game/ai';
import { CIV_LIST } from '../src/game/civs';
import { MAP_TYPES, newGame } from '../src/game/mapgen';
import { resolveRound } from '../src/game/turn';
import type { CivId, GameState, Order } from '../src/game/types';

const from = Number(process.argv[2] ?? 1);
const to = Number(process.argv[3] ?? 100);
const out: Record<string, [number, number]> = {};
// a fixed deck: every state sits down equally often, whatever the range
let rng = 777;
const r = () => ((rng = (rng * 1103515245 + 12345) % 2147483648) / 2147483648);
const deck: CivId[] = [];
while (deck.length < to * 4) {
  const ids = CIV_LIST.map((c) => c.id as CivId);
  for (let i = ids.length - 1; i > 0; i--) {
    const j = Math.floor(r() * (i + 1));
    [ids[i], ids[j]] = [ids[j], ids[i]];
  }
  deck.push(...ids);
}
for (let g = from; g <= to; g++) {
  const civs = deck.slice((g - 1) * 4, g * 4);
  let s: GameState = newGame({ seed: g * 7919, mapType: MAP_TYPES[g % MAP_TYPES.length].id, players: civs.map((civId) => ({ civId, isAI: true })) });
  while (!s.over) {
    const orders: Record<string, Order[]> = {};
    for (const p of s.players) orders[p.id] = planAI(s, p.id);
    s = resolveRound(s, orders);
  }
  for (const p of s.players) {
    const row = (out[p.civId] ??= [0, 0]);
    row[1]++;
    if (p.id === s.winner) row[0]++;
  }
}
if (process.argv[4]) writeFileSync(process.argv[4], JSON.stringify(out));
else console.log(out);
