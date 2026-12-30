import { BASE_UNITS, CIVS } from './civs';
import { allies, hostile, inWarGrace } from './diplomacy';
import { ALL_TECHS, civStartTech, hasTech, techTreeFor } from './techs';
import type {
  Building,
  CivId,
  BuildingType,
  City,
  GameState,
  Player,
  ResourceKind,
  Resources,
  Tile,
  TileResource,
  DiplomacyMode,
  Unit,
  UnitStats,
  UnitType,
} from './types';
import buildings from '../../shared/buildings.json';
import game from '../../shared/game.json';
import units from '../../shared/units.json';
import roster from '../../shared/roster.json';

// ---------- costs ----------

export const UNIT_COST = units.cost as Record<UnitType, Partial<Resources>>;

export const BUILDING_COST = buildings.cost as Record<BuildingType, Partial<Resources>>;

export const BUILDING_NAMES = buildings.names as Record<BuildingType, string>;

export type Workplace = 'hunter' | 'gatherer' | 'farm' | 'lumber' | 'quarry' | 'goldmine' | 'fishery';
export const MAX_BUILDING_LEVEL = buildings.maxLevel;

/** Tech that opens level 2 and level 3 of each building */
export const LEVEL_TECH = buildings.levelTech as Record<Workplace, [string, string]>;

/** What a worked building yields per round at level 1, 2, 3 */
export const LEVEL_YIELD = buildings.levelYield as Record<Workplace, [Partial<Resources>, Partial<Resources>, Partial<Resources>]>;

/** Price of raising a building to level 2 and to level 3 */
export const UPGRADE_COST = buildings.upgradeCost as Record<Workplace, [Partial<Resources>, Partial<Resources>]>;

// ---------- ports: 3 levels (Körpü, Liman, Tərsanə) ----------

/** Tech that opens port level 2 (Liman) and level 3 (Tərsanə); level 1 (Körpü) comes with Balıqçılıq */
export const PORT_LEVEL_TECH = buildings.portLevelTech as [string, string];
/** Qışla: tikmək üçün araşdırma lazım deyil; hər səviyyə üçün iki konkret araşdırma (2: Dəmirçilik + Atçılıq, 3: Ox atma + Mühasirə) */
export const BARRACKS_LEVEL_TECHS = (buildings as any).barracksLevelTechs as string[][];
/** Every tech any barracks level asks for */
export const BARRACKS_TECHS = BARRACKS_LEVEL_TECHS.flat();

/** Why a barracks of this level can't be built / reached yet (undefined = allowed) */
export function barracksLevelBlocker(p: Player, level: number): { text: string; params?: Record<string, string> } | undefined {
  const missing = (BARRACKS_LEVEL_TECHS[level - 1] ?? []).filter((t) => !hasTech(p.techs, p.civId, t));
  if (missing.length === 1) return { text: 'Əvvəl "{tech}" araşdırılmalıdır', params: { tech: `@tech:${missing[0]}` } };
  if (missing.length > 1)
    return { text: 'Əvvəl "{a}" və "{b}" araşdırılmalıdır', params: { a: `@tech:${missing[0]}`, b: `@tech:${missing[1]}` } };
  return undefined;
}
/** Price of raising a port to level 2 and to level 3 */
export const PORT_UPGRADE_COST = buildings.portUpgradeCost as [Partial<Resources>, Partial<Resources>];
/** The port level a ship needs to be built (and upgraded) */
export const SHIP_PORT_LEVEL = units.shipPortLevel as Partial<Record<UnitType, number>>;
/** Upgrading a ship in its port: boat -> ship, ship -> bigShip */
export const SHIP_UPGRADE = units.shipUpgrade as Partial<Record<UnitType, { to: UnitType; cost: Partial<Resources>; tech: string }>>;

export function portLevel(t: Tile | undefined): number {
  return t?.building?.type === 'port' ? Math.min(MAX_BUILDING_LEVEL, Math.max(1, t.building.level ?? 1)) : 0;
}

/** Memarlıq: everything you build costs 1 wood less */
function cheaper(p: Player, cost: Partial<Resources>): Partial<Resources> {
  if (!p.techs.includes('architecture') || !cost.wood) return cost;
  return { ...cost, wood: Math.max(0, cost.wood - 1) };
}

export function buildingCost(p: Player, type: BuildingType): Partial<Resources> {
  let c = BUILDING_COST[type];
  if (type === 'road' && p.civId === 'rome') return {}; // Roma: roads are free
  // doctrines (shared/doctrines.json): İspaniya roads +1 wood, Avropa Hunları walls +1 stone
  if (type === 'road' && p.civId === 'spain') c = { ...c, wood: (c.wood ?? 0) + 1 };
  if (type === 'walls' && p.civId === 'europeanHuns') c = { ...c, stone: (c.stone ?? 0) + 1 };
  if (type === 'walls' && p.civId === 'china') c = { ...c, stone: Math.max(0, (c.stone ?? 0) - 1) };
  return cheaper(p, c);
}

/** Ordugah: soldiers cost 1 food less */
export function unitCost(p: Player, type: UnitType): Partial<Resources> {
  // a state whose own soldier is stronger (or weaker) pays its own price for it (civs.json unitCost, scripts/unit-pricing.py)
  let c = ((CIVS[p.civId] as any)?.unitCost?.[type] as Partial<Resources> | undefined) ?? UNIT_COST[type];
  // doctrines (shared/doctrines.json, the weak side of each state; the price card names them: unitCostParts)
  const civ = p.civId;
  if (FOOT.includes(type) && civ === 'greatHuns') c = { ...c, food: (c.food ?? 0) + 1 };
  if (CAVALRY.includes(type) && type !== 'elephant' && (civ === 'ottoman' || civ === 'england')) c = { ...c, food: (c.food ?? 0) + 1 };
  if (type === 'elephant' && civ === 'mughal') c = { ...c, food: (c.food ?? 0) + 2 };
  if (isNaval(type) && civ === 'france') c = { ...c, wood: (c.wood ?? 0) + 1 };
  // Zireh: armouring foot soldiers and riders takes 1 stone more
  if ((FOOT.includes(type) || CAVALRY.includes(type)) && armorOn(p)) c = { ...c, stone: (c.stone ?? 0) + 1 };
  // İspaniya: big ships 2 wood cheaper (Armada)
  if (type === 'bigShip' && p.civId === 'spain' && c.wood) c = { ...c, wood: Math.max(0, c.wood - 2) };
  if (!p.techs.includes('camp') || !c.food) return c;
  return { ...c, food: Math.max(0, c.food - 1) };
}

/**
 * Zireh is on: the common tech, or a state's own tech in its slot that says so (Orxon andı, Qulam mühafizəsi,
 * Qızıl zireh, Çəp düzülüş). Onluq sistem sits in the Zireh slot but is not armour (techs.json "noArmor").
 */
export function armorOn(p: Player): boolean {
  if (p.techs.includes('armor')) return true;
  const id = CIVS[p.civId].uniqueTechs['armor'];
  return !!id && p.techs.includes(id) && !(ALL_TECHS[id] as any)?.noArmor;
}

export function buildingLevel(t: Tile): number {
  return t.building?.level ?? 1;
}

/** Cost of the next level of the building on this tile, or undefined if it can't go higher */
export function upgradeCost(p: Player, t: Tile): Partial<Resources> | undefined {
  const b = t.building;
  if (b?.type === 'barracks') {
    const blvl = b.level ?? 1;
    if (blvl >= MAX_BUILDING_LEVEL) return undefined;
    const bc: Partial<Resources> = blvl === 1 ? { wood: 3, stone: 2, gold: 1 } : { wood: 4, stone: 3, gold: 2 };
    return cheaper(p, bc);
  }
  if (b?.type === 'port') {
    const lvl = portLevel(t);
    if (lvl >= MAX_BUILDING_LEVEL) return undefined;
    const c = { ...PORT_UPGRADE_COST[lvl - 1] };
    // İngiltərə: Liman (level 2) 1 wood cheaper
    if (lvl === 1 && p.civId === 'england' && c.wood) c.wood -= 1;
    return cheaper(p, c);
  }
  if (!b || !isWorkplace(b.type)) return undefined;
  const lvl = b.level ?? 1;
  if (lvl >= MAX_BUILDING_LEVEL) return undefined;
  let c = UPGRADE_COST[b.type as Workplace][lvl - 1];
  // doctrines: Qızıl Orda upgrades +1 wood, Monqollar +1 stone
  if (p.civId === 'goldenHorde') c = { ...c, wood: (c.wood ?? 0) + 1 };
  if (p.civId === 'mongols') c = { ...c, stone: (c.stone ?? 0) + 1 };
  // Taxıl anbarı: fields grow the city faster but cost 1 wood more to raise
  if (b.type === 'farm' && p.techs.includes('granary')) return cheaper(p, { ...c, wood: (c.wood ?? 0) + 1 });
  return cheaper(p, c);
}

/**
 * Why the building can't be raised (or undefined if it can — resources aside).
 * Messages are Azerbaijani templates; params starting with "@tech:" are translated by the app.
 */
