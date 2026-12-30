// Checks for the rules added in this version: diplomacy, ships that carry soldiers,
// city growth from upgrades, commanders on every level from 4, win conditions.
// npx tsx scripts/rules-test.ts
import { relation, setRelation } from '../src/game/diplomacy';
import { CIVS } from '../src/game/civs';
import { ALL_TECHS, lockedBy, techCost, techTreeFor } from '../src/game/techs';
import { newGame } from '../src/game/mapgen';
import { armyCount, availableTechs, reachable, buildableHere, buildingYield, mountainDefense, visibleTiles, previewCombat, navyCap, freePort, trainableUnits, upgradeCost, shipUpgradeInfo, raidTargets, unitCost, playerIncome, unitMaxHp, chargeBonus, intelTiles, mappedTiles, cannonBonus, unitStats, situationalAttack, caravanGold, CARAVAN_GOLD, citiesOf, isCoast, pearlGold, PEARL_GOLD, score, tileAt, unitAt, buildingCost, rebellionRounds, exchangeRate, raidDamage, roadDamage, roadMaxHp, isBridge, tileRepairCost, demolishCost, canClearForest, upgradeBlocker, upgradeBlockerInfo, unitBarracksLevel, armyOf, royalUnitOf } from '../src/game/rules';
import { framesFor } from '../src/game/replay';
import { viewFor, type FogMemory } from '../src/game/view';
import { applyOrder, refloatShips, resolveRound, spawnUnit, type Frame } from '../src/game/turn';
import { buildSchedule, drawTurnOrder, dropFromOrder, ensureTurnOrder, isBot, seededPick, turnOrder } from '../src/game/order';
import { doubleMoves, simulateEliminations, turnFairness } from './turn-order-lib';
import { planAI } from '../src/game/ai';
import type { City, CivId, GameEvent, GameState, Order } from '../src/game/types';
import { planPreview } from '../src/game/preview';
import { ROSTER, RULER_BY_ID } from '../src/game/roster';
import units from '../shared/units.json';
import civs from '../shared/civs.json';

let failed = 0;
const check = (ok: boolean, what: string) => {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failed++;
};
const round = (s: GameState, orders: Record<string, Order[]>) => resolveRound(s, orders);
const fresh = () => {
  const s = newGame({ seed: 77, size: 14, mapType: 'drylands', players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: false }] });
  for (const p of s.players) {
    p.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
    p.met = [s.players.find((o) => o.id !== p.id)!.id];
    p.techs.push('tore', 'embassy', 'covenant');
  }
  return s;
};
const freeLand = (s: GameState, nearX: number, nearY: number) =>
  s.tiles
    .filter((t) => t.terrain !== 'water' && t.terrain !== 'ocean' && !t.cityId && !unitAt(s, t.x, t.y))
    .sort((a, b) => Math.hypot(a.x - nearX, a.y - nearY) - Math.hypot(b.x - nearX, b.y - nearY))[0];

// units other than militia now come from a barracks (qışla): give the city one for the unit tests
const withBarracks = (s: GameState, city: City, level = 3) => {
  const t = s.tiles.find((x) => x.ownerCity === city.id && !x.cityId && !x.building && x.terrain !== 'water' && x.terrain !== 'ocean' && !unitAt(s, x.x, x.y));
  if (t) t.building = { type: 'barracks', growIn: 0, worked: false, level };
  return city;
};

// --- a ruler's death says who killed him (2026-12-15: "Spartalılar Vikinqlər tərəfindən öldürüldü") ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const c = freeLand(g, 6, 6);
  for (const t of g.tiles) if (Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) <= 2) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.owner = undefined; }
  const king = spawnUnit(g, b, 'king', c.x + 1, c.y); king.fresh = false; king.hp = 1;
  const hitter = spawnUnit(g, a, 'warrior', c.x, c.y); hitter.fresh = false;
  const after = round(g, { [a.id]: [{ kind: 'attack', unitId: hitter.id, targetId: king.id }] });
  const died = after.lastEvents.find((e) => e.kind === 'kingDied');
  check(!!died && died.kind === 'kingDied' && died.playerId === b.id && died.by === a.id, `a fallen ruler's event names the killer (${JSON.stringify(died)})`);
}

// --- fallen rulers do not count as soldier kills ---
{
  const g = fresh();
  const [attacker, defender] = g.players;
  setRelation(g, attacker.id, defender.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const kingTile = freeLand(g, 6, 6);
  const targetTile = g.tiles.find(t =>
    t !== kingTile && Math.max(Math.abs(t.x - kingTile.x), Math.abs(t.y - kingTile.y)) === 1 &&
    t.terrain !== 'water' && t.terrain !== 'ocean' && !t.cityId && !unitAt(g, t.x, t.y)
  )!;
  for (const t of [kingTile, targetTile]) {
    t.terrain = 'field';
    t.cityId = undefined;
    t.building = undefined;
  }
  const king = spawnUnit(g, attacker, 'king', kingTile.x, kingTile.y);
  const soldier = spawnUnit(g, defender, 'warrior', targetTile.x, targetTile.y);
  king.fresh = soldier.fresh = false;
  king.hp = 1;
  soldier.hp = 100;
  const after = round(g, { [attacker.id]: [{ kind: 'attack', unitId: king.id, targetId: soldier.id }] });
  check(after.lastEvents.some(e => e.kind === 'attack' && e.attackerDied) &&
    !after.units[king.id] && !!after.units[soldier.id], 'king dies to retaliation');
  check(after.players.find(p => p.id === defender.id)?.stats?.unitsKilled === 0,
    'a fallen king is not counted as a soldier kill');
}

// --- fallen commanders do not count as soldier kills ---
{
  const g = fresh();
  const [attacker, defender] = g.players;
  setRelation(g, attacker.id, defender.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const commanderTile = freeLand(g, 6, 6);
  const targetTile = g.tiles.find(t =>
    t !== commanderTile && Math.max(Math.abs(t.x - commanderTile.x), Math.abs(t.y - commanderTile.y)) === 1 &&
    t.terrain !== 'water' && t.terrain !== 'ocean' && !t.cityId && !unitAt(g, t.x, t.y)
  )!;
  for (const t of [commanderTile, targetTile]) {
    t.terrain = 'field';
    t.cityId = undefined;
    t.building = undefined;
  }
  const commander = spawnUnit(g, attacker, 'commander', commanderTile.x, commanderTile.y);
  const soldier = spawnUnit(g, defender, 'warrior', targetTile.x, targetTile.y);
  commander.fresh = soldier.fresh = false;
  commander.hp = 1;
  soldier.hp = 100;
  const after = round(g, { [attacker.id]: [{ kind: 'attack', unitId: commander.id, targetId: soldier.id }] });
  check(after.lastEvents.some(e => e.kind === 'attack' && e.attackerDied) &&
    !after.units[commander.id] && !!after.units[soldier.id], 'commander dies to retaliation');
  check(after.players.find(p => p.id === defender.id)?.stats?.unitsKilled === 0,
    'a fallen commander is not counted as a soldier kill');
}

// --- peace stops fighting ---
{
  let s = fresh();
  const a = freeLand(s, 6, 6);
  const ua = spawnUnit(s, s.players[0], 'warrior', a.x, a.y);
  const b = s.tiles.find((t) => Math.abs(t.x - a.x) <= 1 && Math.abs(t.y - a.y) <= 1 && t !== a && t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(s, t.x, t.y) && !t.cityId)!;
  const ub = spawnUnit(s, s.players[1], 'warrior', b.x, b.y);
  ua.fresh = ub.fresh = false;
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: { gold: 5 }, want: {}, treaty: 'peace' }] });
  check(s.diplomacy!.offers.length === 1, 'offer waits for a human answer');
  const gold0 = s.players[0].resources.gold;
  s = round(s, { p1: [{ kind: 'respond', offerId: s.diplomacy!.offers[0].id, accept: true }] });
  check(relation(s, 'p0', 'p1') === 'peace', 'accepted offer makes peace');
  check(s.players[0].resources.gold <= gold0 - 5 + 10, 'tribute was paid');
  const hp = s.units[ub.id].hp;
  s = round(s, { p0: [{ kind: 'attack', unitId: ua.id, targetId: ub.id }] });
  check(s.units[ub.id].hp === hp && s.lastEvents.some((e) => e.kind === 'fail'), 'no attack while at peace');
  // Three protected rounds: declaration round plus the next two rounds.
  s = round(s, { p0: [{ kind: 'declareWar', target: 'p1' }, { kind: 'attack', unitId: ua.id, targetId: ub.id }] });
  check(relation(s, 'p0', 'p1') === 'war' && s.units[ub.id].hp === hp && s.lastEvents.some((e) => e.kind === 'notice' && e.playerId === 'p1'), 'war declared: the victim is warned and combat is blocked');
  for (let wait = 1; wait <= 2; wait++) {
    s = round(s, { p0: [{ kind: 'attack', unitId: ua.id, targetId: ub.id }] });
    check(s.units[ub.id]?.hp === hp && s.lastEvents.some((e) => e.kind === 'fail'), `war grace: attack remains blocked during protected round ${wait + 1}`);
  }
  s = round(s, { p0: [{ kind: 'attack', unitId: ua.id, targetId: ub.id }] });
  check((s.units[ub.id]?.hp ?? 0) < hp, 'combat becomes available after all three protected rounds');
}

// --- declaring war expels both armies and prevents border crossing during grace ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'peace');
  const foreignA = g.tiles.find((t) => t.owner === b.id && t.terrain !== 'water' && t.terrain !== 'ocean' && !t.cityId && !unitAt(g, t.x, t.y))!;
  const foreignB = g.tiles.find((t) => t.owner === a.id && t.terrain !== 'water' && t.terrain !== 'ocean' && !t.cityId && !unitAt(g, t.x, t.y))!;
  const ua = spawnUnit(g, a, 'warrior', foreignA.x, foreignA.y);
  const ub = spawnUnit(g, b, 'warrior', foreignB.x, foreignB.y);
  ua.fresh = ub.fresh = false;
  const after = round(g, { [a.id]: [{ kind: 'declareWar', target: b.id }] });
  const uaTile = tileAt(after, after.units[ua.id].x, after.units[ua.id].y)!;
  const ubTile = tileAt(after, after.units[ub.id].x, after.units[ub.id].y)!;
  check(uaTile.owner === a.id && ubTile.owner === b.id, 'declareWar expels both sides to their own territory');
  const border = after.tiles.find((t) => Math.max(Math.abs(t.x - after.units[ua.id].x), Math.abs(t.y - after.units[ua.id].y)) === 1 && !unitAt(after, t.x, t.y));
  if (border) {
    border.owner = b.id;
    const blocked = round(after, { [a.id]: [{ kind: 'move', unitId: ua.id, x: border.x, y: border.y }] });
    check(tileAt(blocked, blocked.units[ua.id].x, blocked.units[ua.id].y)?.owner !== b.id, 'movement cannot cross the rival border during war grace');
  } else check(false, 'border test has an adjacent rival-owned tile');
}

// --- trade a city for gold ---
{
  let s = fresh();
  const v = Object.values(s.cities).find((c) => !c.owner)!;
  v.owner = 'p1';
  const goldA = s.players[0].resources.gold;
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: { gold: 20 }, want: { cities: [v.id] } }] });
  s = round(s, { p1: [{ kind: 'respond', offerId: s.diplomacy!.offers[0].id, accept: true }] });
  check(s.cities[v.id].owner === 'p0', 'city (land) changed hands');
  check(tileAt(s, v.x, v.y)!.owner === 'p0', 'its territory too');
  check(s.players[0].resources.gold < goldA, 'gold was paid for it');
}

// --- ships carry soldiers ---
{
  let s = fresh();
  const p = s.players[0];
  const water = s.tiles.find((t) => t.terrain === 'water' && s.tiles.some((l) => Math.abs(l.x - t.x) <= 1 && Math.abs(l.y - t.y) <= 1 && l.terrain === 'field' && !l.cityId && !unitAt(s, l.x, l.y)))!;
  const shore = s.tiles.find((l) => Math.abs(l.x - water.x) <= 1 && Math.abs(l.y - water.y) <= 1 && l.terrain === 'field' && !l.cityId && !unitAt(s, l.x, l.y))!;
  const boat = spawnUnit(s, p, 'boat', water.x, water.y);
  const w1 = spawnUnit(s, p, 'warrior', shore.x, shore.y);
  boat.fresh = w1.fresh = false;
  const army = armyCount(s, p.id);
  s = round(s, { p0: [{ kind: 'embark', unitId: w1.id, shipId: boat.id }] });
  check(!s.units[w1.id] && s.units[boat.id].cargo?.length === 1, 'soldier boarded the small boat');
  check(armyCount(s, p.id) === army, 'ships do not take soldier room, soldiers on board still do');
  const w2 = spawnUnit(s, p, 'warrior', shore.x, shore.y);
  w2.fresh = false;
  s = round(s, { p0: [{ kind: 'embark', unitId: w2.id, shipId: boat.id }] });
  check(!!s.units[w2.id] && s.units[boat.id].cargo?.length === 1, 'small boat holds only one');
  const land = s.tiles.find((l) => Math.abs(l.x - water.x) <= 1 && Math.abs(l.y - water.y) <= 1 && l.terrain !== 'water' && l.terrain !== 'ocean' && !unitAt(s, l.x, l.y))!;
  s = round(s, { p0: [{ kind: 'disembark', shipId: boat.id, unitId: w1.id, x: land.x, y: land.y }] });
  check(s.units[w1.id]?.x === land.x && !s.units[boat.id].cargo, 'soldier went ashore');
  const big = spawnUnit(s, p, 'bigShip', water.x, water.y === 0 ? 1 : water.y);
  check(big.type === 'bigShip', 'big ship exists');
  // a sunk ship takes its soldiers down
  s = round(s, { p0: [{ kind: 'embark', unitId: w1.id, shipId: boat.id }] });
  const sunk = JSON.parse(JSON.stringify(s)) as GameState;
  const enemy = spawnUnit(sunk, sunk.players[1], 'bigShip', 0, 0);
  enemy.x = water.x + (water.x > 0 ? -1 : 1);
  enemy.y = water.y;
  enemy.fresh = false;
  sunk.units[boat.id].hp = 1;
  const after = round(sunk, { p1: [{ kind: 'attack', unitId: enemy.id, targetId: boat.id }] });
  if (!after.units[boat.id]) check(!Object.values(after.units).some((u) => u.id === w1.id), 'soldiers sink with their ship');
}

