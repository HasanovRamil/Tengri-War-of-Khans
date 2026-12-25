// Qut rules (src/game/wallet.ts): chests, rulers for Qut, collections, the login streak, videos, online games,
// the leaderboard, levels, missions.
// npx tsx wallet-test.ts
import { revokePurchase, parseProduct, ownsLevel } from '../src/game/store';
import units from '../shared/units.json';
import { ROSTER, RULER_BY_ID, SHOP_CONFIG, collectionOf, onSale, ownsRuler, priceOf } from '../src/game/roster';
import {
  QUT, addGame, buyRotation, buyRuler, chestBlocker, claimLevel, claimMission, claimStarter, claimStreak, claimVideo, collectionState,
  completeCollection, creditOnline, openWeekly, weeklyPool, weeklyRotationFrom, weeklyLeft, weeklyEpicChance, weeklyOdds, creditPack, dayKey, dayNumber, ensureWallet, leaderboardPrize, levelOf, missionsOf, openChest,
  parseQutPack, refundPack, restoreCost, restoreStreak, rollChest, rotationOf, snapshot, standings, streakGift, streakState, weekEnds,
  weekNumber, xpForLevel, normPromo, type OnlineResult,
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

const AZ = { country: 'AZ', minor: false };
const DAY = 86_400_000;

// --- the roster
ok(ROSTER.length === 602 && new Set(ROSTER.map((r) => r.id)).size === 602, "602 rulers, each with its own id");
ok(ROSTER.filter((r) => r.legacy).length === 168, 'every old ruler has its place in the roster');
{
  // the 602 list: the 5 rulers the catalogue had twice are gone, and an owner of a dropped id holds the kept one
  const kept = RULER_BY_ID.get('poland.ii-vladislav-yagello')!;
  ok(!RULER_BY_ID.has('lithuania.jogaila') && ownsRuler({ owned: ['lithuania.jogaila'] }, kept) && !ownsRuler({ owned: [] }, kept), 'a ruler the catalogue had twice: the dropped id holds the kept one');
  const mesud = RULER_BY_ID.get('ghaznavid.i-mesud')!;
  ok(ownsRuler({ owned: ['ghaznavid.mesud-i'] }, mesud), 'also for a kept ruler with an old id');
  const p = (id: string) => priceOf(RULER_BY_ID.get(id)!);
  ok(RULER_BY_ID.get('mali.mansa-musa')!.rarity === 'legendary' && p('mali.mansa-musa') === 10000 && p('rome.avqust') === 12500 && p('japan.oda-nobunaqa') === 8000 && RULER_BY_ID.get('ottoman.ii-beyazid')!.unique.name === 'Dəli (II Bəyazid)', 'the 602 list: new Legendaries by tier, Nobunaqa an Epic of the 1st tier, a new ruler leads with his state\'s soldier');
}
{
  const p = (id: string) => priceOf(RULER_BY_ID.get(id)!);
  ok(RULER_BY_ID.get('mongols.cingiz-xan')!.rarity === 'legendary' && p('mongols.cingiz-xan') === 15000 && p('europeanHuns.attila') === 12500 && p('ayyubid.selaheddin') === 10000, 'Legendary prices by fame tier: 15 000 / 12 500 / 10 000');
  ok(p('ottoman.yavuz-sultan-selim') === 8000 && p('gokturk.bilge-xaqan') === 6500 && p('bulgar.krum') === 5000, 'Epic prices by fame tier: 8 000 / 6 500 / 5 000');
  const by = (rar: string) => ROSTER.filter((r) => r.rarity === rar).map(priceOf);
  ok(Math.min(...by('legendary')) > Math.max(...by('epic')), 'every Legendary costs more than every Epic');
  ok(['epic', 'legendary'].every((rar) => new Set(by(rar)).size === 3), 'Epic and Legendary each have three prices: cheap, medium, expensive');
}
ok(ROSTER.filter((r) => r.rarity === 'legendary').length === 25 && ROSTER.filter((r) => r.rarity === 'epic').length === 70 && ROSTER.filter((r) => r.rarity === 'rare').length === 178, '25 Legendary, 70 Epic and 178 Rare rulers (the 602 list)');
ok(ROSTER.filter((r) => r.rarity === 'legendary').every((r) => priceOf(r) >= 2 * QUT.chests.find((c) => c.id === 'legendary')!.cost), 'every Legendary costs at least 2 Legendary chests');
ok(ROSTER.filter((r) => r.rarity === 'standard').every((r) => priceOf(r) === 500), 'a Standard ruler is 500 Qut');
// no pay-to-win: every 11th unit in one power band, and no rarity stronger on average
// (a pike has less health, 31: it strikes riders twice as hard, scripts/build-roster.py STANDARD)
{
  const power = (u: { hp: number; attack: number; defense: number; move: number; range?: number }) => u.hp + 3 * u.attack + 3 * u.defense + 3 * u.move + 3 * ((u.range ?? 1) - 1);
  const pike = (r: (typeof ROSTER)[number]) => units.pikes.includes(r.unitType as string);
  ok(ROSTER.filter((r) => !pike(r)).every((r) => power(r.unique) >= 32 && power(r.unique) <= 34), 'every 11th unit but the pikes is within the power band 32–34');
  ok(ROSTER.some(pike) && ROSTER.filter(pike).every((r) => power(r.unique) === 31), 'every 11th unit with a pike has power 31');
  const mean = (rar: string) => { const l = ROSTER.filter((r) => r.rarity === rar).map((r) => power(r.unique)); return l.reduce((a, b) => a + b, 0) / l.length; };
  ok(mean('epic') - mean('standard') <= 1 && mean('rare') - mean('standard') <= 1, `Epic and Rare are not stronger (${mean('standard').toFixed(1)} / ${mean('rare').toFixed(1)} / ${mean('epic').toFixed(1)})`);
  ok(new Set(ROSTER.map((r) => r.unique.name)).size === ROSTER.length, 'every 11th unit has its own name');
}

// --- chests
{
  const e = { owned: [] as string[], freeLevel1: false };
  const w = ensureWallet({});
  ok('error' in openChest(w, e, 'standard', AZ, rng(), T), 'no Qut: the chest does not open');
  w.qut = 5000;
  ok('error' in openChest(w, e, 'standard', { country: 'BE', minor: false }, rng(), T), 'paid chests are closed in Belgium');
  ok(chestBlocker({ country: 'AZ', minor: true }) !== '', 'paid chests are closed for minors');
  ok(QUT.chests.map((c) => `${c.id}:${c.cost}`).join() === 'standard:500,rare:1200,epic:2500,legendary:4000', 'four chests: 500, 1 200, 2 500, 4 000 Qut');
  const r = openChest(w, e, 'standard', AZ, rng(3), T);
  ok(!('error' in r) && r.drops.length === 1 && w.qut === 4500, 'the standard chest takes 500 Qut and gives one ruler');
  if (!('error' in r)) ok(ownsRuler(e, RULER_BY_ID.get(r.drops[0].rulerId)!), 'the ruler is on the account');
  // odds about 74 / 21 / 4.5 / 0.5, 15 / 68 / 15 / 2, 5 / 30 / 58 / 7, 0 / 0 / 80 / 20
  ok(QUT.chests.every((c) => Math.abs(c.odds.reduce((a, b) => a + b, 0) - 100) < 1e-9), 'every chest\'s odds add up to 100%');
  ok(QUT.chests.filter((c) => c.id !== 'legendary').every((c) => c.odds[0] > 0), 'the Standard, Rare and Epic chests can give a Standard ruler');
  ok(QUT.chests.find((c) => c.id === 'legendary')!.odds.slice(0, 2).every((x) => x === 0), 'the Legendary chest gives at least an Epic');
  for (const [id, want] of [['standard', [74, 21, 4.5, 0.5]], ['rare', [15, 68, 15, 2]], ['epic', [5, 30, 58, 7]], ['legendary', [0, 0, 80, 20]]] as const) {
    const n = { standard: 0, rare: 0, epic: 0, legendary: 0 };
    const r2 = rng(9);
    for (let i = 0; i < 8000; i++) for (const d of rollChest({ owned: [], freeLevel1: false }, QUT.chests.find((c) => c.id === id)!, r2).drops) n[d.rarity]++;
    const got = [n.standard, n.rare, n.epic, n.legendary].map((x) => x / 80);
    ok(got.every((g, i) => Math.abs(g - want[i]) < 2.5 && (want[i] > 0 || g === 0)), `${id} chest odds ${got.map((g) => g.toFixed(1)).join(' / ')}`);
  }
  // a duplicate: not a second entry, its rarity's Qut instead
  const e2 = { owned: [] as string[], freeLevel1: false };
  const w2 = ensureWallet({}); w2.qut = 1_000_000;
  const r3 = rng(5);
  let dups = 0;
  let dupOk = true;
  for (let i = 0; i < 600; i++) {
    const q0 = w2.qut;
    const x = openChest(w2, e2, 'standard', AZ, r3, T);
    if ('error' in x) break;
    for (const d of x.drops) if (d.duplicate) { dups++; if (d.qut !== { standard: 250, rare: 600, epic: 1500 }[d.rarity]) dupOk = false; }
    if (w2.qut !== q0 - 500 + x.dupQut) dupOk = false;
  }
  ok(dups > 0 && dupOk, 'a duplicate pays 250 / 600 / 1 500 Qut by rarity');
  ok(new Set(e2.owned).size === e2.owned.length, 'the inventory never holds a ruler twice');
}

// --- the starter chest
{
  const e = { owned: [] as string[], freeLevel1: false };
  const w = ensureWallet({});
  const r = claimStarter(w, e, AZ, rng(), T);
  ok(!('error' in r) && r.drops.length === 3 && w.qut === 0 && e.owned.length === 3, 'the starter chest gives three rulers for free');
  ok('error' in claimStarter(w, e, AZ, rng(), T), 'the starter chest opens once');
  let rares = 0;
  for (let i = 0; i < 2000; i++) {
    const r2 = claimStarter(ensureWallet({}), { owned: [] as string[], freeLevel1: false }, AZ, rng(i + 1), T);
    if ('error' in r2 || r2.drops.length !== 3 || r2.drops.some((d) => d.rarity !== 'standard' || d.duplicate) || new Set(r2.drops.map((d) => d.rulerId)).size !== 3) rares++;
  }
  ok(rares === 0, 'the starter chest gives three different Standard rulers (2 000 new accounts)');
  const wb = ensureWallet({});
  const rb = claimStarter(wb, { owned: [] as string[], freeLevel1: false }, { country: 'BE', minor: false }, rng(), T);
  ok(!('error' in rb) && rb.drops.length === 0 && wb.qut === 1500, 'where chests are closed, the starter chest pays its Qut value for each ruler');
  ok(!ownsLevel({ freeLevel1: false }, 'mamluk', 1) && ownsLevel({}, 'mamluk', 1), 'a new account has no free 1st rulers, an older one keeps them');
}

// --- a chest ruler stays when a store purchase of the same level is refunded
{
  const u = { owned: [] as string[], purchases: [{ productId: 'king_ottoman_3', revoked: 1 }], wallet: { rulers: ['ottoman:3'] } };
  u.owned.push('ottoman:3');
  revokePurchase(u, parseProduct('king_ottoman_3')!);
  ok(u.owned.includes('ottoman:3'), 'a ruler from a chest survives a refund');
}

// --- rulers for Qut, collections, the weekly sale
{
  const e = { owned: [] as string[], freeLevel1: false };
  const epic = RULER_BY_ID.get('europeanHuns.attila')!;
  const price = priceOf(epic);
  const w = ensureWallet({}); w.qut = price + 100;
  ok('error' in buyRuler(w, e, 'nobody.at-all', T), 'an unknown ruler is refused');
  ok('error' in buyRuler(w, e, 'europeanHuns.uldin', T) && w.qut === price + 100, 'a Standard ruler is not sold for Qut: it comes from chests');
  ok(ROSTER.filter((x) => x.rarity === 'rare').every((x) => 'error' in buyRuler(w, e, x.id, T)) && w.qut === price + 100, 'nor a Rare one');
  const r = buyRuler(w, e, epic.id, T);
  ok(!('error' in r) && w.qut === 100 && e.owned.includes(epic.id) && (!epic.legacy || e.owned.includes(epic.legacy)), `an Epic ruler for ${price} Qut`);
  ok('error' in buyRuler(w, e, epic.id, T) && w.qut === 100, 'it cannot be bought twice');
  ok('error' in buyRuler(w, e, 'ottoman.qanuni-sultan-suleyman', T) && w.qut === 100, 'not enough Qut: refused, nothing taken');
  const hidden = ROSTER.find((x) => x.civId === 'jerusalem')!;
  w.qut = 100_000;
  ok('error' in buyRuler(w, e, hidden.id, T), 'a ruler of a state not on the map yet is not sold');
  const fresh = ROSTER.find((x) => !x.legacy && x.civId !== 'jerusalem' && x.rarity === 'epic')!;
  ok(!('error' in buyRuler(w, e, fresh.id, T)) && e.owned.includes(fresh.id), 'a new Epic ruler with its own soldier is sold (the 10+1 army)');
  // a collection
  const civ = 'avar';
  const all = collectionOf(civ);
  const st = collectionState(e, 'greatHuns', T);
  ok(st.total === 10 && st.owned === 0, 'a collection shows its rulers');
  const e2 = { owned: ['europeanHuns:1'], freeLevel1: false };
  const st2 = collectionState(e2, 'europeanHuns', T);
  ok(st2.owned === 1 && !st2.buyable.includes('europeanHuns.uldin'), 'an owned ruler is never charged');
  ok(st2.buyable.length > 0 && st2.buyable.every((id) => ['epic', 'legendary'].includes(RULER_BY_ID.get(id)!.rarity)), 'a collection sells only its missing Epic and Legendary rulers');
  ok('error' in completeCollection(w, e2, 'europeanHuns', st2.cost + 1, T), 'a different price than seen is refused');
  const q0 = w.qut;
  const done = completeCollection(w, e2, 'europeanHuns', st2.cost, T);
  ok(!('error' in done) && w.qut === q0 - st2.cost && collectionState(e2, 'europeanHuns', T).buyable.length === 0, 'completing a collection pays for the missing Epic rulers only');
  ok(all.length === 4, 'Avars have four rulers in the roster');
  // the weekly sale: three rulers, Epic or Legendary (wallet.ts rotationOf)
  const rot = rotationOf(T);
  ok(rot.length === 3 && rot.every((id) => ['epic', 'legendary'].includes(RULER_BY_ID.get(id)!.rarity)), 'three Epic or Legendary rulers on sale each week');
  ok(JSON.stringify(rotationOf(T + DAY)) === JSON.stringify(rot) && JSON.stringify(rotationOf(T + 7 * DAY)) !== JSON.stringify(rot), 'the same all week, new the next');
  ok('error' in buyRotation(w, e, 'europeanHuns.uldin', T), 'only this week\'s rulers are in the sale');
}

// --- the week's chest from qut.weeklyChest.rotationFrom: a new Legendary every week, the rest by chance
{
  const WEEK = 7 * DAY;
  const from = weeklyRotationFrom();
  ok(from === weekNumber(Date.UTC(2026, 11, 28, 10, 0)), 'the rotation starts on Monday 28 December (Baku)');
  ok(weekNumber(Date.UTC(2026, 11, 27, 19, 59)) === from - 1, 'Sunday 27 December 23:59 Baku is still the old week');
  const start = Date.UTC(2026, 11, 28, 10, 0);
  const rar = (id: string) => RULER_BY_ID.get(id)!.rarity;
  const legs = ROSTER.filter((r) => r.rarity === 'legendary' && onSale(r)).map((r) => r.id);
  const weeks = 3 * legs.length + 5;
  const pools = Array.from({ length: weeks }, (_, i) => weeklyPool(start + i * WEEK));
  const of = (p: string[], k: string) => p.filter((id) => rar(id) === k);
  ok(pools.every((p) => p.length === 30 && of(p, 'standard').length === 20 && of(p, 'rare').length === 7 && of(p, 'epic').length === 2 && of(p, 'legendary').length === 1 && new Set(p).size === 30), 'every week: 20 / 7 / 2 / 1, none twice');
  ok(JSON.stringify(weeklyPool(start + 6 * DAY)) === JSON.stringify(pools[0]) && JSON.stringify(weeklyPool(start + 2 * WEEK + 3 * DAY)) === JSON.stringify(pools[2]), 'the same all week, for everyone');
  const L = pools.map((p) => of(p, 'legendary')[0]);
  ok(L.every((id, i) => i === 0 || id !== L[i - 1]), 'the Legendary is never the same two weeks in a row');
  ok(L[0] !== of(weeklyPool(start - WEEK), 'legendary')[0], 'the first week of the rotation does not repeat the last old week\'s Legendary');
  let rounds = true;
  for (let c = 0; c + legs.length <= weeks; c += legs.length) rounds &&= new Set(L.slice(c, c + legs.length)).size === legs.length;
  ok(rounds, `every round of ${legs.length} weeks brings all ${legs.length} Legendaries, none twice`);
  ok(L.slice(0, legs.length).join() !== L.slice(legs.length, 2 * legs.length).join(), 'each round of Legendaries is shuffled anew');
  let sameSet = false, someAgain = false;
  for (let i = 1; i < weeks; i++) for (const k of ['standard', 'rare', 'epic']) {
    const a = of(pools[i], k), b = of(pools[i - 1], k);
    if (a.every((id) => b.includes(id))) sameSet = true;
    if (k === 'standard' && a.some((id) => b.includes(id))) someAgain = true;
  }
  ok(!sameSet, 'Standard, Rare and Epic are never last week\'s very same set');
  ok(someAgain, 'by chance some of last week\'s rulers can come again');
  // asked out of order (a fresh server on a later week) gives the same chest
  ok(JSON.stringify(weeklyPool(start + 40 * WEEK)) === JSON.stringify(weeklyPool(start + 40 * WEEK + DAY)), 'any week is worked out the same way');
}

// --- the week's chest
{
  const pool = weeklyPool(T);
  const n = (rar: string) => pool.filter((id) => RULER_BY_ID.get(id)!.rarity === rar).length;
  const avail = (rar: string) => ROSTER.filter((r) => r.rarity === rar && onSale(r)).length;
  const want = { standard: Math.min(20, avail('standard')), rare: Math.min(7, avail('rare')), epic: Math.min(2, avail('epic')), legendary: Math.min(1, avail('legendary')) };
  ok(pool.length === 30 && n('standard') === want.standard && n('rare') === want.rare && n('epic') === want.epic && n('legendary') === want.legendary, `the week's chest: 20 / 7 / 2 / 1 (as many as are on sale: ${want.standard} / ${want.rare} / ${want.epic} / ${want.legendary})`);
  ok(JSON.stringify(weeklyPool(T + DAY)) === JSON.stringify(pool) && JSON.stringify(weeklyPool(T + 7 * DAY)) !== JSON.stringify(pool), 'the same all week, new the next');
  const cost = QUT.weeklyChest.cost;
  ok(cost === 1000, 'the week\'s chest costs 1000 Qut');
  const QUT_DUP = SHOP_CONFIG.duplicateQut;
  const e = { owned: [] as string[], freeLevel1: false };
  const w = ensureWallet({}); w.qut = pool.length * cost;
  const got = new Set<string>();
  for (let i = 0; i < pool.length; i++) {
    const r = openWeekly(w, e, AZ, rng(i + 3), T);
    if (!('error' in r)) got.add(r.drop.rulerId);
  }
  ok(got.size === pool.length && w.qut === 0, 'opening it all gives every ruler in it, none twice');
  ok(pool.filter((id) => ['epic', 'legendary'].includes(RULER_BY_ID.get(id)!.rarity)).every((id) => got.has(id)), 'opening it all gives the Epics and the Legendary');
  w.qut = cost;
  ok('error' in openWeekly(w, e, AZ, rng(), T) && w.qut === cost, 'an empty chest takes nothing');
  // Epics and the Legendary are weighted lower (3 : 2 : 1 : 0.5): about 3.3% on the first opening, more as the chest empties
  const first = weeklyEpicChance(pool);
  { const o = weeklyOdds(pool); ok(Math.abs(o.standard + o.rare + o.epic + o.legendary - 1) < 1e-9 && Math.abs(o.epic + o.legendary - first) < 1e-12 && Math.abs(o.legendary - 0.5 / 76.5) < 1e-9, 'the weekly odds of all four rarities add up to 100%; the Legendary the least likely'); }
  ok(Math.abs(first - 2.5 / 76.5) < 1e-9, `the first opening gives an Epic or Legendary at ${(first * 100).toFixed(1)}%`);
  let epicsFirst = 0;
  for (let i = 0; i < 4000; i++) {
    const w2 = ensureWallet({}); w2.qut = cost;
    const r = openWeekly(w2, { owned: [] as string[], freeLevel1: false }, AZ, rng(1000 + i), T);
    if (!('error' in r) && (r.drop.rarity === 'epic' || r.drop.rarity === 'legendary')) epicsFirst++;
  }
  ok(epicsFirst / 4000 > 0.02 && epicsFirst / 4000 < 0.05, `drawn by weight: ${(epicsFirst / 40).toFixed(1)}% Epic on a first opening`);
  // a ruler the player already held stays in the chest: drawn, it pays its duplicate Qut and leaves
  const held = pool[0];
  const e3 = { owned: [held] as string[], freeLevel1: false };
  const w3 = ensureWallet({}); w3.qut = pool.length * cost;
  let dups = 0;
  const got3: string[] = [];
  for (let i = 0; i < pool.length; i++) {
    const r = openWeekly(w3, e3, AZ, rng(i + 50), T);
    if (!('error' in r)) { got3.push(r.drop.rulerId); if (r.drop.duplicate) dups += r.dupQut; }
  }
  const dupWant = QUT_DUP[RULER_BY_ID.get(held)!.rarity];
  ok(got3.includes(held) && got3.length === pool.length && dups === dupWant && w3.qut === dupWant, `a ruler already held still comes out, as its duplicate Qut (${dups})`);
  ok(weeklyLeft(w3, T).length === 0, 'then the chest is empty');
  ok(!('error' in openWeekly(w, e, AZ, rng(), T + 7 * DAY)), 'next week the chest is full again');
}

// --- the login streak
{
  ok([1, 2, 3, 4, 5, 6].map((d) => streakGift(d).qut).join() === '10,10,15,15,20,20' && streakGift(7).chest === 'standard', 'the first week: 10 … 20 Qut, then a Standard chest on day 7');
  ok(streakGift(21).qut === 100, 'day 21: 100 Qut');
  ok(streakGift(14).chest === 'rare' && streakGift(30).chest === 'epic' && streakGift(365).chest === 'legendary', 'day 14 a Rare chest, day 30 an Epic chest, day 365 a Legendary chest');
  ok(streakGift(60).chest === 'legendary' && streakGift(90).chest === 'rare' && streakGift(120).chest === 'standard' && streakGift(100).chest === 'rare', 'two months in a row: a Legendary chest; then monthly chests, milestones');
  ok(streakGift(31).qut === 30 && streakGift(200).qut === 35, 'every day after the first month');
  const e = { owned: [] as string[], freeLevel1: false };
  const w = ensureWallet({});
  let day = T;
  let qut14 = 0;
  for (let i = 1; i <= 30; i++) {
    const r = claimStreak(w, e, AZ, rng(i), day);
    ok(!('error' in r) && r.day === i, `day ${i} of the streak`);
    if (i <= 13 && !('error' in r)) qut14 += r.qut;
    if (i === 1) ok('error' in claimStreak(w, e, AZ, rng(), day), 'a day is taken once');
    day += DAY;
  }
  ok(qut14 === 10 + 10 + 15 + 15 + 20 + 20 + 25 + 25 + 30 + 30 + 35 + 35, 'thirteen days: Qut and the day-7 Standard chest, then the Rare chest');
  ok(e.owned.length >= 3, 'the day-7, 14 and 30 chests gave rulers');
  // a missed day: restore within the window, or start again
  const skip = day + DAY; // day 31 missed, this is day 32's calendar day
  const st = streakState(w, skip);
  ok(st.missed === 1 && st.restorable && st.restoreCost === restoreCost(30) && restoreCost(30) === 110, 'one missed day after 30: 110 Qut to restore');
  ok('error' in claimStreak(w, e, AZ, rng(), skip), 'a restorable streak is not thrown away by a tap');
  w.qut = 50;
  ok('error' in restoreStreak(w, 110, skip), 'restore needs the Qut');
  w.qut = 500;
  ok('error' in restoreStreak(w, 100, skip), 'restore at a different price than seen is refused');
  const rs = restoreStreak(w, 110, skip);
  ok(!('error' in rs) && w.qut === 390 && rs.count === 31, 'restored: the missed day counts');
  ok('error' in restoreStreak(w, 110, skip), 'the same day cannot be restored twice');
  const c = claimStreak(w, e, AZ, rng(), skip);
  ok(!('error' in c) && c.day === 32, 'the streak goes on');
  ok(restoreCost(1000) === 500, 'restoring is capped at 500 Qut');
  // too late: the streak starts again
  const late = skip + 5 * DAY;
  ok(!streakState(w, late).restorable, 'after the window it cannot be restored');
  const again = claimStreak(w, e, AZ, rng(), late);
  ok(!('error' in again) && again.day === 1, 'it starts again from day 1');
  // the server's day: Baku, whatever the phone says
  ok(dayNumber(Date.UTC(2026, 11, 19, 20, 0)) === dayNumber(Date.UTC(2026, 11, 20, 19, 59)), 'a streak day is a Baku day');
  // a year: 365 days run without an error
  const w3 = ensureWallet({});
  const e3 = { owned: [] as string[], freeLevel1: false };
  let d3 = T;
  let fine = true;
  for (let i = 1; i <= 366; i++) { const r = claimStreak(w3, e3, AZ, rng(i), d3); if ('error' in r || r.day !== i) fine = false; d3 += DAY; }
  ok(fine && w3.streak!.count === 366, 'a 365-day streak (and beyond) runs day by day');
  // a chest day where chests are closed pays Qut
  const w4 = ensureWallet({}); w4.streak = { count: 13, last: dayNumber(T) - 1 };
  const r4 = claimStreak(w4, { owned: [] }, { country: 'BE', minor: false }, rng(), T);
  ok(!('error' in r4) && r4.drops.length === 0 && r4.qut === 1200, 'where chests are closed, a chest day pays its price in Qut');
}

// --- videos
{
  const w = ensureWallet({});
  for (let i = 0; i < QUT.video.perDay; i++) claimVideo(w, T);
  ok(QUT.video.qut === 10 && QUT.video.perDay === 10 && w.qut === 100, 'ten videos a day, 10 Qut each');
  ok('error' in claimVideo(w, T), 'no more videos today');
  ok(!('error' in claimVideo(w, T + DAY)), 'tomorrow the videos open again');
  ok(5 * 100 === QUT.chests.find((c) => c.id === 'standard')!.cost, 'five days of videos open a standard chest');
}

// --- online games and the leaderboard
{
  const g = (over: Partial<OnlineResult> = {}): OnlineResult => ({ gameId: 'g', humans: 2, won: true, surrendered: false, rounds: 30, ownRounds: 30, minutes: 40, opponents: ['x'], ...over });
  const w = ensureWallet({});
  ok(creditOnline(w, g(), T).qut === 25 && w.qut === 25, 'an online win: 25 Qut');
  ok(20 * QUT.online.win === QUT.chests.find((c) => c.id === 'standard')!.cost, '20 wins open a Standard chest');
  ok(creditOnline(w, g({ won: false, opponents: ['y'] }), T).qut === 5 && w.qut === 30, 'an online loss: 5 Qut');
  ok(creditOnline(w, g({ surrendered: true, surrenderMinutes: 9, surrenderRound: 12, opponents: ['z'] }), T).qut === 0, 'a surrender before 15 minutes pays nothing');
  {
    const w2 = ensureWallet({});
    const early = creditOnline(w2, g({ surrendered: true, surrenderMinutes: 14.9, surrenderRound: 20 }), T);
    ok(early.qut === 0 && early.points === 0 && !w2.lb?.games && !w2.online?.n, 'an early surrender: no Qut, no point, not one of the 5 a day');
    const late = creditOnline(w2, g({ surrendered: true, won: true, surrenderMinutes: 15, surrenderRound: 20 }), T);
    ok(late.qut === QUT.online.loss && late.points === QUT.leaderboard.loss && w2.lb!.games === 1 && w2.lb!.wins === 0 && w2.online!.n === 1, 'a surrender after 15 minutes counts as a loss: 5 Qut, 1 point');
    ok(creditOnline(w2, g({ surrendered: true, surrenderMinutes: 30, surrenderRound: 4, ownRounds: 4, opponents: ['k'] }), T).blocker === 'short', 'a late surrender is judged by the rounds played until then');
    ok(creditOnline(w2, g({ surrendered: true, surrenderMinutes: 30, surrenderRound: 20, ownRounds: 20, rounds: 60, opponents: ['m'] }), T).qut === QUT.online.loss, 'the rounds after the surrender do not count as absent');
  }
  ok(creditOnline(w, g({ humans: 1 }), T).qut === 0, 'a game without another person pays nothing');
  ok(creditOnline(w, g({ rounds: 3, minutes: 2, opponents: ['z'] }), T).blocker === 'short', 'a game ended at once pays nothing');
  ok(creditOnline(w, g({ ownRounds: 5, opponents: ['z'] }), T).blocker === 'absent', 'a game left to the computer pays nothing');
  ok(creditOnline(w, g({ opponents: ['x'] }), T).qut === 25 && creditOnline(w, g({ opponents: ['x'] }), T).qut === 25, 'the second and third game with the same rival still pay');
  ok(creditOnline(w, g({ opponents: ['x'] }), T).blocker === 'same-opponent', 'a fourth with the same rival the same day does not');
  for (const o of ['p', 'q', 'r', 's', 't', 'u']) creditOnline(w, g({ opponents: [o] }), T);
  ok(creditOnline(w, g({ opponents: ['v'] }), T).qut === 25, 'no daily cap: the tenth game of the day against a new rival pays');
  ok(creditOnline(w, g({ opponents: ['x'] }), T + DAY).qut === 25, 'the next day the same rival pays again');
  ok(w.lb!.pts > 0, 'games bring leaderboard points');
  const rows = standings([{ id: 'a', name: 'A', w: { qut: 0, xp: 0, levelPaid: 1, lb: { week: 5, pts: 9, games: 3, wins: 3 } } }, { id: 'b', name: 'B', w: { qut: 0, xp: 0, levelPaid: 1, lb: { week: 5, pts: 12, games: 6, wins: 3 } } }, { id: 'c', name: 'C', w: { qut: 0, xp: 0, levelPaid: 1, lbPrev: { week: 5, pts: 9, games: 4, wins: 3 } } }], 5);
  ok(rows.map((r) => r.id).join() === 'b,a,c', 'standings: points, then wins, then fewer games');
  ok(leaderboardPrize(1, 1) === 1000 && leaderboardPrize(2, 1) === 750 && leaderboardPrize(3, 1) === 600 && leaderboardPrize(10, 1) === 300 && leaderboardPrize(11, 1) === 150 && leaderboardPrize(100, 1) === 150, 'prizes by place: 1000 / 750 / 600 / 300 / 150');
  ok(leaderboardPrize(101, 1) === 50 && leaderboardPrize(1000, 1) === 50, 'places 101–1000: 50 Qut');
  ok(leaderboardPrize(1001, 3) === 20 && leaderboardPrize(1001, 2) === 0, 'past the places: 20 Qut for three games');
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
  ok(QUT.packs.map((x) => x.id).join() === 'qut_500,qut_1200,qut_3000,qut_7000,qut_15000,qut_40000', 'the six Qut packs');
  ok(QUT.packs.every((x, i) => i === 0 || x.qut / x.usd >= 0.99 * QUT.packs[i - 1].qut / QUT.packs[i - 1].usd), 'a bigger pack never gives less Qut per dollar (within 1%)');
  const p = parseQutPack('qut_7000')!;
  creditPack(w, p, T);
  ok(w.qut === 7000 && p.usd === 9.99, 'a pack credits its Qut');
  refundPack(w, p, T);
  ok(w.qut === 0, 'a refunded pack leaves the balance');
  ok(!parseQutPack('qut_7'), 'an unknown pack is refused');
}

// --- promo codes as typed
{
  ok(normPromo(' tengri1000 ') === 'TENGRI1000', 'a promo code: trimmed, capitals');
  ok(normPromo('TENGRİ1000') === 'TENGRI1000' && normPromo('tengrı1000') === 'TENGRI1000', 'a Turkish keyboard: İ and ı read as I');
  ok(normPromo('TENGRİ1000'.toLowerCase()) === 'TENGRI1000', 'a lower-cased İ (i with a dot mark) reads as I');
  ok(normPromo('TENGRİ 1000') === null && normPromo('ab') === null, 'a code with a space or too short is not a code');
}

if (fails) { console.error(`${fails} wallet checks failed`); process.exit(1); }
console.log('WALLET_OK');
