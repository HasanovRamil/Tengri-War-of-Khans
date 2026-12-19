// Qut rules (src/game/wallet.ts): chests, the rotation, the login calendar, videos, levels, missions.
// npx tsx wallet-test.ts
import { FREE_LEVEL1, revokePurchase, parseProduct } from '../src/game/store';
import {
  QUT, addGame, buyRotation, chestBlocker, claimDaily, claimLevel, claimMission, claimVideo, creditPack, dayKey,
  ensureWallet, levelOf, missionsOf, openChest, parseQutPack, refundPack, rollChest, rotationOf, snapshot, weekEnds, weekNumber, xpForLevel,
} from '../src/game/wallet';

let fails = 0;
const ok = (cond: unknown, what: string) => {
  if (!cond) { fails++; console.error('FAIL:', what); } else console.log('ok:', what);
};
const rng = (seed = 1) => {
  let a = seed >>> 0;
  return (n: number) => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), a | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return Math.floor((((t ^ (t >>> 14)) >>> 0) / 4294967296) * n);
  };
};
const T = Date.UTC(2026, 11, 19, 10, 0, 0); // Saturday, 14:00 in Baku

// --- time
ok(dayKey(Date.UTC(2026, 11, 19, 20, 30)) === '2026-12-20', 'the Baku day starts at 20:00 UTC');
ok(weekNumber(Date.UTC(2026, 11, 20, 19, 59)) === weekNumber(T), 'Sunday 23:59 Baku is still this week');
ok(weekNumber(Date.UTC(2026, 11, 20, 20, 0)) === weekNumber(T) + 1, 'Monday 00:00 Baku starts a new week');
ok(weekEnds(T) === Date.UTC(2026, 11, 20, 20, 0), 'the week ends Monday 00:00 Baku');

// --- rotation: three states, the same all week, different next week
const rot = rotationOf(T);
ok(rot.length === QUT.rotation.count && new Set(rot).size === rot.length, 'three different states in the rotation');
ok(JSON.stringify(rotationOf(T + 86_400_000)) === JSON.stringify(rot), 'the rotation stays the whole week');
ok(JSON.stringify(rotationOf(T + 7 * 86_400_000)) !== JSON.stringify(rot), 'the rotation changes next week');

// --- chests
{
  const e = { owned: [] as string[] };
  const w = ensureWallet({});
  ok('error' in openChest(w, e, 'small', { country: 'AZ', minor: false }, rng(), T), 'no Qut: the chest does not open');
  w.qut = 5000;
  ok('error' in openChest(w, e, 'small', { country: 'BE', minor: false }, rng(), T), 'paid chests are closed in Belgium');
  ok(chestBlocker({ country: 'AZ', minor: true }) !== '', 'paid chests are closed for minors');
  const r = openChest(w, e, 'legend', { country: 'AZ', minor: false }, rng(3), T);
  ok(!('error' in r) && r.drops.length === 5, 'the legendary chest gives five rulers');
  if (!('error' in r)) {
    ok(r.drops.some((d) => d.level === 3), 'the legendary chest gives at least one Epik (3rd) ruler');
    ok(new Set(r.drops.map((d) => `${d.civId}:${d.level}`)).size === 5, 'no ruler comes twice');
    ok(r.drops.every((d) => e.owned.includes(`${d.civId}:${d.level}`)), 'the rulers are on the account');
    ok(w.qut === 5000 - 2300, 'the chest took its Qut');
    ok(r.drops.every((d) => !(d.level === 1 && FREE_LEVEL1.includes(d.civId))), 'a free 1st ruler never comes out');
  }
  // the odds: about 75 / 20 / 5 for the small chest
  const counts = [0, 0, 0];
  const r2 = rng(9);
  for (let i = 0; i < 4000; i++) for (const d of rollChest({ owned: [] }, QUT.chests[0], r2).drops) counts[d.level - 1]++;
  ok(Math.abs(counts[0] / 40 - 75) < 3 && Math.abs(counts[1] / 40 - 20) < 3 && Math.abs(counts[2] / 40 - 5) < 2, `small chest odds ${counts.map((c) => (c / 40).toFixed(1)).join(' / ')}`);
  // everything owned: the Qut comes back
  const all = { premium: true };
  const w2 = ensureWallet({}); w2.qut = 1400;
  const r3 = openChest(w2, all, 'khan', { country: '', minor: false }, rng(), T);
  ok(!('error' in r3) && r3.drops.length === 0 && w2.qut === 1400 - 1400 + r3.refund && r3.refund > 0, 'nothing left to give: the Qut comes back');
}