export function upgradeBlockerInfo(p: Player, t: Tile): { text: string; params?: Record<string, string> } | undefined {
  const b = t.building;
  if (!b || !(isWorkplace(b.type) || b.type === 'port' || b.type === 'barracks') || t.owner !== p.id) return { text: 'Burada yüksəldiləcək bina yoxdur' };
  const lvl = b.level ?? 1;
  if (lvl >= MAX_BUILDING_LEVEL) return { text: 'Bina ən yüksək səviyyədədir' };
  if (b.type === 'barracks') return barracksLevelBlocker(p, lvl + 1);
  const tech = b.type === 'port' ? PORT_LEVEL_TECH[lvl - 1] : LEVEL_TECH[b.type as Workplace][lvl - 1];
  if (!hasTech(p.techs, p.civId, tech)) return { text: 'Əvvəl "{tech}" araşdırılmalıdır', params: { tech: `@tech:${tech}` } };
  return undefined;
}

export function upgradeBlocker(p: Player, t: Tile): string | undefined {
  return upgradeBlockerInfo(p, t)?.text;
}

/** Turns a farm needs to grow before the first harvest */
export const FARM_GROW_TURNS = game.numbers.farmGrowTurns;
export const REBELLION_ROUNDS = game.numbers.rebellionRounds;

/** Rounds of rebellion after the king dies (Qurultay and Yasa shorten it) */
export function rebellionRounds(p: Player): number {
  // doctrines: Səfəvi +1, Makedoniya +2 (the realm hung on one man)
  const extra = p.civId === 'safavid' ? 1 : p.civId === 'macedon' ? 2 : 0;
  return Math.max(1, REBELLION_ROUNDS + extra - (p.techs.includes('kurultai') ? 1 : 0) - (p.techs.includes('yasa') ? 1 : 0));
}
export const COMMANDER_LEVEL = game.numbers.commanderLevel;

/** How many soldiers each ship size carries */
export const CARGO = units.cargo as Partial<Record<UnitType, number>>;

export function isNaval(type: UnitType): boolean {
  return !!BASE_UNITS[type].naval;
}

export function cargoRoom(u: Unit): number {
  return (CARGO[u.type] ?? 0) - (u.cargo?.length ?? 0);
}

// ---------- rng ----------

export function rand(state: GameState): number {
  // mulberry32
  let t = (state.rngState += 0x6d2b79f5);
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

/**
 * Fisher–Yates shuffle with the game's own rng. (sort(() => rand() - 0.5) depended on the JS
 * engine's sort algorithm: Hermes, Node and Godot gave different maps from the same seed.)
 */
export function shuffle<T>(s: GameState, a: T[]): T[] {
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rand(s) * (i + 1));
    const t = a[i];
    a[i] = a[j];
    a[j] = t;
  }
  return a;
}

/** sqrt(dx² + dy²): the same bits in every engine (Math.hypot may differ in the last bit) */
export function hyp(dx: number, dy: number): number {
  return Math.sqrt(dx * dx + dy * dy);
}

// ---------- helpers ----------

export function tileAt(s: GameState, x: number, y: number): Tile | undefined {
  if (x < 0 || y < 0 || x >= s.width || y >= s.height) return undefined;
  return s.tiles[y * s.width + x];
}

export function dist(ax: number, ay: number, bx: number, by: number): number {
  return Math.max(Math.abs(ax - bx), Math.abs(ay - by));
}

export function unitAt(s: GameState, x: number, y: number): Unit | undefined {
  for (const id in s.units) {
    const u = s.units[id];
    if (u.x === x && u.y === y) return u;
  }
  return undefined;
}

export function cityAt(s: GameState, x: number, y: number): City | undefined {
  const t = tileAt(s, x, y);
  return t?.cityId ? s.cities[t.cityId] : undefined;
}

export function player(s: GameState, id: string): Player {
  const p = s.players.find((pp) => pp.id === id);
  if (!p) throw new Error('no player ' + id);
  return p;
}

export function citiesOf(s: GameState, pid: string): City[] {
  return Object.values(s.cities).filter((c) => c.owner === pid);
}

export function unitsOf(s: GameState, pid: string): Unit[] {
  return Object.values(s.units).filter((u) => u.owner === pid);
}

export function isLand(t: Tile): boolean {
  return t.terrain !== 'water' && t.terrain !== 'ocean';
}

/** A bridge crosses exactly one water tile: the two tiles on opposite sides of it (straight first, then diagonal) are land.
 *  Returns that direction, or undefined when the water is wider than one tile. */
export const BRIDGE_DIRS: [number, number][] = [[1, 0], [0, 1], [1, 1], [1, -1]];
export function bridgeSpan(s: GameState, t: Tile): [number, number] | undefined {
  for (const [dx, dy] of BRIDGE_DIRS) {
    const a = tileAt(s, t.x - dx, t.y - dy);
    const b = tileAt(s, t.x + dx, t.y + dy);
    if (a && b && isLand(a) && isLand(b) && (a.terrain as string) !== 'fog' && (b.terrain as string) !== 'fog') return [dx, dy];
  }
  return undefined;
}

export function canAfford(r: Resources, cost: Partial<Resources>): boolean {
  return (Object.keys(cost) as (keyof Resources)[]).every((k) => r[k] >= (cost[k] ?? 0));
}

export function pay(r: Resources, cost: Partial<Resources>): void {
  (Object.keys(cost) as (keyof Resources)[]).forEach((k) => (r[k] -= cost[k] ?? 0));
}

export function newId(s: GameState, prefix: string): string {
  return `${prefix}${s.nextId++}`;
}

// ---------- fog of war ----------

/** Tiles a player sees right now: around units (mountain = farther) and city territory. */
/** `withIntel: false` = only what units and cities see themselves (no spies) */
export function visibleTiles(s: GameState, pid: string, withIntel = true): Set<number> {
  const vis = new Set<number>();
  const reveal = (cx: number, cy: number, r: number) => {
    for (let dy = -r; dy <= r; dy++)
      for (let dx = -r; dx <= r; dx++) {
        const t = tileAt(s, cx + dx, cy + dy);
        if (t) vis.add(t.y * s.width + t.x);
      }
  };
  // allies share what they see
  for (const id of [pid, ...allies(s, pid)]) {
    const me = s.players.find((p) => p.id === id);
    const extra = me?.techs.includes('courier') ? 1 : 0;
    // Şah yolu: units on a road see one tile farther
    const royal = me?.techs.includes('royalRoad') ? 1 : 0;
    for (const u of unitsOf(s, id)) {
      const ut = tileAt(s, u.x, u.y);
      const navy = me?.civId === 'england' && unitStats(s, u).naval ? 1 : 0; // İngiltərə: ships see farther
      reveal(u.x, u.y, (ut?.terrain === 'mountain' ? 2 : 1) + extra + (ut?.road ? royal : 0) + navy);
    }
    for (const c of citiesOf(s, id)) reveal(c.x, c.y, (c.level >= 3 ? 3 : 2) + extra);
    if (me && withIntel) for (const i of intelSight(s, me)) vis.add(i);
  }
  return vis;
}

/** Rivals the intelligence branch looks at: everyone alive who is not you or your ally */
function rivalsOf(s: GameState, pid: string): string[] {
  const friends = new Set([pid, ...allies(s, pid)]);
  return s.players.filter((p) => p.alive && !friends.has(p.id)).map((p) => p.id);
}

/**
 * What a player's spies show (units included): Casuslar — rival capitals and 1 tile around;
 * Xəfiyyə — every rival city and 1 tile around; Casus şəbəkəsi — all rival land, with the units on it.
 * Orders are planned against the start of the round, so this is the picture "at the start of each turn".
 */
export function intelSight(s: GameState, p: Player): Set<number> {
  const out = new Set<number>();
  const has = (id: string) => hasTech(p.techs, p.civId, id);
  if (!has('spies')) return out;
  const rivals = new Set(rivalsOf(s, p.id));
  const around = (x: number, y: number) => {
    for (let dy = -1; dy <= 1; dy++)
      for (let dx = -1; dx <= 1; dx++) {
        const t = tileAt(s, x + dx, y + dy);
        if (t) out.add(t.y * s.width + t.x);
      }
  };
  for (const c of Object.values(s.cities)) {
    if (!c.owner || !rivals.has(c.owner)) continue;
    if (c.isCapital || has('informers')) around(c.x, c.y);
  }
  if (has('spyNetwork')) for (const t of s.tiles) if (t.owner && rivals.has(t.owner)) out.add(t.y * s.width + t.x);
  return out;
}

/**
 * Böyük xəritə: all rival land is known as a map — ground, buildings, roads, towns — but the
 * armies on it stay hidden (these tiles are not "visible", only kept up to date).
 */
export function mappedTiles(s: GameState, pid: string): Set<number> {
  const out = new Set<number>();
  for (const id of [pid, ...allies(s, pid)]) {
    const p = s.players.find((pp) => pp.id === id);
    if (!p || !hasTech(p.techs, p.civId, 'greatMap')) continue;
    const rivals = new Set(rivalsOf(s, id));
    for (const t of s.tiles) if (t.owner && rivals.has(t.owner)) out.add(t.y * s.width + t.x);
  }
  return out;
}

