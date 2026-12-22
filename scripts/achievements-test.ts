// Achievements: the definitions, the counting, the unlock rules and the server's checks.
//   npx tsx scripts/achievements-test.ts   (bun scripts/achievements-test.ts works too)
// (The two engines are compared by scripts/conformance.ts + godot/tests/conformance.gd; the server's
// HTTP side by server/smoke.ts.)
import crypto from 'node:crypto';

import { planAI } from '../src/game/ai';
import {
  ACH,
  ACH_BY_ID,
  applySummary,
  cosmetics,
  evaluate,
  gameSummary,
  newTracker,
  statValue,
  trackRound,
  type Progress,
  type Tracker,
} from '../src/game/achievements';
import { CIV_LIST } from '../src/game/civs';
import { newGame, type NewGameOptions } from '../src/game/mapgen';
import { resolveRound } from '../src/game/turn';
import type { GameState, Order } from '../src/game/types';
import { checkRecord, creditGame, creditPartial, ensureAch, offlineSummary, profileStats, recordKey, replayRecord, setProfile, snapshot } from '../server/achievements';

let failed = 0;
let passed = 0;
function ok(cond: unknown, what: string) {
  if (cond) passed++;
  else {
    failed++;
    console.log('FAIL', what);
  }
}

const LANGS = ['az', 'en', 'tr', 'ru'] as const;
// the Godot game's other languages (godot/scripts/app.gd LANGS): their texts live in the same file
const MORE_LANGS = ['es', 'pt', 'de', 'fr', 'id', 'zh', 'ja', 'ko'];
const any = (t: object) => t as Record<string, string>;
const canon = (v: unknown): string => JSON.stringify(v, (_k, x) => (x && typeof x === 'object' && !Array.isArray(x) ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, x[k]])) : x));
const hash = (v: unknown) => crypto.createHash('sha256').update(canon(v)).digest('hex');

