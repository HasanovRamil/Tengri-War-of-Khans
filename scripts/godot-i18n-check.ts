// Every Azerbaijani text the game shows (I18n.t("…") in godot/scripts, the engine's and the server's texts) must be in
// shared/i18n/<lang>.json → ui for every language of godot/scripts/app.gd LANGS, with the same
// {placeholders} as the English text. npx tsx scripts/godot-i18n-check.ts [--list]
import fs from 'node:fs';
import path from 'node:path';

const root = path.join(__dirname, '..');
const files: string[] = [];
const walk = (d: string) => {
  for (const f of fs.readdirSync(d)) {
    const p = path.join(d, f);
    if (fs.statSync(p).isDirectory()) walk(p);
    else if (f.endsWith('.gd')) files.push(p);
  }
};
walk(path.join(root, 'godot', 'scripts'));
const keys = new Set<string>();
const unq = (s: string) => s.replace(/\\"/g, '"');
for (const f of files) {
  const s = fs.readFileSync(f, 'utf8');
  for (const m of s.matchAll(/I18n\.t\(\s*(?:"((?:\\.|[^"])*)"|'((?:\\.|[^'])*)')/g)) keys.add(unq(m[1] ?? m[2]));
  // I18n.t({...}[x]) / I18n.t({...}.get(...)): the values of the dictionary literal
  for (const m of s.matchAll(/I18n\.t\(\{([^}]*)\}/g)) for (const v of m[1].matchAll(/:\s*"([^"]*)"/g)) keys.add(v[1]);
  // const TERRAIN := {...} in i18n.gd
  if (f.endsWith('i18n.gd')) for (const m of s.matchAll(/"\w+": "([^"]+)"/g)) keys.add(m[1]);
}
// the engine's and the server's texts: Azerbaijani templates the client translates when it shows them
const read = (f: string) => fs.readFileSync(path.join(root, f), 'utf8');
const q = (s: string) => s.replace(/\\'/g, "'");
for (const f of ['turn', 'rules', 'diplomacy']) {
  const s = read(`src/game/${f}.ts`);
  for (const m of s.matchAll(/fail\(ev, p, (?:naval \? )?'((?:\\.|[^'])*)'(?: : '((?:\\.|[^'])*)')?/g)) for (const k of [m[1], m[2]]) if (k) keys.add(q(k));
  for (const m of s.matchAll(/text: '((?:\\.|[^'])*)'/g)) keys.add(q(m[1]));
}
for (const m of read('server/index.ts').matchAll(/(?:bad\(res, |error: )'((?:\\.|[^'])*)'/g)) keys.add(q(m[1]));
// map sizes, map types, victory modes and difficulties: their names and texts
const game = JSON.parse(read('shared/game.json'));
for (const list of [game.mapSizes, game.mapTypes, game.winModes, game.difficulties]) for (const x of list) for (const k of ['name', 'text']) if (x[k]) keys.add(x[k]);
for (const k of keys) if (!/\p{L}/u.test(k)) keys.delete(k);
let bad = 0;
const missing: string[] = [];
const appGd = fs.readFileSync(path.join(root, 'godot', 'scripts', 'app.gd'), 'utf8');
const langs = [...appGd.match(/const LANGS := (.*)/)![1].matchAll(/\["(\w+)"/g)].map((m) => m[1]).filter((l) => l !== 'az');
const ph = (s: string) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join();
const enUi = JSON.parse(fs.readFileSync(path.join(root, 'shared', 'i18n', 'en.json'), 'utf8')).ui;
for (const l of langs) {
  const ui = JSON.parse(fs.readFileSync(path.join(root, 'shared', 'i18n', `${l}.json`), 'utf8')).ui;
  for (const k of keys) if (!(k in ui)) {
    bad++;
    if (l === 'en') missing.push(k);
    if (!process.argv.includes('--list')) console.log(`missing ${l}: "${k}"`);
  }
  // the languages added after en/ru/tr were translated from the English text: same placeholders
  if (!['en', 'ru', 'tr'].includes(l)) for (const [k, v] of Object.entries(enUi)) {
    const t = ui[k];
    if (typeof t !== 'string' || (t.trim() === '' && String(v).trim() !== '')) {
      bad++;
      console.log(`empty ${l}: "${k}"`);
    } else if (ph(t) !== ph(String(v))) {
      bad++;
      console.log(`placeholders ${l}: "${k}" → "${t}"`);
    }
  }
}
if (process.argv.includes('--list')) console.log(JSON.stringify(missing, null, 1));
else console.log(bad ? `${bad} problems` : `all ${keys.size} Godot texts translated in ${langs.join(', ')}`);
process.exit(bad ? 1 : 0);