/** Tiles you see only through spies (drawn with an eye mark): spy sight and the great map, minus your own sight */
export function intelTiles(s: GameState, pid: string): Set<number> {
  const own = new Set<number>();
  const p = s.players.find((pp) => pp.id === pid);
  if (!p) return own;
  const all = new Set<number>([...intelSight(s, p), ...mappedTiles(s, pid)]);
  if (!all.size) return all;
  for (const i of visibleTiles(s, pid, false)) own.add(i);
  return new Set([...all].filter((i) => !own.has(i)));
}

export function updateExplored(s: GameState, pid: string): void {
  const p = s.players.find((pp) => pp.id === pid);
  if (!p || !p.alive) return;
  if (p.explored.length !== s.tiles.length) p.explored = new Array(s.tiles.length).fill(0);
  const seen = new Set<string>();
  const unitOwner = new Map<number, string>();
  for (const u of Object.values(s.units)) unitOwner.set(u.y * s.width + u.x, u.owner);
  for (const i of mappedTiles(s, pid)) p.explored[i] = 1;
  for (const i of visibleTiles(s, pid)) {
    p.explored[i] = 1;
    const t = s.tiles[i];
    if (t.owner && t.owner !== pid) seen.add(t.owner);
    const uo = unitOwner.get(i);
    if (uo && uo !== pid) seen.add(uo);
  }
  // meeting is mutual: if I see you, you have met me too
  for (const other of seen) {
    const o = s.players.find((pp) => pp.id === other);
    if (!o) continue;
    if (!(p.met ??= []).includes(other)) p.met.push(other);
    if (!(o.met ??= []).includes(pid)) o.met.push(pid);
  }
}

export function hasMet(s: GameState, pid: string, other: string): boolean {
  return pid === other || !!s.players.find((p) => p.id === pid)?.met?.includes(other);
}

/** Players by score, best first, with their place (1 = leader) */
export function ranking(s: GameState): { id: string; score: number; place: number }[] {
  const list = s.players.map((p) => ({ id: p.id, score: p.alive ? score(s, p.id) : 0 })).sort((a, b) => b.score - a.score);
  return list.map((r, i) => ({ ...r, place: i + 1 }));
}

// ---------- stats ----------

export function unitStats(s: GameState, u: Pick<Unit, 'type' | 'owner'>): UnitStats {
  const p = player(s, u.owner);
  const civ = CIVS[p.civId];
  const st: UnitStats = { ...BASE_UNITS[u.type], ...(civ.units[u.type] ?? {}) };
  const t = p.techs;
  if (!st.naval && u.type !== 'king' && u.type !== 'commander' && armorOn(p)) st.defense += 1;
  if ((u.type === 'king' || u.type === 'commander') && t.includes('orkhonOath')) st.hp += 5;
  if (u.type === 'king' && p.civId === 'macedon') st.attack += 2; // İsgəndər fights in the front rank
  if (CAVALRY.includes(u.type) && u.type !== 'lancer' && p.civId === 'rome') st.attack = Math.max(1, st.attack - 1);
  if (t.includes('goldenArmor') && ['rider', 'horseArcher', 'sakaArcher'].includes(u.type)) st.hp += 2;
  if (u.type === 'catapult') {
    // Böyük batareya and Fil topları work by position (see cannonBonus); Tanegaşima gives muskets, not cannon power
    if (t.includes('shahiCannon')) st.attack += 3;
    else if (t.includes('gunpowder')) st.attack += 2;
    if (t.includes('siegeEngineers')) st.attack += 2;
  }
  if (st.naval) {
    if (t.includes('navigation')) st.move += 1;
    if (t.includes('cannonShips')) st.attack += 1;
    if (t.includes('balticFleet')) st.hp += 2;
    if (t.includes('armada')) {
      st.attack += 1;
      st.hp += 1;
    }
    if (t.includes('royalNavy')) {
      st.move += 1;
      st.attack += 1;
    }
  }
  if (u.type === 'grenadier' && t.includes('obliqueOrder')) st.attack += 1;
  if (CAVALRY.includes(u.type) && u.type !== 'elephant') {
    // Üzəngi: +1 only on open field, see situationalAttack. Fil is its own kind: no horse barding
    if (t.includes('barding')) st.hp += 3;
  }
  if (FOOT.includes(u.type) && t.includes('steel')) st.attack += 1;
  if (u.type === 'commander' && t.includes('yasa')) st.hp += 2;
  return st;
}

export function unitMaxHp(s: GameState, u: Unit): number {
  return unitStats(s, u).hp;
}

/** Unit types this player may train now */

/** The state's own soldiers: [10th, 11th, 12th] */
export function armyOf(civId: string): UnitType[] {
  return ((CIVS as any)[civId]?.army ?? []) as UnitType[];
}

/** The leading ruler's level, 0…2 (a player without one — the computer, old saves — leads with the 3rd) */
export function rulerLevel(p: Pick<Player, 'ruler'>): number {
  return p.ruler === 0 || p.ruler === 1 || p.ruler === 2 ? p.ruler : 2;
}

/** The state's own tech (or start tech) that opens this soldier, if any */
function unlockingTech(civId: string, ut: UnitType, ruler?: number): string | undefined {
  const civ = (CIVS as any)[civId];
  if (!civ) return undefined;
  const own = [...Object.values(civ.uniqueTechs ?? {}), civStartTech(civId as CivId, ruler)].filter(Boolean) as string[];
  return own.find((id) => (ALL_TECHS[id]?.unlocksUnits ?? []).includes(ut));
}

function startTechUnlocksUnit(civId: string, ut: UnitType, ruler?: number): boolean {
  const st = (CIVS as any)[civId] ? civStartTech(civId as CivId, ruler) : undefined;
  if (!st) return false;
  return (ALL_TECHS[st]?.unlocksUnits ?? []).includes(ut);
}

const ROYAL_UNIT: Record<string, UnitType> = Object.fromEntries(
  ((roster as unknown as { rulers: { id: string; unitType?: string }[] }).rulers)
    .filter((r) => r.unitType)
    .map((r) => [r.id, r.unitType as UnitType]),
);

/** The 11th soldier of the player's roster ruler, if one leads */
export function royalUnitOf(p: Pick<Player, 'rulerId'>): UnitType | undefined {
  return p.rulerId ? ROYAL_UNIT[p.rulerId] : undefined;
}

export function trainableUnits(s: GameState, p: Player, city: City): UnitType[] {
  const bLvl = cityBarracksLevel(s, city.id);
  const list: UnitType[] = bLvl === 0 ? ['militia'] : ['militia', 'warrior'];
  for (const id of p.techs) {
    for (const ut of ALL_TECHS[id]?.unlocksUnits ?? []) {
      if (!list.includes(ut)) list.push(ut);
    }
  }
  // the 10+1 army: a roster ruler brings its own soldier and none of the civ's old army
  const royal = royalUnitOf(p);
  if (royal) {
    if (!list.includes(royal)) list.push(royal);
    const banned: UnitType[] = armyOf(p.civId).filter((u) => u !== royal);
    return list.filter((ut) => {
      if (banned.includes(ut)) return false;
      if (isNaval(ut)) return !!freePort(s, city, SHIP_PORT_LEVEL[ut] ?? 1);
      if (ut === 'militia') return true;
      return bLvl > 0 && !!freeBarracks(s, city, unitBarracksLevel(ut, p.civId, p.ruler));
    });
  }
  // the ruler's army: ruler 1 → army[0], ruler 2 → + army[1], ruler 3 → + army[2] (shared/civs.json)
  const army = armyOf(p.civId);
  const lead = rulerLevel(p);
  for (let i = 0; i < army.length; i++) {
    if (i > lead || list.includes(army[i])) continue;
    // a soldier the state's own tech opens (Yeniçəri ocağı, Tanegaşima…) still needs that tech; the rest come with the barracks
    if (unlockingTech(p.civId, army[i], p.ruler)) continue;
    list.push(army[i]);
  }
  const banned: UnitType[] = p.civId === 'persia' ? ['horseArcher'] : [];
  for (let i = lead + 1; i < army.length; i++) banned.push(army[i]);
  return list.filter((ut) => {
    if (banned.includes(ut)) return false;
    if (isNaval(ut)) return !!freePort(s, city, SHIP_PORT_LEVEL[ut] ?? 1);
    if (ut === 'militia') return true;
    return bLvl > 0 && !!freeBarracks(s, city, unitBarracksLevel(ut, p.civId, p.ruler));
  });
}

/** Buildings that need a villager to produce (roads, walls and ports don't) */
export function isWorkplace(type: BuildingType): boolean {
  return type !== 'road' && type !== 'walls' && type !== 'port' && type !== 'market' && type !== 'barracks';
}

export function cityBarracksLevel(s: GameState, cityId: string): number {
  let lvl = 0;
  for (const t of s.tiles) {
    if (t.ownerCity === cityId && t.building?.type === 'barracks') {
      lvl = Math.max(lvl, Math.min(MAX_BUILDING_LEVEL, t.building.level ?? 1));
    }
  }
  return lvl;
}