// ---------- definitions ----------
{
  const all = ACH.achievements;
  ok(all.length >= 250, `at least 250 achievements (${all.length})`);
  ok(ACH.categories.length === 15, '15 categories');
  ok(ACH.rarities.map((r) => r.id).join() === 'bronze,silver,gold,platinum,legendary', 'five rarities in order');
  ok(new Set(all.map((a) => a.id)).size === all.length, 'ids unique');
  for (const c of ACH.categories) ok(all.some((a) => a.cat === c.id), `category ${c.id} has achievements`);
  ok(all.some((a) => a.hidden), 'hidden achievements exist');
  const statIds = new Set(ACH.stats.map((s) => s.id));
  const rarityIds = ACH.rarities.map((r) => r.id);
  for (const a of all) {
    ok(statIds.has(a.stat), `${a.id}: stat exists`);
    ok(ACH.categories.some((c) => c.id === a.cat), `${a.id}: category exists`);
    ok(rarityIds.includes(a.rarity), `${a.id}: rarity exists`);
    ok(a.id === `${a.stat}_${a.target}`, `${a.id}: id is stat_target`);
    ok(Number.isInteger(a.target) && a.target >= 1, `${a.id}: target is a whole number`);
    // only cosmetic rewards: never gold, resources, soldiers, research or land
    ok(a.rewards.every((r) => ['medal', 'badge', 'title'].includes(r)), `${a.id}: cosmetic rewards only`);
    ok(Object.keys(a).every((k) => ['id', 'cat', 'stat', 'target', 'rarity', 'name', 'rewards', 'hidden'].includes(k)), `${a.id}: no other fields`);
    const st = ACH.stats.find((s) => s.id === a.stat)!;
    ok(a.target === 1 ? !!(st.one || st.many) : !!st.many, `${a.id}: has a description template`);
  }
  // tiers of one stat: targets go up and rarity never goes down
  for (const s of ACH.stats) {
    const chain = all.filter((a) => a.stat === s.id);
    for (let i = 1; i < chain.length; i++) {
      ok(chain[i].target > chain[i - 1].target, `${s.id}: targets rise`);
      ok(rarityIds.indexOf(chain[i].rarity) >= rarityIds.indexOf(chain[i - 1].rarity), `${s.id}: rarity never falls`);
    }
  }
  // texts: every language, no mixing (en = plain Latin, ru = Cyrillic, az/tr = Latin, no Cyrillic)
  const texts: { where: string; t: Record<string, string> }[] = [
    ...all.map((a) => ({ where: a.id, t: a.name })),
    ...ACH.categories.map((c) => ({ where: 'cat ' + c.id, t: c.name })),
    ...ACH.rarities.map((r) => ({ where: 'rarity ' + r.id, t: r.name })),
    ...ACH.frames.map((f) => ({ where: 'frame ' + f.id, t: f.name })),
    ...ACH.stats.flatMap((s) => [s.one, s.many].filter(Boolean).map((t) => ({ where: 'stat ' + s.id, t: t! }))),
  ];
  for (const { where, t } of texts) {
    for (const l of LANGS) ok(typeof t[l] === 'string' && t[l].trim() !== '', `${where}: ${l} text`);
    ok(!/[Ѐ-ӿ]/.test(t.az + t.tr + t.en), `${where}: no Cyrillic in az/tr/en`);
    ok(/[Ѐ-ӿ]/.test(t.ru), `${where}: ru is Cyrillic`);
    ok(/^[\x20-\x7E]+$/.test(t.en), `${where}: en is plain Latin`);
    ok(!/ə/i.test(t.tr), `${where}: no ə in Turkish`);
    for (const l of MORE_LANGS) {
      const v = any(t)[l];
      ok(typeof v === 'string' && v.trim() !== '', `${where}: ${l} text`);
      ok(!/[Ѐ-ӿəƏ]/.test(v ?? ''), `${where}: no Cyrillic or ə in ${l}`);
    }
  }
  for (const s of ACH.stats) if (s.many) for (const l of LANGS) ok(s.many[l].includes('{n}'), `${s.id}: ${l} template has {n}`);
  for (const l of LANGS) ok(new Set(all.map((a) => a.name[l])).size === all.length, `names unique in ${l}`);
  for (const l of MORE_LANGS) {
    for (const s of ACH.stats) if (s.many) ok(any(s.many)[l]?.includes('{n}'), `${s.id}: ${l} template has {n}`);
    ok(new Set(all.map((a) => any(a.name)[l])).size === all.length, `names unique in ${l}`);
  }
  ok(ACH.frames.length === ACH.rarities.length, 'a frame per rarity');
}

// ---------- counting real games ----------
function play(opts: NewGameOptions, rounds: number, person?: (s: GameState, pid: string) => Order[]) {
  let s = newGame(opts);
  const tr: Tracker = newTracker();
  const mine: Order[][] = [];
  for (let r = 0; r < rounds && !s.over; r++) {
    const all: Record<string, Order[]> = {};
    for (const p of s.players) {
      if (!p.alive) continue;
      all[p.id] = p.isAI ? planAI(s, p.id) : (person ?? planAI)(s, p.id);
    }
    const human = s.players.find((p) => !p.isAI);
    if (human) mine.push(all[human.id] ?? []);
    const before = s;
    const beforeHash = hash(before);
    s = resolveRound(s, all);
    trackRound(tr, before, s);
    ok(hash(before) === beforeHash, 'counting does not change the game');
  }
  return { s, tr, mine };
}

const civs = CIV_LIST.map((c) => c.id);
const baseOpts = (seed: number, n: number, human: boolean): NewGameOptions => ({
  seed,
  size: 12,
  mapType: 'pangea',
  winMode: 'score',
  scoreLimit: 3000,
  difficulty: 'easy',
  players: Array.from({ length: n }, (_, i) => ({ civId: civs[(seed + i * 7) % civs.length], isAI: !(human && i === 0), ruler: 0 })),
});

