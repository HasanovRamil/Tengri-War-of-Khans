# Tengri: War of Khans

A turn-based strategy game made with **Godot 4.7** (`godot/`: Android, Windows, macOS, Web) and a Node.js + TypeScript
server (`server/`). There is no Expo / React Native app any more.

- The rules live twice and must stay equal: `src/game/*.ts` (used by the server) and `godot/engine/*.gd`.
- Tables and texts live in `shared/`; `godot/shared` is its copy: never edit it by hand, run `npm run shared`.
- Texts are written in Azerbaijani in the code and translated in `shared/i18n/<lang>.json`.
- Rulers are sold for Qut only; real money buys Qut packs.
- Never work on `main` directly: a branch and a pull request.

## Before declaring any task done

```bash
npm run typecheck
npm run shared:check
npx tsx scripts/godot-i18n-check.ts   # every text is in every language
npx tsx scripts/rules-test.ts
npm run conformance                   # then godot --headless --path godot -s res://tests/conformance.gd
godot --headless --path godot -s res://tests/parse_check.gd
```
