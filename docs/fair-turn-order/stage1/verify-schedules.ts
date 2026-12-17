/**
 * Tengri: War of Khans — fair turn order, Stage 1 checks.
 * Run: npx tsx verify-schedules.ts <path-to-repo>/src/game/order.ts
 *  (or Node >= 22.18: node verify-schedules.ts <path>/src/game/order.ts — type stripping, no install)
 * Players are indices 0..N-1 (index = lot number - 1). A schedule = rounds, each a permutation.
 * Position j (0-based) is worth j+1 points.
 */
type Schedule = number[][];

export function verifySchedule(schedule: Schedule): { positionBalanced: boolean; pairwiseBalanced: boolean; pointsEqual: boolean } {
  const L = schedule.length;
  const N = L ? schedule[0].length : 0;
  for (const row of schedule) {
    if (row.length !== N) throw new Error('rows differ in length');
    const seen = new Array<boolean>(N).fill(false);
    for (const p of row) {
      if (!Number.isInteger(p) || p < 0 || p >= N || seen[p]) throw new Error('row is not a permutation of 0..N-1');
      seen[p] = true;
    }
  }
  const pos = Array.from({ length: N }, () => new Array<number>(N).fill(0)); // pos[player][position]
  const before = Array.from({ length: N }, () => new Array<number>(N).fill(0)); // before[a][b]
  const points = new Array<number>(N).fill(0);
  for (const row of schedule) {
    for (let j = 0; j < N; j++) {
      pos[row[j]][j] += 1;
      points[row[j]] += j + 1;
      for (let k = j + 1; k < N; k++) before[row[j]][row[k]] += 1;
    }
  }
  let positionBalanced = true;
  for (let p = 0; p < N; p++) for (let j = 0; j < N; j++) if (pos[p][j] !== pos[0][0]) positionBalanced = false;
  let pairwiseBalanced = true;
  for (let a = 0; a < N; a++) for (let b = a + 1; b < N; b++) if (before[a][b] !== before[b][a]) pairwiseBalanced = false;
  const pointsEqual = points.every((x) => x === points[0]);
  return { positionBalanced, pairwiseBalanced, pointsEqual };
}

/** Gaps after the first k rounds: position, pairwise, points (0 = perfectly fair). */
function gaps(schedule: Schedule, k: number): { pos: number; pair: number; pts: number } {
  const N = schedule[0].length;
  const pos = Array.from({ length: N }, () => new Array<number>(N).fill(0));
  const before = Array.from({ length: N }, () => new Array<number>(N).fill(0));
  const points = new Array<number>(N).fill(0);
  for (let t = 0; t < k; t++) {
    const row = schedule[t % schedule.length];
    for (let j = 0; j < N; j++) {
      pos[row[j]][j] += 1;
      points[row[j]] += j + 1;
      for (let m = j + 1; m < N; m++) before[row[j]][row[m]] += 1;
    }
  }
  let g = 0;
  for (let j = 0; j < N; j++) {
    let lo = Infinity, hi = -Infinity;
    for (let p = 0; p < N; p++) { lo = Math.min(lo, pos[p][j]); hi = Math.max(hi, pos[p][j]); }
    g = Math.max(g, hi - lo);
  }
  let pr = 0;
  for (let a = 0; a < N; a++) for (let b = a + 1; b < N; b++) pr = Math.max(pr, Math.abs(before[a][b] - before[b][a]));
  return { pos: g, pair: pr, pts: Math.max(...points) - Math.min(...points) };
}

/** Double moves per player over one repeating cycle: last in round t and first in round t+1 (cyclic). */
function doubleMoves(schedule: Schedule): number[] {
  const N = schedule[0].length;
  const c = new Array<number>(N).fill(0);
  for (let t = 0; t < schedule.length; t++) {
    const a = schedule[t], b = schedule[(t + 1) % schedule.length];
    if (a[N - 1] === b[0]) c[a[N - 1]] += 1;
  }
  return c;
}

const mod = (a: number, n: number) => ((a % n) + n) % n;
const shiftRow = (N: number, s: number) => Array.from({ length: N }, (_, i) => mod(i + s, N));
const rev = (r: number[]) => [...r].reverse();

