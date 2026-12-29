// Admin analytics: installations, sessions, client events, ad revenue reports, purchase records, the admin audit
// log and staff roles. The tables live in the same SQLite file as the economy (DATA_DIR/economy.sqlite), so the
// Qut ledger, the inventory and these records can be read together in one query.
//
// What comes from where (nothing here is a made-up number):
//   - Qut earned / spent, chests, rulers bought for Qut, ad rewards: the economy's ledger and inventory
//     (server/economy.ts), the server's own record of every move
//   - installations, devices, sessions, client events (ad impressions, logins…): what the app sends to
//     POST /api/t/events, only while the admin turned collection on (settings.collect) — the privacy policy has
//     to describe it first
//   - real-money sales: the server's purchase record (verified with Google Play / itch). The amount is the
//     catalogue's list price (estimated) until Google's Orders API gives the order's total, tax and net (confirmed)
//   - ad revenue: only AdMob's own reports (the AdMob API or an imported CSV). Impressions are never turned into money
//
// Every table is made by a numbered migration (schema_migrations), so an older file is brought up to date once
// and a newer server never changes rows that already exist.
import crypto from 'node:crypto';
import type { DatabaseSync } from 'node:sqlite';

// ---------- small helpers ----------

const DAY = 86_400_000;
export const sha256 = (s: string) => crypto.createHash('sha256').update(s).digest('hex');
const clampStr = (v: unknown, max: number) => {
  const s = typeof v === 'string' ? v : typeof v === 'number' ? String(v) : '';
  // printable text only: no control characters reach the panel
  const t = s.replace(/[\u0000-\u001f\u007f]/g, '').trim().slice(0, max);
  return t || null;
};
const int = (v: unknown, lo: number, hi: number, dflt = 0) => {
  const n = Math.floor(Number(v));
  return Number.isFinite(n) ? Math.max(lo, Math.min(hi, n)) : dflt;
};
/** an id the app makes itself (installation, session, event): 8–64 letters, digits, - and _ */
export const validClientId = (v: unknown): v is string => typeof v === 'string' && /^[A-Za-z0-9_-]{8,64}$/.test(v);

/** The client events the server accepts. Anything else is refused (not stored). */
export const EVENT_NAMES = [
  'app_open', 'app_background', 'app_foreground', 'heartbeat', 'session_ended',
  'login', 'logout', 'registration_started', 'registration_completed',
  'offline_game',
  // where a player goes and what they play (the "Davranış" page): a scene opened, a game begun / ended / left, the lesson
  'screen', 'game_start', 'game_end', 'game_leave', 'tutorial_step', 'tutorial_end',
  'ad_request', 'ad_loaded', 'ad_load_failed', 'ad_impression', 'ad_rewarded_start', 'ad_rewarded_complete', 'ad_show_failed', 'ad_dismissed', 'ad_paid',
] as const;
export type EventName = (typeof EVENT_NAMES)[number];
const EVENT_SET = new Set<string>(EVENT_NAMES);
/** the extra fields each event may carry (everything else in `data` is dropped) */
const EVENT_FIELDS: Partial<Record<EventName, Record<string, 'str' | 'int'>>> = {
  heartbeat: { seconds: 'int' },
  app_background: { seconds: 'int' },
  session_ended: { seconds: 'int' },
  ad_request: { unit: 'str' },
  ad_loaded: { unit: 'str' },
  ad_load_failed: { unit: 'str', code: 'int' },
  ad_impression: { unit: 'str' },
  ad_rewarded_start: { unit: 'str' },
  ad_rewarded_complete: { unit: 'str' },
  ad_show_failed: { unit: 'str', code: 'int' },
  ad_dismissed: { unit: 'str', rewarded: 'int' },
  ad_paid: { unit: 'str', valueMicros: 'int', currency: 'str', precision: 'int' },
  login: { method: 'str' },
  registration_started: { step: 'str' },
  screen: { name: 'str' },
  game_start: { mode: 'str', resumed: 'int' },
  game_end: { mode: 'str', result: 'str', rounds: 'int' },
  game_leave: { mode: 'str', rounds: 'int' },
  tutorial_step: { step: 'str', n: 'int' },
  tutorial_end: { step: 'str', n: 'int', done: 'int' },
};
/** a session with no heartbeat for this long has ended (the phone may have killed the app without a word) */
export const SESSION_TIMEOUT_MS = 5 * 60_000;
/** the app sends a heartbeat about once a minute while it is in the foreground */
export const HEARTBEAT_MAX_SECONDS = 120;

// ---------- the Qut ledger's kinds, grouped ----------

/** Transaction categories the panel filters by. Each ledger kind falls in exactly one. */
export const CATEGORIES = ['purchase', 'refund', 'ad', 'gameplay', 'event', 'chest', 'ruler', 'admin', 'spend_other', 'opening', 'inventory', 'other'] as const;
export type Category = (typeof CATEGORIES)[number];

/** The same grouping as SQL, for sums and filters (`kind` = the ledger column) */
export const CATEGORY_SQL = `CASE
  WHEN kind LIKE '%:ruler+' OR kind LIKE '%:ruler-' THEN 'inventory'
  WHEN kind LIKE 'pack:%' THEN 'purchase'
  WHEN kind LIKE 'refund:%' THEN 'refund'
  WHEN kind = 'video' THEN 'ad'
  WHEN kind LIKE 'admin:%' OR kind LIKE 'admin' THEN 'admin'
  WHEN kind = 'migrate' THEN 'opening'
  WHEN kind LIKE 'chest:%' OR kind = 'duplicate' OR kind LIKE '%:chest' THEN 'chest'
  WHEN kind = 'ruler' OR kind LIKE 'collection:%' THEN 'ruler'
  WHEN kind = 'streak:restore' THEN 'spend_other'
  WHEN kind = 'promo' OR kind LIKE '%:chest-qut' THEN 'event'
  WHEN kind LIKE 'online:%' OR kind LIKE 'level:%' OR kind LIKE 'mission:%' OR kind LIKE 'leaderboard:%' OR kind LIKE 'streak:%' THEN 'gameplay'
  ELSE 'other' END`;

/** The same grouping in TypeScript (kept equal to CATEGORY_SQL; analytics-test.ts checks every kind both ways) */
export function categoryOf(kind: string): Category {
  if (/:ruler[+-]$/.test(kind)) return 'inventory';
  if (kind.startsWith('pack:')) return 'purchase';
  if (kind.startsWith('refund:')) return 'refund';
  if (kind === 'video') return 'ad';
  if (kind.startsWith('admin:') || kind === 'admin') return 'admin';
  if (kind === 'migrate') return 'opening';
  if (kind.startsWith('chest:') || kind === 'duplicate' || kind.endsWith(':chest')) return 'chest';
  if (kind === 'ruler' || kind.startsWith('collection:')) return 'ruler';
  if (kind === 'streak:restore') return 'spend_other';
  if (kind === 'promo' || kind.endsWith(':chest-qut')) return 'event';
  if (/^(online|level|mission|leaderboard|streak):/.test(kind)) return 'gameplay';
  return 'other';
}

/** Where a ruler in the inventory came from (inventory.source = the economy transaction's kind) */
export type AcquisitionSource = 'chest' | 'store_qut' | 'real_money' | 'event' | 'admin' | 'legacy';
export function acquisitionOf(source: string): AcquisitionSource {
  if (['wallet:chest', 'wallet:crate', 'wallet:weekly', 'wallet:starter', 'wallet:daily'].includes(source)) return 'chest';
  if (['wallet:ruler', 'wallet:rotation', 'wallet:complete'].includes(source)) return 'store_qut';
  if (source === 'play' || source === 'itch') return 'real_money';
  if (source.startsWith('admin:') || source === 'mail') return 'admin';
  if (['wallet:mission', 'wallet:level', 'promo', 'leaderboard', 'online'].includes(source)) return 'event';
  // 'migrate' (held before the economy file existed) and 'rename' (a merged state): where it first came from is not known
  return 'legacy';
}

// ---------- time ranges ----------

export type RangeName = 'today' | 'yesterday' | 'last7' | 'last30' | 'this_month' | 'prev_month' | 'all' | 'custom';
export interface Range { name: RangeName; from: number; to: number }

/** Day boundaries in the report time zone (a fixed UTC offset in minutes; Baku is +240) */
export class Clock {
  constructor(readonly offsetMin: number) {}
  /** start of the local day that holds `t` */
  dayStart(t: number) { const o = this.offsetMin * 60_000; return Math.floor((t + o) / DAY) * DAY - o; }
  /** the local date of `t` as YYYY-MM-DD */
  day(t: number) { return new Date(t + this.offsetMin * 60_000).toISOString().slice(0, 10); }
  /** the start of a local YYYY-MM-DD */
  parseDay(s: string): number | undefined {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return undefined;
    const t = Date.parse(`${s}T00:00:00Z`);
    return Number.isFinite(t) ? t - this.offsetMin * 60_000 : undefined;
  }
  monthStart(t: number) { const d = new Date(t + this.offsetMin * 60_000); return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1) - this.offsetMin * 60_000; }
  range(name: string, now: number, from?: string, to?: string): Range | { error: string } {
    const today = this.dayStart(now);
    switch (name) {
      case 'today': return { name, from: today, to: today + DAY };
      case 'yesterday': return { name, from: today - DAY, to: today };
      case 'last7': return { name, from: today - 6 * DAY, to: today + DAY };
      case 'last30': return { name, from: today - 29 * DAY, to: today + DAY };
      case 'this_month': return { name, from: this.monthStart(now), to: today + DAY };
      case 'prev_month': { const m = this.monthStart(now); return { name, from: this.monthStart(m - 1), to: m }; }
      case 'all': case '': return { name: 'all', from: 0, to: today + DAY };
      case 'custom': {
        const f = this.parseDay(String(from ?? ''));
        const t = this.parseDay(String(to ?? ''));
        if (f === undefined || t === undefined || t < f) return { error: 'bad_range' };
        if (t - f > 3 * 366 * DAY) return { error: 'range_too_long' };
        return { name, from: f, to: t + DAY };
      }
      default: return { error: 'bad_range' };
    }
  }
}

// ---------- inputs ----------

export interface DeviceInfo { platform?: unknown; manufacturer?: unknown; model?: unknown; os?: unknown; app?: unknown; screen?: unknown; locale?: unknown }
export interface ClientEvent { id?: unknown; name?: unknown; at?: unknown; data?: unknown }
export interface IngestInput { installationId?: unknown; sessionId?: unknown; device?: DeviceInfo; events?: unknown }
export interface IngestContext { userId?: string; country?: string; now?: number }

/** The account fields the overview reads (users.json stays the record of accounts) */
export interface AccountLite {
  id: string;
  email?: string;
  createdAt: number;
  lastSeen?: number;
  banned?: boolean;
  premium?: boolean;
  usage?: { sessions?: number; seconds?: number; logins?: number; offlineGames?: number };
}

export interface PurchaseInput {
  userId: string;
  store: 'play' | 'itch';
  productId: string;
  token: string;
  at: number;
  verified: boolean;
  refundedAt?: number;
  orderId?: string;
  market?: string;
}
export interface CatalogPrice { usd: number; market: string }
export interface OrderMoney { state?: string; currency?: string; grossMicros?: number; taxMicros?: number; netMicros?: number }

export interface RulerInfo { id: string; name: string; rarity: string; civId: string; civName?: string }
export interface ChestConfig { id: string; cost: number; odds: number[] }

export interface AdRevenueRow { day: string; provider?: string; adUnit?: string; country?: string; currency: string; earningsMicros: number; impressions?: number; clicks?: number; requests?: number; matchedRequests?: number }

export type StaffRole = 'super' | 'moderator';
export interface AuditEntry { adminId: string; adminEmail?: string; role?: string; action: string; targetUser?: string | null; previousValue?: unknown; newValue?: unknown; reason?: string | null; ref?: string | null; status?: number; at?: number }

