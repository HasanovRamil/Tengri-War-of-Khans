// The economy's record: every account's Qut wallet and rulers, and every move of either, in one SQLite file
// (DATA_DIR/economy.sqlite). This file is the truth; `u.wallet` and `u.owned` in users.json are a copy kept in
// step after each commit (so older code that only reads them keeps working, and a rollback to an older server
// still finds them).
//
// Every change goes through `tx`: the action runs on a copy, then the new wallet, the inventory changes, one
// ledger row per Qut move, the once-only keys and the idempotent answer are written in a single
// BEGIN IMMEDIATE … COMMIT. If anything throws, nothing is written and the account keeps its old copy.
//
//   - idempotency: a request that carries a key (Idempotency-Key header) and comes again gets the first answer
//     back, without a second charge (a retry after a lost connection, a double tap)
//   - once-only keys: a thing that may pay only once (a store token, an online game, an ad's transaction id)
//     is claimed inside the same transaction; a second claim makes the action fail with `already`
//   - ledger: never trimmed; the balance after each row is stored, so a balance can be checked against its rows
import { DatabaseSync } from 'node:sqlite';
import type { Wallet } from '../src/game/wallet';

export interface EconomyAccount { id: string; wallet?: Wallet; owned?: string[] }
export interface Draft { wallet: Wallet; owned: string[] }
export interface TxOptions {
  /** what the ledger calls this action when the wallet's own log says nothing (e.g. "admin:gift") */
  kind: string;
  /** the request's idempotency key: the same key again returns the first answer */
  idemKey?: string;
  /** once-only claims made by this action, [scope, key] (e.g. ["online", "<gameId>:<userId>"]) */
  once?: [string, string][];
}
/** A promo code: qut for each account that types it; optional limits on how many accounts and when */
export interface PromoCode { code: string; qut: number; maxUses?: number; starts?: number; ends?: number; disabled: boolean; note?: string; createdAt: number; uses: number }
interface PromoRow { code: string; qut: number; max_uses: number | null; starts: number | null; ends: number | null; disabled: number; note: string | null; created_at: number; created_by: string | null }
export type TxResult<T> = { ok: true; result: T; replayed: boolean } | { ok: false; error: string; already?: boolean };

const freshWallet = (): Wallet => ({ qut: 0, xp: 0, levelPaid: 1 });
const clone = <T>(x: T): T => (x === undefined ? x : JSON.parse(JSON.stringify(x)));

export class Economy {
  readonly db: DatabaseSync;

