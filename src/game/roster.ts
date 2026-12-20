// The ruler roster (shared/roster.json, from the ruler catalogue PDF): every ruler's stable id, state, rarity
// and 11th unit. Ownership is kept per ruler id ("ottoman.fatih-sultan-mehmed"). A ruler that existed before
// the roster also has its old id ("ottoman:3", `legacy`); while the game still plays by the old ids, an
// account that owns a roster ruler also gets its old id, so the engine and older apps keep working.
import roster from '../../shared/roster.json';
import store from '../../shared/store.json';
import civs from '../../shared/civs.json';
import { ownsLevel, type Entitlements } from './store';

export type Rarity = 'standard' | 'rare' | 'epic' | 'legendary';
export const RARITIES: Rarity[] = ['standard', 'rare', 'epic', 'legendary'];

export interface UniqueUnit { name: string; role: string; hp: number; attack: number; defense: number; move: number; range?: number }
export interface RosterRuler {
  id: string;
  civId: string;
  name: string;
  rarity: Rarity;
  legacy: string | null;
  portrait: string | null;
  unique: UniqueUnit;
  /** its 11th soldier in shared/units.json (royal_*) */
  unitType?: string;
}

export const ROSTER: RosterRuler[] = (roster as unknown as { rulers: RosterRuler[] }).rulers;
export const RULER_BY_ID = new Map(ROSTER.map((r) => [r.id, r]));
export const RULER_BY_LEGACY = new Map(ROSTER.filter((r) => r.legacy).map((r) => [r.legacy as string, r]));
/** Ids of rulers the catalogue had twice (shared/roster.json "merged", the 602 list): dropped id -> kept id.
 *  An account that holds a dropped id holds the kept ruler. */
export const MERGED: Record<string, string> = (roster as unknown as { merged?: Record<string, string> }).merged ?? {};
const MERGED_INTO = new Map<string, string[]>();
for (const [gone, kept] of Object.entries(MERGED)) MERGED_INTO.set(kept, [...(MERGED_INTO.get(kept) ?? []), gone]);

const SHOP = (store as unknown as { shop: {
  rulerPrice: { standard: number; rare: number; epic: Record<string, number>; legendary: Record<string, number> };
  /** the 4th rarity: the most famous Epics of the PDF (scripts/build-roster.py marks them) */
  legendary?: string[];
  /** fame tier of an Epic / a Legendary: 1 expensive, 2 medium, 3 (or missing) cheap */
  epicTiers: Record<string, number>;
  legendaryTiers?: Record<string, number>;
  duplicateQut: Record<Rarity, number>;
  playableOnly: boolean;
  directSale?: Rarity[];
} }).shop;
export const SHOP_CONFIG = SHOP;
const SALE_HOLD: string[] = (store as { saleHold?: string[] }).saleHold ?? [];

/** The Qut price of a ruler: Standard and Rare one price each, Epic and Legendary by their fame tier
 *  (1 expensive, 2 medium, 3 cheap: shop.epicTiers / shop.legendaryTiers, a ruler not listed = 3) */
export function priceOf(r: RosterRuler): number {
  if (r.rarity === 'standard' || r.rarity === 'rare') return SHOP.rulerPrice[r.rarity];
  const prices = SHOP.rulerPrice[r.rarity];
  const tiers = (r.rarity === 'epic' ? SHOP.epicTiers : SHOP.legendaryTiers) ?? {};
  return prices[String(tiers[r.id] ?? 3)] ?? prices['3'];
}

/** Can this ruler be played? It needs its own soldier (the 10+1 army) and a state the game has on the map. */
export const playable = (r: RosterRuler) => !!r.unitType && r.civId in (civs as Record<string, unknown>);

/** Can this ruler be bought for Qut on its own (the shop, the weekly sale, a collection)? Only the rarities in
 *  shop.directSale (Epic, Legendary); Standard and Rare rulers come from crates and rewards. */
export const directSale = (r: RosterRuler) => onSale(r) && (SHOP.directSale ?? RARITIES).includes(r.rarity);

/** Can this ruler come out of a crate or be bought now? */
export function onSale(r: RosterRuler): boolean {
  if (SALE_HOLD.includes(r.civId)) return false;
  if (SHOP.playableOnly && !playable(r)) return false;
  return true;
}

/** Does this account own the ruler? (premium owns everything) */
export function ownsRuler(e: Entitlements, r: RosterRuler): boolean {
  if (e.premium) return true;
  if ((MERGED_INTO.get(r.id) ?? []).some((id) => (e.owned ?? []).includes(id))) return true;
  if (r.legacy) {
    const [civ, lvl] = r.legacy.split(':');
    return ownsLevel(e, civ, Number(lvl));
  }
  // a ruler with an old id is owned by that id (store refunds take the old id back), the rest by their roster id
  return (e.owned ?? []).includes(r.id);
}

/** Add a ruler (and its old id) to an account */
export function giveRuler(e: { owned?: string[] }, r: RosterRuler) {
  const set = new Set(e.owned ?? []);
  set.add(r.id);
  if (r.legacy) set.add(r.legacy);
  e.owned = [...set].sort();
}

/** A collection = one state's rulers */
export function collectionOf(civId: string): RosterRuler[] {
  return ROSTER.filter((r) => r.civId === civId);
}
export const COLLECTIONS: string[] = [...new Set(ROSTER.map((r) => r.civId))];
