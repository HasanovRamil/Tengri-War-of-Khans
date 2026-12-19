import { startingTechs } from './techs';
import { RULERS, validRuler } from './rulers';
import { setRelation } from './diplomacy';
import { CIVS } from './civs';
import { drawTurnOrder, ensureTurnOrder, seededPick, type LotPick } from './order';
import { claimTerritory, dist, hyp, rand, shuffle, tileAt, updateExplored } from './rules';
import type { CivId, Difficulty, DiplomacyMode, GameState, MapType, Player, Tile, WinMode } from './types';
import game from '../../shared/game.json';
import roster from '../../shared/roster.json';

type RosterEntry = { id: string; civId: string; name: string; legacy: string | null; unitType?: string };
const ROSTER_BY_ID = new Map(((roster as unknown as { rulers: RosterEntry[] }).rulers).map((r) => [r.id, r]));

/** A roster ruler that leads this civ, or none; its old id ("ottoman:3") gives the ruler level */
function rosterLead(civId: string, rulerId: unknown): { id: string; name: string; ruler?: number } | undefined {
  const r = typeof rulerId === 'string' ? ROSTER_BY_ID.get(rulerId) : undefined;
  if (!r || r.civId !== civId || !r.unitType) return undefined;
  const lvl = r.legacy ? Number(r.legacy.split(':')[1]) - 1 : undefined;
  return { id: r.id, name: r.name, ruler: validRuler(lvl) };
}

export interface MapSize {
  id: string;
  name: string;
  size: number;
  maxRivals: number;
  defaultRivals: number;
}

/** Five map sizes (side × side tiles) */
export const MAP_SIZES = game.mapSizes as MapSize[];

/** Polytopia-like map types: from almost all land to almost all water */
export const MAP_TYPES = game.mapTypes as { id: MapType; name: string; text: string }[];

/** How a game is won */
export const WIN_MODES = game.winModes as { id: WinMode; name: string; text: string }[];
export const SCORE_LIMITS = game.scoreLimits;

/**
 * Computer rivals' strength. The computer never cheats with what it sees;
 * it gets more (or less) income and plays more (or less) boldly.
 */
export const DIFFICULTIES = game.difficulties as { id: Difficulty; name: string; text: string; income: number; start: { food: number; wood: number; stone: number; gold: number } }[];
export const difficultyOf = (s: Pick<GameState, 'difficulty'>) => DIFFICULTIES.find((d) => d.id === (s.difficulty ?? 'normal')) ?? DIFFICULTIES[1];
export const DEFAULT_SCORE_LIMIT = game.defaultScoreLimit;
/** Safety net so a game can't go on forever */
export const MAX_ROUNDS_OPEN = game.maxRoundsOpen;

export interface NewGameOptions {
  seed?: number;
  size?: number;
  maxRounds?: number;
  mapType?: MapType;
  winMode?: WinMode;
  scoreLimit?: number;
  difficulty?: Difficulty;
  players: { civId: CivId; isAI: boolean; name?: string; team?: number; ruler?: number; rulerId?: string }[];
  /** online team mode: players with the same team start (and stay) allied */
  teamMode?: boolean;
  /** simple (default) / alliance / noAlliance — see DiplomacyMode */
  diplomacyMode?: DiplomacyMode;
  /** random whole number 0…n-1 for drawing the turn order. The online server passes its own; missing = from the seed */
  pick?: LotPick;
}

const sq = (v: number) => v * v;

