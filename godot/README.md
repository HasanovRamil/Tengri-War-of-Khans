# Tengri — Godot 4 client

**The game map looks the same as on the phone** (2026-11-25): diamond tiles seen from an angle, land as
low blocks, and the phone's own pictures (forests, mountains, animals, buildings by level, towns, unit
figures with the rulers' faces). 3D is on hold until decided otherwise.

- The pictures are not drawn twice: `scripts/bake` renders the phone's art (`src/components/MapArt.tsx`)
  and icons (`src/components/icons.ts`) to PNGs in `art/map/baked/` and `art/icons/`. After changing the
  phone's art: `cd scripts/bake && npm ci && npm run bake`.
- Pieces in a player's colour are baked twice (colour black / colour white, in one PNG); `MapArt.material()`
  mixes them with any colour in a shader.
- `scripts/map2d.gd` (map), `map_art.gd` (the baked pieces), `unit2d.gd` (units), `map_labels.gd` (town
  names), `map_overlay.gd` / `tile_ring.gd` (moves, targets, selection), `map_camera.gd` (drag / pinch / wheel).
- The game screen's bars (resource chips, round, population and ranking cards, "Sıran", the action row)
  follow the phone's `src/app/game.tsx`.
- `tests/map_shots.tscn`: the map close up (`TENGRI_WIDE=1` for a PC window).
- The 3D prototype files below (`game_map.gd`, `map_decor.gd`, `fx_pool.gd`) are kept only for later; no
  screen uses them. Its camera, unit and scene files (`camera_rig.gd`, `unit_view.gd`, `main.gd`) are gone.

The 3D version of the game, built with **Godot 4.7 + GDScript** and the **Compatibility** renderer
(OpenGL ES 3 / WebGL 2), so one code path runs on weak Android phones, Windows and the web.
The React Native app in the repo root keeps working unchanged; this folder is separate.

## What is here (stage 0 + camera + walking)

| File | What it does |
| --- | --- |
| `scripts/grid.gd` | All grid maths. Square tiles, 8 neighbours — the same rules as `src/game` (Polytopia-like). A hex map later only swaps this class |
| `scripts/game_map.gd` | Draws a map made by the TypeScript engine. Each kind of object is one MultiMesh (tiles, trees, peaks, towns) → a few draw calls for the whole map |
| `scripts/fx_pool.gd` | Fixed pool of particle bursts (dust per terrain, later smoke/sparks). Nothing is created during play; live effects are capped per quality level |
| `scripts/settings.gd` | Quality Low / Medium / High (shadows, effect limit, 3D resolution). Web starts Low, phones Medium |
| `scripts/pathing.gd` | Reachable tiles + paths. **Simplified** movement rules for the prototype; the full rules come with the engine port |
| `data/sample_map.json` | A real map from the TS engine: `npx tsx scripts/export-map.ts 7 18 continents > godot/data/sample_map.json` |
| `art/reference_tile.glb` | 1×1 m tile + 0.5 m soldier + 0.9 m footprint for the 3D artist (made by `tools/make_reference_tile.gd`) |

## The game engine (engine/*.gd)

The rules are a 1:1 port of the TypeScript engine (`src/game`), which the online server keeps using.
The state is a `Dictionary` with exactly the same JSON shape as `GameState` in TS, so online states
and saves work as they are.

| File | Port of |
| --- | --- |
| `engine/js.gd` | JavaScript number behaviour: 32-bit rng math, `Math.round`, stable sort, JSON ints |
| `engine/canon.gd` | canonical JSON + hash, to compare states with TS |
| `engine/data.gd` | reads `res://shared/*.json` (civs, units, buildings, techs, rulers, texts) |
| `engine/rules.gd` | `rules.ts` + the tech helpers of `techs.ts` |
| `engine/diplomacy.gd`, `order.gd`, `mapgen.gd`, `turn.gd`, `ai.gd` | the files of the same name |

**One set of tables.** `shared/` (repo root) is the source; the app and server import it, Godot reads
the copy in `godot/shared/`. After changing a table: `npx tsx scripts/sync-shared.ts`
(`--check` fails when the copy is stale).

**Same game in both engines.** `npx tsx scripts/conformance.ts` plays 18 fixed games in TS (every map
type, difficulty and state, a scripted person in some, up to 70 rounds) and records each round's
orders and a state hash. `tests/conformance.gd` must give the same, bit for bit:

```bash
npx tsx scripts/conformance.ts                                   # TS → tests/conformance/games.json
godot --headless --path godot -s res://tests/conformance.gd      # all equal: 18 games, 645 rounds
npx tsx scripts/conformance.ts dump 3 12                         # TS state of game 3 after round 12 (to diff a failure)
```