  constructor(file: string) {
    this.db = new DatabaseSync(file);
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA synchronous = FULL;
      PRAGMA foreign_keys = ON;
      CREATE TABLE IF NOT EXISTS wallets (
        user_id TEXT PRIMARY KEY,
        qut INTEGER NOT NULL,
        data TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS inventory (
        user_id TEXT NOT NULL,
        item TEXT NOT NULL,
        source TEXT NOT NULL,
        at INTEGER NOT NULL,
        PRIMARY KEY (user_id, item)
      );
      CREATE TABLE IF NOT EXISTS ledger (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        at INTEGER NOT NULL,
        kind TEXT NOT NULL,
        delta INTEGER NOT NULL,
        balance INTEGER NOT NULL,
        note TEXT,
        idem_key TEXT
      );
      CREATE INDEX IF NOT EXISTS ledger_user ON ledger (user_id, id);
      CREATE TABLE IF NOT EXISTS idempotency (
        user_id TEXT NOT NULL,
        key TEXT NOT NULL,
        response TEXT NOT NULL,
        at INTEGER NOT NULL,
        PRIMARY KEY (user_id, key)
      );
      CREATE TABLE IF NOT EXISTS once_keys (
        scope TEXT NOT NULL,
        key TEXT NOT NULL,
        user_id TEXT NOT NULL,
        at INTEGER NOT NULL,
        PRIMARY KEY (scope, key)
      );
      CREATE TABLE IF NOT EXISTS promo_codes (
        code TEXT PRIMARY KEY,
        qut INTEGER NOT NULL,
        max_uses INTEGER,
        starts INTEGER,
        ends INTEGER,
        disabled INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        created_at INTEGER NOT NULL,
        created_by TEXT
      );
    `);
  }

  close() { this.db.close(); }

  // ---------- promo codes (the admin makes them; each account uses one once: once_keys scope "promo:<CODE>") ----------

  promoGet(code: string): PromoCode | undefined {
    const r = this.db.prepare('SELECT * FROM promo_codes WHERE code = ?').get(code) as PromoRow | undefined;
    return r && this.promoOf(r);
  }

  promoList(): PromoCode[] {
    return (this.db.prepare('SELECT * FROM promo_codes ORDER BY created_at DESC').all() as PromoRow[]).map((r) => this.promoOf(r));
  }

  /** Make a code or change one (the uses so far stay) */
  promoSave(p: Omit<PromoCode, 'uses' | 'createdAt'>, by: string, now = Date.now()) {
    this.db.prepare(`INSERT INTO promo_codes (code, qut, max_uses, starts, ends, disabled, note, created_at, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(code) DO UPDATE SET qut = excluded.qut, max_uses = excluded.max_uses, starts = excluded.starts, ends = excluded.ends, disabled = excluded.disabled, note = excluded.note`)
      .run(p.code, p.qut, p.maxUses ?? null, p.starts ?? null, p.ends ?? null, p.disabled ? 1 : 0, p.note ?? null, now, by);
    return this.promoGet(p.code)!;
  }

  /** How many accounts have used the code */
  promoUses(code: string): number {
    return (this.db.prepare('SELECT COUNT(*) AS n FROM once_keys WHERE scope = ?').get(`promo:${code}`) as { n: number }).n;
  }

  /** Who used a code and when, newest first (each account once: the once-only key) */
  promoRedeemers(code: string): { userId: string; at: number }[] {
    return this.db.prepare('SELECT user_id AS userId, at FROM once_keys WHERE scope = ? ORDER BY at DESC').all(`promo:${code}`) as { userId: string; at: number }[];
  }

  private promoOf(r: PromoRow): PromoCode {
    return { code: r.code, qut: r.qut, maxUses: r.max_uses ?? undefined, starts: r.starts ?? undefined, ends: r.ends ?? undefined, disabled: !!r.disabled, note: r.note ?? undefined, createdAt: r.created_at, uses: this.promoUses(r.code) };
  }

  /** Startup: an account the file already knows gets its wallet and rulers from here; a new one is moved in
   *  (its users.json copy becomes the first record, with a "migrate" ledger row for the balance). */
  attach(u: EconomyAccount, now = Date.now()): 'loaded' | 'migrated' {
    const row = this.db.prepare('SELECT data FROM wallets WHERE user_id = ?').get(u.id) as { data: string } | undefined;
    if (row) {
      u.wallet = JSON.parse(row.data);
      const items = this.db.prepare('SELECT item FROM inventory WHERE user_id = ? ORDER BY at, item').all(u.id) as { item: string }[];
      u.owned = items.map((r) => r.item);
      return 'loaded';
    }
    const w = u.wallet ? clone(u.wallet) : freshWallet();
    const owned = [...new Set(u.owned ?? [])];
    this.write(() => {
      this.putWallet(u.id, w, now);
      for (const item of owned) this.db.prepare('INSERT OR IGNORE INTO inventory (user_id, item, source, at) VALUES (?, ?, ?, ?)').run(u.id, item, 'migrate', now);
      this.db.prepare('INSERT INTO ledger (user_id, at, kind, delta, balance, note) VALUES (?, ?, ?, ?, ?, ?)').run(u.id, now, 'migrate', w.qut, w.qut, owned.length ? `rulers:${owned.length}` : null);
    });
    u.wallet = w;
    u.owned = owned;
    return 'migrated';
  }

  /** Run one economic action atomically. `act` changes the draft (and may return { error }). */
  tx<T>(u: EconomyAccount, opts: TxOptions, act: (d: Draft) => T | { error: string }, now = Date.now()): TxResult<T> {
    if (opts.idemKey) {
      const prev = this.db.prepare('SELECT response FROM idempotency WHERE user_id = ? AND key = ?').get(u.id, opts.idemKey) as { response: string } | undefined;
      if (prev) return { ok: true, result: JSON.parse(prev.response) as T, replayed: true };
    }
    for (const [scope, key] of opts.once ?? []) {
      if (this.db.prepare('SELECT 1 FROM once_keys WHERE scope = ? AND key = ?').get(scope, key)) return { ok: false, error: 'Bu artıq qeydə alınıb', already: true };
    }
    const before: Draft = { wallet: clone(u.wallet) ?? freshWallet(), owned: [...(u.owned ?? [])] };
    const draft: Draft = { wallet: clone(before.wallet), owned: [...before.owned] };
    // the action's own log lines are the ledger's rows: start it empty, merge after
    const oldLog = draft.wallet.log ?? [];
    draft.wallet.log = [];
    const result = act(draft);
    if (result && typeof result === 'object' && 'error' in (result as object)) return { ok: false, error: (result as { error: string }).error };
    const fresh = draft.wallet.log ?? [];
    draft.wallet.log = [...oldLog, ...fresh].slice(-80);
    draft.owned = [...new Set(draft.owned)];

    this.write(() => {
      for (const [scope, key] of opts.once ?? []) this.db.prepare('INSERT INTO once_keys (scope, key, user_id, at) VALUES (?, ?, ?, ?)').run(scope, key, u.id, now);
      // ledger: one row per logged move, then whatever the log did not explain
      let balance = before.wallet.qut;
      const row = this.db.prepare('INSERT INTO ledger (user_id, at, kind, delta, balance, note, idem_key) VALUES (?, ?, ?, ?, ?, ?, ?)');
      for (const l of fresh) {
        balance += l.qut;
        row.run(u.id, l.at ?? now, l.what, l.qut, balance, l.note ?? null, opts.idemKey ?? null);
      }
      if (balance !== draft.wallet.qut) row.run(u.id, now, opts.kind, draft.wallet.qut - balance, draft.wallet.qut, 'unlogged', opts.idemKey ?? null);
      const had = new Set(before.owned);
      const has = new Set(draft.owned);
      for (const item of has) {
        if (had.has(item)) continue;
        this.db.prepare('INSERT OR IGNORE INTO inventory (user_id, item, source, at) VALUES (?, ?, ?, ?)').run(u.id, item, opts.kind, now);
        row.run(u.id, now, `${opts.kind}:ruler+`, 0, draft.wallet.qut, item, opts.idemKey ?? null);
      }
      for (const item of had) {
        if (has.has(item)) continue;
        this.db.prepare('DELETE FROM inventory WHERE user_id = ? AND item = ?').run(u.id, item);
        row.run(u.id, now, `${opts.kind}:ruler-`, 0, draft.wallet.qut, item, opts.idemKey ?? null);
      }
      this.putWallet(u.id, draft.wallet, now);
      if (opts.idemKey) this.db.prepare('INSERT INTO idempotency (user_id, key, response, at) VALUES (?, ?, ?, ?)').run(u.id, opts.idemKey, JSON.stringify(result ?? null), now);
    });
    // committed: the account's copy follows
    u.wallet = draft.wallet;
    u.owned = draft.owned;
    return { ok: true, result: result as T, replayed: false };
  }

  /** Has this once-only key been claimed? */
  claimed(scope: string, key: string): boolean {
    return !!this.db.prepare('SELECT 1 FROM once_keys WHERE scope = ? AND key = ?').get(scope, key);
  }

  ledger(userId: string, limit = 50, before?: number) {
    const lim = Math.max(1, Math.min(200, Math.floor(limit) || 50));
    return (before
      ? this.db.prepare('SELECT id, at, kind, delta, balance, note FROM ledger WHERE user_id = ? AND id < ? ORDER BY id DESC LIMIT ?').all(userId, before, lim)
      : this.db.prepare('SELECT id, at, kind, delta, balance, note FROM ledger WHERE user_id = ? ORDER BY id DESC LIMIT ?').all(userId, lim)) as
      { id: number; at: number; kind: string; delta: number; balance: number; note: string | null }[];
  }

  /** What the account holds, each item with where it came from and when (admin: the account's history) */
  inventory(userId: string) {
    return this.db.prepare('SELECT item, source, at FROM inventory WHERE user_id = ? ORDER BY at, item').all(userId) as { item: string; source: string; at: number }[];
  }

  /** Every ledger row of the account, oldest first (the data export: the right of access wants all of it) */
  ledgerAll(userId: string) {
    return this.db.prepare('SELECT id, at, kind, delta, balance, note FROM ledger WHERE user_id = ? ORDER BY id').all(userId) as
      { id: number; at: number; kind: string; delta: number; balance: number; note: string | null }[];
  }

  /** The ledger adds up: the stored balance equals the sum of the account's rows */
  audit(userId: string): { balance: number; sum: number; ok: boolean } {
    const w = this.db.prepare('SELECT qut FROM wallets WHERE user_id = ?').get(userId) as { qut: number } | undefined;
    const s = this.db.prepare('SELECT COALESCE(SUM(delta), 0) AS s FROM ledger WHERE user_id = ?').get(userId) as { s: number };
    const balance = w?.qut ?? 0;
    return { balance, sum: Number(s.s), ok: balance === Number(s.s) };
  }

  /** An account deleted for good: its economy goes too (the once-only keys stay, so a store token cannot pay twice) */
  forget(userId: string) {
    this.write(() => {
      for (const t of ['wallets', 'inventory', 'ledger', 'idempotency']) this.db.prepare(`DELETE FROM ${t} WHERE user_id = ?`).run(userId);
    });
  }

  /** Old idempotent answers are not needed forever (a retry comes within minutes) */
  pruneIdempotency(olderThanMs: number, now = Date.now()) {
    this.db.prepare('DELETE FROM idempotency WHERE at < ?').run(now - olderThanMs);
  }

  private putWallet(userId: string, w: Wallet, now: number) {
    this.db.prepare('INSERT INTO wallets (user_id, qut, data, updated_at) VALUES (?, ?, ?, ?) ON CONFLICT(user_id) DO UPDATE SET qut = excluded.qut, data = excluded.data, updated_at = excluded.updated_at')
      .run(userId, w.qut, JSON.stringify(w), now);
  }

  private write(fn: () => void) {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      fn();
      this.db.exec('COMMIT');
    } catch (e) {
      this.db.exec('ROLLBACK');
      throw e;
    }
  }
}