{
  const { s, tr } = play(baseOpts(11, 3, false), 200);
  ok(s.over, 'an AI game ends');
  for (const p of s.players) {
    const sum = gameSummary(tr, s, p.id, { online: false, humans: 0, finished: true });
    for (const [k, v] of Object.entries(sum)) ok(typeof v === 'string' || (Number.isInteger(v) && v >= 0), `summary ${k} is a count`);
    const winner = s.winner === p.id || (s.winners ?? []).includes(p.id);
    ok(sum.won === (winner ? 1 : 0), `${p.id}: won only for the winner`);
    ok(sum.played === 1, 'finished game counts as played');
    ok(sum.onlinePlayed === 0, 'offline game is not online');
    ok(sum.kills === p.stats!.unitsKilled, 'kills = battles won');
    ok(sum.civ === p.civId, 'civ recorded');
    const unfinished = gameSummary(tr, s, p.id, { online: false, humans: 0, finished: false });
    ok(unfinished.played === 0 && unfinished.won === 0 && unfinished.civ === '', 'an unfinished game is not played or won');
    ok(unfinished.kills === sum.kills, 'an unfinished game keeps its deeds');
  }
  const ts = Object.values(tr);
  ok(ts.some((c) => c.attacks > 0) && ts.some((c) => c.research > 0) && ts.some((c) => c.roundsAlive > 0), 'events are counted');
  // no tracker (a game from before achievements): only the final state counts, the rest is 0
  const bare = gameSummary(null, s, 'p0', { online: true, humans: 2, finished: true });
  ok(bare.attacks === 0 && bare.onlinePlayed === 1 && bare.kills === s.players[0].stats!.unitsKilled, 'summary without a tracker');
}

// ---------- progress and unlocks ----------
{
  let pr: Progress = {};
  pr = applySummary(pr, { kills: 3, killsBest: 0, peakCities: 4, civ: 'ottoman', mapType: 'pangea' } as never);
  pr = applySummary(pr, { kills: 2, peakCities: 2, civ: 'ottoman', mapType: 'lakes' } as never);
  ok(pr.kills === 5, 'sum adds');
  ok(pr.killsBest === 3, 'max keeps the best game');
  ok(pr.peakCities === 4, 'max of a max stat');
  ok(canon(pr.civsPlayed) === canon(['ottoman']), 'set keeps different values once');
  ok(canon(pr.mapsPlayed) === canon(['lakes', 'pangea']), 'set is sorted');
  const before = canon(pr);
  applySummary(pr, { kills: 100 });
  ok(canon(pr) === before, 'applySummary leaves the old progress as it was');

  const first = evaluate({ kills: 4 }, []);
  ok(first.includes('kills_1') && !first.includes('kills_5'), 'unlocks at the target, not before');
  ok(evaluate({ kills: 5 }, ['kills_1']).join() === 'kills_5', 'already held is not unlocked again');
  ok(evaluate({ kills: 5 }, ['kills_1', 'kills_5']).length === 0, 'nothing twice');
  // the achievements that count achievements: reaching 100 unlocks unlocked_100 in the same pass
  const big: Progress = {};
  for (const st of ACH.stats) if (st.agg === 'sum' || st.agg === 'max') big[st.id] = 1e9;
  const many = evaluate(big, []);
  ok(many.includes('unlocked_100') && many.includes('unlocked_175'), 'meta achievements follow');
  ok(statValue({}, 'unlocked', 7) === 7, 'meta value = unlocked count');
  ok(new Set(many).size === many.length, 'each once');
  const hiddenOne = ACH.achievements.find((a) => a.hidden)!;
  ok(evaluate({ [hiddenOne.stat]: hiddenOne.target }, []).includes(hiddenOne.id), 'a hidden achievement unlocks like the others');
  // per category: every achievement belongs to exactly one category
  ok(ACH.categories.reduce((n, c) => n + ACH.achievements.filter((a) => a.cat === c.id).length, 0) === ACH.achievements.length, 'categories cover all');
  const cos = cosmetics(['kills_1', 'kills_100', 'kills_500']);
  ok(cos.badges.join() === 'kills_100,kills_500' && cos.titles.join() === 'kills_500', 'badges from gold, titles from platinum');
  ok(cos.frames.join() === 'bronze,gold,platinum', 'frames by rarity');
}

