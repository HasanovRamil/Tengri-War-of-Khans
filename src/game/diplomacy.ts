// Diplomacy: war / peace / alliance, offers (resources, cities, treaties) and the computer's choices.
import type { Deal, Diplomacy, GameEvent, GameState, Offer, Player, Resources, Treaty } from './types';
import { hasTech } from './techs';
import game from '../../shared/game.json';

const RES: (keyof Resources)[] = ['food', 'wood', 'stone', 'gold'];
export const RES_ICON: Record<keyof Resources, string> = { food: '🍖', wood: '🪵', stone: '🪨', gold: '🪙' };
/** An unanswered offer disappears after this many rounds */
export const OFFER_ROUNDS = game.numbers.offerRounds;
/** Number of full rounds protected after breaking peace or an alliance. */
export const WAR_GRACE_ROUNDS = 3;

export function dip(s: GameState): Diplomacy {
  return (s.diplomacy ??= { relations: {}, since: {}, offers: [] });
}

function key(a: string, b: string) {
  return a < b ? `${a}|${b}` : `${b}|${a}`;
}

export function relation(s: GameState, a: string, b: string): Treaty {
  if (a === b) return 'alliance';
  return s.diplomacy?.relations[key(a, b)] ?? 'war';
}

export function setRelation(s: GameState, a: string, b: string, t: Treaty) {
  const d = dip(s);
  d.relations[key(a, b)] = t;
  d.since[key(a, b)] = s.round;
}

/** Rounds since the current treaty between a and b was signed */
export function treatyAge(s: GameState, a: string, b: string): number {
  const at = s.diplomacy?.since[key(a, b)];
  return at === undefined ? s.round : s.round - at;
}

/** Remaining protected rounds before the declared war becomes active. */
export function warGraceRemaining(s: GameState, a: string, b: string): number {
  if (relation(s, a, b) !== 'war') return 0;
  const until = s.diplomacy?.warGrace?.[key(a, b)];
  return until == null ? 0 : Math.max(0, Number(until) - s.round);
}

/** Whether a player is still barred from crossing the other player's border. */
export function inWarGrace(s: GameState, a: string, b: string | null | undefined): boolean {
  return !!b && b !== a && warGraceRemaining(s, a, b) > 0;
}

/** Can a and b fight? (null = neutral villages: always) */
export function hostile(s: GameState, a: string, b: string | null | undefined): boolean {
  if (!b) return true;
  const _wg = s.diplomacy?.warGrace?.[key(a, b)];
  if (_wg != null && s.round < _wg) return false;
  return a !== b && relation(s, a, b) === 'war';
}

export function allies(s: GameState, pid: string): string[] {
  return s.players.filter((p) => p.alive && p.id !== pid && relation(s, pid, p.id) === 'alliance').map((p) => p.id);
}


export function dealEmpty(d: Deal): boolean {
  return !RES.some((k) => (d[k] ?? 0) > 0) && !(d.cities?.length);
}

export function dealText(s: GameState, d: Deal): string {
  const parts = RES.filter((k) => (d[k] ?? 0) > 0).map((k) => `${RES_ICON[k]}${d[k]}`);
  for (const id of d.cities ?? []) parts.push(`🏠${s.cities[id]?.name ?? '?'}`);
  return parts.join(' ') || '—';
}


export type Why = { text: string; params?: Record<string, string> };

/** Why this player can't hand over this deal right now (undefined = can). Texts are templates. */
export function dealBlocker(s: GameState, pid: string, d: Deal, resourcesPaid = false): Why | undefined {
  const p = s.players.find((pp) => pp.id === pid);
  if (!p || !p.alive) return { text: 'Oyunçu artıq yoxdur' };
  if (!resourcesPaid)
    for (const k of RES) if ((d[k] ?? 0) < 0 || (d[k] ?? 0) > p.resources[k]) return { text: '{player}: {res} çatmır', params: { player: `@player:${pid}`, res: RES_ICON[k] } };
  for (const id of d.cities ?? []) {
    const c = s.cities[id];
    if (!c || c.owner !== pid) return { text: '{city} artıq bu oyunçunun deyil', params: { city: c?.name ?? '?' } };
    if (c.isCapital) return { text: 'Paytaxtı vermək olmaz' };
  }
  return undefined;
}

