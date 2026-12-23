// The admin panel's analytics API: /api/admin/analytics/*. Every route checks the staff member's role on the
// server (super admin or moderator); a player's token gets 403. Moderators see players and game statistics, never
// money, e-mail addresses, the audit log or settings, and change nothing.
import type { Express, NextFunction, Request, Response } from 'express';
import { Analytics, adRevenueFromCsv, toCsv, type AccountLite, type ChestConfig, type Range, type RulerInfo, type StaffRole } from './analytics';

export type Perm = 'analytics.view' | 'players.view' | 'finance.view' | 'economy.adjust' | 'audit.view' | 'staff.manage' | 'settings.manage';
export const PERMS: Record<StaffRole, Perm[]> = {
  super: ['analytics.view', 'players.view', 'finance.view', 'economy.adjust', 'audit.view', 'staff.manage', 'settings.manage'],
  moderator: ['analytics.view', 'players.view'],
};
export const can = (role: StaffRole | undefined, p: Perm) => !!role && PERMS[role].includes(p);

export interface StaffRequest extends Request { staff: { id: string; email: string; role: StaffRole } }

export interface AccountRow extends AccountLite {
  name: string;
  username?: string;
  qut: number;
}
export interface AccountDetail extends AccountRow {
  /** the roster ids of every ruler the account holds as the game counts it (gifts, purchases, chests) */
  ownedRulers: string[];
}

export interface AdminAnalyticsDeps {
  analytics: Analytics;
  /** the signed-in staff member, or undefined (not signed in / not staff) */
  staffOf(req: Request): { id: string; email: string; role: StaffRole } | undefined | 'banned' | 'forbidden';
  accounts(): AccountRow[];
  account(id: string): AccountDetail | undefined;
  catalog: RulerInfo[];
  legacyOf: Map<string, string>;
  chestConfig: ChestConfig[];
  /** ruler ids in a ledger note turned into names */
  named(note: string | null): string | null;
  /** an admin's controlled Qut change; returns the balances or an error */
  adjustQut(userId: string, delta: number, reason: string, by: string, idemKey: string): { ok: true; before: number; after: number; replayed: boolean } | { ok: false; error: string; status?: number };
  maxAdjust: number;
  /** the env's super admins (cannot be removed from the panel) */
  envSupers: Set<string>;
  envModerators: Set<string>;
  admob: { configured: boolean; sync(from: string, to: string): Promise<{ saved: number; skipped: number }> };
  orders: { configured: boolean };
  /** ask Google again about the Play purchases still marked unverified */
  play: { configured: boolean; recheck(): Promise<{ checked: number; verified: number; notPaid: number; notFound: number; left: number }> };
  /** how long the heaviest summaries are reused (ms); 0 = never */
  cacheMs?: number;
}

/** a small per-key limiter: at most `n` hits in `ms` */
export function limiter(n: number, ms: number) {
  const hits = new Map<string, number[]>();
  setInterval(() => { const now = Date.now(); for (const [k, v] of hits) if (!v.some((t) => now - t < ms)) hits.delete(k); }, ms).unref?.();
  return (key: string) => {
    const now = Date.now();
    const list = (hits.get(key) ?? []).filter((t) => now - t < ms);
    if (list.length >= n) { hits.set(key, list); return false; }
    list.push(now);
    hits.set(key, list);
    return true;
  };
}

const err = (res: Response, status: number, code: string) => void res.status(status).json({ error: code });