// --- a chest ruler stays when a store purchase of the same level is refunded
{
  const u = { owned: [] as string[], purchases: [{ productId: 'king_ottoman_3', revoked: 1 }], wallet: { rulers: ['ottoman:3'] } };
  u.owned.push('ottoman:3');
  revokePurchase(u, parseProduct('king_ottoman_3')!);
  ok(u.owned.includes('ottoman:3'), 'a ruler from a chest survives a refund');
}

// --- rotation purchase
{
  const e = { owned: [] as string[] };
  const w = ensureWallet({}); w.qut = QUT.rotation.price;
  const civ = rotationOf(T)[0];
  ok('error' in buyRotation(w, e, 'not-in-rotation', T), 'only this week\'s states are sold');
  const r = buyRotation(w, e, civ, T);
  ok(!('error' in r) && e.owned.includes(`${civ}:${QUT.rotation.level}`) && w.qut === 0, 'the rotation ruler is bought with Qut');
  ok('error' in buyRotation(w, e, civ, T), 'it cannot be bought twice');
}

// --- the login calendar
{
  const e = { owned: [] as string[] };
  const w = ensureWallet({});
  let day = T;
  let total = 0;
  for (let i = 0; i < 7; i++) {
    const r = claimDaily(w, e, { country: 'AZ', minor: false }, rng(i + 1), day);
    ok(!('error' in r), `day ${i + 1} can be taken`);
    if (!('error' in r)) total += r.qut;
    ok('error' in claimDaily(w, e, { country: 'AZ', minor: false }, rng(), day), `day ${i + 1} only once`);
    day += 86_400_000;
  }
  ok(total >= QUT.daily.reduce((a, b) => a + b, 0), 'seven days pay the calendar');
  ok(e.owned.length === 1, 'day 7 opens a free small chest');
  const w2 = ensureWallet({}); w2.daily = { count: 6, last: '2000-01-01' };
  const r = claimDaily(w2, { owned: [] }, { country: 'BE', minor: false }, rng(), T);
  ok(!('error' in r) && r.drops.length === 0 && r.qut === QUT.daily[6] + QUT.dailyChestQut, 'where chests are closed, day 7 pays Qut instead');
}

// --- videos
{
  const w = ensureWallet({});
  for (let i = 0; i < QUT.video.perDay; i++) claimVideo(w, T);
  ok(w.qut === QUT.video.qut * QUT.video.perDay, 'videos pay up to the day\'s limit');
  ok('error' in claimVideo(w, T), 'no more videos today');
  ok(!('error' in claimVideo(w, T + 86_400_000)), 'tomorrow the videos open again');
}

// --- levels and missions
{
  ok(levelOf(0) === 1 && levelOf(xpForLevel(2)) === 2 && levelOf(xpForLevel(5) - 1) === 4, 'levels from XP');
  const w = ensureWallet({});
  ok('error' in claimLevel(w, T), 'level 1 has no reward');
  const ms = missionsOf(T);
  ok(ms.length === QUT.missionsPerDay, 'the day has its missions');
  addGame(w, { played: 1, won: 1, roundsAlive: 80, kills: 30, captures: 5 }, T);
  ok(levelOf(w.xp) >= 2, 'a won game gives a level');
  const before = w.qut;
  ok(!('error' in claimLevel(w, T)) && w.qut === before + QUT.level.qut, 'a level pays its Qut');
  for (const m of ms) {
    const done = ({ played: 1, won: 1, roundsAlive: 80, kills: 30, captures: 5 } as Record<string, number>)[m.stat] >= m.target;
    const r = claimMission(w, m.id, T);
    ok(done ? !('error' in r) : 'error' in r, `mission ${m.id} pays only when done`);
    ok('error' in claimMission(w, m.id, T), `mission ${m.id} only once`);
  }
  const s = snapshot(w, { owned: [] }, { country: 'AZ', minor: false, minAge: 18 }, T);
  ok(s.missions.every((m) => m.claimed || m.progress < m.target), 'the snapshot shows what was taken');
}

// --- packs
{
  const w = ensureWallet({});
  const p = parseQutPack('qut_10000')!;
  creditPack(w, p, T);
  ok(w.qut === 11000, 'a pack with its bonus');
  refundPack(w, p, T);
  ok(w.qut === 0, 'a refunded pack leaves the balance');
  ok(!parseQutPack('qut_7'), 'an unknown pack is refused');
}

if (fails) { console.error(`${fails} wallet checks failed`); process.exit(1); }
console.log('WALLET_OK');