export function hand(s: GameState, from: Player, to: Player, d: Deal, setOwner: (cityId: string, owner: string) => void, resourcesPaid = false) {
  for (const k of RES) {
    const n = d[k] ?? 0;
    if (!resourcesPaid) {
      from.resources[k] -= n;
      from.stats ??= { earned: { food: 0, wood: 0, stone: 0, gold: 0 }, spent: { food: 0, wood: 0, stone: 0, gold: 0 }, trainedByType: {}, unitsTrained: 0, unitsKilled: 0, unitsLost: 0, buildingsBuilt: 0, citiesCaptured: 0, peakCities: 0, techsCount: 0 };
      from.stats.spent[k] += n;
    }
    to.resources[k] += n;
  }
  for (const id of d.cities ?? []) setOwner(id, to.id);
}

/** Carry out an accepted offer. Returns why it failed if it can't be done any more. */
export function executeOffer(s: GameState, o: Offer, setOwner: (cityId: string, owner: string) => void): Why | undefined {
  const from = s.players.find((p) => p.id === o.from);
  const to = s.players.find((p) => p.id === o.to);
  if (!from?.alive || !to?.alive) return { text: 'Oyunçu artıq yoxdur' };
  const why = dealBlocker(s, o.from, o.give, !!o.paid) ?? dealBlocker(s, o.to, o.want);
  if (why) return why;
  hand(s, from, to, o.give, setOwner, !!o.paid);
  hand(s, to, from, o.want, setOwner);
  // Qızıl Orda: tribute (gold handed over in a peace) +50%
  if (o.treaty === 'peace') {
    if (to.civId === 'goldenHorde' && o.give.gold) to.resources.gold += Math.floor(o.give.gold / 2);
    if (from.civId === 'goldenHorde' && o.want.gold) from.resources.gold += Math.floor(o.want.gold / 2);
  }
  if (o.treaty === 'peace' && relation(s, o.from, o.to) === 'war') setRelation(s, o.from, o.to, 'peace');
  if (o.treaty === 'alliance') setRelation(s, o.from, o.to, 'alliance');
  return undefined;
}

/** One waiting offer per sender and receiver */
export function hasOfferRoom(s: GameState, from: string, to: string): boolean {
  return !(s.diplomacy?.offers ?? []).some((o) => o.from === from && o.to === to);
}

/** Give the sender back what was set aside for an offer that will not happen */
export function refundOffer(s: GameState, o: Offer) {
  if (!o.paid) return;
  const from = s.players.find((p) => p.id === o.from);
  if (!from?.alive) return;
  for (const k of RES) {
    const amount = o.give[k] ?? 0;
    from.resources[k] += amount;
    if (from.stats) from.stats.spent[k] = Math.max(0, from.stats.spent[k] - amount);
  }
  o.paid = false;
}

/** Tələb: the sender's army must be at least this many times stronger */
export const DEMAND_RATIO = 1.5;

export function removeOffer(s: GameState, id: string) {
  const d = dip(s);
  d.offers = d.offers.filter((o) => o.id !== id);
}

/** Drop offers that are too old or whose players are gone */
export function expireOffers(s: GameState) {
  if (!s.diplomacy) return;
  const alive = new Set(s.players.filter((p) => p.alive).map((p) => p.id));
  const keep = (o: Offer) => alive.has(o.from) && alive.has(o.to) && s.round - o.round < OFFER_ROUNDS;
  for (const o of s.diplomacy.offers) if (!keep(o)) refundOffer(s, o);
  s.diplomacy.offers = s.diplomacy.offers.filter(keep);
}