// ---------- the server's account rules ----------
{
  const u: { ach?: ReturnType<typeof ensureAch> } = {};
  const a = ensureAch(u);
  const r1 = creditGame(a, 'online:g1', { kills: 6, played: 1 }, 1000);
  ok(r1.credited && r1.fresh.includes('kills_5') && r1.fresh.includes('played_1'), 'a game is credited');
  const r2 = creditGame(a, 'online:g1', { kills: 6, played: 1 }, 2000);
  ok(!r2.credited && r2.fresh.length === 0 && a.progress.kills === 6, 'the same game counts once');
  ok(a.unlocked.kills_5 === 1000, 'unlock time is kept');
  const part = creditPartial(a, 'online:g2', { kills: 20 }, 3000);
  ok(part.includes('kills_25') && a.progress.kills === 6, 'mid-game: unlocks, progress waits for the end');
  ok(creditPartial(a, 'online:g1', { kills: 500 }, 4000).length === 0, 'a credited game gives nothing mid-game');
  creditGame(a, 'online:g2', { kills: 20 }, 5000);
  ok(a.unlocked.kills_25 === 3000 && a.progress.kills === 26, 'end of game: counted, unlock not repeated');
  ok(setProfile(a, { title: 'kills_500' }) !== null, 'a locked title is refused');
  ok(setProfile(a, { frame: 'legendary' }) !== null, 'a locked frame is refused');
  ok(setProfile(a, { frame: 'bronze' }) === null && a.profile?.frame === 'bronze', 'an earned frame is set');
  ok(setProfile(a, { frame: '' }) === null && !a.profile?.frame, 'a frame is taken off');
  const snap = snapshot(a);
  ok(Object.keys(snap.unlocked).length === Object.keys(a.unlocked).length && snap.games === 2, 'snapshot');
}

// ---------- profile numbers: every online game this account sat in + its verified offline games ----------
{
  const me = 'u1';
  const seat = (id: string) => ({ userId: id });
  const mine = [
    { status: 'over', seats: [seat('x'), seat(me)], state: { winner: 'p1' } },
    { status: 'over', seats: [seat(me), seat('x')], state: { winner: 'p1' } },
    { status: 'over', seats: [seat(me), seat('y')], state: { winner: null, winners: ['p0', 'p1'] } },
    { status: 'playing', seats: [seat(me)], state: {} },
    { status: 'lobby', seats: [seat(me)], state: null },
    { status: 'over', seats: [seat('x')], state: { winner: 'p0' } },
  ];
  const none = profileStats(mine, me, undefined);
  ok(none.played === 3 && none.won === 2 && none.playing === 1, 'profile: online games counted, others ignored');
  const a = ensureAch({});
  a.progress = { played: 7, won: 4, onlinePlayed: 3, onlineWon: 2 };
  const both = profileStats(mine, me, a);
  ok(both.played === 7 && both.won === 4 && both.playing === 1, 'profile: verified offline games added once');
  a.progress = { played: 1, won: 0, onlinePlayed: 3, onlineWon: 2 };
  const odd = profileStats(mine, me, a);
  ok(odd.played === 3 && odd.won === 2, 'profile: never below the online games');
}

