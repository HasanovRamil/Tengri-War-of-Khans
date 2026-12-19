// Creates (or updates) every ruler product of store/play-products.csv in Google Play Console (one-time products API).
//   npx tsx scripts/play-create-products.ts path/to/service-account.json [--dry]
// The service account: Google Cloud → IAM → Service accounts → create → Keys → JSON. Then Play Console →
// Users and permissions → Invite new users → its e-mail → app "Tengri: War of Khans" → "Manage store
// presence" (products) + "View financial data". The same key works for the server (GOOGLE_SERVICE_ACCOUNT_FILE).
// Prices: Play converts each USD tier to every country; each country then gets its market's tier
// (shared/store.json → markets: az, high, the rest = world). The default price is the world tier in USD.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const root = path.join(__dirname, '..');
const PACKAGE = 'net.ocaq.tengri';
const keyFile = process.argv[2];
const dry = process.argv.includes('--dry');
if (!keyFile) {
  console.error('usage: npx tsx scripts/play-create-products.ts service-account.json [--dry]');
  process.exit(1);
}

const store = JSON.parse(fs.readFileSync(path.join(root, 'shared', 'store.json'), 'utf8')) as {
  markets: Record<string, string[]>;
};
const marketOf = (region: string) =>
  store.markets.az.includes(region) ? 'az' : store.markets.high.includes(region) ? 'high' : 'world';

// ---------- csv ----------
type Row = { id: string; az: string; en: string; levels: string; world: number; az$: number; high: number };
function parseCsv(text: string): Row[] {
  const lines = text.trim().split(/\r?\n/).slice(1);
  return lines.map((line) => {
    const cells: string[] = [];
    let cur = '';
    let q = false;
    for (const ch of line) {
      if (ch === '"') q = !q;
      else if (ch === ',' && !q) {
        cells.push(cur);
        cur = '';
      } else cur += ch;
    }
    cells.push(cur);
    return { id: cells[0], az: cells[1], en: cells[2], levels: cells[3], world: +cells[4], az$: +cells[5], high: +cells[6] };
  });
}
const rows = parseCsv(fs.readFileSync(path.join(root, 'store', 'play-products.csv'), 'utf8'));

