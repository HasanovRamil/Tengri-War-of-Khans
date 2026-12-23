import { isBot } from './order';
import { CIVS, type PlayStyle } from './civs';
import { ALL_TECHS, civTechId, techCost, techTreeFor } from './techs';
import { aiDiplomacy, hostile, relation } from './diplomacy';
import {
  armyCount,
  buildingCost,
  unitCost,
  upgradeBlocker,
  shipUpgradeInfo,
  upgradeCost,
  availableTechs,
  buildableHere,
  marketsOf,
  canAfford,
  cargoRoom,
  citiesOf,
  dist,
  isLand,
  isNaval,
  neighbors,
  player,
  previewCombat,
  raidTargets,
  isBridge,
  reachable,
  trainableUnits,
  armyOf,
  royalUnitOf,
  rulerLevel,
  freeVillagers,
  isWorkplace,
  canTrainSoldier,
  canTrainShip,
  canTrainVillager,
  unitAt,
  unitStats,
  unitsOf,
  visibleTiles, cityBarracksLevel, BARRACKS_TECHS } from './rules';
import { applyOrder, clone } from './turn';
import type { BuildingType, GameEvent, GameState, Order, Player, Unit, UnitType } from './types';

/** Land masses: tile index -> island number (water = -1) */
function islands(s: GameState): Int32Array {
  const id = new Int32Array(s.tiles.length).fill(-1);
  let next = 0;
  for (let i = 0; i < s.tiles.length; i++) {
    if (id[i] !== -1 || !isLand(s.tiles[i])) continue;
    const stack = [i];
    id[i] = next;
    while (stack.length) {
      const j = stack.pop()!;
      const t = s.tiles[j];
      for (const n of neighbors(s, t.x, t.y)) {
        const k = n.y * s.width + n.x;
        if (id[k] === -1 && (isLand(n) || n.road)) {
          id[k] = next;
          stack.push(k);
        }
      }
    }
    next++;
  }
  return id;
}

/**
 * Simple computer opponent. It plans against a private copy of the state and
 * keeps only orders that succeed there, so its plan is always self-consistent.
 */
/**
 * Research forks: the computer takes the side that fits its nation's play style and never
 * the other one (Taxıl anbarı ⟷ Ticarət yolu, Üzəngi ⟷ Ordugah, Zireh ⟷ Qala,
 * Toplu gəmi ⟷ Liman ticarəti, Divan ⟷ Mədrəsə; a civ's own tech stands in for its slot).
 */
const FORK_PICK: Record<PlayStyle, string[]> = {
  military: ['granary', 'stirrup', 'armor', 'cannonShips', 'madrasa'],
  economy: ['trade', 'stirrup', 'armor', 'harbourTrade', 'divan'],
  defense: ['granary', 'stirrup', 'castle', 'harbourTrade', 'madrasa'],
  maneuver: ['granary', 'camp', 'armor', 'harbourTrade', 'madrasa'],
  naval: ['trade', 'stirrup', 'armor', 'cannonShips', 'divan'],
};

function forkSkip(p: Player, techId: string): boolean {
  const t = techTreeFor(p.civId).find((x) => x.id === techId);
  if (!t?.excludes) return false;
  const want = FORK_PICK[CIVS[p.civId].style].map((id) => civTechId(p.civId, id));
  // skip this side when the style wants the other one
  return !want.includes(t.id) && want.includes(t.excludes);
}

/** A villager's first workplaces, best first: they bring wood or food (the lumber hut costs food only) */
const FIRST_JOBS: BuildingType[] = ['lumber', 'hunter', 'gatherer', 'farm', 'fishery'];