**When a rule changes**: change `src/game/*.ts` and the matching `engine/*.gd`, run both commands.
Rules that use randomness must use `rand(s)` / `shuffle(s, a)` — never `sort(() => rand() - 0.5)`,
`Math.hypot` or `**` (they differ between JS engines).

## Menus and saves

`scenes/home.tscn` (main scene) → `scenes/setup.tscn` → `scenes/game.tscn`. The autoload `App`
(`scripts/app.gd`) keeps the language (`user://settings.cfg`) and the one saved game
(`user://save.json`, written after every order and round; "Davam et" on the home screen).
"Bir telefonda": the players plan the same round in turn behind a cover screen.

```bash
xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/menu_shots.tscn   # whole menu flow, screenshots to /tmp/godot_menu
npx tsx scripts/godot-i18n-check.ts   # every I18n.t("…") text of the Godot client is in shared/i18n en/ru/tr
```

## Online (scripts/net.gd, account / online / lobby scenes)

The same server and accounts as the phone app (`server/index.ts`). The autoload `Net` keeps the
address, token and name in `user://net.cfg`, makes the HTTP calls (`await Net.call_api(...)`) and
listens to the WebSocket pings (`game_changed`, `bot_note`), reconnecting by itself.
Home → "Online" → `account.tscn` (log in; sign up / password reset with a 6-digit e-mail code)
→ `online.tscn` (my games, create, join by code) → `setup.tscn` in "create" / "join" mode →
`lobby.tscn` (code, seats, alliances, host starts) → `game.tscn` with `{"online": id}`.
In the game the map is the fogged view the server sends; "Göndər" sends the round's orders, "↶"
takes them back while others still play, a new round comes with its replay (compact frames
expanded on top of the final view). Banners: someone left → "Yerini kompüterə ver"; the computer
plays my empire → "İdarəni geri al". A countdown shows the turn time.
`friends.tscn`: add by username, accept / decline requests, online status, game invitations (join
with one tap); from the waiting room it invites friends to that game. `profile.tscn`: online
record, language, log out, delete the account (password confirms; Google Play needs this).

```bash
(cd server && PORT=3998 DATA_DIR=$(mktemp -d) DEV_SHOW_CODE=1 npx tsx index.ts &)
TENGRI_SERVER=http://127.0.0.1:3998 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/online_shots.tscn
```

## Tutorial (scripts/ui/tutorial.gd)

The first game against the computer, and "📖 Təlim" on the home screen (a small map, one easy
rival, Göytürk), open a step-by-step card: meet the capital → tap the ruler → walk → tap the
city → build next to it → train a villager (goes to the idle building) → research → end the
turn → what comes next. Each step moves on when the player does it (game.gd emits `ordered`,
`selected`, `screen_opened`, `round_done`); a gold ring pulses on the tile to tap and the
button to press glows. "Keç" skips a step, "✕" ends the lesson.

```bash
xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/tutorial_shots.tscn   # the lesson played through, screenshots to /tmp/godot_tutorial
```

## Sound (scripts/sound.gd, godot/audio)

The autoload `Sfx` plays the effects (a pool of 8 players), loops the background music and
lets soldiers answer "Əmrə hazırıq!" through the device's speech engine (when it has a voice
for the language; Azerbaijani falls back to a Turkish voice). Switches: effects, music, voice on
the home screen (saved in `user://settings.cfg`), and one 🔊/🔇 button in the game.
Sounds play for button clicks, orders (build, upgrade, move, attack…), every replay step, the
round's drum, captures, level-ups, research, victory and defeat. Which unit makes which sound
(cannon, catapult, musket, elephant, camel, ship under way…) is decided in `scripts/sound.gd`
(`attack_name`, `move_name`) and checked by `tests/sound_map.gd`. All files are made with ElevenLabs:
download the sheet from the flow, then `python3 scripts/split-elevenlabs-sounds.py <sheet>` (needs
numpy, ffmpeg) writes `godot/audio/*.mp3` and the seamless `music.ogg`.
(`scripts/make-godot-sounds.py` made the older synthesised set and would overwrite these.)

## Builds (export_presets.cfg)

Android (debug APK `net.ocaq.tengri.godot`, installs next to the store app), Windows, Web (no
threads: the round is computed on the main thread there), Linux. The GitHub workflow
`.github/workflows/godot-build.yml` checks the tables, runs the Godot tests and the conformance
test, exports Android + Windows + Web and keeps them as the run's artifacts. Locally (export
templates installed): `godot --headless --path godot --export-release "Web" ../build/godot/web/index.html`.

## Run

