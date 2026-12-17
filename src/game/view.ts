import { mappedTiles, visibleTiles } from './rules';
import type { Frame } from './turn';
import type { City, GameState, Tile, Unit } from './types';
import { hasTech } from './techs';

/** What one player last saw of tiles and cities now out of sight (kept by the server) */
export interface FogMemory {
  tiles: Record<number, Pick<Tile, 'building' | 'road' | 'roadHp' | 'owner' | 'ownerCity' | 'resource'>>;
  cities: Record<string, City>;
}

/** Note everything the player sees right now */
export function remember(s: GameState, pid: string, mem: FogMemory): void {
  const vis = visibleTiles(s, pid);
  for (const i of [...vis, ...mappedTiles(s, pid)]) {
    const t = s.tiles[i];
    mem.tiles[i] = { building: t.building ? { ...t.building } : undefined, road: t.road, roadHp: t.roadHp, owner: t.owner, ownerCity: t.ownerCity, resource: t.resource };
  }
  for (const c of Object.values(s.cities)) if (vis.has(c.y * s.width + c.x)) mem.cities[c.id] = { ...c };
}

/**
 * What one player is allowed to know (used by the online server):
 * enemy units out of sight are removed, rivals' stockpiles are hidden and
 * unexplored tiles don't reveal what is built on them.
 */
export function viewFor(s: GameState, pid: string, mem?: FogMemory): GameState {
  const v: GameState = JSON.parse(JSON.stringify(s));
  const me = v.players.find((p) => p.id === pid);
  const vis = visibleTiles(s, pid);
  // Böyük xəritə: rival land is known up to date, but its units are not shown
  const mapped = mappedTiles(s, pid);
  for (const id of Object.keys(v.units)) {
    const u = v.units[id];
    if (u.owner !== pid && !vis.has(u.y * v.width + u.x)) delete v.units[id];
    else if (u.owner !== pid && u.cargo) u.cargo = u.cargo.map((c) => ({ ...c, name: undefined }));
  }
  // only the offers you sent or got
  if (v.diplomacy) {
    v.diplomacy.offers = v.diplomacy.offers.filter((o) => o.from === pid || o.to === pid);
    v.diplomacy.lastOffer = undefined;
  }
  // Share the diplomatic graph only among peoples this player has already met.
  const known = new Set([pid, ...(me?.met ?? [])]);
  const knownPlayers = v.players.filter((p) => known.has(p.id));
  v.worldRelations = [];
  for (let i = 0; i < knownPlayers.length; i++) {
    for (let j = i + 1; j < knownPlayers.length; j++) {
      const a = knownPlayers[i], b = knownPlayers[j];
      const key = a.id < b.id ? `${a.id}|${b.id}` : `${b.id}|${a.id}`;
      const until = s.diplomacy?.warGrace?.[key];
      v.worldRelations.push({ a: a.id, b: b.id,
        treaty: s.diplomacy?.relations?.[key] ?? 'war',
        warGrace: until == null ? 0 : Math.max(0, until - s.round),
        embassy: hasTech(a.techs, a.civId, 'embassy') && hasTech(b.techs, b.civId, 'embassy'),
      });
    }
  }
  for (const p of v.players) {
    // Statistics are public only after the game has ended.
    if (!s.over) delete p.stats;
    // soldiers on rivals' ships are hidden
    if (p.id === pid) continue;
    p.resources = { food: 0, wood: 0, stone: 0, gold: 0 };
    p.explored = [];
  }
  if (me) {
    for (const t of v.tiles) {
      const i = t.y * v.width + t.x;
      if (me.explored[i] || mapped.has(i)) {
        // explored but out of sight: show it the way this player last saw it
        const old = mem && !vis.has(i) && !mapped.has(i) ? mem.tiles[i] : undefined;
        if (old) Object.assign(t, { building: old.building, road: old.road, roadHp: old.roadHp, owner: old.owner, ownerCity: old.ownerCity, resource: old.resource });
        continue;
      }
      t.building = undefined;
      t.road = undefined;
      t.roadHp = undefined;
      t.resource = undefined;
    }
    if (mem)
      for (const c of Object.values(v.cities))
        if (!vis.has(c.y * v.width + c.x) && mem.cities[c.id]) v.cities[c.id] = { ...mem.cities[c.id] };
  }
  return v;
}

/** One replay step for a player: only the units they could see at that moment */
export interface CompactFrame {
  units: Record<string, Unit>;
  cities: Record<string, City>;
  events: number;
}

export function compactFrames(frames: Frame[], pid: string, mem?: FogMemory): CompactFrame[] {
  return frames.map((f) => {
    const vis = visibleTiles(f.state, pid);
    const units: Record<string, Unit> = {};
    for (const u of Object.values(f.state.units)) if (u.owner === pid || vis.has(u.y * f.state.width + u.x)) units[u.id] = u;
    // cities out of sight keep the look the player last knew
    const cities: Record<string, City> = {};
    for (const [id, c] of Object.entries(f.state.cities)) cities[id] = vis.has(c.y * f.state.width + c.x) || !mem?.cities[id] ? c : mem.cities[id];
    return { units, cities, events: f.events };
  });
}

/** Rebuild full frames on the client from the final view */
export function expandFrames(view: GameState, compact: CompactFrame[]): Frame[] {
  return compact.map((c) => ({ state: { ...view, units: c.units, cities: c.cities }, events: c.events }));
}