/** A barracks of the city nobody stands on; `at` = only the one on that tile */
export function freeBarracks(s: GameState, city: City, minLevel = 1, at?: { x: number; y: number }): Tile | undefined {
  return s.tiles.find(
    (t) =>
      (!at || (t.x === at.x && t.y === at.y)) &&
      t.ownerCity === city.id &&
      t.building?.type === 'barracks' &&
      Math.min(MAX_BUILDING_LEVEL, t.building.level ?? 1) >= minLevel &&
      !unitAt(s, t.x, t.y),
  );
}

export function unitBarracksLevel(ut: UnitType, civId?: string, ruler?: number): number {
  /* strict-lv2 */
  if (ut === 'militia') return 0;
  if (ut === 'warrior') return 1;
  // the state's own starting unit (Babur's elephant, Monqol keşiki...) comes from a level-1 barracks
  if (civId && startTechUnlocksUnit(civId, ut, ruler)) return 1;
  const base = (() => {
  const map = (units as any).barracksUnitLevel as Record<string, number>;
  return ut in map ? map[ut] : 2;
  })();
  return Math.max(2, base);
}

export function armyCap(s: GameState, pid: string): number {
  let bonus = 0;
  for (const t of s.tiles) {
    if (t.owner === pid && t.building?.type === 'barracks' && (t.building.level ?? 1) >= MAX_BUILDING_LEVEL) bonus++;
  }
  return villagerCap(s, pid) + bonus;
}

// ---------- raids: burning fields and killing villagers ----------

/** Buildings have health: 10 / 15 / 20 by level. Missing hp = full (older saves). */
export function buildingMaxHp(b: Building): number {
  // TENGRI_SCALED_BUILDING_HP
  const _baseHp = (5 + 5 * Math.min(MAX_BUILDING_LEVEL, Math.max(1, b.level ?? 1)));
  const _lvl = Math.max(1, Math.min(MAX_BUILDING_LEVEL, (b?.level ?? 1)));
  const _isBar = b?.type === 'barracks';
  const _bonus = _lvl === 1 ? (_isBar ? 4 : 2) : _lvl === 2 ? (_isBar ? 6 : 3) : (_isBar ? 10 : 5);
  return _baseHp * _lvl + _bonus;
}

export function buildingHp(b: Building): number {
  return b.hp ?? buildingMaxHp(b);
}

/** Fields, orchards, huts and lumber camps burn; stone and gold works must be torn down */
const FLAMMABLE: Workplace[] = ['farm', 'gatherer', 'hunter', 'lumber'];
export function isFlammable(type: BuildingType): boolean {
  return (FLAMMABLE as BuildingType[]).includes(type);
}

/** Health a unit knocks off a building in one strike. Siege engines are made for this. */
export function raidDamage(s: GameState, u: Unit, b: Building): number {
  return strikeDamage(s, u, isFlammable(b.type));
}

function strikeDamage(s: GameState, u: Unit, flammable: boolean): number {
  const st = unitStats(s, u);
  const siege = u.type === 'catapult' ? 2 : 1;
  const huns = player(s, u.owner).civId === 'europeanHuns' ? 1.5 : 1; // Atilla: raids +50%
  return Math.max(1, Math.round(st.attack * (flammable ? 3 : 2) * siege * huns));
}

// ---------- roads and bridges have health too ----------

/** A road over water */
export function isBridge(t: Tile): boolean {
  return !!t.road && !isLand(t);
}

/** A road 5, a wooden bridge 10 (shared/buildings.json) */
export function roadMaxHp(t: Tile): number {
  return isBridge(t) ? (buildings as any).bridgeHp : (buildings as any).roadHp;
}

export function roadHp(t: Tile): number {
  return t.roadHp ?? roadMaxHp(t);
}

/** Health a unit knocks off a road / bridge in one strike: a wooden bridge burns like a field */
export function roadDamage(s: GameState, u: Unit, t: Tile): number {
  return strikeDamage(s, u, isBridge(t));
}

/** Repairing a damaged road or bridge to full: wood */
export function roadRepairCost(t: Tile): Partial<Resources> | undefined {
  if (t.roadHp === undefined) return undefined;
  return { wood: Math.max(1, Math.ceil((roadMaxHp(t) - t.roadHp) / 4)) };
}

// ---------- tearing down is never free ----------

/** Tearing down a building of ours: half of what it cost to build, rounded up (shared/buildings.json) */
export function demolishCost(b: { type: BuildingType }): Partial<Resources> {
  const out: Partial<Resources> = {};
  const c = BUILDING_COST[b.type] ?? {};
  for (const k of ['food', 'wood', 'stone', 'gold'] as const) if (c[k]) out[k] = Math.ceil(c[k]! / 2);
  return out;
}

/** Cutting down a forest of ours to open field */
export function clearForestCost(): Partial<Resources> {
  return { ...((buildings as any).clearForestCost as Partial<Resources>) };
}

/** What lies under a building and stays when we tear it down: a gold seam, fish, pearls (meyvə, heyvan go) */
export function keptOnDemolish(r: TileResource | undefined): boolean {
  return !!r && ((buildings as any).keepOnDemolish as string[]).includes(r);
}

/** A forest of ours with nothing built on it (not a city) can be cut down */
export function canClearForest(p: Player, t: Tile): boolean {
  return t.owner === p.id && t.terrain === 'forest' && !t.building && !t.cityId;
}

/** Mending everything damaged on this tile (its building and its road / bridge) in one go */
export function tileRepairCost(t: Tile): Partial<Resources> | undefined {
  const a = t.building ? repairCost(t.building) : undefined;
  const b = t.road ? roadRepairCost(t) : undefined;
  if (!a) return b;
  if (!b) return a;
  const out: Partial<Resources> = { ...a };
  (Object.keys(b) as ResourceKind[]).forEach((k) => (out[k] = (out[k] ?? 0) + (b[k] ?? 0)));
  return out;
}

/** Repairing a damaged building to full: wood for fields and huts, stone for quarries, mines and fisheries */
export function repairCost(b: Building): Partial<Resources> | undefined {
  if (b.hp === undefined) return undefined;
  const n = Math.max(1, Math.ceil((buildingMaxHp(b) - b.hp) / 4));
  return isFlammable(b.type) ? { wood: n } : { stone: n };
}

export type RaidTarget = 'building' | 'villager' | 'road';

/** Buildings that are not workplaces but still have health and can be struck down */
export function isRaidableExtra(type: BuildingType): boolean {
  return type === 'barracks' || type === 'market';
}

/**
 * What this unit may strike on that tile: the enemy building, the villager working it, and the road or
 * bridge. Melee units must stand on the tile (in the enemy's field); archers and siege shoot from range.
 * Ships may hit a fishery next to them. A bridge is struck from a bank or a ship beside it (or from range),
 * and only while nobody stands on it, so no soldier is ever left standing in the water.
 */
export function raidTargets(s: GameState, u: Unit, x: number, y: number): RaidTarget[] {
  const t = tileAt(s, x, y);
  if (!t || !t.owner || t.owner === u.owner || !hostile(s, u.owner, t.owner)) return [];
  const b = t.building;
  const st = unitStats(s, u);
  const d = dist(u.x, u.y, x, y);
  // an enemy soldier standing there must be dealt with first
  const guard = unitAt(s, x, y);
  if (guard && guard.owner !== u.owner) return [];
  const out: RaidTarget[] = [];
  // every building with health can be struck: workplaces, barracks, markets; a port on the water
  // is hit by ships (any) or shot from land by archers, horse archers and siege — never by melee
  const port = b?.type === 'port' && (!!st.naval || st.range >= 2);
  if (b && (isWorkplace(b.type) || isRaidableExtra(b.type) || port)) {
    const ok = st.range >= 2 ? d <= st.range : d === 0 || (!!st.naval && d === 1);
    if (ok) out.push(...(b.worked ? (['building', 'villager'] as RaidTarget[]) : (['building'] as RaidTarget[])));
  }
  if (t.road) {
    const bridge = isBridge(t);
    const ok = st.range >= 2 ? d <= st.range : bridge ? d === 1 : d === 0 && !st.naval;
    if (ok && !(bridge && guard)) out.push('road');
  }
  return out;
}

/** An undamaged port tile of this city, of at least this level, with nobody standing on it; `at` = only the one on that tile */
export function freePort(s: GameState, city: City, level = 1, at?: { x: number; y: number }): Tile | undefined {
  return s.tiles.find((t) => (!at || (t.x === at.x && t.y === at.y)) && t.ownerCity === city.id && portLevel(t) >= level && t.building!.hp === undefined && !unitAt(s, t.x, t.y));
}

