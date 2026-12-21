/**
 * The admin panel's private address.
 *
 * The panel pages (server/admin.html and server/admin-analytics.html) are served only under one long random path
 * segment, ADMIN_PATH in server/.env: https://tengriwarofkhans.com/<ADMIN_PATH>/ and …/<ADMIN_PATH>/analytics.
 * The public /admin and /admin/analytics answer 404 like any unknown page. The path only hides the pages: every
 * /api/admin/* call still needs a signed-in account whose e-mail is in ADMIN_EMAILS (or a moderator for analytics).
 *
 * The value lives only in server/.env on the server. It is never written into the repository, the website, the
 * sitemap, the game or a log line.
 */

/** The shortest accepted secret: 32 URL-safe characters (`openssl rand -hex 24` gives 48) */
export const ADMIN_PATH_MIN = 32;

/** Paths the server, the website or Caddy already use: a secret equal to one of them would shadow it */
const TAKEN = new Set(['api', 'ws', 'admin', 'privacy', 'terms', 'contact', 'my-data', 'delete-account', 'desktop', 'windows', 'mac', 'tengriwarofkhans', 'app-ads.txt', 'robots.txt', 'sitemap.xml', 'index.html']);

export type AdminPath = { path: string; error?: undefined } | { path: ''; error: string };

/**
 * ADMIN_PATH from the environment as one path segment without slashes.
 * Empty when unset (the panel is then closed everywhere) or not acceptable (closed, with the reason in `error`).
 */
export function adminPathFrom(raw: string | undefined): AdminPath {
  const p = (raw ?? '').trim().replace(/^\/+|\/+$/g, '');
  if (!p) return { path: '' };
  if (p.includes('/')) return { path: '', error: 'ADMIN_PATH must be one path segment (no "/" inside)' };
  if (!/^[A-Za-z0-9_-]+$/.test(p)) return { path: '', error: 'ADMIN_PATH may use only A-Z, a-z, 0-9, "-" and "_"' };
  if (p.length < ADMIN_PATH_MIN) return { path: '', error: `ADMIN_PATH must be at least ${ADMIN_PATH_MIN} characters (try: openssl rand -hex 24)` };
  if (TAKEN.has(p.toLowerCase())) return { path: '', error: 'ADMIN_PATH must not equal a public path' };
  return { path: p };
}

/** Headers for the panel pages: never cached, never framed, never indexed, and the address never sent on as a referrer */
export const ADMIN_PAGE_HEADERS: Record<string, string> = {
  'Cache-Control': 'no-store',
  'X-Frame-Options': 'DENY',
  'X-Robots-Tag': 'noindex, nofollow, noarchive',
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff',
};