/** Mirror schedule, interleaved: F_0, rev F_0, F_1, rev F_1, ...
 *  odd N  : F_r = shift by r,  r = 0..N-1   -> L = 2N
 *  even N : F_r = shift by 2r, r = 0..N/2-1 -> L = N
 *  step = 1 forces the shift-by-1 version (L = 2N) for any N. */
function mirror(N: number, step?: 1 | 2): Schedule {
  const s = step ?? (N % 2 === 0 ? 2 : 1);
  const count = s === 2 ? N / 2 : N;
  const out: Schedule = [];
  for (let r = 0; r < count; r++) { const f = shiftRow(N, s * r); out.push(f, rev(f)); }
  return out;
}
/** Same rows, blocked: all F_r first, then all reversed rows. */
function mirrorBlocked(N: number): Schedule {
  const m = mirror(N);
  return [...m.filter((_, i) => i % 2 === 0), ...m.filter((_, i) => i % 2 === 1)];
}
/** XOR square for N = 2^m: round r, position i holds player i XOR r. */
function xorSquare(N: number): Schedule {
  return Array.from({ length: N }, (_, r) => Array.from({ length: N }, (_, i) => i ^ r));
}

async function main(): Promise<void> {
  const orderPath = process.argv[2];
  if (!orderPath) throw new Error('usage: verify-schedules.ts <repo>/src/game/order.ts');
  const order = await import(orderPath);
  const Ns = [2, 3, 4, 5, 6, 7, 8, 9, 12, 16];
  const lcm2 = (N: number) => (N % 2 === 0 ? N : 2 * N);

  // Today's rotation, produced by the game's own turnOrder() on a minimal state
  const rotation = (N: number, rounds: number): Schedule => {
    const players = Array.from({ length: N }, (_, i) => ({ id: 'p' + i, alive: true }));
    const s: any = { players, turnOrder: players.map((p) => p.id), round: 1 };
    const out: Schedule = [];
    for (let r = 1; r <= rounds; r++) { s.round = r; out.push(order.turnOrder(s).map((p: any) => Number(p.id.slice(1)))); }
    return out;
  };

  console.log('== 1. verifySchedule on each construction (full cycle) ==');
  console.log('N  | L  | construction            | P1    | P2    | P3');
  const line = (N: number, name: string, sch: Schedule) => {
    const v = verifySchedule(sch);
    console.log(`${String(N).padEnd(2)} | ${String(sch.length).padEnd(2)} | ${name.padEnd(23)} | ${String(v.positionBalanced).padEnd(5)} | ${String(v.pairwiseBalanced).padEnd(5)} | ${v.pointsEqual}`);
    return v;
  };
  let allOk = true;
  for (const N of Ns) {
    const v = line(N, 'mirror (new)', mirror(N));
    allOk &&= v.positionBalanced && v.pairwiseBalanced && v.pointsEqual && mirror(N).length === lcm2(N);
    if (N % 2 === 0) { const w = line(N, 'mirror step 1 (2N)', mirror(N, 1)); allOk &&= w.positionBalanced && w.pairwiseBalanced && w.pointsEqual; }
    if ((N & (N - 1)) === 0) { const x = line(N, 'XOR square', xorSquare(N)); allOk &&= x.positionBalanced && x.pairwiseBalanced && x.pointsEqual; }
    line(N, 'rotation today (N)', rotation(N, N));
    line(N, 'rotation today (2N)', rotation(N, 2 * N));
  }
  console.log('P3 without P1 (ABC, CBA):', JSON.stringify(verifySchedule([[0, 1, 2], [2, 1, 0]])));
  console.log('ALL NEW CONSTRUCTIONS PASS P1+P2+P3 at L = lcm(N,2):', allOk);

  console.log('\n== 2. Rotation pair counts: a before b over N rounds, d = distance in the lot order ==');
  for (const N of [3, 5, 7, 8]) {
    const R = rotation(N, N);
    const cnt = (a: number, b: number) => R.filter((row) => row.indexOf(a) < row.indexOf(b)).length;
    const parts: string[] = [];
    for (let d = 1; d < N; d++) parts.push(`d=${d}: ${cnt(0, d)}-${cnt(d, 0)} (formula ${N - d}-${d})`);
    console.log(`N=${N}  ` + parts.join(', '));
  }

  console.log('\n== 3. Partial cycles: worst gap over k = 1..L, and gap at chosen k ==');
  console.log('N  | schedule           | L  | max pos | max pair | max pts | pair@L | pair@10L | double moves per cycle (min..max)');
  for (const N of Ns) {
    const rows: [string, Schedule][] = [
      ['rotation today', rotation(N, N)],
      ['mirror interleaved', mirror(N)],
      ['mirror blocked', mirrorBlocked(N)],
    ];
    if (N % 2 === 0) rows.push(['mirror step1 (2N)', mirror(N, 1)]);
    for (const [name, sch] of rows) {
      const L = sch.length;
      let mp = 0, mq = 0, mt = 0;
      for (let k = 1; k <= L; k++) { const g = gaps(sch, k); mp = Math.max(mp, g.pos); mq = Math.max(mq, g.pair); mt = Math.max(mt, g.pts); }
      const dm = doubleMoves(sch);
      console.log(`${String(N).padEnd(2)} | ${name.padEnd(18)} | ${String(L).padEnd(2)} | ${String(mp).padEnd(7)} | ${String(mq).padEnd(8)} | ${String(mt).padEnd(7)} | ${String(gaps(sch, L).pair).padEnd(6)} | ${String(gaps(sch, 10 * L).pair).padEnd(8)} | ${Math.min(...dm)}..${Math.max(...dm)}`);
    }
  }

  console.log('\n== 4. Current dropFromOrder: does the rotation go on after an elimination? ==');
  {
    let fails = 0, checks = 0;
    for (let N = 3; N <= 9; N++) for (let dropRound = 1; dropRound <= 2 * N; dropRound++) for (let who = 0; who < N; who++) {
      const players = Array.from({ length: N }, (_, i) => ({ id: 'p' + i, alive: true }));
      const s: any = { players, turnOrder: players.map((p) => p.id), round: dropRound };
      const nowOrder = order.turnOrder(s).map((p: any) => p.id);
      // who would start next round without the drop, skipping the dropped ruler
      s.round = dropRound + 1;
      const wouldBe = order.turnOrder(s).map((p: any) => p.id).filter((x: string) => x !== 'p' + who);
      s.round = dropRound;
      players[who].alive = false;
      order.dropFromOrder(s, 'p' + who);
      s.round = dropRound + 1;
      const next = order.turnOrder(s).map((p: any) => p.id);
      checks++;
      if (next.includes('p' + who)) { fails++; console.log('eliminated ruler returned', N, dropRound, who); }
      // relative order of survivors kept and starter = next survivor in the old cycle
      if (next.join() !== wouldBe.join()) { fails++; if (fails < 6) console.log(`N=${N} round=${dropRound} drop=p${who}: now ${nowOrder} expected ${wouldBe} got ${next}`); }
    }
    console.log(`single eliminations: ${checks} cases, ${fails} mismatches`);
    // two eliminations in the same round
    let f2 = 0, c2 = 0;
    for (let N = 4; N <= 9; N++) for (let r = 1; r <= 2 * N; r++) for (let a = 0; a < N; a++) for (let b = a + 1; b < N; b++) {
      const players = Array.from({ length: N }, (_, i) => ({ id: 'p' + i, alive: true }));
      const s: any = { players, turnOrder: players.map((p) => p.id), round: r + 1 };
      const wouldBe = order.turnOrder(s).map((p: any) => p.id).filter((x: string) => x !== 'p' + a && x !== 'p' + b);
      s.round = r;
      for (const w of [a, b]) { players[w].alive = false; order.dropFromOrder(s, 'p' + w); }
      s.round = r + 1;
      const next = order.turnOrder(s).map((p: any) => p.id);
      c2++;
      if (next.join() !== wouldBe.join()) f2++;
    }
    console.log(`double eliminations in one round: ${c2} cases, ${f2} mismatches`);
  }

  console.log('\n== 5. Full schedules (players as lot numbers 1..N) ==');
  for (const N of [5, 7]) {
    console.log(`N=${N}, L=${2 * N}, mirror interleaved:`);
    mirror(N).forEach((row, t) => console.log(`  round ${String(t + 1).padStart(2)}: ${row.map((p) => p + 1).join(' ')}`));
  }
}

main().catch((e) => { console.error(e); process.exit(1); });