export function buildableHere(s: GameState, p: Player, t: Tile): BuildingType[] {
  if (t.owner !== p.id) return [];
  const out: BuildingType[] = [];
  // hunting and gathering need no research (Polytopia-like start)
  const unlocked = new Set<BuildingType>(['hunter', 'gatherer']);
  for (const id of p.techs) ALL_TECHS[id]?.unlocksBuildings?.forEach((b) => unlocked.add(b));
  if (t.cityId) {
    const c = s.cities[t.cityId];
    if (unlocked.has('walls') && !c.walls) out.push('walls');
    return out;
  }
  // roads with Yol; never on mountains (like Polytopia)
  if (isLand(t) && !t.road && t.terrain !== 'mountain' && unlocked.has('road')) out.push('road');
  // Körpü: a road over one tile of shallow water with land on both opposite sides (straight or diagonal)
  // (not over a ship standing there: it would be left on the bridge)
  if (t.terrain === 'water' && !t.road && !t.building && unlocked.has('road') && hasTech(p.techs, p.civId, 'bridge') && bridgeSpan(s, t) && !unitAt(s, t.x, t.y)) out.push('road');
  // a bridge carries only its road: no port or fishery on it
  if (t.building || (!isLand(t) && t.road)) return out;
  if (t.terrain === 'field' && t.resource === 'fruit') out.push('gatherer');
  if (t.terrain === 'forest' && t.resource === 'animal') out.push('hunter');
  if (t.terrain === 'field' && unlocked.has('farm')) out.push('farm');
  if (t.terrain === 'forest' && unlocked.has('lumber')) out.push('lumber');
  if (t.terrain === 'mountain' && t.resource === 'gold' && unlocked.has('goldmine')) out.push('goldmine');
  else if (t.terrain === 'mountain' && unlocked.has('quarry')) out.push('quarry');
  // fisheries and ports only on water right at the coast (open water far from land has pearls instead)
  if (t.terrain === 'water' && t.resource === 'fish' && unlocked.has('fishery') && isCoast(s, t)) out.push('fishery');
  if (t.terrain === 'water' && unlocked.has('port') && neighbors(s, t.x, t.y).some((n) => isLand(n) && n.owner === p.id)) out.push('port');
  // one market per city, on open land
  if (t.terrain === 'field' && !t.resource && unlocked.has('market') && t.ownerCity && !cityHasMarket(s, t.ownerCity)) out.push('market');
  if (t.terrain === 'field' && !t.resource && t.ownerCity && !barracksLevelBlocker(p, 1)) out.push('barracks');
  return out;
}

export function availableTechs(p: Player, mode?: DiplomacyMode): string[] {
  return techTreeFor(p.civId, mode)
    .filter((t) => !p.techs.includes(t.id))
    .filter((t) => !t.requires || p.techs.includes(t.requires) || hasTech(p.techs, p.civId, t.requires))
    .filter((t) => !t.requires2 || hasTech(p.techs, p.civId, t.requires2))
    .filter((t) => !t.excludes || !p.techs.includes(t.excludes)) // the other side of a fork was chosen
    .map((t) => t.id);
}

// ---------- caps (Polytopia-like) ----------

/**
 * Every city gives room for (level + 1) villagers AND (level + 1) soldiers.
 * There are usually more buildings than villagers, so you choose which ones work.
 * The king and commanders don't count.
 */
export const VILLAGER_COST = units.villagerCost as Partial<Resources>;

/** Room one city gives — the same number for villagers and for soldiers */
export function cityRoom(c: City): number {
  return c.level + 1;
}

export function villagerCap(s: GameState, pid: string): number {
  return citiesOf(s, pid).reduce((sum, c) => sum + cityRoom(c), 0);
}

export function canTrainVillager(s: GameState, pid: string): boolean {
  return (s.players.find((p) => p.id === pid)?.villagers ?? 0) < villagerCap(s, pid);
}

export function canTrainSoldier(s: GameState, pid: string): boolean {
  return armyCount(s, pid) < armyCap(s, pid);
}

/** Ships don't take soldier room: each port gives as many ship places as its level (1 / 2 / 3) */
export function navyCap(s: GameState, pid: string): number {
  let n = 0;
  for (const t of s.tiles) if (t.owner === pid) n += portLevel(t);
  return n;
}

/**
 * Upgrading a ship in its own port: cost, or why not. The ship must stand on a port of its owner
 * with the level the new ship needs; Tərsanə makes it 1 wood cheaper, İspaniya's big ship 2 wood.
 */
export function shipUpgradeInfo(s: GameState, u: Unit): { to: UnitType; cost: Partial<Resources> } | { text: string; params?: Record<string, string> } {
  const up = SHIP_UPGRADE[u.type];
  if (!up) return { text: 'Bu gəmini böyütmək olmur' };
  const p = player(s, u.owner);
  if (!hasTech(p.techs, p.civId, up.tech)) return { text: 'Əvvəl "{tech}" araşdırılmalıdır', params: { tech: `@tech:${up.tech}` } };
  const t = tileAt(s, u.x, u.y);
  if (!t || t.owner !== u.owner || portLevel(t) === 0) return { text: 'Gəmi öz limanında olmalıdır' };
  const need = SHIP_PORT_LEVEL[up.to] ?? 1;
  if (portLevel(t) < need) return { text: 'Liman {n}-ci səviyyədə olmalıdır', params: { n: String(need) } };
  const cost = { ...up.cost };
  if (portLevel(t) >= 3 && cost.wood) cost.wood -= 1;
  if (up.to === 'bigShip' && p.civId === 'spain' && cost.wood) cost.wood = Math.max(0, cost.wood - 2);
  return { to: up.to, cost: cheaper(p, cost) };
}

export function navyCount(s: GameState, pid: string): number {
  return unitsOf(s, pid).filter((u) => isNaval(u.type)).length;
}

export function canTrainShip(s: GameState, pid: string): boolean {
  return navyCount(s, pid) < navyCap(s, pid);
}

/** Soldiers (ships, the king and commanders don't count; soldiers on board do) */
export function armyCount(s: GameState, pid: string): number {
  let n = 0;
  for (const u of unitsOf(s, pid)) {
    if (u.type !== 'king' && u.type !== 'commander' && !isNaval(u.type)) n++;
    for (const c of u.cargo ?? []) if (c.type !== 'king' && c.type !== 'commander') n++;
  }
  return n;
}

// ---------- map ----------

export function neighbors(s: GameState, x: number, y: number): Tile[] {
  const out: Tile[] = [];
  for (let dy = -1; dy <= 1; dy++)
    for (let dx = -1; dx <= 1; dx++) {
      if (!dx && !dy) continue;
      const t = tileAt(s, x + dx, y + dy);
      if (t) out.push(t);
    }
  return out;
}

/**
 * Doctrine move changes (as a penalty; negative = a bonus): Səlcuqlu riders +1 and Çin riders -1 in
 * enemy land; anyone hostile standing in Russian land -1 (the winter).
 */
function doctrineMove(s: GameState, u: Unit, st: UnitStats): number {
  if (st.naval) return 0;
  const here = tileAt(s, u.x, u.y);
  const landOwner = here?.owner;
  if (!landOwner || landOwner === u.owner || !hostile(s, u.owner, landOwner)) return 0;
  let d = 0;
  const civ = player(s, u.owner).civId;
  if (CAVALRY.includes(u.type) && civ === 'seljuk') d -= 1;
  if (CAVALRY.includes(u.type) && civ === 'china') d += 1;
  if (player(s, landOwner).civId === 'russia') d += 1;
  return d;
}

export function canEnter(s: GameState, u: Unit, t: Tile, st: UnitStats = unitStats(s, u)): boolean {
  // ships stay on water: never on land, not even in a city (they dock at its port),
  // nor on a bridge (Körpü): a ship would stand in the way of the soldiers crossing it
  if (st.naval) return !isLand(t) && !t.road;
  if (t.terrain === 'mountain' && !t.cityId) return canClimb(s, u, t);
  return isLand(t) || (t.terrain === 'water' && !!t.road); // bridges
}

/**
 * Mountains need Dağçılıq: once it is researched every land unit climbs them — foot, archers,
 * riders, elephants, siege engines, the king and commanders. Göytürk riders (not elephants or
 * engines) climb even before Dağçılıq (Ötükən).
 */
export function canClimb(s: GameState, u: Unit, _t: Tile): boolean {
  const p = player(s, u.owner);
  if (p.civId === 'gokturk' && CAVALRY.includes(u.type) && u.type !== 'elephant') return true;
  return hasTech(p.techs, p.civId, 'mountaineering');
}

/** Who stands where: tile index -> owner */
function occupancy(s: GameState): Map<number, string> {
  const m = new Map<number, string>();
  for (const id in s.units) {
    const u = s.units[id];
    m.set(u.y * s.width + u.x, u.owner);
  }
  return m;
}

/**
 * Reachable tiles (Polytopia-like): 8 directions, forest/mountain stop movement, roads cost half.
 * No zone of control (2026-12-18): a unit passes right by an enemy; only a unit standing on a tile blocks it.
 */