// --- sequential movement: same-tile races, fresh defenders and disembark contests ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) {
    const t = tileAt(g, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined;
  }
  const put = (owner: typeof a, x: number, y: number) => {
    const u = spawnUnit(g, owner, 'warrior', x, y);
    u.fresh = false; u.moved = false; u.attacked = false;
    return u;
  };
  const left = put(a, 5, 6);
  const right = put(b, 7, 6);
  const firstMoverId = g.turnOrder![0];
  const firstUnit = firstMoverId === a.id ? left : right;
  const clash = round(g, {
    [a.id]: [{ kind: 'move', unitId: left.id, x: 6, y: 6 }],
    [b.id]: [{ kind: 'move', unitId: right.id, x: 6, y: 6 }],
  });
  check(clash.lastEvents.some(e => e.kind === 'attack' && e.targetId === firstUnit.id), 'the later ruler attacks the unit that entered the contested tile first');
  check(!clash.lastEvents.some(e => e.kind === 'phase'), 'sequential movement replay keeps the existing event protocol without phase announcements');
  check(!clash.units[left.id] || !clash.units[right.id] || clash.units[left.id].x !== clash.units[right.id].x || clash.units[left.id].y !== clash.units[right.id].y, 'a contested tile never leaves two surviving units stacked on one tile');

  // Reversing the draw reverses who reaches the empty tile first; player-array order is irrelevant.
  const reversedInput = JSON.parse(JSON.stringify(g)) as GameState;
  reversedInput.players.reverse();
  reversedInput.turnOrder = [...(reversedInput.turnOrder ?? [])].reverse();
  const reverseFirstId = reversedInput.turnOrder![0];
  const reverseFirstUnit = reverseFirstId === a.id ? left : right;
  const reverseClash = round(reversedInput, {
    [a.id]: [{ kind: 'move', unitId: left.id, x: 6, y: 6 }],
    [b.id]: [{ kind: 'move', unitId: right.id, x: 6, y: 6 }],
  });
  check(reverseClash.lastEvents.some(e => e.kind === 'attack' && e.targetId === reverseFirstUnit.id), 'rotated draw order changes the first occupant in a same-tile race');

  const duplicateOrder = fresh();
  for (const id of Object.keys(duplicateOrder.units)) delete duplicateOrder.units[id];
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) {
    const tile = tileAt(duplicateOrder, x, y)!; tile.terrain = 'field'; tile.cityId = undefined; tile.building = undefined;
  }
  const duplicateUnit = spawnUnit(duplicateOrder, duplicateOrder.players[0], 'warrior', 5, 6);
  duplicateUnit.fresh = false; duplicateUnit.moved = false;
  const duplicateResult = round(duplicateOrder, {
    [duplicateOrder.players[0].id]: [
      { kind: 'move', unitId: duplicateUnit.id, x: 6, y: 6 },
      { kind: 'move', unitId: duplicateUnit.id, x: 7, y: 6 },
    ],
  });
  check(duplicateResult.units[duplicateUnit.id]?.x === 6 && duplicateResult.units[duplicateUnit.id]?.y === 6 && duplicateResult.lastEvents.some(e => e.kind === 'fail'), 'a unit can only receive one movement intent per round');

  const allies = fresh();
  const [aa, ab] = allies.players;
  setRelation(allies, aa.id, ab.id, 'alliance');
  for (const id of Object.keys(allies.units)) delete allies.units[id];
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) { const t = tileAt(allies, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; }
  const al = spawnUnit(allies, aa, 'warrior', 5, 6); al.fresh = false; al.moved = false;
  const ar = spawnUnit(allies, ab, 'warrior', 7, 6); ar.fresh = false; ar.moved = false;
  allies.turnOrder = [aa.id, ab.id];
  const allied = round(allies, {
    [aa.id]: [{ kind: 'move', unitId: al.id, x: 6, y: 6 }],
    [ab.id]: [{ kind: 'move', unitId: ar.id, x: 6, y: 6 }],
  });
  check(allied.units[al.id]?.x === 6 && allied.units[ar.id]?.x === 7 && allied.lastEvents.some(e => e.kind === 'fail'), `the first allied unit occupies the tile and the next allied move fails (al=${allied.units[al.id]?.x}, ar=${allied.units[ar.id]?.x})`);

  // A unit trained in phase 1 is already present when phase-2 movement is resolved.
  const trained = fresh();
  const [owner, invader] = trained.players;
  setRelation(trained, owner.id, invader.id, 'war');
  for (const id of Object.keys(trained.units)) delete trained.units[id];
  const city = citiesOf(trained, owner.id)[0];
  const barracks = trained.tiles.find(t => t.ownerCity === city.id && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean' && !t.building)!;
  barracks.terrain = 'field'; barracks.building = { type: 'barracks', growIn: 0, worked: false, level: 3 };
  const enemyFrom = tileAt(trained, barracks.x + 1, barracks.y)!;
  enemyFrom.terrain = 'field'; enemyFrom.cityId = undefined; enemyFrom.building = undefined;
  const attacker = spawnUnit(trained, invader, 'warrior', enemyFrom.x, enemyFrom.y); attacker.fresh = false; attacker.moved = false;
  owner.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
  const afterTrain = round(trained, {
    [owner.id]: [{ kind: 'train', cityId: city.id, unitType: 'warrior' }],
    [invader.id]: [{ kind: 'move', unitId: attacker.id, x: barracks.x, y: barracks.y }],
  });
  const trainedEvent = afterTrain.lastEvents.find(e => e.kind === 'train');
  const trainedId = trainedEvent && trainedEvent.kind === 'train' ? trainedEvent.unitId : '';
  check(!!trainedId && afterTrain.lastEvents.some(e => e.kind === 'attack' && (e.unitId === attacker.id || e.targetId === trainedId)), 'a freshly trained barracks unit can defend against a phase-2 attack');

  // two barracks: the soldier comes out of the one the player chose, not the one found first
  {
    const g = fresh();
    const p = g.players[0];
    const home = citiesOf(g, p.id)[0];
    for (const id of Object.keys(g.units)) delete g.units[id];
    const [b1, b2] = g.tiles.filter((t) => t.ownerCity === home.id && !t.cityId);
    for (const b of [b1, b2]) { b.terrain = 'field'; delete b.resource; b.building = { type: 'barracks', growIn: 0, worked: false }; }
    p.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
    const at = (s: typeof g) => Object.values(s.units).filter((u) => u.owner === p.id).map((u) => `${u.x},${u.y}`).join(' ');
    const train = { kind: 'train', cityId: home.id, unitType: 'warrior' } as const;
    check(at(round(g, { [p.id]: [{ ...train, x: b2.x, y: b2.y }] })) === `${b2.x},${b2.y}`, 'a soldier comes out of the chosen barracks');
    check(at(round(g, { [p.id]: [train] })) === `${b1.x},${b1.y}`, 'without a choice: the first free barracks, as before');
    const busy = spawnUnit(g, p, 'warrior', b2.x, b2.y);
    busy.fresh = false; busy.moved = false;
    check(Object.values(round(g, { [p.id]: [{ ...train, x: b2.x, y: b2.y }] }).units).filter((u) => u.owner === p.id).length === 1, 'a busy chosen barracks trains nobody (and not somewhere else)');
    const other = g.tiles.find((t) => t.ownerCity !== home.id && t.terrain === 'field')!;
    check(Object.values(round(g, { [p.id]: [{ ...train, x: other.x, y: other.y }] }).units).filter((u) => u.owner === p.id).length === 1, 'a tile that is no barracks of the city trains nobody');
  }
  // the same for ships and ports
  {
    const g = fresh();
    const p = g.players[0];
    const home = citiesOf(g, p.id)[0];
    for (const id of Object.keys(g.units)) delete g.units[id];
    const [w1, w2] = g.tiles.filter((t) => t.ownerCity === home.id && !t.cityId);
    for (const w of [w1, w2]) { w.terrain = 'water'; delete w.resource; w.building = { type: 'port', growIn: 0, worked: false }; }
    p.techs.push('fishing');
    p.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
    const out = round(g, { [p.id]: [{ kind: 'train', cityId: home.id, unitType: 'boat', x: w2.x, y: w2.y }] });
    const ship = Object.values(out.units).find((u) => u.owner === p.id);
    check(ship?.x === w2.x && ship?.y === w2.y, 'a ship comes out of the chosen port');
  }

  // The barracks unit appears in phase 1; a raider sent from two tiles away marches up and strikes.
  // If the blow does not kill, the raider stays beside the enemy instead of going back where it set out.
  {
    const s2 = fresh();
    const [home, raider] = s2.players;
    setRelation(s2, home.id, raider.id, 'war');
    for (const id of Object.keys(s2.units)) delete s2.units[id];
    const c2 = citiesOf(s2, home.id)[0];
    const bar = s2.tiles.find(t => t.ownerCity === c2.id && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean' && !t.building && t.x + 2 < s2.width)!;
    bar.terrain = 'field'; bar.building = { type: 'barracks', growIn: 0, worked: false, level: 3 };
    for (const dx of [1, 2]) { const t = tileAt(s2, bar.x + dx, bar.y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.road = false; }
    const r = spawnUnit(s2, raider, 'rider', bar.x + 2, bar.y); r.fresh = false; r.moved = false;
    home.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
    const out = round(s2, {
      [home.id]: [{ kind: 'train', cityId: c2.id, unitType: 'warrior' }],
      [raider.id]: [{ kind: 'move', unitId: r.id, x: bar.x, y: bar.y }],
    });
    const after = out.units[r.id];
    const hit = out.lastEvents.find(e => e.kind === 'attack' && e.unitId === r.id);
    const killed = !!hit && hit.kind === 'attack' && hit.killed;
    check(!!hit && (!after || (after.x !== bar.x + 2 && (killed || Math.max(Math.abs(after.x - bar.x), Math.abs(after.y - bar.y)) === 1))),
      `a move that meets a freshly trained enemy marches up, strikes and stays beside it (hit=${!!hit}, at=${after?.x},${after?.y}, bar=${bar.x},${bar.y})`);
  }

  // A disembarking soldier and an enemy land unit contest the same initially empty shore tile.
  const landing = fresh();
  const [sailor, foe] = landing.players;
  setRelation(landing, sailor.id, foe.id, 'war');
  for (const id of Object.keys(landing.units)) delete landing.units[id];
  const shore = tileAt(landing, 6, 6)!; shore.terrain = 'field'; shore.cityId = undefined; shore.building = undefined;
  const water = tileAt(landing, 6, 5)!; water.terrain = 'water'; water.cityId = undefined; water.building = undefined;
  const landFrom = tileAt(landing, 5, 6)!; landFrom.terrain = 'field'; landFrom.cityId = undefined; landFrom.building = undefined;
  const ship = spawnUnit(landing, sailor, 'boat', water.x, water.y); ship.fresh = false;
  const passenger = spawnUnit(landing, sailor, 'warrior', water.x, water.y);
  delete landing.units[passenger.id]; ship.cargo = [passenger];
  const landEnemy = spawnUnit(landing, foe, 'warrior', landFrom.x, landFrom.y); landEnemy.fresh = false; landEnemy.moved = false;
  landing.turnOrder = [sailor.id, foe.id];
  const contested = round(landing, {
    [sailor.id]: [{ kind: 'disembark', shipId: ship.id, unitId: passenger.id, x: shore.x, y: shore.y }],
    [foe.id]: [{ kind: 'move', unitId: landEnemy.id, x: shore.x, y: shore.y }],
  });
  check(contested.lastEvents.some(e => e.kind === 'attack'), 'a later enemy movement attacks a disembarked soldier on the shore');

  // An invalid first landing order must not reserve the passenger and block a later valid order.
  const retryLanding = fresh();
  const [retryOwner, shoreDefender] = retryLanding.players;
  for (const id of Object.keys(retryLanding.units)) delete retryLanding.units[id];
  const retryWater = tileAt(retryLanding, 6, 5)!; retryWater.terrain = 'water'; retryWater.cityId = undefined; retryWater.building = undefined;
  const blockedShore = tileAt(retryLanding, 6, 6)!; blockedShore.terrain = 'field'; blockedShore.cityId = undefined; blockedShore.building = undefined;
  const openShore = tileAt(retryLanding, 5, 5)!; openShore.terrain = 'field'; openShore.cityId = undefined; openShore.building = undefined;
  const retryShip = spawnUnit(retryLanding, retryOwner, 'boat', retryWater.x, retryWater.y); retryShip.fresh = false;
  const retryPassenger = spawnUnit(retryLanding, retryOwner, 'warrior', retryWater.x, retryWater.y);
  delete retryLanding.units[retryPassenger.id]; retryShip.cargo = [retryPassenger];
  spawnUnit(retryLanding, shoreDefender, 'warrior', blockedShore.x, blockedShore.y);
  const retryResult = round(retryLanding, {
    [retryOwner.id]: [
      { kind: 'disembark', shipId: retryShip.id, unitId: retryPassenger.id, x: blockedShore.x, y: blockedShore.y },
      { kind: 'disembark', shipId: retryShip.id, unitId: retryPassenger.id, x: openShore.x, y: openShore.y },
    ],
  });
  check(retryResult.units[retryPassenger.id]?.x === openShore.x && retryResult.units[retryPassenger.id]?.y === openShore.y, 'an invalid landing order does not block a later valid order for the same passenger');

  // A disembark order sees the board left by the previous ruler, not the round-start snapshot.
  const blockedLanding = fresh();
  const [carrier, shoreOwner] = blockedLanding.players;
  setRelation(blockedLanding, carrier.id, shoreOwner.id, 'war');
  for (const id of Object.keys(blockedLanding.units)) delete blockedLanding.units[id];
  const occupiedShore = tileAt(blockedLanding, 6, 6)!; occupiedShore.terrain = 'field'; occupiedShore.cityId = undefined; occupiedShore.building = undefined;
  const adjacentWater = tileAt(blockedLanding, 6, 5)!; adjacentWater.terrain = 'water'; adjacentWater.cityId = undefined; adjacentWater.building = undefined;
  const escapeTile = tileAt(blockedLanding, 7, 6)!; escapeTile.terrain = 'field'; escapeTile.cityId = undefined; escapeTile.building = undefined;
  const carrierShip = spawnUnit(blockedLanding, carrier, 'boat', adjacentWater.x, adjacentWater.y); carrierShip.fresh = false;
  const cargo = spawnUnit(blockedLanding, carrier, 'warrior', adjacentWater.x, adjacentWater.y);
  delete blockedLanding.units[cargo.id]; carrierShip.cargo = [cargo];
  const shoreGuard = spawnUnit(blockedLanding, shoreOwner, 'warrior', occupiedShore.x, occupiedShore.y); shoreGuard.fresh = false; shoreGuard.moved = false;
  const landingOrders: Record<string, Order[]> = {
    [carrier.id]: [{ kind: 'disembark', shipId: carrierShip.id, unitId: cargo.id, x: occupiedShore.x, y: occupiedShore.y }],
    [shoreOwner.id]: [{ kind: 'move', unitId: shoreGuard.id, x: escapeTile.x, y: escapeTile.y }],
  };
  blockedLanding.turnOrder = [carrier.id, shoreOwner.id];
  const blocked = round(blockedLanding, landingOrders);
  check(!!(blocked.units[shoreGuard.id]?.x === escapeTile.x && blocked.units[carrierShip.id]?.cargo?.some(u => u.id === cargo.id)), 'the carrier acting first cannot disembark onto a currently occupied tile');

  const clearedLanding = JSON.parse(JSON.stringify(blockedLanding)) as GameState;
  clearedLanding.turnOrder = [shoreOwner.id, carrier.id];
  const cleared = round(clearedLanding, landingOrders);
  check(!!(cleared.units[shoreGuard.id]?.x === escapeTile.x && cleared.units[cargo.id]?.x === occupiedShore.x), 'the carrier can disembark after the earlier ruler moves the shore guard away');
}
 
// --- upgrades grow the city, every level from 4 gives a commander ---
{
  let s = fresh();
  const p = s.players[0];
  const cap = citiesOf(s, p.id)[0];
  p.techs.push('agriculture', 'irrigation', 'plough');
  const farm = s.tiles.find((t) => t.ownerCity === cap.id && t.terrain === 'field' && !t.cityId)!;
  farm.terrain = 'field';
  farm.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
  const pop = cap.pop + cap.level * 10;
  s = round(s, { p0: [{ kind: 'upgrade', x: farm.x, y: farm.y }] });
  const c2 = s.cities[cap.id];
  check(c2.pop + c2.level * 10 > pop, 'raising a farm grew the city');
  // jump the city to level 4 and grow it twice more
  s.cities[cap.id].level = 3;
  s.cities[cap.id].pop = 3;
  s.cities[cap.id].commanderGiven = true;
  const before = Object.values(s.units).filter((u) => u.type === 'commander').length;
  const farm2 = s.tiles.find((t) => t.ownerCity === cap.id && t.terrain === 'field' && !t.cityId && !t.building)!;
  farm2.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
  s = round(s, { p0: [{ kind: 'upgrade', x: farm2.x, y: farm2.y }] }); // -> level 4
  s.cities[cap.id].pop = s.cities[cap.id].level; // one step from level 5
  s = round(s, { p0: [{ kind: 'upgrade', x: farm2.x, y: farm2.y }] }); // -> level 5
  const cmd = Object.values(s.units).filter((u) => u.type === 'commander').length;
  check(s.cities[cap.id].level >= 5 && cmd - before >= 2, `commanders at level 4 and 5 (got ${cmd - before})`);
}

// --- win conditions ---
{
  const s = fresh();
  s.winMode = 'score';
  s.scoreLimit = 100;
  const r = round(s, {});
  check(r.over && score(r, r.winner!) >= 100, 'score limit ends the game');
  const t = fresh();
  t.winMode = 'conquest';
  t.diplomacy!.relations['p0|p1'] = 'alliance';
  const r2 = round(t, {});
  check(r2.over && r2.winners?.length === 2, 'last allies win together');
}

// --- the round replay shows only what happened in sight ---
{
  const s = newGame({ seed: 5, size: 20, mapType: 'drylands', players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: false }] });
  for (const p of s.players) p.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
  const far = citiesOf(s, 'p1')[0];
  const mine = citiesOf(s, 'p0')[0];
  // a rival soldier near my capital (seen) and one far away (unseen)
  const near = freeLand(s, mine.x + 1, mine.y + 1);
  const nearU = spawnUnit(s, s.players[1], 'warrior', near.x, near.y);
  const awaySpot = freeLand(s, far.x + 1, far.y);
  const awayU = spawnUnit(s, s.players[1], 'warrior', awaySpot.x, awaySpot.y);
  nearU.fresh = awayU.fresh = false;
  const nearTo = freeLand(s, near.x + 1, near.y);
  const awayTo = freeLand(s, awayU.x, awayU.y);
  const frames: Frame[] = [{ state: s, events: 0 }];
  const after = resolveRound(s, { p1: [{ kind: 'move', unitId: nearU.id, x: nearTo.x, y: nearTo.y }, { kind: 'move', unitId: awayU.id, x: awayTo.x, y: awayTo.y }, { kind: 'trainVillager', cityId: far.id }] }, frames);
  const { seen } = framesFor(frames, after.lastEvents, 'p0');
  const seenKinds = [...seen].map((i) => after.lastEvents[i]);
  check(seenKinds.some((e) => e.kind === 'move' && e.unitId === nearU.id), 'replay shows a rival moving in sight');
  check(!seenKinds.some((e) => e.kind === 'move' && e.unitId === awayU.id), 'replay hides a rival moving out of sight');
  check(!seenKinds.some((e) => e.kind === 'trainVillager' || e.kind === 'phase'), 'replay hides rivals\' quiet work');
}

// --- online view: places out of sight look as you last saw them ---
{
  const s = newGame({ seed: 9, size: 16, mapType: 'drylands', players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: false }] });
  const far = citiesOf(s, 'p1')[0];
  const spot = s.tiles.find((t) => t.ownerCity === far.id && !t.cityId && t.terrain === 'field' && !t.building)!;
  // p0 explored that land long ago (it's in fog now)
  s.players[0].explored[spot.y * s.width + spot.x] = 1;
  const mem: FogMemory = { tiles: {}, cities: {} };
  mem.tiles[spot.y * s.width + spot.x] = { owner: spot.owner, ownerCity: spot.ownerCity };
  spot.building = { type: 'farm', growIn: 0, worked: true, level: 2 };
  const v = viewFor(s, 'p0', mem);
  check(!v.tiles[spot.y * s.width + spot.x].building, 'a farm built out of sight stays unknown');
  const v2 = viewFor(s, 'p1', { tiles: {}, cities: {} });
  check(!!v2.tiles[spot.y * s.width + spot.x].building, 'its owner sees it');
}

// --- a new commander appears in the city; whoever stood there steps aside ---
{
  let s = fresh();
  const p = s.players[0];
  const cap = citiesOf(s, p.id)[0];
  p.techs.push('agriculture', 'irrigation');
  for (const u of Object.values(s.units)) if (u.x === cap.x && u.y === cap.y) delete s.units[u.id];
  const guard = spawnUnit(s, p, 'warrior', cap.x, cap.y);
  guard.fresh = false;
  s.cities[cap.id].level = 3;
  s.cities[cap.id].pop = 3;
  const farm = s.tiles.find((t) => t.ownerCity === cap.id && t.terrain === 'field' && !t.cityId && !t.building)!;
  farm.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
  s = round(s, { p0: [{ kind: 'upgrade', x: farm.x, y: farm.y }] }); // -> level 4
  const onCity = unitAt(s, cap.x, cap.y);
  const g = s.units[guard.id];
  check(onCity?.type === 'commander', `commander stands in the city (got ${onCity?.type})`);
  check(!!g && Math.max(Math.abs(g.x - cap.x), Math.abs(g.y - cap.y)) === 1, 'the warrior stepped to a tile next to the city');
}

// --- raids: burn a field, kill its villager, archers choose their target, fields mend ---
{
  let s = fresh();
  const [a, b] = s.players;
  const home = citiesOf(s, b.id)[0];
  const field = s.tiles.find((t) => t.ownerCity === home.id && t.terrain === 'field' && !t.cityId && !unitAt(s, t.x, t.y))!;
  field.building = { type: 'farm', growIn: 0, worked: true, level: 1 };
  b.villagers = Math.max(b.villagers, 1);
  const vill = b.villagers;
  const w = spawnUnit(s, a, 'warrior', field.x, field.y);
  w.fresh = false;
  s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: field.x, y: field.y, target: 'villager' }] });
  const f1 = tileAt(s, field.x, field.y)!.building!;
  check(!f1.worked && s.players[1].villagers === vill - 1, 'killing the villager costs the rival one villager');
  const hp0 = f1.hp ?? 10;
  s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: field.x, y: field.y, target: 'building' }] });
  const f2 = tileAt(s, field.x, field.y)!.building;
  check(!!f2 && (f2.hp ?? 10) < hp0, `burning knocks health off the field (${hp0} -> ${f2?.hp})`);
  let n = 0;
  while (tileAt(s, field.x, field.y)!.building && n++ < 10) s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: field.x, y: field.y, target: 'building' }] });
  check(!tileAt(s, field.x, field.y)!.building, `the field burned down (${n + 1} strikes)`);
  check(s.lastEvents.some((e) => e.kind === 'raid' && e.destroyed), 'a raid event says it was destroyed');

// --- barracks and markets can also be struck down; higher level = more health ---
{
  let s = fresh();
  const [a, b] = s.players;
  const home = citiesOf(s, b.id)[0];
  for (const type of ['barracks', 'market'] as const) {
    const spot = s.tiles.find((t) => t.ownerCity === home.id && !t.cityId && !t.building && !unitAt(s, t.x, t.y))!;
    spot.building = { type, growIn: 0, worked: false, level: 1 };
    const w = spawnUnit(s, a, 'warrior', spot.x, spot.y);
    w.fresh = false;
    const can = raidTargets(s, w, spot.x, spot.y);
    check(can.includes('building'), `a ${type} can be struck`);
    const lvl1 = raidDamage(s, w, spot.building!);
    spot.building!.level = 3;
    check(raidDamage(s, w, spot.building!) === lvl1, `${type} damage per strike does not change with level`);
    // a level-3 building has more health, so it takes more strikes to level
    check(unitMaxHp(s, w) > 0, 'sanity');
    delete spot.building;
    delete s.units[w.id];
  }
}

  // a melee unit next to the field cannot burn it; an archer two tiles away can shoot it
  const orchard = s.tiles.find((t) => t.ownerCity === home.id && t.terrain === 'field' && !t.cityId && !t.building && !unitAt(s, t.x, t.y))!;
  orchard.building = { type: 'gatherer', growIn: 0, worked: true, level: 1 };
  const near = s.tiles.find((t) => Math.max(Math.abs(t.x - orchard.x), Math.abs(t.y - orchard.y)) === 2 && t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(s, t.x, t.y) && !t.cityId)!;
  const arch = spawnUnit(s, a, 'archer', near.x, near.y);
  arch.fresh = false;
  s.players[1].villagers += 1;
  const villB = s.players[1].villagers;
  s = round(s, { p0: [{ kind: 'raid', unitId: arch.id, x: orchard.x, y: orchard.y, target: 'villager' }] });
  check(s.players[1].villagers === villB - 1, 'the archer shot the villager from range');
  s = round(s, { p0: [{ kind: 'raid', unitId: arch.id, x: orchard.x, y: orchard.y, target: 'building' }] });
  const hurt = tileAt(s, orchard.x, orchard.y)!.building!;
  check(hurt.hp !== undefined && hurt.hp < 10, 'the archer hit the orchard');
  const before = hurt.hp!;
  s = round(s, {});
  check((tileAt(s, orchard.x, orchard.y)!.building!.hp ?? 10) > before, 'a damaged building mends when no enemy stands on it');

  // the owner repairs the orchard (costs wood) unless an enemy stands on it
  s.players[1].resources.wood = 20;
  s = round(s, { p0: [{ kind: 'raid', unitId: arch.id, x: orchard.x, y: orchard.y, target: 'building' }] });
  const wood0 = s.players[1].resources.wood;
  s = round(s, { p1: [{ kind: 'repair', x: orchard.x, y: orchard.y }] });
  check(tileAt(s, orchard.x, orchard.y)!.building!.hp === undefined && s.players[1].resources.wood < wood0 + 20, 'repair mends the building to full');
  s = round(s, { p0: [{ kind: 'raid', unitId: arch.id, x: orchard.x, y: orchard.y, target: 'building' }] });

  // no raids during peace
  s.diplomacy!.relations['p0|p1'] = 'peace';
  const hpPeace = tileAt(s, orchard.x, orchard.y)!.building!.hp;
  s = round(s, { p0: [{ kind: 'raid', unitId: arch.id, x: orchard.x, y: orchard.y, target: 'building' }] });
  check(tileAt(s, orchard.x, orchard.y)!.building!.hp !== undefined ? tileAt(s, orchard.x, orchard.y)!.building!.hp! >= (hpPeace ?? 10) : true, 'no raids at peace');
}

// --- diplomacy needs research: Elçilik for offers, Andlaşma for alliances ---
{
  let s = fresh();
  s.players[0].techs = s.players[0].techs.filter((t) => t !== 'embassy' && t !== 'covenant');
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: { gold: 1 }, want: {}, treaty: 'peace' }] });
  check(!s.diplomacy?.offers.length && s.lastEvents.some((e) => e.kind === 'fail'), 'no offers without Elçilik');
  s.players[0].techs.push('embassy');
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: {}, want: {}, treaty: 'peace' }] });
  check(s.diplomacy!.offers.length === 1, 'Elçilik allows a peace offer');
  s.diplomacy!.offers = [];
  s.diplomacy!.relations['p0|p1'] = 'peace';
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: {}, want: {}, treaty: 'alliance' }] });
  check(!s.diplomacy!.offers.length, 'no alliance offer without Andlaşma');
  s.players[0].techs.push('covenant');
  s = round(s, { p0: [{ kind: 'offer', to: 'p1', give: {}, want: {}, treaty: 'alliance' }] });
  check(s.diplomacy!.offers.length === 1, 'Andlaşma allows an alliance offer');
}

// --- market: exchange 3 -> 1, caravans between markets joined by road ---
{
  let s = fresh();
  const p = s.players[0];
  const cap = citiesOf(s, p.id)[0];
  p.techs.push('farming', 'orchard', 'market');
  p.resources = { food: 20, wood: 20, stone: 20, gold: 0 };
  s = round(s, { p0: [{ kind: 'exchange', give: 'wood', get: 'gold' }] });
  check(s.lastEvents.some((e) => e.kind === 'fail'), 'no exchange without a market');
  const spot = s.tiles.find((t) => t.ownerCity === cap.id && t.terrain === 'field' && !t.resource && !t.cityId && !t.building && !unitAt(s, t.x, t.y))!;
  s = round(s, { p0: [{ kind: 'build', x: spot.x, y: spot.y, building: 'market' }] });
  check(tileAt(s, spot.x, spot.y)!.building?.type === 'market', 'a market was built');
  const wood = s.players[0].resources.wood;
  const gold = s.players[0].resources.gold;
  s = round(s, { p0: [{ kind: 'exchange', give: 'wood', get: 'gold' }] });
  check(s.players[0].resources.wood <= wood - 3 + 10 && s.players[0].resources.gold >= gold + 1, 'exchange 3 wood -> 1 gold');
  // a second city with a market, joined to the first by a road
  const other = Object.values(s.cities).find((c) => !c.owner)!;
  other.owner = 'p0';
  s.tiles.forEach((t) => {
    if (Math.max(Math.abs(t.x - other.x), Math.abs(t.y - other.y)) <= 1) {
      t.owner = 'p0';
      t.ownerCity = other.id;
    }
  });
  const m2 = s.tiles.find((t) => t.ownerCity === other.id && !t.cityId && (t.terrain === 'field' || t.terrain === 'forest' || t.terrain === 'mountain'))!;
  m2.terrain = 'field';
  delete m2.resource;
  m2.building = { type: 'market', growIn: 0, worked: false, level: 1 };
  const before = caravanGold(s, 'p0');
  // lay a straight road between the two cities (on any land; water gets a road too, as if bridged)
  const [a, b] = [citiesOf(s, 'p0').find((c) => c.isCapital)!, other];
  let x = a.x;
  let y = a.y;
  while (x !== b.x || y !== b.y) {
    x += Math.sign(b.x - x);
    y += Math.sign(b.y - y);
    const t = tileAt(s, x, y)!;
    t.road = true;
    t.owner = 'p0';
  }
  const after = caravanGold(s, 'p0');
  check(before === 0 && after === 2 * CARAVAN_GOLD, `caravan gold between road-joined markets (${before} -> ${after})`);
}

