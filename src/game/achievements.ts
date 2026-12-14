// Achievements (nailiyyətlər): the definitions live in shared/achievements.json (scripts/make-achievements.py).
// This file counts what a game gave each player and decides which achievements are reached.
// godot/engine/achievements.gd is the same code line for line; scripts/conformance.ts and
// tests/conformance.gd check that both give the very same numbers.
//
// Nothing here changes a game: achievements only give cosmetic rewards (medals, badges, titles, frames).
// The server is the only one that grants them (server/achievements.ts): it counts online games itself and
// replays offline games from their orders, so a client can never just claim one.
import achJson from '../../shared/achievements.json';
import { BASE_UNITS, CIVS } from './civs';
import { MAP_SIZES } from './mapgen';
import { armyCount, isNaval, score } from './rules';
import type { GameState, Unit } from './types';
import units from '../../shared/units.json';

export type Lang = 'az' | 'en' | 'tr' | 'ru';
export type Text = Record<Lang, string>;
export type Agg = 'sum' | 'max' | 'set' | 'meta';
export interface AchStat { id: string; src: string; agg: Agg; one: Text | null; many: Text | null }
export interface Achievement {
  id: string;
  cat: string;
  stat: string;
  target: number;
  rarity: string;
  name: Text;
  rewards: string[];
  hidden?: boolean;
}
export interface AchData {
  version: number;
  rarities: { id: string; color: string; name: Text }[];
  categories: { id: string; icon: string; name: Text }[];
  stats: AchStat[];
  achievements: Achievement[];
  frames: { id: string; rarity: string; name: Text }[];
}

export const ACH = achJson as unknown as AchData;
export const ACH_BY_ID: Record<string, Achievement> = Object.fromEntries(ACH.achievements.map((a) => [a.id, a]));
export const STAT_BY_ID: Record<string, AchStat> = Object.fromEntries(ACH.stats.map((s) => [s.id, s]));

/** What one game gave one player: numbers for counted stats, a string for "set" stats ('' = nothing) */
export type GameSummary = Record<string, number | string>;
/** An account's progress: a number per sum/max stat, a sorted list per set stat */
export type Progress = Record<string, number | string[]>;

/** Counts kept while a game is played (per player id); the rest is read from the final state */
export type Counts = Record<string, number>;
export type Tracker = Record<string, Counts>;

/** Event-based counters (all start at 0) */
export const COUNTERS = [
  'attacks', 'kingsSlain', 'heroesSlain', 'navalKills', 'pvpKills',
  'capturesPlayer', 'villagesTaken', 'capitalsTaken', 'wallsStormed', 'pvpCaptures', 'citiesLost', 'capitalLost',
  'eliminations', 'commanders', 'kingReturns', 'rebellions', 'villagers',
  'b_farm', 'b_goldmine', 'b_market', 'b_road', 'b_barracks', 'b_port', 'b_walls', 'producers', 'upgrades',
  'research', 'peaces', 'alliances', 'deals', 'gifts', 'tributes',
  'embarks', 'landings', 'shipUpgrades', 'raids', 'razed',
  'peakTiles', 'peakArmy', 'peakGold', 'peakScore', 'cityLevel', 'roundsAlive',
];
const PRODUCERS = ['hunter', 'gatherer', 'lumber', 'quarry', 'fishery'];
const BUILD_COUNTERS = ['farm', 'goldmine', 'market', 'road', 'barracks', 'port', 'walls'];
const CAVALRY = units.cavalry as string[];

export function newTracker(): Tracker {
  return {};
}

function counts(tr: Tracker, pid: string): Counts {
  if (!tr[pid]) {
    const c: Counts = {};
    for (const k of COUNTERS) c[k] = 0;
    tr[pid] = c;
  }
  return tr[pid];
}

function add(tr: Tracker, pid: string | null | undefined, key: string, n = 1): void {
  if (!pid) return;
  const c = counts(tr, pid);
  c[key] += n;
}

function allUnits(s: GameState): Record<string, Unit> {
  const out: Record<string, Unit> = {};
  for (const id of Object.keys(s.units)) {
    const u = s.units[id];
    out[u.id] = u;
    for (const c of u.cargo ?? []) out[c.id] = c;
  }
  return out;
}

function isHuman(s: GameState, pid: string | null | undefined): boolean {
  if (!pid) return false;
  const p = s.players.find((x) => x.id === pid);
  return !!p && !p.isAI;
}