/** free: tile indices (y*width+x) to treat as empty — own units that leave this round */
export function reachable(s: GameState, u: Unit, free?: Set<number>): Map<string, number> {
  const st = unitStats(s, u);
  const occ = occupancy(s);
  const p = player(s, u.owner);
  const nomad = p.techs.includes('nomadMarch');
  // Köçəri həyat: land units setting out from their own land move one tile farther
  const slowed = (u.slowedRound === s.round ? 1 : 0) + doctrineMove(s, u, st);
  const move = Math.max(0, st.move + (!st.naval && p.techs.includes('nomad') && tileAt(s, u.x, u.y)?.owner === u.owner ? 1 : 0) - slowed);
  const best = new Map<string, number>();
  const key = (x: number, y: number) => `${x},${y}`;
  best.set(key(u.x, u.y), move);
  const queue: [number, number, number][] = [[u.x, u.y, move]];
  while (queue.length) {
    queue.sort((a, b) => b[2] - a[2]);
    const [x, y, left] = queue.shift()!;
    const from = tileAt(s, x, y)!;
    for (const t of neighbors(s, x, y)) {
      if (!canEnter(s, u, t, st)) continue;
      if (t.owner && inWarGrace(s, u.owner, t.owner)) continue;
      if (occ.has(t.y * s.width + t.x) && !free?.has(t.y * s.width + t.x)) continue;
      const roadish = (tt: Tile) => tt.road || !!tt.cityId || (nomad && tt.terrain === 'field' && !st.naval && (u.type === 'rider' || u.type === 'horseArcher'));
      let cost = roadish(from) && roadish(t) ? 0.5 : 1;
      let remain = left - cost;
      if (remain < 0) continue;
      if (!st.naval && (t.terrain === 'forest' || t.terrain === 'mountain') && !t.road) remain = 0;
      const k = key(t.x, t.y);
      if ((best.get(k) ?? -1) >= remain) continue;
      best.set(k, remain);
      if (remain > 0) queue.push([t.x, t.y, remain]);
    }
  }
  best.delete(key(u.x, u.y));
  return best;
}

/**
 * Why a move to (x, y) cannot go now (the order fails, no detour): a message template + params, so the
 * player learns what closed the way — mostly a unit that a ruler earlier in the round's order moved there.
 * free: as in reachable (own units that leave this round).
 */
export function blockedWhy(s: GameState, u: Unit, x: number, y: number, free?: Set<number>): { text: string; params?: Record<string, string | number> } {
  const st = unitStats(s, u);
  const t = tileAt(s, x, y);
  if (!t || !canEnter(s, u, t, st)) return { text: 'Bu vahid o xanaya gedə bilməz' };
  if (t.owner && inWarGrace(s, u.owner, t.owner)) return { text: 'Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz' };
  const key = `${x},${y}`;
  const there = unitAt(s, x, y);
  if (there && there.id !== u.id && !free?.has(y * s.width + x)) {
    if (there.owner === u.owner) return { text: 'Hədəf xanada öz vahidin dayanır' };
    const who = player(s, there.owner).name;
    return there.moved ? { text: '{who} vahidi səndən əvvəl hədəf xanaya girdi', params: { who } } : { text: 'Hədəf xanada {who} vahidi dayanır', params: { who } };
  }
  const without = (keep: (v: Unit) => boolean): GameState => {
    const kept: Record<string, Unit> = {};
    for (const id in s.units) if (keep(s.units[id])) kept[id] = s.units[id];
    return { ...s, units: kept };
  };
  // one rival unit standing on the only way through: the nearest to the target (then by row, column)
  const span = st.move + 2;
  const near = Object.values(s.units)
    .filter((v) => v.owner !== u.owner && dist(v.x, v.y, u.x, u.y) <= span)
    .sort((a, b) => dist(a.x, a.y, x, y) - dist(b.x, b.y, x, y) || a.y - b.y || a.x - b.x);
  for (const v of near) {
    if (!reachable(without((w) => w.id !== v.id), u, free).has(key)) continue;
    const who = player(s, v.owner).name;
    return v.moved ? { text: 'Səndən əvvəl hərəkət edən {who} vahidi yolu kəsdi', params: { who } } : { text: 'Yolu {who} vahidi kəsdi', params: { who } };
  }
  if (near.length && reachable(without((w) => w.owner === u.owner), u, free).has(key)) return { text: 'Yolu bir neçə yad vahid kəsdi' };
  if (reachable(without((w) => w.id === u.id), u, free).has(key)) return { text: 'Yolu öz vahidlərin kəsir' };
  return { text: 'Hədəf bu turda hərəkət məsafəsindən uzaqdır' };
}

// ---------- combat (Polytopia formula) ----------

export const CAVALRY = units.cavalry as UnitType[];
export const MELEE_CAVALRY = units.meleeCavalry as UnitType[];
/** Lance cavalry: the charge (×1.5 on open field after moving this turn). Makedoniya's riders are Hetayrs. */
export const LANCERS = units.lancers as UnitType[];

export function isLancer(s: GameState, u: Unit): boolean {
  return LANCERS.includes(u.type) || (u.type === 'rider' && player(s, u.owner).civId === 'macedon');
}

/**
 * Yürüş zərbəsi: a lancer that moved this turn and hits a unit standing on open field (no forest,
 * mountain, city or walls) strikes ×1.5.
 */
export function chargeBonus(s: GameState, a: Unit, d: Unit): number {
  if (!isLancer(s, a) || !a.moved) return 1;
  const t = tileAt(s, d.x, d.y);
  return t && t.terrain === 'field' && !t.cityId ? 1.5 : 1;
}
const FOOT = (units as any).foot as UnitType[];
export const FOOT_TYPES = FOOT;
const ARCHERS = (units as any).archers as UnitType[];
const PIKES = (units as any).pikes as UnitType[];

/** A soldier's own trait (shared/units.json → traits), see traitAttack / traitDefense */
export const UNIT_TRAITS = (units as any).traits as Partial<Record<UnitType, string>>;

/**
 * Attack from the attacker's trait: openField / forest / vsCity — where the target stands; vsCav / vsFoot —
 * what it is; enemyLand — the target stands on an enemy's land; vsElephant is a multiplier (typeBonusAt).
 */
export function traitAttack(s: GameState, a: Unit, d: Unit): number {
  const tr = UNIT_TRAITS[a.type];
  if (!tr) return 0;
  const t = tileAt(s, d.x, d.y);
  if (tr === 'openField') return t && t.terrain === 'field' && !t.cityId ? 1 : 0;
  if (tr === 'forest') return t?.terrain === 'forest' ? 1 : 0;
  if (tr === 'vsCity') return t?.cityId ? 1 : 0;
  if (tr === 'vsCav') return CAVALRY.includes(d.type) ? 1 : 0;
  if (tr === 'vsFoot') return FOOT.includes(d.type) ? 1 : 0;
  if (tr === 'enemyLand') return !!t?.owner && t.owner !== a.owner ? 1 : 0;
  return 0;
}

/** Defence from the defender's trait (cityDef: in its own city, mountainDef: on a mountain); pierce: the attacker lowers it */
export function traitDefense(s: GameState, d: Unit, a: Unit): number {
  const t = tileAt(s, d.x, d.y);
  const tr = UNIT_TRAITS[d.type];
  let b = 0;
  if (tr === 'cityDef' && t?.cityId && s.cities[t.cityId]?.owner === d.owner) b += 1;
  if (tr === 'mountainDef' && t?.terrain === 'mountain') b += 1;
  if (UNIT_TRAITS[a.type] === 'pierce') b -= 1;
  return b;
}

/** Nizə sırası: a pikeman with another friendly pikeman next to it stands as a line */
export function inPikeRow(s: GameState, u: Unit): boolean {
  return neighbors(s, u.x, u.y).some((t) => {
    const o = unitAt(s, t.x, t.y);
    return !!o && o.id !== u.id && o.owner === u.owner && PIKES.includes(o.type);
  });
}

/**
 * Type bonus with the board in view. Nizəçi ⟷ fil: a lone pikeman ×1.5, a pike row (another pikeman
 * next to it) ×2 — it takes two pikemen to stop an elephant. Other pairs: typeBonus.
 */
function typeBonusAt(s: GameState, att: Unit, def: Unit, attacking: boolean): number {
  if (PIKES.includes(att.type) && def.type === 'elephant') return inPikeRow(s, att) ? 2 : 1.5;
  if (attacking && def.type === 'elephant' && UNIT_TRAITS[att.type] === 'vsElephant') return 2;
  // archers over foot and riders over archers work only when they strike, not when they are struck
  if (!attacking && ((MELEE_CAVALRY.includes(att.type) && ARCHERS.includes(def.type)) || (ARCHERS.includes(att.type) && FOOT.includes(def.type)))) return 1;
  return typeBonus(att.type, def.type);
}

function typeBonus(att: UnitType, def: UnitType): number {
  if (PIKES.includes(att) && CAVALRY.includes(def)) return 2;
  if (att === 'elephant' && MELEE_CAVALRY.includes(def)) return 1.5;
  if (MELEE_CAVALRY.includes(att) && ARCHERS.includes(def)) return 1.5;
  if (ARCHERS.includes(att) && FOOT.includes(def)) return def === 'legionary' ? 1 : 1.5; // legion shields (testudo)
  return 1;
}