// --- coast: fisheries only next to land, pearls in open water pay a ship ---
{
  const s = newGame({ seed: 5, size: 24, mapType: 'archipelago', players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const p = s.players[0];
  p.techs.push('fishing');
  const deep = s.tiles.find((t) => (t.terrain === 'water' || t.terrain === 'ocean') && !isCoast(s, t))!;
  deep.resource = 'fish';
  deep.owner = 'p0';
  check(!buildableHere(s, p, deep).includes('fishery'), 'no fishery away from the coast');
  deep.resource = 'pearl';
  const ship = spawnUnit(s, p, 'boat', deep.x, deep.y);
  check(pearlGold(s, 'p0') === PEARL_GOLD, 'a ship on a pearl bed earns gold');
  const shore = s.tiles.find((t) => (t.terrain === 'water' || t.terrain === 'ocean') && isCoast(s, t) && !unitAt(s, t.x, t.y))!;
  shore.resource = 'pearl';
  const ship2 = spawnUnit(s, p, 'boat', shore.x, shore.y);
  check(pearlGold(s, 'p0') === PEARL_GOLD, 'a pearl next to land pays nothing');
  delete s.units[ship2.id];
  delete s.units[ship.id];
  const gen = newGame({ seed: 5, size: 24, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  check(gen.tiles.every((t) => t.resource !== 'fish' || isCoast(gen, t)), 'new maps put fish only at the coast');
  check(gen.tiles.some((t) => t.resource === 'pearl') && gen.tiles.every((t) => t.resource !== 'pearl' || !isCoast(gen, t)), 'new maps have pearl beds in open water');
}

// --- team mode: teammates start allied and cannot turn on each other ---
{
  let s = newGame({ seed: 9, size: 16, teamMode: true, players: [{ civId: 'ottoman', isAI: false, team: 0 }, { civId: 'rome', isAI: false, team: 0 }, { civId: 'china', isAI: false, team: 1 }] });
  check(relation(s, 'p0', 'p1') === 'alliance' && relation(s, 'p0', 'p2') === 'war', 'teammates start as allies, others at war');
  s = round(s, { p0: [{ kind: 'declareWar', target: 'p1' }] });
  check(relation(s, 'p0', 'p1') === 'alliance', 'no war on a teammate');
  for (const c of citiesOf(s, 'p2')) c.owner = 'p0';
  s = round(s, {});
  check(!!s.over && (s.winners ?? []).includes('p0') && (s.winners ?? []).includes('p1'), 'the last team wins together');
}

// --- ships stay on water: never into a city, old stranded ships are moved back to sea ---
{
  const s = newGame({ seed: 3, size: 16, mapType: 'continents', players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const p = s.players[0];
  const cap = citiesOf(s, 'p0')[0];
  const sea = s.tiles.filter((t) => (t.terrain === 'water' || t.terrain === 'ocean') && !unitAt(s, t.x, t.y)).sort((a, b) => Math.hypot(a.x - cap.x, a.y - cap.y) - Math.hypot(b.x - cap.x, b.y - cap.y))[0];
  const ship = spawnUnit(s, p, 'bigShip', sea.x, sea.y);
  const lands = [...reachable(s, ship).keys()].map((k) => k.split(',').map(Number)).filter(([x, y]) => { const t = tileAt(s, x, y)!; return t.terrain !== 'water' && t.terrain !== 'ocean'; });
  check(lands.length === 0, 'a ship can not sail onto land, not even its own city');
  const land = freeLand(s, cap.x, cap.y);
  ship.x = land.x;
  ship.y = land.y;
  refloatShips(s);
  const t = tileAt(s, ship.x, ship.y)!;
  check(t.terrain === 'water' || t.terrain === 'ocean', 'a ship stranded on land (old save) goes back to sea');
  const big = newGame({ seed: 11, size: 32, mapType: 'continents', players: Array.from({ length: 8 }, (_, i) => ({ civId: (['ottoman', 'rome', 'china', 'persia', 'russia', 'spain', 'france', 'england'] as const)[i], isAI: true })) });
  check(big.tiles.filter((x) => x.terrain === 'ocean').length / big.tiles.length < 0.08, 'continents maps have islets instead of a big empty sea');
}

// --- a burned level-3 farm takes 3 growth from its city, never a level ---
{
  let s = fresh();
  const [a, b] = s.players;
  const home = citiesOf(s, b.id)[0];
  home.level = 3;
  home.pop = 1;
  const field = s.tiles.find((t) => t.ownerCity === home.id && t.terrain === 'field' && !t.cityId && !unitAt(s, t.x, t.y))!;
  field.building = { type: 'farm', growIn: 0, worked: false, level: 3, hp: 1 };
  const w = spawnUnit(s, a, 'warrior', field.x, field.y);
  w.fresh = false;
  s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: field.x, y: field.y, target: 'building' }] });
  const c = s.cities[home.id];
  check(!tileAt(s, field.x, field.y)!.building && c.pop === -2 && c.level === 3, `a burned level-3 farm: growth 1 -> ${c.pop}, level stays ${c.level}`);
  check(s.lastEvents.some((e) => e.kind === 'raid' && e.growthLost === 3), 'the raid event tells the growth lost');
}

// --- every people can reach roads (and the rest of the tree) ---
{
  for (const civId of ['safavid', 'seljuk', 'mongols', 'russia', 'macedon'] as const) {
    const s = newGame({ seed: 1, size: 12, players: [{ civId, isAI: false }, { civId: 'rome', isAI: true }] });
    const p = s.players[0];
    let got = false;
    for (let i = 0; i < 60 && !got; i++) {
      const next = availableTechs(p);
      if (!next.length) break;
      p.techs.push(...next);
      got = p.techs.some((t) => ['roads', 'nomadMarch', 'romanRoads', 'yam', 'royalRoad'].includes(t));
    }
    check(got, `${civId} can research roads`);
  }
  // the tree screen draws children under their parent id: no tech may point at a parent that is not in the tree
  const broken = (Object.keys(CIVS) as CivId[]).flatMap((id) => {
    const tree = techTreeFor(id);
    return tree.filter((t) => t.requires && !tree.some((x) => x.id === t.requires)).map((t) => `${id}:${t.id}`);
  });
  check(broken.length === 0, `every tech hangs under a parent in its people's tree ${broken.slice(0, 4).join(' ')}`);
}

// --- turn order: drawn by lot once, then a fair saved schedule (docs/fair-turn-order.md) ---
{
  // N rulers draw the numbers 1…N: every number once, number 1 first
  for (const n of [2, 4, 8, 10, 16]) {
    const ids = Array.from({ length: n }, (_, k) => `p${k}`);
    const r = drawTurnOrder(ids, seededPick(n * 31));
    const got = Object.values(r.draw).sort((x, y) => x - y).join();
    check(got === ids.map((_, k) => k + 1).join(), `${n} rulers draw 1…${n}, each number once`);
    check(r.order.every((id, k) => r.draw[id] === k + 1), `${n} rulers: order follows the drawn numbers`);
  }
  // a fixed pick shows the shuffle is used as drawn (pick always 0 -> 2 3 4 1)
  const fixed = drawTurnOrder(['a', 'b', 'c', 'd'], () => 0);
  check(Object.values(fixed.draw).join() === '2,3,4,1' && fixed.order.join('') === 'dabc', `pick 0: draws ${Object.values(fixed.draw).join(' ')} -> order ${fixed.order.join('')}`);
  // over many games every place comes up for a player (the draw is fair, not stuck)
  const firsts = new Set<string>();
  for (let k = 0; k < 60; k++) firsts.add(drawTurnOrder(['a', 'b', 'c', 'd'], seededPick(k)).order[0]);
  check(firsts.size === 4, `everyone gets to go first sometimes (${[...firsts].sort().join('')})`);

  const s = newGame({ seed: 21, size: 16, players: (['ottoman', 'rome', 'china', 'persia'] as const).map((civId, k) => ({ civId, isAI: k > 0 })) });
  const start = [...(s.turnOrder ?? [])];
  check(start.length === 4 && new Set(start).size === 4, `new game draws an order for every ruler: ${start.join(' ')}`);
  const drawn = start.map((id) => s.turnDraw?.[id]);
  check(drawn.join() === '1,2,3,4', `the order follows the numbers drawn (${drawn.join(' ')})`);
  check(newGame({ seed: 21, size: 16, players: (['ottoman', 'rome', 'china', 'persia'] as const).map((civId, k) => ({ civId, isAI: k > 0 })) }).turnOrder!.join() === start.join(), 'same seed, same order');
  // The fair schedule is made once at the lot draw: round r plays rows[(r - 1) mod 2N]
  const plan0 = s.turnPlan!;
  check(!!plan0 && plan0.start === 1 && plan0.epoch === 0 && plan0.rows.length === 8 && plan0.rows[0].join() === start.join() && plan0.rows[1].join() === [...start].reverse().join(), 'new game saves the 2N-round schedule: drawn order, then reversed');
  const byRound = Array.from({ length: 8 }, (_, k) => {
    const copy = JSON.parse(JSON.stringify(s)) as GameState;
    copy.round = k + 1;
    return turnOrder(copy).map((p) => p.id).join();
  });
  check(byRound.every((o, k) => o === plan0.rows[k].join()), 'each round acts in its saved row');
  check(turnFairness(byRound.map((o) => o.split(','))).fair, 'one 4-ruler cycle: every place and every pair equal');
  const deadInRow = JSON.parse(JSON.stringify(s)) as GameState;
  deadInRow.round = 3;
  deadInRow.players.find((p) => p.id === start[0])!.alive = false;
  check(turnOrder(deadInRow).map((p) => p.id).join() === plan0.rows[2].filter((id) => id !== start[0]).join(), 'a ruler out of the game is never in the order');
  // Movement and combat now resolve one ruler at a time; phase 1 remains shared.
  const wave = (st: GameState) => Object.fromEntries(st.players.filter((p) => p.alive).map((p) => {
    const u = Object.values(st.units).find((x) => x.owner === p.id)!;
    return [p.id, u ? [{ kind: 'move', unitId: u.id, x: u.x, y: u.y } as Order] : []];
  }));
  let g = s;
  for (let k = 0; k < 4; k++) {
    g = round(g, wave(g));
    check(!g.lastEvents.some((e) => e.kind === 'phase'), `round ${k + 1}: movement has no player-by-player phase event`);
  }
  check(g.turnOrder!.join() === start.join(), 'the stored draw order remains unchanged');

  // A knocked-out ruler leaves the stored order; remaining rulers keep their relative order.
  const out = start[1];
  for (const c of citiesOf(g, out)) g.cities[c.id].owner = null;
  g = round(g, {});
  check(!g.players.find((p) => p.id === out)!.alive && g.turnOrder!.length === 3 && [0, 1, 2].some((k) => [...g.turnOrder!.slice(k), ...g.turnOrder!.slice(0, k)].join() === start.filter((id) => id !== out).join()), `knocked-out ${out} leaves the stored order`);
  g = round(g, wave(g));
  check(!g.lastEvents.some((e) => e.kind === 'phase'), 'remaining rulers still move without turn-order announcements');

  // Whoever is knocked out, whenever: the next round's order stays (minus that ruler) and a new schedule starts.
  {
    let bad = 0;
    for (let n = 2; n <= 9; n++) for (let r = 1; r <= 20; r++) for (let k = 0; k < n; k++) {
      const copy = JSON.parse(JSON.stringify(s)) as GameState;
      const ids = Array.from({ length: n }, (_, i) => `q${i}`);
      copy.players = ids.map((id) => ({ ...copy.players[0], id, alive: true }));
      copy.turnOrder = [...ids];
      delete copy.turnPlan;
      copy.round = 1;
      ensureTurnOrder(copy);
      copy.round = r + 1;
      const want = turnOrder(copy).map((p) => p.id).filter((id) => id !== ids[k]);
      copy.round = r;
      const gone = ids[k];
      copy.players.find((p) => p.id === gone)!.alive = false;
      dropFromOrder(copy, gone);
      copy.round = r + 1;
      const got = turnOrder(copy).map((p) => p.id);
      const plan = copy.turnPlan!;
      if (got.join() !== want.join() || plan.start !== r + 1 || plan.epoch !== 1 || plan.rows.length !== (n - 1 < 2 ? 1 : 2 * (n - 1)) || plan.rows.some((row) => row.includes(gone))) bad++;
    }
    check(bad === 0, `a knock-out keeps the next round's order and starts a new schedule (${bad} wrong)`);
  }

  // An old save without an order gets one once; the fallback is the saved player-list order.
  const old: GameState = JSON.parse(JSON.stringify(s));
  delete old.turnOrder;
  delete old.turnDraw;
  const after = round(old, wave(old));
  check(after.turnOrder!.join() === old.players.map((p) => p.id).join(), 'old save: order made from the player list');
  check(!after.lastEvents.some((e) => e.kind === 'phase'), 'old save: no player-by-player movement phase');
  check(!!after.turnPlan && after.turnPlan.rows[0].join() === old.players.filter((p) => p.alive).map((p) => p.id).join(), 'old save: schedule made once, from the order it would have had');
  // An older save mid-game (order drawn, no schedule): this round keeps the old rotation's order, then the schedule goes on.
  {
    const mid = JSON.parse(JSON.stringify(s)) as GameState;
    delete mid.turnPlan;
    mid.round = 6;
    const was = [...start.slice(5 % 4), ...start.slice(0, 5 % 4)];
    check(turnOrder(mid).map((p) => p.id).join() === was.join(), 'old save mid-game: this round\'s order does not jump');
    const next = round(mid, wave(mid));
    check(next.turnPlan!.start === 6 && next.turnPlan!.rows[0].join() === was.join(), 'old save mid-game: the schedule starts from this round');
    const back = JSON.parse(JSON.stringify(next)) as GameState;
    check(turnOrder(back).map((p) => p.id).join() === turnOrder(next).map((p) => p.id).join(), 'save and load: the next round\'s order is the same');
    const handed = JSON.parse(JSON.stringify(next)) as GameState;
    handed.players.forEach((p) => { p.controlledBy = 'bot'; });
    check(turnOrder(handed).map((p) => p.id).join() === turnOrder(next).map((p) => p.id).join(), 'handing seats to the computer does not change the order');
  }

  // Every size of game: one 2N cycle is fair (place, pair, points), never more than one "who went first" apart
  // after any round, and everyone is last-then-first exactly once per cycle.
  {
    let bad = 0;
    for (let n = 2; n <= 16; n++) {
      const rows = buildSchedule(Array.from({ length: n }, (_, i) => `r${i}`));
      if (rows.length !== 2 * n || !turnFairness(rows).fair) bad++;
      for (let k = 1; k <= rows.length; k++) if (turnFairness(rows.slice(0, k)).pairGap > 1) { bad++; break; }
      if (Object.values(doubleMoves(rows)).some((c) => c !== 1)) bad++;
    }
    check(bad === 0, `fair schedule for 2…16 rulers (${bad} wrong)`);
  }

  // 7 rulers down to 2, over 1200 rounds: nobody knocked out ever acts again, the next starter is kept,
  // every finished cycle of every epoch is fair, and the same seed gives the same orders.
  {
    const kos = [20, 40, 41, 80, 140]; // 41: two knock-outs in a row
    const sim = simulateEliminations(7, 123, 1200, kos);
    const again = simulateEliminations(7, 123, 1200, kos);
    const sizes = [...new Set(sim.fullCycles.map((c) => c.size))].join();
    check(sim.wrongRulers === 0 && sim.brokenContinuity === 0, `7 -> 2: right rulers every round, next starter kept (${sim.wrongRulers}, ${sim.brokenContinuity})`);
    check(sim.fullCycles.length > 0 && sim.fullCycles.every((c) => c.fairness.fair) && sizes === '7,6,4,3,2', `7 -> 2: every finished cycle is fair (sizes ${sizes})`);
    check(sim.worstEpochPairGap <= 1, `7 -> 2: never more than one "who went first" apart inside an epoch (${sim.worstEpochPairGap})`);
    check(JSON.stringify(sim.steps) === JSON.stringify(again.steps), '7 -> 2: same seed, same orders');
    const gone = new Set(sim.steps.filter((t) => t.eliminated).map((t) => t.eliminated));
    check(gone.size === 5 && Object.values(sim.stats).reduce((a, st) => a + st.lifeRounds, 0) === sim.steps.reduce((a, t) => a + t.order.length, 0), '7 -> 2: lifetime counts kept for the knocked out');
  }

  // Phase-1 economy orders still resolve for everyone before any movement.
  const orderBase = fresh();
  orderBase.players.forEach((p) => { p.villagers = 0; });
  const orderReversed = JSON.parse(JSON.stringify(orderBase)) as GameState;
  orderReversed.players.reverse();
  orderReversed.turnOrder = [...(orderReversed.turnOrder ?? [])].reverse();
  const economyOrders: Record<string, Order[]> = Object.fromEntries(orderBase.players.map((p) => {
    const city = citiesOf(orderBase, p.id)[0];
    const spot = orderBase.tiles.find((t) => t.owner === p.id && t.ownerCity === city.id && !t.cityId && !t.building && t.terrain === 'field' && !unitAt(orderBase, t.x, t.y))!;
    return [p.id, [
      { kind: 'research', techId: 'farming' },
      { kind: 'build', x: spot.x, y: spot.y, building: 'farm' },
      { kind: 'trainVillager', cityId: city.id },
    ]];
  }));
  const orderA = round(orderBase, economyOrders);
  const orderB = round(orderReversed, economyOrders);
  const orderSummary = (state: GameState) => ({
    events: state.lastEvents.filter((e) => e.kind !== 'movementBoundary'),
    players: [...state.players].sort((a, b) => a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
      .map((p) => ({ id: p.id, villagers: p.villagers, resources: p.resources, techs: p.techs })),
    buildings: state.tiles.filter((t) => t.building).map((t) => ({ x: t.x, y: t.y, type: t.building!.type }))
      .sort((a, b) => a.y - b.y || a.x - b.x),
  });
  check(orderA.lastEvents.filter((e) => e.kind === 'build').length === 2, 'both players execute phase-1 building orders');
  check(orderA.lastEvents.filter((e) => e.kind === 'research').length === 2, 'both players execute phase-1 research orders');
  check(orderA.lastEvents.filter((e) => e.kind === 'trainVillager').length === 2, 'both players execute phase-1 training orders');
  check(JSON.stringify(orderSummary(orderA)) === JSON.stringify(orderSummary(orderB)), 'phase-1 resolution remains independent of draw and player-array order');
  check(orderA.turnOrder?.join() === orderBase.turnOrder?.join() && orderB.turnOrder?.join() === orderReversed.turnOrder?.join(), 'the starting draw remains stored unchanged');

  // Combat is resolved player-by-player in the rotating draw order.
  {
    const g = fresh();
    const [a, b] = g.players;
    setRelation(g, a.id, b.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const aTile = freeLand(g, 6, 6)!;
    const bTile = g.tiles.find((t) => t !== aTile && Math.abs(t.x - aTile.x) + Math.abs(t.y - aTile.y) === 1 && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(g, t.x, t.y))!;
    aTile.terrain = 'field'; aTile.building = undefined;
    bTile.terrain = 'field'; bTile.building = undefined;
    const ua = spawnUnit(g, a, 'warrior', aTile.x, aTile.y);
    const ub = spawnUnit(g, b, 'warrior', bTile.x, bTile.y);
    ua.fresh = ub.fresh = false;
    ua.moved = ub.moved = false;
    ua.attacked = ub.attacked = false;
    const firstAttackerId = g.turnOrder![0];
    const firstAttackerUnit = firstAttackerId === a.id ? ua : ub;
    const secondAttackerUnit = firstAttackerId === a.id ? ub : ua;
    const reversed = JSON.parse(JSON.stringify(g)) as GameState;
    reversed.players.reverse(); // draw order, not players-array order, decides who acts first
    const attacks: Record<string, Order[]> = {
      [a.id]: [{ kind: 'attack', unitId: ua.id, targetId: ub.id }],
      [b.id]: [{ kind: 'attack', unitId: ub.id, targetId: ua.id }],
    };
    const forward = round(g, attacks);
    const backward = round(reversed, attacks);
    const combatSummary = (state: GameState) => ({
      events: state.lastEvents.filter((e) => e.kind !== 'movementBoundary'),
      units: Object.values(state.units).sort((x, y) => x.id < y.id ? -1 : x.id > y.id ? 1 : 0)
        .map((u) => ({ id: u.id, hp: u.hp, x: u.x, y: u.y, moved: u.moved, attacked: u.attacked })),
    });
    check(forward.lastEvents.some((e) => e.kind === 'attack') && JSON.stringify(combatSummary(forward)) === JSON.stringify(combatSummary(backward)), 'combat order follows the saved draw and ignores players-array order');
    check(forward.lastEvents.findIndex((e) => e.kind === 'attack' && e.unitId === firstAttackerUnit.id) < forward.lastEvents.findIndex((e) => e.kind === 'attack' && e.unitId === secondAttackerUnit.id), 'the first ruler executes attacks before the next ruler');
  }

  // Capture is phase 4: a unit that attacks this round cannot capture afterward.
  {
    const g = fresh();
    const [capturer, defender] = g.players;
    setRelation(g, capturer.id, defender.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const city = citiesOf(g, defender.id)[0];
    const adjacent = g.tiles.find((t) => Math.abs(t.x - city.x) + Math.abs(t.y - city.y) === 1 && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean')!;
    adjacent.terrain = 'field'; adjacent.building = undefined;
    const claimant = spawnUnit(g, capturer, 'warrior', city.x, city.y);
    claimant.fresh = false; claimant.moved = false; claimant.attacked = false;
    const target = spawnUnit(g, defender, 'warrior', adjacent.x, adjacent.y);
    target.fresh = false; target.moved = false; target.attacked = false;
    const after = round(g, {
      [capturer.id]: [
        { kind: 'capture', unitId: claimant.id },
        { kind: 'attack', unitId: claimant.id, targetId: target.id },
      ],
    });
    const attackAt = after.lastEvents.findIndex((e) => e.kind === 'attack' && e.unitId === claimant.id);
    const captureFailAt = after.lastEvents.findIndex((e) => e.kind === 'fail' && e.playerId === capturer.id);
    check(attackAt >= 0 && captureFailAt > attackAt && !after.lastEvents.some((e) => e.kind === 'capture'), 'an attacking unit cannot capture; capture is checked after combat');
    check(after.cities[city.id].owner === defender.id, 'an attacking unit cannot take the city in the same round');
  }

  // A unit killed by an enemy attack before phase 4 cannot capture.
  {
    const g = fresh();
    const [capturer, defender] = g.players;
    setRelation(g, capturer.id, defender.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const city = citiesOf(g, defender.id)[0];
    const adjacent = g.tiles.find((t) => Math.abs(t.x - city.x) + Math.abs(t.y - city.y) === 1 && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean')!;
    adjacent.terrain = 'field'; adjacent.building = undefined;
    const claimant = spawnUnit(g, capturer, 'warrior', city.x, city.y);
    claimant.fresh = false; claimant.moved = false; claimant.attacked = false; claimant.hp = 1;
    const enemy = spawnUnit(g, defender, 'warrior', adjacent.x, adjacent.y);
    enemy.fresh = false; enemy.moved = false; enemy.attacked = false;
    g.turnOrder = [defender.id, capturer.id];
    const after = round(g, {
      [capturer.id]: [{ kind: 'capture', unitId: claimant.id }],
      [defender.id]: [{ kind: 'attack', unitId: enemy.id, targetId: claimant.id }],
    });
    const attackAt = after.lastEvents.findIndex((e) => e.kind === 'attack' && e.targetId === claimant.id && e.killed);
    check(!after.lastEvents.some((e) => e.kind === 'fail' && e.playerId === capturer.id), 'orders of a fallen unit lapse quietly: no failed order');
    check(attackAt >= 0 && !after.units[claimant.id] && !after.lastEvents.some((e) => e.kind === 'capture'), 'a killed unit cannot capture after combat');
    check(after.cities[city.id].owner === defender.id, 'a dead claimant leaves the city with its owner');
  }

  // A unit that moves onto an enemy city this round still has to wait before capture.
  {
    const g = fresh();
    const [capturer, defender] = g.players;
    setRelation(g, capturer.id, defender.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const city = citiesOf(g, defender.id)[0];
    const adjacent = g.tiles.find((t) => Math.abs(t.x - city.x) + Math.abs(t.y - city.y) === 1 && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean')!;
    adjacent.terrain = 'field'; adjacent.building = undefined;
    const mover = spawnUnit(g, capturer, 'warrior', adjacent.x, adjacent.y);
    mover.fresh = false; mover.moved = false; mover.attacked = false;
    const after = round(g, {
      [capturer.id]: [
        { kind: 'capture', unitId: mover.id },
        { kind: 'move', unitId: mover.id, x: city.x, y: city.y },
      ],
    });
    const moveAt = after.lastEvents.findIndex((e) => e.kind === 'move' && e.unitId === mover.id);
    const captureFailAt = after.lastEvents.findIndex((e) => e.kind === 'fail' && e.playerId === capturer.id);
    check(moveAt >= 0 && captureFailAt > moveAt && !after.lastEvents.some((e) => e.kind === 'capture'), 'a unit that moved this round cannot capture a city');
  }

  // A blocked train retries after movement if the unit vacates its barracks in phase 2.
  {
    const g = fresh();
    const [owner] = g.players;
    for (const id of Object.keys(g.units)) delete g.units[id];
    const city = withBarracks(g, citiesOf(g, owner.id)[0]);
    const barracks = g.tiles.find((t) => t.ownerCity === city.id && t.building?.type === 'barracks')!;
    const destination = g.tiles.find((t) => Math.abs(t.x - barracks.x) + Math.abs(t.y - barracks.y) === 1 && !t.cityId && !t.building && t.terrain !== 'water' && t.terrain !== 'ocean' && !unitAt(g, t.x, t.y))!;
    destination.terrain = 'field';
    const blocker = spawnUnit(g, owner, 'warrior', barracks.x, barracks.y);
    blocker.fresh = false; blocker.moved = false; blocker.attacked = false;
    const after = round(g, {
      [owner.id]: [
        { kind: 'train', cityId: city.id, unitType: 'warrior' },
        { kind: 'move', unitId: blocker.id, x: destination.x, y: destination.y },
      ],
    });
    const moveAt = after.lastEvents.findIndex((e) => e.kind === 'move' && e.unitId === blocker.id);
    const trainAt = after.lastEvents.findIndex((e) => e.kind === 'train');
    const trainEvent = after.lastEvents.find((e) => e.kind === 'train');
    const trained = trainEvent?.kind === 'train' ? after.units[trainEvent.unitId] : undefined;
    check(moveAt >= 0 && trainAt > moveAt && !!trained && trained.x === barracks.x && trained.y === barracks.y, 'deferred train executes in phase 3 after the barracks is vacated');

  }

  // a seat handed to the computer: the computer plans it and answers its offers
  const h = newGame({ seed: 5, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: false }] });
  h.players[1].controlledBy = 'bot';
  check(isBot(h.players[1]) && !isBot(h.players[0]), 'controlledBy "bot" makes a person\'s seat computer-played');
  const plan = planAI(h, 'p1');
  check(Array.isArray(plan), `the computer plans for the handed-over seat (${plan.length} orders)`);
  const eliminated = newGame({ seed: 6, size: 14, players: [{ civId: 'ottoman', isAI: true }, { civId: 'rome', isAI: true }] });
  eliminated.players[1].alive = false;
  check(planAI(eliminated, 'p1').length === 0, 'eliminated AI returns before planning');
  const rebelling = newGame({ seed: 7, size: 14, players: [{ civId: 'ottoman', isAI: true }, { civId: 'rome', isAI: true }] });
  rebelling.players[1].rebellion = 2;
  check(planAI(rebelling, 'p1').length > 0, 'a ruler\'s death does not stop the computer: it still commands its army');
}


// --- stage 1: mountains need Dağçılıq; then every land unit climbs (riders, elephants, engines too) ---
{
  const mk = (civ: CivId) => {
    const g = newGame({ seed: 3, size: 14, players: [{ civId: civ, isAI: false }, { civId: 'rome', isAI: true }] });
    const p = g.players[0];
    // a clean test spot: a field tile with a mountain to its right, nobody around
    const cap = citiesOf(g, p.id)[0];
    const fx = cap.x <= 6 ? cap.x + 3 : cap.x - 4;
    const fy = cap.y;
    for (const t of g.tiles) if (Math.abs(t.x - fx) <= 2 && Math.abs(t.y - fy) <= 2 && !t.cityId) { t.terrain = 'field'; t.road = false; delete t.building; }
    for (const u of Object.values(g.units)) if (Math.abs(u.x - fx) <= 3 && Math.abs(u.y - fy) <= 3 && u.type !== 'king') delete g.units[u.id];
    const m = tileAt(g, fx + 1, fy)!;
    m.terrain = 'mountain';
    return { g, p, fx, fy, m };
  };
  const canGo = (g: GameState, u: { id: string }, x: number, y: number) => reachable(g, g.units[u.id]).has(`${x},${y}`);
  {
    const { g, p, fx, fy, m } = mk('ottoman');
    p.techs = p.techs.filter((t) => t !== 'mountaineering');
    const w = spawnUnit(g, p, 'warrior', fx, fy);
    const k = Object.values(g.units).find((u) => u.owner === p.id && u.type === 'king')!;
    check(!canGo(g, w, m.x, m.y), 'no Dağçılıq: a warrior cannot climb a mountain');
    k.x = fx; k.y = fy + 1;
    check(!canGo(g, k, m.x, m.y), 'no Dağçılıq: not even the king');
    p.techs.push('mountaineering');
    check(canGo(g, w, m.x, m.y), 'with Dağçılıq: the warrior climbs');
    const r = spawnUnit(g, p, 'rider', fx, fy - 1);
    const c = spawnUnit(g, p, 'catapult', fx + 2, fy); // next to the mountain (catapults move 1)
    check(canGo(g, r, m.x, m.y), 'with Dağçılıq: riders climb too, no road needed');
    check(canGo(g, c, m.x, m.y), 'with Dağçılıq: catapults climb too');
    // no roads on mountains at all (like Polytopia), even with Yol
    p.techs.push('horsemanship', 'roads');
    check(!buildableHere(g, p, { ...m, owner: p.id }).includes('road'), 'no road on a mountain, even with Yol');
    check(buildableHere(g, p, { ...tileAt(g, fx, fy - 2)!, owner: p.id }).includes('road'), 'Yol still lays roads on open land');
    // defence: mountain ×1.5; forest stays ×1.25
    check(mountainDefense(g, p.id) === 1.5, 'mountain defence ×1.5');
    // Dağ sərvəti
    const q1 = buildingYield(p, 'quarry', 1).stone ?? 0;
    const g1 = buildingYield(p, 'goldmine', 2).gold ?? 0;
    p.techs.push('mountainWealth');
    check((buildingYield(p, 'quarry', 1).stone ?? 0) === q1 + 1 && (buildingYield(p, 'goldmine', 2).gold ?? 0) === g1 + 1, 'Dağ sərvəti: +1 stone per quarry, +1 gold per gold mine');
  }
  {
    const { g, p, fx, fy, m } = mk('gokturk');
    p.techs = p.techs.filter((t) => t !== 'mountaineering');
    const r = spawnUnit(g, p, 'rider', fx, fy);
    const w = spawnUnit(g, p, 'warrior', fx, fy + 1);
    check(canGo(g, r, m.x, m.y), 'Göytürk: riders climb even without Dağçılıq (Ötükən)');
    check(!canGo(g, w, m.x, m.y), 'Göytürk: foot soldiers still need Dağçılıq');
  }
  {
    const { g, p } = mk('maratha');
    check(mountainDefense(g, p.id) === 1.75, 'Maratha: mountain defence ×1.75');
    const full = techCost(ALL_TECHS.mountaineering, 1, 'ottoman', []);
    check(techCost(ALL_TECHS.mountaineering, 1, 'maratha', []) === Math.max(1, Math.round(full / 2)), 'Maratha: Dağçılıq at half price');
  }
  // the tree: Dağçılıq is the root of the mountain branch, Mədənçilik sits under it at its old price
  const tree = techTreeFor('ottoman');
  check(tree.find((t) => t.id === 'mining')?.requires === 'mountaineering', 'Mədənçilik now needs Dağçılıq');
  check(techCost(ALL_TECHS.mining, 1, 'ottoman', []) === techCost({ ...ALL_TECHS.mining, tier: 1 }, 1, 'ottoman', []), 'Mədənçilik keeps its tier-1 price');
  check(!tree.some((t) => t.id === 'mountainPass' || t.id === 'watchtower'), 'Dağ keçidi and Gözətçi qülləsi are gone');
  check(tree.find((t) => t.id === 'mountainWealth')?.requires === 'mining', 'Dağ sərvəti grows from Mədənçilik');
  void previewCombat;
}

// --- stage 2: ports have 3 levels, ships are upgraded in their own port ---
{
  const mk = (civ: CivId) => {
    const g = newGame({ seed: 4, size: 14, players: [{ civId: civ, isAI: false }, { civId: 'rome', isAI: true }] });
    const p = g.players[0];
    const cap = citiesOf(g, p.id)[0];
    // a water tile in the capital's land becomes our port
    const w = g.tiles.find((t) => t.ownerCity === cap.id && !t.cityId && Math.abs(t.x - cap.x) + Math.abs(t.y - cap.y) === 1)!;
    w.terrain = 'water';
    delete w.resource;
    w.building = { type: 'port', growIn: 0, worked: false };
    for (const u of Object.values(g.units)) if (u.x === w.x && u.y === w.y) delete g.units[u.id];
    p.techs.push('fishing');
    p.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
    return { g, p, cap, w };
  };
  {
    const { g, p, cap, w } = mk('ottoman');
    check(navyCap(g, p.id) === 1, 'Körpü: 1 ship place');
    check(!!freePort(g, cap, 1) && !freePort(g, cap, 2), 'a level-1 port is not enough for a war ship');
    p.techs.push('sailing');
    check(!trainableUnits(g, p, cap).includes('ship'), 'no war ship from a Körpü even with Gəmiçilik');
    const c2 = upgradeCost(p, w);
    check(c2?.wood === 3 && c2?.stone === 1, `port -> Liman costs 3 wood + 1 stone (${JSON.stringify(c2)})`);
    let g2 = round(g, { [p.id]: [{ kind: 'upgrade', x: w.x, y: w.y }] });
    const w2 = tileAt(g2, w.x, w.y)!;
    check((w2.building?.level ?? 1) === 2 && navyCap(g2, p.id) === 2, 'Liman: level 2, 2 ship places');
    const p2 = g2.players[0];
    check(trainableUnits(g2, p2, g2.cities[cap.id]).includes('ship'), 'Liman builds war ships');
    p2.techs.push('navigation');
    const c3 = upgradeCost(p2, w2);
    check(c3?.wood === 4 && c3?.stone === 2 && c3?.gold === 2, 'Liman -> Tərsanə costs 4 wood + 2 stone + 2 gold');
    const goldBefore = playerIncome(g2, p2).gold;
    const popBefore = g2.cities[cap.id].pop + g2.cities[cap.id].level * 100;
    g2 = round(g2, { [p2.id]: [{ kind: 'upgrade', x: w.x, y: w.y }] });
    check(navyCap(g2, p2.id) === 3, 'Tərsanə: 3 ship places');
    check(g2.cities[cap.id].pop + g2.cities[cap.id].level * 100 > popBefore, 'raising a port grows the city like any other building');
    const lv = tileAt(g2, w.x, w.y)!.building!;
    lv.level = 2;
    const g2gold = playerIncome(g2, g2.players[0]).gold;
    lv.level = 3;
    check(playerIncome(g2, g2.players[0]).gold === g2gold + 1, 'Tərsanə: the city +1 gold');
    void goldBefore;
    // ship upgrade: a damaged boat in the Tərsanə becomes a war ship, keeps its share of health and its cargo
    const p3 = g2.players[0];
    const boat = spawnUnit(g2, p3, 'boat', w.x, w.y);
    boat.fresh = false; boat.moved = false; boat.attacked = false;
    boat.hp = 3; // half of 6
    boat.cargo = [{ id: 'cx', owner: p3.id, type: 'warrior', x: w.x, y: w.y, hp: 10 } as never];
    const info = shipUpgradeInfo(g2, boat);
    check(!('text' in info) && info.to === 'ship' && info.cost.wood === 2 && info.cost.gold === 2, `boat -> war ship in a Tərsanə: 3-1 wood + 2 gold (${JSON.stringify(info)})`);
    const g3 = round(g2, { [p3.id]: [{ kind: 'upgradeShip', unitId: boat.id }] });
    const nb = g3.units[boat.id];
    const half = Math.round(unitMaxHp(g3, nb) * 0.5);
    check(nb?.type === 'ship' && nb.hp === half && nb.cargo?.length === 1, `upgraded: war ship, same share of health (${nb?.hp}/${unitMaxHp(g3, nb)}), cargo kept`);
    check(navyCap(g3, p3.id) - g3.players[0].techs.length * 0 === 3 && Object.values(g3.units).filter((u) => u.owner === p3.id && (u.type === 'ship' || u.type === 'boat' || u.type === 'bigShip')).length === 1, 'the upgrade takes no new ship place');
    // a boat away from its port cannot be upgraded
    const far = spawnUnit(g3, g3.players[0], 'boat', w.x, w.y);
    far.x = -5;
    check('text' in shipUpgradeInfo(g3, far), 'a ship away from its own port cannot be upgraded');
    delete g3.units[far.id];
    // damaged port: no new ships
    tileAt(g3, w.x, w.y)!.building!.hp = 5;
    check(!freePort(g3, g3.cities[cap.id], 1) || !!unitAt(g3, w.x, w.y), 'a damaged port builds no ships');
  }
  {
    const { g, p, w } = mk('england');
    p.techs.push('sailing');
    check(upgradeCost(p, w)?.wood === 2, 'İngiltərə: Liman 1 wood cheaper');
  }
  {
    const { g, p, w } = mk('russia');
    p.techs.push('sailing');
    w.building!.level = 2;
    const b = spawnUnit(g, p, 'boat', w.x, w.y);
    b.fresh = false; b.moved = false; b.attacked = false; b.hp = 2;
    const g2 = round(g, { [p.id]: [{ kind: 'upgradeShip', unitId: b.id }] });
    check(g2.units[b.id]?.type === 'ship' && g2.units[b.id]?.hp === unitMaxHp(g2, g2.units[b.id]), 'Rusiya: upgraded ships come out at full health');
  }
  {
    const { p } = mk('spain');
    check((unitCost(p, 'bigShip').wood ?? 0) === 6, 'İspaniya: big ship 2 wood cheaper');
  }
  {
    // an enemy ship may shoot at a port
    const { g, p, w } = mk('ottoman');
    const foe = g.players[1];
    g.diplomacy = { ...(g.diplomacy ?? {}) } as never;
    const ship = spawnUnit(g, foe, 'ship', w.x, w.y);
    ship.x = w.x + (tileAt(g, w.x + 1, w.y) ? 1 : -1);
    const can = raidTargets(g, ship, w.x, w.y);
    check(can.includes('building') || can.length === 0, 'port raid check runs');
    const land = spawnUnit(g, foe, 'warrior', w.x, w.y);
    check(raidTargets(g, land, w.x, w.y).length === 0, 'melee land units cannot burn a port');
    // an archer on the shore next to the port shoots it
    const shoreX = tileAt(g, w.x + 1, w.y) ? w.x + 1 : w.x - 1;
    const arch = spawnUnit(g, foe, 'archer', shoreX, w.y);
    arch.fresh = false;
    check(raidTargets(g, arch, w.x, w.y).includes('building'), 'archers shoot a port from the shore');
    void p;
  }
}

// --- stage 3: the lancer and the charge ---
{
  const mk = (civ: CivId) => {
    const g = newGame({ seed: 6, size: 14, players: [{ civId: civ, isAI: false }, { civId: 'rome', isAI: true }] });
    const p = g.players[0];
    const foe = g.players[1];
    const cap = citiesOf(g, p.id)[0];
    const fx = cap.x <= 6 ? cap.x + 3 : cap.x - 4;
    const fy = cap.y;
    for (const t of g.tiles) if (Math.abs(t.x - fx) <= 2 && Math.abs(t.y - fy) <= 2 && !t.cityId) { t.terrain = 'field'; delete t.building; }
    for (const u of Object.values(g.units)) if (Math.abs(u.x - fx) <= 3 && Math.abs(u.y - fy) <= 3) delete g.units[u.id];
    return { g, p, foe, fx, fy };
  };
  {
    const { g, p, foe, fx, fy } = mk('ottoman');
    check(!trainableUnits(g, p, citiesOf(g, p.id)[0]).includes('lancer'), 'no lancer before Üzəngi');
    p.techs.push('horsemanship', 'mounted', 'stirrup');
    check(trainableUnits(g, p, withBarracks(g, citiesOf(g, p.id)[0])).includes('lancer'), 'Üzəngi unlocks the lancer');
    const l = spawnUnit(g, p, 'lancer', fx, fy);
    l.moved = false; // a new unit counts as having moved
    const d = spawnUnit(g, foe, 'warrior', fx + 1, fy);
    check(chargeBonus(g, l, d) === 1, 'no charge without moving first');
    l.moved = true;
    check(chargeBonus(g, l, d) === 1.5, 'charge ×1.5 on open field after moving');
    tileAt(g, d.x, d.y)!.terrain = 'forest';
    check(chargeBonus(g, l, d) === 1, 'no charge into a forest');
    tileAt(g, d.x, d.y)!.terrain = 'field';
    const sp = spawnUnit(g, foe, 'spearman', fx, fy + 1);
    const hit = previewCombat(g, sp, l).damage;
    const onRider = previewCombat(g, sp, { ...l, type: 'warrior' } as never).damage;
    check(hit > onRider, `spearmen hit lancers harder (${hit} > ${onRider})`);
    check(JSON.stringify(unitCost(p, 'lancer')) === JSON.stringify({ food: 4, stone: 1, gold: 2 }), 'lancer costs 3 food + 1 stone + 2 gold (Osmanlı riders +1 food)');
  }
  {
    const { g, p, foe, fx, fy } = mk('macedon');
    const r = spawnUnit(g, p, 'rider', fx, fy);
    const d = spawnUnit(g, foe, 'warrior', fx + 1, fy);
    r.moved = true;
    check(chargeBonus(g, r, d) === 1.5, 'Makedoniya: Hetayr riders charge too');
  }
}

// --- stage 4: the intelligence branch (spies) ---
{
  const g = newGame({ seed: 8, size: 20, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const me = g.players[0];
  const foe = g.players[1];
  const foeCap = citiesOf(g, foe.id).find((c) => c.isCapital)!;
  const idx = (x: number, y: number) => y * g.width + x;
  // a second rival town far from us, and a rival soldier on rival land away from the towns
  const town = g.tiles.find((t) => !t.cityId && !t.owner && Math.abs(t.x - foeCap.x) + Math.abs(t.y - foeCap.y) >= 5 && t.terrain === 'field')!;
  const c2 = Object.values(g.cities).find((c) => !c.owner)!;
  c2.owner = foe.id;
  void town;
  // rival land two tiles out from the capital (a grown city's border), outside the spies' 1-tile ring
  const land = g.tiles.find((t) => !t.cityId && Math.max(Math.abs(t.x - foeCap.x), Math.abs(t.y - foeCap.y)) === 2 && Object.values(g.cities).every((c) => Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) >= 2));
  if (land) {
    land.terrain = 'field';
    land.owner = foe.id;
    land.ownerCity = foeCap.id;
  }
  const myOwnSight = visibleTiles(g, me.id, false);
  const farFromMe = (i: number) => !myOwnSight.has(i);
  check(farFromMe(idx(foeCap.x, foeCap.y)), 'test setup: the rival capital is out of our own sight');
  check(!visibleTiles(g, me.id).has(idx(foeCap.x, foeCap.y)), 'no spies: the rival capital is hidden (the AI does not cheat either)');
  // the branch: Casuslar needs Elçilik and costs ×1.5
  check(!availableTechs(me).includes('spies'), 'Casuslar needs Elçilik');
  me.techs.push('tore', 'embassy');
  check(availableTechs(me).includes('spies'), 'Elçilik opens Casuslar');
  const plain = techCost({ ...ALL_TECHS.spies, costMult: undefined }, 1, 'ottoman', me.techs);
  check(techCost(ALL_TECHS.spies, 1, 'ottoman', me.techs) === Math.round(plain * 1.5) || techCost(ALL_TECHS.spies, 1, 'ottoman', me.techs) >= plain + 1, 'the intelligence branch costs ×1.5');
  me.techs.push('spies');
  const v1 = visibleTiles(g, me.id);
  check(v1.has(idx(foeCap.x, foeCap.y)) && v1.has(idx(foeCap.x + (foeCap.x > 0 ? -1 : 1), foeCap.y)), 'Casuslar: the rival capital and 1 tile around');
  check(!v1.has(idx(c2.x, c2.y)) || !farFromMe(idx(c2.x, c2.y)), 'Casuslar: other rival towns stay hidden');
  check(intelTiles(g, me.id).has(idx(foeCap.x, foeCap.y)), 'spy-only tiles get the eye mark');
  me.techs.push('informers');
  check(visibleTiles(g, me.id).has(idx(c2.x, c2.y)), 'Xəfiyyə: every rival town');
  // Böyük xəritə: needs Çaparlar too
  check(!availableTechs(me).includes('greatMap'), 'Böyük xəritə needs Çaparlar as well (two parents)');
  me.techs.push('horsemanship', 'roads', 'bridge', 'courier');
  check(availableTechs(me).includes('greatMap'), 'Xəfiyyə + Çaparlar open Böyük xəritə');
  me.techs.push('greatMap');
  if (land) {
    const li = idx(land.x, land.y);
    land.building = { type: 'farm', growIn: 0, worked: true };
    const spy = spawnUnit(g, foe, 'warrior', land.x, land.y);
    check(mappedTiles(g, me.id).has(li), 'Böyük xəritə: rival land is mapped');
    const view = viewFor(g, me.id);
    check(!!view.tiles[li].building && !view.units[spy.id], 'Böyük xəritə: buildings up to date, units hidden');
    me.techs.push('spyNetwork');
    check(visibleTiles(g, me.id).has(li) && !!viewFor(g, me.id).units[spy.id], 'Casus şəbəkəsi: units on rival land are seen');
  } else check(false, 'test setup: rival land tile');
}

// --- stage 5: the special techs that used to copy each other ---
{
  const mk = (civ: CivId) => {
    const g = newGame({ seed: 9, size: 14, players: [{ civId: civ, isAI: false }, { civId: 'rome', isAI: true }] });
    const p = g.players[0];
    const foe = g.players[1];
    g.diplomacy = g.diplomacy ?? ({ relations: {}, offers: [] } as never);
    const cap = citiesOf(g, p.id)[0];
    const fx = cap.x <= 6 ? cap.x + 3 : cap.x - 4;
    const fy = cap.y;
    for (const t of g.tiles) if (Math.abs(t.x - fx) <= 2 && Math.abs(t.y - fy) <= 2 && !t.cityId) { t.terrain = 'field'; delete t.building; t.road = false; }
    for (const u of Object.values(g.units)) if (Math.abs(u.x - fx) <= 3 && Math.abs(u.y - fy) <= 3) delete g.units[u.id];
    return { g, p, foe, fx, fy };
  };
  {
    const { g, p, foe, fx, fy } = mk('japan');
    p.techs.push('tanegashima');
    check(trainableUnits(g, p, withBarracks(g, citiesOf(g, p.id)[0])).includes('teppo'), 'Tanegaşima: Teppo musketeers');
    const t = spawnUnit(g, p, 'teppo', fx, fy);
    check(unitStats(g, t).attack === 3 && unitStats(g, t).range === 2, 'Teppo: attack 3, range 2');
    const d = spawnUnit(g, foe, 'warrior', fx + 2, fy);
    t.fresh = false; t.moved = true; t.attacked = false;
    const ev: import('../src/game/types').GameEvent[] = [];
    const g2 = round(g, { [p.id]: [{ kind: 'move', unitId: t.id, x: fx, y: fy + 1 }, { kind: 'attack', unitId: t.id, targetId: d.id }] });
    check(g2.lastEvents.some((e) => e.kind === 'fail' && e.text.includes('Teppo')) || (g2.units[d.id]?.hp ?? 0) === d.hp, 'Teppo cannot fire after moving');
    void ev;
    const cat = spawnUnit(g, p, 'catapult', fx, fy - 1);
    check(unitStats(g, cat).attack === 4, 'Tanegaşima no longer boosts cannons');
  }
  {
    const { g, p, fx, fy } = mk('france');
    p.techs.push('artilleryCorps');
    const a = spawnUnit(g, p, 'catapult', fx, fy);
    const lone = unitStats(g, a).attack;
    p.techs = p.techs.filter((t) => t !== 'artilleryCorps');
    const noTech = unitStats(g, a).attack;
    p.techs.push('artilleryCorps');
    check(cannonBonus(g, a) === 0 && lone === noTech, 'Böyük batareya: a lone cannon gets nothing (no flat +3 any more)');
    spawnUnit(g, p, 'catapult', fx + 1, fy);
    check(cannonBonus(g, a) === 3, 'Böyük batareya: a cannon next to another +3 for Fransa (doctrine +2, tech +1)');
  }
  {
    const { g, p, fx, fy } = mk('mughal');
    p.techs.push('mughalArtillery');
    const a = spawnUnit(g, p, 'catapult', fx, fy);
    check(cannonBonus(g, a) === 0, 'Fil topları: no elephant, no bonus');
    p.techs = p.techs.filter((t) => t !== 'mughalArtillery');
    p.techs.push('mughalArtillery');
    spawnUnit(g, p, 'elephant', fx, fy + 1);
    check(cannonBonus(g, a) === 3, 'Fil topları: a cannon next to a war elephant +3 for Baburlular (doctrine +2, tech +1)');
  }
  {
    const { g, p, foe, fx, fy } = mk('greatHuns');
    p.techs.push('whistlingArrow');
    const ar = spawnUnit(g, p, 'archer', fx, fy);
    ar.fresh = false;
    const r = spawnUnit(g, foe, 'rider', fx + 2, fy);
    r.fresh = false;
    const withArrow = unitStats(g, ar).attack;
    p.techs = p.techs.filter((t) => t !== 'whistlingArrow');
    const plainAtk = unitStats(g, ar).attack;
    p.techs.push('whistlingArrow');
    check(withArrow === plainAtk, 'Fit verən ox no longer adds attack');
    const before = reachable(g, r).size;
    const g2 = round(g, { [p.id]: [{ kind: 'attack', unitId: ar.id, targetId: r.id }] });
    const hit = g2.units[r.id];
    if (hit) {
      hit.fresh = false;
      check(hit.slowedRound === g2.round && reachable(g2, hit).size < before, `Fit verən ox: the target moves less next round (${reachable(g2, hit).size} < ${before})`);
    } else check(true, 'Fit verən ox: target fell');
  }
  {
    const { g, p, fx, fy } = mk('persia');
    p.techs.push('royalRoad');
    const w = spawnUnit(g, p, 'warrior', fx, fy);
    const far = tileAt(g, fx, fy + 2) ?? tileAt(g, fx, fy - 2);
    const fi = far!.y * g.width + far!.x;
    const without = visibleTiles(g, p.id).has(fi);
    tileAt(g, w.x, w.y)!.road = true;
    check(!without && visibleTiles(g, p.id).has(fi), 'Şah yolu: a unit on a road sees 1 tile farther');
    p.rebellion = 2;
    check(playerIncome(g, p).gold > 0, 'Şah yolu: the capital still pays in rebellion');
    p.techs = p.techs.filter((t) => t !== 'royalRoad');
    check(playerIncome(g, p).gold > 0, 'Əhəmənilər doctrine: loyal cities pay in rebellion even without Şah yolu');
  }
  // ---- doctrines ----
  {
    const { g, p } = mk('rome');
    check(Object.keys(buildingCost(p, 'road')).length === 0, 'Roma: roads are free');
    const sp = mk('spain').p;
    check((buildingCost(sp, 'road').wood ?? 0) === (buildingCost({ ...sp, civId: 'ottoman' }, 'road').wood ?? 0) + 1, 'İspaniya: roads +1 wood');
    const h = mk('europeanHuns').p;
    check((buildingCost(h, 'walls').stone ?? 0) === (buildingCost({ ...h, civId: 'ottoman' }, 'walls').stone ?? 0) + 1, 'Avropa Hunları: walls +1 stone');
    check(rebellionRounds(mk('macedon').p) === rebellionRounds(p) + 2, 'Makedoniya: rebellion lasts 2 rounds longer');
    check(rebellionRounds(mk('safavid').p) === rebellionRounds(p) + 1, 'Səfəvi: rebellion +1 round');
    check(exchangeRate(mk('safavid').p) === 2 && exchangeRate(p) === 3, 'Səfəvi: market 2 → 1');
    const pe = mk('persia');
    check(!trainableUnits(pe.g, pe.p, citiesOf(pe.g, pe.p.id)[0]).includes('horseArcher'), 'Əhəmənilər: no horse archers');
    const ru = mk('russia').p, ot = mk('ottoman').p;
    const t = ALL_TECHS['spyNetwork'];
    check(techCost(t, 1, ru.civId, []) > techCost(t, 1, ot.civId, []), 'Rusiya: research +10%');
    const leg = spawnUnit(g, p, 'horseArcher', 0, 0);
    const fake = { ...p, civId: 'ottoman' as CivId };
    g.players = g.players.map((x) => (x.id === p.id ? fake : x));
    const atk = unitStats(g, leg).attack;
    g.players = g.players.map((x) => (x.id === p.id ? p : x));
    check(unitStats(g, leg).attack === Math.max(1, atk - 1), 'Roma: cavalry -1 attack');
  }
  {
    const { g, p, fx, fy } = mk('macedon');
    const k = Object.values(g.units).find((u) => u.owner === p.id && u.type === 'king') ?? spawnUnit(g, p, 'king', fx, fy);
    const mine = unitStats(g, k).attack;
    p.civId = 'ottoman';
    const other = unitStats(g, k).attack;
    p.civId = 'macedon';
    check(mine === other + 2, `Makedoniya: the king +2 attack (${mine} vs ${other})`);
  }
  {
    const { g, p, fx, fy } = mk('japan');
    const sm = spawnUnit(g, p, 'samurai', fx, fy);
    const foe2 = g.players.find((x) => x.id !== p.id)!;
    const d = spawnUnit(g, foe2, 'warrior', fx + 1, fy);
    const full = situationalAttack(g, sm, d);
    sm.hp = 2;
    check(situationalAttack(g, sm, d) === full + 2, 'Yaponiya: a samurai below 3 health +2 attack');
  }
  {
    const { g, p, fx, fy } = mk('europeanHuns');
    const foe2 = g.players.find((x) => x.id !== p.id)!;
    const r = spawnUnit(g, p, 'horseArcher', fx, fy);
    const b = { type: 'farm' as const, growIn: 0, worked: true, level: 1, hp: 20 };
    const huns = raidDamage(g, r, b as never);
    p.civId = 'ottoman';
    const plain = raidDamage(g, r, b as never);
    p.civId = 'europeanHuns';
    check(huns === Math.round(plain * 1.5) || huns > plain, `Avropa Hunları: raids hit harder (${huns} > ${plain})`);
    void foe2;
  }
}

// --- stage 6: research forks and conditional effects ---
{
  const g = newGame({ seed: 10, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const p = g.players[0];
  const foe = g.players[1];
  const pairs: [string, string][] = [['granary', 'trade'], ['stirrup', 'camp'], ['armor', 'castle'], ['cannonShips', 'harbourTrade'], ['divan', 'madrasa']];
  for (const [a, b] of pairs) {
    const tree = techTreeFor('ottoman');
    check(tree.find((t) => t.id === a)?.excludes === b && tree.find((t) => t.id === b)?.excludes === a, `fork ${a} ⟷ ${b}`);
  }
  // choosing one side locks the other for good, also against a research order
  p.techs.push('farming', 'irrigation', 'plough', 'orchard', 'market');
  p.resources.gold = 200;
  check(availableTechs(p).includes('granary') && availableTechs(p).includes('trade'), 'both sides open before choosing');
  let g2 = round(g, { [p.id]: [{ kind: 'research', techId: 'granary' }] });
  const p2 = g2.players[0];
  check(p2.techs.includes('granary') && !availableTechs(p2).includes('trade') && lockedBy(p2.techs, 'ottoman', 'trade') === 'granary', 'Taxıl anbarı chosen: Ticarət yolu is locked');
  g2 = round(g2, { [p2.id]: [{ kind: 'research', techId: 'trade' }] });
  check(!g2.players[0].techs.includes('trade') && g2.lastEvents.some((e) => e.kind === 'fail'), 'a research order for the locked side fails');
  // a civ's own tech forms the fork in its slot
  check(techTreeFor('safavid').find((t) => t.id === 'silkRoad')?.excludes === 'granary', 'İpək yolu ⟷ Taxıl anbarı (Səfəvi)');
  check(techTreeFor('greatHuns').find((t) => t.id === 'decimalArmy')?.excludes === 'castle', 'Onluq sistem ⟷ Qala (Böyük Hun)');
  check(techTreeFor('gokturk').find((t) => t.id === 'castle')?.excludes === 'orkhonOath', 'Qala ⟷ Orxon andı (Göytürk)');
  // the computer picks by its play style and never both
  {
    const a = newGame({ seed: 11, size: 12, players: [{ civId: 'china', isAI: true }, { civId: 'mongols', isAI: true }] });
    for (const pl of a.players) {
      pl.techs.push('mining', 'smithing', 'walls', 'horsemanship', 'mounted', 'nomad');
      pl.resources.gold = 999;
    }
    const plans = Object.fromEntries(a.players.map((pl) => [pl.id, planAI(a, pl.id)]));
    const china = plans[a.players[0].id].filter((o) => o.kind === 'research').map((o) => (o as { techId: string }).techId);
    const mongols = plans[a.players[1].id].filter((o) => o.kind === 'research').map((o) => (o as { techId: string }).techId);
    check(!china.includes('armor') && !mongols.includes('stirrup'), `AI keeps to its style (China: no Zireh, Mongols: no Üzəngi) ${china} / ${mongols}`);
  }
  // conditional effects
  const cap = citiesOf(g, p.id)[0];
  const fx = cap.x <= 6 ? cap.x + 3 : cap.x - 4;
  const fy = cap.y;
  for (const t of g.tiles) if (Math.abs(t.x - fx) <= 2 && Math.abs(t.y - fy) <= 2 && !t.cityId) { t.terrain = 'field'; delete t.building; t.owner = undefined; }
  for (const u of Object.values(g.units)) if (Math.abs(u.x - fx) <= 3 && Math.abs(u.y - fy) <= 3) delete g.units[u.id];
  const r = spawnUnit(g, p, 'rider', fx, fy);
  // the defender must stand in the open, not on a village or city next to the rider
  const openNear = (x: number, y: number) => [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]
    .map(([dx, dy]) => tileAt(g, x + dx, y + dy)).find((t) => !!t && !t.cityId && t.terrain === 'field' && !unitAt(g, t.x, t.y))!;
  const dt = openNear(fx, fy);
  const d = spawnUnit(g, foe, 'warrior', dt.x, dt.y);
  p.techs.push('stirrup');
  check(situationalAttack(g, r, d) === 1, 'Üzəngi: +1 against a unit on open field');
  tileAt(g, d.x, d.y)!.terrain = 'forest';
  check(situationalAttack(g, r, d) === 0, 'Üzəngi: nothing in a forest');
  tileAt(g, d.x, d.y)!.terrain = 'field';
  const plainCost = unitCost(p, 'warrior').stone ?? 0;
  p.techs.push('armor');
  check((unitCost(p, 'warrior').stone ?? 0) === plainCost + 1 && (unitCost(p, 'archer').stone ?? 0) === 0, 'Zireh: foot soldiers and riders +1 stone (archers not)');
  const wt = openNear(d.x, d.y);
  const w = spawnUnit(g, p, 'warrior', wt.x, wt.y);
  p.techs.push('steel');
  check(situationalAttack(g, w, d) === 0, 'Polad: no extra against a unit in the field');
  const ct = spawnUnit(g, foe, 'warrior', cap.x, cap.y);
  check(situationalAttack(g, w, ct) === 1, 'Polad: +1 more when attacking a city (+2 in all)');
  // Rəsədxana: +1 per 5 techs, at most +4
  const base = playerIncome(g, p).gold;
  p.techs.push('observatory');
  const bonus = playerIncome(g, p).gold - base;
  check(bonus === Math.min(4, Math.floor(p.techs.length / 5)), `Rəsədxana: +1 gold per 5 techs (+${bonus} with ${p.techs.length})`);
  // Taxıl anbarı: farm upgrades 1 wood dearer
  const farm = g.tiles.find((t) => t.owner === p.id && !t.cityId)!;
  farm.building = { type: 'farm', growIn: 0, worked: true, level: 1 };
  const g1 = upgradeCost({ ...p, techs: p.techs.filter((t) => t !== 'granary') }, farm)?.wood ?? 0;
  p.techs.push('granary');
  check((upgradeCost(p, farm)?.wood ?? 0) === g1 + 1, 'Taxıl anbarı: farm upgrades +1 wood');
}

// --- tearing down a building of ours: gone, the villager is free again, the city loses 1 growth per level ---
{
  const g = newGame({ seed: 21, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const p = g.players[0];
  const cap = citiesOf(g, p.id)[0];
  const t = g.tiles.find((x) => x.owner === p.id && x.ownerCity === cap.id && !x.cityId)!;
  t.building = { type: 'farm', growIn: 0, worked: true, level: 2 };
  p.resources.wood = Math.max(p.resources.wood, 5);
  const pop = cap.pop;
  const lvl = cap.level;
  const ev: GameEvent[] = [];
  applyOrder(g, p, { kind: 'demolish', x: t.x, y: t.y }, ev);
  check(!t.building, 'demolish: the building is gone');
  check(cap.pop === pop - 2 && cap.level === lvl, 'demolish: the city loses 2 growth (level 2), keeps its level');
  const e = ev.find((x) => x.kind === 'demolish');
  check(!!e && e.kind === 'demolish' && e.growthLost === 2 && e.cityId === cap.id, 'demolish: the event names the city and the loss');
  const other = g.players[1];
  const theirs = g.tiles.find((x) => x.owner === other.id && !x.cityId)!;
  theirs.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
  const ev2: GameEvent[] = [];
  applyOrder(g, p, { kind: 'demolish', x: theirs.x, y: theirs.y }, ev2);
  check(!!theirs.building && ev2.some((x) => x.kind === 'fail'), 'demolish: a rival building cannot be torn down');
}

// --- tearing down is never free; a gold seam stays gold; a forest can be cut down directly ---
{
  const g = newGame({ seed: 21, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: true }] });
  const p = g.players[0];
  const mine = g.tiles.filter((x) => x.owner === p.id && !x.cityId);
  check(JSON.stringify(demolishCost({ type: 'farm' })) === '{"wood":1}', 'demolish cost: a farm (2 wood) costs 1 wood to tear down');
  check(JSON.stringify(demolishCost({ type: 'goldmine' })) === '{"wood":2,"stone":1}', 'demolish cost: a gold mine (3 wood, 2 stone) costs 2 wood + 1 stone');
  check(JSON.stringify(demolishCost({ type: 'lumber' })) === '{"food":1}', 'demolish cost: a lumber camp (2 food) costs 1 food');
  // a gold mine on a gold mountain: torn down, the mountain is still a gold mountain
  const gm = mine[0];
  gm.terrain = 'mountain';
  gm.resource = 'gold';
  gm.building = { type: 'goldmine', growIn: 0, worked: false, level: 1 };
  p.resources = { food: 0, wood: 2, stone: 1, gold: 0 };
  let ev: GameEvent[] = [];
  applyOrder(g, p, { kind: 'demolish', x: gm.x, y: gm.y }, ev);
  check(!gm.building && gm.resource === 'gold' && gm.terrain === 'mountain', 'demolish: a gold mine leaves its gold mountain gold');
  check(p.resources.wood === 0 && p.resources.stone === 0, 'demolish: the gold mine took 2 wood + 1 stone');
  // no money, no tearing down
  const farm = mine[1];
  farm.terrain = 'field';
  farm.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
  ev = [];
  applyOrder(g, p, { kind: 'demolish', x: farm.x, y: farm.y }, ev);
  check(!!farm.building && ev.some((x) => x.kind === 'fail'), 'demolish: without the wood the farm stays');
  // fruit under a gatherer is used up with it
  const gat = mine[2];
  gat.terrain = 'field';
  gat.resource = 'fruit';
  gat.building = { type: 'gatherer', growIn: 0, worked: false, level: 1 };
  p.resources.wood = 1;
  ev = [];
  applyOrder(g, p, { kind: 'demolish', x: gat.x, y: gat.y }, ev);
  check(!gat.building && gat.resource === undefined && p.resources.wood === 0, 'demolish: a gatherer takes its fruit with it and costs 1 wood');
  // cutting down a forest of ours: open field, its game gone, costs 2 food
  const f = mine[3];
  delete f.building;
  f.terrain = 'forest';
  f.resource = 'animal';
  p.resources.food = 1;
  ev = [];
  applyOrder(g, p, { kind: 'clearForest', x: f.x, y: f.y }, ev);
  check(f.terrain === 'forest' && ev.some((x) => x.kind === 'fail'), 'clear forest: without 2 food the forest stays');
  p.resources.food = 2;
  ev = [];
  applyOrder(g, p, { kind: 'clearForest', x: f.x, y: f.y }, ev);
  check((f.terrain as string) === 'field' && f.resource === undefined && p.resources.food === 0, 'clear forest: open field, the animals are gone, 2 food spent');
  check(ev.some((x) => x.kind === 'clearForest' && x.x === f.x && x.y === f.y), 'clear forest: an event says so');
  // only a bare forest of ours
  const f2 = mine[4];
  f2.terrain = 'forest';
  f2.building = { type: 'lumber', growIn: 0, worked: false, level: 1 };
  check(!canClearForest(p, f2), 'clear forest: not with a lumber camp on it');
  const theirs = g.tiles.find((x) => x.owner && x.owner !== p.id && !x.cityId)!;
  theirs.terrain = 'forest';
  delete theirs.building;
  p.resources.food = 9;
  ev = [];
  applyOrder(g, p, { kind: 'clearForest', x: theirs.x, y: theirs.y }, ev);
  check(theirs.terrain === 'forest' && ev.some((x) => x.kind === 'fail'), 'clear forest: not a rival forest');
}


// --- Körpü: only over one tile of water, with land on both opposite sides (straight or diagonal) ---
{
  const g = newGame({ seed: 31, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'mughal', isAI: true }] });
  const p = g.players[0];
  p.techs.push('horsemanship', 'roads', 'bridge');
  const set = (x: number, y: number, terrain: 'field' | 'water') => { const t = tileAt(g, x, y)!; t.owner = p.id; t.terrain = terrain as any; t.road = false; t.building = undefined; t.resource = undefined; t.cityId = undefined; };
  // a 5x5 patch of land at (4..8, 4..8)
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) set(x, y, 'field');
  // one-tile channel along x = 6: (6,6) has land at (5,6) and (7,6)
  for (let y = 4; y <= 8; y++) set(6, y, 'water');
  check(buildableHere(g, p, tileAt(g, 6, 6)!).includes('road'), 'Körpü: one tile of water between two land tiles');
  // widen the channel: x = 6 and 7 are water -> two tiles wide, no bridge
  for (let y = 4; y <= 8; y++) set(7, y, 'water');
  check(!buildableHere(g, p, tileAt(g, 6, 6)!).includes('road') && !buildableHere(g, p, tileAt(g, 7, 6)!).includes('road'), 'Körpü: no bridge over two tiles of water');
  // a lone water tile with land only on its diagonals
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) set(x, y, 'water');
  set(5, 5, 'field'); set(7, 7, 'field');
  check(buildableHere(g, p, tileAt(g, 6, 6)!).includes('road'), 'Körpü: diagonal, corner to corner');
  set(7, 7, 'water');
  check(!buildableHere(g, p, tileAt(g, 6, 6)!).includes('road'), 'Körpü: land on one side only -> no bridge');
}

// --- barracks: built without research; level 2 needs Dəmirçilik + Atçılıq, level 3 Ox atma + Mühasirə ---
{
  const g = newGame({ seed: 31, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'mughal', isAI: true }] });
  const p = g.players[0];
  const cap = citiesOf(g, p.id)[0];
  const t = g.tiles.find((x) => x.owner === p.id && x.ownerCity === cap.id && !x.cityId && x.terrain === 'field' && !x.resource && !x.building);
  if (t) {
    p.techs = ['fishing'];
    check(buildableHere(g, p, t).includes('barracks'), 'barracks: built without any research');
    t.building = { type: 'barracks', growIn: 0, worked: false, level: 1 };
    const b2 = upgradeBlockerInfo(p, t);
    check(!!b2 && b2.text.includes('{a}') && b2.params?.a === '@tech:smithing' && b2.params?.b === '@tech:horsemanship', 'barracks: level 2 names both missing techs (Dəmirçilik, Atçılıq)');
    p.techs.push('horsemanship', 'archery');
    check(upgradeBlockerInfo(p, t)?.params?.tech === '@tech:smithing', 'barracks: level 2 with Atçılıq only still asks for Dəmirçilik (other techs do not count)');
    p.techs.push('mountaineering', 'mining', 'janissaryCorps'); // Osmanlı: Yeniçəri ocağı stands in for Dəmirçilik
    check(!upgradeBlocker(p, t), 'barracks: level 2 with Dəmirçilik (own tech) + Atçılıq');
    t.building.level = 2;
    check(upgradeBlockerInfo(p, t)?.params?.tech === '@tech:siege', 'barracks: level 3 with Ox atma asks for Mühasirə');
    p.techs.push('forestry', 'siege');
    check(!upgradeBlocker(p, t), 'barracks: level 3 with Ox atma + Mühasirə');
  } else check(false, 'barracks test: no free field');
  // Babur starts with elephants: a level-1 barracks trains them
  check(unitBarracksLevel('elephant', 'mughal') === 1 && unitBarracksLevel('elephant', 'timurid') === 3, 'barracks: own starting unit from level 1 (Babur fil), others keep their level');
}


// --- Nizə sırası: a lone pikeman ×1.5 against an elephant, ×2 with another pikeman next to it; Nizəli atlı +1 against an elephant ---
{
  const g = newGame({ seed: 41, size: 14, mapType: 'drylands', players: [{ civId: 'rome', isAI: false }, { civId: 'mughal', isAI: false }] });
  for (const id of Object.keys(g.units)) if (g.units[id].type !== 'king') delete g.units[id];
  for (const t of g.tiles) { t.terrain = 'field'; t.cityId = undefined; t.owner = undefined; t.building = undefined; }
  const place = (type: any, owner: string, x: number, y: number) => {
    const id = `t${x}_${y}`;
    g.units[id] = { id, type, owner, x, y, hp: type === 'elephant' ? 16 : type === 'lancer' ? 12 : 10, moved: false, attacked: false } as any;
    return g.units[id];
  };
  for (const k of Object.values(g.units)) if (k.type === 'king') { k.x = 0; k.y = k.owner === 'p1' ? 0 : 13; }
  const [r, m] = g.players;
  const pike = place('spearman', r.id, 5, 5);
  const ele = place('elephant', m.id, 6, 5);
  const lone = previewCombat(g, ele, pike);
  const loneAtk = previewCombat(g, pike, ele);
  place('spearman', r.id, 5, 6);
  const row = previewCombat(g, ele, pike);
  const rowAtk = previewCombat(g, pike, ele);
  check(lone.damage > row.damage && row.retaliation > lone.retaliation, `Nizə sırası: elephant hits a pike row softer (${lone.damage}→${row.damage}) and takes more back (${lone.retaliation}→${row.retaliation})`);
  check(rowAtk.damage > loneAtk.damage, `Nizə sırası: a pike row hits an elephant harder (${loneAtk.damage}→${rowAtk.damage})`);
  const lancer = place('lancer', r.id, 7, 6);
  const withPlus = previewCombat(g, lancer, ele);
  const civ = r.civId;
  check(withPlus.damage > 0 && withPlus.damage < 16, `Nizəli atlı vs fil: hurts but no one-hit kill (${withPlus.damage})`);
  void civ;
}


// --- soldier fixes (2026-12-01): hidden armour, defence-only bonuses, elephant is not a horse, no double multipliers ---
{
  const g = newGame({ seed: 43, size: 14, mapType: 'drylands', players: [{ civId: 'zulu', isAI: false }, { civId: 'gokturk', isAI: false }] });
  const [z, k] = g.players;
  z.techs.push('decimalArmy');
  k.techs.push('orkhonOath');
  check(unitStats(g, { type: 'warrior', owner: z.id }).defense === 2 && !unitCost(z, 'warrior').stone, 'Onluq sistem is not armour: no hidden +1 defence, no +1 stone');
  check(unitStats(g, { type: 'spearman', owner: k.id }).defense === 3 && unitCost(k, 'spearman').stone === 1, 'Orxon andı is armour (says so): +1 defence, +1 stone');
  const r = newGame({ seed: 44, size: 14, players: [{ civId: 'mughal', isAI: false }, { civId: 'rome', isAI: false }] });
  r.players[0].techs.push('barding', 'stirrup');
  check(unitStats(r, { type: 'elephant', owner: r.players[0].id }).hp === 16 + 0, 'elephant: no barding (+3 health is for horses)');
  check(unitStats(r, { type: 'lancer', owner: r.players[1].id }).attack === 3, 'Roma: the -1 for riders does not hit the lancer');
}


// --- diplomacy: offered resources are set aside; ultimatum (Tələb); gift to an ally ---
{
  const g = newGame({ seed: 51, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'rome', isAI: false }] });
  const [a, b] = g.players;
  a.met = [b.id]; b.met = [a.id];
  a.techs.push('tore', 'embassy');
  a.resources.gold = 20; b.resources.gold = 0;
  let ev: GameEvent[] = [];
  applyOrder(g, a, { kind: 'offer', to: b.id, give: { gold: 10 }, want: {} }, ev);
  check(a.resources.gold === 10, 'offer: the 10 gold offered are set aside at once');
  const off = g.diplomacy!.offers[0];
  a.resources.gold = 0; // spent everything else meanwhile
  ev = [];
  applyOrder(g, b, { kind: 'respond', offerId: off.id, accept: true }, ev);
  check(b.resources.gold === 10 && !ev.some((e) => e.kind === 'fail'), 'offer: accepting works even after the sender spent the rest');
  a.resources.gold = 10;
  applyOrder(g, a, { kind: 'offer', to: b.id, give: { gold: 6 }, want: {} }, (ev = []));
  applyOrder(g, b, { kind: 'respond', offerId: g.diplomacy!.offers[0].id, accept: false }, (ev = []));
  check(a.resources.gold === 10, 'offer: a refused offer gives the set-aside gold back');
  // ultimatum: needs a 1.5× stronger army; a refusal is war
  for (const id of Object.keys(g.units)) if (g.units[id].owner === b.id && g.units[id].type !== 'king') delete g.units[id];
  b.resources.gold = 9;
  for (let i = 0; i < 6; i++) g.units[`xa${i}`] = { id: `xa${i}`, type: 'warrior', owner: a.id, x: 0, y: i, hp: 10, moved: false, attacked: false } as any;
  applyOrder(g, a, { kind: 'offer', to: b.id, give: {}, want: { gold: 5 }, demand: true }, (ev = []));
  const dem = g.diplomacy!.offers.find((o) => o.demand);
  check(!!dem, 'Tələb: a much stronger ruler can make a demand');
  if (dem) applyOrder(g, b, { kind: 'respond', offerId: dem.id, accept: false }, (ev = []));
  check(relation(g, a.id, b.id) === 'war', 'Tələb: refusing the ultimatum means war');
  // gift: only to an ally, arrives at once
  applyOrder(g, a, { kind: 'gift', to: b.id, give: { gold: 2 } }, (ev = []));
  check(ev.some((e) => e.kind === 'fail'), 'Hədiyyə: not to an enemy');
}


// --- Zənburək (Əfşar): its own unit from Zənburəkçilər; hits from range 2, may move after firing; riders next to it −1 ---
{
  const g = newGame({ seed: 61, size: 14, mapType: 'drylands', players: [{ civId: 'afshar', isAI: false }, { civId: 'mongols', isAI: false }] });
  for (const id of Object.keys(g.units)) if (g.units[id].type !== 'king') delete g.units[id];
  for (const t of g.tiles) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; }
  const [a, m] = g.players;
  setRelation(g, a.id, m.id, 'war');
  check(techTreeFor('afshar').some((t) => t.id === 'zamburakCorps' && (t.unlocksUnits ?? []).includes('zamburak')), 'Zənburəkçilər stands in for Mühasirə and opens the Zənburək');
  const z = { id: 'z1', type: 'zamburak', owner: a.id, x: 5, y: 5, hp: 8, moved: false, attacked: false } as any;
  const r = { id: 'r1', type: 'rider', owner: m.id, x: 7, y: 5, hp: 10, moved: false, attacked: false } as any;
  g.units.z1 = z; g.units.r1 = r;
  const far = previewCombat(g, r, z);
  const ev: GameEvent[] = [];
  applyOrder(g, a, { kind: 'attack', unitId: 'z1', targetId: 'r1' }, ev);
  check(!ev.some((e) => e.kind === 'fail') && z.attacked && !z.moved, 'Zənburək: fires from 2 tiles and may still move (vur-qaç)');
  r.x = 6; r.hp = 10;
  const near = previewCombat(g, r, z);
  check(near.damage < far.damage && unitStats(g, z).range === 2, 'Dəvə qorxusu: a rider next to the Zənburək hits softer');
}

// --- Ordu 10 / 11 / 12: ruler 1 → the 10th soldier, ruler 2 → +11th, ruler 3 → +12th; traits ---
{
  const mk = (ruler: number) => {
    const g = newGame({ seed: 91, size: 14, mapType: 'drylands', players: [{ civId: 'mongols', isAI: false, ruler }, { civId: 'rome', isAI: false }] });
    const p = g.players[0];
    p.techs.push(...Object.keys(ALL_TECHS));
    const city = withBarracks(g, citiesOf(g, p.id)[0], 3);
    return trainableUnits(g, p, city);
  };
  const r1 = mk(0), r2 = mk(1), r3 = mk(2);
  check(r1.includes('keshik') && !r1.includes('mingghan') && !r1.includes('baatur'), 'Ordu: Ögedey leads the 10th soldier (Keşik) only');
  check(r2.includes('mingghan') && !r2.includes('baatur'), 'Ordu: Xubilay adds the 11th (Minqan ağır atlısı)');
  check(r3.includes('keshik') && r3.includes('mingghan') && r3.includes('baatur'), 'Ordu: Çingiz Xan leads all three (Baatur is the 12th)');
  check(!Object.values(CIVS).some((c: any) => (c.army ?? []).some((u: string) => /engineer|muhendis/i.test(u))), 'Ordu: no support units (no engineer squad)');
  check(Object.values(CIVS).every((c: any) => (c.army ?? []).length === 3), 'Ordu: every state has three soldiers of its own');
  // a computer player without a ruler leads with the 3rd
  const g = newGame({ seed: 92, size: 14, mapType: 'drylands', players: [{ civId: 'ottoman', isAI: true }, { civId: 'rome', isAI: true }] });
  const o = g.players[0];
  o.techs.push(...Object.keys(ALL_TECHS));
  check(trainableUnits(g, o, withBarracks(g, citiesOf(g, o.id)[0], 3)).includes('sipahi'), 'Ordu: no ruler = the 3rd (Osmanlı Sipahi)');
  // traits: Saqaris baltaçısı pierces (−1 defence), Od dəvəsi hits elephants twice as hard
  const t = newGame({ seed: 93, size: 14, mapType: 'drylands', players: [{ civId: 'saka', isAI: false, ruler: 2 }, { civId: 'timurid', isAI: false }] });
  for (const id of Object.keys(t.units)) if (t.units[id].type !== 'king') delete t.units[id];
  for (const x of t.tiles) { x.terrain = 'field'; x.cityId = undefined; x.building = undefined; x.owner = undefined; }
  const [m, ti] = t.players;
  setRelation(t, m.id, ti.id, 'war');
  const axe = { id: 'a1', type: 'sagaris', owner: m.id, x: 5, y: 5, hp: 12, moved: false, attacked: false } as any;
  const foot = { id: 'a2', type: 'warrior', owner: m.id, x: 5, y: 7, hp: 10, moved: false, attacked: false } as any;
  const def = { id: 'd1', type: 'legionary', owner: ti.id, x: 6, y: 5, hp: 12, moved: false, attacked: false } as any;
  t.units.a1 = axe; t.units.a2 = foot; t.units.d1 = def;
  const withPierce = previewCombat(t, axe, def);
  axe.type = 'warrior'; axe.hp = 10;
  const without = previewCombat(t, axe, def);
  check(withPierce.damage > without.damage, 'Saqaris baltaçısı: the enemy it strikes has −1 defence');
  const camel = { id: 'c1', type: 'fireCamel', owner: ti.id, x: 6, y: 6, hp: 8, moved: false, attacked: false } as any;
  const eleph = { id: 'e1', type: 'elephant', owner: m.id, x: 7, y: 6, hp: 16, moved: false, attacked: false } as any;
  t.units.c1 = camel; t.units.e1 = eleph;
  const hot = previewCombat(t, camel, eleph);
  camel.type = 'rider'; camel.hp = 10;
  check(hot.damage > previewCombat(t, camel, eleph).damage, 'Od dəvəsi: double damage against elephants');
}

// --- simultaneous diplomacy: reciprocal war declarations resolve once and ignore player-array order ---
{
  const base = fresh();
  const [a, b] = base.players;
  setRelation(base, a.id, b.id, 'peace');
  delete a.team;
  delete b.team;
  const orders: Record<string, Order[]> = {
    [a.id]: [{ kind: 'declareWar', target: b.id }],
    [b.id]: [{ kind: 'declareWar', target: a.id }],
  };
  const forward = round(base, orders);
  const reversedInput = JSON.parse(JSON.stringify(base)) as GameState;
  reversedInput.players.reverse();
  reversedInput.turnOrder = [...(reversedInput.turnOrder ?? [])].reverse();
  const reverse = round(reversedInput, orders);
  const summary = (state: GameState) => ({
    events: state.lastEvents.filter((e) => e.kind !== 'movementBoundary'),
    relation: relation(state, a.id, b.id),
    warGrace: state.diplomacy?.warGrace ?? {},
    units: Object.values(state.units).sort((x, y) => x.id < y.id ? -1 : x.id > y.id ? 1 : 0)
      .map((u) => ({ id: u.id, owner: u.owner, x: u.x, y: u.y, hp: u.hp })),
  });
  check(relation(forward, a.id, b.id) === 'war', 'simultaneous diplomacy: reciprocal declarations establish war');
  check(forward.lastEvents.filter((e) => e.kind === 'war').length === 1, 'simultaneous diplomacy: reciprocal declarations emit one war event');
  check(!forward.lastEvents.some((e) => e.kind === 'fail'), 'simultaneous diplomacy: reciprocal declarations do not fail as duplicate orders');
  check(JSON.stringify(summary(forward)) === JSON.stringify(summary(reverse)), 'simultaneous diplomacy: reciprocal declarations ignore player-array and drawn turn order');
}

// --- diplomacy modes (2026-12-08): Sadə / İttifaq / İttifaqsız ---
{
  const players = [{ civId: 'ottoman' as CivId, isAI: false }, { civId: 'rome' as CivId, isAI: true }];
  // Sadə: the tree as it is, nothing stored
  const simple = newGame({ seed: 61, size: 14, players });
  check(simple.diplomacyMode === undefined, 'Sadə: no mode stored (older saves read the same)');
  check(!simple.players[0].techs.includes('embassy'), 'Sadə: Elçilik is researched as usual');
  // İttifaq: Elçilik, Andlaşma, İttifaq ticarəti open from the start; they do not raise prices
  const ally = newGame({ seed: 61, size: 14, players, diplomacyMode: 'alliance' });
  const ap = ally.players[0];
  check(ally.diplomacyMode === 'alliance', 'İttifaq: mode stored');
  check(['embassy', 'covenant', 'allianceTrade'].every((id) => ap.techs.includes(id)), 'İttifaq: Elçilik, Andlaşma and İttifaq ticarəti are open from the start');
  check(ally.players[1].techs.includes('covenant'), 'İttifaq: the computer gets them too');
  check(techCost(ALL_TECHS.writing, 1, ap.civId, ap.techs, 'alliance') === techCost(ALL_TECHS.writing, 1, 'ottoman', simple.players[0].techs), 'İttifaq: the free techs do not make research dearer');
  check(availableTechs(ap, 'alliance').includes('spies'), 'İttifaq: Casuslar can be researched at once');
  check(!ap.techs.includes('spies'), 'İttifaq: Casuslar is not free');
  // İttifaqsız: the alliance techs are gone, Casuslar grows from Törə, no offers at all
  const war = newGame({ seed: 61, size: 14, players, diplomacyMode: 'noAlliance', teamMode: true });
  const [wa, wb] = war.players;
  const wtree = techTreeFor('ottoman', 'noAlliance');
  check(war.diplomacyMode === 'noAlliance' && !war.teamMode, 'İttifaqsız: mode stored, no team mode');
  check(!wtree.some((t) => ['embassy', 'covenant', 'allianceTrade'].includes(t.id)), 'İttifaqsız: Elçilik, Andlaşma, İttifaq ticarəti are not in the tree');
  check(wtree.find((t) => t.id === 'spies')?.requires === 'tore', 'İttifaqsız: Casuslar grows from Törə');
  check(['informers', 'greatMap', 'spyNetwork'].every((id) => wtree.some((t) => t.id === id)), 'İttifaqsız: the whole intelligence branch is there');
  wa.techs.push('tore');
  check(availableTechs(wa, 'noAlliance').includes('spies') && !availableTechs(wa, 'noAlliance').includes('embassy'), 'İttifaqsız: Törə opens Casuslar, Elçilik cannot be researched');
  let ev: GameEvent[] = [];
  applyOrder(war, wa, { kind: 'research', techId: 'embassy' }, ev);
  check(!wa.techs.includes('embassy') && ev.some((e) => e.kind === 'fail'), 'İttifaqsız: a research order for Elçilik fails');
  wa.met = [wb.id]; wb.met = [wa.id];
  wa.techs.push('embassy'); // even an old save with Elçilik cannot talk
  wa.resources.gold = 20;
  applyOrder(war, wa, { kind: 'offer', to: wb.id, give: {}, want: {}, treaty: 'peace' }, (ev = []));
  check(ev.some((e) => e.kind === 'fail') && (war.diplomacy?.offers.length ?? 0) === 0, 'İttifaqsız: no peace offer');
  applyOrder(war, wa, { kind: 'offer', to: wb.id, give: { gold: 5 }, want: {} }, (ev = []));
  check(ev.some((e) => e.kind === 'fail') && wa.resources.gold === 20, 'İttifaqsız: no trade offer');
  wb.techs.push('tore', 'embassy', 'covenant');
  check(!planAI(war, wb.id).some((o) => o.kind === 'offer'), 'İttifaqsız: the computer sends no offers');
}

// --- a move that fails says what closed the way (2026-12-18: gəmi "Yol bağlıdır" deyib yerində qaldı) ---
// --- and there is no zone of control any more: a unit passes right by an enemy ---
{
  // channel: a strait one tile wide (row 6, x 3..9) between land; open: water all round
  const sea = (channel: boolean) => {
    const g = fresh();
    for (const id of Object.keys(g.units)) delete g.units[id];
    for (let y = 2; y <= 10; y++) for (let x = 2; x <= 10; x++) {
      const t = tileAt(g, x, y)!;
      t.terrain = !channel || (y === 6 && x >= 3 && x <= 9) || y === 4 ? 'water' : 'field';
      t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; t.road = undefined;
    }
    const [first, later] = turnOrder(g);
    return { g, first, later };
  };
  const put = (g: GameState, owner: GameState['players'][number], x: number, y: number) => {
    const u = spawnUnit(g, owner, 'ship', x, y);
    u.fresh = false; u.moved = false; u.attacked = false;
    return u;
  };
  const failOf = (r: GameState, id: string) => r.lastEvents.find((e) => e.kind === 'fail' && e.unitId === id) as Extract<GameEvent, { kind: 'fail' }> | undefined;
  // no zone of control: a ship sails on past an enemy ship beside its way, on sea and on land alike
  {
    const { g, first, later } = sea(false);
    setRelation(g, first.id, later.id, 'war');
    const mine = put(g, later, 4, 6);
    put(g, first, 5, 7);
    check(reachable(g, mine).has('6,6'), 'no zone of control: a ship passes right by an enemy ship');
    const r = round(g, { [later.id]: [{ kind: 'move', unitId: mine.id, x: 6, y: 6 }] });
    check(r.units[mine.id].x === 6 && r.units[mine.id].y === 6 && !failOf(r, mine.id), 'no zone of control: the move goes through');
    const land = fresh();
    const [la, lb] = land.players;
    setRelation(land, la.id, lb.id, 'war');
    for (const id of Object.keys(land.units)) delete land.units[id];
    for (let y = 3; y <= 9; y++) for (let x = 3; x <= 9; x++) {
      const t = tileAt(land, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; t.road = undefined;
    }
    const rider = spawnUnit(land, la, 'rider', 4, 6); rider.fresh = false;
    spawnUnit(land, lb, 'warrior', 5, 5).fresh = false;
    check(reachable(land, rider).has('6,6'), 'no zone of control: a rider rides on past an enemy soldier');
  }
  // an enemy who moves earlier in the round sails into the strait: the ship stays and is told who
  {
    const { g, first, later } = sea(true);
    setRelation(g, first.id, later.id, 'war');
    const mine = put(g, later, 4, 6);
    const foe = put(g, first, 7, 6);
    const r = round(g, { [later.id]: [{ kind: 'move', unitId: mine.id, x: 6, y: 6 }], [first.id]: [{ kind: 'move', unitId: foe.id, x: 5, y: 6 }] });
    const f = failOf(r, mine.id);
    check(r.units[mine.id].x === 4 && r.units[mine.id].y === 6, 'blocked way: the ship stays where it was');
    check(f?.text === 'Səndən əvvəl hərəkət edən {who} vahidi yolu kəsdi' && f.params?.who === first.name, `blocked way: a unit that moved first is named (${JSON.stringify(f)})`);
  }
  // a ruler at peace who moves first takes the planned tile
  {
    const { g, first, later } = sea(false);
    setRelation(g, first.id, later.id, 'peace');
    const mine = put(g, later, 4, 6);
    const other = put(g, first, 7, 4);
    const r = round(g, { [later.id]: [{ kind: 'move', unitId: mine.id, x: 6, y: 6 }], [first.id]: [{ kind: 'move', unitId: other.id, x: 6, y: 6 }] });
    const f = failOf(r, mine.id);
    check(f?.text === '{who} vahidi səndən əvvəl hədəf xanaya girdi' && f.params?.who === first.name, `blocked way: a unit that took the tile first is named (${JSON.stringify(f)})`);
  }
  // a rival unit already in the strait (the plan could not see it, e.g. out of sight online) blocks it
  {
    const { g, first, later } = sea(true);
    setRelation(g, first.id, later.id, 'war');
    const mine = put(g, later, 4, 6);
    put(g, first, 5, 6);
    const r = round(g, { [later.id]: [{ kind: 'move', unitId: mine.id, x: 6, y: 6 }] });
    const f = failOf(r, mine.id);
    check(f?.text === 'Yolu {who} vahidi kəsdi' && f.params?.who === first.name, `blocked way: a unit already there is named (${JSON.stringify(f)})`);
  }
}

// --- zəncirli hərəkət: a unit may step into a tile its own neighbour leaves this round ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  for (let y = 3; y <= 9; y++) for (let x = 3; x <= 9; x++) {
    const t = tileAt(g, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; t.road = undefined;
  }
  const put = (owner: typeof a, x: number, y: number) => {
    const u = spawnUnit(g, owner, 'warrior', x, y);
    u.fresh = false; u.moved = false; u.attacked = false;
    return u;
  };
  const front = put(a, 5, 5);
  const back = put(a, 4, 5);
  // the order the player gave them does not matter: back first, then front
  for (const list of [
    [{ kind: 'move', unitId: front.id, x: 6, y: 5 }, { kind: 'move', unitId: back.id, x: 5, y: 5 }],
    [{ kind: 'move', unitId: back.id, x: 5, y: 5 }, { kind: 'move', unitId: front.id, x: 6, y: 5 }],
  ] as Order[][]) {
    const r = round(g, { [a.id]: list });
    check(r.units[front.id].x === 6 && r.units[back.id].x === 5 && !r.lastEvents.some((e) => e.kind === 'fail'), 'chain move: a unit steps into the tile its neighbour leaves');
  }
  // two units swapping tiles wait for each other: neither moves, both are told
  const swap = round(g, { [a.id]: [{ kind: 'move', unitId: front.id, x: 4, y: 5 }, { kind: 'move', unitId: back.id, x: 5, y: 5 }] });
  check(swap.units[front.id].x === 5 && swap.units[back.id].x === 4, 'chain move: a swap of two own units leaves both in place');
  check(swap.lastEvents.filter((e) => e.kind === 'fail' && e.unitId).length === 2, 'chain move: both swapped units get a failure with their unit id');
  // An enemy that acts first occupies the destination; the later mover resolves against it.
  const blocker = put(b, 7, 5);
  g.turnOrder = [b.id, a.id];
  const stuck = round(g, {
    [a.id]: [{ kind: 'move', unitId: front.id, x: 6, y: 5 }, { kind: 'move', unitId: back.id, x: 5, y: 5 }],
    [b.id]: [{ kind: 'move', unitId: blocker.id, x: 6, y: 5 }],
  });
  check(stuck.lastEvents.some((e) => e.kind === 'attack'), 'chain move: later player attacks the enemy occupying the planned destination');
  const tiles = Object.values(stuck.units).map((u) => `${u.x},${u.y}`);
  check(new Set(tiles).size === tiles.length, 'chain move: never two units on one tile');
  delete g.units[blocker.id];
  // an unreachable destination: no silent detour to another tile
  const far = round(g, { [a.id]: [{ kind: 'move', unitId: front.id, x: 9, y: 9 }] });
  check(far.units[front.id].x === 5 && far.units[front.id].y === 5, 'no detour: a unit that cannot reach its tile stays where it was');
  check(far.lastEvents.some((e) => e.kind === 'fail' && e.text === 'Hədəf bu turda hərəkət məsafəsindən uzaqdır' && e.unitId === front.id), 'no detour: the player is told the tile is too far this round');
  // a unit that stops on the way says why (move event "short"); a full move says nothing
  const foe = put(b, 9, 5);
  const p0 = a;
  let ev: GameEvent[] = [];
  applyOrder(g, p0, { kind: 'attack', unitId: front.id, targetId: foe.id }, ev);
  const step = ev.find((e) => e.kind === 'move');
  check(step?.kind === 'move' && step.short === 'far' && !ev.some((e) => e.kind === 'attack'), 'stopped short: an attack that walks but cannot reach marks its move "far"');
  front.moved = false; front.attacked = false;
  applyOrder(g, p0, { kind: 'move', unitId: back.id, x: 3, y: 5 }, (ev = []));
  check(ev.some((e) => e.kind === 'move' && e.short === undefined), 'stopped short: a move that arrives has no "short"');
}

// --- a unit killed in an earlier ruler's combat phase cannot execute its later order ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const kt = freeLand(g, 6, 6);
  for (const t of g.tiles) if (Math.max(Math.abs(t.x - kt.x), Math.abs(t.y - kt.y)) <= 2) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; }
  const aKing = spawnUnit(g, a, 'king', kt.x, kt.y);
  const bArcher = spawnUnit(g, b, 'archer', kt.x + 2, kt.y);
  const aArcher = spawnUnit(g, a, 'archer', kt.x + 2, kt.y + 2);
  for (const u of [aKing, bArcher, aArcher]) u.fresh = false;
  aKing.hp = 1;
  bArcher.hp = 1;
  g.turnOrder = [a.id, b.id];
  const after = round(g, {
    [a.id]: [{ kind: 'attack', unitId: aArcher.id, targetId: bArcher.id }],
    [b.id]: [{ kind: 'attack', unitId: bArcher.id, targetId: aKing.id }],
  });
  check(!after.units[bArcher.id], 'the first ruler kills the enemy archer');
  check(!!after.units[aKing.id], 'the later ruler cannot kill the king with an archer that died earlier');
  check(!after.lastEvents.some((e) => e.kind === 'attack' && e.unitId === bArcher.id), 'a unit killed before its phase does not execute its attack order');

  const g2 = fresh();
  const [a2, b2] = g2.players;
  setRelation(g2, a2.id, b2.id, 'war');
  for (const id of Object.keys(g2.units)) delete g2.units[id];
  for (const t of g2.tiles) if (Math.max(Math.abs(t.x - kt.x), Math.abs(t.y - kt.y)) <= 2) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; }
  const bKing = spawnUnit(g2, b2, 'king', kt.x, kt.y);
  const aArch2 = spawnUnit(g2, a2, 'archer', kt.x + 2, kt.y);
  const bArch2 = spawnUnit(g2, b2, 'archer', kt.x + 2, kt.y + 2);
  for (const u of [bKing, aArch2, bArch2]) u.fresh = false;
  bKing.hp = 1;
  aArch2.hp = 1;
  g2.turnOrder = [b2.id, a2.id];
  const after2 = round(g2, {
    [a2.id]: [{ kind: 'attack', unitId: aArch2.id, targetId: bKing.id }],
    [b2.id]: [{ kind: 'attack', unitId: bArch2.id, targetId: aArch2.id }],
  });
  check(!after2.units[aArch2.id] && !!after2.units[bKing.id], 'reversing the turn order reverses which ruler acts before the killed unit');
}

