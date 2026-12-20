// Mağaza: which ruler levels a player owns and what can be bought.
// Products (Google Play one-time, never consumed):
//   king_<civ>_<1|2|3>   one ruler level
//   pack_<civ>_all       all three levels (25% off)        — only while none of the three is owned
//   pack_<civ>_23        levels 2 and 3 (25% off)          — once level 1 is owned (or free)
// <civ> is the state id in lower case (Play product ids allow no capitals).
// A level can be bought only after the one below it: level 3 needs level 2, level 2 needs level 1.
// The same rules live in godot/scripts/store.gd.
import { CIV_LIST } from './civs';
import store from '../../shared/store.json';

export const FREE_LEVEL1: string[] = store.freeLevel1;
/** States whose sale is paused for now: who owns them keeps them, nobody else can buy */
export const SALE_HOLD: string[] = (store as { saleHold?: string[] }).saleHold ?? [];
export const SALE_HOLD_TEXT = 'Satış müvəqqəti dayandırılıb';
export const BUNDLE_DISCOUNT: number = store.bundleDiscount;
export type Market = 'world' | 'az' | 'high';
export const PRICES = store.prices as Record<Market, number[]>;
/** Country codes per market; any country not listed pays the standard ("world") price */
export const MARKETS = store.markets as Record<Market, string[]>;

/** The price market of a country (ISO 3166 alpha-2): AZ 50%, high-wage countries +50%, the rest standard */
export function marketOf(country: string): Market {
  const c = country.toUpperCase();
  if (MARKETS.az.includes(c)) return 'az';
  if (MARKETS.high.includes(c)) return 'high';
  return 'world';
}

/** What an account holds: bought or gifted levels as "civId:level" (level 1..3), and the premium flag */
export interface Entitlements {
  owned?: string[];
  premium?: boolean;
  /** false for accounts made after the starter crate: they get no free 1st rulers (undefined = older account, keeps them) */
  freeLevel1?: boolean;
}

const civByLower = new Map(CIV_LIST.map((c) => [c.id.toLowerCase(), c.id as string]));

/** States that were merged into another: their old games, saves and purchases now belong to it (Massagetae were part of the Saka) */
export const RENAMED_CIVS: Record<string, string> = { massagetae: 'saka' };

export function ownsLevel(e: Entitlements, civId: string, level: number): boolean {
  if (e.premium) return true;
  if (level === 1 && e.freeLevel1 !== false && FREE_LEVEL1.includes(civId)) return true;
  return (e.owned ?? []).includes(`${civId}:${level}`);
}

/** The ruler index (0..2) to use when none was picked: the highest owned, or undefined if none */
export function bestOwnedRuler(e: Entitlements, civId: string): number | undefined {
  for (let lvl = 3; lvl >= 1; lvl--) if (ownsLevel(e, civId, lvl)) return lvl - 1;
  return undefined;
}

export interface Product {
  id: string;
  civId: string;
  /** levels it gives */
  levels: number[];
}

export function parseProduct(id: string): Product | undefined {
  const m = /^(king|pack)_([a-z]+)_(1|2|3|all|23)$/.exec(String(id));
  if (!m) return undefined;
  const civId = civByLower.get(m[2]) ?? RENAMED_CIVS[m[2]];
  if (!civId) return undefined;
  if (m[1] === 'king' && ['1', '2', '3'].includes(m[3])) return { id, civId, levels: [Number(m[3])] };
  if (m[1] === 'pack' && m[3] === 'all') return FREE_LEVEL1.includes(civId) ? undefined : { id, civId, levels: [1, 2, 3] };
  if (m[1] === 'pack' && m[3] === '23') return { id, civId, levels: [2, 3] };
  return undefined;
}

export const productId = (kind: 'king' | 'pack', civId: string, part: string) => `${kind}_${civId.toLowerCase()}_${part}`;

/** Why this product can't be bought now (undefined = it can) */
export function buyBlocker(e: Entitlements, p: Product): string | undefined {
  const own = (l: number) => ownsLevel(e, p.civId, l);
  if (p.levels.every(own)) return 'Bu artıq səndədir';
  if (SALE_HOLD.includes(p.civId)) return SALE_HOLD_TEXT;
  if (p.levels.length === 1) {
    const l = p.levels[0];
    if (l > 1 && !own(l - 1)) return 'Əvvəl {n}-ci səviyyəni al';
    return undefined;
  }
  if (p.levels.includes(1)) {
    // The kingdom offer stays visible until both the level-1 and level-2 rulers are owned.
    if (own(1) && own(2)) return 'Krallıq təklifi artıq əlçatan deyil';
    return undefined;
  }
  // Keep the kingdom bundle available whenever level 2 is missing, even if level 3 is already owned.
  if (!own(1)) return 'Əvvəl 1-ci səviyyəni al';
  if (own(2)) return 'Qalan səviyyəni ayrıca al';
  return undefined;
}

/** Give the levels of a product (a purchase or an admin gift) */
export function grant(e: Entitlements, levels: number[], civId: string): void {
  const set = new Set(e.owned ?? []);
  for (const l of levels) set.add(`${civId}:${l}`);
  e.owned = [...set].sort();
}

