# Tengri online server

Node.js server for online games. It uses the same game engine as the app (`../src/game`),
resolves every turn itself and sends each player only what their fog of war allows.

## Run on a Contabo (or any Linux) server with Docker

```bash
# once: install Docker
curl -fsSL https://get.docker.com | sh

# get the code
git clone https://github.com/HasanovRamil/Tengri-War-of-Khans.git tengri-rise-of-khans
cd tengri-rise-of-khans

# e-mail login settings (Gmail app password) — this file stays only on the server
cp server/.env.example server/.env
nano server/.env        # fill SMTP_USER, SMTP_PASS, MAIL_FROM

# build and start (data is kept in server/data)
docker compose -f server/docker-compose.yml up -d --build

# check
curl http://localhost:1313/api/health
```

Open port 1313 in the firewall if it is on (`ufw allow 1313`).
In the app: **Online → Server ünvanı** → `http://YOUR_SERVER_IP:1313`.

Azərbaycanca, sudo-suz addım-addım təlimat: [QURULMA.md](QURULMA.md)

Update after `git pull`:

```bash
docker compose -f server/docker-compose.yml up -d --build
```

## Without Docker

```bash
cd server && npm ci && npm start          # PORT=1313, DATA_DIR=./data
```

Keep it running with pm2: `npm i -g pm2 && pm2 start "npm start" --name tengri && pm2 save`.

## HTTPS (needed for store builds)

Expo Go accepts plain `http://`, but App Store / Play Store builds need `https://`.
The official domain is `https://tengriwarofkhans.com`. Point its A record to the VPS, then install the Caddy config from [`server/Caddyfile`](Caddyfile). Caddy serves the `website/` static landing page and proxies the API, WebSocket, legal pages, downloads and hidden admin path to the same Node backend on `127.0.0.1:1313`. It obtains HTTPS certificates automatically when ports 80 and 443 are reachable.

## E-mail login

Players log in with their e-mail: the server mails a 6-digit code (valid 10 minutes,
max 5 tries, one code per minute). Set `SMTP_USER` / `SMTP_PASS` in `server/.env`
(for Gmail use an **App Password**). Without them the server falls back to name-only
accounts. `DEV_SHOW_CODE=1` returns the code in the API response — only for local tests.

## API

| Method | Path | |
|---|---|---|
| POST | /api/auth/register `{username,email,password}` | check details, mail a 6-digit code |
| POST | /api/auth/register/verify `{email,code}` | create the account → `{token}` |
| POST | /api/auth/login `{login,password}` | login by username or e-mail → `{token}` |
| POST | /api/auth/reset `{email}` | mail a code for a new password |
| POST | /api/auth/reset/verify `{email,code,password}` | set the password, sign out other devices → `{token}` |

Every game endpoint needs a token from an e-mail-confirmed account; there is no other way to sign up.
| POST | /api/games `{civId,sizeId,aiCount,maxHumans,turnSeconds}` | create, returns 6-digit `code` |
| POST | /api/games/join `{code,civId}` | join a lobby |
| GET | /api/games | my games |
| POST | /api/games/:id/start | host starts |
| GET | /api/games/:id/state?since=round | fogged view + last round replay |
| POST | /api/games/:id/orders `{round,orders}` | send this round's orders |
| POST | /api/games/:id/replace-with-bot `{playerId}` | hand a player who left (3 silent rounds, or offline 1 min while the round waits) to the computer; any player still in the game may do it |
| POST | /api/games/:id/take-back | a returning player takes their empire back from the computer |
| WS | /ws?token= | `{type:'game',id}` pings when something changes |

`npm test` runs an end-to-end smoke test (two players, four rounds).

## Qut qeydi (economy.sqlite)

Qut balansları, hökmdar inventarı və hər Qut hərəkəti (ledger) `DATA_DIR/economy.sqlite`-dədir (`server/economy.ts`).
Bu fayl həqiqətdir; `users.json`-dakı `wallet` və `owned` onun surətidir. İlk açılışda köhnə hesablar avtomatik köçürülür
(`migrate` sətri). Hər əməliyyat bir SQLite tranzaksiyasıdır; `Idempotency-Key` başlığı ilə gələn təkrar sorğu ikinci dəfə
ödənmir. Yedəkləmədə `economy.sqlite`, `economy.sqlite-wal` və `users.json`-u birlikdə götürün. Test: `npx tsx economy-test.ts`.
