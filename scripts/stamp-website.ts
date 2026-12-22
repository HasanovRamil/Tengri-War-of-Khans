// Puts the content hash of the website's styles and scripts into their addresses in website/index.html
// (styles.css?v=1a2b3c4d), so a browser never shows a new page with an old cached style.
// Run after changing website/*.css or *.js: npx tsx scripts/stamp-website.ts  (--check: only tell)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { stampAssets } from '../server/site-pages';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'website');
const file = path.join(root, 'index.html');
const now = fs.readFileSync(file, 'utf8');
const next = stampAssets(root, now);
if (process.argv.includes('--check')) {
  if (now !== next) { console.error('website/index.html is stale: npx tsx scripts/stamp-website.ts'); process.exit(1); }
} else if (now !== next) fs.writeFileSync(file, next);
console.log('website addresses ok');