function defenseBonus(s: GameState, d: Unit, attacker: Unit): number {
  const t = tileAt(s, d.x, d.y)!;
  let b = 1;
  if (t.cityId) {
    const c = s.cities[t.cityId];
    if (c.owner === d.owner) {
      const owner = player(s, d.owner);
      const wall = owner.civId === 'seljuk' ? 2.5 : 3; // Səlcuqlu: an army people, weaker walls
      b = c.walls ? wall + (owner.techs.includes('greatWall') ? 1 : 0) + (owner.techs.includes('castle') ? 1 : 0) : 1.5;
      if (owner.techs.includes('hillForts')) b += 0.5;
    }
    if (attacker.type === 'catapult') {
      const at = player(s, attacker.owner).techs;
      b /= at.includes('shahiCannon') || at.includes('artillery') ? 3 : 2;
    }
  } else if (t.terrain === 'mountain') b = mountainDefense(s, d.owner);
  else if (t.terrain === 'forest') b = 1.25;
  return Math.max(b, 0.5);
}

/** Mountain defence: ×1.5. Maratha hold hills best: ×1.75. */
export function mountainDefense(s: GameState, owner: string): number {
  return player(s, owner).civId === 'maratha' ? 1.75 : 1.5;
}

/**
 * Cannons by position: Böyük batareya (Fransa) — a cannon with another friendly cannon next to it +2;
 * Fil topları (Baburlular) — a cannon next to a friendly war elephant +2.
 */
export function cannonBonus(s: GameState, u: Unit): number {
  if (u.type !== 'catapult') return 0;
  const t = player(s, u.owner).techs;
  // doctrine: Fransa and Baburlular have this from the start; their own tech adds +1
  const civ = player(s, u.owner).civId;
  const battery = t.includes('artilleryCorps') || civ === 'france';
  const elephants = t.includes('mughalArtillery') || civ === 'mughal';
  if (!battery && !elephants) return 0;
  let bonus = 0;
  const next = neighbors(s, u.x, u.y).map((n) => unitAt(s, n.x, n.y)).filter((o): o is Unit => !!o && o.owner === u.owner);
  if (battery && next.some((o) => o.type === 'catapult')) bonus += civ === 'france' && t.includes('artilleryCorps') ? 3 : 2;
  if (elephants && next.some((o) => o.type === 'elephant')) bonus += civ === 'mughal' && t.includes('mughalArtillery') ? 3 : 2;
  return bonus;
}

/** Fit verən ox (Böyük Hun): archers' hits slow the target by 1 move next round */
export const WHISTLING: UnitType[] = ['archer', 'horseArcher'];

/** Doctrine defence: Maratha foot -1 on open field */
function doctrineDefense(s: GameState, d: Unit, t: Tile | undefined): number {
  const civ = player(s, d.owner).civId;
  if (civ === 'maratha' && FOOT.includes(d.type) && t?.terrain === 'field' && !t.cityId) return -1;
  return 0;
}

/**
 * Attack bonuses that depend on where the fight is:
 * Üzəngi — riders +1 against a unit on open field; Polad — foot soldiers +1 more against a city.
 */
export function situationalAttack(s: GameState, a: Unit, d: Unit): number {
  const p = player(s, a.owner);
  const t = tileAt(s, d.x, d.y);
  let b = 0;
  if (CAVALRY.includes(a.type) && a.type !== 'elephant' && hasTech(p.techs, p.civId, 'stirrup') && t?.terrain === 'field' && !t.cityId) b += 1;
  if (FOOT.includes(a.type) && p.techs.includes('steel') && t?.cityId) b += 1;
  // Yaponiya: a samurai below 3 health fights on with +2
  if (a.type === 'samurai' && p.civId === 'japan' && a.hp < 3) b += 2;
  // Dəvə qorxusu: a rider standing next to an enemy Zənburək hits 1 less (horses shy at camels)
  if (CAVALRY.includes(a.type) && a.type !== 'elephant' && camelNear(s, a)) b -= 1;
  return b;
}

function camelNear(s: GameState, a: Unit): boolean {
  return neighbors(s, a.x, a.y).some((t) => {
    const o = unitAt(s, t.x, t.y);
    return !!o && o.type === 'zamburak' && o.owner !== a.owner && hostile(s, a.owner, o.owner);
  });
}

function decimalBonus(s: GameState, u: Unit): number {
  const p = player(s, u.owner);
  if (!p.techs.includes('decimalArmy')) return 0;
  const friends = neighbors(s, u.x, u.y).filter((t) => {
    const o = unitAt(s, t.x, t.y);
    return o && o.owner === u.owner;
  }).length;
  return friends >= 2 ? 1 : 0;
}

export interface CombatResult {
  damage: number;
  retaliation: number;
}

/**
 * Damage = share of force × (attack + 2) × 2.25. At attack 2 this is the old ×4.5; higher attack no longer
 * counts twice (old: 4 → 18, 6 → 27; now 4 → 13.5, 6 → 18), low attack hurts a little more.
 */
const DMG_BASE = 2;
const DMG_SCALE = 2.25;

export function previewCombat(s: GameState, a: Unit, d: Unit): CombatResult {
  const as = unitStats(s, a);
  const ds = unitStats(s, d);
  const dTile = tileAt(s, d.x, d.y);
  const malazgird = CIVS[player(s, a.owner).civId].enemyLandAttack && !!dTile?.owner && dTile.owner !== a.owner ? 1 : 0;
  const kingHunt = CIVS[player(s, a.owner).civId].kingHunter && d.type === 'king' ? 2 : 0;
  // Nizəli atlı fil ilə döyüşəndə +1 hücum
  const lancerVsElephant = d.type === 'elephant' && isLancer(s, a) ? 1 : 0;
  const aAtk = (as.attack + decimalBonus(s, a) + malazgird + kingHunt + cannonBonus(s, a) + situationalAttack(s, a, d) + lancerVsElephant + traitAttack(s, a, d)) * Math.max(typeBonusAt(s, a, d, true), chargeBonus(s, a, d));
  // Yurd müdafiəsi (tengri): +0.5 defence anywhere on your own land
  const holy = dTile?.owner === d.owner && player(s, d.owner).techs.includes('tengri') ? 0.5 : 0;
  const dDoc = doctrineDefense(s, d, dTile);
  const dDef = Math.max(0.5, ds.defense + decimalBonus(s, d) + holy + dDoc + traitDefense(s, d, a)) * typeBonusAt(s, d, a, false);
  const aForce = aAtk * (a.hp / as.hp);
  const dForce = dDef * (d.hp / ds.hp) * defenseBonus(s, d, a);
  const total = aForce + dForce || 1;
  const damage = Math.max(1, Math.round((aForce / total) * (aAtk + DMG_BASE) * DMG_SCALE));
  const inRange = dist(a.x, a.y, d.x, d.y) <= ds.range;
  const retaliation = d.hp - damage > 0 && inRange ? Math.round((dForce / total) * (dDef + DMG_BASE) * DMG_SCALE) : 0;
  return { damage, retaliation };
}

// ---------- territory & cities ----------

export function claimTerritory(s: GameState, c: City): void {
  const r = c.level >= 3 ? 2 : 1;
  for (let dy = -r; dy <= r; dy++)
    for (let dx = -r; dx <= r; dx++) {
      const t = tileAt(s, c.x + dx, c.y + dy);
      if (!t) continue;
      if (t.ownerCity && t.ownerCity !== c.id && s.cities[t.ownerCity]?.owner) continue; // already someone's
      t.owner = c.owner ?? undefined;
      t.ownerCity = c.id;
    }
}

/** Transfer a city and all its territory to a new owner */
export function setCityOwner(s: GameState, c: City, owner: string | null): void {
  c.owner = owner;
  c.isCapital = false;
  // Osmanlı: a conquered town works on at once — its villagers stay and join the new owner
  const keep = !!owner && player(s, owner).civId === 'ottoman';
  for (const t of s.tiles)
    if (t.ownerCity === c.id) {
      t.owner = owner ?? undefined;
      if (!t.building) continue;
      if (keep && t.building.worked) player(s, owner!).villagers += 1;
      else t.building.worked = false; // the old owner's villagers go home
    }
  claimTerritory(s, c);
}

export function strongestCity(s: GameState, pid: string): City | undefined {
  return citiesOf(s, pid).sort((a, b) => b.level - a.level || b.pop - a.pop)[0];
}

/** Gold a city earns each round while a road joins it to its capital */
export const ROAD_LINK_GOLD = game.numbers.roadLinkGold;

export function connectedToCapital(s: GameState, c: City): boolean {
  if (!c.owner) return false;
  const cap = citiesOf(s, c.owner).find((cc) => cc.isCapital);
  if (!cap || cap.id === c.id) return false;
  const seen = new Set<string>([`${c.x},${c.y}`]);
  const q: [number, number][] = [[c.x, c.y]];
  while (q.length) {
    const [x, y] = q.shift()!;
    if (x === cap.x && y === cap.y) return true;
    for (const t of neighbors(s, x, y)) {
      const k = `${t.x},${t.y}`;
      if (seen.has(k)) continue;
      if (!(t.road || t.cityId) || t.owner !== c.owner) continue;
      seen.add(k);
      q.push([t.x, t.y]);
    }
  }
  return false;
}


export function cityBuildings(s: GameState, c: City): Tile[] {
  return s.tiles.filter((t) => t.ownerCity === c.id && t.building && isWorkplace(t.building.type));
}

