/**
 * The admin panel's private address.
 *
 * The panel page (server/admin.html, at …/ and, for old bookmarks, …/analytics) is served only under ADMIN_PATH in
 * server/.env: https://tengriwarofkhans.com/<ADMIN_PATH>/ and …/<ADMIN_PATH>/analytics.
 * The public /admin and /admin/analytics answer 404 like any unknown page. The path only hides the pages: every
 * /api/admin/* call still needs a signed-in account whose e-mail is in ADMIN_EMAILS (or a moderator for analytics).
 *
 * The value lives only in server/.env on the server. It is never written into the repository, the website, the
 * sitemap, the game or a log line.
 */

/** The shortest accepted path, slashes included. A long random one (`openssl rand -hex 24`) is harder to guess. */
export const ADMIN_PATH_MIN = 12;
/** At most this many segments, e.g. "panel-name/admin" is two */
const MAX_SEGMENTS = 4;

/** First segments the server, the website, Caddy or the old proxy prefix already use: they would shadow them */
const TAKEN = new Set(['api', 'ws', 'admin', 'privacy', 'terms', 'contact', 'my-data', 'delete-account', 'desktop', 'windows', 'mac', 'tengriwarofkhans', 'app-ads.txt', 'robots.txt', 'sitemap.xml', 'index.html', 'sitemap-rulers.xml', 'rulers', 'kingdoms', 'az', 'tr', 'ru', 'es', 'pt', 'de', 'fr', 'id', 'zh', 'ja', 'ko', 'ramilisaugur']);

/** `path` without slashes at the ends, e.g. "panel-name/admin"; `depth` = its number of segments */
export type AdminPath = { path: string; depth: number; error?: undefined } | { path: ''; depth: 0; error: string };

/**
 * ADMIN_PATH from the environment: one to four segments of A-Z a-z 0-9 - _, slashes only between them.
 * Empty when unset (the panel is then closed everywhere) or not acceptable (closed, with the reason in `error`).
 */
export function adminPathFrom(raw: string | undefined): AdminPath | { path: ''; depth: 0; error?: undefined } {
  const p = (raw ?? '').trim().replace(/^\/+|\/+$/g, '');
  const no = (error: string) => ({ path: '' as const, depth: 0 as const, error });
  if (!p) return { path: '', depth: 0 };
  const parts = p.split('/');
  if (parts.length > MAX_SEGMENTS) return no(`ADMIN_PATH may have at most ${MAX_SEGMENTS} parts between slashes`);
  if (parts.some((x) => !/^[A-Za-z0-9_-]+$/.test(x))) return no('ADMIN_PATH may use only A-Z, a-z, 0-9, "-" and "_", with single "/" between parts');
  if (p.length < ADMIN_PATH_MIN) return no(`ADMIN_PATH must be at least ${ADMIN_PATH_MIN} characters (try: openssl rand -hex 24)`);
  if (TAKEN.has(parts[0].toLowerCase())) return no('ADMIN_PATH must not start with a public path');
  return { path: p, depth: parts.length };
}

/** Headers for the panel pages: never cached, never framed, never indexed, and the address never sent on as a referrer */
export const ADMIN_PAGE_HEADERS: Record<string, string> = {
  'Cache-Control': 'no-store',
  'X-Frame-Options': 'DENY',
  'X-Robots-Tag': 'noindex, nofollow, noarchive',
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff',
};
