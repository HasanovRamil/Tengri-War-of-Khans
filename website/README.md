# TENGRI: WAR OF KHANS — Official Website

The official site, served at **https://tengriwarofkhans.com** (`www.` redirects there). A lightweight, responsive
static page built from the game's existing repository assets and data.

## Pages and links
- `/` — the game: about, kingdoms, gameplay, screenshots, downloads.
- Downloads: Google Play (`config.js` → `playStoreUrl`), Windows (`/windows`), macOS (`/mac`), itch.io (`config.js` → `itchUrl`).
- Legal: `/privacy` (Privacy Policy), `/terms` (Terms of Service), `/contact`, `/delete-account`. These are served by the
  game server from `shared/privacy.json`, the same rules text players accept in the game — edit the text there, not here.
- `robots.txt`, `sitemap.xml` (public pages only), `app-ads.txt` (AdMob).

The browser-play card stays marked as coming soon until a real web game export is deployed.

## Run locally
Open `index.html` through a local static server (for example, `npx serve website`). The browser fetches civilization
data and art from the public GitHub repository. The legal pages and download links need the game server.

## Deploy
Caddy on the game's VPS serves this folder and passes every other path to the game server: `deploy/Caddyfile`, with the
DNS, SSL and VPS steps in `docs/domain-deploy.md`. A change here is live after `git pull` on the server (`server/deploy.sh`
does it); Caddy needs no restart.

## Asset source
All hero art, game screenshots, king portraits, flags, and civilization names are loaded from this repository:
- `store/itch-background.jpg`
- `store/itch-screenshots/`
- `godot/art/kings/`
- `godot/art/flags/`
- `shared/civs.json`

Never put secrets, private game logic or the admin panel's address in website files: everything here is public.