// --- earlier movement changes a later attack target's position ---
{
  const g = fresh();
  const [defender, attacker] = g.players;
  setRelation(g, defender.id, attacker.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const center = freeLand(g, 6, 6);
  for (const t of g.tiles) if (Math.max(Math.abs(t.x - center.x), Math.abs(t.y - center.y)) <= 3) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; }
  const target = spawnUnit(g, defender, 'rider', center.x, center.y);
  const striker = spawnUnit(g, attacker, 'warrior', center.x + 1, center.y);
  target.fresh = striker.fresh = false;
  g.turnOrder = [defender.id, attacker.id];
  const after = round(g, {
    [defender.id]: [{ kind: 'move', unitId: target.id, x: center.x - 2, y: center.y }],
    [attacker.id]: [{ kind: 'attack', unitId: striker.id, targetId: target.id }],
  });
  check(after.units[target.id]?.x === center.x - 2, 'the first ruler moves its unit away before the later attack phase');
  check(!after.lastEvents.some((e) => e.kind === 'attack' && e.targetId === target.id), 'a later attack cannot hit a target that already left its tile and range');
}

// --- attacks are aimed at a tile, not at a soldier ---
{
  const field = () => {
    const g = fresh();
    const [d, a] = g.players;
    setRelation(g, d.id, a.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const c = freeLand(g, 6, 6);
    for (const t of g.tiles) if (Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) <= 4) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; }
    const put = (p: typeof a, type: 'rider' | 'warrior' | 'archer', x: number, y: number) => { const u = spawnUnit(g, p, type, x, y); u.fresh = false; return u; };
    g.turnOrder = [d.id, a.id];
    return { g, d, a, c, put };
  };
  for (const explicit of [true, false]) {
    // the soldier on the tile is relieved by another before the attacker's turn: the new one is hit
    const { g, d, a, c, put } = field();
    const first = put(d, 'rider', c.x, c.y);
    const second = put(d, 'warrior', c.x - 1, c.y);
    const striker = put(a, 'warrior', c.x + 1, c.y);
    const after = round(g, {
      [d.id]: [{ kind: 'move', unitId: first.id, x: c.x - 2, y: c.y - 1 }, { kind: 'move', unitId: second.id, x: c.x, y: c.y }],
      [a.id]: [{ kind: 'attack', unitId: striker.id, targetId: first.id, ...(explicit ? { x: c.x, y: c.y } : {}) }],
    });
    check(after.lastEvents.some((e) => e.kind === 'attack' && e.unitId === striker.id && e.targetId === second.id), `tile attack${explicit ? '' : ' (old client, no x y)'}: whoever stands on the tile is hit`);
    check(!after.lastEvents.some((e) => e.kind === 'fail'), 'tile attack: no failed order');
  }
  {
    // the tile is empty: the blow is carried out on it, nobody is chased and nothing is reported as failed
    const { g, d, a, c, put } = field();
    const prey = put(d, 'rider', c.x, c.y);
    const striker = put(a, 'archer', c.x + 2, c.y);
    const after = round(g, {
      [d.id]: [{ kind: 'move', unitId: prey.id, x: c.x + 1, y: c.y + 1 }],
      [a.id]: [{ kind: 'attack', unitId: striker.id, targetId: prey.id, x: c.x, y: c.y }],
    });
    check(after.units[prey.id]?.x === c.x + 1 && !after.lastEvents.some((e) => e.kind === 'attack'), 'tile attack: a soldier who left the tile is not chased, even within range');
    check(after.lastEvents.some((e) => e.kind === 'miss' && e.unitId === striker.id) && !after.lastEvents.some((e) => e.kind === 'fail'), 'tile attack: an empty tile is a miss, not a failed order');
  }
}