export function mountAdminAnalytics(app: Express, d: AdminAnalyticsDeps) {
  const A = d.analytics;
  const perMinute = limiter(240, 60_000);
  // the heaviest summaries are kept for 30 seconds (several staff members, or a page reload, read them once)
  const memo = new Map<string, { at: number; value: unknown }>();
  const cached = <T>(key: string, make: () => T): T => {
    const hit = memo.get(key);
    if (hit && Date.now() - hit.at < (d.cacheMs ?? 30_000)) return hit.value as T;
    const value = make();
    if (memo.size > 200) memo.clear();
    memo.set(key, { at: Date.now(), value });
    return value;
  };

  const staff = (perm: Perm) => (req: Request, res: Response, next: NextFunction) => {
    const s = d.staffOf(req);
    if (s === 'banned') return err(res, 403, 'banned');
    // signed in, but not staff: a player's token never reads the analytics
    if (s === 'forbidden') return err(res, 403, 'forbidden');
    if (!s) return err(res, 401, 'not_signed_in');
    if (!can(s.role, perm)) return err(res, 403, 'forbidden');
    if (!perMinute(s.id)) return err(res, 429, 'rate_limited');
    (req as StaffRequest).staff = s;
    res.setHeader('Cache-Control', 'no-store');
    next();
  };
  const roleOf = (req: Request) => (req as StaffRequest).staff.role;
  const rangeOf = (req: Request): Range | undefined => {
    const r = A.clock.range(String(req.query.range ?? 'last30'), Date.now(), String(req.query.from ?? ''), String(req.query.to ?? ''));
    return 'error' in r ? undefined : r;
  };
  const platformUsers = (platform: string) => {
    if (!platform) return undefined;
    const rows = A.db.prepare(`SELECT DISTINCT a.user_id AS u FROM installation_accounts a JOIN installations i USING (installation_id) WHERE COALESCE(i.platform, 'unknown') = ?`).all(platform) as { u: string }[];
    return new Set(rows.map((r) => r.u));
  };

  app.get('/api/admin/analytics/me', staff('analytics.view'), (req, res) => {
    const s = (req as StaffRequest).staff;
    res.json({ email: s.email, role: s.role, perms: PERMS[s.role], collecting: A.collecting(), admob: d.admob.configured, orders: d.orders.configured, play: d.play.configured, maxAdjust: d.maxAdjust, timeZoneOffsetMin: A.clock.offsetMin });
  });

  app.get('/api/admin/analytics/overview', staff('analytics.view'), (req, res) => {
    const o = cached('overview', () => A.overview(d.accounts()));
    if (!can(roleOf(req), 'finance.view')) return void res.json({ ...o, finance: null });
    res.json(o);
  });

  // ---------- players ----------
  app.get('/api/admin/analytics/players', staff('players.view'), (req, res) => {
    const showEmail = can(roleOf(req), 'finance.view');
    const p = A.playerPage(d.accounts(), { q: String(req.query.q ?? '').slice(0, 80), sort: String(req.query.sort ?? 'lastSeen'), page: Number(req.query.page) || 1, size: Number(req.query.size) || 25, showEmail });
    if (!showEmail) p.rows = p.rows.map((r) => ({ ...r, purchases: 0, spentUsd: 0 }));
    res.json(p);
  });

  app.get('/api/admin/analytics/players/:id', staff('players.view'), (req, res) => {
    const u = d.account(String(req.params.id));
    if (!u) return err(res, 404, 'not_found');
    const finance = can(roleOf(req), 'finance.view');
    const sum = A.playerSummary(u.id);
    const byId = new Map(d.catalog.map((r) => [r.id, r]));
    const coll = A.playerCollection(u.id, u.ownedRulers, byId, d.legacyOf);
    const latest = sum.devices[0];
    res.json({
      info: {
        id: u.id, name: u.name, username: u.username, email: finance ? u.email : undefined,
        createdAt: u.createdAt, lastSeen: u.lastSeen ?? null, status: u.banned ? 'banned' : 'active', premium: !!u.premium,
        platform: latest?.platform ?? null, device: latest ? [latest.manufacturer, latest.model].filter(Boolean).join(' ') || null : null, country: latest?.country ?? null,
        // two sources: the app opens the account counted from the start, and the sessions measured since collection began
        sessions: { accountAppOpens: u.usage?.sessions ?? 0, tracked: sum.sessions.count },
        playtimeSeconds: { accountCounter: u.usage?.seconds ?? 0, tracked: sum.sessions.activeSeconds },
        lastActivity: Math.max(u.lastSeen ?? 0, Number(sum.sessions.last ?? 0)) || null,
        firstInstall: sum.firstInstall,
        offlineGames: u.usage?.offlineGames ?? 0,
      },
      finance: {
        balance: u.qut,
        qutEarned: sum.qut.earned,
        qutSpent: sum.qut.spent,
        openingBalance: sum.qut.opening,
        byCategory: sum.qut.byCategory,
        ads: sum.ads,
        money: finance ? sum.money : null,
      },
      collection: coll,
      devices: sum.devices.map((x: Record<string, unknown>) => ({ ...x, installationId: finance ? x.installationId : `${String(x.installationId).slice(0, 6)}…` })),
    });
  });

  app.get('/api/admin/analytics/players/:id/transactions', staff('players.view'), (req, res) => {
    const id = String(req.params.id);
    if (!d.account(id)) return err(res, 404, 'not_found');
    const from = req.query.from ? A.clock.parseDay(String(req.query.from)) : undefined;
    const to = req.query.to ? A.clock.parseDay(String(req.query.to)) : undefined;
    const r = A.playerLedger(id, { category: String(req.query.category ?? '') || undefined, from, to: to === undefined ? undefined : to + 86_400_000, before: Number(req.query.before) || undefined, limit: Number(req.query.limit) || 50 });
    res.json({ ...r, rows: r.rows.map((x) => ({ ...x, note: d.named(x.note) })) });
  });

  // a controlled Qut change by a super admin: a reason is required, the balance never goes below zero, a retried
  // request (same Idempotency-Key) changes nothing twice, and the audit log records before and after
  app.post('/api/admin/analytics/players/:id/qut-adjust', staff('economy.adjust'), (req, res) => {
    const s = (req as StaffRequest).staff;
    const id = String(req.params.id);
    const delta = Number(req.body?.delta);
    const reason = String(req.body?.reason ?? '').trim();
    const key = String(req.get('Idempotency-Key') ?? '');
    if (!d.account(id)) return err(res, 404, 'not_found');
    if (!Number.isInteger(delta) || delta === 0 || Math.abs(delta) > d.maxAdjust) return err(res, 400, 'bad_amount');
    if (reason.length < 3 || reason.length > 500) return err(res, 400, 'reason_required');
    if (!/^[\w.:-]{8,100}$/.test(key)) return err(res, 400, 'idempotency_key_required');
    const r = d.adjustQut(id, delta, reason, s.email, key);
    if (!r.ok) return err(res, r.status ?? 400, r.error);
    if (!r.replayed) A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'qut.adjust', targetUser: id, previousValue: { qut: r.before }, newValue: { qut: r.after }, reason, ref: key, status: 200 });
    res.json({ ok: true, before: r.before, after: r.after, replayed: r.replayed || undefined });
  });

  // ---------- ads, rulers, chests, the economy ----------
  app.get('/api/admin/analytics/ads', staff('analytics.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    const a = A.ads(r.from, r.to);
    const names = new Map(d.accounts().map((x) => [x.id, x.name]));
    const out = { ...a, topPlayers: a.topPlayers.map((t: Record<string, any>) => ({ ...t, name: names.get(t.userId) ?? null })) };
    if (!can(roleOf(req), 'finance.view')) return void res.json({ ...out, reportedRevenue: null, impressionLevelEstimate: null, daily: [] });
    res.json(out);
  });

  // the official website: visits, platform-card clicks and browser games started (totals per day, server/site-counts.ts)
  app.get('/api/admin/analytics/site', staff('analytics.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    res.json({ range: r, ...A.site(r.from, r.to) });
  });

  // what players do in the app: session length, where they leave, screens, modes, the lesson, who comes back
  app.get('/api/admin/analytics/behavior', staff('analytics.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    res.json({ range: r, ...A.behavior(r.from, r.to) });
  });

  app.get('/api/admin/analytics/rulers', staff('analytics.view'), (req, res) => {
    const r = req.query.range ? rangeOf(req) : undefined;
    if (req.query.range && !r) return err(res, 400, 'bad_range');
    const platform = String(req.query.platform ?? '');
    const source = String(req.query.source ?? '');
    const out = cached(`rulers:${r?.from}:${r?.to}:${source}:${platform}`, () => A.rulers(d.catalog, d.legacyOf, { from: r?.from, to: r?.to, source: source || undefined, userIds: platformUsers(platform) }));
    const rarity = String(req.query.rarity ?? '');
    let rows = rarity ? out.rows.filter((x) => x.rarity === rarity) : out.rows;
    if (!can(roleOf(req), 'finance.view')) rows = rows.map((x) => ({ ...x, moneyUsd: 0, moneyPurchases: 0 }));
    const sorted = [...rows].sort((a, b) => b.owners - a.owners || b.copies - a.copies || a.name.localeCompare(b.name));
    res.json({
      totals: out.totals, byRarity: out.byRarity,
      mostPopular: sorted.slice(0, 10),
      leastPopular: [...rows].sort((a, b) => a.owners - b.owners || a.copies - b.copies || a.name.localeCompare(b.name)).slice(0, 10),
      mostPurchased: [...rows].sort((a, b) => (b.storePurchases + b.moneyPurchases) - (a.storePurchases + a.moneyPurchases)).slice(0, 10),
      mostObtained: [...rows].sort((a, b) => (b.owners + b.duplicateDrops) - (a.owners + a.duplicateDrops)).slice(0, 10),
      rows: sorted,
    });
  });

  app.get('/api/admin/analytics/chests', staff('analytics.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    res.json({ range: r, chests: A.chests(d.catalog, d.chestConfig, r.from, r.to) });
  });

  app.get('/api/admin/analytics/economy', staff('analytics.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    const top = A.db.prepare('SELECT user_id AS userId, qut FROM wallets ORDER BY qut DESC LIMIT 20').all() as { userId: string; qut: number }[];
    const names = new Map(d.accounts().map((x) => [x.id, x.name]));
    res.json({ range: r, period: A.economy(r.from, r.to), lifetime: A.economy(0, Date.now() + 86_400_000), series: A.economySeries(r.from, r.to), richest: top.map((t) => ({ ...t, name: names.get(t.userId) ?? null })) });
  });

  // ---------- money ----------
  app.get('/api/admin/analytics/purchases', staff('finance.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    const list = A.purchaseList({ from: r.from, to: r.to, status: String(req.query.status ?? '') || undefined, category: String(req.query.category ?? '') || undefined, userId: String(req.query.userId ?? '') || undefined, page: Number(req.query.page) || 1, size: Number(req.query.size) || 50 });
    const names = new Map(d.accounts().map((x) => [x.id, x.name]));
    res.json({ range: r, stats: A.revenue(r.from, r.to), ...list, rows: list.rows.map((x) => ({ ...x, name: names.get(x.userId) ?? null })) });
  });

  app.post('/api/admin/analytics/purchases/recheck', staff('finance.view'), async (req, res) => {
    const s = (req as StaffRequest).staff;
    if (!d.play.configured) return err(res, 409, 'play_not_configured');
    try {
      const r = await d.play.recheck();
      memo.clear(); // the overview's revenue counts the newly verified ones at once
      A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'purchases.recheck', newValue: r, status: 200 });
      res.json(r);
    } catch (e) {
      console.error('play recheck failed', e);
      err(res, 502, 'play_failed');
    }
  });

  app.get('/api/admin/analytics/reports', staff('finance.view'), (req, res) => {
    const r = rangeOf(req);
    if (!r) return err(res, 400, 'bad_range');
    const rep = A.financialReport(r);
    if (req.query.format === 'csv') {
      const cols = ['day', 'adsUsd', 'coinPacksUsd', 'rulersUsd', 'chestsUsd', 'otherUsd', 'grossUsd', 'refundsUsd', 'platformFeeUsd', 'estimatedNetUsd', 'purchases', 'refunds', 'adsReported'];
      res.setHeader('Content-Disposition', `attachment; filename="tengri-revenue-${A.clock.day(r.from || Date.now())}-${A.clock.day(r.to - 1)}.csv"`);
      return void res.type('text/csv').send(toCsv(cols, rep.days.map((x) => cols.map((k) => x[k]))));
    }
    res.json(rep);
  });

  app.post('/api/admin/analytics/ad-revenue/import', staff('settings.manage'), (req, res) => {
    const s = (req as StaffRequest).staff;
    const csv = String(req.body?.csv ?? '');
    if (!csv || csv.length > 2_000_000) return err(res, 400, 'bad_file');
    const parsed = adRevenueFromCsv(csv, String(req.body?.provider ?? 'admob').slice(0, 24) || 'admob');
    if (parsed.error) return err(res, 400, `csv_${parsed.error}`);
    const r = A.importAdRevenue(parsed.rows, 'import', s.email);
    A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'ad_revenue.import', newValue: { rows: r.saved, skipped: r.skipped + parsed.skipped, days: [...new Set(parsed.rows.map((x) => x.day))].sort() }, status: 200 });
    res.json({ saved: r.saved, skipped: r.skipped + parsed.skipped });
  });

  app.post('/api/admin/analytics/ad-revenue/sync', staff('settings.manage'), async (req, res) => {
    const s = (req as StaffRequest).staff;
    if (!d.admob.configured) return err(res, 409, 'admob_not_configured');
    const to = String(req.body?.to ?? A.clock.day(Date.now()));
    const from = String(req.body?.from ?? A.clock.day(Date.now() - 6 * 86_400_000));
    if (A.clock.parseDay(from) === undefined || A.clock.parseDay(to) === undefined || from > to) return err(res, 400, 'bad_range');
    try {
      const r = await d.admob.sync(from, to);
      A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'ad_revenue.sync', newValue: { from, to, ...r }, status: 200 });
      res.json(r);
    } catch (e) {
      console.error('admob sync failed', e);
      err(res, 502, 'admob_failed');
    }
  });

  // ---------- staff, settings, the audit log ----------
  app.get('/api/admin/analytics/audit', staff('audit.view'), (req, res) => {
    res.json(A.auditList({ target: String(req.query.target ?? '') || undefined, admin: String(req.query.admin ?? '') || undefined, action: String(req.query.action ?? '') || undefined, before: Number(req.query.before) || undefined, limit: Number(req.query.limit) || 50 }));
  });

  app.get('/api/admin/analytics/staff', staff('staff.manage'), (_req, res) => {
    res.json({
      fromEnv: [...[...d.envSupers].map((email) => ({ email, role: 'super' as const })), ...[...d.envModerators].map((email) => ({ email, role: 'moderator' as const }))],
      granted: A.listRoles(),
    });
  });
  app.post('/api/admin/analytics/staff', staff('staff.manage'), (req, res) => {
    const s = (req as StaffRequest).staff;
    const email = String(req.body?.email ?? '').trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 120) return err(res, 400, 'bad_email');
    if (d.envSupers.has(email)) return err(res, 409, 'env_admin');
    const before = A.roleOf(email) ?? null;
    if (req.body?.remove === true) {
      if (email === s.email) return err(res, 409, 'not_yourself');
      A.removeRole(email);
    } else {
      const role = String(req.body?.role ?? '');
      if (role !== 'super' && role !== 'moderator') return err(res, 400, 'bad_role');
      A.setRole(email, role, s.email);
    }
    A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'staff.role', previousValue: { email, role: before }, newValue: { email, role: A.roleOf(email) ?? null }, reason: String(req.body?.reason ?? '') || null, status: 200 });
    res.json({ ok: true, granted: A.listRoles() });
  });

  app.get('/api/admin/analytics/settings', staff('settings.manage'), (_req, res) => void res.json(A.settingsOut()));
  app.post('/api/admin/analytics/settings', staff('settings.manage'), (req, res) => {
    const s = (req as StaffRequest).staff;
    if (typeof req.body?.collect !== 'boolean') return err(res, 400, 'bad_setting');
    const before = A.collecting();
    A.setSetting('collect', req.body.collect ? '1' : '0', s.email);
    A.audit({ adminId: s.id, adminEmail: s.email, role: s.role, action: 'analytics.collect', previousValue: { collect: before }, newValue: { collect: A.collecting() }, reason: String(req.body?.reason ?? '') || null, status: 200 });
    res.json(A.settingsOut());
  });
}
