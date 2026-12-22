import { CIVS } from './civs';
import { RULERS } from './rulers';
import { difficultyOf } from './mapgen';
import { aiAccepts, dealBlocker, dealEmpty, dealText, dip, executeOffer, expireOffers, hasOfferRoom, hostile, inWarGrace, WAR_GRACE_ROUNDS, relation, removeOffer, setRelation, refundOffer, power, DEMAND_RATIO, hand } from './diplomacy';
import { lockedBy, ALL_TECHS, hasTech, techCost } from './techs';
import {COMMANDER_LEVEL,
  FARM_GROW_TURNS,
  VILLAGER_COST,
  buildingCost,
  rebellionRounds,
  unitCost,
  upgradeBlockerInfo,
  upgradeCost,
  availableTechs,
  canClimb,
  FOOT_TYPES,
  buildingYield,
  WHISTLING,
  portLevel,
  shipUpgradeInfo,
  SHIP_PORT_LEVEL,
  buildableHere,
  canAfford,
  citiesOf,
  claimTerritory,
  dist,
  freePort,
  freeVillagers,
  isWorkplace,
  neighbors,
  workedBuildings,
  newId,
  pay,
  player,
  playerIncome,
  previewCombat,
  reachable,
  score,
  setCityOwner,
  strongestCity,
  tileAt,
  trainableUnits,
  unitAt,
  canTrainSoldier,
  canTrainShip,
  canTrainVillager,
  canEnter,
  buildingHp,
  buildingMaxHp,
  raidDamage,
  isBridge,
  roadDamage,
  roadHp,
  roadMaxHp,
  tileRepairCost,
  demolishCost,
  clearForestCost,
  keptOnDemolish,
  canClearForest,
  marketsOf,
  exchangeRate,
  raidTargets,
  cargoRoom,
  isLand,
  isNaval,
  unitStats,
  unitsOf,
  updateExplored, cityBarracksLevel, unitBarracksLevel, freeBarracks, blockedWhy } from './rules';
import { dropFromOrder, ensureTurnOrder, isBot, turnOrder } from './order';
import type { City, GameEvent, GameState, Order, Player, ResourceKind, Resources, Tile, Unit } from './types';


const _CITY_PREFIXES = ['Yeni ', 'Şərqi ', 'Qərbi ', 'Yuxarı ', 'Aşağı ', 'Böyük ', 'Kiçik ', 'Qala '];
function nextFallbackCityName(s: GameState, civCityNames: string[]): string {
  const used = new Set(Object.values(s.cities).map((cc) => cc.name));
  for (const nm of civCityNames) {
    if (!used.has(nm)) return nm;
  }
  for (const pre of _CITY_PREFIXES) {
    for (const nm of civCityNames) {
      const cand = pre + nm;
      if (!used.has(cand)) return cand;
    }
  }
  return (civCityNames[0] ?? 'Şəhər') + ' ' + String(Object.keys(s.cities).length + 1);
}

export { turnOrder } from './order';

export function clone(s: GameState): GameState {
  return JSON.parse(JSON.stringify(s));
}

/**
 * Resolve one round: preparation and war declarations remain shared; each ruler then
 * resolves movement, attacks/raids/boarding and captures against the current live state.
 */
export interface Frame {
  state: GameState;
  /** number of events that happened up to this frame */
  events: number;
}

/** Events that change tiles (buildings, borders) — only then the replay copies the tiles again */
const TILE_EVENTS = new Set<GameEvent['kind']>(['build', 'upgrade', 'capture', 'levelUp', 'assign', 'deal', 'eliminated', 'demolish', 'clearForest']);