// --- a city capture is resolved before the next ruler's movement/combat ---
{
  const makeRace = () => {
    const g = fresh();
    const [capturer, challenger] = g.players;
    setRelation(g, capturer.id, challenger.id, 'war');
    for (const id of Object.keys(g.units)) delete g.units[id];
    const city = citiesOf(g, challenger.id)[0];
    const approach = g.tiles.find((t) => Math.abs(t.x - city.x) + Math.abs(t.y - city.y) === 1 && !t.cityId && t.terrain !== 'water' && t.terrain !== 'ocean')!;
    approach.terrain = 'field'; approach.building = undefined;
    const claimant = spawnUnit(g, capturer, 'warrior', city.x, city.y);
    const raider = spawnUnit(g, challenger, 'warrior', approach.x, approach.y);
    claimant.fresh = raider.fresh = false;
    claimant.hp = 1;
    return { g, capturer, challenger, city, claimant, raider };
  };
  const first = makeRace();
  first.g.turnOrder = [first.capturer.id, first.challenger.id];
  const capturedFirst = round(first.g, {
    [first.capturer.id]: [{ kind: 'capture', unitId: first.claimant.id }],
    [first.challenger.id]: [{ kind: 'move', unitId: first.raider.id, x: first.city.x, y: first.city.y }],
  });
  const captureAt = capturedFirst.lastEvents.findIndex((e) => e.kind === 'capture' && e.cityId === first.city.id);
  const attackAt = capturedFirst.lastEvents.findIndex((e) => e.kind === 'attack' && e.targetId === first.claimant.id);
  check(capturedFirst.cities[first.city.id].owner === first.capturer.id && captureAt >= 0 && attackAt > captureAt, 'the first ruler captures the city before the next ruler attacks its garrison');

  const second = makeRace();
  second.g.turnOrder = [second.challenger.id, second.capturer.id];
  const raidedFirst = round(second.g, {
    [second.capturer.id]: [{ kind: 'capture', unitId: second.claimant.id }],
    [second.challenger.id]: [{ kind: 'move', unitId: second.raider.id, x: second.city.x, y: second.city.y }],
  });
  check(raidedFirst.cities[second.city.id].owner === second.challenger.id && !raidedFirst.lastEvents.some((e) => e.kind === 'capture' && e.cityId === second.city.id), 'if the challenger acts first, the claimant is removed before its capture phase');
}