```bash
godot --path godot                      # play (tap/click a unit, then a lit tile)
godot --headless --path godot -s res://tests/run_tests.gd   # 25 checks: grid, paths, camera limits, walking, effect caps
xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/soak_play.tscn   # 4 whole games played like a restless person; every error with its round (SOAK_ROUNDS=n)
xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/nav_crawl.tscn   # presses every button of every menu screen and reports where it goes (NAV_WIDE=1, NAV_LANG=en, NAV_SHOTS_ONLY=1, TENGRI_SERVER for the online screens)
```

## Next stages

1. 3D models (GLB) in place of the placeholder shapes.
2. Release signing for Play Store; Steam package.

## The game screen (scenes/game.tscn — the main scene)

A game against three computer rivals on the real rules, seen through your own eyes (fog of war:
clouds where nobody has been, dim where nobody of yours looks now).

| File | What it does |
| --- | --- |
| `scripts/game.gd` | the screen: plan of the round (orders tried on a copy, like the app), taps, "↶" undo, end of round on a worker thread, replay of what you could see ("Keç" skips) |
| `scripts/ui/tile_panel.gd` | sheet for the tapped tile: land, unit, town, building and every order there (move/attack hints, capture, burn/kill villager, board/land ships, train, villagers, build, upgrade, repair, market) |
| `scripts/ui/screens.gd` | research tree (branches, prices, forks, the civ's own techs ★) and diplomacy (offers to answer, peace / alliance / war) |
| `scripts/map_decor.gd` | buildings by level, markets growing with their caravan partners, roads, resources, walls, town names |
| `scripts/state_view.gd` | engine state → what the map draws, for one player's eyes |
| `scripts/ui/ui_kit.gd`, `scripts/i18n.gd` | Tengri look (claude/tengri-dizayn.md) and texts from `shared/i18n` (same tables as the app) |

```bash
xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/game_shots.tscn   # plays 10 rounds through the panel, screenshots to /tmp/godot_game
```

Fonts: Commissioner and Alegreya (SIL Open Font License), the same as the app — they have ə.

## Windows (the PC version)

Since 2026-11-25 Windows gets the Godot game; the old Electron app (`desktop/`) only points its players to it.

- **Installer:** every push builds `Tengri-Setup.exe` (Actions → "Godot build" → Artifacts → `Tengri-Setup`).
  On `main` it is also published as an asset of the release **`windows-latest`** (it is over GitHub's 100 MB limit
  for a file in git), with the game pack of the build (`tengri-<build>.pck`); **`…/windows`** redirects to it
  (`version.json` → `installer`), and `bash server/deploy.sh` downloads the pack to the server (`version.json` → `pck_url`).
  The Web game's own pack (`web/index.pck`, also over 100 MB with the CJK fonts) goes there too, as `web-<build>.pck`;
  deploy.sh puts it back as `web/index.pck` (`version.json` → `web_pck_url`, `web_sha256`). Per-user install (no admin), Start menu, optional desktop icon, uninstaller (`installer/tengri.iss`).
- **Updates (`scripts/boot.gd`, autoload `Boot`, must stay first):** the game asks `…/desktop/godot/version.json`
  on start, downloads the new game pack (a few MB) in the background, checks its sha256 and shows
  "Yeni versiya hazırdır · Yenidən başlat". On the next start the pack is mounted before any other autoload.
  A pack can only replace files: when the engine version, `project.godot` or the `class_name` list changes,
  the build's `base` changes and the game offers the new installer ("Yüklə") instead.
  Local test: `TENGRI_UPDATE_TEST=1 TENGRI_UPDATE_BASE=http://127.0.0.1:8811` with a `build.json` in `godot/`.

## macOS

- Every push exports `Tengri-macOS.zip` (preset "macOS": universal .app for Apple Silicon and Intel, macOS 10.13+/11+).
  It is **ad-hoc signed** by Godot's built-in signer (Apple Silicon refuses unsigned apps) but **not notarized**
  (that needs a paid Apple Developer account, $99/year). So the first start needs: right-click → **Open**, or, on
  macOS 15+, System Settings → Privacy & Security → **Open Anyway**.
- The zip is over GitHub's 100 MB file limit, so `main` builds upload it to the release **`mac-latest`** instead of
  `godot-dist`; **`…/ramilisaugur/mac`** redirects there. Installed Macs update from the same packs as Windows;
  when the `base` changes, "Yüklə" opens the new zip (`version.json` → `mac`).
- Payment on a Mac is the itch.io flow, the same as Windows.
- **PC screen (`scripts/layout.gd`, autoload `Layout`):** wide windows use a 1280×800 base size (readable text),
  menus are a centred column, the window opens at 1280×800 and remembers its size and place.
  "Bir telefonda" reads "Bir kompüterdə" on a PC.