const MIGRATIONS: [string, string][] = [
  ['analytics-001', `
    CREATE INDEX IF NOT EXISTS ledger_kind_at ON ledger (kind, at);
    CREATE INDEX IF NOT EXISTS ledger_at ON ledger (at);
    CREATE INDEX IF NOT EXISTS inventory_item ON inventory (item);
    CREATE TABLE IF NOT EXISTS analytics_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at INTEGER NOT NULL,
      updated_by TEXT
    );
    CREATE TABLE IF NOT EXISTS installations (
      installation_id TEXT PRIMARY KEY,
      platform TEXT,
      manufacturer TEXT,
      model TEXT,
      os_version TEXT,
      app_version TEXT,
      screen TEXT,
      locale TEXT,
      country TEXT,
      first_seen INTEGER NOT NULL,
      last_seen INTEGER NOT NULL,
      session_count INTEGER NOT NULL DEFAULT 0,
      current_user_id TEXT,
      auth_state TEXT NOT NULL DEFAULT 'anonymous' CHECK (auth_state IN ('anonymous', 'signed_in', 'signed_out'))
    );
    CREATE INDEX IF NOT EXISTS installations_last_seen ON installations (last_seen);
    CREATE TABLE IF NOT EXISTS installation_accounts (
      installation_id TEXT NOT NULL REFERENCES installations (installation_id) ON DELETE CASCADE,
      user_id TEXT NOT NULL,
      first_at INTEGER NOT NULL,
      last_at INTEGER NOT NULL,
      logins INTEGER NOT NULL DEFAULT 0,
      logged_out_at INTEGER,
      PRIMARY KEY (installation_id, user_id)
    );
    CREATE INDEX IF NOT EXISTS installation_accounts_user ON installation_accounts (user_id);
    CREATE TABLE IF NOT EXISTS app_sessions (
      session_id TEXT PRIMARY KEY,
      installation_id TEXT NOT NULL REFERENCES installations (installation_id) ON DELETE CASCADE,
      user_id TEXT,
      platform TEXT,
      app_version TEXT,
      started_at INTEGER NOT NULL,
      last_seen INTEGER NOT NULL,
      ended_at INTEGER,
      end_reason TEXT,
      heartbeats INTEGER NOT NULL DEFAULT 0,
      active_seconds INTEGER NOT NULL DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS app_sessions_started ON app_sessions (started_at);
    CREATE INDEX IF NOT EXISTS app_sessions_user ON app_sessions (user_id, started_at);
    CREATE INDEX IF NOT EXISTS app_sessions_install ON app_sessions (installation_id);
    CREATE INDEX IF NOT EXISTS app_sessions_open ON app_sessions (ended_at, last_seen);
    CREATE TABLE IF NOT EXISTS player_events (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      installation_id TEXT NOT NULL REFERENCES installations (installation_id) ON DELETE CASCADE,
      event_id TEXT NOT NULL,
      session_id TEXT,
      user_id TEXT,
      name TEXT NOT NULL,
      at INTEGER NOT NULL,
      received_at INTEGER NOT NULL,
      data TEXT,
      UNIQUE (installation_id, event_id)
    );
    CREATE INDEX IF NOT EXISTS player_events_name_at ON player_events (name, at);
    CREATE INDEX IF NOT EXISTS player_events_user_at ON player_events (user_id, at);
    CREATE TABLE IF NOT EXISTS ad_revenue_reports (
      day TEXT NOT NULL,
      provider TEXT NOT NULL,
      ad_unit TEXT NOT NULL DEFAULT '',
      country TEXT NOT NULL DEFAULT '',
      currency TEXT NOT NULL,
      earnings_micros INTEGER NOT NULL,
      impressions INTEGER,
      clicks INTEGER,
      requests INTEGER,
      matched_requests INTEGER,
      source TEXT NOT NULL CHECK (source IN ('admob_api', 'import')),
      imported_at INTEGER NOT NULL,
      imported_by TEXT,
      PRIMARY KEY (day, provider, ad_unit, country, currency)
    );
    CREATE TABLE IF NOT EXISTS purchases (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      store TEXT NOT NULL,
      product_id TEXT NOT NULL,
      category TEXT NOT NULL CHECK (category IN ('coins', 'rulers', 'chests', 'other')),
      token_hash TEXT NOT NULL UNIQUE,
      order_id TEXT,
      at INTEGER NOT NULL,
      status TEXT NOT NULL CHECK (status IN ('completed', 'refunded')),
      verification TEXT NOT NULL CHECK (verification IN ('verified', 'unverified')),
      market TEXT,
      list_usd_micros INTEGER,
      order_state TEXT,
      currency TEXT,
      gross_micros INTEGER,
      tax_micros INTEGER,
      net_micros INTEGER,
      order_checked_at INTEGER,
      refunded_at INTEGER
    );
    CREATE INDEX IF NOT EXISTS purchases_at ON purchases (at);
    CREATE INDEX IF NOT EXISTS purchases_user ON purchases (user_id, at);
    CREATE TABLE IF NOT EXISTS admin_audit_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      at INTEGER NOT NULL,
      admin_id TEXT NOT NULL,
      admin_email TEXT,
      role TEXT,
      action TEXT NOT NULL,
      target_user TEXT,
      previous_value TEXT,
      new_value TEXT,
      reason TEXT,
      ref TEXT,
      status INTEGER
    );
    CREATE INDEX IF NOT EXISTS admin_audit_at ON admin_audit_logs (at);
    CREATE INDEX IF NOT EXISTS admin_audit_target ON admin_audit_logs (target_user, at);
    CREATE TABLE IF NOT EXISTS admin_roles (
      email TEXT PRIMARY KEY,
      role TEXT NOT NULL CHECK (role IN ('super', 'moderator')),
      granted_by TEXT,
      at INTEGER NOT NULL
    );
    -- the audit log is append-only: no row may be changed or deleted by any code path
    CREATE TRIGGER IF NOT EXISTS admin_audit_no_update BEFORE UPDATE ON admin_audit_logs BEGIN SELECT RAISE(ABORT, 'audit log is append-only'); END;
    CREATE TRIGGER IF NOT EXISTS admin_audit_no_delete BEFORE DELETE ON admin_audit_logs BEGIN SELECT RAISE(ABORT, 'audit log is append-only'); END;
  `],
  // the official website's counters: one number per local day and key (no person, address or device is stored)
  ['analytics-002', `
    CREATE TABLE IF NOT EXISTS site_counts (
      day TEXT NOT NULL,
      key TEXT NOT NULL,
      count INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (day, key)
    );
  `],
  // where each session was last (a screen, a game's mode, a lesson step): the page «Davranış» shows where players leave
  ['analytics-003', `
    ALTER TABLE app_sessions ADD COLUMN last_screen TEXT;
    ALTER TABLE app_sessions ADD COLUMN last_screen_at INTEGER;
  `],
];

/**
 * What the website counts (server/index.ts): visit = the home page opened in a browser; google_play, itch, windows,
 * mac, web = a click on that platform card; web_play = the browser game actually started loading (the engine
 * fetched the game pack). Only totals per day, never who.
 */
export const SITE_KEYS = ['visit', 'google_play', 'itch', 'windows', 'mac', 'web', 'web_play'] as const;
export type SiteKey = (typeof SITE_KEYS)[number];
export const isSiteKey = (k: unknown): k is SiteKey => typeof k === 'string' && (SITE_KEYS as readonly string[]).includes(k);

/** list price in micros of USD (estimated: the catalogue's price, not what the buyer's store charged) */
const usdMicros = (usd: number | undefined) => (usd === undefined || !Number.isFinite(usd) ? null : Math.round(usd * 1_000_000));
export const purchaseCategory = (productId: string): 'coins' | 'rulers' | 'chests' | 'other' =>
  /^qut_\d+/.test(productId) ? 'coins' : /^(king|pack)_/.test(productId) ? 'rulers' : /chest|crate/.test(productId) ? 'chests' : 'other';

type Row = Record<string, any>;

export class Analytics {
  readonly clock: Clock;
  readonly playFeeRate: number;
  readonly itchFeeRate: number;
  /** rows kept no longer than this (client events; sessions and installations stay for counts) */
  readonly eventRetentionDays: number;

  constructor(readonly db: DatabaseSync, opts: { utcOffsetMin?: number; playFeeRate?: number; itchFeeRate?: number; eventRetentionDays?: number } = {}) {
    this.clock = new Clock(opts.utcOffsetMin ?? 240);
    this.playFeeRate = opts.playFeeRate ?? 0.15;
    this.itchFeeRate = opts.itchFeeRate ?? 0.10;
    this.eventRetentionDays = opts.eventRetentionDays ?? 395;
    this.migrate();
  }

  /** Apply the migrations this file has not seen yet, each in its own transaction */
  migrate(now = Date.now()): string[] {
    this.db.exec('CREATE TABLE IF NOT EXISTS schema_migrations (name TEXT PRIMARY KEY, applied_at INTEGER NOT NULL)');
    const done = new Set((this.db.prepare('SELECT name FROM schema_migrations').all() as { name: string }[]).map((r) => r.name));
    const applied: string[] = [];
    for (const [name, sql] of MIGRATIONS) {
      if (done.has(name)) continue;
      this.write(() => {
        this.db.exec(sql);
        this.db.prepare('INSERT INTO schema_migrations (name, applied_at) VALUES (?, ?)').run(name, now);
      });
      applied.push(name);
    }
    return applied;
  }

  // ---------- settings ----------

  // settings and roles are read on every request: kept in memory, read again after any change
  private settingsCache?: Map<string, string>;
  private rolesCache?: Map<string, StaffRole>;

  setting(key: string): string | undefined {
    this.settingsCache ??= new Map((this.db.prepare('SELECT key, value FROM analytics_settings').all() as { key: string; value: string }[]).map((r) => [r.key, r.value]));
    return this.settingsCache.get(key);
  }
  setSetting(key: string, value: string, by: string, now = Date.now()) {
    this.settingsCache = undefined;
    this.db.prepare('INSERT INTO analytics_settings (key, value, updated_at, updated_by) VALUES (?, ?, ?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at, updated_by = excluded.updated_by').run(key, value, now, by);
  }
  /** Does the server accept installation, session and client events? Off until an admin turns it on. */
  collecting(): boolean { return this.setting('collect') === '1'; }
  settingsOut() {
    const r = this.db.prepare('SELECT key, value, updated_at AS updatedAt, updated_by AS updatedBy FROM analytics_settings').all() as Row[];
    return { collect: this.collecting(), changes: r };
  }

  // ---------- installations, sessions, events ----------

  private upsertInstallation(id: string, d: DeviceInfo | undefined, country: string | undefined, now: number) {
    const dev = {
      platform: clampStr(d?.platform, 24), manufacturer: clampStr(d?.manufacturer, 40), model: clampStr(d?.model, 60),
      os: clampStr(d?.os, 40), app: clampStr(d?.app, 24), screen: clampStr(d?.screen, 16), locale: clampStr(d?.locale, 12),
    };
    if (dev.screen && !/^\d{2,5}x\d{2,5}$/.test(dev.screen)) dev.screen = null;
    const c = country && /^[A-Z]{2}$/.test(country) ? country : null;
    // a field the app did not send keeps its earlier value (an update changes the app version, not the model)
    this.db.prepare(`INSERT INTO installations (installation_id, platform, manufacturer, model, os_version, app_version, screen, locale, country, first_seen, last_seen)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(installation_id) DO UPDATE SET
        platform = COALESCE(excluded.platform, platform), manufacturer = COALESCE(excluded.manufacturer, manufacturer), model = COALESCE(excluded.model, model),
        os_version = COALESCE(excluded.os_version, os_version), app_version = COALESCE(excluded.app_version, app_version), screen = COALESCE(excluded.screen, screen),
        locale = COALESCE(excluded.locale, locale), country = COALESCE(excluded.country, country), last_seen = MAX(last_seen, excluded.last_seen)`)
      .run(id, dev.platform, dev.manufacturer, dev.model, dev.os, dev.app, dev.screen, dev.locale, c, now, now);
  }

  /** An account used this installation (a signed-in request, a login, a sign-up). Older accounts on the same
   *  installation keep their rows: the history of who used it stays. */
  linkAccount(installationId: string, userId: string, how: 'seen' | 'login' | 'register', now = Date.now()) {
    if (!validClientId(installationId) || !userId) return;
    this.write(() => {
      this.upsertInstallation(installationId, undefined, undefined, now);
      this.linkInTx(installationId, userId, how, now);
    });
  }

  private linkInTx(installationId: string, userId: string, how: 'seen' | 'login' | 'register', now: number) {
    const logins = how === 'seen' ? 0 : 1;
    this.db.prepare(`INSERT INTO installation_accounts (installation_id, user_id, first_at, last_at, logins) VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(installation_id, user_id) DO UPDATE SET last_at = MAX(last_at, excluded.last_at), logins = logins + excluded.logins,
        logged_out_at = CASE WHEN excluded.logins > 0 THEN NULL ELSE logged_out_at END`).run(installationId, userId, now, now, logins);
    this.db.prepare(`UPDATE installations SET current_user_id = ?, auth_state = 'signed_in' WHERE installation_id = ?`).run(userId, installationId);
    // events of this session sent before the sign-in become the account's too (the same person on the same app run)
    if (how !== 'seen') this.db.prepare(`UPDATE app_sessions SET user_id = ? WHERE installation_id = ? AND user_id IS NULL AND ended_at IS NULL`).run(userId, installationId);
  }