export function planAI(state: GameState, pid: string): Order[] {
  const originalPlayer = player(state, pid);
  if (!originalPlayer.alive) return [];
  const s = clone(state);
  for (const u of Object.values(s.units)) {
    u.startX = u.x;
    u.startY = u.y;
    u.moved = false;
    u.attacked = false;
  }
  const p = player(s, pid);
  if (!p.alive) return [];
  const orders: Order[] = [];
  const tryOrder = (o: Order) => {
    const ev: GameEvent[] = [];
    applyOrder(s, p, o, ev);
    const ok = !ev.some((e) => e.kind === 'fail');
    if (ok) orders.push(o);
    return ok;
  };

  // 0. diplomacy: ask for peace when beaten, trade surplus, sometimes break an old peace
  let seed = (state.seed ^ (state.round * 7919) ^ (Number(pid.slice(1)) * 104729)) >>> 0;
  const rnd = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  };
  for (const o of aiDiplomacy(s, pid, rnd)) tryOrder(o);
  // a seat handed to the computer plays at the game's difficulty too
  const diff = isBot(p) ? (state.difficulty ?? 'normal') : 'normal';
  // easy rivals are slower and more careful; hard ones take more risks
  const lazy = () => diff === 'easy' && rnd() < 0.5;

  // 0b. a kingdom with neither a villager nor a workplace has no income but gold: its first wood, food
  // and research go to a workplace. Some starts have no fruit or animals, and a barracks bought first
  // left such a rival stuck for the whole game.
  const jobsWith = (ids: string[]) => {
    const can = new Set<BuildingType>();
    for (const t of s.tiles) if (t.owner === pid) for (const b of buildableHere(s, { ...p, techs: ids }, t)) can.add(b);
    return FIRST_JOBS.filter((b) => can.has(b));
  };
  const idle = () => p.villagers === 0 && !s.tiles.some((t) => t.owner === pid && t.building && isWorkplace(t.building.type));
  const first = idle() && !jobsWith(p.techs).length;

  // 1. research the cheapest useful tech; the barracks techs (Dəmirçilik, Atçılıq, Ox atma, Mühasirə) count one tier cheaper
  const barracksIds = BARRACKS_TECHS.map((id) => civTechId(p.civId, id));
  const aiTier = (t: { id: string; tier: number }) => t.tier - (barracksIds.includes(t.id) ? 1 : 0);
  // at war and losing: learn diplomacy first, so peace can be offered
  const atWar = s.players.some((o) => o.alive && o.id !== pid && (p.met ?? []).includes(o.id) && relation(s, pid, o.id) === 'war');
  const techs = availableTechs(p, s.diplomacyMode)
    .filter((id) => !forkSkip(p, id))
    .map((id) => ALL_TECHS[id])
    .sort((a, b) => (atWar && a.id === 'embassy' ? -1 : atWar && b.id === 'embassy' ? 1 : aiTier(a) - aiTier(b)));
  if (first) {
    const rank = (id: string) => {
      const jobs = jobsWith([...p.techs, id]);
      return jobs.length ? FIRST_JOBS.indexOf(jobs[0]) : FIRST_JOBS.length;
    };
    const ranks = new Map(techs.map((t) => [t.id, rank(t.id)]));
    techs.sort((a, b) => ranks.get(a.id)! - ranks.get(b.id)!);
  }
  for (const t of techs) {
    if (p.resources.gold - 2 >= techCost(t, citiesOf(s, pid).length, p.civId, p.techs, s.diplomacyMode)) {
      if (!lazy()) tryOrder({ kind: 'research', techId: t.id });
      break;
    }
  }

  // 1b. one barracks per city so AI can train an army; the wood for a first workplace is kept back
  const left = { ...p.resources };
  for (const [k, v] of Object.entries(buildingCost(p, 'barracks'))) left[k as keyof typeof left] -= v ?? 0;
  const jobFirst = idle() && !jobsWith(p.techs).some((b) => canAfford(left, buildingCost(p, b)));
  if (!jobFirst && canAfford(p.resources, buildingCost(p, 'barracks')))
    for (const c of citiesOf(s, pid)) {
      if (cityBarracksLevel(s, c.id) > 0) continue;
      const spot = s.tiles.find((t) => t.ownerCity === c.id && buildableHere(s, p, t).includes('barracks'));
      if (spot && tryOrder({ kind: 'build', x: spot.x, y: spot.y, building: 'barracks' })) break;
    }

  // 2. one market per city once it is known (trade and caravans)
  if (canAfford(p.resources, buildingCost(p, 'market')))
    for (const c of citiesOf(s, pid)) {
      const spot = s.tiles.find((t) => t.ownerCity === c.id && buildableHere(s, p, t).includes('market'));
      if (spot && tryOrder({ kind: 'build', x: spot.x, y: spot.y, building: 'market' })) break;
    }

  // build economy on own tiles
  for (const t of s.tiles) {
    if (t.owner !== pid) continue;
    for (const b of buildableHere(s, p, t)) {
      if (b === 'road' || b === 'walls' || b === 'port' || b === 'barracks') continue;
      const cost = buildingCost(p, b);
      // before the first villager: no mines, and never the food he costs
      if (p.villagers === 0 && (!FIRST_JOBS.includes(b) || p.resources.food - (cost.food ?? 0) < 2)) break;
      if (canAfford(p.resources, cost)) tryOrder({ kind: 'build', x: t.x, y: t.y, building: b });
      break;
    }
  }

  // 2b. at a market, turn a big pile into what we lack
  if (marketsOf(s, pid).length) {
    const rich = (['food', 'wood', 'stone', 'gold'] as const).find((k) => p.resources[k] >= 12);
    const poor = (['food', 'wood', 'stone', 'gold'] as const).find((k) => p.resources[k] <= 2 && k !== rich);
    if (rich && poor) for (let i = 0; i < 2; i++) tryOrder({ kind: 'exchange', give: rich, get: poor });
  }

  // land masses and what lies beyond the sea
  const isle = islands(s);
  const seen = (x: number, y: number) => p.explored[y * s.width + x] === 1;
  const targetCities = Object.values(s.cities).filter((c) => c.owner !== pid && hostile(s, pid, c.owner) && seen(c.x, c.y));
  const homeIsles = new Set(citiesOf(s, pid).map((c) => isle[c.y * s.width + c.x]));
  const overseas = targetCities.filter((c) => !homeIsles.has(isle[c.y * s.width + c.x]));
  const nothingAtHome = !targetCities.some((c) => homeIsles.has(isle[c.y * s.width + c.x]));
  const fogTiles = s.tiles.filter((t) => !seen(t.x, t.y) && t.terrain !== 'ocean');
  const homeFog = fogTiles.some((t) => homeIsles.has(isle[t.y * s.width + t.x]));
  // nothing left to find or take at home: the sea is the only way forward
  const explore = nothingAtHome && overseas.length === 0 && !homeFog && fogTiles.length > 0;
  const needFleet = nothingAtHome && (overseas.length > 0 || explore);

  // 2a. one port per coastal city once boats are known (sooner when the sea is the only way out)
  if (p.techs.includes('sailing') || (needFleet && p.techs.includes('fishing')))
    for (const c of citiesOf(s, pid)) {
      if (s.tiles.some((t) => t.ownerCity === c.id && t.building?.type === 'port')) continue;
      const spot = s.tiles.find((t) => t.ownerCity === c.id && buildableHere(s, p, t).includes('port'));
      if (spot && canAfford(p.resources, buildingCost(p, 'port'))) tryOrder({ kind: 'build', x: spot.x, y: spot.y, building: 'port' });
    }

  // 2b. train villagers for idle buildings (keep food for a first soldier), then put them to work
  const idleCount = s.tiles.filter((t) => t.owner === pid && t.building && !t.building.worked && isWorkplace(t.building.type)).length;
  // the first villager always comes first: without one there is no income at all
  const reserve = armyCount(s, pid) < 2 && p.villagers > 0 ? 3 : 0;
  const home = citiesOf(s, pid)[0];
  for (let i = freeVillagers(s, pid); i < idleCount && home; i++) {
    if (!canTrainVillager(s, pid) || p.resources.food - 2 < reserve) break;
    tryOrder({ kind: 'trainVillager', cityId: home.id });
  }
  for (const t of s.tiles) {
    if (t.owner !== pid || !t.building || t.building.worked || !isWorkplace(t.building.type)) continue;
    if (freeVillagers(s, pid) <= 0) break;
    tryOrder({ kind: 'assign', x: t.x, y: t.y, on: true });
  }

  // 2c. raise worked buildings when the tech is known and there is something to spare
  for (const t of s.tiles) {
    if (t.owner !== pid || !t.building?.worked || upgradeBlocker(p, t)) continue;
    const cost = upgradeCost(p, t);
    if (cost && canAfford(p.resources, cost)) tryOrder({ kind: 'upgrade', x: t.x, y: t.y });
  }
  // 2c. barracks: raise them when smithing / armor are ready
  for (const t of s.tiles) {
    if (t.owner !== pid || t.building?.type !== 'barracks' || upgradeBlocker(p, t)) continue;
    const cost = upgradeCost(p, t);
    if (cost && canAfford(p.resources, cost)) tryOrder({ kind: 'upgrade', x: t.x, y: t.y });
  }

  // 2d. ports: raise them once the sea techs allow (more ship places, bigger ships)
  for (const t of s.tiles) {
    if (t.owner !== pid || t.building?.type !== 'port' || upgradeBlocker(p, t)) continue;
    const cost = upgradeCost(p, t);
    if (cost && canAfford(p.resources, { ...cost, gold: (cost.gold ?? 0) + 2 })) tryOrder({ kind: 'upgrade', x: t.x, y: t.y });
  }
  // 2e. an old boat resting in its port is made bigger instead of building a new ship
  for (const u of unitsOf(s, pid)) {
    if (!isNaval(u.type) || u.fresh || u.moved || u.attacked) continue;
    const info = shipUpgradeInfo(s, u);
    if (!('text' in info) && canAfford(p.resources, { ...info.cost, gold: (info.cost.gold ?? 0) + 2 })) tryOrder({ kind: 'upgradeShip', unitId: u.id });
  }

  // 3. units: capture, attack, advance (the AI only knows what it has seen)
  const vis = visibleTiles(s, pid);
  const nearest = <T extends { x: number; y: number }>(u: Unit, list: T[]) => {
    let best: T | undefined;
    let bd = Infinity;
    for (const g of list) {
      const d = dist(u.x, u.y, g.x, g.y);
      if (d < bd) {
        bd = d;
        best = g;
      }
    }
    return best;
  };
  const stepToward = (u: Unit, goal: { x: number; y: number }) => {
    let best: [number, number] | undefined;
    let bd = dist(u.x, u.y, goal.x, goal.y);
    for (const k of reachable(s, u).keys()) {
      const [x, y] = k.split(',').map(Number);
      const d = dist(x, y, goal.x, goal.y);
      if (d < bd) {
        bd = d;
        best = [x, y];
      }
    }
    if (best) tryOrder({ kind: 'move', unitId: u.id, x: best[0], y: best[1] });
  };

  // mend our burned fields and mines
  for (const t of s.tiles) if (t.owner === pid && (t.building?.hp !== undefined || t.roadHp !== undefined)) tryOrder({ kind: 'repair', x: t.x, y: t.y });

  // burn an enemy building or kill its villager: from the tile itself, or from range for archers and siege;
  // a bridge cuts the enemy's way across the water; a plain road only once there is nothing better to do
  const raid = (u: Unit, roads: boolean): boolean => {
    const me = s.units[u.id];
    if (!me || me.attacked || me.type === 'king' || (diff === 'easy' && rnd() < 0.5)) return false;
    const r = unitStats(s, me).range;
    let best: { x: number; y: number; target: 'building' | 'villager' | 'road'; d: number } | undefined;
    for (let y = me.y - r; y <= me.y + r; y++)
      for (let x = me.x - r; x <= me.x + r; x++) {
        if (!vis.has(y * s.width + x)) continue;
        const opts = raidTargets(s, me, x, y);
        if (!opts.length) continue;
        const bridge = isBridge(s.tiles[y * s.width + x]);
        // a worked building: killing the villager hurts most; otherwise wear the building down
        const target = opts.includes('villager') ? 'villager' : opts.includes('building') ? 'building' : 'road';
        if (target === 'road' && !bridge && !roads) continue;
        const d = target === 'villager' ? 0 : target === 'building' || bridge ? 1 : 2;
        if (!best || d < best.d) best = { x, y, target, d };
      }
    return !!best && tryOrder({ kind: 'raid', unitId: me.id, x: best.x, y: best.y, target: best.target });
  };

  for (const u of unitsOf(s, pid)) {
    if (!s.units[u.id] || u.fresh) continue; // may have boarded a ship meanwhile
    const st = unitStats(s, u);
    const naval = isNaval(u.type);
    const here = s.tiles[u.y * s.width + u.x];
    if (!naval && here.cityId && s.cities[here.cityId].owner !== pid && hostile(s, pid, s.cities[here.cityId].owner)) {
      tryOrder({ kind: 'capture', unitId: u.id });
      continue;
    }
    const enemies = Object.values(s.units).filter((e) => e.owner !== pid && hostile(s, pid, e.owner) && vis.has(e.y * s.width + e.x));
    const inRange = enemies
      .filter((e) => dist(u.x, u.y, e.x, e.y) <= st.range)
      .sort((a, b) => previewCombat(s, u, b).damage - b.hp - (previewCombat(s, u, a).damage - a.hp));
    if (inRange.length && !(naval && u.cargo?.length)) {
      const target = inRange[0];
      const c = previewCombat(s, u, target);
      // how much risk a rival takes before it strikes
      const margin = diff === 'easy' ? 5 : diff === 'normal' ? 2 : diff === 'hard' ? 0 : -2;
      const bold = diff === 'easy' ? rnd() < 0.45 : true;
      if (c.damage >= target.hp || (bold && c.retaliation < u.hp - margin)) {
        tryOrder({ kind: 'attack', unitId: u.id, targetId: target.id });
        continue;
      }
    }
    if (raid(u, false)) continue;
    if (u.type === 'king') {
      // the king guards the capital but steps off the city tile so it can train units, and never stands on
      // a barracks: an occupied barracks trains nobody (he used to block his own army for the whole game)
      if (here.cityId || here.building?.type === 'barracks') {
        const step = [...reachable(s, u).keys()].map((k) => k.split(',').map(Number)).find(([x, y]) => {
          const t = s.tiles[y * s.width + x];
          return dist(x, y, u.x, u.y) === 1 && !t.cityId && t.building?.type !== 'barracks';
        });
        if (step) tryOrder({ kind: 'move', unitId: u.id, x: step[0], y: step[1] });
      }
      continue;
    }

    if (naval) {
      // transport: carry soldiers to the nearest city over the sea and put them ashore
      if (u.cargo?.length) {
        const goal = nearest<{ x: number; y: number }>(u, overseas.length ? overseas : targetCities.length ? targetCities : fogTiles.filter((t) => isLand(t)));
        if (goal) {
          if (!u.moved) stepToward(u, goal);
          const ship = s.units[u.id];
          if (ship) {
            const shore = neighbors(s, ship.x, ship.y)
              .filter((t) => isLand(t) && !unitAt(s, t.x, t.y) && isle[t.y * s.width + t.x] === isle[goal.y * s.width + goal.x])
              .sort((a, b) => dist(a.x, a.y, goal.x, goal.y) - dist(b.x, b.y, goal.x, goal.y));
            for (const c of [...(ship.cargo ?? [])]) {
              const spot = shore.shift();
              if (!spot) break;
              tryOrder({ kind: 'disembark', shipId: ship.id, unitId: c.id, x: spot.x, y: spot.y });
            }
          }
        }
        continue;
      }
      // empty ship: scout the unknown sea, hunt enemy ships, or wait by the coast for soldiers
      const prey = nearest(u, enemies.filter((e) => isNaval(e.type)));
      const fleetSize = unitsOf(s, pid).filter((x) => isNaval(x.type)).length;
      if (explore && (fleetSize > 1 || !unitsOf(s, pid).some((x) => !isNaval(x.type) && x.type !== 'king'))) {
        const fog = nearest(u, fogTiles);
        if (fog) stepToward(u, fog);
      } else if (prey && !needFleet) stepToward(u, prey);
      continue;
    }

    const myIsle = isle[u.y * s.width + u.x];
    const goals: { x: number; y: number }[] = targetCities.filter((c) => isle[c.y * s.width + c.x] === myIsle);
    if (!goals.length) {
      // the sea is in the way: board a ship next to us, or walk to the coast where ships wait
      if (needFleet) {
        const ship = unitsOf(s, pid).find((sh) => isNaval(sh.type) && cargoRoom(sh) > 0 && dist(sh.x, sh.y, u.x, u.y) <= 1);
        if (ship && tryOrder({ kind: 'embark', unitId: u.id, shipId: ship.id })) continue;
        const fleet = unitsOf(s, pid).filter((sh) => isNaval(sh.type) && cargoRoom(sh) > 0);
        const dock = nearest(u, fleet);
        if (dock) {
          stepToward(u, dock);
          continue;
        }
      }
      // nothing known yet: explore towards the nearest unexplored land on this island
      const fog = nearest(
        u,
        fogTiles.filter((t) => isle[t.y * s.width + t.x] === myIsle || isle[t.y * s.width + t.x] === -1),
      );
      if (!fog) continue;
      goals.push(fog);
    }
    const goal = nearest(u, goals);
    if (goal) stepToward(u, goal);
    raid(u, true); // walked into an enemy field: burn it (or tear up the road it stands on)
  }

  // 4. train an army
  // early on, cheap and fast units grab villages; later the elite units fight
  const expanding = citiesOf(s, pid).length < 4 && Object.values(s.cities).some((c) => c.owner === null && p.explored[c.y * s.width + c.x]);
  const pref: UnitType[] = expanding
    ? ['bargir', 'kipchak', 'keshik', 'cossack', 'sakaArcher', 'rider', 'horseArcher', 'warrior', 'archer', 'spearman', 'militia']
    : [...(royalUnitOf(p) && !isNaval(royalUnitOf(p)!) ? [royalUnitOf(p)!] : []), ...(p.rulerId ? [] : armyOf(p.civId).slice(0, rulerLevel(p) + 1).reverse().filter((t) => !isNaval(t))), 'samurai', 'teppo', 'grenadier', 'conquistador', 'keshik', 'cossack', 'longbowman', 'chukonu', 'legionary', 'guard', 'phalanx', 'spartan', 'berserker', 'immortal', 'sakaArcher', 'boru', 'ghulam', 'elephant', 'kipchak', 'qizilbash', 'janissary', 'lancer', 'horseArcher', 'rider', 'archer', 'zamburak', 'catapult', 'spearman', 'warrior'];
  const fleetRoom = unitsOf(s, pid).filter((u) => isNaval(u.type)).reduce((a, u) => a + cargoRoom(u), 0);
  const hungry = p.villagers === 0; // the first villager's food is not spent on soldiers
  for (const c of citiesOf(s, pid)) {
    const can = trainableUnits(s, p, c);
    // an island empire needs transports (ships have their own room: one per port)
    if ((needFleet || overseas.length) && fleetRoom < (needFleet ? 4 : 2) && canTrainShip(s, pid)) {
      const ship = (['bigShip', 'ship', 'boat'] as UnitType[]).find((t) => can.includes(t) && canAfford(p.resources, unitCost(p, t)));
      if (ship) tryOrder({ kind: 'train', cityId: c.id, unitType: ship });
    }
    if (!canTrainSoldier(s, pid) || lazy()) continue;
    const pick = pref.find((t) => can.includes(t) && canAfford(p.resources, unitCost(p, t)) && !(hungry && p.resources.food - (unitCost(p, t).food ?? 0) < 4));
    if (pick) tryOrder({ kind: 'train', cityId: c.id, unitType: pick });
  }
  return orders;
}
