#!/usr/bin/env bash
# Tengri serverini qurur və ya yeniləyir. sudo/root lazım deyil.
#   bash server/deploy.sh
# Docker işləyirsə Docker ilə, yoxsa Node.js (nvm) + pm2 ilə işə salır.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

echo "== Kod yenilənir"
git pull --ff-only || echo "(git pull alınmadı — yerli kodla davam edirik)"

# Windows version: the newest game build (made by GitHub Actions, branch desktop-dist).
# The Windows app downloads it from the server and offers "Yenilə".
DESKTOP_DIR="$ROOT/server/data/desktop"
if git fetch -q origin "+desktop-dist:refs/remotes/origin/desktop-dist" 2>/dev/null; then
  mkdir -p "$DESKTOP_DIR"
  git archive origin/desktop-dist | tar -x -C "$DESKTOP_DIR"
  echo "== Windows versiyası: $(cat "$DESKTOP_DIR/version.json" 2>/dev/null)"
else
  echo "(Windows versiyası hələ qurulmayıb — desktop-dist branch-i yoxdur)"
fi

# Windows (Godot): version.json and the Web build (GitHub Actions, branch godot-dist), and the newest game pack
# (release windows-latest: over GitHub's 100 MB limit for a file in git). The installed game downloads the pack
# and offers "Yenidən başlat"; /windows and version.json → installer point to the installer on the release.
if git fetch -q origin "+godot-dist:refs/remotes/origin/godot-dist" 2>/dev/null; then
  NEW="$DESKTOP_DIR/godot.new"
  rm -rf "$NEW" && mkdir -p "$NEW"
  git archive origin/godot-dist | tar -x -C "$NEW"
  jfield() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" "$NEW/version.json" 2>/dev/null | head -1 || true; }
  PCK="$(jfield pck)"; PCK_URL="$(jfield pck_url)"; PCK_SHA="$(jfield sha256)"
  OK=1
  if [ -n "$PCK" ] && [ ! -f "$NEW/$PCK" ]; then
    if [ -f "$DESKTOP_DIR/godot/$PCK" ]; then
      cp "$DESKTOP_DIR/godot/$PCK" "$NEW/$PCK"
    elif [ -n "$PCK_URL" ]; then
      echo "== Oyun paketi endirilir: $PCK"
      curl -fsSL --retry 3 -o "$NEW/$PCK" "$PCK_URL" || OK=0
    else
      OK=0
    fi
    if [ "$OK" = 1 ] && [ -n "$PCK_SHA" ] && [ "$(sha256sum "$NEW/$PCK" | cut -d' ' -f1)" != "$PCK_SHA" ]; then
      echo "(oyun paketinin sha256-sı uyğun gəlmir)"; OK=0
    fi
  fi
  # the Web game's pack is on the release too (over 100 MB): same file as the Windows pack → copy, else download
  WEB_URL="$(jfield web_pck_url)"; WEB_SHA="$(jfield web_sha256)"
  if [ "$OK" = 1 ] && [ -n "$WEB_URL" ] && [ ! -f "$NEW/web/index.pck" ]; then
    mkdir -p "$NEW/web"
    if [ -n "$WEB_SHA" ] && [ "$WEB_SHA" = "$PCK_SHA" ] && [ -f "$NEW/$PCK" ]; then
      cp "$NEW/$PCK" "$NEW/web/index.pck"
    elif [ -n "$WEB_SHA" ] && [ -f "$DESKTOP_DIR/godot/web/index.pck" ] && \
         [ "$(sha256sum "$DESKTOP_DIR/godot/web/index.pck" | cut -d' ' -f1)" = "$WEB_SHA" ]; then
      cp "$DESKTOP_DIR/godot/web/index.pck" "$NEW/web/index.pck"
    else
      echo "== Web oyun paketi endirilir"
      curl -fsSL --retry 3 -o "$NEW/web/index.pck" "$WEB_URL" || OK=0
    fi
    if [ "$OK" = 1 ] && [ -n "$WEB_SHA" ] && [ "$(sha256sum "$NEW/web/index.pck" | cut -d' ' -f1)" != "$WEB_SHA" ]; then
      echo "(Web oyun paketinin sha256-sı uyğun gəlmir)"; OK=0
    fi
  fi
  if [ "$OK" = 1 ]; then
    rm -rf "$DESKTOP_DIR/godot" && mv "$NEW" "$DESKTOP_DIR/godot"
    echo "== Windows (Godot) versiyası: $(cat "$DESKTOP_DIR/godot/version.json" 2>/dev/null)"
  else
    rm -rf "$NEW"
    echo "(Windows (Godot): $PCK endirilmədi — köhnə versiya qalır. Sonra yenidən: bash server/deploy.sh)"
  fi