// ---------- offline records: checked, then replayed exactly ----------
async function offlineChecks() {
  const owns = (civ: string, level: number) => level === 1 || civ === 'ottoman';
  const opts = { ...baseOpts(5, 2, true), players: [{ civId: 'ottoman', isAI: false, ruler: 2, name: 'Sən' }, { civId: 'china', isAI: true, ruler: 1 }] } as NewGameOptions;
  const live = play(opts, 200);
  const rec = { opts: { ...opts, maxRounds: 5, teamMode: true, pick: 3 }, orders: live.mine };
  const c = checkRecord(rec, owns);
  ok(!('error' in c), 'a good record passes: ' + ('error' in c ? c.error : ''));
  if (!('error' in c)) {
    ok(c.pid === 'p0', 'the person\'s seat');
    const o = c.rec.opts as unknown as Record<string, unknown>;
    ok(o.maxRounds === undefined && o.teamMode === undefined && o.pick === undefined, 'unknown settings are dropped');
    const again = checkRecord(rec, owns);
    ok(!('error' in again) && recordKey(c.rec) === recordKey(again.rec), 'the key is stable');
    const r = await replayRecord(c.rec, c.pid);
    ok(hash(r.state) === hash(live.s), 'the replay ends exactly like the game played');
    ok(canon(offlineSummary(r, 'p0')) === canon(gameSummary(live.tr, live.s, 'p0', { online: false, humans: 1, finished: live.s.over })), 'the replay counts the same');
    ok(r.finished === live.s.over, 'finished as played');
  }
  const bad = (what: string, mut: (x: { opts: Record<string, unknown>; orders: unknown }) => void, err: string) => {
    const x = JSON.parse(JSON.stringify({ opts, orders: live.mine }));
    mut(x);
    const res = checkRecord(x, owns);
    ok('error' in res && res.error === err, `${what} → ${err} (${'error' in res ? res.error : 'passed'})`);
  };
  bad('two people', (x) => ((x.opts.players as { isAI: boolean }[])[1].isAI = false), 'one person only');
  bad('no person', (x) => ((x.opts.players as { isAI: boolean }[])[0].isAI = true), 'no person');
  bad('ruler not owned', (x) => ((x.opts.players as { civId: string }[])[0].civId = 'rome'), 'ruler not owned');
  bad('same civ twice', (x) => ((x.opts.players as { civId: string }[])[1].civId = 'ottoman'), 'bad civ');
  bad('unknown civ', (x) => ((x.opts.players as { civId: string }[])[1].civId = 'atlantis'), 'bad civ');
  bad('odd map size', (x) => (x.opts.size = 13), 'bad size');
  bad('too many rivals', (x) => (x.opts.players = [...(x.opts.players as object[]), ...civs.slice(10, 14).map((civId) => ({ civId, isAI: true }))]), 'bad players');
  bad('30-round mode', (x) => (x.opts.winMode = 'rounds'), 'bad win mode');
  bad('odd score limit', (x) => (x.opts.scoreLimit = 7), 'bad score limit');
  bad('odd difficulty', (x) => (x.opts.difficulty = 'god'), 'bad difficulty');
  bad('no seed', (x) => delete x.opts.seed, 'bad seed');
  bad('too many rounds', (x) => (x.orders = Array.from({ length: 201 }, () => [])), 'bad rounds');
  bad('no rounds', (x) => (x.orders = []), 'bad rounds');
  bad('junk order', (x) => ((x.orders as unknown[][])[0] = [42]), 'bad order');
  // a made-up claim: orders that the rules refuse change nothing
  const cheat = checkRecord({ opts, orders: [[{ kind: 'research', techId: 'gunpowder' }, { kind: 'capture', unitId: 'u999' }]] }, owns);
  if (!('error' in cheat)) {
    const r = await replayRecord(cheat.rec, cheat.pid);
    const sum = offlineSummary(r, 'p0');
    ok(sum.research === 0 && sum.captures === 0 && sum.won === 0 && sum.played === 0, 'impossible orders give nothing');
  }
}

offlineChecks().then(
  () => {
    console.log(failed ? `${failed} FAILED, ${passed} passed` : `all achievement checks ok (${passed}), ${ACH.achievements.length} achievements in ${ACH.categories.length} categories`);
    process.exit(failed ? 1 : 0);
  },
  (e) => {
    console.error('FAIL', e);
    process.exit(1);
  },
);
