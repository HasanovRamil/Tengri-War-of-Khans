// The website's pages for search engines (server/site-pages.ts): every address in the sitemap has a page, every inner
// link leads to one, each page names itself as canonical, and nothing is left untranslated. npx tsx site-pages-test.ts
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import fs from 'node:fs';
import { SITE, buildSitePages, stampAssets } from './site-pages';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); };
const { pages, sitemap } = buildSitePages(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'website'));
const urls = [...sitemap().matchAll(/<loc>([^<]*)<\/loc>/g)].map((m) => m[1]);
check(urls.length > 2500 && new Set(urls).size === urls.length, 'the sitemap lists every page once');
for (const u of urls) check(pages.has(u.slice(SITE.length)), `the sitemap address has a page: ${u}`);
const titles = new Set<string>();
for (const [p, make] of pages) {
  const html = make();
  check(!/undefined|NaN|\{[a-z]\}/.test(html), `no hole in the text of ${p}`);
  check(html.includes(`href="${SITE}${p}"`) && new RegExp(`rel="canonical"[^>]*href="${SITE}${p}"`).test(html), `${p} is its own canonical`);
  const title = `${p.match(/^\/(az|tr|ru|es|pt|de|fr|id|zh|ja|ko)\//)?.[1] ?? 'en'} ${html.match(/<title[^>]*>([^<]*)/)![1]}`;
  check(!titles.has(title), `a title of its own: ${p}`);
  titles.add(title);
  for (const m of html.matchAll(/href="(\/(?:az|tr|ru|es|pt|de|fr|id|zh|ja|ko|rulers|kingdoms)(?:\/[^"#]*)?)[#"]/g)) check(m[1] === '/' || pages.has(m[1]), `${p} links to a page: ${m[1]}`);
}
check(pages.get('/rulers/attila/')!().includes('<h1>Attila</h1>') && pages.get('/az/rulers/attila/')!().includes('<h1>Atilla</h1>') && pages.get('/ru/rulers/attila/')!().includes('<h1>Аттила</h1>'), 'Attila in his names');
check(pages.get('/tr/')!().includes('<html lang="tr">') && pages.get('/tr/')!().includes('ücretsiz'), 'the Turkish home page is Turkish without JavaScript');
check(pages.get('/ja/rulers/attila/')!().includes('<h1>アッティラ</h1>') && pages.get('/zh/')!().includes('<html lang="zh-Hans">'), 'Japanese and Chinese pages');
{
  const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'website');
  const home = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
  check(stampAssets(root, home) === home && /styles\.css\?v=[0-9a-f]{8}"/.test(home), 'website/index.html names the current styles and scripts (npx tsx scripts/stamp-website.ts)');
  check(/styles\.css\?v=[0-9a-f]{8}"/.test(pages.get('/rulers/attila/')!()), 'the inner pages too');
}
console.log(`ok: ${pages.size} website pages`);
