// The official website's pages for search engines: one page per ruler and per kingdom, in the game's twelve languages.
//   /rulers/                    every ruler, by kingdom          (/az/rulers/, /tr/rulers/, …)
//   /rulers/attila/             a ruler with his own texts in the game (the three main rulers of each kingdom)
//   /kingdoms/ottoman/          a kingdom with all of its rulers
//   /az/ /tr/ /ru/ /es/ …       the home page in that language, already translated for crawlers without JavaScript
//   /sitemap-rulers.xml         all of the above, with their language versions
// Everything is made at start from the game's own tables (shared/*.json), so a change in the game changes the site.
// The other rulers of the catalogue have no text of their own in the game: they are listed on their kingdom's page
// instead of getting hundreds of near-empty pages, which search engines treat as spam. Their names in English, Turkish
// and Russian are in shared/ruler-names.json; one missing there is left out, never guessed; the newer
// languages show the English name. The texts are in server/site-texts.ts.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import civsJson from '../shared/civs.json';
import de from '../shared/i18n/de.json';
import en from '../shared/i18n/en.json';
import es from '../shared/i18n/es.json';
import fr from '../shared/i18n/fr.json';
import idn from '../shared/i18n/id.json';
import ja from '../shared/i18n/ja.json';
import ko from '../shared/i18n/ko.json';
import pt from '../shared/i18n/pt.json';
import ru from '../shared/i18n/ru.json';
import tr from '../shared/i18n/tr.json';
import zh from '../shared/i18n/zh.json';
import roster from '../shared/roster.json';
import rulersJson from '../shared/rulers.json';
import extraNames from '../shared/ruler-names.json';
import { HREFLANG, LANGS, OWN_NAME, T, type Lang } from './site-texts';

export const SITE = 'https://tengriwarofkhans.com';

type Civ = { name: string; short: string; title: string; strengths: string[]; weakness: string; levels: { title: string; hero: string; text: string }[] };
type Kingdom = { name: string; short: string; title: string; strengths: string[]; weakness: string; levels: { title: string; text: string }[] };
type Unit = { name: string; hp: number; attack: number; defense: number; move: number; range: number };

const civs = civsJson as unknown as Record<string, Civ>;
const rulerNames = rulersJson as unknown as Record<string, Record<string, string[]>>;
const extra = extraNames as Record<string, Record<string, string>>;
const tables: Record<string, Record<string, string[]>> = {
  en: en.data.civs, tr: tr.data.civs, ru: ru.data.civs, es: es.data.civs, pt: pt.data.civs, de: de.data.civs, fr: fr.data.civs, id: idn.data.civs, zh: zh.data.civs, ja: ja.data.civs, ko: ko.data.civs,
} as never;

/** A kingdom in a language. The translations are a flat list: name, short, title, king, ship, strengths…, weakness, then title/hero/text per level */
function kingdom(id: string, lang: Lang): Kingdom {
  const c = civs[id];
  const r = lang === 'az' ? undefined : tables[lang][id];
  if (!r) return { name: c.name, short: c.short, title: c.title, strengths: c.strengths, weakness: c.weakness, levels: c.levels };
  const n = c.strengths.length;
  return {
    name: r[0], short: r[1], title: r[2], strengths: r.slice(5, 5 + n), weakness: r[5 + n],
    levels: c.levels.map((_, i) => ({ title: r[6 + n + i * 3], text: r[8 + n + i * 3] })),
  };
}

