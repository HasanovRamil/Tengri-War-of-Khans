# Admin analytics, player intelligence and economy

Panel: `https://tengriwarofkhans.com/<ADMIN_PATH>/analytics` (also the "Analitika →" button in the main panel). `ADMIN_PATH` is the private path from `server/.env` (see `docs/domain-deploy.md`); `/admin/analytics` answers 404.
Code: `server/analytics.ts` (tables, queries), `server/admin-analytics.ts` (API, roles), `server/revenue-sources.ts`
(AdMob Reporting API, Google Play Orders API), `server/admin.html` (the one admin page, also at …/analytics), `godot/scripts/analytics.gd`
(the app's events). Tests: `server/analytics-test.ts` (no server), `server/analytics-api.ts` (through the server);
both run in `npm test` (CI "Server smoke test").

## What was already there, and what was extended

The game has no PostgreSQL. Accounts live in `DATA_DIR/users.json`; the economy is the SQLite file
`DATA_DIR/economy.sqlite` (`server/economy.ts`): `wallets`, `inventory` (each ruler with its source and time), an
append-only `ledger` (one row per Qut move with the balance after it), `idempotency`, `once_keys`, `promo_codes`.
Nothing was duplicated:

| Spec entity | Where it lives |
|---|---|
| coin_transactions | the existing `ledger` (previous balance = balance − delta) |
| player_inventory, ruler_acquisitions | the existing `inventory` (source = the economy transaction kind) |
| chest_openings | read back from the ledger rows `chest:<id>`, `starter:chest`, `streak:N:chest` and `duplicate` (the note holds every drop) |
| player_devices | new `installations` + `installation_accounts` |
| player_sessions | new `app_sessions` |
| player_events, ad_events | new `player_events` (ad events are `ad_*` names) |
| advertising_revenue_reports | new `ad_revenue_reports` |
| purchases, purchase_refunds | new `purchases` (one row per store token hash; refunds are its status) — users.json keeps its list |
| admin_audit_logs | new `admin_audit_logs` (append-only: SQLite triggers refuse UPDATE and DELETE) |
| roles | new `admin_roles` (+ `ADMIN_EMAILS`, `MODERATOR_EMAILS` in .env) |
| settings | new `analytics_settings` (the collection switch) |

## Migrations

`schema_migrations` records each applied migration; `analytics-001` runs once, in one transaction, on the first
start of the new server. It only adds: three indexes on the existing tables (`ledger (kind, at)`, `ledger (at)`,
`inventory (item)`) and the new tables above. No existing row is changed, so an older server can still run on the
file (it ignores the new tables). At start the server also copies every purchase already in users.json into
`purchases` (idempotent: keyed by the token's hash; the token itself is never stored there).

## API (all JSON; every route checks the role on the server)

| Route | Permission | What |
|---|---|---|
| `GET /api/t/config` | public | `{ collect }`: does the server store app events |
| `POST /api/t/events` | public, token optional | a batch `{ installationId, sessionId, device, events[] }` (≤100 events; 120 batches/min per IP, 30 per installation) |
| `GET /api/admin/analytics/me` | staff | role, permissions, what is configured |
| `GET …/overview` | analytics.view | players, finance (super only), Qut |
| `GET …/players?q&sort&page&size` | players.view | search, sort, pages |
| `GET …/players/:id` | players.view | profile, finance, ads, collection, devices |
| `GET …/players/:id/transactions?category&from&to&before&limit` | players.view | the ledger with before/after balances |
| `POST …/players/:id/qut-adjust` `{delta, reason}` + `Idempotency-Key` | economy.adjust | controlled Qut change, never below 0 |
| `GET …/ads?range` | analytics.view (revenue: finance.view) | events, rewards granted, reported revenue, eCPM |
| `GET …/rulers?range&rarity&source&platform` | analytics.view | owners, copies, sources, Qut/money revenue |
| `GET …/chests?range` | analytics.view | openings, Qut, drops by rarity vs configured odds |
| `GET …/economy?range` | analytics.view | supply, earned/spent by category, daily series |
| `GET …/purchases?range&status&category&page` | finance.view | the purchase list and the period's revenue |
| `GET …/reports?range[&format=csv]` | finance.view | daily revenue report, CSV export |
| `POST …/ad-revenue/import` `{csv}` | settings.manage | an AdMob CSV report |
| `POST …/ad-revenue/sync` `{from,to}` | settings.manage | read the AdMob API now |
| `GET …/audit?target&admin&action&before` | audit.view | the audit log |
| `GET/POST …/staff` | staff.manage | give / take the moderator or super role |
| `GET/POST …/settings` `{collect, reason}` | settings.manage | the collection switch |
| `POST /api/site/hit?k=<key>` | public | the website's counter (visit, google_play, itch, windows, mac, web); 204, 60/min per IP |
| `GET …/behavior?range` | analytics.view | what players do: session length, where they leave, screens, modes, the lesson, the new-player funnel, D1/D7/D30 |
| `GET …/site?range` | analytics.view | the website: visits, platform-card clicks, browser games started, per day |

`range` = `today | yesterday | last7 | last30 | this_month | prev_month | all | custom&from=YYYY-MM-DD&to=YYYY-MM-DD`
(days in `REPORT_UTC_OFFSET_MIN`, Baku by default).

## Permissions

- **Super admin** (`ADMIN_EMAILS`, or given in the panel): everything, including the old `/admin` actions.
- **Moderator** (`MODERATOR_EMAILS`, or given in the panel): overview without money, players without e-mail,
  payments or full installation ids, ads/rulers/chests/economy statistics. No purchases, reports, audit log,
  settings, staff or any change; the old `/admin` API answers 403.
- A player's token gets 403 on every analytics route; no token gets 401.

## Audit log

Every POST to `/api/admin/*` (the old panel's gifts, premium, bans, refunds, deletes, mail, promo codes…) is written
after the answer: admin, role, action, target account, its Qut / premium / ban / rulers before and after, the
request without passwords or tokens, the reason, the idempotency key and the status. The analytics routes write
their own entries (Qut adjustments with exact before/after, role changes, the collection switch, revenue imports).

## How the app sends events (Godot)

`godot/scripts/analytics.gd` is a child of the `Net` autoload (not an autoload of its own, so desktop packs keep the
same base). At start it asks `/api/t/config`; while `collect` is false it drops everything and sends no id.
With it on:

- `installation_id`: random, made once (`user://install.cfg`). A reinstall or cleared data makes a new one; it is not
  a device identifier. `session_id`: new per start and after 30 minutes in the background.
- events: `app_open`, `app_background`, `app_foreground`, `heartbeat` (every 60 s in the foreground), `session_ended`,
  `login`, `logout`, `registration_started`, `registration_completed`, `offline_game`, `screen` (a scene opened:
  `App.go`, and the first scene of a session), `game_start` (mode ai / hotseat / online / tutorial, `resumed` = a save or
  an online game opened again), `game_end` (won / lost, rounds), `game_leave` (left before the end, its round; not sent
  for online games), `tutorial_step` (the lesson's step id and number), `tutorial_end` (done, or closed with ✕ at a
  step), and the rewarded-ad steps
  (`ad_request`, `ad_loaded`, `ad_load_failed`, `ad_impression`, `ad_rewarded_start`, `ad_rewarded_complete`,
  `ad_show_failed`, `ad_dismissed`, `ad_paid`).
- device: platform, model, OS version, build, screen size, language. No IMEI, MAC, advertising id.
- queued on disk, sent every 30 s and when the app goes to the background; each event has its own id, so a batch
  sent twice is stored once. Every request also carries `X-Installation-Id`, which links the signed-in account.
- Sessions end on `session_ended`, or 5 minutes after their last heartbeat (phones kill apps without a word).
- A run from the Godot editor (development, CI) never reports unless `TENGRI_ANALYTICS=1`.

## Money: where each figure comes from

- **Purchases** count as revenue only when completed and verified (Play checked with Google, or an itch redeem).
  Purchases taken while Play was not configured are asked about again (30 s after a start, every 30 minutes, or
  "Google ilə yoxla" on the purchases page: `POST …/purchases/recheck`, finance.view) and become verified if paid.
  Unverified, refunded and duplicate tokens are listed apart and never added.
  - *Estimated*: the catalogue list price in USD (`shared/store.json`).
  - *Confirmed*: Google's order (`GET applications/{pkg}/orders/{orderId}`): total, tax and
    `developerRevenueInBuyerCurrency` (net after Google's fee), per currency. Read every 30 minutes for new purchases
    when `GOOGLE_PLAY_PACKAGE` + `GOOGLE_SERVICE_ACCOUNT_FILE` are set; the service account needs
    **View financial data** in Play Console.
  - Refunds: the existing Voided Purchases check (every 6 h), the admin's refund button, or a REFUNDED order.
  - Platform fees: estimated with `PLAY_FEE_RATE` / `ITCH_FEE_RATE` until the order gives the real net.
- **Ad revenue** comes only from AdMob's reports: the AdMob Reporting API (`ADMOB_*` in .env, read every 6 hours for
  the last 7 days) or a CSV exported from AdMob and imported in the panel. A day imported again replaces its rows.
  Impressions are never turned into money. The app's `ad_paid` values (AdMob's per-impression estimate) are shown
  apart, labelled as an estimate.
- **Rewards granted** = AdMob's server-side verification callbacks that paid Qut (`video` in the ledger), each
  transaction once.

## Deployment

1. Merge the PR, then on the server `bash server/deploy.sh` (the migration runs by itself at start).
2. Optional, in `server/.env`: `MODERATOR_EMAILS`, `REPORT_UTC_OFFSET_MIN`, `PLAY_FEE_RATE`, `ITCH_FEE_RATE`,
   `ANALYTICS_EVENT_RETENTION_DAYS`, `ADMOB_PUBLISHER_ID`, `ADMOB_CLIENT_ID`, `ADMOB_CLIENT_SECRET`,
   `ADMOB_REFRESH_TOKEN` (see `.env.example`).
3. Give the Play service account "View financial data" for confirmed order amounts.
4. Update the privacy policy (`shared/privacy.json`) to describe installation, session and ad-event analytics, then
   turn collection on in the panel (Settings). Until then the app sends nothing.
5. A new app build (Android / PC / web) is needed for the app's events; the server pages work without it.

## Not done, and why

- Device and session data is off until the privacy policy says so: the current text promises that games without an
  account are not sent to the server and that there are no analytics tracking tools.
- The AdMob API and the Play Orders API are implemented and tested against recorded answers, not against the live
  services (no credentials here).
- Manufacturer: Godot has no portable call for it; the model string is kept.
- Chests are sold only for Qut, so their real-money revenue is always 0.
- "Other known expenses" has no source in the game yet; the report shows it as not recorded.

## The website's counters (page «Sayt»)

The official site (`website/`) reports, with a beacon, a **visit** when its page opens and a **click** on each
platform card: Google Play, itch.io, Windows, macOS, the web version. The browser game at `/tengriwarofkhans/`
counts a **game started** when the engine fetches the game pack (`*.pck`), so a page opened by a crawler is not a
play. Code: `server/site-counts.ts`, the table `site_counts` (migration `analytics-002`).

Only totals per Baku day are stored (`day, key, count`): no account, cookie, device id or address. Repeats from the
same address within 30 minutes count once; the address is held only in memory, hashed with a key made at start, and
forgotten after 30 minutes. These counts do not depend on the collection switch (they hold nothing about a person).

## Player behaviour (page «Oyunçu davranışı»)

`GET …/behavior?range` (`Analytics.behavior`), from the app's own events. A player is an installation.

- **Sessions**: count, average and median foreground minutes (heartbeat seconds; a session killed before its first
  heartbeat counts its first-to-last event, at most a minute), minutes and sessions per player, length buckets, per day.
- **Where players leave**: each session keeps its last place (`app_sessions.last_screen`, migration `analytics-003`):
  a scene, `game:<mode>`, `game_over:<mode>` or `tutorial:<step>`. The page lists the ended sessions by that place, and
  the ones shorter than a minute apart.
- **Screens**: opens, players and foreground time per scene (background time is left out, one stretch is capped at 30 min).
- **Modes**: new games, continued ones, won, lost, left unfinished and the average round they were left at.
- **The lesson**: players who reached each step, who finished, and where ✕ closed it.
- **Funnel** of the installations first seen in the period: opened → lesson started → lesson finished → game started →
  game finished → sign-up started → account made → came back another day.
- **Retention**: D1 / D7 / D30 = came back on that local day after the first one; only first days old enough count.

Nothing here is collected while the switch is off. The privacy rules describe it since version 4 (2026-12-24); events, sessions and installations not seen for `ANALYTICS_EVENT_RETENTION_DAYS` (395) are deleted.