/** true = land. Every map type has its own recipe. */
function landMask(s: GameState, size: number, type: MapType, players: number): boolean[] {
  const cx = (size - 1) / 2;
  const n = size * size;
  const edge = (x: number, y: number) => dist(x, y, cx, cx) / (size / 2);
  const smooth = (land: boolean[], passes: number, need = 5) => {
    for (let pass = 0; pass < passes; pass++) {
      const next: boolean[] = [];
      for (let y = 0; y < size; y++)
        for (let x = 0; x < size; x++) {
          let c = 0;
          for (let dy = -1; dy <= 1; dy++)
            for (let dx = -1; dx <= 1; dx++) {
              const xx = x + dx;
              const yy = y + dy;
              if (xx >= 0 && yy >= 0 && xx < size && yy < size && land[yy * size + xx]) c++;
            }
          next.push(c >= need);
        }
      land = next;
    }
    return land;
  };
  /** islands around random centres; `gap` keeps a strait between neighbouring islands */
  const blobs = (count: number, radius: number, jitter: number, gap: number) => {
    const centres: [number, number, number][] = [];
    for (let tries = 0; centres.length < count && tries < count * 40; tries++) {
      const x = 1 + rand(s) * (size - 3);
      const y = 1 + rand(s) * (size - 3);
      if (centres.some(([ox, oy]) => dist(ox, oy, x, y) < radius * 1.6)) continue;
      centres.push([x, y, radius * (0.7 + rand(s) * 0.6)]);
    }
    const land: boolean[] = [];
    for (let y = 0; y < size; y++)
      for (let x = 0; x < size; x++) {
        const ds = centres.map(([ox, oy, r]) => hyp(ox - x, oy - y) - r).sort((a, b) => a - b);
        const near = ds[0] ?? 99;
        const second = ds[1] ?? 99;
        const noise = (rand(s) - 0.5) * jitter;
        const strait = gap > 0 && second - near < gap && near > -1;
        land.push(near + noise < 0 && !strait);
      }
    return land;
  };

  if (type === 'drylands') {
    const land = Array.from({ length: n }, (_, i) => rand(s) > 0.08 + sq(sq(edge(i % size, Math.floor(i / size)))) * 0.5);
    return smooth(land, 2, 4);
  }
  if (type === 'lakes') {
    let land = Array.from({ length: n }, (_, i) => rand(s) > 0.12 + sq(sq(edge(i % size, Math.floor(i / size)))) * 0.45);
    land = smooth(land, 2, 4);
    const lakes = Math.max(2, Math.round(n / 55));
    for (let k = 0; k < lakes; k++) {
      const lx = Math.floor(rand(s) * size);
      const ly = Math.floor(rand(s) * size);
      const r = 0.8 + rand(s) * 1.4;
      for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) if (hyp(x - lx, y - ly) <= r) land[y * size + x] = false;
    }
    return land;
  }
  if (type === 'continents') {
    const count = Math.min(5, Math.max(2, Math.ceil(players / 2)));
    return smooth(blobs(count, size / (count >= 4 ? 4.2 : 3.4), 1.6, 1.6), 1, 4);
  }
  if (type === 'archipelago') return smooth(blobs(Math.round(n / 22), 2.2, 1.2, 1.3), 1, 4);
  if (type === 'waterWorld') return blobs(Math.round(n / 34), 1.1, 0.6, 1);
  // pangea: one big land mass
  let land: boolean[] = [];
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) land.push(rand(s) > 0.25 + sq(edge(x, y)) * 0.55);
  return smooth(land, 3);
}