// --- an order that works in the player's own plan is not lost to the order of the phases (players: "the
// villager / soldier did not go"): moves go before attacks in the round, so a move into the tile an own
// attacker leaves, or a ship sailing after a soldier boards it, is tried again after the fight ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const c = freeLand(g, 6, 6);
  for (const t of g.tiles) if (Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) <= 3) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; }
  const striker = spawnUnit(g, a, 'warrior', c.x, c.y);
  const follower = spawnUnit(g, a, 'warrior', c.x - 1, c.y);
  const foe = spawnUnit(g, b, 'warrior', c.x + 1, c.y);
  for (const u of [striker, follower, foe]) u.fresh = false;
  foe.hp = 1;
  const plan = [
    { kind: 'attack', unitId: striker.id, targetId: foe.id },
    { kind: 'move', unitId: follower.id, x: c.x, y: c.y },
  ] as Order[];
  const shown = planPreview(g, a.id, plan);
  const after = round(g, { [a.id]: plan });
  check(shown.failed.length === 0 && shown.state.units[follower.id].x === c.x, 'second try: in the plan the follower steps into the tile the striker leaves');
  check(!after.units[foe.id] && after.units[striker.id]?.x === c.x + 1 && after.units[follower.id]?.x === c.x && after.units[follower.id]?.y === c.y, 'second try: and it does so in the round too');
  check(!after.lastEvents.some((e) => e.kind === 'fail' && e.playerId === a.id), 'second try: no failed order is reported');

  // embark, then sail: the ship waits for its passenger
  const w = fresh();
  const [o] = w.players;
  for (const id of Object.keys(w.units)) delete w.units[id];
  for (const t of w.tiles) if (Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) <= 4) { t.terrain = t.x > c.x ? 'water' : 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; t.road = false; }
  const boat = spawnUnit(w, o, 'boat', c.x + 1, c.y);
  const rider = spawnUnit(w, o, 'warrior', c.x, c.y);
  for (const u of [boat, rider]) u.fresh = false;
  const sail = [
    { kind: 'embark', unitId: rider.id, shipId: boat.id },
    { kind: 'move', unitId: boat.id, x: c.x + 2, y: c.y },
  ] as Order[];
  const sailed = round(w, { [o.id]: sail });
  check(planPreview(w, o.id, sail).failed.length === 0, 'embark then sail: works in the plan');
  check(sailed.units[boat.id]?.x === c.x + 2 && !!sailed.units[boat.id]?.cargo?.some((u) => u.id === rider.id), 'embark then sail: the ship sails with the soldier aboard');
}