/** Count one resolved round: `before` = the state the round started from, `after` = the result (after.lastEvents) */
export function trackRound(tr: Tracker, before: GameState, after: GameState): void {
  const old = allUnits(before);
  for (const p of after.players) counts(tr, p.id);
  for (const e of after.lastEvents ?? []) {
    switch (e.kind) {
      case 'attack': {
        add(tr, e.playerId, 'attacks');
        const target = old[e.targetId];
        const attacker = old[e.unitId];
        if (e.killed && target) {
          if (target.type === 'king') add(tr, e.playerId, 'kingsSlain');
          if (target.type === 'commander') add(tr, e.playerId, 'heroesSlain');
          if (attacker && isNaval(attacker.type)) add(tr, e.playerId, 'navalKills');
          if (isHuman(after, target.owner)) add(tr, e.playerId, 'pvpKills');
        }
        if (e.attackerDied && attacker && target) {
          if (attacker.type === 'king') add(tr, target.owner, 'kingsSlain');
          if (attacker.type === 'commander') add(tr, target.owner, 'heroesSlain');
          if (isHuman(after, attacker.owner)) add(tr, target.owner, 'pvpKills');
        }
        break;
      }
      case 'capture': {
        const c = before.cities[e.cityId];
        if (!e.from) {
          add(tr, e.playerId, 'villagesTaken');
          break;
        }
        add(tr, e.playerId, 'capturesPlayer');
        add(tr, e.from, 'citiesLost');
        if (c && c.isCapital) {
          add(tr, e.playerId, 'capitalsTaken');
          add(tr, e.from, 'capitalLost');
        }
        if (c && c.walls) add(tr, e.playerId, 'wallsStormed');
        if (isHuman(after, e.from)) add(tr, e.playerId, 'pvpCaptures');
        break;
      }
      case 'eliminated':
        add(tr, e.by, 'eliminations');
        break;
      case 'commander':
        add(tr, e.playerId, 'commanders');
        break;
      case 'kingReturns':
        add(tr, e.playerId, 'kingReturns');
        break;
      case 'kingDied':
        add(tr, e.playerId, 'rebellions');
        break;
      case 'trainVillager':
        add(tr, e.playerId, 'villagers');
        break;
      case 'build':
        if (BUILD_COUNTERS.includes(e.building)) add(tr, e.playerId, 'b_' + e.building);
        if (PRODUCERS.includes(e.building)) add(tr, e.playerId, 'producers');
        break;
      case 'upgrade':
        add(tr, e.playerId, 'upgrades');
        break;
      case 'research':
        add(tr, e.playerId, 'research');
        break;
      case 'deal':
        if (e.accepted) {
          if (e.demand) add(tr, e.from, 'tributes');
          else {
            add(tr, e.playerId, 'deals');
            add(tr, e.from, 'deals');
            if (e.treaty === 'peace') {
              add(tr, e.playerId, 'peaces');
              add(tr, e.from, 'peaces');
            }
            if (e.treaty === 'alliance') {
              add(tr, e.playerId, 'alliances');
              add(tr, e.from, 'alliances');
            }
          }
        }
        break;
      case 'gift':
        add(tr, e.playerId, 'gifts');
        break;
      case 'embark':
        add(tr, e.playerId, 'embarks');
        break;
      case 'disembark':
        add(tr, e.playerId, 'landings');
        break;
      case 'upgradeShip':
        add(tr, e.playerId, 'shipUpgrades');
        break;
      case 'raid':
        add(tr, e.playerId, 'raids');
        if (e.destroyed) add(tr, e.playerId, 'razed');
        break;
      default:
        break;
    }
  }
  // what each living player holds now: the best of these counts
  const tiles: Record<string, number> = {};
  for (const t of after.tiles) if (t.owner) tiles[t.owner] = (tiles[t.owner] ?? 0) + 1;
  const level: Record<string, number> = {};
  for (const id of Object.keys(after.cities)) {
    const c = after.cities[id];
    if (c.owner && c.level > (level[c.owner] ?? 0)) level[c.owner] = c.level;
  }
  for (const p of after.players) {
    if (!p.alive) continue;
    const c = counts(tr, p.id);
    c.roundsAlive += 1;
    c.peakTiles = Math.max(c.peakTiles, tiles[p.id] ?? 0);
    c.peakArmy = Math.max(c.peakArmy, armyCount(after, p.id));
    c.peakGold = Math.max(c.peakGold, p.resources.gold);
    c.peakScore = Math.max(c.peakScore, score(after, p.id));
    c.cityLevel = Math.max(c.cityLevel, level[p.id] ?? 0);
  }
}

export interface SummaryContext {
  /** an online game (counts for the online achievements) */
  online: boolean;
  /** people (not the computer) who sat in the game */
  humans: number;
  /** the game was played to its end (a game left halfway counts its deeds, but not as played) */
  finished: boolean;
}

function wonBy(s: GameState, pid: string): boolean {
  return s.over && (s.winner === pid || (s.winners ?? []).includes(pid));
}

/**
 * What the game gave this player. `tr` may be null (a game recorded before achievements existed):
 * then only what the final state shows counts.
 */