// ---------- the computer's judgement ----------

/** Rough military strength: soldiers by attack/defence and health, plus walls and cities */
export function power(s: GameState, pid: string): number {
  let sum = 0;
  for (const u of Object.values(s.units)) {
    if (u.owner !== pid) continue;
    for (const x of [u, ...(u.cargo ?? [])]) sum += x.type === 'king' ? 2 : x.type === 'commander' ? 6 : 3 + (x.hp >= 10 ? 1 : 0);
  }
  for (const c of Object.values(s.cities)) if (c.owner === pid) sum += 2 + c.level + (c.walls ? 3 : 0);
  return sum;
}

/** What a resource is worth to this player: scarce things are worth more */
function resValue(p: Player, k: keyof Resources): number {
  const have = p.resources[k];
  const base = k === 'gold' ? 1.2 : k === 'stone' ? 1 : 0.8;
  return have < 4 ? base * 1.5 : have > 20 ? base * 0.6 : base;
}

export function dealValue(s: GameState, p: Player, d: Deal, giving: boolean): number {
  let v = 0;
  for (const k of RES) v += (d[k] ?? 0) * resValue(p, k);
  for (const id of d.cities ?? []) {
    const c = s.cities[id];
    if (c) v += giving ? 45 + c.level * 20 : 30 + c.level * 15;
  }
  return v;
}

/** Would the computer say yes to this offer? */
export function aiAccepts(s: GameState, o: Offer): boolean {
  const me = s.players.find((p) => p.id === o.to);
  if (!me) return false;
  const get = dealValue(s, me, o.give, false);
  const give = dealValue(s, me, o.want, true);
  const mine = power(s, me.id);
  const theirs = power(s, o.from);
  const rel = relation(s, me.id, o.from);
  const diff = s.difficulty ?? 'normal';
  if (o.demand) {
    // yield to a much stronger army, but towns only to an overwhelming one
    const ratio = theirs / Math.max(1, mine);
    if (ratio < DEMAND_RATIO) return false;
    if ((o.want.cities?.length ?? 0) > 0 && ratio < 2.5) return false;
    return give <= (ratio >= 2.5 ? 60 : 30);
  }
  if (o.treaty === 'peace' && rel === 'war') {
    // a weaker or equal side is happy to stop; a much stronger one wants a payment
    // (easy rivals make peace gladly, a Khagan-level rival only for a real price)
    const strong = diff === 'easy' ? 2 : diff === 'khagan' ? 1.1 : diff === 'hard' ? 1.25 : 1.4;
    const extra = diff === 'khagan' ? 6 : diff === 'hard' ? 3 : 0;
    const need = mine > theirs * strong ? 6 + extra + (mine - theirs) : extra;
    return get - give >= need;
  }
  if (o.treaty === 'alliance') {
    if (rel === 'war') return false;
    if (treatyAge(s, me.id, o.from) < 3 && get - give < 10) return false;
    // a common enemy makes friends
    const common = s.players.some(
      (x) => x.alive && x.id !== me.id && x.id !== o.from && relation(s, me.id, x.id) === 'war' && relation(s, o.from, x.id) === 'war' && (me.met ?? []).includes(x.id),
    );
    return (common || get - give >= 10) && get >= give;
  }
  // plain trade: it must pay off a little
  if (give === 0) return true; // a gift
  return get >= give * 1.15;
}

/**
 * Offers and war declarations the computer makes this round.
 * - a beaten ruler asks the winner for peace and pays tribute
 * - a strong ruler may break an old peace with a weak neighbour
 * - surplus resources are traded with friends
 */
