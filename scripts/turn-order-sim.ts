// Fair turn order: plays only the order, 7 rulers down to 2, with the engine's own functions (src/game/order.ts),
// and prints each round's order and, at each knock-out and at the end, the fairness numbers.
//   npx tsx scripts/turn-order-sim.ts [seed] [rounds]
import { simulateEliminations, turnFairness } from './turn-order-lib';

const seed = Number(process.argv[2] ?? 2026);
const rounds = Number(process.argv[3] ?? 60);
// knock-outs at the end of these rounds; 10 and 11 are two in a row (mid-cycle), 30 is mid-cycle too
const knockOuts = [10, 11, 22, 30, 45];
const sim = simulateEliminations(7, seed, rounds, knockOuts);

const fmt = (n: number) => n.toFixed(3);
/** lifetime average place share up to and including round `upTo` (never reset by a knock-out) */
const shares = (upTo: number) => Object.keys(sim.stats).map((id) => {
  let n = 0, sum = 0;
  for (const st of sim.steps.slice(0, upTo)) {
    const j = st.order.indexOf(id);
    if (j < 0) continue;
    n += 1;
    sum += st.order.length > 1 ? j / (st.order.length - 1) : 0;
  }
  return `${id}:${n ? fmt(sum / n) : '-'}`;
}).join(' ');

let epochRows: string[][] = [];
for (const step of sim.steps) {
  console.log(`round ${String(step.round).padStart(3)}  epoch ${step.epoch}  ${step.order.join(' ')}${step.eliminated ? `   <- ${step.eliminated} knocked out` : ''}`);
  epochRows.push(step.order);
  if (step.eliminated) {
    const f = turnFairness(epochRows);
    console.log(`  epoch ${step.epoch} ended after ${epochRows.length} rounds (${step.order.length} rulers, cycle ${2 * step.order.length}): place gap ${f.posGap}, first-in-pair gap ${f.pairGap}, points gap ${f.pointsGap}`);
    console.log(`  lifetime average place share (0 = always first, 1 = always last): ${shares(step.round)}`);
    epochRows = [];
  }
}
console.log('\nfinished cycles:', sim.fullCycles.map((c) => `epoch ${c.epoch} (${c.size}): ${c.fairness.fair ? 'fair' : 'NOT fair'}`).join(', '));
console.log(`worst first-in-pair gap inside an epoch: ${sim.worstEpochPairGap}; wrong rulers: ${sim.wrongRulers}; next-starter breaks: ${sim.brokenContinuity}`);
console.log('lifetime per ruler (rounds, first, last, average place share):');
for (const [id, st] of Object.entries(sim.stats)) console.log(`  ${id}: ${st.lifeRounds} rounds, first ${st.lifeFirst}, last ${st.lifeLast}, share ${st.lifeRounds ? fmt(st.lifeShareSum / st.lifeRounds) : '-'}`);