export function workedCount(s: GameState, c: City): number {
  return cityBuildings(s, c).filter((t) => t.building!.worked).length;
}

/**
 * Villagers are one pool for the whole empire: you train them in cities,
 * and any free villager can work any building on your land.
 */
export function totalVillagers(s: GameState, pid: string): number {
  return s.players.find((p) => p.id === pid)?.villagers ?? 0;
}

export function workedBuildings(s: GameState, pid: string): Tile[] {
  return s.tiles.filter((t) => t.owner === pid && t.building?.worked && isWorkplace(t.building.type));
}

export function freeVillagers(s: GameState, pid: string): number {
  return totalVillagers(s, pid) - workedBuildings(s, pid).length;
}

/** What a building yields per round when a villager works it */
export function buildingYield(p: Player, type: BuildingType, level = 1): Partial<Resources> {
  if (!isWorkplace(type)) return {};
  const y = LEVEL_YIELD[type as Workplace][Math.min(MAX_BUILDING_LEVEL, Math.max(1, level)) - 1];
  // Dağ sərvəti: every working quarry +1 stone, every working gold mine +1 gold (any level)
  if (hasTech(p.techs, p.civId, 'mountainWealth')) {
    if (type === 'quarry') return { ...y, stone: (y.stone ?? 0) + 1 };
    if (type === 'goldmine') return { ...y, gold: (y.gold ?? 0) + 1 };
  }
  return y;
}

export interface Income {
  resources: Resources;
}

export function playerIncome(s: GameState, p: Player): Resources {
  const r: Resources = { food: 0, wood: 0, stone: 0, gold: 0 };
  // in rebellion nothing comes in — except, with Şah yolu, from towns tied to the capital by road
  const loyalOnly = p.rebellion > 0 && (p.techs.includes('royalRoad') || p.civId === 'persia');
  if (p.rebellion > 0 && !loyalOnly) return r;
  for (const c of citiesOf(s, p.id)) {
    if (loyalOnly && !c.isCapital && !connectedToCapital(s, c)) continue;
    r.gold += 1 + Math.floor(c.level / 2);
    // Bazar: only a city that has built its market earns the extra gold
    if (hasTech(p.techs, p.civId, 'market') && cityHasMarket(s, c.id)) r.gold += 1;
    if (p.techs.includes('registan')) r.gold += 1;
    if (connectedToCapital(s, c)) {
      // a city joined to the capital by road trades with it: always +1 gold, more with research
      r.gold += ROAD_LINK_GOLD;
      if (p.techs.includes('silkRoad')) r.gold += 2;
      else if (hasTech(p.techs, p.civId, 'trade')) r.gold += 1;
      if (p.techs.includes('romanRoads')) r.gold += 1;
      if (p.techs.includes('caravan')) r.gold += 1;
    }
    if (c.isCapital && p.techs.includes('tore')) r.gold += 1;
    if (p.techs.includes('divan')) r.gold += 1;
    // Liman ticarəti: as much gold as the city's best port level (1 / 2 / 3)
    if (p.techs.includes('harbourTrade')) r.gold += Math.max(0, ...s.tiles.filter((t) => t.ownerCity === c.id).map(portLevel));
    if (p.civId === 'england' && s.tiles.some((t) => t.ownerCity === c.id && portLevel(t) > 0)) r.gold += 1;
    if (p.civId === 'spain' && overseas(s, p.id, c)) r.gold += 2; // a town across the sea
    // Tərsanə (port level 3): the city +1 gold
    if (s.tiles.some((t) => t.ownerCity === c.id && portLevel(t) >= 3)) r.gold += 1;
    // only buildings with a villager produce anything
    for (const t of cityBuildings(s, c)) {
      const b = t.building!;
      if (!b.worked || b.growIn > 0) continue;
      const y = buildingYield(p, b.type, b.level ?? 1);
      (Object.keys(y) as (keyof Resources)[]).forEach((k) => (r[k] += y[k] ?? 0));
    }
  }
  // Rəsədxana: +1 gold for every 5 techs researched, at most +4
  if (p.techs.includes('observatory')) r.gold += Math.min(4, Math.floor(p.techs.length / 5));
  r.gold += caravanGold(s, p.id) + pearlGold(s, p.id);
  return r;
}

/** A city on another landmass than its capital (İspaniya's colonies) */
export function overseas(s: GameState, pid: string, c: City): boolean {
  const cap = citiesOf(s, pid).find((x) => x.isCapital);
  if (!cap || cap.id === c.id) return false;
  const seen = new Set<number>([cap.y * s.width + cap.x]);
  const queue = [cap as { x: number; y: number }];
  while (queue.length) {
    const at = queue.pop()!;
    for (const n of neighbors(s, at.x, at.y)) {
      const i = n.y * s.width + n.x;
      if (seen.has(i) || !(isLand(n) || n.road)) continue;
      if (n.x === c.x && n.y === c.y) return false;
      seen.add(i);
      queue.push(n);
    }
  }
  return true;
}

// ---------- coast, markets, caravans, pearls ----------

/** Water right next to land (fisheries and ports go here) */
export function isCoast(s: GameState, t: Tile): boolean {
  return (t.terrain === 'water' || t.terrain === 'ocean') && neighbors(s, t.x, t.y).some(isLand);
}

export function cityHasMarket(s: GameState, cityId: string): boolean {
  return s.tiles.some((t) => t.ownerCity === cityId && t.building?.type === 'market');
}

export function marketsOf(s: GameState, pid: string): Tile[] {
  return s.tiles.filter((t) => t.owner === pid && t.building?.type === 'market');
}

/** At a market: give 3, get 1 */
export const EXCHANGE_RATE = game.numbers.exchangeRate;

/** Səfəvi trade houses: give 2, get 1 */
export function exchangeRate(p: Pick<Player, 'civId'>): number {
  return p.civId === 'safavid' ? 2 : EXCHANGE_RATE;
}

/** Gold a caravan brings to each end of a road between two markets */
export const CARAVAN_GOLD = game.numbers.caravanGold;
/** A market earns from at most this many partners */
export const CARAVAN_MAX = game.numbers.caravanMax;

/**
 * Caravans: markets joined by roads (city squares count as road) through your own or your
 * allies' land trade with each other. For each market: the other markets it reaches.
 */
export function caravanLinks(s: GameState, pid: string): Map<string, string[]> {
  const out = new Map<string, string[]>();
  const mine = marketsOf(s, pid);
  if (!mine.length) return out;
  const friends = new Set([pid, ...allies(s, pid)]);
  const isNode = (t: Tile) => (t.road || !!t.cityId) && !!t.owner && friends.has(t.owner);
  const markets = s.tiles.filter((t) => t.building?.type === 'market' && t.owner && friends.has(t.owner));
  // road networks: flood each component once
  const comp = new Map<number, number>();
  let next = 0;
  for (const t of s.tiles) {
    const i0 = t.y * s.width + t.x;
    if (!isNode(t) || comp.has(i0)) continue;
    const id = next++;
    const q = [t];
    comp.set(i0, id);
    while (q.length) {
      const c = q.pop()!;
      for (const n of neighbors(s, c.x, c.y)) {
        const ni = n.y * s.width + n.x;
        if (comp.has(ni) || !isNode(n)) continue;
        comp.set(ni, id);
        q.push(n);
      }
    }
  }
  // a market joins every network that touches it
  const nets = (m: Tile) => new Set(neighbors(s, m.x, m.y).map((n) => comp.get(n.y * s.width + n.x)).filter((x): x is number => x !== undefined));
  const netsOf = new Map(markets.map((m) => [m, nets(m)]));
  for (const m of mine) {
    const a = netsOf.get(m)!;
    const partners = markets.filter((o) => o !== m && [...netsOf.get(o)!].some((x) => a.has(x))).map((o) => `${o.x},${o.y}`);
    out.set(`${m.x},${m.y}`, partners);
  }
  return out;
}

export function caravanGold(s: GameState, pid: string): number {
  let g = 0;
  for (const partners of caravanLinks(s, pid).values()) g += CARAVAN_GOLD * Math.min(CARAVAN_MAX, partners.length);
  return g;
}

/** Gold a ship earns each round while it holds a pearl bed */
export const PEARL_GOLD = game.numbers.pearlGold;

export function pearlGold(s: GameState, pid: string): number {
  // pearls only count in open water: a bed next to land (older saves) pays nothing
  return unitsOf(s, pid).filter((u) => {
    const t = tileAt(s, u.x, u.y);
    return isNaval(u.type) && t?.resource === 'pearl' && !isCoast(s, t);
  }).length * PEARL_GOLD;
}


export function score(s: GameState, pid: string): number {
  const p = player(s, pid);
  const cs = citiesOf(s, pid);
  return (
    cs.length * 100 +
    cs.reduce((a, c) => a + c.level * 40, 0) +
    p.villagers * 5 +
    p.techs.length * 30 +
    Math.floor(p.resources.gold / 5) + // treasury
    unitsOf(s, pid).reduce((a, u) => a + 1 + (u.cargo?.length ?? 0), 0) * 10 +
    s.tiles.filter((t) => t.owner === pid).length * 5
  );
}