  /**
   * One batch from the app. Each event is stored once (installation + the app's event id): a batch sent again
   * after a lost answer adds nothing. Times the app gives are kept when they are plausible (the last 7 days up to
   * 5 minutes ahead), otherwise the server's receive time is used.
   */
  ingest(input: IngestInput, ctx: IngestContext = {}): { accepted: number; duplicates: number; rejected: number } | { error: string } {
    const now = ctx.now ?? Date.now();
    if (!validClientId(input.installationId)) return { error: 'bad_installation' };
    const inst = input.installationId;
    const sid = input.sessionId === undefined || input.sessionId === null || input.sessionId === '' ? null : input.sessionId;
    if (sid !== null && !validClientId(sid)) return { error: 'bad_session' };
    const list = Array.isArray(input.events) ? (input.events as ClientEvent[]) : [];
    if (list.length > 100) return { error: 'too_many_events' };
    let accepted = 0, duplicates = 0, rejected = 0;
    this.write(() => {
      this.upsertInstallation(inst, input.device, ctx.country, now);
      if (ctx.userId) this.linkInTx(inst, ctx.userId, 'seen', now);
      const insert = this.db.prepare('INSERT OR IGNORE INTO player_events (installation_id, event_id, session_id, user_id, name, at, received_at, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
      for (const e of list) {
        const name = String(e?.name ?? '');
        if (!EVENT_SET.has(name) || !validClientId(e?.id)) { rejected++; continue; }
        const t = Number(e.at);
        const at = Number.isFinite(t) && t > now - 7 * DAY && t < now + 5 * 60_000 ? Math.floor(t) : now;
        const data = this.cleanData(name as EventName, e.data);
        const r = insert.run(inst, e.id as string, sid, ctx.userId ?? null, name, at, now, data ? JSON.stringify(data) : null);
        if (Number(r.changes) === 0) { duplicates++; continue; }
        accepted++;
        this.applyEvent(inst, sid, ctx.userId, name as EventName, at, data, input.device);
      }
    });
    return { accepted, duplicates, rejected };
  }

  private cleanData(name: EventName, raw: unknown): Record<string, string | number> | null {
    const fields = EVENT_FIELDS[name];
    if (!fields || !raw || typeof raw !== 'object') return null;
    const out: Record<string, string | number> = {};
    for (const [k, kind] of Object.entries(fields)) {
      const v = (raw as Record<string, unknown>)[k];
      if (v === undefined || v === null) continue;
      if (kind === 'int') out[k] = int(v, -1e12, 1e12);
      else { const s = clampStr(v, 80); if (s) out[k] = s; }
    }
    return Object.keys(out).length ? out : null;
  }

  /** What an event means for the session and the installation */
  private applyEvent(inst: string, sid: string | null, userId: string | undefined, name: EventName, at: number, data: Record<string, string | number> | null, dev?: DeviceInfo) {
    if (sid) {
      const fresh = this.db.prepare(`INSERT OR IGNORE INTO app_sessions (session_id, installation_id, user_id, platform, app_version, started_at, last_seen) VALUES (?, ?, ?, ?, ?, ?, ?)`)
        .run(sid, inst, userId ?? null, clampStr(dev?.platform, 24), clampStr(dev?.app, 24), at, at);
      if (Number(fresh.changes) > 0) this.db.prepare('UPDATE installations SET session_count = session_count + 1 WHERE installation_id = ?').run(inst);
      else this.db.prepare('UPDATE app_sessions SET started_at = MIN(started_at, ?), last_seen = MAX(last_seen, ?), user_id = COALESCE(user_id, ?) WHERE session_id = ? AND installation_id = ?').run(at, at, userId ?? null, sid, inst);
      if (name === 'heartbeat' || name === 'app_background' || name === 'session_ended') {
        const sec = int(data?.seconds, 0, HEARTBEAT_MAX_SECONDS);
        this.db.prepare(`UPDATE app_sessions SET heartbeats = heartbeats + ?, active_seconds = active_seconds + ? WHERE session_id = ? AND installation_id = ?`).run(name === 'heartbeat' ? 1 : 0, sec, sid, inst);
      }
      if (name === 'session_ended') this.db.prepare(`UPDATE app_sessions SET ended_at = MAX(?, started_at), end_reason = 'client' WHERE session_id = ? AND installation_id = ? AND ended_at IS NULL`).run(at, sid, inst);
      // back in the foreground after the session had already timed out: the same app run goes on
      if (name === 'app_foreground' || name === 'heartbeat') this.db.prepare(`UPDATE app_sessions SET ended_at = NULL, end_reason = NULL WHERE session_id = ? AND installation_id = ? AND end_reason = 'timeout'`).run(sid, inst);
    }
    // where the session is now: the scene, or inside a game its mode, or the lesson's step
    if (sid) {
      let place: string | null = null;
      if (name === 'screen' && data?.name) place = String(data.name);
      else if (name === 'game_start' && data?.mode) place = 'game:' + String(data.mode);
      else if (name === 'tutorial_step' && data?.step) place = 'tutorial:' + String(data.step);
      else if (name === 'tutorial_end') place = data?.done ? 'game:ai' : 'tutorial:' + String(data?.step ?? '');
      else if (name === 'game_end' && data?.mode) place = 'game_over:' + String(data.mode);
      if (place) this.db.prepare(`UPDATE app_sessions SET last_screen = ?, last_screen_at = ? WHERE session_id = ? AND installation_id = ? AND (last_screen_at IS NULL OR last_screen_at <= ?)`).run(clampStr(place, 48), at, sid, inst, at);
    }
    if (name === 'logout') {
      this.db.prepare(`UPDATE installations SET auth_state = 'signed_out' WHERE installation_id = ?`).run(inst);
      const who = userId ?? (this.db.prepare('SELECT current_user_id AS u FROM installations WHERE installation_id = ?').get(inst) as { u: string | null } | undefined)?.u;
      if (who) this.db.prepare('UPDATE installation_accounts SET logged_out_at = ? WHERE installation_id = ? AND user_id = ?').run(at, inst, who);
    }
    if ((name === 'login' || name === 'registration_completed') && userId) this.linkInTx(inst, userId, name === 'login' ? 'login' : 'register', at);
  }

  /** Sessions with no sign of life for SESSION_TIMEOUT_MS end at their last sign of life */
  sweepSessions(now = Date.now()): number {
    const r = this.db.prepare(`UPDATE app_sessions SET ended_at = last_seen, end_reason = 'timeout' WHERE ended_at IS NULL AND last_seen < ?`).run(now - SESSION_TIMEOUT_MS);
    return Number(r.changes);
  }

  /** App usage statistics older than the retention (395 days by default) are deleted: events, sessions, idle installations */
  prune(now = Date.now()): number {
    const cut = now - this.eventRetentionDays * DAY;
    const r = this.db.prepare('DELETE FROM player_events WHERE received_at < ?').run(cut);
    // the privacy rules (v4) promise app usage statistics are kept at most 13 months: sessions go after the same
    // time, and an installation not seen for that long goes with its account links
    this.db.prepare('DELETE FROM app_sessions WHERE started_at < ?').run(cut);
    this.db.prepare('DELETE FROM installations WHERE last_seen < ?').run(cut);
    return Number(r.changes);
  }

  // ---------- purchases ----------

  /** Record a purchase the server accepted, or bring its refund up to date. Keyed by the token's hash: the
   *  token itself is never stored here. Returns true when a row was added. */
  upsertPurchase(p: PurchaseInput, price?: CatalogPrice): boolean {
    const h = sha256(`${p.store}:${p.token}`);
    const have = this.db.prepare('SELECT id, status, verification, order_id AS orderId FROM purchases WHERE token_hash = ?').get(h) as { id: number; status: string; verification: string; orderId: string | null } | undefined;
    if (!have) {
      this.db.prepare(`INSERT INTO purchases (user_id, store, product_id, category, token_hash, order_id, at, status, verification, market, list_usd_micros, refunded_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(p.userId, p.store, p.productId, purchaseCategory(p.productId), h, p.orderId ?? null, p.at,
        p.refundedAt ? 'refunded' : 'completed', p.verified ? 'verified' : 'unverified', price?.market ?? p.market ?? null, usdMicros(price?.usd), p.refundedAt ?? null);
      return true;
    }
    if (p.refundedAt && have.status !== 'refunded') this.db.prepare(`UPDATE purchases SET status = 'refunded', refunded_at = ? WHERE id = ?`).run(p.refundedAt, have.id);
    // checked with Google later (never the other way round)
    if (p.verified && have.verification !== 'verified') this.db.prepare(`UPDATE purchases SET verification = 'verified' WHERE id = ?`).run(have.id);
    if (p.orderId && !have.orderId) this.db.prepare('UPDATE purchases SET order_id = ? WHERE id = ?').run(p.orderId, have.id);
    return false;
  }

  /** Google's order (Orders API): what the buyer paid, the tax, and the developer's revenue after fees */
  setOrder(store: string, token: string, o: OrderMoney, now = Date.now()) {
    const h = sha256(`${store}:${token}`);
    this.db.prepare(`UPDATE purchases SET order_state = ?, currency = ?, gross_micros = ?, tax_micros = ?, net_micros = ?, order_checked_at = ? WHERE token_hash = ?`)
      .run(o.state ?? null, o.currency ?? null, o.grossMicros ?? null, o.taxMicros ?? null, o.netMicros ?? null, now, h);
    if (o.state === 'REFUNDED') this.db.prepare(`UPDATE purchases SET status = 'refunded', refunded_at = COALESCE(refunded_at, ?) WHERE token_hash = ?`).run(now, h);
  }

  /** Purchases whose order should be (re)read: no order data yet, or not final the last time (at most once a day) */
  ordersToCheck(limit: number, now = Date.now()): { tokenHash: string; orderId: string | null }[] {
    return this.db.prepare(`SELECT token_hash AS tokenHash, order_id AS orderId FROM purchases WHERE store = 'play'
      AND (order_checked_at IS NULL OR (order_state IN ('PENDING', 'PENDING_REFUND', 'PROCESSED', 'PARTIALLY_REFUNDED') AND order_checked_at < ? AND at > ?))
      ORDER BY at DESC LIMIT ?`).all(now - DAY, now - 120 * DAY, limit) as { tokenHash: string; orderId: string | null }[];
  }

  // ---------- ad revenue reports ----------

  /** Store provider-reported revenue rows (a day, an ad unit, a country, a currency). The same key again
   *  replaces the row: AdMob revises recent days, the newest report wins. */
  importAdRevenue(rows: AdRevenueRow[], source: 'admob_api' | 'import', by: string | null, now = Date.now()): { saved: number; skipped: number } {
    let saved = 0, skipped = 0;
    this.write(() => {
      const st = this.db.prepare(`INSERT INTO ad_revenue_reports (day, provider, ad_unit, country, currency, earnings_micros, impressions, clicks, requests, matched_requests, source, imported_at, imported_by)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(day, provider, ad_unit, country, currency) DO UPDATE SET earnings_micros = excluded.earnings_micros, impressions = excluded.impressions, clicks = excluded.clicks,
          requests = excluded.requests, matched_requests = excluded.matched_requests, source = excluded.source, imported_at = excluded.imported_at, imported_by = excluded.imported_by`);
      for (const r of rows) {
        const cur = String(r.currency ?? '').toUpperCase();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(r.day) || !/^[A-Z]{3}$/.test(cur) || !Number.isFinite(r.earningsMicros) || r.earningsMicros < 0) { skipped++; continue; }
        const opt = (v: number | undefined) => (v === undefined || !Number.isFinite(v) || v < 0 ? null : Math.floor(v));
        st.run(r.day, clampStr(r.provider ?? 'admob', 24) ?? 'admob', clampStr(r.adUnit, 120) ?? '', clampStr(r.country, 8) ?? '', cur, Math.round(r.earningsMicros),
          opt(r.impressions), opt(r.clicks), opt(r.requests), opt(r.matchedRequests), source, now, by);
        saved++;
      }
    });
    return { saved, skipped };
  }

  // ---------- staff roles and the audit log ----------

  roleOf(email: string | undefined): StaffRole | undefined {
    if (!email) return undefined;
    this.rolesCache ??= new Map((this.db.prepare('SELECT email, role FROM admin_roles').all() as { email: string; role: StaffRole }[]).map((r) => [r.email, r.role]));
    return this.rolesCache.get(email.toLowerCase());
  }
  listRoles(): { email: string; role: StaffRole; grantedBy: string | null; at: number }[] {
    return this.db.prepare('SELECT email, role, granted_by AS grantedBy, at FROM admin_roles ORDER BY role, email').all() as { email: string; role: StaffRole; grantedBy: string | null; at: number }[];
  }
  setRole(email: string, role: StaffRole, by: string, now = Date.now()) {
    this.rolesCache = undefined;
    this.db.prepare('INSERT INTO admin_roles (email, role, granted_by, at) VALUES (?, ?, ?, ?) ON CONFLICT(email) DO UPDATE SET role = excluded.role, granted_by = excluded.granted_by, at = excluded.at').run(email.toLowerCase(), role, by, now);
  }
  removeRole(email: string): boolean {
    this.rolesCache = undefined;
    return Number(this.db.prepare('DELETE FROM admin_roles WHERE email = ?').run(email.toLowerCase()).changes) > 0;
  }

  audit(e: AuditEntry): number {
    const j = (v: unknown) => (v === undefined ? null : JSON.stringify(v).slice(0, 4000));
    const r = this.db.prepare(`INSERT INTO admin_audit_logs (at, admin_id, admin_email, role, action, target_user, previous_value, new_value, reason, ref, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
      .run(e.at ?? Date.now(), e.adminId, e.adminEmail ?? null, e.role ?? null, e.action.slice(0, 120), e.targetUser ?? null, j(e.previousValue), j(e.newValue), clampStr(e.reason, 500), clampStr(e.ref, 120), e.status ?? null);
    return Number(r.lastInsertRowid);
  }
  auditList(f: { target?: string; admin?: string; action?: string; before?: number; limit?: number }) {
    const where: string[] = [];
    const args: (string | number)[] = [];
    if (f.target) { where.push('target_user = ?'); args.push(f.target); }
    if (f.admin) { where.push('(admin_id = ? OR admin_email = ?)'); args.push(f.admin, f.admin.toLowerCase()); }
    if (f.action) { where.push('action LIKE ?'); args.push(`%${f.action}%`); }
    if (f.before) { where.push('id < ?'); args.push(f.before); }
    const lim = int(f.limit, 1, 200, 50);
    const rows = this.db.prepare(`SELECT id, at, admin_id AS adminId, admin_email AS adminEmail, role, action, target_user AS targetUser, previous_value AS previousValue, new_value AS newValue, reason, ref, status
      FROM admin_audit_logs ${where.length ? `WHERE ${where.join(' AND ')}` : ''} ORDER BY id DESC LIMIT ?`).all(...args, lim) as Row[];
    return { rows: rows.map((r) => ({ ...r, previousValue: parseJson(r.previousValue), newValue: parseJson(r.newValue) })), next: rows.length === lim ? rows[rows.length - 1].id : null };
  }

  // ---------- a player's record (right of access / erasure) ----------

  /** Everything this file keeps about an account's devices and sessions (the data export) */
  exportUser(userId: string) {
    return {
      installations: this.db.prepare(`SELECT i.installation_id AS installationId, i.platform, i.manufacturer, i.model, i.os_version AS os, i.app_version AS app, i.screen, i.locale, i.country,
        a.first_at AS firstAt, a.last_at AS lastAt, a.logins, a.logged_out_at AS loggedOutAt FROM installation_accounts a JOIN installations i USING (installation_id) WHERE a.user_id = ?`).all(userId),
      sessions: this.db.prepare('SELECT started_at AS startedAt, ended_at AS endedAt, active_seconds AS activeSeconds, platform, app_version AS app FROM app_sessions WHERE user_id = ? ORDER BY started_at').all(userId),
      events: this.db.prepare('SELECT name, at, data FROM player_events WHERE user_id = ? ORDER BY at').all(userId),
    };
  }

  /** An account deleted for good: its device links, sessions and events go. Purchase records keep the sale
   *  (money that changed hands; the user id is replaced) so revenue totals stay true, and so does the audit log. */
  forgetUser(userId: string) {
    this.write(() => {
      this.db.prepare('DELETE FROM player_events WHERE user_id = ?').run(userId);
      this.db.prepare('DELETE FROM app_sessions WHERE user_id = ?').run(userId);
      this.db.prepare('DELETE FROM installation_accounts WHERE user_id = ?').run(userId);
      this.db.prepare(`UPDATE installations SET current_user_id = NULL, auth_state = 'signed_out' WHERE current_user_id = ?`).run(userId);
      this.db.prepare(`UPDATE purchases SET user_id = 'deleted' WHERE user_id = ?`).run(userId);
    });
  }

  // ---------- reading: the dashboard ----------

  /** Players, revenue and Qut at a glance. `accounts` = the account list (users.json). */
  overview(accounts: AccountLite[], now = Date.now()) {
    this.sweepSessions(now);
    const c = this.clock;
    const today = c.dayStart(now);
    const w7 = today - 6 * DAY;
    const m30 = today - 29 * DAY;
    const reg = accounts.filter((a) => !!a.email);
    const activeIn = (from: number) => {
      const ids = new Set(reg.filter((a) => (a.lastSeen ?? 0) >= from).map((a) => a.id));
      for (const r of this.db.prepare('SELECT DISTINCT user_id AS u FROM app_sessions WHERE user_id IS NOT NULL AND last_seen >= ?').all(from) as { u: string }[]) ids.add(r.u);
      // installations nobody signed in to count as one player each
      const anon = (this.db.prepare(`SELECT COUNT(*) AS n FROM installations i WHERE i.last_seen >= ? AND NOT EXISTS (SELECT 1 FROM installation_accounts a WHERE a.installation_id = i.installation_id)`).get(from) as { n: number }).n;
      return { accounts: ids.size, anonymous: anon, total: ids.size + anon, ids };
    };
    const dau = activeIn(today), wau = activeIn(w7), mau = activeIn(m30);
    const one = (sql: string, ...a: (string | number)[]) => Number((this.db.prepare(sql).get(...a) as { n: number | null }).n ?? 0);
    const platforms = this.db.prepare(`SELECT COALESCE(platform, 'unknown') AS platform, COUNT(*) AS installations,
      (SELECT COUNT(DISTINCT a.user_id) FROM installation_accounts a JOIN installations j USING (installation_id) WHERE COALESCE(j.platform, 'unknown') = COALESCE(i.platform, 'unknown')) AS accounts
      FROM installations i GROUP BY COALESCE(platform, 'unknown') ORDER BY installations DESC`).all() as Row[];
    const finance = { today: this.revenue(today, today + DAY), week: this.revenue(w7, today + DAY), month: this.revenue(c.monthStart(now), today + DAY), last30: this.revenue(m30, today + DAY), lifetime: this.revenue(0, today + DAY) };
    const payers = this.db.prepare(`SELECT COUNT(DISTINCT user_id) AS n FROM purchases WHERE status = 'completed' AND verification = 'verified' AND user_id != 'deleted'`).get() as { n: number };
    const payers30 = this.db.prepare(`SELECT COUNT(DISTINCT user_id) AS n FROM purchases WHERE status = 'completed' AND verification = 'verified' AND user_id != 'deleted' AND at >= ?`).get(m30) as { n: number };
    const l30 = finance.last30;
    return {
      at: now,
      timeZoneOffsetMin: c.offsetMin,
      collecting: this.collecting(),
      players: {
        registered: reg.length,
        banned: reg.filter((a) => a.banned).length,
        installations: one('SELECT COUNT(*) AS n FROM installations'),
        anonymousInstallations: one(`SELECT COUNT(*) AS n FROM installations i WHERE NOT EXISTS (SELECT 1 FROM installation_accounts a WHERE a.installation_id = i.installation_id)`),
        signedOutInstallations: one(`SELECT COUNT(*) AS n FROM installations WHERE auth_state = 'signed_out'`),
        dau: dau.total, wau: wau.total, mau: mau.total,
        dauAccounts: dau.accounts, wauAccounts: wau.accounts, mauAccounts: mau.accounts,
        newToday: reg.filter((a) => a.createdAt >= today).length,
        returningToday: reg.filter((a) => a.createdAt < today && dau.ids.has(a.id)).length,
        activeSessions: one('SELECT COUNT(*) AS n FROM app_sessions WHERE ended_at IS NULL AND last_seen >= ?', now - SESSION_TIMEOUT_MS),
        trackedSessions: one('SELECT COUNT(*) AS n FROM app_sessions'),
        accountAppOpens: reg.reduce((s, a) => s + (a.usage?.sessions ?? 0), 0),
        // time in the app, counted per account from the start (/api/me/ping); needs no analytics collection
        accountPlaytimeSeconds: reg.reduce((s, a) => s + (a.usage?.seconds ?? 0), 0),
        accountsWithPlaytime: reg.filter((a) => (a.usage?.seconds ?? 0) > 0).length,
        platforms,
      },
      finance: {
        ...finance,
        payingUsers: payers.n,
        payingPercent: reg.length ? Math.round((payers.n / reg.length) * 10000) / 100 : 0,
        // last 30 days: revenue per active user and per paying user (USD, estimated where the order is not confirmed)
        arpuUsd30: mau.total ? round2(l30.totalUsd / mau.total) : null,
        arppuUsd30: payers30.n ? round2(l30.purchases.grossUsd / payers30.n) : null,
        payingUsers30: payers30.n,
      },
      economy: this.economy(0, today + DAY),
    };
  }

  /**
   * Revenue between two times. Purchases count only when completed and verified (pending, failed, refunded and
   * unverified ones are listed apart). Amounts:
   *   - listUsd: the catalogue price in USD (estimated — Google charges each country's own price)
   *   - confirmed: Google's order totals per currency, where the Orders API answered
   *   - ads: AdMob's reported earnings per currency (only imported / API rows; nothing is estimated from impressions)
   */
  revenue(from: number, to: number) {
    const p = this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(list_usd_micros), 0) AS gross,
        COALESCE(SUM(CASE WHEN store = 'itch' THEN list_usd_micros * ${this.itchFeeRate} ELSE list_usd_micros * ${this.playFeeRate} END), 0) AS fee,
        SUM(CASE WHEN list_usd_micros IS NULL THEN 1 ELSE 0 END) AS unpriced
      FROM purchases WHERE status = 'completed' AND verification = 'verified' AND at >= ? AND at < ?`).get(from, to) as Row;
    const byCat = this.db.prepare(`SELECT category, COUNT(*) AS n, COALESCE(SUM(list_usd_micros), 0) AS gross FROM purchases
      WHERE status = 'completed' AND verification = 'verified' AND at >= ? AND at < ? GROUP BY category`).all(from, to) as Row[];
    const refunds = this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(list_usd_micros), 0) AS gross FROM purchases WHERE status = 'refunded' AND verification = 'verified' AND refunded_at >= ? AND refunded_at < ?`).get(from, to) as Row;
    const unverified = this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(list_usd_micros), 0) AS gross FROM purchases WHERE verification = 'unverified' AND at >= ? AND at < ?`).get(from, to) as Row;
    const confirmed = this.db.prepare(`SELECT currency, COUNT(*) AS n, SUM(gross_micros) AS gross, SUM(tax_micros) AS tax, SUM(net_micros) AS net FROM purchases
      WHERE status = 'completed' AND verification = 'verified' AND gross_micros IS NOT NULL AND currency IS NOT NULL AND at >= ? AND at < ? GROUP BY currency`).all(from, to) as Row[];
    const confirmedCount = confirmed.reduce((s, r) => s + Number(r.n), 0);
    const dayFrom = from <= 0 ? '0000-00-00' : this.clock.day(from);
    const dayTo = this.clock.day(to - 1);
    const ads = this.db.prepare(`SELECT currency, SUM(earnings_micros) AS earnings, SUM(impressions) AS impressions, COUNT(DISTINCT day) AS days FROM ad_revenue_reports
      WHERE day >= ? AND day <= ? GROUP BY currency`).all(dayFrom, dayTo) as Row[];
    const adUsd = ads.filter((r) => r.currency === 'USD').reduce((s, r) => s + Number(r.earnings), 0) / 1e6;
    const grossUsd = Number(p.gross) / 1e6;
    const refundUsd = Number(refunds.gross) / 1e6;
    const feeUsd = Number(p.fee) / 1e6;
    return {
      from, to,
      purchases: {
        count: Number(p.n),
        grossUsd: round2(grossUsd),
        platformFeeUsd: round2(feeUsd),
        estimatedNetUsd: round2(grossUsd - feeUsd),
        unpriced: Number(p.unpriced ?? 0),
        byCategory: Object.fromEntries(byCat.map((r) => [r.category, { count: Number(r.n), grossUsd: round2(Number(r.gross) / 1e6) }])),
        refunds: { count: Number(refunds.n), grossUsd: round2(refundUsd) },
        unverified: { count: Number(unverified.n), grossUsd: round2(Number(unverified.gross) / 1e6) },
        confirmed: confirmed.map((r) => ({ currency: r.currency, count: Number(r.n), gross: micros(r.gross), tax: micros(r.tax), net: micros(r.net), fee: r.gross !== null && r.tax !== null && r.net !== null ? micros(Number(r.gross) - Number(r.tax) - Number(r.net)) : null })),
        confirmedCount,
        basis: confirmedCount === Number(p.n) && Number(p.n) > 0 ? 'confirmed' : 'estimated',
      },
      ads: {
        reported: ads.map((r) => ({ currency: r.currency, earnings: micros(r.earnings), impressions: r.impressions === null ? null : Number(r.impressions), days: Number(r.days), ecpm: r.impressions ? round2((Number(r.earnings) / 1e6 / Number(r.impressions)) * 1000) : null })),
        usd: round2(adUsd),
        available: ads.length > 0,
      },
      totalUsd: round2(grossUsd + adUsd),
    };
  }

  /** Qut in and out between two times, by category (the ledger; 'opening' = balances moved in from users.json) */
  economy(from: number, to: number) {
    const rows = this.db.prepare(`SELECT ${CATEGORY_SQL} AS category, SUM(CASE WHEN delta > 0 THEN delta ELSE 0 END) AS earned, SUM(CASE WHEN delta < 0 THEN -delta ELSE 0 END) AS spent, COUNT(*) AS n
      FROM ledger WHERE at >= ? AND at < ? GROUP BY category`).all(from, to) as Row[];
    const by = Object.fromEntries(CATEGORIES.map((k) => [k, { earned: 0, spent: 0, count: 0 }]));
    for (const r of rows) by[r.category] = { earned: Number(r.earned), spent: Number(r.spent), count: Number(r.n) };
    const flow = rows.filter((r) => r.category !== 'opening');
    const supply = this.db.prepare('SELECT COALESCE(SUM(qut), 0) AS s, COUNT(*) AS n, MAX(qut) AS mx FROM wallets').get() as Row;
    return {
      from, to,
      supply: Number(supply.s),
      wallets: Number(supply.n),
      largestBalance: Number(supply.mx ?? 0),
      earned: flow.reduce((s, r) => s + Number(r.earned), 0),
      spent: flow.reduce((s, r) => s + Number(r.spent), 0),
      byCategory: by,
      fromAds: by.ad.earned,
      fromGameplay: by.gameplay.earned,
      fromPurchases: by.purchase.earned,
      fromEvents: by.event.earned,
      fromAdmins: by.admin.earned - by.admin.spent,
      onChests: by.chest.spent,
      onRulers: by.ruler.spent,
      duplicateCompensation: (this.db.prepare(`SELECT COALESCE(SUM(delta), 0) AS s FROM ledger WHERE kind = 'duplicate' AND at >= ? AND at < ?`).get(from, to) as Row).s,
    };
  }

  /** The economy day by day (charts) */
  economySeries(from: number, to: number) {
    const o = this.clock.offsetMin * 60_000;
    return (this.db.prepare(`SELECT ((at + ?) / ${DAY}) AS d, ${CATEGORY_SQL} AS category, SUM(CASE WHEN delta > 0 THEN delta ELSE 0 END) AS earned, SUM(CASE WHEN delta < 0 THEN -delta ELSE 0 END) AS spent
      FROM ledger WHERE at >= ? AND at < ? AND kind != 'migrate' GROUP BY d, category ORDER BY d`).all(o, from, to) as Row[])
      .map((r) => ({ day: new Date(Number(r.d) * DAY).toISOString().slice(0, 10), category: r.category, earned: Number(r.earned), spent: Number(r.spent) }));
  }

  // ---------- a player ----------

  /** One player's transactions, newest first, with the balance before and after each */
  playerLedger(userId: string, f: { category?: string; from?: number; to?: number; before?: number; limit?: number } = {}) {
    const where = ['user_id = ?'];
    const args: (string | number)[] = [userId];
    if (f.category && (CATEGORIES as readonly string[]).includes(f.category)) { where.push(`${CATEGORY_SQL} = ?`); args.push(f.category); }
    if (f.from) { where.push('at >= ?'); args.push(f.from); }
    if (f.to) { where.push('at < ?'); args.push(f.to); }
    if (f.before) { where.push('id < ?'); args.push(f.before); }
    const lim = int(f.limit, 1, 200, 50);
    const rows = this.db.prepare(`SELECT id, at, kind, delta, balance, note, idem_key AS ref, ${CATEGORY_SQL} AS category FROM ledger WHERE ${where.join(' AND ')} ORDER BY id DESC LIMIT ?`).all(...args, lim) as Row[];
    return {
      rows: rows.map((r) => ({ id: r.id, at: r.at, type: r.kind, category: r.category, amount: r.delta, currency: 'QUT', previousBalance: r.balance - r.delta, newBalance: r.balance, note: r.note, ref: r.ref, status: 'completed', source: r.category })),
      next: rows.length === lim ? rows[rows.length - 1].id : null,
    };
  }

  /** One player's Qut by category, ads watched, purchases, devices and sessions */
  playerSummary(userId: string, now = Date.now()) {
    const c = this.clock;
    const today = c.dayStart(now);
    const cats = this.db.prepare(`SELECT ${CATEGORY_SQL} AS category, SUM(CASE WHEN delta > 0 THEN delta ELSE 0 END) AS earned, SUM(CASE WHEN delta < 0 THEN -delta ELSE 0 END) AS spent, COUNT(*) AS n FROM ledger WHERE user_id = ? GROUP BY category`).all(userId) as Row[];
    const by = Object.fromEntries(cats.map((r) => [r.category, { earned: Number(r.earned), spent: Number(r.spent), count: Number(r.n) }]));
    const flow = cats.filter((r) => r.category !== 'opening');
    const adsSince = (t: number) => (this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(delta), 0) AS q FROM ledger WHERE user_id = ? AND kind = 'video' AND at >= ?`).get(userId, t) as Row);
    const lastAd = this.db.prepare(`SELECT MAX(at) AS t FROM (SELECT MAX(at) AS at FROM ledger WHERE user_id = ? AND kind = 'video' UNION ALL SELECT MAX(at) FROM player_events WHERE user_id = ? AND name LIKE 'ad_%')`).get(userId, userId) as Row;
    const adEvents = this.db.prepare(`SELECT name, COUNT(*) AS n FROM player_events WHERE user_id = ? AND name LIKE 'ad_%' GROUP BY name`).all(userId) as Row[];
    const purchases = this.db.prepare(`SELECT id, store, product_id AS productId, category, at, status, verification, market, list_usd_micros AS listUsdMicros, currency, gross_micros AS grossMicros, tax_micros AS taxMicros, net_micros AS netMicros, order_state AS orderState, refunded_at AS refundedAt,
      CASE WHEN order_id IS NULL THEN NULL ELSE substr(order_id, 1, 6) || '…' || substr(order_id, -4) END AS orderRef FROM purchases WHERE user_id = ? ORDER BY at DESC`).all(userId) as Row[];
    const paid = purchases.filter((p) => p.status === 'completed' && p.verification === 'verified');
    const confirmedSpend: Record<string, number> = {};
    for (const p of paid) if (p.grossMicros !== null && p.currency) confirmedSpend[p.currency] = (confirmedSpend[p.currency] ?? 0) + Number(p.grossMicros);
    const devices = this.db.prepare(`SELECT i.installation_id AS installationId, i.platform, i.manufacturer, i.model, i.os_version AS os, i.app_version AS app, i.screen, i.country, i.first_seen AS firstSeen, i.last_seen AS lastSeen, i.session_count AS sessions,
      a.first_at AS linkedAt, a.last_at AS lastUsed, a.logins, a.logged_out_at AS loggedOutAt, (i.current_user_id = a.user_id AND i.auth_state = 'signed_in') AS current
      FROM installation_accounts a JOIN installations i USING (installation_id) WHERE a.user_id = ? ORDER BY a.last_at DESC`).all(userId) as Row[];
    const sess = this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(active_seconds), 0) AS sec, MIN(started_at) AS first, MAX(last_seen) AS last FROM app_sessions WHERE user_id = ?`).get(userId) as Row;
    const firstInstall = this.db.prepare(`SELECT MIN(i.first_seen) AS t FROM installation_accounts a JOIN installations i USING (installation_id) WHERE a.user_id = ?`).get(userId) as Row;
    const ads = { today: adsSince(today), week: adsSince(today - 6 * DAY), month: adsSince(c.monthStart(now)), lifetime: adsSince(0) };
    return {
      qut: {
        earned: flow.reduce((s, r) => s + Number(r.earned), 0),
        spent: flow.reduce((s, r) => s + Number(r.spent), 0),
        opening: by.opening?.earned ?? 0,
        byCategory: by,
      },
      ads: {
        rewardedToday: Number(ads.today.n), rewardedWeek: Number(ads.week.n), rewardedMonth: Number(ads.month.n), rewardedLifetime: Number(ads.lifetime.n),
        qutFromAds: Number(ads.lifetime.q),
        lastInteraction: lastAd.t ?? null,
        clientEvents: Object.fromEntries(adEvents.map((r) => [r.name, Number(r.n)])),
      },
      money: {
        purchases: paid.length,
        refunds: purchases.filter((p) => p.status === 'refunded').length,
        unverified: purchases.filter((p) => p.verification === 'unverified').length,
        listUsd: round2(paid.reduce((s, p) => s + Number(p.listUsdMicros ?? 0), 0) / 1e6),
        confirmed: Object.entries(confirmedSpend).map(([currency, m]) => ({ currency, gross: m / 1e6 })),
        list: purchases.map((p) => ({ ...p, listUsd: p.listUsdMicros === null ? null : Number(p.listUsdMicros) / 1e6, gross: micros(p.grossMicros), tax: micros(p.taxMicros), net: micros(p.netMicros) })),
      },
      devices,
      sessions: { count: Number(sess.n), activeSeconds: Number(sess.sec), first: sess.first ?? null, last: sess.last ?? null },
      firstInstall: firstInstall.t ?? null,
    };
  }

  /** The player's rulers with where and when each came. `owned` = the account's ruler ids as the game counts
   *  them (with the old "civ:level" ids); the inventory gives source and time. */
  playerCollection(userId: string, ownedIds: string[], catalog: Map<string, RulerInfo>, legacyOf: Map<string, string>) {
    const inv = this.db.prepare('SELECT item, source, at FROM inventory WHERE user_id = ?').all(userId) as { item: string; source: string; at: number }[];
    const came = new Map<string, { source: string; at: number }>();
    for (const x of inv) {
      const id = catalog.has(x.item) ? x.item : legacyOf.get(x.item);
      if (id && !came.has(id)) came.set(id, x);
    }
    const dups = this.duplicateDrops(userId);
    const rulers = ownedIds.map((id) => {
      const r = catalog.get(id)!;
      const src = came.get(id);
      return { id, name: r?.name ?? id, rarity: r?.rarity ?? '?', civId: r?.civId, civName: r?.civName, acquiredAt: src?.at ?? null, source: src ? acquisitionOf(src.source) : 'free', rawSource: src?.source ?? null, duplicates: dups.get(id) ?? 0 };
    });
    const count = (rar: string) => rulers.filter((r) => r.rarity === rar).length;
    return {
      rulers,
      stats: { standard: count('standard'), rare: count('rare'), epic: count('epic'), legendary: count('legendary'), unique: rulers.length, duplicateDrops: [...dups.values()].reduce((a, b) => a + b, 0) },
    };
  }

  /** How many times each ruler came again from a chest to this account (paid as duplicate Qut) */
  private duplicateDrops(userId?: string): Map<string, number> {
    const rows = (userId
      ? this.db.prepare(`SELECT note FROM ledger WHERE kind = 'duplicate' AND user_id = ?`).all(userId)
      : this.db.prepare(`SELECT note FROM ledger WHERE kind = 'duplicate'`).all()) as { note: string | null }[];
    const m = new Map<string, number>();
    for (const r of rows) for (const id of (r.note ?? '').split(',').filter(Boolean)) m.set(id, (m.get(id) ?? 0) + 1);
    return m;
  }

  /** Player list: search by name/username/e-mail/id, sort, paginate. The account fields come from users.json;
   *  the Qut balance, ads and spending from this file (one query each for the page, not per row). */
  playerPage(accounts: (AccountLite & { name: string; username?: string; qut: number })[], f: { q?: string; sort?: string; page?: number; size?: number; showEmail: boolean }) {
    const q = (f.q ?? '').trim().toLowerCase();
    let list = q ? accounts.filter((a) => [a.name, a.username, f.showEmail ? a.email : undefined, a.id].some((v) => v?.toLowerCase().includes(q))) : accounts;
    const ads = new Map((this.db.prepare(`SELECT user_id AS u, COUNT(*) AS n FROM ledger WHERE kind = 'video' GROUP BY user_id`).all() as Row[]).map((r) => [r.u as string, Number(r.n)]));
    const spend = new Map((this.db.prepare(`SELECT user_id AS u, COUNT(*) AS n, COALESCE(SUM(list_usd_micros), 0) AS usd FROM purchases WHERE status = 'completed' AND verification = 'verified' GROUP BY user_id`).all() as Row[]).map((r) => [r.u as string, { n: Number(r.n), usd: Number(r.usd) / 1e6 }]));
    const plat = new Map<string, string[]>();
    for (const r of this.db.prepare(`SELECT DISTINCT a.user_id AS u, COALESCE(i.platform, '?') AS p FROM installation_accounts a JOIN installations i USING (installation_id)`).all() as Row[]) (plat.get(r.u) ?? plat.set(r.u, []).get(r.u)!).push(r.p);
    const rows = list.map((a) => ({ id: a.id, name: a.name, username: a.username, email: f.showEmail ? a.email : undefined, createdAt: a.createdAt, lastSeen: a.lastSeen ?? null, banned: !!a.banned, qut: a.qut, playtimeSeconds: a.usage?.seconds ?? 0, adsWatched: ads.get(a.id) ?? 0, purchases: spend.get(a.id)?.n ?? 0, spentUsd: round2(spend.get(a.id)?.usd ?? 0), platforms: plat.get(a.id) ?? [] }));
    const key = f.sort ?? 'lastSeen';
    const sorters: Record<string, (r: (typeof rows)[number]) => number> = { lastSeen: (r) => r.lastSeen ?? 0, createdAt: (r) => r.createdAt, qut: (r) => r.qut, playtime: (r) => r.playtimeSeconds, ads: (r) => r.adsWatched, spent: (r) => r.spentUsd };
    const by = sorters[key] ?? sorters.lastSeen;
    rows.sort((a, b) => by(b) - by(a) || a.name.localeCompare(b.name));
    const size = int(f.size, 5, 100, 25);
    const page = int(f.page, 1, 1e6, 1);
    return { total: rows.length, page, size, rows: rows.slice((page - 1) * size, page * size) };
  }

  // ---------- ads ----------

  ads(from: number, to: number, now = Date.now()) {
    const ev = this.db.prepare(`SELECT name, COUNT(*) AS n FROM player_events WHERE name LIKE 'ad_%' AND at >= ? AND at < ? GROUP BY name`).all(from, to) as Row[];
    const e = Object.fromEntries(ev.map((r) => [r.name, Number(r.n)]));
    const rewards = this.db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM(delta), 0) AS q, COUNT(DISTINCT user_id) AS users FROM ledger WHERE kind = 'video' AND at >= ? AND at < ?`).get(from, to) as Row;
    const paid = this.db.prepare(`SELECT json_extract(data, '$.currency') AS currency, SUM(json_extract(data, '$.valueMicros')) AS v, COUNT(*) AS n FROM player_events WHERE name = 'ad_paid' AND at >= ? AND at < ? GROUP BY currency`).all(from, to) as Row[];
    const rev = this.revenue(from, to).ads;
    const today = this.clock.dayStart(now);
    const top = this.db.prepare(`SELECT user_id AS userId, COUNT(*) AS n, SUM(delta) AS qut, MAX(at) AS last FROM ledger WHERE kind = 'video' AND at >= ? AND at < ? GROUP BY user_id ORDER BY n DESC LIMIT 20`).all(from, to) as Row[];
    const daily = (this.db.prepare(`SELECT day, currency, SUM(earnings_micros) AS e, SUM(impressions) AS i FROM ad_revenue_reports WHERE day >= ? AND day <= ? GROUP BY day, currency ORDER BY day`)
      .all(from <= 0 ? '0000-00-00' : this.clock.day(from), this.clock.day(to - 1)) as Row[]).map((r) => ({ day: r.day, currency: r.currency, earnings: Number(r.e) / 1e6, impressions: r.i === null ? null : Number(r.i), ecpm: r.i ? round2((Number(r.e) / 1e6 / Number(r.i)) * 1000) : null }));
    const rewardsDaily = (this.db.prepare(`SELECT ((at + ?) / ${DAY}) AS d, COUNT(*) AS n, SUM(delta) AS q FROM ledger WHERE kind = 'video' AND at >= ? AND at < ? GROUP BY d ORDER BY d`).all(this.clock.offsetMin * 60_000, from, to) as Row[])
      .map((r) => ({ day: new Date(Number(r.d) * DAY).toISOString().slice(0, 10), rewards: Number(r.n), qut: Number(r.q) }));
    return {
      from, to,
      clientEvents: {
        requests: e.ad_request ?? 0, loaded: e.ad_loaded ?? 0, failedRequests: e.ad_load_failed ?? 0, impressions: e.ad_impression ?? 0,
        rewardedStarts: e.ad_rewarded_start ?? 0, rewardedCompletions: e.ad_rewarded_complete ?? 0, showFailures: e.ad_show_failed ?? 0,
      },
      // AdMob's server-side verification callbacks that paid Qut: the only count of rewards granted
      rewardsGranted: { count: Number(rewards.n), qut: Number(rewards.q), players: Number(rewards.users) },
      reportedRevenue: rev,
      impressionLevelEstimate: paid.map((r) => ({ currency: r.currency, value: Number(r.v ?? 0) / 1e6, events: Number(r.n) })),
      topPlayers: top,
      daily, rewardsDaily,
      lastImport: this.db.prepare('SELECT MAX(imported_at) AS t, MAX(day) AS day FROM ad_revenue_reports').get() as Row,
      todayStart: today,
    };
  }

  // ---------- rulers and chests ----------

  /** Every ruler: owners (accounts holding it, from the inventory), how it came, duplicate drops, Qut and money it
   *  brought. `legacyOf` maps an old "civ:level" id to its roster ruler. `userIds`, when given, limits to those
   *  accounts (the platform filter). */
  rulers(catalog: RulerInfo[], legacyOf: Map<string, string>, f: { from?: number; to?: number; source?: string; userIds?: Set<string> } = {}) {
    const byId = new Map(catalog.map((r) => [r.id, r]));
    const resolve = (item: string) => (byId.has(item) ? item : legacyOf.get(item));
    const stats = new Map<string, { owners: Set<string>; bySource: Record<string, number>; storeQut: number; storeBuys: number; chestDrops: number; duplicateDrops: number; moneyBuys: number; moneyUsd: number }>();
    const get = (id: string) => {
      let s = stats.get(id);
      if (!s) stats.set(id, (s = { owners: new Set(), bySource: {}, storeQut: 0, storeBuys: 0, chestDrops: 0, duplicateDrops: 0, moneyBuys: 0, moneyUsd: 0 }));
      return s;
    };
    const inRange = (at: number) => (f.from === undefined || at >= f.from) && (f.to === undefined || at < f.to);
    const okUser = (u: string) => !f.userIds || f.userIds.has(u);
    for (const r of this.db.prepare('SELECT user_id AS u, item, source, at FROM inventory').all() as { u: string; item: string; source: string; at: number }[]) {
      const id = resolve(r.item);
      if (!id || !okUser(r.u) || !inRange(r.at)) continue;
      const src = acquisitionOf(r.source);
      if (f.source && src !== f.source) continue;
      const s = get(id);
      if (s.owners.has(r.u)) continue; // the old and new id of one ruler count once
      s.owners.add(r.u);
      s.bySource[src] = (s.bySource[src] ?? 0) + 1;
    }
    // Qut spent per ruler: single purchases (note = the ruler id); a collection's total is split evenly over its rulers
    for (const r of this.db.prepare(`SELECT user_id AS u, kind, delta, note, at FROM ledger WHERE (kind = 'ruler' OR kind LIKE 'collection:%') AND delta < 0`).all() as Row[]) {
      if (!okUser(r.u) || !inRange(r.at)) continue;
      const ids = String(r.note ?? '').split(',').filter((x) => byId.has(x));
      for (const id of ids) { const s = get(id); s.storeQut += -Number(r.delta) / ids.length; s.storeBuys++; }
    }
    // chest drops (new and duplicate) from the chest rows
    for (const o of this.chestOpenings(f.from, f.to)) {
      if (!okUser(o.userId)) continue;
      for (const d of o.drops) { if (!byId.has(d.id)) continue; const s = get(d.id); s.chestDrops++; if (d.duplicate) s.duplicateDrops++; }
    }
    // real-money ruler products (king_<civ>_<level>, pack_…) map to the old "civ:level" ids
    for (const p of this.db.prepare(`SELECT user_id AS u, product_id AS pid, list_usd_micros AS usd, at FROM purchases WHERE category = 'rulers' AND status = 'completed' AND verification = 'verified'`).all() as Row[]) {
      if (!okUser(p.u) || !inRange(p.at)) continue;
      const m = /^(king|pack)_([a-z]+)_(1|2|3|all|23)$/.exec(String(p.pid));
      if (!m) continue;
      const levels = m[3] === 'all' ? [1, 2, 3] : m[3] === '23' ? [2, 3] : [Number(m[3])];
      const ids = levels.map((l) => [...legacyOf.entries()].find(([k]) => k.toLowerCase() === `${m[2]}:${l}`)?.[1]).filter((x): x is string => !!x);
      for (const id of ids) { const s = get(id); s.moneyBuys++; s.moneyUsd += Number(p.usd ?? 0) / 1e6 / ids.length; }
    }
    const rows = catalog.map((r) => {
      const s = stats.get(r.id);
      return {
        id: r.id, name: r.name, rarity: r.rarity, civId: r.civId, civName: r.civName,
        owners: s?.owners.size ?? 0,
        // copies that ever reached accounts: the one each owner holds plus every duplicate drop (paid out as Qut)
        copies: (s?.owners.size ?? 0) + (s?.duplicateDrops ?? 0),
        bySource: s?.bySource ?? {},
        storePurchases: s?.storeBuys ?? 0,
        chestDrops: s?.chestDrops ?? 0,
        duplicateDrops: s?.duplicateDrops ?? 0,
        qutRevenue: Math.round(s?.storeQut ?? 0),
        moneyPurchases: s?.moneyBuys ?? 0,
        moneyUsd: round2(s?.moneyUsd ?? 0),
      };
    });
    const rar = ['standard', 'rare', 'epic', 'legendary'].map((k) => {
      const list = rows.filter((r) => r.rarity === k);
      return { rarity: k, rulers: list.length, owned: list.filter((r) => r.owners > 0).length, ownerships: list.reduce((s, r) => s + r.owners, 0), copies: list.reduce((s, r) => s + r.copies, 0) };
    });
    return {
      totals: { ownerships: rows.reduce((s, r) => s + r.owners, 0), uniqueOwned: rows.filter((r) => r.owners > 0).length, rulers: rows.length, copies: rows.reduce((s, r) => s + r.copies, 0) },
      byRarity: rar,
      rows,
    };
  }

  /** Chest openings read back from the ledger: paid chests (chest:<id>, note = the drops), free ones
   *  (starter:chest, streak:N:chest, note = <chest>:<drops>), with which drops were duplicates */
  chestOpenings(from?: number, to?: number) {
    const rows = this.db.prepare(`SELECT id, user_id AS u, at, kind, delta, note FROM ledger WHERE (kind LIKE 'chest:%' OR kind LIKE '%:chest' OR kind = 'duplicate') AND at >= ? AND at < ? ORDER BY id`).all(from ?? 0, to ?? 8.64e15) as Row[];
    const dupAt = new Map<string, string[]>();
    for (const r of rows) if (r.kind === 'duplicate') dupAt.set(`${r.u}:${r.at}`, String(r.note ?? '').split(',').filter(Boolean));
    const out: { userId: string; at: number; chestId: string; paid: boolean; cost: number; drops: { id: string; duplicate: boolean }[] }[] = [];
    for (const r of rows) {
      if (r.kind === 'duplicate') continue;
      let chestId: string, list: string;
      const paid = r.kind.startsWith('chest:');
      if (paid) { chestId = r.kind.slice(6); list = String(r.note ?? ''); }
      else { const n = String(r.note ?? ''); const i = n.indexOf(':'); chestId = i < 0 ? n : n.slice(0, i); list = i < 0 ? '' : n.slice(i + 1); }
      const dups = [...(dupAt.get(`${r.u}:${r.at}`) ?? [])];
      const drops = list.split(',').filter(Boolean).map((id) => {
        const k = dups.indexOf(id);
        if (k >= 0) dups.splice(k, 1);
        return { id, duplicate: k >= 0 };
      });
      out.push({ userId: r.u, at: r.at, chestId, paid, cost: paid ? -Number(r.delta) : 0, drops });
    }
    return out;
  }

  /** Per chest: openings, Qut spent, drops by rarity against the configured odds */
  chests(catalog: RulerInfo[], config: ChestConfig[], from?: number, to?: number) {
    const rarityOf = new Map(catalog.map((r) => [r.id, r.rarity]));
    const RAR = ['standard', 'rare', 'epic', 'legendary'];
    const by = new Map<string, { opened: number; paid: number; free: number; qut: number; drops: Record<string, number>; duplicates: number; players: Set<string> }>();
    for (const o of this.chestOpenings(from, to)) {
      let s = by.get(o.chestId);
      if (!s) by.set(o.chestId, (s = { opened: 0, paid: 0, free: 0, qut: 0, drops: Object.fromEntries(RAR.map((k) => [k, 0])), duplicates: 0, players: new Set() }));
      s.opened++;
      if (o.paid) { s.paid++; s.qut += o.cost; } else s.free++;
      s.players.add(o.userId);
      for (const d of o.drops) { const r = rarityOf.get(d.id) ?? 'unknown'; s.drops[r] = (s.drops[r] ?? 0) + 1; if (d.duplicate) s.duplicates++; }
    }
    const ids = [...new Set([...config.map((c) => c.id), ...by.keys()])];
    return ids.map((id) => {
      const s = by.get(id);
      const cfg = config.find((c) => c.id === id);
      const total = s ? Object.values(s.drops).reduce((a, b) => a + b, 0) : 0;
      const oddsSum = cfg ? cfg.odds.reduce((a, b) => a + b, 0) : 0;
      return {
        id,
        cost: cfg?.cost ?? null,
        opened: s?.opened ?? 0, purchases: s?.paid ?? 0, freeOpenings: s?.free ?? 0,
        qutSpent: s?.qut ?? 0,
        // chests are sold only for Qut: no real-money sale exists for them
        moneyRevenueUsd: 0,
        rewards: total,
        duplicates: s?.duplicates ?? 0,
        players: s?.players.size ?? 0,
        byRarity: RAR.map((k, i) => ({
          rarity: k,
          count: s?.drops[k] ?? 0,
          actualPercent: total ? round2(((s?.drops[k] ?? 0) / total) * 100) : null,
          configuredPercent: cfg && oddsSum ? round2(((cfg.odds[i] ?? 0) / oddsSum) * 100) : null,
        })),
      };
    });
  }

  // ---------- purchases and reports ----------

  purchaseList(f: { from?: number; to?: number; status?: string; category?: string; userId?: string; page?: number; size?: number }) {
    const where: string[] = [];
    const args: (string | number)[] = [];
    if (f.from !== undefined) { where.push('at >= ?'); args.push(f.from); }
    if (f.to !== undefined) { where.push('at < ?'); args.push(f.to); }
    if (f.status === 'completed' || f.status === 'refunded') { where.push('status = ?'); args.push(f.status); }
    if (f.status === 'unverified') where.push(`verification = 'unverified'`);
    if (f.category && ['coins', 'rulers', 'chests', 'other'].includes(f.category)) { where.push('category = ?'); args.push(f.category); }
    if (f.userId) { where.push('user_id = ?'); args.push(f.userId); }
    const w = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const size = int(f.size, 5, 200, 50);
    const page = int(f.page, 1, 1e6, 1);
    const total = (this.db.prepare(`SELECT COUNT(*) AS n FROM purchases ${w}`).get(...args) as Row).n;
    const rows = this.db.prepare(`SELECT id, user_id AS userId, store, product_id AS productId, category, at, status, verification, market, list_usd_micros AS listUsdMicros,
      currency, gross_micros AS grossMicros, tax_micros AS taxMicros, net_micros AS netMicros, order_state AS orderState, refunded_at AS refundedAt,
      substr(token_hash, 1, 12) AS tokenRef, CASE WHEN order_id IS NULL THEN NULL ELSE substr(order_id, 1, 6) || '…' || substr(order_id, -4) END AS orderRef
      FROM purchases ${w} ORDER BY at DESC LIMIT ? OFFSET ?`).all(...args, size, (page - 1) * size) as Row[];
    return { total: Number(total), page, size, rows: rows.map((r) => ({ ...r, listUsd: r.listUsdMicros === null ? null : Number(r.listUsdMicros) / 1e6, gross: micros(r.grossMicros), tax: micros(r.taxMicros), net: micros(r.netMicros) })) };
  }

  /** Day-by-day money report for a range: one row per day, USD (purchases at list price, estimated; ads as
   *  reported in USD), plus confirmed order totals per currency for the whole range */
  financialReport(r: Range) {
    const days: Row[] = [];
    const first = r.from <= 0 ? this.firstActivity() : r.from;
    const start = this.clock.dayStart(first);
    for (let t = start; t < r.to && days.length < 1200; t += DAY) {
      const rev = this.revenue(t, t + DAY);
      days.push({
        day: this.clock.day(t),
        adsUsd: rev.ads.usd,
        coinPacksUsd: rev.purchases.byCategory.coins?.grossUsd ?? 0,
        rulersUsd: rev.purchases.byCategory.rulers?.grossUsd ?? 0,
        chestsUsd: rev.purchases.byCategory.chests?.grossUsd ?? 0,
        otherUsd: rev.purchases.byCategory.other?.grossUsd ?? 0,
        grossUsd: round2(rev.purchases.grossUsd + rev.ads.usd),
        refundsUsd: rev.purchases.refunds.grossUsd,
        platformFeeUsd: rev.purchases.platformFeeUsd,
        estimatedNetUsd: round2(rev.purchases.estimatedNetUsd - rev.purchases.refunds.grossUsd + rev.ads.usd),
        purchases: rev.purchases.count,
        refunds: rev.purchases.refunds.count,
        adsReported: rev.ads.available,
      });
    }
    const whole = this.revenue(r.from, r.to);
    const sum = (k: string) => round2(days.reduce((s, d) => s + Number(d[k] ?? 0), 0));
    return {
      range: r,
      days,
      totals: {
        adsUsd: sum('adsUsd'), coinPacksUsd: sum('coinPacksUsd'), rulersUsd: sum('rulersUsd'), chestsUsd: sum('chestsUsd'), otherUsd: sum('otherUsd'),
        grossUsd: sum('grossUsd'), refundsUsd: sum('refundsUsd'), platformFeeUsd: sum('platformFeeUsd'), estimatedNetUsd: sum('estimatedNetUsd'),
      },
      confirmed: whole.purchases.confirmed,
      adsByCurrency: whole.ads.reported,
      unverified: whole.purchases.unverified,
      feeRates: { play: this.playFeeRate, itch: this.itchFeeRate },
    };
  }

  private firstActivity(): number {
    const r = this.db.prepare(`SELECT MIN(t) AS t FROM (SELECT MIN(at) AS t FROM purchases UNION ALL SELECT MIN(imported_at) FROM ad_revenue_reports)`).get() as Row;
    const d = this.db.prepare('SELECT MIN(day) AS d FROM ad_revenue_reports').get() as Row;
    const fromDay = d.d ? this.clock.parseDay(d.d) : undefined;
    return Math.min(Number(r.t ?? Date.now()), fromDay ?? Date.now());
  }

  // ---------- the website's counters ----------

  /** add one to today's count of `key` */
  // ---------- behaviour: how long, where, what, and who comes back (the page «Davranış») ----------

  /**
   * What players do between two times, from the app's own events (scripts/analytics.gd). A "player" here is an
   * installation (an account on two phones counts twice, a phone without an account once).
   *   - sessions: how many, how long in the foreground (heartbeat seconds), the spread in buckets, per day
   *   - exits: where the sessions that ended were last (a scene, a game's mode, a lesson step)
   *   - screens: opens, players and the foreground time on each scene (time in the background is not counted;
   *     one stretch is capped at 30 minutes)
   *   - modes: games begun, won, lost and left unfinished, per mode
   *   - tutorial: how many reached each step of the lesson and how many finished it
   *   - funnel and retention: the installations first seen in the period; D1/D7/D30 = came back on that day
   */
  behavior(from: number, to: number, now = Date.now()) {
    this.sweepSessions(now);
    const c = this.clock;
    const today = c.dayStart(now);
    const MIN = 60_000;
    const CAP = 30 * MIN;

    // ---- sessions ----
    const sess = this.db.prepare(`SELECT session_id AS sid, installation_id AS inst, started_at AS s, last_seen AS l, ended_at AS e, active_seconds AS a, last_screen AS ls
      FROM app_sessions WHERE started_at >= ? AND started_at < ?`).all(from, to) as { sid: string; inst: string; s: number; l: number; e: number | null; a: number; ls: string | null }[];
    // a session killed before its first heartbeat still lasted from its first to its last event (at most a minute)
    const secs = (x: { s: number; l: number; a: number }) => x.a > 0 ? x.a : Math.min(60, Math.max(0, Math.round((x.l - x.s) / 1000)));
    const lengths = sess.map(secs).sort((a, b) => a - b);
    const players = new Set(sess.map((x) => x.inst));
    const total = lengths.reduce((a, b) => a + b, 0);
    const median = lengths.length ? (lengths.length % 2 ? lengths[(lengths.length - 1) / 2] : (lengths[lengths.length / 2 - 1] + lengths[lengths.length / 2]) / 2) : 0;
    const BUCKETS: [string, number][] = [['lt1', 60], ['1_5', 300], ['5_15', 900], ['15_30', 1800], ['30_60', 3600], ['60p', Infinity]];
    const buckets = BUCKETS.map(([k]) => ({ key: k, sessions: 0 }));
    for (const v of lengths) buckets[BUCKETS.findIndex(([, hi]) => v < hi)].sessions++;
    const perDay = new Map<string, { sessions: number; players: Set<string>; seconds: number }>();
    for (const x of sess) {
      const d = c.day(x.s);
      const row = perDay.get(d) ?? { sessions: 0, players: new Set<string>(), seconds: 0 };
      row.sessions++; row.players.add(x.inst); row.seconds += secs(x);
      perDay.set(d, row);
    }
    const daily = [...perDay.entries()].sort(([a], [b]) => (a < b ? -1 : 1)).map(([day, r]) => ({
      day, sessions: r.sessions, players: r.players.size, avgMinutes: round2(r.seconds / r.sessions / 60), minutesPerPlayer: round2(r.seconds / r.players.size / 60),
    }));

    // ---- where the ended sessions were last ----
    const ended = sess.filter((x) => x.e !== null);
    const exitCount = new Map<string, number>();
    for (const x of ended) exitCount.set(x.ls ?? 'unknown', (exitCount.get(x.ls ?? 'unknown') ?? 0) + 1);
    const exits = [...exitCount.entries()].sort((a, b) => b[1] - a[1]).map(([place, n]) => ({ place, sessions: n, percent: round2((n / ended.length) * 100) }));
    // the sessions that ended in under a minute: where people give up at once
    const quick = new Map<string, number>();
    for (const x of ended) if (secs(x) < 60) quick.set(x.ls ?? 'unknown', (quick.get(x.ls ?? 'unknown') ?? 0) + 1);

    // ---- screens: opens, players, foreground time ----
    const lastSeen = new Map(sess.map((x) => [x.sid, x.l]));
    const ev = this.db.prepare(`SELECT installation_id AS inst, session_id AS sid, name, at, data FROM player_events
      WHERE name IN ('screen', 'app_background', 'app_foreground', 'session_ended') AND at >= ? AND at < ? AND session_id IS NOT NULL
      ORDER BY session_id, at, id LIMIT 500000`).all(from, to) as { inst: string; sid: string; name: string; at: number; data: string | null }[];
    const scr = new Map<string, { opens: number; players: Set<string>; ms: number }>();
    const slot = (k: string) => { let r = scr.get(k); if (!r) { r = { opens: 0, players: new Set(), ms: 0 }; scr.set(k, r); } return r; };
    let cur: string | null = null, curAt = 0, paused = false, curSid = '';
    const close = (at: number) => { if (cur !== null && !paused) slot(cur).ms += Math.max(0, Math.min(CAP, at - curAt)); };
    const endSession = () => { if (cur !== null) close(Math.min(lastSeen.get(curSid) ?? curAt, curAt + CAP)); cur = null; paused = false; };
    for (const e of ev) {
      if (e.sid !== curSid) { endSession(); curSid = e.sid; }
      if (e.name === 'screen') {
        let nm = 'unknown';
        try { nm = String(JSON.parse(e.data ?? '{}').name ?? 'unknown'); } catch { /* an old row */ }
        close(e.at);
        cur = nm; curAt = e.at; paused = false;
        const r = slot(nm); r.opens++; r.players.add(e.inst);
      } else if (e.name === 'app_background') { close(e.at); paused = true; }
      else if (e.name === 'app_foreground') { paused = false; curAt = e.at; }
      else if (e.name === 'session_ended') { close(e.at); cur = null; }
    }
    endSession();
    const screens = [...scr.entries()].map(([name, r]) => ({ name, opens: r.opens, players: r.players.size, minutes: round2(r.ms / MIN), avgMinutes: r.opens ? round2(r.ms / r.opens / MIN) : 0 }))
      .sort((a, b) => b.players - a.players || b.opens - a.opens);

    // ---- game modes ----
    const modeRows = this.db.prepare(`SELECT name, json_extract(data, '$.mode') AS mode, json_extract(data, '$.result') AS result, COALESCE(json_extract(data, '$.resumed'), 0) AS resumed, COUNT(*) AS n,
        COUNT(DISTINCT installation_id) AS players, AVG(json_extract(data, '$.rounds')) AS rounds
      FROM player_events WHERE name IN ('game_start', 'game_end', 'game_leave') AND at >= ? AND at < ? GROUP BY name, mode, result, resumed`).all(from, to) as { name: string; mode: string | null; result: string | null; resumed: number; n: number; players: number; rounds: number | null }[];
    const modes = new Map<string, { mode: string; started: number; opened: number; players: number; won: number; lost: number; left: number; avgRoundsLeft: number | null; avgRoundsEnd: number | null }>();
    const m = (k: string | null) => { const key = k ?? 'unknown'; let r = modes.get(key); if (!r) { r = { mode: key, started: 0, opened: 0, players: 0, won: 0, lost: 0, left: 0, avgRoundsLeft: null, avgRoundsEnd: null }; modes.set(key, r); } return r; };
    for (const r of modeRows) {
      const x = m(r.mode);
      if (r.name === 'game_start' && Number(r.resumed) === 1) x.opened += r.n;
      else if (r.name === 'game_start') { x.started += r.n; x.players = Math.max(x.players, r.players); }
      else if (r.name === 'game_leave') { x.left += r.n; x.avgRoundsLeft = r.rounds === null ? null : round2(r.rounds); }
      else if (r.result === 'won') { x.won += r.n; x.avgRoundsEnd = r.rounds === null ? x.avgRoundsEnd : round2(r.rounds); }
      else x.lost += r.n;
    }

    // ---- the lesson ----
    const tsteps = this.db.prepare(`SELECT json_extract(data, '$.n') AS n, json_extract(data, '$.step') AS step, COUNT(DISTINCT installation_id) AS players
      FROM player_events WHERE name = 'tutorial_step' AND at >= ? AND at < ? GROUP BY n ORDER BY n`).all(from, to) as { n: number | null; step: string | null; players: number }[];
    const tend = this.db.prepare(`SELECT json_extract(data, '$.done') AS done, json_extract(data, '$.step') AS step, COUNT(DISTINCT installation_id) AS players
      FROM player_events WHERE name = 'tutorial_end' AND at >= ? AND at < ? GROUP BY done, step`).all(from, to) as { done: number | null; step: string | null; players: number }[];
    const tStarted = tsteps.find((r) => Number(r.n) === 0)?.players ?? tsteps[0]?.players ?? 0;
    const tutorial = {
      started: tStarted,
      finished: tend.filter((r) => Number(r.done) === 1).reduce((a, r) => a + r.players, 0),
      steps: tsteps.filter((r) => r.n !== null).map((r) => ({ n: Number(r.n), step: r.step ?? '', players: r.players, percent: tStarted ? round2((r.players / tStarted) * 100) : 0 })),
      closedAt: tend.filter((r) => Number(r.done) !== 1).map((r) => ({ step: r.step ?? '', players: r.players })).sort((a, b) => b.players - a.players),
    };

    // ---- new installations: the funnel and who came back ----
    const cohort = this.db.prepare('SELECT installation_id AS inst, first_seen AS f FROM installations WHERE first_seen >= ? AND first_seen < ?').all(from, to) as { inst: string; f: number }[];
    const has = (name: string, extra = '') => Number((this.db.prepare(`SELECT COUNT(DISTINCT e.installation_id) AS n FROM player_events e JOIN installations i USING (installation_id)
      WHERE i.first_seen >= ? AND i.first_seen < ? AND e.name = ? ${extra}`).get(from, to, name) as { n: number }).n);
    const days = new Map<string, Set<number>>();
    for (const r of this.db.prepare(`SELECT s.installation_id AS inst, s.started_at AS s FROM app_sessions s JOIN installations i USING (installation_id)
      WHERE i.first_seen >= ? AND i.first_seen < ?`).all(from, to) as { inst: string; s: number }[]) {
      let set = days.get(r.inst); if (!set) { set = new Set(); days.set(r.inst, set); }
      set.add(c.dayStart(r.s));
    }
    const ret = (n: number) => {
      let eligible = 0, back = 0;
      for (const x of cohort) {
        const d0 = c.dayStart(x.f);
        if (d0 + n * DAY > today) continue; // that day has not come yet
        eligible++;
        if (days.get(x.inst)?.has(d0 + n * DAY)) back++;
      }
      return { day: n, eligible, back, percent: eligible ? round2((back / eligible) * 100) : null };
    };
    const anotherDay = cohort.filter((x) => [...(days.get(x.inst) ?? [])].some((d) => d > c.dayStart(x.f))).length;
    const installs = cohort.length;
    const step = (key: string, n: number) => ({ key, players: n, percent: installs ? round2((n / installs) * 100) : 0 });
    const funnel = [
      step('installed', installs),
      step('tutorial_started', has('tutorial_step')),
      step('tutorial_finished', has('tutorial_end', `AND json_extract(e.data, '$.done') = 1`)),
      step('game_started', has('game_start', `AND COALESCE(json_extract(e.data, '$.resumed'), 0) = 0`)),
      step('game_finished', has('game_end')),
      step('registration_started', has('registration_started')),
      step('registration_completed', has('registration_completed')),
      step('came_back', anotherDay),
    ];
    // per first day: how many were new and how many came back on day 1, 7 and 30
    const byDay = new Map<number, string[]>();
    for (const x of cohort) { const d0 = c.dayStart(x.f); const l = byDay.get(d0) ?? []; l.push(x.inst); byDay.set(d0, l); }
    const cohorts = [...byDay.entries()].sort((a, b) => b[0] - a[0]).slice(0, 60).map(([d0, list]) => {
      const at = (n: number) => d0 + n * DAY > today ? null : round2((list.filter((i) => days.get(i)?.has(d0 + n * DAY)).length / list.length) * 100);
      return { day: c.day(d0), installs: list.length, d1: at(1), d7: at(7), d30: at(30) };
    });

    return {
      collecting: this.collecting(),
      sessions: {
        count: sess.length, players: players.size, totalHours: round2(total / 3600),
        avgMinutes: sess.length ? round2(total / sess.length / 60) : 0, medianMinutes: round2(median / 60),
        minutesPerPlayer: players.size ? round2(total / players.size / 60) : 0,
        sessionsPerPlayer: players.size ? round2(sess.length / players.size) : 0,
        buckets, daily,
      },
      exits, quickExits: [...quick.entries()].sort((a, b) => b[1] - a[1]).map(([place, n]) => ({ place, sessions: n })),
      screens,
      modes: [...modes.values()].sort((a, b) => b.started + b.opened - a.started - a.opened),
      tutorial,
      funnel,
      retention: { d1: ret(1), d7: ret(7), d30: ret(30), cohorts },
    };
  }

  countSite(key: SiteKey, now = Date.now()) {
    this.db.prepare('INSERT INTO site_counts (day, key, count) VALUES (?, ?, 1) ON CONFLICT(day, key) DO UPDATE SET count = count + 1').run(this.clock.day(now), key);
  }

  /** the website's counts in [from, to): totals and one row per day that has any count */
  site(from: number, to: number) {
    const rows = this.db.prepare('SELECT day, key, count FROM site_counts WHERE day >= ? AND day < ? ORDER BY day').all(this.clock.day(from), this.clock.day(to)) as { day: string; key: string; count: number }[];
    const zero = () => Object.fromEntries(SITE_KEYS.map((k) => [k, 0])) as Record<SiteKey, number>;
    const totals = zero();
    const days = new Map<string, Record<SiteKey, number>>();
    for (const r of rows) {
      if (!isSiteKey(r.key)) continue;
      totals[r.key] += r.count;
      const d = days.get(r.day) ?? zero();
      d[r.key] += r.count;
      days.set(r.day, d);
    }
    const first = this.db.prepare('SELECT MIN(day) AS d FROM site_counts').get() as { d: string | null };
    return { totals, daily: [...days].map(([day, c]) => ({ day, ...c })), since: first.d ?? null };
  }

  private write(fn: () => void) {
    this.db.exec('BEGIN IMMEDIATE');
    try { fn(); this.db.exec('COMMIT'); } catch (e) { this.db.exec('ROLLBACK'); throw e; }
  }
}

