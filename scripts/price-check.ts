// Every unit price of every state, with and without Zireh / its own armour / Ordugah, as one text.
// godot/tests/run_tests.gd (_prices) builds the same text with godot/engine/rules.gd: the sha256 must match.
//   npx tsx scripts/price-check.ts
import crypto from 'node:crypto';
import { CIVS } from '../src/game/civs';
import { unitCost } from '../src/game/rules';
import type { CivId } from '../src/game/types';
import units from '../shared/units.json';

const WANT = 'c726384aa68a7f07';
let text = '';
for (const civId of Object.keys(CIVS) as CivId[]) {
  const own = (CIVS[civId] as { uniqueTechs?: Record<string, string> }).uniqueTechs?.armor;
  const sets: string[][] = [[], ['armor'], ['camp'], ['armor', 'camp'], ...(own ? [[own]] : [])];
  for (const techs of sets) {
    const p = { id: 'x', civId, techs } as never;
    for (const t of Object.keys(units.cost)) {
      const c = unitCost(p, t as never);
      text += `${civId}/${techs.join('+')}/${t}:${c.food ?? 0},${c.wood ?? 0},${c.stone ?? 0},${c.gold ?? 0};`;
    }
  }
}
const h = crypto.createHash('sha256').update(text).digest('hex').slice(0, 16);
if (h !== WANT) {
  console.log(`prices hash ${h}, Godot expects ${WANT}: a price changed in one engine (update both, then both hashes)`);
  process.exit(1);
}
console.log(`prices ok (${h}, same value as the Godot check)`);
