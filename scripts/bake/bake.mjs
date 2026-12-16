// Bakes the phone app's map art and icons into PNGs for the Godot client, so both look the same.
//   cd scripts/bake && npm ci && npm run bake
// Source: src/components/MapArt.tsx (map), src/components/icons.ts (icons), assets/faces (rulers' faces).
// Output: godot/art/map/baked/*.webp + godot/art/map/baked/atlas.json, godot/art/icons/*.webp (lossless).
// The PNGs are trimmed and composed by scripts/bake/compose.py (Pillow).
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { Resvg } from '@resvg/resvg-js';
import * as esbuild from 'esbuild';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const SCALE = 3; // pixels per board pixel (the phone draws a tile 72 px wide)

// MapArt with two small changes for baking: every function exported, and a "pass" switch that draws
// a figure's body (a) or its hat, weapon, shield and mount (b), so the ruler's face goes in between.
const patchMapArt = {
  name: 'patch-mapart',
  setup(b) {
    b.onLoad({ filter: /MapArt\.tsx$/ }, (args) => {
      let s = fs.readFileSync(args.path, 'utf8');
      const sub = (from, to) => {
        if (!s.includes(from)) throw new Error(`MapArt changed, cannot patch: ${from.slice(0, 60)}`);
        s = s.replace(from, to);
      };
      s = s.replace(/^function /gm, 'export function ').replace(/^const (SPRITE|FIGURES|FLAGS) /gm, 'export const $1 ');
      s += "\nexport let PASS = 'all';\nexport function setPass(p) { PASS = p; }\n";
      // Person: body in pass a, hat/weapon/shield in pass b
      sub('{cape ? <Path d="M-6 -21', "{PASS !== 'b' ? <>{cape ? <Path d=\"M-6 -21");
      sub('      <HatArt hat={hat} color={color} />', "      </> : null}{PASS !== 'a' ? <><HatArt hat={hat} color={color} />");
      sub('      ) : null}\n    </G>\n  );\n}\n\n/** Horse coats', "      ) : null}</> : null}\n    </G>\n  );\n}\n\n/** Horse coats");
      // UnitFigure: shadow, base and machines in pass a; horse and elephant in pass b
      sub('<Ellipse cx={0} cy={0} rx={13} ry={4.5}', "{PASS !== 'b' ? <><Ellipse cx={0} cy={0} rx={13} ry={4.5}");
      sub("      {f.mount === 'horse' ? (", "      </> : null}\n      {f.mount === 'horse' ? (");
      sub('<Horse color={color}', "{PASS !== 'a' ? <Horse color={color}");
      sub("coat={type === 'villager' ? 'bay' : UNIT_COAT[type]} />", "coat={type === 'villager' ? 'bay' : UNIT_COAT[type]} /> : null}");
      sub('<Elephant color={color} />', "{PASS !== 'a' ? <Elephant color={color} /> : null}");
      return { contents: s, loader: 'tsx' };
    });
  },
};

const out = path.join(os.tmpdir(), 'tengri-bake.cjs');
await esbuild.build({
  entryPoints: [path.join(here, 'render.tsx')],
  bundle: true,
  platform: 'node',
  format: 'cjs',
  tsconfigRaw: { compilerOptions: { jsx: 'react-jsx' } },
  outfile: out,
  jsx: 'automatic',
  alias: { 'react-native-svg': path.join(here, 'svg-shim.tsx'), '@': path.join(root, 'src') },
  loader: { '.png': 'dataurl' },
  define: { 'process.env.NODE_ENV': '"production"' },
  nodePaths: [path.join(here, 'node_modules')],
  plugins: [patchMapArt],
  logLevel: 'warning',
});
const R = createRequire(import.meta.url)(out);

const civs = Object.keys(JSON.parse(fs.readFileSync(path.join(root, 'shared/civs.json'), 'utf8')));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-art-'));
const png = (svgText, file, scale = SCALE) => fs.writeFileSync(file, new Resvg(svgText, { fitTo: { mode: 'zoom', value: scale }, font: { loadSystemFonts: false } }).render().asPng());

const list = [];
for (const j of R.jobs(civs)) {
  if (j.team) {
    png(j.svg('#000000'), path.join(tmp, `${j.name}.black.png`));
    png(j.svg('#ffffff'), path.join(tmp, `${j.name}.white.png`));
  } else png(j.svg('#000000'), path.join(tmp, `${j.name}.png`));
  list.push({ name: j.name, team: j.team });
}
// rulers' faces, cut round (drawn on each nation's figures)
const faces = [];
for (const f of fs.readdirSync(path.join(root, 'assets/faces'))) {
  const civ = f.replace(/\.png$/, '');
  const href = 'data:image/png;base64,' + fs.readFileSync(path.join(root, 'assets/faces', f)).toString('base64');
  png(R.faceSvg(href), path.join(tmp, `face_${civ}.png`), SCALE * 2);
  faces.push(civ);
}
// icons: 64 px; the g-* glyphs are white, Godot tints them
const icons = [];
for (const i of R.iconSvgs()) {
  png(i.svg, path.join(tmp, `icon_${i.name}.png`), 64 / 24);
  icons.push(i.name);
}
fs.writeFileSync(path.join(tmp, 'jobs.json'), JSON.stringify({ scale: SCALE, box: [-64, -96, 128, 144], list, faces, faceSpots: R.faceSpots(), icons }));
execFileSync('python3', [path.join(here, 'compose.py'), tmp, path.join(root, 'godot/art')], { stdio: 'inherit' });
fs.rmSync(tmp, { recursive: true, force: true });