export function newGame(opts: NewGameOptions): GameState {
  const size = opts.size ?? 14;
  const seed = opts.seed ?? Math.floor(Math.random() * 1e9);
  // 'simple' is the default and is not stored (older saves have no mode)
  const mode: DiplomacyMode | undefined = opts.diplomacyMode === 'alliance' || opts.diplomacyMode === 'noAlliance' ? opts.diplomacyMode : undefined;
  const s: GameState = {
    seed,
    rngState: seed,
    width: size,
    height: size,
    tiles: [],
    cities: {},
    units: {},
    players: [],
    round: 1,
    maxRounds: opts.maxRounds ?? (opts.winMode === 'rounds' ? 30 : MAX_ROUNDS_OPEN),
    nextId: 1,
    over: false,
    lastEvents: [],
    winMode: opts.winMode ?? 'score',
    scoreLimit: opts.scoreLimit ?? DEFAULT_SCORE_LIMIT,
    mapType: opts.mapType ?? 'pangea',
    difficulty: opts.difficulty ?? 'normal',
    diplomacy: { relations: {}, since: {}, offers: [] },
  };

  // --- terrain: land mask by map type ---
  const cx = (size - 1) / 2;
  const land = landMask(s, size, s.mapType!, opts.players.length);
  // every ruler gets a home island: pick capital spots now and raise land around them
  const capitalSpots = pickSpots(size, opts.players.length, (i) => land[i]);
  // 1.5 = the capital and all 8 neighbours (the whole 3×3 territory) are land on every map type,
  // so a palace never stands half in the sea
  const homeR = 1.5;
  for (const [sx, sy] of capitalSpots)
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) if (hyp(x - sx, y - sy) <= homeR) land[y * size + x] = true;
  if (s.mapType === 'continents' || s.mapType === 'pangea') sprinkleIslets(s, size, land);

  for (let y = 0; y < size; y++)
    for (let x = 0; x < size; x++) {
      const isLandTile = land[y * size + x];
      const r = rand(s);
      const t: Tile = { x, y, terrain: 'field' };
      if (!isLandTile) {
        t.terrain = 'water';
      } else if (r < 0.3) t.terrain = 'forest';
      else if (r < 0.42) t.terrain = 'mountain';
      s.tiles.push(t);
    }
  // deep ocean = water far from land
  for (const t of s.tiles) {
    if (t.terrain !== 'water') continue;
    let near = false;
    for (let dy = -2; dy <= 2; dy++)
      for (let dx = -2; dx <= 2; dx++) {
        const n = tileAt(s, t.x + dx, t.y + dy);
        if (n && n.terrain !== 'water' && n.terrain !== 'ocean') near = true;
      }
    if (!near) t.terrain = 'ocean';
  }
  // fish live right at the coast; pearl beds lie in open water away from land
  for (const t of s.tiles) {
    if (t.terrain !== 'water' && t.terrain !== 'ocean') continue;
    const coast = [-1, 0, 1].some((dy) => [-1, 0, 1].some((dx) => { const n = tileAt(s, t.x + dx, t.y + dy); return !!n && n.terrain !== 'water' && n.terrain !== 'ocean'; }));
    if (coast) {
      if (rand(s) < 0.3) t.resource = 'fish';
    } else if (rand(s) < 0.07) t.resource = 'pearl';
  }
  for (const t of s.tiles) {
    if (t.terrain === 'mountain' && rand(s) < 0.3) t.resource = 'gold';
    if (t.terrain === 'forest' && rand(s) < 0.3) t.resource = 'animal';
    if (t.terrain === 'field' && rand(s) < 0.2) t.resource = 'fruit';
  }

  // --- players & capitals: the spots chosen above ---
  void cx;
  const landTiles = s.tiles.filter((t) => t.terrain === 'field' || t.terrain === 'forest');
  const spots: Tile[] = capitalSpots.map(([x, y]) => tileAt(s, x, y)!);
  opts.players.forEach((po, i) => {
    const civ = CIVS[po.civId];
    const lead = rosterLead(po.civId, po.rulerId);
    const level = lead ? lead.ruler : validRuler(po.ruler);
    const p: Player = {
      id: `p${i}`,
      civId: po.civId,
      name: po.name ?? civ.short,
      color: civ.color,
      isAI: po.isAI,
      resources: { food: 6, wood: 4, stone: 2, gold: 4 },
      techs: startingTechs(po.civId, mode, level),
      rebellion: 0,
      alive: true,
      commandersUsed: 0,
      explored: [],
      villagers: 0,
      ...(level !== undefined ? { ruler: level } : {}),
      ...(lead ? { rulerId: lead.id } : {}),
    };
    if (po.isAI) {
      const bonus = DIFFICULTIES.find((d) => d.id === s.difficulty)?.start;
      if (bonus) for (const k of ['food', 'wood', 'stone', 'gold'] as const) p.resources[k] += bonus[k];
    }
    s.players.push(p);
    const spot = spots[i];
    spot.terrain = 'field';
    spot.resource = undefined;
    const id = `c${s.nextId++}`;
    s.cities[id] = {
      id,
      name: civ.cityNames[0],
      x: spot.x,
      y: spot.y,
      owner: p.id,
      level: 1,
      pop: 0,
      isCapital: true,
      commanderGiven: false,
      walls: false,
    };
    spot.cityId = id;
    claimTerritory(s, s.cities[id]);
    const kid = `u${s.nextId++}`;
    s.units[kid] = {
      id: kid,
      owner: p.id,
      type: 'king',
      name: lead ? lead.name : p.ruler !== undefined ? RULERS[civ.id].az[p.ruler] : civ.king,
      x: spot.x,
      y: spot.y,
      hp: 20,
      startX: spot.x,
      startY: spot.y,
      moved: false,
      attacked: false,
      fresh: false,
    };
    // the game starts with the king only: everything else you build yourself
  });

  // --- neutral villages, at least 3 tiles apart from any city ---
  const shuffled = shuffle(s, [...landTiles]);
  let villageNo = 1;
  for (const t of shuffled) {
    if (t.cityId) continue;
    const tooClose = Object.values(s.cities).some((c) => dist(c.x, c.y, t.x, t.y) < 3);
    if (tooClose) continue;
    t.terrain = 'field';
    t.resource = undefined;
    const id = `c${s.nextId++}`;
    s.cities[id] = {
      id,
      name: `Kənd ${villageNo++}`,
      x: t.x,
      y: t.y,
      owner: null,
      level: 1,
      pop: 0,
      isCapital: false,
      commanderGiven: false,
      walls: false,
    };
    t.cityId = id;
  }
  // team mode: teammates know each other and are allies from the first round
  if (mode) s.diplomacyMode = mode;
  // team mode: no alliances at all in İttifaqsız mode
  if (opts.teamMode && mode !== 'noAlliance') {
    s.teamMode = true;
    opts.players.forEach((po, i) => {
      if (po.team !== undefined) s.players[i].team = po.team;
    });
    for (const a of s.players)
      for (const b of s.players)
        if (a.id < b.id && a.team !== undefined && a.team === b.team) {
          setRelation(s, a.id, b.id, 'alliance');
          (a.met ??= []).includes(b.id) || a.met.push(b.id);
          (b.met ??= []).includes(a.id) || b.met.push(a.id);
        }
  }
  distinctColors(s.players);
  for (const p of s.players) updateExplored(s, p.id);
  // turn order: numbers 1…N drawn by lot once, the order then stays for the whole game
  const lot = drawTurnOrder(s.players.map((p) => p.id), opts.pick ?? seededPick(seed));
  s.turnOrder = lot.order;
  s.turnDraw = lot.draw;
  ensureTurnOrder(s); // the fair schedule, made once from the drawn order
  return s;
}