// ---------- auth ----------
const sa = JSON.parse(fs.readFileSync(keyFile, 'utf8')) as { client_email: string; private_key: string; token_uri?: string };
async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const aud = sa.token_uri ?? 'https://oauth2.googleapis.com/token';
  const head = b64({ alg: 'RS256', typ: 'JWT' });
  const claim = b64({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher', aud, iat: now, exp: now + 3600 });
  const sig = crypto.createSign('RSA-SHA256').update(`${head}.${claim}`).sign(sa.private_key).toString('base64url');
  const r = await fetch(aud, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claim}.${sig}` }),
  });
  const j = (await r.json()) as { access_token?: string; error_description?: string };
  if (!j.access_token) throw new Error(`Google token: ${j.error_description ?? r.status}`);
  return j.access_token;
}

const API = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE}`;
let token = '';
async function call(method: string, url: string, body?: unknown): Promise<{ status: number; json: any }> {
  for (let attempt = 0; ; attempt++) {
    const r = await fetch(url, {
      method,
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: body ? JSON.stringify(body) : undefined,
    });
    const json = await r.json().catch(() => ({}));
    if ((r.status === 429 || r.status >= 500) && attempt < 5) {
      await new Promise((res) => setTimeout(res, 2000 * (attempt + 1)));
      continue;
    }
    return { status: r.status, json };
  }
}

// ---------- prices ----------
type Money = { currencyCode: string; units?: string; nanos?: number };
// Bulgaria uses EUR from 2025/03 on; if Google has a newer version its error names it and we switch
let REGIONS_VERSION = '2025/03';
type Tier = { regions: Record<string, { regionCode: string; price: Money }>; other: { usdPrice: Money; eurPrice: Money } };
const converted = new Map<number, Tier>();
const usdMoney = (usd: number): Money => {
  const cents = Math.round(usd * 100);
  return { currencyCode: 'USD', units: String(Math.floor(cents / 100)), nanos: (cents % 100) * 10_000_000 };
};
async function regionPrices(usd: number): Promise<Tier> {
  if (!converted.has(usd)) {
    const units = Math.floor(usd);
    const nanos = Math.round((usd - units) * 1e9);
    const r = await call('POST', `${API}/pricing:convertRegionPrices`, { price: { currencyCode: 'USD', units: String(units), nanos } });
    if (r.status !== 200) throw new Error(`convertRegionPrices ${usd}: ${r.status} ${JSON.stringify(r.json)}`);
    converted.set(usd, { regions: r.json.convertedRegionPrices ?? {}, other: r.json.convertedOtherRegionsPrice });
  }
  return converted.get(usd)!;
}

async function main() {
  if (dry) {
    for (const row of rows) console.log(row.id, '·', row.en, `· world $${row.world} · AZ $${row.az$} · high $${row.high}`);
    console.log(`${rows.length} products (dry run, nothing sent)`);
    return;
  }
  token = await accessToken();
  // the new one-time products API (monetization.onetimeproducts): product + one "buy" purchase option,
  // created with PATCH ?allowMissing=true, then the purchase options are activated in batches of 100
  const OPTION = 'buy';
  const skipRegions = new Set<string>();
  const usdRegions = new Set<string>(); // Google bills these in USD (AZ, AR, UZ…): send the market's USD price
  const done: string[] = [];
  let failed = 0;
  for (const row of rows) {
    const tiers = { world: await regionPrices(row.world), az: await regionPrices(row.az$), high: await regionPrices(row.high) };
    const description = row.levels === 'qut'
      ? `${row.en} for the store of Tengri: War of Khans: royal chests and the rulers of the week. Added to your account balance.`
      : `Unlocks ${row.en} in Tengri: War of Khans. A one-time purchase that stays on your account.`;
    const q = () => new URLSearchParams({ allowMissing: 'true', updateMask: 'listings,purchaseOptions', 'regionsVersion.version': REGIONS_VERSION });
    const body = () => ({
      packageName: PACKAGE,
      productId: row.id,
      listings: [{ languageCode: 'en-US', title: row.en.slice(0, 55), description }],
      purchaseOptions: [
        {
          purchaseOptionId: OPTION,
          buyOption: { legacyCompatible: true },
          regionalPricingAndAvailabilityConfigs: Object.keys(tiers.world.regions)
            .filter((region) => !skipRegions.has(region))
            .map((region) => ({
              regionCode: region,
              price: usdRegions.has(region)
                ? usdMoney(({ world: row.world, az: row.az$, high: row.high } as Record<string, number>)[marketOf(region)])
                : (tiers[marketOf(region) as keyof typeof tiers].regions[region] ?? tiers.world.regions[region]).price,
              availability: 'AVAILABLE',
            })),
          newRegionsConfig: { ...tiers.world.other, availability: 'AVAILABLE' },
        },
      ],
    });
    // Google's price converter also returns countries the regions version can't bill (or bills in another
    // currency): leave each such country out and try again; the list carries over to the next products
    let r = await call('PATCH', `${API}/onetimeproducts/${row.id}?${q()}`, body());
    for (let tries = 0; r.status === 400 && tries < 40; tries++) {
      const msg = String(r.json?.error?.message ?? '');
      const latest = msg.match(/versionId=(\d{4}\/\d{2})/);
      const region = msg.match(/[Rr]egion code ([A-Z]{2})\b/);
      const wantsUsd = /Expected USD/.test(msg);
      if (latest && latest[1] !== REGIONS_VERSION) {
        REGIONS_VERSION = latest[1];
        console.log(`  regions version → ${REGIONS_VERSION}`);
      } else if (region && wantsUsd && !usdRegions.has(region[1])) {
        usdRegions.add(region[1]);
        console.log(`  ${region[1]} priced in USD`);
      } else if (region && !skipRegions.has(region[1])) {
        skipRegions.add(region[1]);
        console.log(`  ${region[1]} left out: ${msg}`);
      } else break;
      r = await call('PATCH', `${API}/onetimeproducts/${row.id}?${q()}`, body());
    }
    if (r.status !== 200) {
      failed++;
      console.error(`✗ ${row.id}: ${r.status} ${JSON.stringify(r.json?.error?.message ?? r.json)}`);
      if (failed >= 3 && done.length === 0) {
        console.error('The first products all failed — stopping. Send these lines to Claude.');
        process.exit(1);
      }
      continue;
    }
    done.push(row.id);
    console.log(`✓ ${row.id}  ${row.en}`);
  }
  // a new purchase option starts as a draft: activate them so the game can sell them
  let active = 0;
  for (let i = 0; i < done.length; i += 100) {
    const requests = done.slice(i, i + 100).map((productId) => ({
      activatePurchaseOptionRequest: { packageName: PACKAGE, productId, purchaseOptionId: OPTION },
    }));
    const r = await call('POST', `${API}/oneTimeProducts/-/purchaseOptions:batchUpdateStates`, { requests });
    if (r.status === 200) active += requests.length;
    else if (/already|ACTIVE/i.test(String(r.json?.error?.message ?? ''))) active += requests.length; // re-run: already on sale
    else console.error(`✗ activate ${i + 1}–${i + requests.length}: ${r.status} ${JSON.stringify(r.json?.error?.message ?? r.json)}`);
  }
  if (usdRegions.size) console.log(`Priced in USD: ${[...usdRegions].join(' ')}`);
  if (skipRegions.size) console.log(`Not sold in (Google can't bill there): ${[...skipRegions].join(' ')}`);
  console.log(`${done.length} created or updated, ${active} active, ${failed} failed, of ${rows.length}`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
