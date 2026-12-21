// Where real money figures come from, outside the game's own records:
//   - the AdMob Reporting API (network report: estimated earnings and impressions per day, ad unit and country)
//   - the Google Play Developer API's Orders resource (an order's total, tax and the developer's revenue)
// Both need credentials the admin sets in server/.env. Without them the functions say "not configured" and the
// panel shows the figures as unavailable or estimated; nothing is invented.
import type { AdRevenueRow, OrderMoney } from './analytics';

type Fetch = typeof fetch;

// ---------- AdMob Reporting API ----------
// https://developers.google.com/admob/api — an OAuth client (Desktop or Web) of a Google Cloud project with the
// AdMob API enabled, and a refresh token of the AdMob account's owner for the scope admob.readonly. Service
// accounts cannot read AdMob reports.

export interface AdmobConfig { publisherId: string; clientId: string; clientSecret: string; refreshToken: string }

export function admobConfig(env: Record<string, string | undefined>): AdmobConfig | undefined {
  const c = { publisherId: env.ADMOB_PUBLISHER_ID ?? '', clientId: env.ADMOB_CLIENT_ID ?? '', clientSecret: env.ADMOB_CLIENT_SECRET ?? '', refreshToken: env.ADMOB_REFRESH_TOKEN ?? '' };
  if (!/^pub-\d+$/.test(c.publisherId) || !c.clientId || !c.clientSecret || !c.refreshToken) return undefined;
  return c;
}

async function oauthAccessToken(cfg: AdmobConfig, f: Fetch): Promise<string> {
  const r = await f('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'refresh_token', client_id: cfg.clientId, client_secret: cfg.clientSecret, refresh_token: cfg.refreshToken }),
  });
  const j = (await r.json()) as { access_token?: string; error?: string };
  if (!r.ok || !j.access_token) throw new Error(`AdMob OAuth: ${j.error ?? r.status}`);
  return j.access_token;
}

const ymd = (day: string) => { const [year, month, d] = day.split('-').map(Number); return { year, month, day: d }; };

/** The network report for the days from..to (YYYY-MM-DD, AdMob account's time zone), in `currency` */
export async function fetchAdmobReport(cfg: AdmobConfig, from: string, to: string, f: Fetch = fetch, currency = 'USD'): Promise<AdRevenueRow[]> {
  const token = await oauthAccessToken(cfg, f);
  const r = await f(`https://admob.googleapis.com/v1/accounts/${encodeURIComponent(cfg.publisherId)}/networkReport:generate`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      reportSpec: {
        dateRange: { startDate: ymd(from), endDate: ymd(to) },
        dimensions: ['DATE', 'AD_UNIT', 'COUNTRY'],
        metrics: ['ESTIMATED_EARNINGS', 'IMPRESSIONS', 'CLICKS', 'AD_REQUESTS', 'MATCHED_REQUESTS'],
        localizationSettings: { currencyCode: currency },
      },
    }),
  });
  if (!r.ok) throw new Error(`AdMob report ${r.status}: ${(await r.text()).slice(0, 300)}`);
  return parseAdmobReport(await r.json(), currency);
}

/** The report's answer is a list: a header, one { row } per line, a footer */
export function parseAdmobReport(body: unknown, fallbackCurrency = 'USD'): AdRevenueRow[] {
  const parts = Array.isArray(body) ? body : [];
  const head = parts.find((p) => p && typeof p === 'object' && 'header' in p) as { header?: { localizationSettings?: { currencyCode?: string } } } | undefined;
  const currency = head?.header?.localizationSettings?.currencyCode ?? fallbackCurrency;
  const out: AdRevenueRow[] = [];
  for (const p of parts) {
    const row = (p as { row?: { dimensionValues?: Record<string, { value?: string }>; metricValues?: Record<string, { microsValue?: string; integerValue?: string }> } })?.row;
    if (!row) continue;
    const d = row.dimensionValues ?? {};
    const m = row.metricValues ?? {};
    const date = String(d.DATE?.value ?? '');
    if (!/^\d{8}$/.test(date)) continue;
    const n = (k: string) => (m[k]?.integerValue === undefined ? undefined : Number(m[k]!.integerValue));
    out.push({
      day: `${date.slice(0, 4)}-${date.slice(4, 6)}-${date.slice(6, 8)}`,
      provider: 'admob',
      adUnit: d.AD_UNIT?.value ?? '',
      country: d.COUNTRY?.value ?? '',
      currency,
      earningsMicros: Number(m.ESTIMATED_EARNINGS?.microsValue ?? 0),
      impressions: n('IMPRESSIONS'), clicks: n('CLICKS'), requests: n('AD_REQUESTS'), matchedRequests: n('MATCHED_REQUESTS'),
    });
  }
  return out;
}

// ---------- Google Play Orders API ----------
// GET applications/{package}/orders/{orderId}: the service account needs "View financial data" in Play Console.

interface Money { currencyCode?: string; units?: string | number; nanos?: number }
export const moneyMicros = (m: Money | undefined) => (m && (m.units !== undefined || m.nanos !== undefined) ? Number(m.units ?? 0) * 1_000_000 + Math.round(Number(m.nanos ?? 0) / 1000) : undefined);

export function parseOrder(j: { state?: string; total?: Money; tax?: Money; developerRevenueInBuyerCurrency?: Money }): OrderMoney {
  return {
    state: j.state,
    currency: j.total?.currencyCode ?? j.developerRevenueInBuyerCurrency?.currencyCode,
    grossMicros: moneyMicros(j.total),
    taxMicros: moneyMicros(j.tax),
    netMicros: moneyMicros(j.developerRevenueInBuyerCurrency),
  };
}

export async function fetchPlayOrder(pkg: string, orderId: string, accessToken: string, f: Fetch = fetch): Promise<OrderMoney | undefined> {
  const r = await f(`https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(pkg)}/orders/${encodeURIComponent(orderId)}`, { headers: { Authorization: `Bearer ${accessToken}` } });
  if (r.status === 404) return undefined;
  if (!r.ok) throw new Error(`orders ${r.status} ${(await r.text()).slice(0, 200)}`);
  return parseOrder((await r.json()) as Parameters<typeof parseOrder>[0]);
}