/** Where an account got its levels from: store purchases (a refunded one has `revoked`) and admin gifts */
export interface Sources {
  purchases?: { productId: string; revoked?: number }[];
  gifts?: { civId: string; levels: number[] }[];
  /** rulers that came from Qut (chests, the weekly rotation): src/game/wallet.ts */
  wallet?: { rulers?: string[] };
}

/** Take back the levels of a refunded purchase. A level stays when another purchase that was not
 *  refunded, or an admin gift, still gives it. Returns the levels taken away. */
export function revokePurchase(e: Entitlements & Sources, p: Product): number[] {
  const kept = new Set<string>();
  for (const x of e.purchases ?? []) {
    if (x.revoked) continue;
    const q = parseProduct(x.productId) ?? parseItchExternalId(x.productId)?.product;
    if (q) for (const l of q.levels) kept.add(`${q.civId}:${l}`);
  }
  for (const g of e.gifts ?? []) for (const l of g.levels) kept.add(`${g.civId}:${l}`);
  for (const k of e.wallet?.rulers ?? []) kept.add(k);
  const gone = p.levels.filter((l) => !kept.has(`${p.civId}:${l}`) && (e.owned ?? []).includes(`${p.civId}:${l}`));
  e.owned = (e.owned ?? []).filter((k) => !gone.some((l) => k === `${p.civId}:${l}`));
  return gone;
}

/** Take back every admin gift: a gifted level goes unless a purchase that was not refunded, or Qut
 *  (a chest, the weekly rotation), also gives it. Returns the levels taken away ("civ:level"). */
export function revokeGifts(e: Entitlements & Sources): string[] {
  const kept = new Set<string>();
  for (const x of e.purchases ?? []) {
    if (x.revoked) continue;
    const q = parseProduct(x.productId) ?? parseItchExternalId(x.productId)?.product;
    if (q) for (const l of q.levels) kept.add(`${q.civId}:${l}`);
  }
  for (const k of e.wallet?.rulers ?? []) kept.add(k);
  const gifted = new Set((e.gifts ?? []).flatMap((g) => g.levels.map((l) => `${g.civId}:${l}`)));
  const gone = (e.owned ?? []).filter((k) => gifted.has(k) && !kept.has(k));
  e.owned = (e.owned ?? []).filter((k) => !gone.includes(k));
  return gone;
}

/** Display price in USD for a market — the real one comes from Google Play */
export function listPrice(p: Product, market: Market = 'world'): number {
  const sum = p.levels.reduce((a, l) => a + PRICES[market][l - 1], 0);
  return p.levels.length > 1 ? Math.round(sum * (1 - BUNDLE_DISCOUNT) * 100) / 100 : sum;
}

// itch.io has no per-country prices, so every product is a sub-product twice, one per market:
//   <product id> (world) · <product id>_high   (the "External ID" on itch)
// itch refuses prices under $1.00, so there is no Azerbaijan price there. On itch (Windows / web):
// the Turkic states (Azerbaijan included) pay the standard price, every other country +50%.
// Google Play keeps its own markets (AZ 50%, high-wage countries +50%).
const ITCH_MARKETS: Market[] = ['az', 'world', 'high'];

/** The itch market of a country: standard for the Turkic states (AZ and the "world" list), +50% for
 *  the rest. An unknown country (no IP match) pays the standard price rather than too much. */
export function itchMarketOf(country: string): Market {
  const c = country.toUpperCase();
  if (!c || MARKETS.az.includes(c) || MARKETS.world.includes(c)) return 'world';
  return 'high';
}

export const itchExternalId = (id: string, market: Market) => (market === 'world' ? id : `${id}_${market}`);

/** The product and the market an itch External ID stands for */
export function parseItchExternalId(ext: string): { product: Product; market: Market } | undefined {
  const m = /^(.+?)(?:_(az|high))?$/.exec(String(ext));
  const product = m ? parseProduct(m[1]) : undefined;
  return product ? { product, market: (m![2] as Market | undefined) ?? 'world' } : undefined;
}

/** A Qut pack's itch External ID: qut_<amount> (world) or qut_<amount>_high */
export function parseItchQut(ext: string): { id: string; market: Market } | undefined {
  const m = /^(qut_\d+)(?:_(high))?$/.exec(String(ext));
  const packs = (store as unknown as { qut?: { packs?: { id: string }[] } }).qut?.packs ?? [];
  return m && packs.some((p) => p.id === m[1]) ? { id: m[1], market: (m[2] as Market | undefined) ?? 'world' } : undefined;
}

/** True when a price paid in market `paid` is at least the one of market `due` (az < world < high) */
export const itchPaidEnough = (paid: Market, due: Market) => ITCH_MARKETS.indexOf(paid) >= ITCH_MARKETS.indexOf(due);

/** Every product to create in Google Play Console */
export function allProducts(): Product[] {
  const out: Product[] = [];
  for (const c of CIV_LIST) {
    for (const part of ['1', '2', '3', 'all', '23']) {
      const p = parseProduct(productId(part.length === 1 ? 'king' : 'pack', c.id, part));
      if (p && !(p.levels.length === 1 && p.levels[0] === 1 && FREE_LEVEL1.includes(c.id))) out.push(p);
    }
  }
  return out;
}