export function aiDiplomacy(s: GameState, pid: string, rnd: () => number): import('./types').Order[] {
  const me = s.players.find((p) => p.id === pid);
  if (!me || !me.alive) return [];
  const out: import('./types').Order[] = [];
  const d = dip(s);
  const last = d.lastOffer ?? {};
  const canOffer = (to: string, gap: number) => s.round - (last[`${pid}>${to}`] ?? -99) >= gap && !d.offers.some((o) => o.from === pid && o.to === to);
  const mine = power(s, pid);
  // offers must be learned: Elçilik for trade and peace, Andlaşma for alliances
  // İttifaqsız mode: war only, no offers of any kind
  const canTalk = hasTech(me.techs, me.civId, 'embassy') && s.diplomacyMode !== 'noAlliance';
  const canAlly = canTalk && hasTech(me.techs, me.civId, 'covenant') && !s.teamMode;

  // what happened to us last round
  const losses: Record<string, number> = {};
  for (const e of s.lastEvents) {
    if (e.kind === 'capture' && e.from === pid) losses[e.playerId] = (losses[e.playerId] ?? 0) + 3;
    if (e.kind === 'attack' && e.killed && e.targetOwner === pid) losses[e.playerId] = (losses[e.playerId] ?? 0) + 1;
  }

  for (const other of s.players) {
    if (!other.alive || other.id === pid || !(me.met ?? []).includes(other.id)) continue;
    const rel = relation(s, pid, other.id);
    const theirs = power(s, other.id);
    if (rel === 'war') {
      const beaten = (losses[other.id] ?? 0) > 0 && mine <= theirs * 1.1;
      const outmatched = mine < theirs * 0.6 && (losses[other.id] ?? 0) > 0;
      if (canTalk && (beaten || outmatched) && canOffer(other.id, 4)) {
        const tribute = Math.min(me.resources.gold, 2 + 2 * (losses[other.id] ?? 0));
        out.push({ kind: 'offer', to: other.id, give: tribute > 0 ? { gold: tribute } : {}, want: {}, treaty: 'peace' });
      }
    } else if (rel === 'peace') {
      const age = treatyAge(s, pid, other.id);
      // once there is nothing left to research, a strong ruler grows restless
      const bored = me.techs.length >= 40;
      const diff = s.difficulty ?? 'normal';
      // easy rivals never break a peace; hard ones do it sooner
      const ratio = diff === 'khagan' ? 1.3 : diff === 'hard' ? 1.7 : bored ? 1.3 : 2.2;
      const minAge = diff === 'khagan' ? 5 : diff === 'hard' ? 7 : 10;
      const chance = diff === 'khagan' ? 0.35 : diff === 'hard' ? 0.2 : bored ? 0.3 : 0.12;
      if (diff !== 'easy' && age >= minAge && mine > theirs * ratio && rnd() < chance && (me.team === undefined || me.team !== other.team)) out.push({ kind: 'declareWar', target: other.id });
      else if (canAlly && age >= 4 && canOffer(other.id, 8) && rnd() < 0.15) {
        out.push({ kind: 'offer', to: other.id, give: {}, want: {}, treaty: 'alliance' });
      }
    }
    if (canTalk && rel !== 'war' && canOffer(other.id, 5)) {
      // swap a big pile for something we lack
      const rich = (['food', 'wood', 'stone', 'gold'] as const).find((k) => me.resources[k] >= 16);
      const poor = (['food', 'wood', 'stone', 'gold'] as const).find((k) => me.resources[k] <= 2 && k !== rich);
      if (rich && poor && rnd() < 0.3) {
        out.push({ kind: 'offer', to: other.id, give: { [rich]: 6 }, want: { [poor]: 4 } });
      } else if (rel === 'peace' && mine >= theirs * 2.5 && other.resources.gold >= 8 && rnd() < 0.08) {
        // a far stronger ruler asks a weak neighbour for tribute
        out.push({ kind: 'offer', to: other.id, give: {}, want: { gold: Math.min(10, other.resources.gold) }, demand: true });
      }
    }
  }
  return out;
}


export type { GameEvent };
