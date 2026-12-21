# TENGRI: WAR OF KHANS — Official Website

A lightweight, responsive static website built from the game's existing repository assets and data.

## Run locally
Open `index.html` through a local static server (for example, `npx serve website`). The browser fetches civilization data and art from the public GitHub repository.

## Configure official destinations
Edit `config.js`:
- `itchUrl`: the exact published TENGRI itch.io project URL.
- `playStoreUrl`: the published Google Play listing URL.
- `windowsDownloadUrl` and `macDownloadUrl`: latest signed release endpoints on the official domain.

The official site is `https://tengriwarofkhans.com`. The same Node backend serves `/api/*`, `/ws`, `/privacy`, `/contact` and `/delete-account`. Configure the reverse proxy to send those paths to the same server process. The admin HTML pages are served by that backend only at the path in `ADMIN_PATH`; all `/api/admin/*` endpoints still require admin authentication. Configure `/windows`, `/mac`, `/desktop/*`, `/tengriwarofkhans` and legal/API paths to the same backend origin on port 1313. Never put secrets in website files.

The browser-play card is intentionally marked as coming soon until a real web game export is deployed. Do not present a non-functional embed as playable.

## Deploy to Cloudflare Pages
Create a Pages project connected to this GitHub repository:
- Production branch: `main` (after this branch is merged)
- Build command: leave empty
- Build output directory: `website`

Then connect `tengriwarofkhans.com` in Pages → Custom domains and follow Cloudflare's DNS instructions. Keep HTTPS enabled.

## Asset source
All hero art, game screenshots, king portraits, flags, and civilization names are loaded from this repository:
- `store/itch-background.jpg`
- `store/itch-screenshots/`
- `godot/art/kings/`
- `godot/art/flags/`
- `shared/civs.json`

The browser cannot guarantee screenshot or source-code blocking. Never put secrets or private game logic in client-side website files.
