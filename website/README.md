# TENGRI: WAR OF KHANS — Official Website

The official site, served at **https://tengriwarofkhans.com** (`www.` redirects there). A lightweight, responsive
static page built from the game's existing repository assets and data.

## Pages and links
- `/` — the game: about, kingdoms, gameplay, screenshots, downloads.
- Downloads: Google Play (`config.js` → `playStoreUrl`), Windows (`/windows`), macOS (`/mac`), itch.io (`config.js` → `itchUrl`).
- Legal: `/privacy` (Privacy Policy), `/terms` (Terms of Service), `/contact`, `/delete-account`. These are served by the
  game server from `shared/privacy.json`, the same rules text players accept in the game — edit the text there, not here.
- `robots.txt`, `sitemap.xml` (public pages only), `app-ads.txt` (AdMob).

- Play in browser: `/tengriwarofkhans/` (the game's web build on the server). Clicks on the platform links are counted
  as daily totals (`data-track`, `/api/site/hit`).

## Languages
The site speaks the game's twelve languages (`godot/scripts/app.gd` `LANGS`).
- `index.html` holds the English text, so the page reads in English before the script runs, without JavaScript and for
  search engines. `i18n.js` has every text in all of them; an element names its text with `data-i18n`,
  `data-i18n-html` (text with `<br>`/`<span>`) or `data-i18n-attr="placeholder:key; aria-label:key"`.
- Which language: `/az/`, `/tr/`, `/es/`, … (or the older `?lang=az`) in the address, else the one picked before in this browser (localStorage), else the
  browser's first language that the game has, else English. The picker in the top bar keeps the pick and puts it in the
  address, so a shared link opens in that language. `hreflang` links in the page and `sitemap.xml` name every address.
- The kingdoms' names, rulers and titles come from the game's own translations (`shared/i18n/<lang>.json` data.civs):
  `python3 scripts/build-website.py --data` writes them into `data/kingdoms.json` (no images, no Pillow needed).
- A new language: one entry in `LANGS` and one text per key in `i18n.js`, one more in `LANGS` of
  `scripts/build-website.py`, one in `server/site-texts.ts` (with its texts) and in the paths of `server/index.ts` and `server/admin-path.ts`, a menu row in `index.html` and an `hreflang` line in `index.html` and `sitemap.xml`.
- The legal pages (`/privacy`, `/terms`, `/contact`, …) come from the game server (`server/index.ts`, `shared/privacy.json`), not from this folder.

## Ruler and kingdom pages (search engines)
`server/site-pages.ts` makes them when the server starts, from `shared/*.json`, in every language (texts: `server/site-texts.ts`): `/rulers/`,
`/rulers/<name>/` (the three main rulers of each kingdom), `/kingdoms/<id>/` (with every ruler of the catalogue) and the
translated home pages `/az/`, `/tr/`, …. They are listed in `/sitemap-rulers.xml`. Their look is `pages.css`, their
pictures `img/rulers/` (`python3 scripts/build-website.py --rulers`). Names of the other rulers in English, Turkish and
Russian: `server/ruler-names.json`. A change there needs a server restart (`server/deploy.sh`). Test: `npx tsx
site-pages-test.ts` in `server/`.

## Run locally
Start the game server (`cd server && npm start`): it serves this folder at http://127.0.0.1:1313/, with the legal
pages and download links.

## Deploy
The game server serves this folder itself; Caddy on the VPS, where set up, serves it and passes every other path to the game server: `deploy/Caddyfile`, with the
DNS, SSL and VPS steps in `docs/domain-deploy.md`. A change here is live after `git pull` on the server (`server/deploy.sh`
does it); Caddy needs no restart.

## Images and data (no GitHub loading, protected copies)
The site uses only its own files: `img/` (logo, hero, marked ruler cards, screenshots) and
`data/kingdoms.json`. They are made from the game's art by `python3 scripts/build-website.py` (needs Pillow):
- the newest logo from `godot/art/brand/`;
- ruler cards only for kingdoms drawn in the new art style; `OLD_STYLE` in the script lists the kingdoms still
  waiting for new art (take one out once its `godot/art/kings/<civ>.webp` is redrawn, then run the script again);
- every ruler carries the TENGRI medallion over the body, never over the face; screenshots carry it only over a ruler shown large (`SHOT_KINGS` in the script); all are served small;
- screenshots from `store/website-shots/` (kept outside `website/`, so the full-size originals are never served) if it has any, otherwise `store/itch-screenshots/`.

The page blocks the right-click menu, dragging, printing and the usual save / view-source / developer-tools
shortcuts. Nothing shown in a browser can be fully protected, and a web page cannot stop a screenshot, so only small copies are served.
The original art in this repository is public while the repository is public.
