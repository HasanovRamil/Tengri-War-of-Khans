// Writes store/play-products.csv (and store/itch-products.csv for itch.io sub-products): every Google Play one-time product with its title and prices.
//   npx tsx scripts/store-products.ts
// Create these in Play Console → Monetize → Products → One-time products. Prices: price_usd_world is the
// default price (and an explicit override for the Turkic states, so Play's local rounding doesn't lower it);
// price_usd_az is the Azerbaijan override (50%); price_usd_high the override for every high-wage country (+50%).
// The country lists are in shared/store.json → markets, and printed at the end.
import fs from 'node:fs';
import { CIVS } from '../src/game/civs';
import { RULERS } from '../src/game/rulers';
import { allProducts, itchExternalId, listPrice, MARKETS, type Market } from '../src/game/store';
import type { CivId } from '../src/game/types';
import en from '../shared/i18n/en.json';
import { QUT, packQut } from '../src/game/wallet';

const enShort = (id: string) => ((en as any).data.civs[id]?.[1] as string) ?? id;

const q = (s: string) => `"${s.replace(/"/g, '""')}"`;
// itch.io sub-products: itch has no per-country prices, so each product twice, world and high
// (the server sends the buyer to the one of their country). itch's minimum price is $1.00, so there is
// no Azerbaijan row: on itch Azerbaijan pays the standard price.
const itch = ['external_id,name,price_usd,market'];
const rows = ['product_id,title_az,title_en,levels,price_usd_world,price_usd_az,price_usd_high'];
for (const p of allProducts()) {
  const civ = CIVS[p.civId as CivId];
  const az = RULERS[p.civId as CivId].az;
  const enR = RULERS[p.civId as CivId].en;
  const titleAz = p.levels.length === 1 ? `${civ.short}: ${az[p.levels[0] - 1]}` : p.levels.length === 3 ? `${civ.short}: bütün hökmdarlar` : `${civ.short}: 2-ci və 3-cü hökmdar`;
  const titleEn = p.levels.length === 1 ? `${enShort(p.civId)}: ${enR[p.levels[0] - 1]}` : p.levels.length === 3 ? `${enShort(p.civId)}: all rulers` : `${enShort(p.civId)}: rulers 2 and 3`;
  rows.push([p.id, q(titleAz), q(titleEn), p.levels.join('+'), listPrice(p, 'world').toFixed(2), listPrice(p, 'az').toFixed(2), listPrice(p, 'high').toFixed(2)].join(','));
  for (const m of ['world', 'high'] as Market[]) itch.push([itchExternalId(p.id, m), q(titleEn), listPrice(p, m).toFixed(2), m].join(','));
}
// Qut packs: consumables (the app consumes each purchase once the server has credited it), the same markets
for (const p of QUT.packs) {
  const n = packQut(p).toLocaleString('en-US');
  const price = (m: Market) => (m === 'az' ? Math.max(0.3, Math.round(p.usd * 50) / 100) : m === 'high' ? Math.round(p.usd * 150) / 100 : p.usd);
  rows.push([p.id, q(`${n} Qut`), q(`${n} Qut`), 'qut', price('world').toFixed(2), price('az').toFixed(2), price('high').toFixed(2)].join(','));
  for (const m of ['world', 'high'] as Market[]) itch.push([itchExternalId(p.id, m), q(`${n} Qut`), price(m).toFixed(2), m].join(','));
}
fs.mkdirSync('store', { recursive: true });
fs.writeFileSync('store/play-products.csv', rows.join('\n') + '\n');
fs.writeFileSync('store/itch-products.csv', itch.join('\n') + '\n');
console.log(`${rows.length - 1} products → store/play-products.csv, ${itch.length - 1} itch sub-products → store/itch-products.csv`);
console.log(`AZ (50%): ${MARKETS.az.join(' ')}`);
console.log(`high (+50%): ${MARKETS.high.join(' ')}`);
console.log(`standard, set explicitly: ${MARKETS.world.join(' ')}`);