export function gameSummary(tr: Tracker | null, s: GameState, pid: string, ctx: SummaryContext): GameSummary {
  const p = s.players.find((x) => x.id === pid);
  if (!p) return {};
  const c: Counts = tr && tr[pid] ? tr[pid] : {};
  const n = (k: string): number => c[k] ?? 0;
  const st = p.stats;
  const earned = st ? st.earned : { food: 0, wood: 0, stone: 0, gold: 0 };
  const spent = st ? st.spent : { food: 0, wood: 0, stone: 0, gold: 0 };
  const finished = ctx.finished;
  const won = finished && wonBy(s, pid);
  const civ = CIVS[p.civId];
  const turk = !!civ && civ.group === 'turk';
  const civId = civ ? p.civId : '';
  const diff = s.difficulty ?? 'normal';
  const mode = s.winMode ?? 'rounds';
  const myCities = Object.keys(s.cities).filter((id) => s.cities[id].owner === pid).length;
  let explored = 0;
  for (const v of p.explored ?? []) if (v) explored++;
  const exploredPct = p.explored && p.explored.length ? Math.floor((explored * 100) / p.explored.length) : 0;
  let ships = 0;
  let cavalry = 0;
  const byType = st ? st.trainedByType : {};
  for (const type of Object.keys(byType)) {
    const k = byType[type as keyof typeof byType] ?? 0;
    if (BASE_UNITS[type as Unit['type']]?.naval) ships += k;
    if (CAVALRY.includes(type)) cavalry += k;
  }
  let maxRivals = 0;
  for (const m of MAP_SIZES) if (m.size === s.width) maxRivals = m.maxRivals;
  const hard = diff === 'hard' || diff === 'khagan';
  const quick = mode === 'conquest' || mode === 'score';
  const b = (v: boolean): number => (v ? 1 : 0);
  // a final state without a tracker still knows these
  const peakTiles = Math.max(n('peakTiles'), s.tiles.filter((t) => t.owner === pid).length);
  let topLevel = 0;
  for (const id of Object.keys(s.cities)) if (s.cities[id].owner === pid && s.cities[id].level > topLevel) topLevel = s.cities[id].level;
  return {
    kills: st ? st.unitsKilled : 0,
    kingsSlain: n('kingsSlain'),
    heroesSlain: n('heroesSlain'),
    attacks: n('attacks'),
    captures: st ? st.citiesCaptured : 0,
    capturesPlayer: n('capturesPlayer'),
    peakCities: Math.max(st ? st.peakCities : 0, myCities),
    peakTiles,
    eliminations: n('eliminations'),
    played: b(finished),
    won: b(won),
    roundsAlive: n('roundsAlive'),
    commanders: n('commanders'),
    kingReturns: n('kingReturns'),
    peakScore: Math.max(n('peakScore'), p.alive ? score(s, pid) : 0),
    cityLevel: Math.max(n('cityLevel'), topLevel),
    villagers: n('villagers'),
    goldEarned: earned.gold,
    foodEarned: earned.food,
    woodEarned: earned.wood,
    stoneEarned: earned.stone,
    resEarned: earned.food + earned.wood + earned.stone + earned.gold,
    peakGold: Math.max(n('peakGold'), p.resources.gold),
    goldSpent: spent.gold,
    built: st ? st.buildingsBuilt : 0,
    b_farm: n('b_farm'),
    b_goldmine: n('b_goldmine'),
    b_market: n('b_market'),
    b_road: n('b_road'),
    b_barracks: n('b_barracks'),
    b_port: n('b_port'),
    b_walls: n('b_walls'),
    producers: n('producers'),
    upgrades: n('upgrades'),
    research: n('research'),
    techs: p.techs.length,
    trained: st ? st.unitsTrained : 0,
    peakArmy: Math.max(n('peakArmy'), p.alive ? armyCount(s, pid) : 0),
    cavalryTrained: cavalry,
    peaces: n('peaces'),
    alliances: n('alliances'),
    deals: n('deals'),
    gifts: n('gifts'),
    tributes: n('tributes'),
    met: (p.met ?? []).length,
    explored: exploredPct,
    villagesTaken: n('villagesTaken'),
    mapType: finished ? (s.mapType ?? 'pangea') : '',
    mapWon: won ? (s.mapType ?? 'pangea') : '',
    ships,
    embarks: n('embarks'),
    landings: n('landings'),
    navalKills: n('navalKills'),
    shipUpgrades: n('shipUpgrades'),
    capitalsTaken: n('capitalsTaken'),
    wallsStormed: n('wallsStormed'),
    raids: n('raids'),
    razed: n('razed'),
    wonFlawless: b(won && n('citiesLost') === 0 && !!tr),
    onlinePlayed: b(ctx.online && finished),
    onlineWon: b(ctx.online && won),
    pvpKills: n('pvpKills'),
    pvpCaptures: n('pvpCaptures'),
    onlineTeamWon: b(ctx.online && won && !!s.teamMode),
    onlineCrowd: b(ctx.online && finished && ctx.humans >= 4),
    onlineCrowdWon: b(ctx.online && won && ctx.humans >= 4),
    wonEasy: b(won && diff === 'easy'),
    wonNormal: b(won && diff === 'normal'),
    wonHard: b(won && diff === 'hard'),
    wonKhagan: b(won && diff === 'khagan'),
    wonConquest: b(won && mode === 'conquest'),
    wonScore: b(won && mode === 'score'),
    wonFast: b(won && quick && s.round <= 60),
    wonBig: b(won && s.width >= 26),
    wonCrowd: b(won && s.players.length >= 8),
    wonNoAlliance: b(won && s.diplomacyMode === 'noAlliance'),
    wonMaxRivals: b(won && maxRivals > 0 && s.players.length - 1 >= maxRivals),
    civ: finished ? civId : '',
    civWon: won ? civId : '',
    turkWon: b(won && turk),
    worldWon: b(won && !!civ && !turk),
    turkCivWon: won && turk ? civId : '',
    worldCivWon: won && !!civ && !turk ? civId : '',
    wonOneCity: b(won && hard && myCities === 1),
    wonNoKill: b(won && hard && !!st && st.unitsKilled === 0 && n('attacks') === 0 && !!tr),
    wonNoLoss: b(won && hard && !!st && st.unitsLost === 0),
    wonAfterRebellion: b(won && n('rebellions') > 0),
    wonKhaganConquest: b(won && diff === 'khagan' && mode === 'conquest'),
    wonKhaganMassive: b(won && diff === 'khagan' && s.width >= 32),
    wonLightning: b(won && quick && s.round <= 30),
    wonLastStand: b(won && n('capitalLost') > 0),
  };
}

