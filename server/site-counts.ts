// The official website's counters (tengriwarofkhans.com): how many opened the site, clicked each platform card
// (Google Play, itch.io, Windows, macOS, the web version) and started the browser game. Only totals per day are
// stored (server/analytics.ts, table site_counts): no account, cookie, device id or address is kept.
//
// Repeats are folded so the numbers are close to "how many people": the same address counts a key once per
// FOLD_MS. The address is only held in memory, hashed with a key made at start, and forgotten after FOLD_MS.
import crypto from 'node:crypto';
import { isSiteKey, type SiteKey } from './analytics';

export const FOLD_MS = 30 * 60_000;

export class SiteCounter {
  private readonly salt = crypto.randomBytes(16);
  private seen = new Map<string, number>();
  private lastSweep = 0;

  constructor(private readonly add: (key: SiteKey, now: number) => void, private readonly foldMs = FOLD_MS, private readonly maxKeys = 100_000) {}

  /** count `key` for this address unless it was counted in the last foldMs; true when it was counted */
  hit(key: unknown, address: string, now = Date.now()): boolean {
    if (!isSiteKey(key)) return false;
    this.sweep(now);
    const id = crypto.createHmac('sha256', this.salt).update(address).update('|').update(key).digest('base64url').slice(0, 22);
    const last = this.seen.get(id);
    if (last !== undefined && now - last < this.foldMs) return false;
    if (this.seen.size >= this.maxKeys) this.seen.clear();
    this.seen.set(id, now);
    this.add(key, now);
    return true;
  }

  private sweep(now: number) {
    if (now - this.lastSweep < 60_000) return;
    this.lastSweep = now;
    for (const [k, t] of this.seen) if (now - t >= this.foldMs) this.seen.delete(k);
  }
}

/** a request for the browser game's pack: the engine runs only in a real browser, so this is a game start */
export const isWebGameStart = (method: string, urlPath: string, range: string | undefined) =>
  method === 'GET' && /\.pck$/i.test(urlPath) && (!range || /^bytes=0-/.test(range));