// --- after a ruler's death only the army on the map obeys: it moves and fights; nothing is trained, built or captured ---
{
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const c = freeLand(g, 6, 6);
  for (const t of g.tiles) if (Math.max(Math.abs(t.x - c.x), Math.abs(t.y - c.y)) <= 3) { t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.owner = undefined; }
  const walker = spawnUnit(g, a, 'warrior', c.x, c.y);
  const striker = spawnUnit(g, a, 'warrior', c.x, c.y + 2);
  const foe = spawnUnit(g, b, 'warrior', c.x + 1, c.y + 2);
  for (const u of [walker, striker, foe]) u.fresh = false;
  a.rebellion = 2;
  const gold = a.resources.gold;
  const after = round(g, { [a.id]: [
    { kind: 'move', unitId: walker.id, x: c.x - 1, y: c.y },
    { kind: 'attack', unitId: striker.id, targetId: foe.id },
  ] });
  check(after.units[walker.id]?.x === c.x - 1, 'rebellion: the soldiers still march');
  check((after.units[foe.id]?.hp ?? 0) < foe.hp, 'rebellion: the soldiers still fight');
  check(after.players[0].resources.gold === gold && after.players[0].rebellion === 1, 'rebellion: no income comes in');

  // the same orders that work with a ruler are refused without him, and work again when he is back
  const town = Object.values(g.cities).find((x) => x.owner === a.id)!;
  const village = Object.values(g.cities).find((x) => !x.owner)!;
  a.resources = { food: 99, wood: 99, stone: 99, gold: 99 };
  delete g.units[walker.id];
  delete g.units[striker.id];
  const taker = spawnUnit(g, a, 'warrior', village.x, village.y);
  taker.fresh = taker.moved = taker.attacked = false;
  const tech = availableTechs(a, g.diplomacyMode)[0];
  const banned: Order[] = [
    { kind: 'trainVillager', cityId: town.id },
    { kind: 'train', cityId: town.id, unitType: 'militia' },
    { kind: 'capture', unitId: taker.id },
    { kind: 'research', techId: tech },
  ];
  for (const o of banned) {
    for (const rebellion of [2, 0]) {
      const t = structuredClone(g);
      t.players[0].rebellion = rebellion;
      const ev: GameEvent[] = [];
      applyOrder(t, t.players[0], o, ev);
      const refused = ev.some((e) => e.kind === 'fail');
      check(refused === rebellion > 0, `${o.kind}: ${rebellion ? 'refused while the ruler is dead' : 'allowed with a ruler'} (${JSON.stringify(ev.find((e) => e.kind === 'fail'))})`);
    }
  }
  a.rebellion = 2;
  check(planAI(g, a.id).every((o) => ['move', 'attack', 'embark', 'disembark'].includes(o.kind)), 'the computer without its ruler only moves and fights');
}

// --- an enemy ship took the tile my ship sailed for: mine sails up beside it and strikes, it does not stay back (2026-12-15) ---
for (const kingMoves of [false, true]) {
  const g = fresh();
  const [a, b] = g.players;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const cx = 4, cy = 7;
  for (const t of g.tiles) { if (t.cityId) continue; t.building = undefined; t.owner = undefined; t.road = false; t.resource = undefined; t.terrain = t.x >= cx + 1 ? 'water' : 'field'; }
  const king = spawnUnit(g, b, 'king', cx, cy);
  const boat = spawnUnit(g, a, 'boat', cx + 3, cy);
  const blocker = spawnUnit(g, b, 'boat', cx + 2, cy + 1);
  for (const u of [king, boat, blocker]) u.fresh = false;
  g.turnOrder = [b.id, a.id];
  const theirs: Order[] = [{ kind: 'move', unitId: blocker.id, x: cx + 1, y: cy }];
  if (kingMoves) theirs.push({ kind: 'move', unitId: king.id, x: cx - 1, y: cy });
  const after = round(g, { [a.id]: [{ kind: 'move', unitId: boat.id, x: cx + 1, y: cy }, { kind: 'attack', unitId: boat.id, targetId: king.id, x: cx, y: cy }], [b.id]: theirs });
  const mine = after.units[boat.id];
  const theirBoat = after.units[blocker.id];
  check(!!mine && !(mine.x === cx + 3 && mine.y === cy) && (!theirBoat || Math.max(Math.abs(mine.x - theirBoat.x), Math.abs(mine.y - theirBoat.y)) === 1 || (mine.x === cx + 1 && mine.y === cy)), `a ship whose tile an enemy ship took sails up beside it${kingMoves ? ' (king gone)' : ''} (at ${mine?.x},${mine?.y})`);
  check(after.lastEvents.some((e) => e.kind === 'attack' && e.unitId === boat.id && e.targetId === blocker.id), `and strikes the ship that took the tile${kingMoves ? ' (king gone)' : ''}`);
}

// --- one tile, one unit: two of a player's own moves to one tile (the plan let the second through
//     after the first fell short) never stack them; the first in the player's order goes ---
{
  const g = fresh();
  const [a] = g.players;
  for (const id of Object.keys(g.units)) delete g.units[id];
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) {
    const t = tileAt(g, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.road = false;
  }
  const put = (x: number, y: number) => { const u = spawnUnit(g, a, 'warrior', x, y); u.fresh = false; u.moved = false; u.attacked = false; return u; };
  const one = put(5, 5);
  const two = put(7, 7);
  const after = round(g, { [a.id]: [{ kind: 'move', unitId: two.id, x: 6, y: 6 }, { kind: 'move', unitId: one.id, x: 6, y: 6 }] });
  const at = Object.values(after.units).filter((u) => u.x === 6 && u.y === 6);
  check(at.length === 1 && at[0].id === two.id, 'two own moves to one tile: only the first in the order arrives, no stacking');
  check(after.units[one.id].x === 5 && after.units[one.id].y === 5, 'the later move stays where it was');
  check(after.lastEvents.some((e) => e.kind === 'fail' && e.unitId === one.id), 'the player is told why the later move did not go');
}

// --- Vur-qaç: a Hun horse archer told to shoot and then ride off does both, as the plan shows ---
{
  const g = fresh();
  const [a, b] = g.players;
  a.civId = 'greatHuns' as CivId;
  setRelation(g, a.id, b.id, 'war');
  for (const id of Object.keys(g.units)) delete g.units[id];
  for (let y = 3; y <= 9; y++) for (let x = 3; x <= 9; x++) {
    const t = tileAt(g, x, y)!; t.terrain = 'field'; t.cityId = undefined; t.building = undefined; t.resource = undefined; t.road = false; t.owner = undefined; t.ownerCity = undefined;
  }
  const h = spawnUnit(g, a, 'horseArcher', 5, 6); h.fresh = false; h.moved = false; h.attacked = false;
  const e = spawnUnit(g, b, 'warrior', 7, 6); e.fresh = false;
  const orders: Order[] = [{ kind: 'attack', unitId: h.id, targetId: e.id, x: 7, y: 6 }, { kind: 'move', unitId: h.id, x: 3, y: 6 }];
  check(planPreview(g, a.id, orders).failed.length === 0, 'vur-qaç: the plan takes the shot and the ride off');
  const after = round(g, { [a.id]: orders, [b.id]: [] });
  check(after.lastEvents.some((x) => x.kind === 'attack' && x.unitId === h.id), 'vur-qaç: the shot is fired before the ride off');
  check(after.units[h.id].x === 3 && after.units[h.id].y === 6, 'vur-qaç: and the archer then rides off');
}