export function resolveRound(prev: GameState, orders: Record<string, Order[]>, frames?: Frame[]): GameState {
  const s = clone(prev);
  for (const p of s.players) ensurePlayerStats(p);
  const ev: GameEvent[] = [];
  // Replay frames are light: units, cities and players are copied, tiles only when something was built.
  // (A full copy of the whole state for every step froze phones for many seconds.)
  let tiles: Tile[] | null = null;
  let seen = 0;
  const snap = () => {
    if (!frames) return;
    let dirty = !tiles;
    for (; seen < ev.length; seen++) if (TILE_EVENTS.has(ev[seen].kind)) dirty = true;
    if (dirty) tiles = s.tiles.map((t) => (t.building ? { ...t, building: { ...t.building } } : { ...t }));
    frames.push({
      state: {
        ...s,
        tiles: tiles!,
        units: JSON.parse(JSON.stringify(s.units)),
        cities: Object.fromEntries(Object.entries(s.cities).map(([k, c]) => [k, { ...c }])),
        players: s.players.map((p) => ({ ...p, resources: { ...p.resources } })),
        lastEvents: [],
      },
      events: ev.length,
    });
  };

  ensureTurnOrder(s);
  refloatShips(s);
  for (const u of Object.values(s.units)) {
    for (const x of [u, ...(u.cargo ?? [])]) {
      x.startX = u.x;
      x.startY = u.y;
      x.moved = false;
      x.attacked = false;
    }
  }

  // Phases 1–2 keep their existing shared-round behavior.
  const ordered = [...s.players].sort((a, b) => a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
  const resolutionOrder = turnOrder(s);
  const ACTION_KINDS = new Set(['move', 'attack', 'raid', 'embark', 'disembark']);
  const deferred: Record<string, Order[]> = {};
  const captures: { p: Player; o: Order }[] = [];
  const afterCapture: { p: Player; o: Order }[] = [];
  const warDeclarations: { p: Player; o: Order }[] = [];

  for (const p of ordered) {
    if (!p.alive) continue;
    if (p.rebellion > 0) {
      ev.push({ kind: 'rebellion', playerId: p.id, roundsLeft: p.rebellion });
      snap();
    }
  }

  // Faza 1: Tikinti, arasdirma, diplomatiya ve ordu cixarma (hami ucun birinci isleyir)
  // After a ruler's death (rebellion) only the army on the map still obeys: applyOrder refuses the rest (LEADERLESS_KINDS).
  for (const p of ordered) {
    if (!p.alive) continue;
    for (const o of orders[p.id] ?? []) {
      if (ACTION_KINDS.has(o.kind)) continue;
      if (o.kind === 'capture') { captures.push({ p, o }); continue; }
      if (o.kind === 'declareWar') { warDeclarations.push({ p, o }); continue; }
      const before = ev.length;
      applyOrder(s, p, o, ev);
      if (ev.length > before && ev[ev.length - 1].kind === 'fail' && o.kind === 'train') {
        ev.length = before;
        (deferred[p.id] ??= []).push(o);
      } else if (ev.length > before && ev[ev.length - 1].kind === 'fail') {
        // May need a city taken this round (tikinti zəbt olunan şəhərdə): tried again after the captures
        ev.length = before;
        afterCapture.push({ p, o });
      } else if (ev.length > before && ev[ev.length - 1].kind !== 'fail') {
        snap();
      }
    }
  }

  // War declarations are simultaneous: reciprocal declarations for one pair resolve once,
  // with a canonical initiator so event streams and unit expulsion match in every input order.
  const warGroups = new Map<string, { p: Player; o: Order }[]>();
  for (const item of warDeclarations) {
    if (item.o.kind !== 'declareWar') continue;
    const a = item.p.id < item.o.target ? item.p.id : item.o.target;
    const b = item.p.id < item.o.target ? item.o.target : item.p.id;
    const key = `${a}|${b}`;
    const group = warGroups.get(key) ?? [];
    group.push(item);
    warGroups.set(key, group);
  }
  for (const key of [...warGroups.keys()].sort()) {
    const group = warGroups.get(key)!;
    group.sort((a, b) => a.p.id < b.p.id ? -1 : a.p.id > b.p.id ? 1 : 0);
    const selected = group.length > 1 ? group[0] : group[0];
    const before = ev.length;
    applyOrder(s, selected.p, selected.o, ev);
    if (ev.length > before && ev[ev.length - 1].kind !== 'fail') snap();
  }

  // Attacks are aimed at tiles: where each unit stands now, before any army has moved (see strike).
  const aim = new Map<string, [number, number]>();
  const onBoard = (id: string) => !!s.units[id] || Object.values(s.units).some((u) => u.cargo?.some((c) => c.id === id));
  const startIds = new Set<string>();
  for (const u of Object.values(s.units)) {
    aim.set(u.id, [u.x, u.y]);
    startIds.add(u.id);
    for (const c of u.cargo ?? []) startIds.add(c.id);
  }
  // Orders of a soldier who fell in an earlier ruler's turn simply lapse: that is not a failed order.
  const lapsed = (o: Order) => 'unitId' in o && startIds.has(o.unitId) && !onBoard(o.unitId);

  // Each ruler resolves movement → attacks/raids/boarding → captures before the next ruler.
  // Replay boundaries are emitted per ruler so the existing replay UI animates each sequence in order.
  for (const activePlayer of resolutionOrder) {
    if (!activePlayer.alive) continue;
    ev.push({ kind: 'movementBoundary', playerId: '', boundary: 'start' });
    snap();
    // Vur-qaç (Böyük Hun horse archers, Əfşar Zənburək): a shot ordered before the same unit's own move
    // is fired first, from where the unit stands, as the plan showed it; then the unit rides off.
    const early = new Set<number>();
    {
      const list = orders[activePlayer.id] ?? [];
      for (let i = 0; i < list.length; i++) {
        const o = list[i];
        if (o.kind !== 'attack' || lapsed(o)) continue;
        const u = s.units[o.unitId];
        if (!u || u.owner !== activePlayer.id || u.moved || !((u.type === 'horseArcher' && activePlayer.civId === 'greatHuns') || u.type === 'zamburak')) continue;
        if (!list.slice(i + 1).some((e) => e.kind === 'move' && e.unitId === o.unitId)) continue;
        early.add(i);
        const before = ev.length;
        strike(s, activePlayer, o, new Map([[u.id, { unit: u, hp: u.hp }]]), aim, ev, false);
        updateExplored(s, activePlayer.id);
        if (ev.length > before && ev[ev.length - 1].kind !== 'fail') snap();
      }
    }
    // Faza 2: this player's movement uses the state left by all earlier rulers.
    type MoveIntent = { p: Player; o: Order; i: number; unit: Unit; from: [number, number]; to: [number, number]; ship?: Unit; cargoIndex?: number };
    const phaseOccupancy = new Map<string, Unit>();
    for (const u of Object.values(s.units)) phaseOccupancy.set(`${u.x},${u.y}`, u);
    const movementIntents: MoveIntent[] = [];
    const plannedUnitIds = new Set<string>();
    const laterActions: { p: Player; o: Order; i: number }[] = [];
    // İkinci cəhd: oyunçunun öz digər əmrindən asılı olduğu üçün indi alınmayan əmrlər (hücum edib irəli
    // keçən əsgərin boşaltdığı xanaya hərəkət, gəmiyə minəndən sonra üzmək, yerə enmək, qarət) döyüşdən
    // sonra oyunçunun yazdığı sıra ilə bir də sınanır. Səbəb həqiqətən varsa, son səbəb bildirilir.
    // `i` – əmrin oyunçunun siyahısındakı yeri; `fail` – indiyə qədərki səbəb.
    const retries: { p: Player; o: Order; i: number; fail?: GameEvent }[] = [];
    const pend = (p: Player, o: Order, i: number, text: string, unitId?: string, params?: Record<string, string | number>) => {
      const tmp: GameEvent[] = [];
      if (unitId) failUnit(tmp, p, text, unitId, params); else fail(tmp, p, text, params);
      retries.push({ p, o, i, fail: tmp[0] });
    };
  
    for (const p of [activePlayer]) {
      if (!p.alive) continue;
      const acts = (orders[p.id] ?? []).filter((o) => ACTION_KINDS.has(o.kind));
      const retry = deferred[p.id] ?? [];
      // Tiles of own units that set out this round count as free for planning a path (zəncirli hərəkət):
      // whether a unit may really step in is decided below, after the leaver has gone.
      const leaving = new Set<number>();
      for (const o of acts) {
        if (o.kind !== 'move') continue;
        const lu = s.units[o.unitId];
        if (lu && lu.owner === p.id && !lu.fresh && !lu.moved) leaving.add(lu.y * s.width + lu.x);
      }
      const list = orders[p.id] ?? [];
      for (let i = 0; i < list.length; i++) {
        const o = list[i];
        if (!ACTION_KINDS.has(o.kind) || lapsed(o) || early.has(i)) continue;
        if (o.kind === 'move') {
          const u = s.units[o.unitId];
          if (!u || u.owner !== p.id || u.fresh || u.moved) { fail(ev, p, 'Vahid hərəkət edə bilmir'); continue; }
          if (plannedUnitIds.has(u.id)) { failUnit(ev, p, 'Bu vahid üçün artıq hərəkət əmri verilib', u.id); continue; }
          // A ship told to sail after someone boards it sails once they are aboard (gəmiyə min, sonra üz)
          if (isNaval(u.type) && list.slice(0, i).some((e) => e.kind === 'embark' && e.shipId === u.id)) {
            plannedUnitIds.add(u.id);
            retries.push({ p, o, i });
            continue;
          }
          const reach = reachable(s, u, leaving);
          const requestedTile = tileAt(s, o.x, o.y);
          const blockedByWarGrace = !!requestedTile?.owner && inWarGrace(s, p.id, requestedTile.owner);
          // An enemy now stands on the planned tile (trained there, or a ship built in the port): the move
          // still goes if the tile would be in reach without it — the unit then marches up and strikes.
          const foeThere = phaseOccupancy.get(`${o.x},${o.y}`);
          const metFoe = !blockedByWarGrace && !reach.has(`${o.x},${o.y}`) && !!foeThere && foeThere.owner !== p.id && hostile(s, p.id, foeThere.owner) && (() => {
            const { [foeThere.id]: _gone, ...rest } = s.units;
            return reachable({ ...s, units: rest }, u, leaving).has(`${o.x},${o.y}`);
          })();
          const dest: [number, number] | undefined = !blockedByWarGrace && (reach.has(`${o.x},${o.y}`) || metFoe || (phaseOccupancy.has(`${o.x},${o.y}`) && dist(u.x, u.y, o.x, o.y) <= unitStats(s, u).range)) ? [o.x, o.y] : undefined;
          // No silent detour to another tile: the unit stays and the player is told why.
          if (!dest) {
            const why = blockedWhy(s, u, o.x, o.y, leaving);
            if (blockedByWarGrace) failUnit(ev, p, why.text, u.id, why.params);
            else pend(p, o, i, why.text, u.id, why.params);
            continue;
          }
          plannedUnitIds.add(u.id);
          movementIntents.push({ p, o, i, unit: u, from: [u.x, u.y], to: dest });
        } else if (o.kind === 'disembark') {
          const ship = s.units[o.shipId];
          const cargoIndex = ship?.cargo?.findIndex(c => c.id === o.unitId) ?? -1;
          const unit = cargoIndex >= 0 ? ship!.cargo![cargoIndex] : undefined;
          const tile = tileAt(s, o.x, o.y);
          if (!ship || ship.owner !== p.id) { fail(ev, p, 'Gəmi yoxdur'); continue; }
          if (!unit) { pend(p, o, i, 'Bu əsgər gəmidə deyil'); continue; }
          if (!tile || dist(ship.x, ship.y, o.x, o.y) !== 1 || !canEnter(s, unit, tile)) { pend(p, o, i, 'Əsgər yalnız gəminin yanındakı quruya düşə bilər'); continue; }
          if (tile.owner && inWarGrace(s, p.id, tile.owner)) { fail(ev, p, 'Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz'); continue; }
          if (plannedUnitIds.has(unit.id)) { fail(ev, p, 'Bu vahid üçün artıq hərəkət əmri verilib'); continue; }
          // Sahil hərəkət fazasının başlanğıcında boş olmalıdır.
          const onShore = phaseOccupancy.get(`${o.x},${o.y}`);
          if (onShore) {
            if (onShore.owner === p.id) pend(p, o, i, 'Sahildəki xana doludur'); else fail(ev, p, 'Sahildəki xana doludur');
            continue;
          }
          plannedUnitIds.add(unit.id);
          movementIntents.push({ p, o, i, unit, from: [ship.x, ship.y], to: [o.x, o.y], ship, cargoIndex });
        } else laterActions.push({ p, o, i });
      }
      for (const o of retry) laterActions.push({ p, o, i: -1 });
    }
  
    const groups = new Map<string, MoveIntent[]>();
    for (const intent of movementIntents) {
      const key = `${intent.to[0]},${intent.to[1]}`;
      const group = groups.get(key) ?? [];
      group.push(intent);
      groups.set(key, group);
    }
  
    const removeCargo = (intent: MoveIntent) => {
      if (!intent.ship || intent.cargoIndex === undefined) return;
      const idx = intent.ship.cargo?.findIndex(c => c.id === intent.unit.id) ?? -1;
      if (idx >= 0) intent.ship.cargo!.splice(idx, 1);
      if (!intent.ship.cargo?.length) delete intent.ship.cargo;
      intent.unit.x = intent.from[0]; intent.unit.y = intent.from[1];
      s.units[intent.unit.id] = intent.unit;
    };
  
    // A move into a tile whose unit also moves this round waits until that unit has gone.
    const intentOf = new Map<string, MoveIntent>();
    for (const intent of movementIntents) intentOf.set(intent.unit.id, intent);
    const resolvedIds = new Set<string>();
    const waiting: { key: string; intent: MoveIntent }[] = [];
    const stillOn = (u: Unit, key: string) => { const now = s.units[u.id]; return !!now && `${now.x},${now.y}` === key; };
    // The reachable tile nearest the enemy, but never one another move of this round still heads for.
    const besideSpot = (key: string, intent: MoveIntent, target: Unit): [number, number] | undefined => {
      const taken = new Set<string>();
      for (const other of movementIntents) if (other.unit.id !== intent.unit.id && !resolvedIds.has(other.unit.id)) taken.add(`${other.to[0]},${other.to[1]}`);
      let best: [number, number] | undefined;
      let bd = Infinity;
      for (const k of reachable(s, intent.unit).keys()) {
        if (k === key || taken.has(k)) continue;
        const [kx, ky] = k.split(',').map(Number);
        const d = dist(kx, ky, target.x, target.y);
        if (d > 0 && d < bd) { bd = d; best = [kx, ky]; }
      }
      return best;
    };
    const resolveSingle = (key: string, intent: MoveIntent) => {
      resolvedIds.add(intent.unit.id);
      const occ = phaseOccupancy.get(key);
      const live = unitAt(s, intent.to[0], intent.to[1]);
      const occupant = occ && occ.id !== intent.unit.id && stillOn(occ, key) ? occ : live && live.id !== intent.unit.id ? live : undefined;
      if (occupant) {
        if (!intent.ship && hostile(s, intent.p.id, occupant.owner)) {
          // An enemy took the tile first (e.g. trained in its barracks): march up to it and strike.
          // A blow that does not kill leaves the unit beside the enemy, not back where it set out.
          const u = intent.unit;
          if (dist(u.x, u.y, occupant.x, occupant.y) > unitStats(s, u).range) {
            const spot = besideSpot(key, intent, occupant);
            if (!spot) { failUnit(ev, intent.p, 'Hədəfə çatmaq olmur', u.id); snap(); return; }
            moveUnit(s, intent.p, u, spot[0], spot[1], ev);
            if (dist(u.x, u.y, occupant.x, occupant.y) <= unitStats(s, u).range) doAttack(s, intent.p, u, occupant, ev, false);
          } else {
            u.moved = true;
            doAttack(s, intent.p, u, occupant, ev, false);
          }
        } else if (occupant.owner !== intent.p.id) {
          if (intent.ship) failUnit(ev, intent.p, 'Sahildəki xana doludur', intent.unit.id);
          else {
            // whose unit took the tile (often one that moved earlier in the round's order)
            const why = blockedWhy(s, intent.unit, intent.to[0], intent.to[1]);
            failUnit(ev, intent.p, why.text, intent.unit.id, why.params);
          }
        }
        else if (intent.ship) pend(intent.p, intent.o, intent.i, 'Sahildəki xana doludur');
        else pend(intent.p, intent.o, intent.i, 'Xana başqa vahid tərəfindən tutulub', intent.unit.id);
        snap();
        return;
      }
      if (intent.ship) {
        removeCargo(intent);
        intent.unit.x = intent.to[0]; intent.unit.y = intent.to[1];
        intent.unit.startX = intent.unit.x; intent.unit.startY = intent.unit.y;
        intent.unit.moved = true; intent.unit.attacked = true;
        ev.push({ kind: 'disembark', playerId: intent.p.id, unitId: intent.unit.id, shipId: intent.ship.id, x: intent.unit.x, y: intent.unit.y });
      } else moveUnit(s, intent.p, intent.unit, intent.to[0], intent.to[1], ev);
      snap();
    };
  
    for (const [key, group] of groups) {
      // One tile holds one unit. Only this ruler moves now, so several moves to one tile are all theirs
      // (the plan let the later one through after an earlier move fell short): the first in the
      // player's own order goes, the others wait for the second try, which finds the tile taken.
      const byOrder = [...group].sort((a, b) => a.i - b.i);
      for (const extra of byOrder.slice(1)) {
        resolvedIds.add(extra.unit.id);
        pend(extra.p, extra.o, extra.i, extra.ship ? 'Sahildəki xana doludur' : 'Xana başqa vahid tərəfindən tutulub', extra.ship ? undefined : extra.unit.id);
      }
      const intent = byOrder[0];
      const occ = phaseOccupancy.get(key);
      if (occ && occ.id !== intent.unit.id && intentOf.has(occ.id) && !resolvedIds.has(occ.id)) {
        waiting.push({ key, intent });
        continue;
      }
      resolveSingle(key, intent);
    }
    // Waiting moves go once the unit in their way has moved (or failed to). A ring of units that
    // all wait for each other is broken at the first one, which finds its tile still taken.
    while (waiting.length) {
      let at = waiting.findIndex(({ key }) => { const occ = phaseOccupancy.get(key)!; return resolvedIds.has(occ.id); });
      if (at < 0) at = 0;
      const [{ key, intent }] = waiting.splice(at, 1);
      resolveSingle(key, intent);
    }
  
    // Qalan hücum/qarət/minmə əmrləri bu oyunçunun hərəkətindən sonra işləyir.
    // This ruler's attack orders use a snapshot taken at the start of their own combat phase. A unit
    // killed in an earlier ruler's phase is absent and cannot execute its later order.
    const fightStart = new Map<string, { unit: Unit; hp: number }>();
    for (const u of Object.values(s.units)) fightStart.set(u.id, { unit: u, hp: u.hp });
    const fighting = new Set(s.players.filter((pl) => pl.alive).map((pl) => pl.id));
    for (const { p, o, i } of laterActions) {
      if (!fighting.has(p.id)) continue;
      if (lapsed(o) && !(o.kind === 'attack' && fightStart.has(o.unitId))) continue;
      const before = ev.length;
      // a unit with its own move order stands where that move put it (or left it): the attack does not walk it
      const walks = o.kind !== 'attack' || !(orders[p.id] ?? []).some((e) => e.kind === 'move' && e.unitId === o.unitId);
      if (o.kind === 'attack') {
        strike(s, p, o, fightStart, aim, ev, walks);
        updateExplored(s, p.id);
      } else applyOrder(s, p, o, ev);
      if (ev.length > before && ev[ev.length - 1].kind === 'fail' && o.kind === 'train') {
        ev.length = before;
        afterCapture.push({ p, o });
      } else if (ev.length > before && ev[ev.length - 1].kind === 'fail' && (o.kind !== 'attack' || !walks)) {
        // raid / embark may wait for one of the player's own moves (see retries); so does the attack of a
        // unit whose move is still to come
        const f = ev[ev.length - 1];
        ev.length = before;
        retries.push({ p, o, i, fail: f });
      } else if (ev.length > before && ev[ev.length - 1].kind !== 'fail') snap();
    }
  
    // İkinci cəhd (yuxarıda `retries`): oyunçu sırası, sonra oyunçunun öz əmr sırası ilə; bir keçiddə
    // heç nə alınmayanadək təkrarlanır. Fərqli oyunçular eyni xanaya getmək istəyirsə, heç biri getmir
    // (oyunçu nömrəsinə üstünlük verilmir).
    const rank = new Map(ordered.map((pl, k) => [pl.id, k]));
    let pending = [...retries].sort((a, b) => (rank.get(a.p.id)! - rank.get(b.p.id)!) || (a.i - b.i));
    // Only what worked in the player's own plan (planPreview: their orders one by one from the round's
    // start) gets a second try; an order that failed there too fails now, with its reason.
    const plannedFails = new Map<string, Set<number>>();
    pending = pending.filter((r) => {
      if (!r.fail) return true;
      let f = plannedFails.get(r.p.id);
      if (!f) plannedFails.set(r.p.id, (f = failsInPlan(prev, r.p.id, orders[r.p.id] ?? [])));
      if (!f.has(r.i)) return true;
      ev.push(r.fail);
      return false;
    });
    const goers = new Map<string, Set<string>>();
    const destOf = (o: Order) => (o.kind === 'move' || o.kind === 'disembark' ? `${o.x},${o.y}` : undefined);
    for (const r of pending) {
      const d = destOf(r.o);
      if (d) goers.set(d, (goers.get(d) ?? new Set()).add(r.p.id));
    }
    pending = pending.filter((r) => {
      const d = destOf(r.o);
      if (!d || goers.get(d)!.size < 2) return true;
      if (r.o.kind === 'move' || r.o.kind === 'disembark') failUnit(ev, r.p, 'Bu xanaya hərəkət etmək mümkün deyil', r.o.unitId);
      return false;
    });
    const runRetries = () => {
      for (let progress = true; progress && pending.length; ) {
        progress = false;
        const next: typeof pending = [];
        for (const r of pending) {
          if (!r.p.alive) continue;
          const tmp: GameEvent[] = [];
          if (r.o.kind === 'move') {
            // own units whose move comes later in the list, and units trained this round, were not in the way
            // when the player planned this one
            const list = orders[r.p.id] ?? [];
            const later = new Set<number>();
            for (const v of Object.values(s.units)) if (v.owner === r.p.id && v.fresh) later.add(v.y * s.width + v.x);
            for (let j = r.i + 1; j < list.length; j++) {
              const e = list[j];
              const v = e.kind === 'move' ? s.units[e.unitId] : undefined;
              if (e.kind === 'move' && v && v.owner === r.p.id && v.x === e.x && v.y === e.y) later.add(v.y * s.width + v.x);
            }
            retryMove(s, r.p, r.o, tmp, later);
          }
          else if (r.o.kind === 'attack') retryAttack(s, r.p, r.o, tmp);
          else applyOrder(s, r.p, r.o, tmp);
          const f = tmp.find((e) => e.kind === 'fail');
          if (f) next.push({ ...r, fail: f });
          else {
            ev.push(...tmp);
            snap();
            progress = true;
          }
        }
        pending = next;
      }
    };
    runRetries();
  
    // Phase 4: this ruler's capture orders run after this ruler's movement and combat.
    for (const { p, o } of captures) {
      if (p.id !== activePlayer.id || !p.alive || lapsed(o)) continue;
      const before = ev.length;
      applyOrder(s, p, o, ev);
      if (ev.length > before && ev[ev.length - 1].kind !== 'fail') snap();
    }
  
    // the city taken may have opened the way (its defender is gone): the retries go once more
    runRetries();
    for (const r of pending) if (r.fail && r.p.alive) ev.push(r.fail);
    ev.push({ kind: 'movementBoundary', playerId: '', boundary: 'end' });
    snap(); // end this ruler's movement, combat and capture sequence
  }

  // Faza 5: alınmayan tikinti/hazırlıq əmrləri zəbtdən sonra bir də sınanır (yeni şəhərdə tikmək üçün).
  for (const { p, o } of afterCapture) {
    if (!p.alive) continue;
    const before = ev.length;
    applyOrder(s, p, o, ev);
    if (ev.length > before && ev[ev.length - 1].kind !== 'fail') snap();
  }
  endOfRound(s, ev);
  for (const pl of s.players) updateExplored(s, pl.id);
  recordRoundStats(prev, s, ev);
  // every way a ship moves (sailing, a retry, refloating, expulsion) leaves its passengers beside it
  for (const id of Object.keys(s.units).sort()) syncCargo(s.units[id]);
  s.lastEvents = ev;
  snap();
  return s;
}


function ensurePlayerStats(p: Player): void {
  p.stats ??= {
    earned: { food: 0, wood: 0, stone: 0, gold: 0 },
    spent: { food: 0, wood: 0, stone: 0, gold: 0 },
    trainedByType: {}, unitsTrained: 0, unitsKilled: 0, unitsLost: 0,
    buildingsBuilt: 0, citiesCaptured: 0, peakCities: 0, techsCount: 0,
  };
}

function spendResources(p: Player, cost: Partial<Resources>): void {
  pay(p.resources, cost);
  ensurePlayerStats(p);
  for (const key of ['food', 'wood', 'stone', 'gold'] as const) p.stats!.spent[key] += cost[key] ?? 0;
}

function recordRoundStats(before: GameState, after: GameState, events: GameEvent[]): void {
  const allUnits = (state: GameState) => {
    const out = new Map<string, Unit>();
    for (const u of Object.values(state.units)) {
      out.set(u.id, u);
      for (const cargo of u.cargo ?? []) out.set(cargo.id, cargo);
    }
    return out;
  };
  const oldUnits = allUnits(before), newUnits = allUnits(after);
  const statsFor = (pid: string) => {
    const p = after.players.find((x) => x.id === pid);
    if (!p) return undefined;
    ensurePlayerStats(p);
    return p.stats!;
  };
  const keys = ['food', 'wood', 'stone', 'gold'] as const;
  for (const p of after.players) {
    const stats = statsFor(p.id)!;
    const old = before.players.find((x) => x.id === p.id);
    if (old) for (const key of keys) {
      const spentBefore = old.stats?.spent[key] ?? 0;
      const spentThisRound = stats.spent[key] - spentBefore;
      stats.earned[key] += Math.max(0, p.resources[key] - old.resources[key] + spentThisRound);
    }
    const cityCount = Object.values(after.cities).filter((c) => c.owner === p.id).length;
    stats.peakCities = Math.max(stats.peakCities, cityCount);
    stats.techsCount = p.techs.length;
  }
  for (const [id, unit] of oldUnits) {
    if (!newUnits.has(id) && unit.type !== 'king' && unit.type !== 'commander') {
      const stats = statsFor(unit.owner);
      if (stats) stats.unitsLost++;
    }
  }
  for (const event of events) {
    if (event.kind === 'train') {
      const unit = newUnits.get(event.unitId);
      if (unit) {
        const stats = statsFor(event.playerId)!;
        stats.unitsTrained++;
        stats.trainedByType[unit.type] = (stats.trainedByType[unit.type] ?? 0) + 1;
      }
    } else if (event.kind === 'attack') {
      const target = oldUnits.get(event.targetId);
      if (event.killed && target && target.type !== 'king' && target.type !== 'commander') {
        const stats = statsFor(event.playerId);
        if (stats) stats.unitsKilled++;
      }
      if (event.attackerDied && event.targetOwner) {
        const attacker = oldUnits.get(event.unitId);
        // Kings and commanders are heroes, not soldier kills.
        if (attacker && attacker.type !== 'king' && attacker.type !== 'commander') {
          const stats = statsFor(event.targetOwner);
          if (stats) stats.unitsKilled++;
        }
      }
    } else if (event.kind === 'capture') {
      const stats = statsFor(event.playerId);
      if (stats) stats.citiesCaptured++;
    } else if (event.kind === 'build' || event.kind === 'upgrade') {
      const stats = statsFor(event.playerId);
      if (stats) stats.buildingsBuilt++;
    }
  }
}

/**
 * Older rules let ships sail into their own cities and stop on bridges, so old saves may have ships
 * on land or on a bridge. Each one is moved to the nearest free water tile (or lost if there is none).
 */
export function refloatShips(s: GameState) {
  for (const u of Object.values(s.units)) {
    if (!isNaval(u.type)) continue;
    const here = tileAt(s, u.x, u.y);
    if (here && !isLand(here) && !here.road) continue;
    let best: Tile | undefined;
    let bd = Infinity;
    for (const t of s.tiles) {
      if (isLand(t) || t.road || unitAt(s, t.x, t.y)) continue;
      const d = dist(u.x, u.y, t.x, t.y);
      if (d < bd) {
        bd = d;
        best = t;
      }
    }
    if (best) {
      u.x = best.x;
      u.y = best.y;
    } else killUnit(s, u, []);
  }
}

/** `text` is an Azerbaijani template; the app translates it and fills in `params` */
function fail(ev: GameEvent[], p: Player, text: string, params?: Record<string, string | number>) {
  ev.push(params ? { kind: 'fail', playerId: p.id, text, params } : { kind: 'fail', playerId: p.id, text });
}

/** A failed order of one unit: the screen marks that unit after the round */
function failUnit(ev: GameEvent[], p: Player, text: string, unitId: string, params?: Record<string, string | number>) {
  ev.push(params ? { kind: 'fail', playerId: p.id, text, params, unitId } : { kind: 'fail', playerId: p.id, text, unitId });
}

export function applyOrder(s: GameState, p: Player, o: Order, ev: GameEvent[]): void {
  applyOrderInner(s, p, o, ev);
  updateExplored(s, p.id);
}

/** Between a ruler's death and his return only the soldiers, ships and commanders left on the map take orders: they walk,
 *  sail, board and land, and fight. No capture, training, building, research, raid or diplomacy (Ramil, 2026-12-22). */
export const LEADERLESS_KINDS = new Set<Order['kind']>(['move', 'attack', 'embark', 'disembark']);

function applyOrderInner(s: GameState, p: Player, o: Order, ev: GameEvent[]): void {
  if (p.rebellion > 0 && !LEADERLESS_KINDS.has(o.kind)) return fail(ev, p, 'Hökmdarın ölüb! {n} tur sonra sağalacaq. O vaxta qədər yalnız hərəkət və hücum etmək olar.', { n: p.rebellion });
  switch (o.kind) {
    case 'move': {
      const u = s.units[o.unitId];
      if (!u || u.owner !== p.id || u.fresh || u.moved) return fail(ev, p, 'Vahid hərəkət edə bilmir');
      const occ = unitAt(s, o.x, o.y);
      if (occ && occ.owner !== p.id && hostile(s, p.id, occ.owner)) {
        // the plan met an enemy who arrived first -> fight
        return doAttack(s, p, u, occ, ev, true);
      }
      const reach = reachable(s, u);
      if (!reach.has(`${o.x},${o.y}`)) {
        // blocked: go as close as possible
        let best: [number, number] | undefined;
        let bd = dist(u.x, u.y, o.x, o.y);
        for (const k of reach.keys()) {
          const [x, y] = k.split(',').map(Number);
          const d = dist(x, y, o.x, o.y);
          if (d < bd) {
            bd = d;
            best = [x, y];
          }
        }
        if (!best) return fail(ev, p, 'Yol bağlıdır');
        moveUnit(s, p, u, best[0], best[1], ev);
        markShort(ev, 'blocked');
        return;
      }
      moveUnit(s, p, u, o.x, o.y, ev);
      return;
    }
    case 'attack': {
      const u = s.units[o.unitId];
      const target = s.units[o.targetId];
      if (!u || u.owner !== p.id || u.fresh || u.attacked) return fail(ev, p, 'Hücum mümkün deyil');
      if (!target) return fail(ev, p, 'Hədəf artıq yoxdur');
      return doAttack(s, p, u, target, ev, true);
    }
    case 'capture': {
      const u = s.units[o.unitId];
      if (!u || u.owner !== p.id || u.moved || u.attacked) return fail(ev, p, 'Tutmaq mümkün deyil');
      const t = tileAt(s, u.x, u.y)!;
      const c = t.cityId ? s.cities[t.cityId] : undefined;
      if (!c || c.owner === p.id) return fail(ev, p, 'Burada tutulacaq kənd yoxdur');
      if (!hostile(s, p.id, c.owner)) return fail(ev, p, 'Bu dövlətlə sülh var — şəhərini tutmaq üçün əvvəl müharibə elan et');
      const stayed = u.startX === u.x && u.startY === u.y && !u.fresh;
      // like Polytopia: arrive this round, capture next round
      if (!stayed) return fail(ev, p, 'Tutmaq üçün əsgər bir tur orada dayanmalıdır (gəldiyi tur tuta bilməz)');
      captureCity(s, p, c, ev);
      u.moved = true;
      u.attacked = true;
      return;
    }
    case 'train': {
      const c = s.cities[o.cityId];
      if (!c || c.owner !== p.id) return fail(ev, p, 'Şəhər sənin deyil');
      const naval = isNaval(o.unitType);
      const port = naval ? freePort(s, c, SHIP_PORT_LEVEL[o.unitType] ?? 1) : undefined;
      if (naval && !port)
        return (SHIP_PORT_LEVEL[o.unitType] ?? 1) > 1
          ? fail(ev, p, '{city}: bu gəmi üçün liman {n}-ci səviyyədə olmalıdır', { city: c.name, n: String(SHIP_PORT_LEVEL[o.unitType]) })
          : fail(ev, p, '{city}: boş liman yoxdur — dəniz kənarında liman tik', { city: c.name });
      const isMilitia = o.unitType === 'militia';
      const bar = !naval && !isMilitia ? freeBarracks(s, c, unitBarracksLevel(o.unitType, p.civId, p.ruler)) : undefined;
      if (!naval && isMilitia && unitAt(s, c.x, c.y)) return fail(ev, p, '{city}: şəhər xanası doludur', { city: c.name });
      if (!naval && !isMilitia) {
        const bLvl = cityBarracksLevel(s, c.id);
        const needB = unitBarracksLevel(o.unitType, p.civId, p.ruler);
        if (bLvl === 0) return fail(ev, p, '{city}: bu şəhərin qışlası yoxdur – ordu üçün Qışla tik', { city: c.name });
        if (bLvl < needB) return fail(ev, p, '{city}: bu vahid üçün Qışla {n}-ci səviyyədə olmalıdır', { city: c.name, n: String(needB) });
        if (!bar) return fail(ev, p, '{city}: boş qışla yoxdur – əsgəri qışladan çək və ya yeni qışla tik', { city: c.name });
      }
      if (!trainableUnits(s, p, c).includes(o.unitType)) return fail(ev, p, 'Bu vahid açılmayıb');
      if (naval ? !canTrainShip(s, p.id) : !canTrainSoldier(s, p.id))
        return fail(ev, p, naval ? 'Gəmi limiti doludur — limanın səviyyəsi qədər gəmi yeri var' : 'Əsgər limiti doludur — şəhərləri böyüt və ya kənd tut');
      const cost = unitCost(p, o.unitType);
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      const spot = port ?? bar ?? c; // ships appear in the port, soldiers in a free barracks, militia in the city
      const u = spawnUnit(s, p, o.unitType, spot.x, spot.y);
      // Prussiya drill: foot soldiers are ready to act the round they are trained
      if (p.civId === 'prussia' && FOOT_TYPES.includes(o.unitType)) u.fresh = false;
      ev.push({ kind: 'train', playerId: p.id, unitId: u.id, cityId: c.id });
      return;
    }
    case 'trainVillager': {
      const c = s.cities[o.cityId];
      if (!c || c.owner !== p.id) return fail(ev, p, 'Şəhər sənin deyil');
      if (!canTrainVillager(s, p.id)) return fail(ev, p, 'Kəndli limiti doludur — şəhərləri böyüt və ya kənd tut');
      if (!canAfford(p.resources, VILLAGER_COST)) return fail(ev, p, 'Ət çatmır');
      spendResources(p, VILLAGER_COST);
      p.villagers += 1;
      ev.push({ kind: 'trainVillager', playerId: p.id, cityId: c.id });
      return;
    }
    case 'build': {
      const t = tileAt(s, o.x, o.y);
      if (!t || !buildableHere(s, p, t).includes(o.building)) return fail(ev, p, 'Burada tikmək olmaz');
      const cost = buildingCost(p, o.building);
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      if (o.building === 'road') t.road = true;
      else if (o.building === 'walls') s.cities[t.cityId!].walls = true;
      else {
        t.building = { type: o.building, growIn: o.building === 'farm' ? FARM_GROW_TURNS : 0, worked: false, level: 1 };
        const c = t.ownerCity ? s.cities[t.ownerCity] : undefined;
        // Taxıl anbarı: a new farm grows the city twice as much
        if (c) growCity(s, p, c, o.building === 'farm' && p.techs.includes('granary') ? 2 : 1, ev);
      }
      ev.push({ kind: 'build', playerId: p.id, x: t.x, y: t.y, building: o.building });
      return;
    }
    case 'assign': {
      const t = tileAt(s, o.x, o.y);
      const b = t?.building;
      if (!t || !b || t.owner !== p.id || !isWorkplace(b.type)) return fail(ev, p, 'Burada kəndli işləyə bilməz');
      if (b.worked === o.on) return fail(ev, p, o.on ? 'Burada artıq kəndli işləyir' : 'Burada kəndli yoxdur');
      if (o.on && freeVillagers(s, p.id) <= 0) return fail(ev, p, 'İmperiyada boş kəndli yoxdur — şəhərləri böyüt və ya kənd tut');
      b.worked = o.on;
      ev.push({ kind: 'assign', playerId: p.id, x: t.x, y: t.y, on: o.on });
      return;
    }
    case 'upgrade': {
      const t = tileAt(s, o.x, o.y);
      if (!t) return fail(ev, p, 'Burada bina yoxdur');
      const why = upgradeBlockerInfo(p, t);
      if (why) return fail(ev, p, why.text, why.params);
      const cost = upgradeCost(p, t)!;
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      const b = t.building!;
      b.level = (b.level ?? 1) + 1;
      // TENGRI_UPGRADE_HP_BUMP
      if (b.hp != null) {
        const _prevMax = buildingMaxHp({ ...b, level: Math.max(1, (b.level ?? 2) - 1) });
        const _nextMax = buildingMaxHp(b);
        b.hp = Math.min(_nextMax, b.hp + Math.max(0, _nextMax - _prevMax));
      }
      ev.push({ kind: 'upgrade', playerId: p.id, x: t.x, y: t.y, level: b.level });
      // a better farm, orchard, mine, port... feeds the city too: +1 growth, like a new building
      const c = t.ownerCity ? s.cities[t.ownerCity] : undefined;
      if (c && c.owner === p.id) growCity(s, p, c, 1, ev);
      return;
    }
    case 'upgradeShip': {
      const u = s.units[o.unitId];
      if (!u || u.owner !== p.id) return fail(ev, p, 'Gəmi tapılmadı');
      if (u.moved || u.attacked) return fail(ev, p, 'Bu tur gəmi artıq hərəkət edib');
      const info = shipUpgradeInfo(s, u);
      if ('text' in info) return fail(ev, p, info.text, info.params);
      if (!canAfford(p.resources, info.cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, info.cost);
      // the same ship, bigger: health keeps its share (Rusiya: full), cargo stays, no new ship place
      const share = u.hp / unitStats(s, u).hp;
      u.type = info.to;
      const max = unitStats(s, u).hp;
      u.hp = p.civId === 'russia' ? max : Math.max(1, Math.round(max * share));
      u.moved = true;
      u.attacked = true;
      ev.push({ kind: 'upgradeShip', playerId: p.id, unitId: u.id, to: info.to });
      return;
    }
    case 'embark': {
      const u = s.units[o.unitId];
      const ship = s.units[o.shipId];
      if (!u || u.owner !== p.id || u.fresh || u.moved) return fail(ev, p, 'Bu əsgər indi gəmiyə minə bilməz');
      if (isNaval(u.type)) return fail(ev, p, 'Gəmi gəmiyə minmir');
      if (!ship || ship.owner !== p.id || !isNaval(ship.type)) return fail(ev, p, 'Gəmi yoxdur');
      if (dist(u.x, u.y, ship.x, ship.y) > 1) return fail(ev, p, 'Gəmi yanında deyil');
      if (cargoRoom(ship) <= 0) return fail(ev, p, 'Gəmidə yer yoxdur');
      delete s.units[u.id];
      u.x = ship.x;
      u.y = ship.y;
      u.moved = true;
      u.attacked = true;
      (ship.cargo ??= []).push(u);
      ev.push({ kind: 'embark', playerId: p.id, unitId: u.id, shipId: ship.id });
      return;
    }
    case 'disembark': {
      const ship = s.units[o.shipId];
      if (!ship || ship.owner !== p.id) return fail(ev, p, 'Gəmi yoxdur');
      const i = (ship.cargo ?? []).findIndex((c) => c.id === o.unitId);
      if (i < 0) return fail(ev, p, 'Bu əsgər gəmidə deyil');
      const t = tileAt(s, o.x, o.y);
      const u = ship.cargo![i];
      if (!t || dist(ship.x, ship.y, o.x, o.y) !== 1 || !canEnter(s, u, t)) return fail(ev, p, 'Əsgər yalnız gəminin yanındakı quruya düşə bilər');
      if (t.owner && inWarGrace(s, p.id, t.owner)) return fail(ev, p, 'Müharibə möhləti bitənədək qarşı tərəfin ərazisinə girmək olmaz');
      if (unitAt(s, o.x, o.y)) return fail(ev, p, 'Sahildəki xana doludur');
      ship.cargo!.splice(i, 1);
      if (!ship.cargo!.length) delete ship.cargo;
      u.x = t.x;
      u.y = t.y;
      u.startX = t.x;
      u.startY = t.y;
      u.moved = true;
      u.attacked = true;
      s.units[u.id] = u;
      ev.push({ kind: 'disembark', playerId: p.id, unitId: u.id, shipId: ship.id, x: t.x, y: t.y });
      return;
    }
    case 'offer': {
      const to = s.players.find((pp) => pp.id === o.to);
      if (!to || !to.alive || to.id === p.id) return fail(ev, p, 'Bu oyunçuya təklif göndərmək olmaz');
      if (!(p.met ?? []).includes(to.id)) return fail(ev, p, 'Bu dövlətlə hələ qarşılaşmamısan');
      if (s.diplomacyMode === 'noAlliance') return fail(ev, p, 'İttifaqsız modda təklif göndərmək olmur');
      // diplomacy is learned: Elçilik for trade and peace, Andlaşma for alliances
      if (!hasTech(p.techs, p.civId, 'embassy')) return fail(ev, p, 'Təklif göndərmək üçün "Elçilik" araşdırması lazımdır');
      if (o.treaty === 'alliance' && !hasTech(p.techs, p.civId, 'covenant')) return fail(ev, p, 'İttifaq təklifi üçün "Andlaşma" araşdırması lazımdır');
      if (o.treaty === 'alliance' && s.teamMode) return fail(ev, p, 'İttifaq modunda ittifaqlar oyunun əvvəlində qurulur');
      const give = cleanDeal(o.give);
      const want = cleanDeal(o.want);
      if (!o.treaty && dealEmpty(give) && dealEmpty(want)) return fail(ev, p, 'Təklif boşdur');
      const rel = relation(s, p.id, to.id);
      if (o.demand) {
        if (o.treaty || !dealEmpty(give) || dealEmpty(want)) return fail(ev, p, 'Tələbdə yalnız istədiyini yaz');
        if (rel === 'alliance') return fail(ev, p, 'Müttəfiqdən tələb etmək olmaz');
        if (power(s, p.id) < power(s, to.id) * DEMAND_RATIO) return fail(ev, p, 'Tələb etmək üçün ordun ondan ən azı 1,5 qat güclü olmalıdır');
      }
      if (o.treaty === 'peace' && rel !== 'war') return fail(ev, p, 'Bu dövlətlə onsuz da sülh var');
      if (o.treaty === 'alliance' && rel === 'alliance') return fail(ev, p, 'Onsuz da müttəfiqsiniz');
      if (o.treaty === 'alliance' && rel === 'war') return fail(ev, p, 'İttifaqdan əvvəl sülh bağlamaq lazımdır');
      const why = dealBlocker(s, p.id, give);
      if (why) return fail(ev, p, why.text, why.params);
      for (const id of want.cities ?? []) if (s.cities[id]?.owner !== to.id || s.cities[id]?.isCapital) return fail(ev, p, 'Bu şəhəri istəmək olmaz');
      if (!hasOfferRoom(s, p.id, to.id)) return fail(ev, p, 'Bu oyunçuya artıq təklif göndərmisən — cavab gözlə');
      const offerId = newId(s, 'o');
      // what is offered is set aside now, so the other side can always accept (returned if it fails)
      for (const k of ['food', 'wood', 'stone', 'gold'] as const) {
        const amount = give[k] ?? 0;
        p.resources[k] -= amount;
        ensurePlayerStats(p);
        p.stats!.spent[k] += amount;
      }
      dip(s).offers.push({ id: offerId, from: p.id, to: to.id, give, want, treaty: o.treaty, round: s.round, paid: true, ...(o.demand ? { demand: true } : {}) });
      (dip(s).lastOffer ??= {})[`${p.id}>${to.id}`] = s.round;
      ev.push({ kind: 'offer', playerId: p.id, to: to.id, offerId });
      return;
    }
    case 'respond': {
      const offer = s.diplomacy?.offers.find((x) => x.id === o.offerId && x.to === p.id);
      if (!offer) return fail(ev, p, 'Bu təklif artıq yoxdur');
      removeOffer(s, offer.id);
      answerOffer(s, offer, o.accept, ev);
      return;
    }
    case 'gift': {
      const to = s.players.find((pp) => pp.id === o.to);
      if (!to || !to.alive || to.id === p.id) return fail(ev, p, 'Bu oyunçuya hədiyyə göndərmək olmaz');
      const team = p.team !== undefined && p.team === to.team;
      if (relation(s, p.id, to.id) !== 'alliance' && !team) return fail(ev, p, 'Hədiyyə yalnız müttəfiqə göndərilir');
      const give = cleanDeal(o.give);
      if (dealEmpty(give)) return fail(ev, p, 'Hədiyyə boşdur');
      const why = dealBlocker(s, p.id, give);
      if (why) return fail(ev, p, why.text, why.params);
      hand(s, p, to, give, (id, owner) => setCityOwner(s, s.cities[id], owner));
      ev.push({ kind: 'gift', playerId: p.id, to: to.id, text: dealText(s, give) });
      return;
    }
    case 'declareWar': {
      const t = s.players.find((pp) => pp.id === o.target);
      if (!t || !t.alive || t.id === p.id) return fail(ev, p, 'Belə oyunçu yoxdur');
      if (relation(s, p.id, t.id) === 'war') return fail(ev, p, 'Onsuz da müharibədəsiniz');
      if (p.team !== undefined && p.team === t.team) return fail(ev, p, 'Komanda yoldaşına müharibə elan etmək olmaz');
      const _wasPeace = relation(s, p.id, t.id) !== 'war';
      setRelation(s, p.id, t.id, 'war');
      if (_wasPeace) {
        const d = dip(s);
        d.warGrace ??= {};
        const k = p.id < t.id ? `${p.id}|${t.id}` : `${t.id}|${p.id}`;
        d.warGrace[k] = s.round + WAR_GRACE_ROUNDS;
        ev.push({ kind: 'notice', playerId: t.id, text: '{who} sülh/ittifaqı pozdu — müharibə {n} tur sonra başlayacaq.', params: { who: p.name, n: WAR_GRACE_ROUNDS } });
        ev.push({ kind: 'notice', playerId: p.id, text: '{who} ilə müharibə {n} tur sonra başlayacaq.', params: { who: t.name, n: WAR_GRACE_ROUNDS } });
        expelWarUnits(s, p, t, ev);
      }
      const d = dip(s);
      const between = (x: import('./types').Offer) => (x.from === p.id && x.to === t.id) || (x.from === t.id && x.to === p.id);
      for (const x of d.offers) if (between(x)) refundOffer(s, x);
      d.offers = d.offers.filter((x) => !between(x));
      ev.push({ kind: 'war', playerId: p.id, target: t.id });
      return;
    }
    case 'raid': {
      const u = s.units[o.unitId];
      if (!u || u.owner !== p.id || u.fresh || u.attacked) return fail(ev, p, 'Hücum mümkün deyil');
      const t = tileAt(s, o.x, o.y);
      if (!t || !(t.building || t.road) || !t.owner) return fail(ev, p, 'Burada vurulacaq bina yoxdur');
      if (!hostile(s, p.id, t.owner)) return fail(ev, p, 'Bu dövlətlə sülh/ittifaq var — əvvəl müharibə elan et');
      const can = raidTargets(s, u, o.x, o.y);
      if (!can.length) return fail(ev, p, unitStats(s, u).range >= 2 ? 'Hədəf uzaqdadır' : 'Binanı yandırmaq üçün onun xanasında dayanmaq lazımdır');
      if (!can.includes(o.target)) return fail(ev, p, o.target === 'villager' ? 'Burada kəndli yoxdur' : 'Bunu buradan vurmaq olmaz');
      const owner = player(s, t.owner);
      u.attacked = true;
      u.moved = true;
      if (o.target === 'road') {
        // tear up the road / burn the bridge: nobody stands on a bridge that is struck (raidTargets)
        const bridge = isBridge(t);
        const damage = roadDamage(s, u, t);
        const hp = roadHp(t) - damage;
        const destroyed = hp <= 0;
        if (destroyed) {
          delete t.road;
          delete t.roadHp;
        } else t.roadHp = hp;
        if (p.civId === 'europeanHuns') p.resources.gold += 2; // talan qızılı
        ev.push({ kind: 'raid', playerId: p.id, unitId: u.id, x: t.x, y: t.y, target: 'road', building: 'road', damage, destroyed, tileOwner: owner.id, ...(bridge ? { bridge: true } : {}) });
        return;
      }
      const b = t.building!;
      if (o.target === 'villager') {
        b.worked = false;
        owner.villagers = Math.max(0, owner.villagers - 1);
        ev.push({ kind: 'raid', playerId: p.id, unitId: u.id, x: t.x, y: t.y, target: 'villager', building: b.type, damage: 0, destroyed: false, tileOwner: owner.id });
        return;
      }
      const damage = raidDamage(s, u, b);
      const hp = buildingHp(b) - damage;
      const destroyed = hp <= 0;
      // the villager of a burned building runs home: they stay in the free pool
      let growthLost = 0;
      let lostIn: string | undefined;
      if (destroyed) {
        delete t.building;
        // the city loses the growth the building gave it (1 per level), but never a level:
        // growth may go below zero, and new buildings must first pay that debt back
        const c = t.ownerCity ? s.cities[t.ownerCity] : undefined;
        if (c && c.owner === owner.id) {
          growthLost = b.level ?? 1;
          c.pop -= growthLost;
          lostIn = c.id;
        }
      } else b.hp = hp;
      if (p.civId === 'europeanHuns') p.resources.gold += 2; // talan qızılı
      if (p.civId === 'mongols') {
        // loot: what the building yields in a round
        const y = buildingYield(owner, b.type, b.level ?? 1);
        (Object.keys(y) as (keyof typeof y)[]).forEach((k) => (p.resources[k] += y[k] ?? 0));
      }
      ev.push({ kind: 'raid', playerId: p.id, unitId: u.id, x: t.x, y: t.y, target: 'building', building: b.type, damage, destroyed, tileOwner: owner.id, ...(lostIn ? { cityId: lostIn, growthLost } : {}) });
      return;
    }
    case 'exchange': {
      if (!marketsOf(s, p.id).length) return fail(ev, p, 'Mübadilə üçün bazar lazımdır');
      const RES: ResourceKind[] = ['food', 'wood', 'stone', 'gold'];
      if (!RES.includes(o.give) || !RES.includes(o.get) || o.give === o.get) return fail(ev, p, 'Belə mübadilə olmaz');
      if (p.resources[o.give] < exchangeRate(p)) return fail(ev, p, 'Resurs çatmır');
      const cost = exchangeRate(p);
      p.resources[o.give] -= cost;
      ensurePlayerStats(p);
      p.stats!.spent[o.give] += cost;
      p.resources[o.get] += 1;
      return;
    }
    case 'repair': {
      const t = tileAt(s, o.x, o.y);
      const b = t?.building;
      if (!t || !(b || t.road) || t.owner !== p.id) return fail(ev, p, 'Burada bina yoxdur');
      // the building and the road / bridge on this tile are mended together
      const cost = tileRepairCost(t);
      if (!cost) return fail(ev, p, 'Bina salamatdır');
      const occ = unitAt(s, t.x, t.y);
      if (occ && occ.owner !== p.id && hostile(s, occ.owner, p.id)) return fail(ev, p, 'Düşmən binanın üstündədir — əvvəl onu qov');
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      if (b) delete b.hp;
      delete t.roadHp;
      return;
    }
    case 'demolish': {
      const t = tileAt(s, o.x, o.y);
      const b = t?.building;
      if (!t || !b || t.owner !== p.id) return fail(ev, p, 'Burada sənin binan yoxdur');
      // tearing down is never free: half of what it cost to build
      const cost = demolishCost(b);
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      // like a burned building: the villager goes back to the free pool, and the city loses the
      // growth the building gave it (1 per level) but never a level — growth may go below zero
      delete t.building;
      // meyvə and heyvan are used up with the building; a gold seam, fish and pearls stay where they are
      if (!keptOnDemolish(t.resource)) delete t.resource;
      const c = t.ownerCity ? s.cities[t.ownerCity] : undefined;
      if (c && c.owner === p.id) {
        const growthLost = b.level ?? 1;
        c.pop -= growthLost;
        ev.push({ kind: 'demolish', playerId: p.id, x: t.x, y: t.y, building: b.type, cityId: c.id, growthLost });
      } else ev.push({ kind: 'demolish', playerId: p.id, x: t.x, y: t.y, building: b.type });
      return;
    }
    case 'clearForest': {
      const t = tileAt(s, o.x, o.y);
      if (!t || !canClearForest(p, t)) return fail(ev, p, 'Burada qırılacaq meşən yoxdur');
      const occ = unitAt(s, t.x, t.y);
      if (occ && occ.owner !== p.id && hostile(s, occ.owner, p.id)) return fail(ev, p, 'Düşmən meşədədir — əvvəl onu qov');
      const cost = clearForestCost();
      if (!canAfford(p.resources, cost)) return fail(ev, p, 'Resurs çatmır');
      spendResources(p, cost);
      // open field now: the game in it (heyvan) is gone with the trees; a road through it stays
      t.terrain = 'field';
      if (t.resource === 'animal') delete t.resource;
      ev.push({ kind: 'clearForest', playerId: p.id, x: t.x, y: t.y });
      return;
    }
    case 'research': {
      const fork = lockedBy(p.techs, p.civId, o.techId, s.diplomacyMode);
      if (fork) return fail(ev, p, 'Bu yol bağlanıb — seçimin: "{tech}"', { tech: `@tech:${fork}` });
      if (!availableTechs(p, s.diplomacyMode).includes(o.techId)) return fail(ev, p, 'Bu araşdırma açıq deyil');
      const cost = techCost(ALL_TECHS[o.techId], citiesOf(s, p.id).length, p.civId, p.techs, s.diplomacyMode);
      if (p.resources.gold < cost) return fail(ev, p, 'Qızıl çatmır');
      p.resources.gold -= cost;
      ensurePlayerStats(p);
      p.stats!.spent.gold += cost;
      p.techs.push(o.techId);
      ev.push({ kind: 'research', playerId: p.id, techId: o.techId });
      return;
    }
  }
}

function cleanDeal(d: import('./types').Deal | undefined): import('./types').Deal {
  const out: import('./types').Deal = {};
  for (const k of ['food', 'wood', 'stone', 'gold'] as const) {
    const n = Math.floor(Number(d?.[k] ?? 0));
    if (n > 0) out[k] = Math.min(n, 999);
  }
  const cities = Array.isArray(d?.cities) ? [...new Set(d!.cities.filter((c) => typeof c === 'string'))].slice(0, 5) : [];
  if (cities.length) out.cities = cities;
  return out;
}

/** Carry out (or turn down) an offer and record what happened */
function answerOffer(s: GameState, offer: import('./types').Offer, accept: boolean, ev: GameEvent[]) {
  const text = `${dealText(s, offer.give)} ⇄ ${dealText(s, offer.want)}`;
  if (!accept) {
    refundOffer(s, offer);
    ev.push({ kind: 'deal', playerId: offer.to, from: offer.from, accepted: false, treaty: offer.treaty, text, ...(offer.demand ? { demand: true } : {}) });
    // a refused ultimatum is war
    if (offer.demand && relation(s, offer.from, offer.to) !== 'war') {
      setRelation(s, offer.from, offer.to, 'war');
      ev.push({ kind: 'war', playerId: offer.from, target: offer.to });
    }
    return;
  }
  const why = executeOffer(s, offer, (id, owner) => setCityOwner(s, s.cities[id], owner));
  if (why) {
    refundOffer(s, offer);
    ev.push({ kind: 'fail', playerId: offer.to, text: 'Razılaşma baş tutmadı: {why}', params: { ...why.params, why: `@t:${why.text}` } });
    return;
  }
  ev.push({ kind: 'deal', playerId: offer.to, from: offer.from, accepted: true, treaty: offer.treaty, text });
}

function expelWarUnits(s: GameState, a: Player, b: Player, ev: GameEvent[]) {
  for (const [owner, foreign] of [[a, b], [b, a]] as [Player, Player][]) {
    const units = Object.values(s.units).filter((u) => u.owner === owner.id && tileAt(s, u.x, u.y)?.owner === foreign.id).sort((x, y) => x.id.localeCompare(y.id));
    for (const u of units) {
      const st = unitStats(s, u);
      const candidates = (preferOwn: boolean) => s.tiles.filter((t) =>
        !unitAt(s, t.x, t.y) && canEnter(s, u, t, st) && (preferOwn ? t.owner === owner.id : !t.owner),
      ).sort((x, y) => dist(u.x, u.y, x.x, x.y) - dist(u.x, u.y, y.x, y.y) || x.y - y.y || x.x - y.x);
      const destination = candidates(true)[0] ?? candidates(false)[0];
      if (!destination) continue;
      const from: [number, number] = [u.x, u.y];
      u.x = destination.x; u.y = destination.y;
      u.startX = u.x; u.startY = u.y; u.moved = true;
      ev.push({ kind: 'move', playerId: owner.id, unitId: u.id, from, to: [u.x, u.y] });
    }
  }
}

/** The last event, a move that stopped on the way: the screen tells the player why */
function markShort(ev: GameEvent[], why: 'blocked' | 'far') {
  const e = ev[ev.length - 1];
  if (e?.kind === 'move') e.short = why;
}

function moveUnit(s: GameState, p: Player, u: Unit, x: number, y: number, ev: GameEvent[]) {
  ev.push({ kind: 'move', playerId: p.id, unitId: u.id, from: [u.x, u.y], to: [x, y] });
  u.x = x;
  u.y = y;
  u.moved = true;
  syncCargo(u);
}

/** Passengers stand where their ship stands (Godot: Turn._sync_cargo) */
function syncCargo(ship: Unit) {
  for (const c of ship.cargo ?? []) { c.x = ship.x; c.y = ship.y; }
}

/** Indexes of the orders that fail in the player's own plan (what planPreview shows them) */
function failsInPlan(prev: GameState, pid: string, list: Order[]): Set<number> {
  const s = clone(prev);
  for (const u of Object.values(s.units)) {
    u.startX = u.x;
    u.startY = u.y;
    u.moved = false;
    u.attacked = false;
  }
  const p = player(s, pid);
  const out = new Set<number>();
  for (let i = 0; i < list.length; i++) {
    const ev: GameEvent[] = [];
    applyOrder(s, p, list[i], ev);
    if (ev.some((e) => e.kind === 'fail')) out.add(i);
  }
  return out;
}

/** A move tried again after the fight: only to a free tile on a free path – no detour, no fight */
function retryMove(s: GameState, p: Player, o: Extract<Order, { kind: 'move' }>, ev: GameEvent[], later: Set<number>) {
  const u = s.units[o.unitId];
  if (!u || u.owner !== p.id || u.fresh || u.moved) return fail(ev, p, 'Vahid hərəkət edə bilmir');
  const t = tileAt(s, o.x, o.y);
  const there = unitAt(s, o.x, o.y);
  if (there?.owner === p.id && !(t?.owner && inWarGrace(s, p.id, t.owner))) return failUnit(ev, p, 'Xana başqa vahid tərəfindən tutulub', u.id);
  if ((t?.owner && inWarGrace(s, p.id, t.owner)) || there || !reachable(s, u, later).has(`${o.x},${o.y}`)) {
    // say what closed the way: a truce, a rival unit (often one that moved earlier in the round's order), the distance
    const why = blockedWhy(s, u, o.x, o.y, later);
    return failUnit(ev, p, why.text, u.id, why.params);
  }
  moveUnit(s, p, u, o.x, o.y, ev);
  updateExplored(s, p.id);
}

/** The second try of an attack whose unit had its own move: it strikes from where it stands now, without walking */
function retryAttack(s: GameState, p: Player, o: Extract<Order, { kind: 'attack' }>, ev: GameEvent[]) {
  const u = s.units[o.unitId];
  if (!u || u.owner !== p.id || u.fresh || u.attacked) return fail(ev, p, 'Hücum mümkün deyil');
  const target = s.units[o.targetId];
  if (!target) return fail(ev, p, 'Hədəf artıq yoxdur');
  doAttack(s, p, u, target, ev, false);
  updateExplored(s, p.id);
}

/** An attack order in this ruler's combat phase (see resolveRound): a unit that stood when the fight began
 *  strikes with the strength it had then, even if it has fallen since. The blow falls on the tile aimed at:
 *  whichever enemy stands there now is hit; if they have all gone, the order is a miss and the unit stays where it is.
 *  `walks`: the unit may still close in on a target out of reach (false when it had its own move order this round,
 *  so a move that failed never turns into a walk to some other tile). */
function strike(s: GameState, p: Player, o: Extract<Order, { kind: 'attack' }>, start: Map<string, { unit: Unit; hp: number }>, aim: Map<string, [number, number]>, ev: GameEvent[], walks = true) {
  const was = start.get(o.unitId);
  const live = s.units[o.unitId];
  const u = live ?? (was && was.unit.owner === p.id ? was.unit : undefined);
  if (!u || u.owner !== p.id || u.fresh || u.attacked) return fail(ev, p, 'Hücum mümkün deyil');
  const at = o.x !== undefined && o.y !== undefined ? ([o.x, o.y] as [number, number]) : aim.get(o.targetId);
  if (!at) return fail(ev, p, 'Hədəf artıq yoxdur');
  const target = unitAt(s, at[0], at[1]);
  if (!target || (target.id !== o.targetId && !hostile(s, p.id, target.owner))) {
    if (!live || target?.owner === p.id) return;
    ev.push({ kind: 'miss', playerId: p.id, unitId: u.id, x: at[0], y: at[1] });
    return;
  }
  return doAttack(s, p, u, target, ev, walks, was ? { hp: was.hp, fallen: !live } : undefined);
}

/** Walk to the reachable tile closest to x, y (never onto it). Returns the distance left, or undefined if there is no way. */
function approach(s: GameState, p: Player, u: Unit, x: number, y: number, ev: GameEvent[]): number | undefined {
  let best: [number, number] | undefined;
  let bd = Infinity;
  for (const k of reachable(s, u).keys()) {
    const [kx, ky] = k.split(',').map(Number);
    const d = dist(kx, ky, x, y);
    if (d > 0 && d < bd) {
      bd = d;
      best = [kx, ky];
    }
  }
  if (!best) return undefined;
  moveUnit(s, p, u, best[0], best[1], ev);
  return bd;
}

function doAttack(s: GameState, p: Player, u: Unit, target: Unit, ev: GameEvent[], allowApproach: boolean, strength?: { hp: number; fallen: boolean }) {
  const fallen = !!strength?.fallen;
  if (target.owner === p.id) return fail(ev, p, 'Öz vahidinə hücum olmaz');
  if (!hostile(s, p.id, target.owner)) return fail(ev, p, 'Bu dövlətlə sülh/ittifaq var — əvvəl müharibə elan et');
  const range = unitStats(s, u).range;
  if (dist(u.x, u.y, target.x, target.y) > range) {
    if (!allowApproach || u.moved || fallen) return failUnit(ev, p, 'Hədəf uzaqdadır', u.id);
    // move to the reachable tile closest to the target, then strike if in range
    const left = approach(s, p, u, target.x, target.y, ev);
    if (left === undefined) return fail(ev, p, 'Hədəfə çatmaq olmur');
    if (left > range) return markShort(ev, 'far');
  }
  // Teppo: the musket needs a standing shot — no firing in a turn it moved
  if (u.type === 'teppo' && u.moved) return fail(ev, p, 'Teppo hərəkət etdiyi tur atəş aça bilmir');
  // the strength from the start of the fight (a blow taken since does not weaken this one)
  const ownHp = u.hp;
  if (strength) u.hp = strength.hp;
  const { damage, retaliation } = previewCombat(s, u, target);
  u.hp = ownHp;
  // Böyük Hun horse archer and Əfşar Zənburək (vur-qaç): not moved yet → may still move after shooting
  const skirmish = ((u.type === 'horseArcher' && p.civId === 'greatHuns') || u.type === 'zamburak') && !u.moved;
  target.hp -= damage;
  // Fit verən ox: the hit unit moves one tile less next round
  if (WHISTLING.includes(u.type) && p.techs.includes('whistlingArrow')) target.slowedRound = s.round + 1;
  const killed = target.hp <= 0;
  let attackerDied = false;
  if (!killed && !fallen) {
    u.hp -= retaliation;
    attackerDied = u.hp <= 0;
  }
  u.attacked = true;
  if (!skirmish) u.moved = true;
  ev.push({
    kind: 'attack',
    playerId: p.id,
    unitId: u.id,
    targetId: target.id,
    damage,
    retaliation: killed || fallen ? 0 : retaliation,
    killed,
    attackerDied,
    targetOwner: target.owner,
    ...(fallen ? { fallen: true } : {}),
  });
  if (killed) {
    const tx = target.x;
    const ty = target.y;
    killUnit(s, target, ev, p.id);
    // melee units step into the tile they cleared (Polytopia)
    if (range === 1 && !fallen && !unitAt(s, tx, ty) && tileAt(s, tx, ty) && reachableOrAdjacent(s, u, tx, ty)) {
      moveUnit(s, p, u, tx, ty, ev);
    }
  }
  if (attackerDied) killUnit(s, u, ev, target.owner);
}

function reachableOrAdjacent(s: GameState, u: Unit, x: number, y: number) {
  const t = tileAt(s, x, y)!;
  const naval = unitStats(s, u).naval;
  const ok = naval ? (t.terrain === 'water' || t.terrain === 'ocean') && !t.road : (t.terrain !== 'water' && t.terrain !== 'ocean') || (t.terrain === 'water' && !!t.road);
  // no stepping onto a mountain the unit could not climb (Dağçılıq)
  if (ok && !naval && t.terrain === 'mountain' && !t.cityId && !canClimb(s, u, t)) return false;
  return ok && dist(u.x, u.y, x, y) === 1;
}

/** by: the player whose soldier struck the blow (shown as "… killed by …") */
function killUnit(s: GameState, u: Unit, ev: GameEvent[], by?: string) {
  delete s.units[u.id];
  // a sunk ship takes its soldiers down with it
  for (const c of u.cargo ?? []) killUnit(s, c, ev, by);
  if (u.type === 'king') {
    const p = player(s, u.owner);
    // rest of this round + 3 full rounds of rebellion; king returns after them
    p.rebellion = rebellionRounds(p) + 1;
    ev.push({ kind: 'kingDied', playerId: p.id, ...(by ? { by } : {}) });
  }
}

export function spawnUnit(s: GameState, p: Player, type: Unit['type'], x: number, y: number, name?: string): Unit {
  const id = newId(s, 'u');
  const u: Unit = { id, owner: p.id, type, x, y, hp: 0, name, startX: x, startY: y, moved: true, attacked: true, fresh: true };
  u.hp = unitStats(s, u).hp;
  s.units[id] = u;
  return u;
}

function captureCity(s: GameState, p: Player, c: City, ev: GameEvent[]) {
  const from = c.owner;
  const wasCapital = c.isCapital;
  if (from === null) {
    const used = new Set(Object.values(s.cities).map((cc) => cc.name));
    c.name = CIVS[p.civId].cityNames.find((n) => !used.has(n)) ?? c.name;
    p.resources.gold += CIVS[p.civId].villageReward ?? 2; // village reward (Qızıl Orda: xərac)
  } else {
    p.resources.gold += CIVS[p.civId].conquestLoot ?? 0; // Teymurilər: fəth qəniməti
    player(s, from).lastLostTo = p.id;
  }
  setCityOwner(s, c, p.id);
  ev.push({ kind: 'capture', playerId: p.id, cityId: c.id, from });
  if (from && wasCapital) {
    const loser = player(s, from);
    const next = strongestCity(s, from);
    if (next) next.isCapital = true;
    void loser;
  }
}

function growCity(s: GameState, p: Player, c: City, amount: number, ev: GameEvent[]) {
  c.pop += amount;
  // Prussiya grows slowly: one more growth per level
  const need = () => c.level + 1 + (p.civId === 'prussia' ? 1 : 0);
  while (c.pop >= need()) {
    c.pop -= need();
    c.level += 1;
    claimTerritory(s, c);
    ev.push({ kind: 'levelUp', playerId: p.id, cityId: c.id, level: c.level });
    // from level 4 on, every new level brings a commander
    if (c.level >= COMMANDER_LEVEL) {
      c.commanderGiven = true;
      giveCommander(s, p, c, ev);
    }
  }
}

/** Big city -> a commander (no name: just "Sərkərdə"). Commanders never revive. */
function giveCommander(s: GameState, p: Player, c: City, ev: GameEvent[]) {
  p.commandersUsed++;
  // the commander appears in the city itself; our own unit standing there steps aside to a free tile next to it
  const home = tileAt(s, c.x, c.y)!;
  const occ = unitAt(s, c.x, c.y);
  if (occ && occ.owner === p.id) {
    const aside = neighbors(s, c.x, c.y).find((t) => !unitAt(s, t.x, t.y) && canEnter(s, occ, t));
    if (aside) {
      ev.push({ kind: 'move', playerId: p.id, unitId: occ.id, from: [occ.x, occ.y], to: [aside.x, aside.y] });
      occ.x = aside.x;
      occ.y = aside.y;
      // the step aside is not the unit's own move: it keeps its right to act and to capture
      occ.startX = aside.x;
      occ.startY = aside.y;
    }
  }
  const spot = [home, ...neighbors(s, c.x, c.y)].find(
    (t) => t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(s, t.x, t.y),
  );
  if (!spot) return;
  const u = spawnUnit(s, p, 'commander', spot.x, spot.y);
  ev.push({ kind: 'commander', playerId: p.id, unitId: u.id });
}

function endOfRound(s: GameState, ev: GameEvent[]) {
  // healing: units that rested
  for (const u of Object.values(s.units)) {
    if (!u.moved && !u.attacked && !u.fresh) {
      const t = tileAt(s, u.x, u.y)!;
      const inOwnCity = t.cityId && s.cities[t.cityId].owner === u.owner;
      const shaman = player(s, u.owner).techs.includes('shaman') ? 2 : 0;
      // ships resting in their own Liman / Tərsanə mend 2 more
      const dock = unitStats(s, u).naval && t.owner === u.owner && portLevel(t) >= 2 ? 2 : 0;
      u.hp = Math.min(unitStats(s, u).hp, u.hp + (inOwnCity ? 4 : t.owner === u.owner ? 3 : 2) + shaman + dock);
    }
    u.fresh = false;
    for (const c of u.cargo ?? []) c.fresh = false;
  }

  // damaged buildings, roads and bridges mend when no enemy stands on them
  for (const t of s.tiles) {
    const b = t.building;
    const hurt = !!b && b.hp !== undefined;
    if (!hurt && t.roadHp === undefined) continue;
    const occ = unitAt(s, t.x, t.y);
    if (occ && t.owner && occ.owner !== t.owner && hostile(s, occ.owner, t.owner)) continue;
    if (b && b.hp !== undefined) {
      b.hp = Math.min(buildingMaxHp(b), b.hp + 2);
      if (b.hp >= buildingMaxHp(b)) delete b.hp;
    }
    if (t.roadHp !== undefined) {
      if (t.road) t.roadHp = Math.min(roadMaxHp(t), t.roadHp + 2);
      if (!t.road || t.roadHp >= roadMaxHp(t)) delete t.roadHp;
    }
  }

  // the computer answers the offers it got this round; people answer next round
  if (s.diplomacy) {
    for (const o of [...s.diplomacy.offers]) {
      const to = s.players.find((pp) => pp.id === o.to);
      // Teymurilər: their offers reach the other court a round late
      const late = player(s, o.from).civId === 'timurid' ? 1 : 0;
      if (!to || !isBot(to) || o.round + late !== s.round) continue;
      removeOffer(s, o.id);
      answerOffer(s, o, aiAccepts(s, o), ev);
    }
  }

  // a lost city takes its villagers with it: send home whoever has no place left
  for (const p of s.players) {
    let extra = -freeVillagers(s, p.id);
    for (const t of workedBuildings(s, p.id).reverse()) {
      if (extra <= 0) break;
      t.building!.worked = false;
      extra--;
    }
  }

  for (const p of s.players) {
    if (!p.alive) continue;
    if (p.rebellion > 0) {
      // kəndlilər üsyan edir: heç bir qazanc yoxdur
      p.rebellion -= 1;
      if (p.rebellion === 0) respawnKing(s, p, ev);
      continue;
    }
    const inc = playerIncome(s, p);
    // difficulty: computer rivals earn less (easy) or more (hard, khagan)
    const mult = p.isAI ? difficultyOf(s).income : 1;
    p.resources.food += Math.round(inc.food * mult);
    p.resources.wood += Math.round(inc.wood * mult);
    p.resources.stone += Math.round(inc.stone * mult);
    p.resources.gold += Math.round(inc.gold * mult);
  }
  // crops grow only for loyal players
  for (const t of s.tiles) {
    if (t.building && t.building.growIn > 0 && t.owner && player(s, t.owner).rebellion === 0) t.building.growIn -= 1;
  }

  // elimination
  for (const p of s.players) {
    if (!p.alive) continue;
    if (citiesOf(s, p.id).length === 0) {
      p.alive = false;
      p.eliminatedBy = p.lastLostTo;
      p.eliminatedRound = s.round;
      dropFromOrder(s, p.id);
      for (const u of unitsOf(s, p.id)) delete s.units[u.id];
      ev.push({ kind: 'eliminated', playerId: p.id, by: p.lastLostTo });
    }
  }
  expireOffers(s);
  checkWin(s);
  s.round += 1;
}

/**
 * Ways to win:
 * - conquest: only you (or you and your allies) are left — every rival city is taken
 * - score: someone reaches the score limit (winMode 'score')
 * - rounds: the round limit is reached (classic games; a safety net for the others)
 */
function checkWin(s: GameState) {
  const alive = s.players.filter((p) => p.alive);
  const byScore = () => alive.slice().sort((a, b) => score(s, b.id) - score(s, a.id));
  const withAllies = (id: string) => [id, ...alive.filter((p) => p.id !== id && relation(s, id, p.id) === 'alliance').map((p) => p.id)];
  const oneBloc = alive.every((a) => alive.every((b) => a === b || relation(s, a.id, b.id) === 'alliance'));
  if (alive.length <= 1 || oneBloc) {
    s.over = true;
    s.winner = byScore()[0]?.id;
    s.winners = alive.map((p) => p.id);
    return;
  }
  const limit = s.scoreLimit ?? 0;
  if (s.winMode === 'score' && limit > 0) {
    const top = byScore()[0];
    if (score(s, top.id) >= limit) {
      s.over = true;
      s.winner = top.id;
      s.winners = withAllies(top.id);
      return;
    }
  }
  if (s.round >= s.maxRounds) {
    s.over = true;
    s.winner = byScore()[0].id;
    s.winners = withAllies(s.winner);
  }
}

function respawnKing(s: GameState, p: Player, ev: GameEvent[]) {
  let cap = citiesOf(s, p.id).find((c) => c.isCapital);
  if (!cap) {
    cap = strongestCity(s, p.id);
    if (!cap) return;
    for (const c of citiesOf(s, p.id)) c.isCapital = false;
    cap.isCapital = true; // the strongest city becomes the new capital
  }
  const spot = [tileAt(s, cap.x, cap.y)!, ...neighbors(s, cap.x, cap.y)].find(
    (t) => t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(s, t.x, t.y),
  );
  if (!spot) {
    p.rebellion = 1; // nowhere to stand: try again next round
    return;
  }
  // the ruler the player chose comes back, not the state's default king
  const u = spawnUnit(s, p, 'king', spot.x, spot.y, p.ruler !== undefined ? RULERS[p.civId].az[p.ruler] : CIVS[p.civId].king);
  u.fresh = false;
  ev.push({ kind: 'kingReturns', playerId: p.id, cityId: cap.id });
}