else
  echo "(Windows (Godot) versiyası hələ qurulmayıb — godot-dist branch-i yoxdur)"
fi

if [ ! -f server/.env ]; then
  cp server/.env.example server/.env
  echo
  echo "server/.env yaradıldı. İndi doldur və skripti yenidən işə sal:"
  echo "  nano server/.env"
  exit 1
fi
PORT="$(grep -E '^PORT=' server/.env | cut -d= -f2 | tr -d '[:space:]')"
PORT="${PORT:-1313}"

USE_DOCKER=0
if docker ps >/dev/null 2>&1; then
  USE_DOCKER=1
  echo "== Docker tapıldı, konteyner qurulur"
  docker compose -f server/docker-compose.yml up -d --build
else
  echo "== Docker yoxdur və ya icazə yoxdur — Node.js ilə işə salırıq"
  export NVM_DIR="$HOME/.nvm"
  NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
  if [ "$NODE_MAJOR" -lt 20 ]; then
    if [ ! -s "$NVM_DIR/nvm.sh" ]; then
      echo "== nvm quraşdırılır (ev qovluğuna, sudo olmadan)"
      curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
    fi
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh"
    nvm install 22 >/dev/null
    nvm use 22 >/dev/null
  fi
  echo "== Node $(node -v)"
  cd "$ROOT/server"
  npm ci --omit=dev
  npm i --no-save pm2@5 >/dev/null
  PM2="$ROOT/server/node_modules/.bin/pm2"
  if "$PM2" describe tengri >/dev/null 2>&1; then
    "$PM2" restart tengri --update-env
  else
    "$PM2" start "$ROOT/server/node_modules/.bin/tsx" --name tengri --cwd "$ROOT/server" -- index.ts
  fi
  "$PM2" save
  # server yenidən başlayanda oyun serveri də özü qalxsın (istifadəçi crontab-ı, sudo lazım deyil)
  NODE_BIN="$(dirname "$(command -v node)")"
  if command -v crontab >/dev/null; then
    (crontab -l 2>/dev/null | grep -v 'tengri-pm2'; echo "@reboot PATH=$NODE_BIN:\$PATH $PM2 resurrect # tengri-pm2") | crontab -
  else
    echo "(crontab yoxdur: server yenidən başlayanda bu skripti əl ilə işə sal)"
  fi
  cd "$ROOT"
fi

echo "== Yoxlanılır (server açılana qədər 30 saniyəyə qədər gözləyirik)"
OK=0
for _ in $(seq 1 15); do
  sleep 2
  if curl -fsS -m 3 "http://127.0.0.1:$PORT/api/health" >/tmp/tengri-health 2>/dev/null; then OK=1; break; fi
  # rootless Docker: the published port may not answer from the host itself — ask inside the container
  if [ "$USE_DOCKER" = 1 ] && docker compose -f server/docker-compose.yml exec -T tengri wget -qO- -T 3 "http://127.0.0.1:$PORT/api/health" >/tmp/tengri-health 2>/dev/null; then OK=1; break; fi
done
if [ "$OK" = 1 ]; then
  cat /tmp/tengri-health
  echo
  # the app talks to the official HTTPS address (Caddy forwards /api and /ws to this port, docs/domain-deploy.md)
  PUBLIC_URL="${PUBLIC_URL:-https://tengriwarofkhans.com}"
  if curl -fsS -m 10 "$PUBLIC_URL/api/health" >/dev/null 2>&1; then
    echo "Hazırdır! Tətbiq bu ünvanla işləyir: $PUBLIC_URL (yoxlandı ✓)"
  else
    echo "Server bu kompüterdə işləyir (port $PORT), amma $PUBLIC_URL cavab vermədi."
    echo "DNS-i və Caddy-nin bu porta yönləndiyini yoxla (docs/domain-deploy.md)."
  fi
else
  echo "Server cavab vermədi. Loglara bax:"
  echo "  docker compose -f server/docker-compose.yml logs   (Docker ilə)"
  echo "  server/node_modules/.bin/pm2 logs tengri            (Node ilə)"
  exit 1
fi