/** Clearly different army colours, used when two rulers' own colours look alike */
const PALETTE = ['#e53935', '#1e88e5', '#43a047', '#fdd835', '#8e24aa', '#fb8c00', '#00bcd4', '#ec407a', '#6d4c41', '#f5f5f5', '#263238', '#c0ca33', '#1a237e', '#80cbc4', '#ff8a80', '#827717'];

/** how different two colours look (redmean RGB distance, 0..~765) */
export function colorGap(a: string, b: string): number {
  const p = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const [r1, g1, b1] = p(a);
  const [r2, g2, b2] = p(b);
  const rm = (r1 + r2) / 2;
  return Math.sqrt((2 + rm / 256) * sq(r1 - r2) + 4 * sq(g1 - g2) + (2 + (255 - rm) / 256) * sq(b1 - b2));
}

/**
 * No two rulers may look alike on the map. In turn order each keeps its own colour if it is
 * far enough from the colours already taken; otherwise it gets the most different free colour.
 * Humans go first, so a player keeps the colour of the people they chose.
 */
export function distinctColors(players: Player[], minGap = 150) {
  const order = [...players].sort((a, b) => Number(a.isAI) - Number(b.isAI));
  const taken: string[] = [];
  for (const p of order) {
    const gap = (c: string) => (taken.length ? Math.min(...taken.map((t) => colorGap(t, c))) : 999);
    if (gap(p.color) < minGap) {
      let best = p.color;
      let bestGap = gap(p.color);
      for (const c of PALETTE) {
        const g = gap(c);
        if (g > bestGap) {
          bestGap = g;
          best = c;
        }
      }
      p.color = best;
    }
    taken.push(p.color);
  }
}

/**
 * Big empty seas are dull: drop small islets (1–4 tiles) into open water far from land.
 * Every islet keeps at least two water tiles to any other land, so ships always get through,
 * and some open sea is left for pearl beds.
 */
function sprinkleIslets(s: GameState, size: number, land: boolean[]) {
  const clear = (x: number, y: number, r: number) => {
    for (let dy = -r; dy <= r; dy++)
      for (let dx = -r; dx <= r; dx++) {
        const xx = x + dx;
        const yy = y + dy;
        if (xx >= 0 && yy >= 0 && xx < size && yy < size && land[yy * size + xx]) return false;
      }
    return true;
  };
  const spots: [number, number][] = [];
  for (let y = 1; y < size - 1; y++) for (let x = 1; x < size - 1; x++) spots.push([x, y]);
  shuffle(s, spots);
  for (const [x, y] of spots) {
    if (!clear(x, y, 3) || rand(s) < 0.35) continue;
    land[y * size + x] = true;
    // grow a little: up to three more tiles right next to the first one
    const extra = Math.floor(rand(s) * 4);
    const dirs: [number, number][] = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]];
    shuffle(s, dirs);
    for (const [dx, dy] of dirs.slice(0, extra)) {
      const xx = x + dx;
      const yy = y + dy;
      if (xx >= 1 && yy >= 1 && xx < size - 1 && yy < size - 1) land[yy * size + xx] = true;
    }
  }
}

/** Capital spots as far apart as possible, preferring land (works for 2 to 16 players) */
function pickSpots(size: number, count: number, isLandAt: (i: number) => boolean): [number, number][] {
  const cx = (size - 1) / 2;
  const all: [number, number][] = [];
  for (let y = 1; y < size - 1; y++) for (let x = 1; x < size - 1; x++) if (dist(x, y, cx, cx) < size / 2 - 1) all.push([x, y]);
  const landy = all.filter(([x, y]) => isLandAt(y * size + x));
  const pool = landy.length >= count * 4 ? landy : all;
  const spots: [number, number][] = [];
  for (let i = 0; i < count; i++) {
    let best: [number, number] = pool[0];
    let bestD = -1;
    for (const t of pool) {
      if (spots.some((o) => o[0] === t[0] && o[1] === t[1])) continue;
      let d = spots.length ? Math.min(...spots.map((o) => dist(o[0], o[1], t[0], t[1]))) : 99 - dist(t[0], t[1], 2, 2);
      if (pool !== landy && isLandAt(t[1] * size + t[0])) d += 0.5;
      if (d > bestD) {
        bestD = d;
        best = t;
      }
    }
    spots.push(best);
  }
  return spots;
}