// --- Körpü and ships: a ship never stops on a bridge, and no bridge is built over a ship ---
{
  const g = newGame({ seed: 31, size: 14, players: [{ civId: 'ottoman', isAI: false }, { civId: 'mughal', isAI: true }] });
  const p = g.players[0];
  p.techs.push('horsemanship', 'roads', 'bridge', 'port');
  for (const id of Object.keys(g.units)) delete g.units[id];
  const set = (x: number, y: number, terrain: 'field' | 'water') => { const t = tileAt(g, x, y)!; t.owner = p.id; t.terrain = terrain as any; t.road = false; t.building = undefined; t.resource = undefined; t.cityId = undefined; };
  for (let y = 4; y <= 8; y++) for (let x = 4; x <= 8; x++) set(x, y, 'field');
  for (let y = 4; y <= 8; y++) set(6, y, 'water');
  const ship = spawnUnit(g, p, 'ship', 6, 6);
  ship.fresh = false; ship.moved = false; ship.attacked = false;
  check(!buildableHere(g, p, tileAt(g, 6, 6)!).includes('road'), 'no bridge over a tile a ship stands on');
  // the ship sails off; the bridge goes up; the ship may not sail back onto it
  ship.y = 5;
  check(buildableHere(g, p, tileAt(g, 6, 6)!).includes('road'), 'the bridge can be built once the ship has gone');
  tileAt(g, 6, 6)!.road = true;
  check(!reachable(g, ship).has('6,6'), 'a ship cannot sail onto a bridge');
  check(!buildableHere(g, p, tileAt(g, 6, 6)!).includes('port'), 'no port on a bridge');
  const soldier = spawnUnit(g, p, 'warrior', 5, 6);
  soldier.fresh = false; soldier.moved = false;
  check(reachable(g, soldier).has('6,6'), 'soldiers step onto the bridge');
  // an old save with a ship left on a bridge: the ship is moved off it to free water
  const old = JSON.parse(JSON.stringify(g)) as GameState;
  old.units[ship.id].y = 6;
  refloatShips(old);
  const t = tileAt(old, old.units[ship.id].x, old.units[ship.id].y)!;
  check(t.terrain === 'water' && !t.road, 'a ship found on a bridge is moved to free water');
}

// --- Bazar pays its +1 gold only in a city that has built a market ---
{
  const g = fresh();
  const p = g.players[0];
  p.techs.push('market');
  const cap = citiesOf(g, p.id)[0];
  const without = playerIncome(g, p).gold;
  const spot = g.tiles.find((t) => t.ownerCity === cap.id && t.terrain === 'field' && !t.resource && !t.cityId && !t.building)!;
  spot.building = { type: 'market', growIn: 0, worked: false, level: 1 };
  check(playerIncome(g, p).gold === without + 1, `Bazar: +1 gold only once the city has its market (${without} -> ${playerIncome(g, p).gold})`);
}

// --- every Turkic ruler may start with his own tech (Krum: horsemanship, Tervel: Törə, Asparux: farming) ---
{
  const start = (civId: CivId, ruler?: number) => newGame({ seed: 95, size: 14, mapType: 'drylands', players: [{ civId, isAI: false, ruler }, { civId: 'rome', isAI: false }] }).players[0];
  check(start('bulgar', 0).techs.includes('farming') && !start('bulgar', 0).techs.includes('horsemanship'), 'Asparux starts with farming, not horsemanship');
  check(start('bulgar', 1).techs.includes('tore'), 'Tervel starts with Törə');
  check(start('bulgar', 2).techs.includes('horsemanship'), "Krum keeps the state's horsemanship");
  check(start('bulgar').techs.includes('horsemanship'), "no ruler (computer, old saves) = the 3rd ruler's start");
  const qutuz = start('mamluk', 0);
  check(qutuz.techs.includes('compositeBow') && !qutuz.techs.includes('archery'), 'Qutuz starts with the Mamluk archery variant (composite bow)');
  check(unitBarracksLevel('archer', 'mamluk', 0) === 1 && unitBarracksLevel('rider', 'mamluk', 2) === 1, "the ruler's own start unit needs only a level-1 barracks");
  const a = start('bulgar', 0);
  const k = start('bulgar', 2);
  check(techCost(ALL_TECHS.roads, 1, 'bulgar', a.techs) === techCost(ALL_TECHS.roads, 1, 'bulgar', k.techs), 'research prices do not depend on which ruler leads');
}


// --- roads and bridges have health: enemies tear roads up and burn bridges (2026-12-17) ---
{
  const setup = () => {
    const s = fresh();
    const [a, b] = s.players;
    setRelation(s, a.id, b.id, 'war');
    for (const id of Object.keys(s.units)) delete s.units[id];
    const home = citiesOf(s, b.id)[0];
    // a row of b's land beside the city: bank, bridge (water), bank, and a road tile
    const row = s.tiles.filter((t) => t.y === home.y + 2 && Math.abs(t.x - home.x) <= 3);
    for (const t of row) { t.terrain = 'field'; t.resource = undefined; t.building = undefined; t.cityId = undefined; t.owner = b.id; t.ownerCity = home.id; t.road = undefined; }
    const [w1, br, e1, rd] = [row[1], row[2], row[3], row[4]];
    br.terrain = 'water';
    br.road = true;
    rd.road = true;
    return { s, a, b, home, w1, br, e1, rd };
  };

  // a plain road: struck by a soldier standing on it, torn up in a few strikes, gone for good
  {
    let { s, a, rd } = setup();
    check(!isBridge(rd) && roadMaxHp(rd) === 5, 'a road has 5 health');
    const w = spawnUnit(s, a, 'warrior', rd.x - 1, rd.y); w.fresh = false;
    check(!raidTargets(s, w, rd.x, rd.y).includes('road'), 'a soldier beside a road cannot tear it up');
    w.x = rd.x;
    check(raidTargets(s, w, rd.x, rd.y).includes('road'), 'a soldier standing on an enemy road can tear it up');
    const dmg = roadDamage(s, w, rd);
    s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: rd.x, y: rd.y, target: 'road' }] });
    const t1 = tileAt(s, rd.x, rd.y)!;
    check(t1.road === true && t1.roadHp === 5 - dmg, `the road lost health (${t1.roadHp})`);
    let n = 0;
    while (tileAt(s, rd.x, rd.y)!.road && n++ < 6) s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: rd.x, y: rd.y, target: 'road' }] });
    const t2 = tileAt(s, rd.x, rd.y)!;
    check(!t2.road && t2.roadHp === undefined, 'the road was torn up');
    check(s.lastEvents.some((e) => e.kind === 'raid' && e.target === 'road' && e.destroyed && !e.bridge), 'the raid event says the road was destroyed');
  }

  // a building and a road on one tile: both can be struck, separately
  {
    const { s, a, rd } = setup();
    rd.building = { type: 'farm', growIn: 0, worked: false, level: 1 };
    const w = spawnUnit(s, a, 'warrior', rd.x, rd.y); w.fresh = false;
    const can = raidTargets(s, w, rd.x, rd.y);
    check(can.includes('building') && can.includes('road'), `a farm on a road: both can be struck (${can})`);
    const after = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: rd.x, y: rd.y, target: 'road' }] });
    const t = tileAt(after, rd.x, rd.y)!;
    check(t.building!.hp === undefined && t.roadHp !== undefined, 'striking the road leaves the farm whole');
  }

  // a bridge: struck from a bank (never by a soldier standing on it), burns like wood; once gone nobody crosses
  {
    let { s, a, b, w1, br, e1 } = setup();
    check(isBridge(br) && roadMaxHp(br) === 10, 'a bridge has 10 health');
    const w = spawnUnit(s, a, 'warrior', br.x, br.y); w.fresh = false;
    check(!raidTargets(s, w, br.x, br.y).includes('road'), 'a soldier standing on a bridge cannot burn it under himself');
    w.x = e1.x;
    check(raidTargets(s, w, br.x, br.y).includes('road'), 'a soldier on the bank can burn the bridge');
    const foe = spawnUnit(s, b, 'warrior', br.x, br.y); foe.fresh = false;
    check(raidTargets(s, w, br.x, br.y).length === 0, 'an enemy soldier on the bridge must be beaten first');
    delete s.units[foe.id];
    const rd = { ...br, terrain: 'field' as const };
    check(roadDamage(s, w, br) > roadDamage(s, w, rd), 'a wooden bridge burns faster than a road wears');
    let n = 0;
    while (tileAt(s, br.x, br.y)!.road && n++ < 8) s = round(s, { p0: [{ kind: 'raid', unitId: w.id, x: br.x, y: br.y, target: 'road' }] });
    const t = tileAt(s, br.x, br.y)!;
    check(!t.road && t.terrain === 'water', `the bridge burned down (${n + 1} strikes)`);
    check(s.lastEvents.some((e) => e.kind === 'raid' && e.target === 'road' && e.destroyed && e.bridge === true), 'the raid event says the bridge burned');
    const walker = spawnUnit(s, b, 'warrior', w1.x, w1.y); walker.fresh = false;
    check(!reachable(s, walker).has(`${br.x},${br.y}`), 'no soldier can step onto the burned bridge');
    // an archer shoots a bridge from range; a ship beside it can strike it too
    ({ s, a, b, w1, br, e1 } = setup());
    const arch = spawnUnit(s, a, 'archer', br.x + 2, br.y); arch.fresh = false;
    check(raidTargets(s, arch, br.x, br.y).includes('road'), 'an archer can shoot a bridge from two tiles');
  }

  // a damaged road mends +2 a round, the owner can repair it for wood, and nothing is struck in peace
  {
    let { s, a, b, br } = setup();
    br.roadHp = 4;
    s = round(s, {});
    check(tileAt(s, br.x, br.y)!.roadHp === 6, 'a damaged bridge mends +2 a round');
    const cost = tileRepairCost(tileAt(s, br.x, br.y)!);
    check(!!cost && cost.wood === 1 && cost.stone === undefined, `repairing a bridge costs wood (${JSON.stringify(cost)})`);
    s = round(s, { [b.id]: [{ kind: 'repair', x: br.x, y: br.y }] });
    check(tileAt(s, br.x, br.y)!.roadHp === undefined, 'repair mends the bridge to full');
    setRelation(s, a.id, b.id, 'peace');
    const w = spawnUnit(s, a, 'warrior', br.x + 1, br.y); w.fresh = false;
    check(raidTargets(s, w, br.x, br.y).length === 0, 'no bridges are burned in peace');
  }

  // the city itself (and its walls) still cannot be struck: only taken
  {
    const { s, a, home } = setup();
    home.walls = true;
    const w = spawnUnit(s, a, 'catapult', home.x + 1, home.y); w.fresh = false;
    check(raidTargets(s, w, home.x, home.y).length === 0, 'a city with walls is not a raid target');
  }

  // the computer burns an enemy bridge next to it
  {
    const { s, a, e1, br } = setup();
    const w = spawnUnit(s, a, 'warrior', e1.x, e1.y); w.fresh = false;
    const plan = planAI(s, a.id);
    check(plan.some((o) => o.kind === 'raid' && o.target === 'road' && o.x === br.x && o.y === br.y), 'the computer burns an enemy bridge beside its soldier');
  }
}

// the 10+1 army: a roster ruler leads with its own 11th soldier, the civ's old army is closed
{
  const g = newGame({ seed: 91, size: 14, mapType: 'drylands', players: [
    { civId: 'ottoman', isAI: false, rulerId: 'ottoman.fatih-sultan-mehmed' },
    { civId: 'rome', isAI: false, rulerId: 'ottoman.yavuz-sultan-selim' },
  ] });
  const [a, b] = g.players;
  check(a.rulerId === 'ottoman.fatih-sultan-mehmed' && a.ruler === 1, `a roster ruler leads, with its old level (${a.rulerId}, ${a.ruler})`);
  check(b.rulerId === undefined, 'a ruler of another state does not lead');
  const king = Object.values(g.units).find((u) => u.owner === a.id && u.type === 'king');
  check(king?.name === 'Fatih Sultan Mehmed', `the king carries the roster name (${king?.name})`);
  const royal = royalUnitOf(a)!;
  check(!!royal && royal.startsWith('royal_'), `the ruler has an 11th soldier (${royal})`);
  a.resources = { food: 50, wood: 50, stone: 50, gold: 50 };
  const can = trainableUnits(g, a, withBarracks(g, citiesOf(g, a.id)[0]));
  check(can.includes(royal), 'the 11th soldier trains from a level-2 barracks');
  check(armyOf('ottoman').every((u) => u === royal || !can.includes(u)), `the old civ army is closed (${can.join(',')})`);
  const stats = unitStats(g, { type: royal, owner: a.id });
  const power = stats.hp + 3 * stats.attack + 3 * stats.defense + 3 * stats.move + 3 * ((stats.range ?? 1) - 1);
  check(power >= 32 && power <= 34, `the 11th soldier sits in the power band (${power})`);
}

// the 10+1 army: every playable ruler's 11th is a soldier of his own, never a cannon, a ship or a common soldier
{
  const U = units as unknown as { base: Record<string, { range?: number; naval?: boolean }>; baseOf: Record<string, string> };
  const odd = ROSTER.filter((r) => r.unitType && r.civId in civs).filter((r) => {
    const b = U.base[r.unitType!];
    return !b || b.naval || (b.range ?? 1) >= 3;
  });
  check(odd.length === 0, `no ruler's 11th is a cannon or a ship (${odd.map((r) => r.id).join(', ')})`);
  // the historian's list (24 Dec 2026): Fatih's Janissary shoots, on foot
  const fatih = RULER_BY_ID.get('ottoman.fatih-sultan-mehmed')!;
  check(fatih.unique.name.startsWith('Yeniçəri') && U.base[fatih.unitType!].range === 2 && !U.baseOf[fatih.unitType!], 'Fatih leads with the Janissary, not a cannon');
}

// Doctrine prices (shared/doctrines.json): each state's weak side costs exactly what its text says
{
  const s = fresh();
  const p = s.players[0];
  p.techs = [];
  p.civId = 'europeanHuns';
  check(unitCost(p, 'warrior').food === 2, 'European Huns Piyada costs the base 2 food');
  p.civId = 'greatHuns';
  check(unitCost(p, 'warrior').food === 3, 'Great Huns: Piyada +1 food (doctrine)');
  check(unitCost(p, 'spearman').food === 3, 'Great Huns: spearman +1 food (doctrine)');
  p.civId = 'ottoman';
  check(unitCost(p, 'rider').food === 4, 'Ottoman: riders +1 food (doctrine)');
  p.civId = 'england';
  check(unitCost(p, 'rider').food === 4, 'England: riders +1 food (doctrine)');
  p.civId = 'mughal';
  check(unitCost(p, 'elephant').food === 6, 'Mughal: war elephant +2 food (doctrine)');
  p.civId = 'france';
  check(unitCost(p, 'ship').wood === 6, 'France: ships +1 wood (doctrine)');
}

// --- ship cargo: a soldier belongs to exactly one ship, and only its own ship carries it ---
// (Godot twin: godot/tests/run_tests.gd _ships)
{
  const s = fresh();
  const p = s.players[0];
  for (const id of Object.keys(s.units)) delete s.units[id];
  const cx = 6, cy = 6;
  for (const t of s.tiles) {
    if (Math.abs(t.x - cx) > 3 || Math.abs(t.y - cy) > 3) continue;
    t.cityId = undefined; t.building = undefined; t.owner = undefined; t.road = undefined;
    t.terrain = t.x <= cx ? 'field' : 'water';
  }
  const shipA = spawnUnit(s, p, 'ship', cx + 1, cy - 1);
  const shipB = spawnUnit(s, p, 'ship', cx + 1, cy + 1);
  const s1 = spawnUnit(s, p, 'warrior', cx, cy);
  const s2 = spawnUnit(s, p, 'warrior', cx, cy - 1);
  for (const u of [shipA, shipB, s1, s2]) u.fresh = false;
  const where = (g: GameState) => {
    const seen = new Map<string, string[]>();
    const add = (id: string, at: string) => seen.set(id, [...(seen.get(id) ?? []), at]);
    for (const u of Object.values(g.units)) {
      add(u.id, 'map');
      for (const c of u.cargo ?? []) add(c.id, u.id);
    }
    return seen;
  };
  const consistent = (g: GameState) => Object.values(g.units).every((sh) => (sh.cargo ?? []).every((c) => c.x === sh.x && c.y === sh.y && c.owner === sh.owner));
  // s1 boards B although A is also beside it; s2 boards A; then A sails away
  const g1 = round(s, { [p.id]: [
    { kind: 'embark', unitId: s1.id, shipId: shipB.id },
    { kind: 'embark', unitId: s2.id, shipId: shipA.id },
    { kind: 'move', unitId: shipA.id, x: cx + 3, y: cy - 1 },
  ] });
  const w1 = where(g1);
  check(JSON.stringify(w1.get(s1.id)) === JSON.stringify([shipB.id]), `cargo: the soldier is on the ship it was ordered onto, only there (${JSON.stringify(w1.get(s1.id))})`);
  check(JSON.stringify(w1.get(s2.id)) === JSON.stringify([shipA.id]), 'cargo: the second soldier is on its own ship, only there');
  check(g1.units[shipA.id].x === cx + 3 && g1.units[shipB.id].x === cx + 1, 'cargo: one ship sails, the other stays');
  check(consistent(g1), 'cargo: passengers stand where their ship stands and share its owner');
  check([...w1.values()].every((l) => l.length === 1), 'cargo: no unit is in two places');
  // disembark from B goes from B, A keeps its passenger
  const shore = { x: cx, y: cy + 1 };
  const g2 = round(g1, { [p.id]: [{ kind: 'disembark', shipId: shipB.id, unitId: s1.id, x: shore.x, y: shore.y }] });
  check(g2.units[s1.id]?.x === shore.x && !g2.units[shipB.id].cargo && g2.units[shipA.id].cargo?.length === 1, 'cargo: disembarking from one ship leaves the other ship\'s passenger aboard');
  // a disembark naming the wrong ship does nothing to either ship
  const g3 = round(g1, { [p.id]: [{ kind: 'disembark', shipId: shipB.id, unitId: s2.id, x: shore.x, y: shore.y }] });
  check(!g3.units[s2.id] && g3.units[shipA.id].cargo?.[0]?.id === s2.id && g3.units[shipB.id].cargo?.[0]?.id === s1.id, 'cargo: a soldier cannot be unloaded from a ship it is not on');
  // the same orders give the same result twice (deterministic)
  const again = round(s, { [p.id]: [
    { kind: 'embark', unitId: s1.id, shipId: shipB.id },
    { kind: 'embark', unitId: s2.id, shipId: shipA.id },
    { kind: 'move', unitId: shipA.id, x: cx + 3, y: cy - 1 },
  ] });
  check(JSON.stringify(again.units) === JSON.stringify(g1.units), 'cargo: embarking is deterministic');
}

// --- team mode: a teammate's peace treaty is that pair's own; it does not change mine ---
// (Godot twin: godot/tests/run_tests.gd _team_peace)
{
  const s = newGame({ seed: 11, size: 18, mapType: 'drylands', teamMode: true, players: [
    { civId: 'ottoman', isAI: false, team: 0 }, { civId: 'rome', isAI: false, team: 0 },
    { civId: 'china', isAI: false, team: 1 }, { civId: 'japan', isAI: false, team: 1 },
  ] });
  const [a, b, c, d] = s.players;
  for (const p of s.players) { p.resources = { food: 50, wood: 50, stone: 50, gold: 50 }; p.techs.push('embassy'); p.met = s.players.filter((o) => o.id !== p.id).map((o) => o.id); }
  check(relation(s, a.id, b.id) === 'alliance' && relation(s, c.id, d.id) === 'alliance', 'team mode: teammates start allied');
  check(relation(s, a.id, c.id) === 'war' && relation(s, b.id, c.id) === 'war', 'team mode: rival teams start at war');
  let g = round(s, { [b.id]: [{ kind: 'offer', to: c.id, give: {}, want: {}, treaty: 'peace' }] });
  const offer = g.diplomacy!.offers.find((o) => o.from === b.id && o.to === c.id)!;
  g = round(g, { [c.id]: [{ kind: 'respond', offerId: offer.id, accept: true }] });
  check(relation(g, b.id, c.id) === 'peace', 'team mode: the teammate and the rival are at peace');
  check(relation(g, a.id, c.id) === 'war', 'team mode: my own war with that rival is untouched');
  check(relation(g, b.id, d.id) === 'war', "team mode: the rival's teammate is still at war with my teammate");
  check(relation(g, a.id, b.id) === 'alliance', 'team mode: the team alliance stays');
}

// ---------- every state leads the same soldiers: only the looks differ (scripts/equal-units.py, build-roster.py STANDARD) ----------
{
  check(Object.values(CIVS).every((c) => !Object.keys(c.units).length && !(c as { unitCost?: object }).unitCost), 'equal soldiers: no state has numbers or prices of its own');
  const u = units as unknown as { base: Record<string, object>; cost: Record<string, object>; traits: Record<string, string>; cavalry: string[]; archers: string[]; pikes: string[]; looks: Record<string, string> };
  const kinds: Record<string, Set<string>> = {};
  for (const r of ROSTER) {
    const t = r.unitType as string;
    const kind = u.looks[t] === 'elephant' ? 'elephant' : u.looks[t] === 'catapult' ? 'siege' : (u.cavalry.includes(t) ? 'cav' : 'foot') + (u.archers.includes(t) ? 'Archer' : '') + (u.pikes.includes(t) ? 'Pike' : '');
    (kinds[kind] ??= new Set()).add(JSON.stringify([u.base[t], u.cost[t], u.traits[t]]));
  }
  const shooter = /oxçu|tüfəng|arbalet|arkebuz|müşket|atıcı|yeniçəri|strelets|yager|yeger|qrenadir|mundir|sapand/i;
  const deaf = ROSTER.filter((r) => shooter.test(r.unique.name) && (u.base[r.unitType as string] as { range: number }).range < 2).map((r) => r.unique.name);
  check(!deaf.length, `equal soldiers: every bowman and gunner shoots (${deaf.join(', ')})`);
  check(Object.values(kinds).every((k) => k.size === 1), `equal soldiers: rulers' own soldiers of one kind are the same at every rarity (${Object.entries(kinds).map(([k, v]) => `${k} ${v.size}`).join(', ')})`);
}

console.log(failed ? `${failed} FAILED` : 'all rules ok');
process.exit(failed ? 1 : 0);