const esc = (v: unknown) => String(v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);
const SPECIAL: Record<string, string> = { ə: 'e', ı: 'i', ł: 'l', æ: 'ae', ø: 'o', ß: 'ss' };
export const slug = (s: string) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[əıłæøß]/g, (c) => SPECIAL[c]).replace(/['’]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const kebab = (id: string) => id.replace(/[A-Z]/g, (c) => '-' + c.toLowerCase());

const t = (k: keyof typeof T, l: Lang, p: Record<string, string> = {}) => T[k][l].replace(/\{(\w)\}/g, (_, x: string) => p[x] ?? '');

const stop = (l: Lang) => (l === 'zh' || l === 'ja' ? '。' : '.');

type Ruler = { id: string; civ: string; level: number; slug: string; unit: Unit; names: Partial<Record<Lang, string>> };
const all: Ruler[] = roster.rulers.filter((r) => r.civId in civs).map((r) => {
  const level = r.legacy ? Number(r.legacy.split(':')[1]) : 0;
  const names: Ruler['names'] = level
    ? Object.fromEntries(LANGS.map((l) => [l, rulerNames[r.civId][l][level - 1]]))
    : { az: r.name, ...extra[r.id] };
  return { id: r.id, civ: r.civId, level, slug: level ? slug(names.en!) : '', unit: r.unique as Unit, names };
});
const main = all.filter((r) => r.level);
{
  // two rulers with one name (Philip II of Macedon and of Spain): both addresses name the kingdom
  const count = new Map<string, number>();
  for (const r of main) count.set(r.slug, (count.get(r.slug) ?? 0) + 1);
  for (const r of main) if (count.get(r.slug)! > 1) r.slug += '-' + kebab(r.civ);
}

const prefix = (l: Lang) => (l === 'en' ? '' : '/' + l);
const rulerPath = (r: Ruler) => `/rulers/${r.slug}/`;
const kingPath = (id: string) => `/kingdoms/${kebab(id)}/`;

const imageOf = (root: string, r: Ruler) => { const p = `/img/rulers/${r.civ}_${r.level}.webp`; return fs.existsSync(path.join(root, p)) ? p : ''; };
const alternates = (p: string) => [...LANGS.map((l) => [HREFLANG(l), SITE + prefix(l) + p]), ['x-default', SITE + p]];
/** JSON inside a <script>: "<" escaped so a text can never close the element */
const ld = (o: unknown) => `<script type="application/ld+json">${JSON.stringify(o).replace(/</g, '\\u003c')}</script>`;

function layout(l: Lang, p: string, o: { title: string; desc: string; image?: string; crumbs: [string, string][]; body: string }): string {
  const url = SITE + prefix(l) + p;
  const image = SITE + (o.image || '/img/logo-full.webp');
  const crumbs: [string, string][] = [[t('home', l), prefix(l) + '/'], ...o.crumbs];
  return `<!doctype html>
<html lang="${HREFLANG(l)}">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="theme-color" content="#0b0a09">
<title>${esc(o.title)}</title>
<meta name="description" content="${esc(o.desc)}">
<link rel="canonical" href="${url}">
${alternates(p).map(([h, u]) => `<link rel="alternate" hreflang="${h}" href="${u}">`).join('\n')}
<meta property="og:type" content="website"><meta property="og:site_name" content="Tengri: War of Khans"><meta property="og:title" content="${esc(o.title)}"><meta property="og:description" content="${esc(o.desc)}"><meta property="og:url" content="${url}"><meta property="og:image" content="${image}"><meta name="twitter:card" content="summary">
<link rel="icon" type="image/png" href="/img/favicon.png"><link rel="apple-touch-icon" href="/img/apple-touch-icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Cinzel:wght@500;600;700;800&family=Alegreya+SC:wght@500;700;800&family=Manrope:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<link rel="stylesheet" href="/styles.css"><link rel="stylesheet" href="/pages.css">
${ld({ '@context': 'https://schema.org', '@type': 'BreadcrumbList', itemListElement: crumbs.map(([name, href], i) => ({ '@type': 'ListItem', position: i + 1, name, item: SITE + href })) })}
</head>
<body class="page">
<header class="nav solid"><a class="brand" href="${prefix(l)}/"><span class="brand-logo" aria-hidden="true"></span><span class="brand-name">TENGRI<small>WAR OF KHANS</small></span></a><a class="btn btn-gold btn-sm page-cta" href="/tengriwarofkhans/">${esc(t('play', l))}</a></header>
<main class="wrap page-main">
<nav class="crumbs">${crumbs.map(([name, href], i) => (i === crumbs.length - 1 ? `<span aria-current="page">${esc(name)}</span>` : `<a href="${href}">${esc(name)}</a>`)).join(' › ')}</nav>
${o.body}
<p class="page-play"><a class="btn btn-gold" href="/tengriwarofkhans/">${esc(t('play', l))}</a> <a class="btn btn-ghost" href="${prefix(l)}/#download">${esc(t('download', l))}</a></p>
</main>
<footer class="footer"><div class="wrap footer-inner"><nav class="legal"><a href="${prefix(l)}/rulers/">${esc(t('rulers', l))}</a><a href="/privacy">${esc(t('privacy', l))}</a><a href="/terms">${esc(t('terms', l))}</a><a href="/contact">${esc(t('contact', l))}</a></nav><nav class="legal">${LANGS.map((x) => `<a href="${prefix(x)}${p}" hreflang="${HREFLANG(x)}" lang="${HREFLANG(x)}"${x === l ? ' aria-current="true"' : ''}>${OWN_NAME[x]}</a>`).join('')}</nav></div></footer>
</body>
</html>
`;
}

const link = (l: Lang, r: Ruler) => `<a href="${prefix(l)}${rulerPath(r)}">${esc(r.names[l])}</a>`;
/** the kingdom's rulers: the main ones (strongest first) as links, the rest as text. Azerbaijani, Turkish and Russian have
 * their own names for the rest; the other languages show the English name, marked as English */
function rulerList(l: Lang, civ: string, except?: Ruler): string {
  const own = (r: Ruler) => r.names[l] ?? (l === 'tr' || l === 'ru' ? undefined : r.names.en);
  const of = all.filter((r) => r.civ === civ && r !== except && own(r));
  const items = [...of.filter((r) => r.level).sort((a, b) => b.level - a.level).map((r) => link(l, r)), ...of.filter((r) => !r.level).map((r) => (r.names[l] ? esc(r.names[l]) : `<span lang="en">${esc(own(r))}</span>`))];
  return `<ul class="names">${items.map((x) => `<li>${x}</li>`).join('')}</ul>`;
}

function rulerPage(root: string, l: Lang, r: Ruler): string {
  const k = kingdom(r.civ, l);
  const name = r.names[l]!;
  const lv = k.levels[r.level - 1];
  const image = imageOf(root, r);
  const seen = new Set([name]);
  const other = LANGS.filter((x) => { const n = r.names[x]!; if (seen.has(n)) return false; seen.add(n); return true; }).map((x) => `<span lang="${HREFLANG(x)}">${esc(r.names[x])}</span>`);
  const stats = (['hp', 'attack', 'defense', 'move', 'range'] as const).map((s) => `<div><dt>${esc(t(s, l))}</dt><dd>${r.unit[s]}</dd></div>`).join('');
  const body = `<article class="ruler${image ? '' : ' no-art'}">
${image ? `<img src="${image}" alt="${esc(`${name} — ${k.name}, Tengri: War of Khans`)}" width="320" height="320">` : ''}
<div><p class="eyebrow">${esc(k.short)} · ${esc(k.title)}</p><h1>${esc(name)}</h1><p class="lead-text">${esc(t('rulerLead', l, { r: name, k: k.name }))}</p>
${other.length ? `<p class="aka">${esc(t('names', l))}: ${other.join(', ')}</p>` : ''}</div></article>
<section><h2>${esc(t('era', l))}</h2><p><strong>${esc(lv.title)}.</strong> ${esc(lv.text)}${stop(l)}</p></section>
<section><h2>${esc(t('unit', l))}${l === 'az' ? `: ${esc(r.unit.name)}` : ''}</h2><dl class="unit">${stats}</dl></section>
<section><h2>${esc(t('strengths', l, { k: k.name }))}</h2><ul>${k.strengths.filter(Boolean).map((s) => `<li>${esc(s)}</li>`).join('')}</ul>${k.weakness ? `<p>${esc(t('weakness', l))}: ${esc(k.weakness)}${stop(l)}</p>` : ''}</section>
<section><h2>${esc(t('others', l, { k: k.name }))}</h2>${rulerList(l, r.civ, r)}<p><a class="more" href="${prefix(l)}${kingPath(r.civ)}">${esc(k.name)} →</a></p></section>`;
  return layout(l, rulerPath(r), {
    title: t('rulerTitle', l, { r: name, k: k.short }), desc: t('rulerDesc', l, { r: name, k: k.name, x: lv.text }), image,
    crumbs: [[t('rulers', l), `${prefix(l)}/rulers/`], [k.short, prefix(l) + kingPath(r.civ)], [name, prefix(l) + rulerPath(r)]], body,
  });
}

function kingdomPage(root: string, l: Lang, id: string): string {
  const k = kingdom(id, l);
  const mains = main.filter((r) => r.civ === id).sort((a, b) => b.level - a.level);
  const cards = mains.map((r) => {
    const image = imageOf(root, r);
    const lv = k.levels[r.level - 1];
    return `<a class="r-card" href="${prefix(l)}${rulerPath(r)}">${image ? `<img src="${image}" alt="${esc(r.names[l])}" width="320" height="320" loading="lazy">` : ''}<h3>${esc(r.names[l])}</h3><p>${esc(lv.text)}</p></a>`;
  }).join('');
  const body = `<p class="eyebrow">${esc(k.title)}</p><h1>${esc(k.name)}</h1><div class="r-cards">${cards}</div>
<section><h2>${esc(t('strengths', l, { k: k.short }))}</h2><ul>${k.strengths.filter(Boolean).map((s) => `<li>${esc(s)}</li>`).join('')}</ul>${k.weakness ? `<p>${esc(t('weakness', l))}: ${esc(k.weakness)}${stop(l)}</p>` : ''}</section>
<section><h2>${esc(t('allOf', l, { k: k.name }))}</h2>${rulerList(l, id)}</section>`;
  return layout(l, kingPath(id), {
    title: t('kingTitle', l, { k: k.name }), desc: t('kingDesc', l, { k: k.name, l: mains.map((r) => r.names[l]).join(', ') }), image: mains.map((r) => imageOf(root, r)).find(Boolean),
    crumbs: [[t('rulers', l), `${prefix(l)}/rulers/`], [k.short, prefix(l) + kingPath(id)]], body,
  });
}

function listPage(l: Lang): string {
  const body = `<h1>${esc(t('rulers', l))}</h1><p class="lead-text">${esc(t('listDesc', l))}</p>
${Object.keys(civs).map((id) => `<section><h2><a href="${prefix(l)}${kingPath(id)}">${esc(kingdom(id, l).name)}</a></h2>${rulerList(l, id)}</section>`).join('\n')}`;
  return layout(l, '/rulers/', { title: t('listTitle', l), desc: t('listDesc', l), crumbs: [[t('rulers', l), `${prefix(l)}/rulers/`]], body });
}

/** The page's own styles and scripts with the hash of their content in the address: a changed file is a new address,
 *  so no browser mixes a new page with an old cached style */
export function stampAssets(root: string, html: string): string {
  return html.replace(/((?:href|src)="\/([\w-]+\.(?:css|js)))(?:\?v=[0-9a-f]+)?"/g, (m, address: string, file: string) => {
    const f = path.join(root, file);
    if (!fs.existsSync(f)) return m;
    return `${address}?v=${crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex').slice(0, 8)}"`;
  });
}

/** website/index.html with the texts of website/i18n.js put in, so the page is in its language before any script runs */
function homePage(root: string, l: Lang): string {
  const box: { window: { TENGRI_I18N?: { T: Record<string, Record<string, string>> } } } = { window: {} };
  vm.runInNewContext(fs.readFileSync(path.join(root, 'i18n.js'), 'utf8'), box);
  const texts = box.window.TENGRI_I18N!.T;
  const text = (key: string) => texts[key]?.[l] ?? texts[key]?.en ?? '';
  let html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
  html = html.replace(/<(\w+)([^>]*\sdata-i18n="([^"]+)"[^>]*)>[^<]*<\/\1>/g, (_, tag, attrs, key) => `<${tag}${attrs}>${esc(text(key))}</${tag}>`);
  html = html.replace(/<(\w+)([^>]*\sdata-i18n-html="([^"]+)"[^>]*)>[\s\S]*?<\/\1>/g, (_, tag, attrs, key) => `<${tag}${attrs}>${text(key)}</${tag}>`);
  html = html.replace(/<[^>]*\sdata-i18n-attr="([^"]+)"[^>]*>/g, (m, spec: string) => spec.split(';').reduce((s, pair) => {
    const [attr, key] = pair.split(':').map((x) => x.trim());
    return s.replace(new RegExp(`(\\s${attr})="[^"]*"`), (_, a) => `${a}="${esc(text(key))}"`);
  }, m));
  const url = `${SITE}${prefix(l)}/`;
  return html.replace('<html lang="en">', `<html lang="${HREFLANG(l)}">`)
    .replace(/(id="canonical" href=")[^"]*/, `$1${url}`)
    .replace(/(property="og:url" content=")[^"]*/, `$1${url}`)
    .replace(/(property="og:title" content=")[^"]*/, `$1${esc(t('homeTitle', l))}`)
    .replace('href="/rulers/"', `href="${prefix(l)}/rulers/"`);
}