const round2 = (n: number) => Math.round(n * 100) / 100;
const micros = (v: unknown) => (v === null || v === undefined ? null : Number(v) / 1e6);
function parseJson(s: unknown) { if (typeof s !== 'string') return s ?? null; try { return JSON.parse(s); } catch { return s; } }

/** A CSV report line by line, honouring quotes ("a,b" stays one cell, "" is a quote) */
export function parseCsv(text: string): string[][] {
  const out: string[][] = [];
  let row: string[] = [], cell = '', q = false;
  const s = text.replace(/^\uFEFF/, '');
  for (let i = 0; i < s.length; i++) {
    const ch = s[i];
    if (q) {
      if (ch === '"') { if (s[i + 1] === '"') { cell += '"'; i++; } else q = false; }
      else cell += ch;
    } else if (ch === '"') q = true;
    else if (ch === ',' || ch === '\t' || ch === ';') { row.push(cell); cell = ''; }
    else if (ch === '\n' || ch === '\r') { if (ch === '\r' && s[i + 1] === '\n') i++; row.push(cell); out.push(row); row = []; cell = ''; }
    else cell += ch;
  }
  if (cell !== '' || row.length) { row.push(cell); out.push(row); }
  return out.filter((r) => r.some((c) => c.trim() !== ''));
}