/** Add one game to an account's progress (a new object; the old one is left as it was) */
export function applySummary(progress: Progress, sum: GameSummary): Progress {
  const out: Progress = {};
  for (const k of Object.keys(progress)) {
    const v = progress[k];
    out[k] = Array.isArray(v) ? v.slice() : v;
  }
  for (const stat of ACH.stats) {
    if (stat.agg === 'meta') continue;
    const v = sum[stat.src];
    if (v === undefined) continue;
    if (stat.agg === 'set') {
      const list = (Array.isArray(out[stat.id]) ? out[stat.id] : []) as string[];
      if (typeof v === 'string' && v !== '' && !list.includes(v)) {
        list.push(v);
        list.sort();
      }
      out[stat.id] = list;
    } else {
      const cur = typeof out[stat.id] === 'number' ? (out[stat.id] as number) : 0;
      const num = typeof v === 'number' ? v : 0;
      out[stat.id] = stat.agg === 'sum' ? cur + num : Math.max(cur, num);
    }
  }
  return out;
}

/** The value an achievement's stat has reached (a set stat: how many different ones) */
export function statValue(progress: Progress, statId: string, unlockedCount: number): number {
  const stat = STAT_BY_ID[statId];
  if (!stat) return 0;
  if (stat.agg === 'meta') return unlockedCount;
  const v = progress[statId];
  if (Array.isArray(v)) return v.length;
  return typeof v === 'number' ? v : 0;
}

/**
 * The achievements newly reached (ids, in file order). `unlocked` = ids already held.
 * Achievements that count other achievements are looked at again until nothing new comes.
 */
export function evaluate(progress: Progress, unlocked: string[]): string[] {
  const have: Record<string, boolean> = {};
  for (const id of unlocked) have[id] = true;
  let count = 0;
  for (const id of Object.keys(have)) if (ACH_BY_ID[id]) count++;
  const out: string[] = [];
  for (;;) {
    let more = false;
    for (const a of ACH.achievements) {
      if (have[a.id]) continue;
      if (statValue(progress, a.stat, count) >= a.target) {
        have[a.id] = true;
        out.push(a.id);
        count++;
        more = true;
      }
    }
    if (!more) break;
  }
  return out;
}

/** Cosmetics an account has earned: titles (platinum and up), badges (gold and up) and a frame per rarity */
export function cosmetics(unlocked: string[]): { titles: string[]; badges: string[]; frames: string[] } {
  const titles: string[] = [];
  const badges: string[] = [];
  const rarities: Record<string, boolean> = {};
  for (const a of ACH.achievements) {
    if (!unlocked.includes(a.id)) continue;
    rarities[a.rarity] = true;
    if (a.rewards.includes('title')) titles.push(a.id);
    if (a.rewards.includes('badge')) badges.push(a.id);
  }
  return { titles, badges, frames: ACH.frames.filter((f) => rarities[f.rarity]).map((f) => f.id) };
}