/** Every page by its address, made when it is asked for (12 languages: thousands of pages, few of them open at once), and the sitemap that lists them */
export function buildSitePages(root: string): { pages: Map<string, () => string>; sitemap: () => string } {
  const pages = new Map<string, () => string>();
  const paths = ['/rulers/', ...Object.keys(civs).map(kingPath), ...main.map(rulerPath)];
  for (const l of LANGS) {
    if (l !== 'en') pages.set(`${prefix(l)}/`, () => homePage(root, l));
    pages.set(`${prefix(l)}/rulers/`, () => listPage(l));
    for (const id of Object.keys(civs)) pages.set(prefix(l) + kingPath(id), () => kingdomPage(root, l, id));
    for (const r of main) pages.set(prefix(l) + rulerPath(r), () => rulerPage(root, l, r));
  }
  for (const [p, make] of pages) pages.set(p, () => stampAssets(root, make()));
  let sitemap = '';
  const makeSitemap = () => {
    const entries = paths.flatMap((p) => {
      const links = alternates(p).map(([h, u]) => `<xhtml:link rel="alternate" hreflang="${h}" href="${u}"/>`).join('');
      return LANGS.map((l) => `<url><loc>${SITE}${prefix(l)}${p}</loc>${links}</url>`);
    });
    return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n${entries.join('\n')}\n</urlset>\n`;
  };
  return { pages, sitemap: () => (sitemap ||= makeSitemap()) };
}