/**
 * An ad revenue report exported from AdMob (or any network) as CSV. Recognised columns (any case, any order):
 * Date/Day, Estimated earnings (USD)/Earnings/Revenue, Currency, Impressions, Clicks, Ad requests/Requests,
 * Matched requests, Ad unit, Country. The currency comes from a Currency column or from "(USD)" in the earnings
 * header; with neither the row is skipped (no guessing).
 */
export function adRevenueFromCsv(text: string, provider = 'admob'): { rows: AdRevenueRow[]; skipped: number; error?: string } {
  const t = parseCsv(text);
  if (t.length < 2) return { rows: [], skipped: 0, error: 'empty' };
  const head = t[0].map((h) => h.trim().toLowerCase());
  const col = (...names: RegExp[]) => head.findIndex((h) => names.some((n) => n.test(h)));
  const iDay = col(/^date$/, /^day$/, /^date \(/);
  const iEarn = col(/earnings/, /^revenue/);
  if (iDay < 0 || iEarn < 0) return { rows: [], skipped: t.length - 1, error: 'columns' };
  const iCur = col(/^currency/);
  const headCur = /\(([a-z]{3})\)/.exec(head[iEarn])?.[1]?.toUpperCase();
  const iImp = col(/^impressions?$/), iClk = col(/^clicks?$/), iReq = col(/^(ad )?requests?$/), iMatch = col(/^matched requests?$/), iUnit = col(/^ad unit/), iCountry = col(/^country/);
  const num = (s: string | undefined) => { if (s === undefined) return undefined; const v = Number(s.replace(/[^\d.\-]/g, '')); return s.trim() === '' || !Number.isFinite(v) ? undefined : v; };
  const rows: AdRevenueRow[] = [];
  let skipped = 0;
  for (const r of t.slice(1)) {
    const day = normDay(r[iDay] ?? '');
    const earn = num(r[iEarn]);
    const currency = (iCur >= 0 ? r[iCur]?.trim().toUpperCase() : headCur) ?? '';
    if (!day || earn === undefined || !/^[A-Z]{3}$/.test(currency)) { skipped++; continue; }
    rows.push({ day, provider, currency, earningsMicros: Math.round(earn * 1e6), impressions: num(r[iImp]), clicks: num(r[iClk]), requests: num(r[iReq]), matchedRequests: num(r[iMatch]), adUnit: iUnit >= 0 ? r[iUnit]?.trim() : '', country: iCountry >= 0 ? r[iCountry]?.trim() : '' });
  }
  return { rows, skipped };
}

/** YYYY-MM-DD from 2026-12-20, 20261220, 12/20/2026 or 20.12.2026 */
export function normDay(s: string): string | undefined {
  const v = s.trim();
  let m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v) ?? /^(\d{4})(\d{2})(\d{2})$/.exec(v);
  if (m) return `${m[1]}-${m[2]}-${m[3]}`;
  m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(v);
  if (m) return `${m[3]}-${m[1].padStart(2, '0')}-${m[2].padStart(2, '0')}`;
  m = /^(\d{1,2})\.(\d{1,2})\.(\d{4})$/.exec(v);
  if (m) return `${m[3]}-${m[2].padStart(2, '0')}-${m[1].padStart(2, '0')}`;
  return undefined;
}

/** A CSV file from rows (the report export) */
export function toCsv(header: string[], rows: (string | number | null | undefined | boolean)[][]): string {
  const cell = (v: unknown) => {
    if (v === null || v === undefined) return '';
    let s = String(v);
    // a cell that starts like a formula is opened as text by spreadsheets (CSV injection)
    if (/^[=+\-@\t\r]/.test(s) && !/^-?\d+(\.\d+)?$/.test(s)) s = `'${s}`;
    return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [header, ...rows].map((r) => r.map(cell).join(',')).join('\r\n') + '\r\n';
}
