// The one admin page (server/admin.html): its script parses, every tool of the former two pages (the panel and the
// analytics) still calls its API, every menu section has a view and its words, and every element the script looks
// up by id exists on the page or in the HTML the script writes. npx tsx admin-panel-test.ts
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const file = path.join(path.dirname(fileURLToPath(import.meta.url)), 'admin.html');
const html = fs.readFileSync(file, 'utf8');
check(!fs.existsSync(path.join(path.dirname(file), 'admin-analytics.html')), 'there is one admin page (the analytics page is part of it)');
check(html.includes('<html lang="az">'), 'the server can mark the page with its depth (<html lang="az"> is there)');
check(html.includes('data-admin-panel="unified"'), 'the page says it is the one panel');

const script = html.split('<script>')[1]?.split('</script>')[0] ?? '';
check(script.length > 1000, 'the page has its script');
let parsed = true;
try { new vm.Script(script); } catch (e) { parsed = false; console.error(e); }
check(parsed, 'the script parses');

// every call the two former pages made
const calls = [
  '/api/auth/login',
  // the tools (super admins)
  '/api/admin/stats', '/api/admin/users', '/api/admin/games', '/api/admin/app-version', '/api/admin/reports', '/api/admin/reports/',
  '/api/admin/promos', "/uses'", '/api/admin/complaints', '/api/admin/complaints/report', "/reply'", "/status'", '/api/admin/civs', '/api/admin/mail',
  '/api/admin/users/create', '/ban`', '/premium`', '/gift`', '/refund`', '/qut`', '/logout`', '/delete`', '/api/admin/games/', '/api/admin/reset-gifts',
  // the analytics
  '/api/admin/analytics/me', '/api/admin/analytics/overview', '/api/admin/analytics/players', '/transactions?', '/qut-adjust`', '/api/admin/analytics/site?', '/api/admin/analytics/behavior?',
  '/api/admin/analytics/ads?', '/api/admin/analytics/ad-revenue/import', '/api/admin/analytics/ad-revenue/sync', '/api/admin/analytics/rulers?',
  '/api/admin/analytics/chests?', '/api/admin/analytics/economy?', '/api/admin/analytics/purchases?', '/api/admin/analytics/reports?', "&format=csv'",
  '/api/admin/analytics/audit?', '/api/admin/analytics/settings', '/api/admin/analytics/staff',
];
for (const c of calls) check(script.includes(c), `the page still calls ${c}`);

// the deleting of an account asks first, in its own box (PR #39)
check(html.includes('id="confirmBox"') && html.includes('Bəli, hesabı sil') && script.includes('body: { confirm: u.id }'), 'deleting an account asks first and sends its own id as the confirmation');
// the reset of Premium and gifts still asks for the typed word
check(script.includes("prompt(msg) !== 'SIFIRLA'"), 'the gift reset still asks for SIFIRLA');

// one menu: every section has a view, a name in both languages, and the home screen comes first
const sections = [...script.matchAll(/\{ id: '([a-z]+)', perm: '([a-z.]+)'/g)].map((m) => m[1]);
check(sections[0] === 'overview' && sections.length >= 14, `the menu starts at the home screen (${sections.join(', ')})`);
const views = script.slice(script.indexOf('const VIEWS = {'));
for (const s of sections) {
  check(new RegExp(`\\n  async ${s}\\(v\\)`).test(views), `section ${s} has a view`);
  check(script.split(`'nav.${s}':`).length >= 3, `section ${s} has a name in az and en`);
}
for (const s of ['games', 'complaints', 'promos']) check(script.includes(`{ id: '${s}', perm: 'super'`), `${s} is for super admins only (its API is)`);

// every id the script looks up exists in the page or in the HTML the script writes
const ids = new Set([...html.matchAll(/\bid="([A-Za-z][\w-]*)"/g), ...script.matchAll(/\bsel\('([A-Za-z][\w-]*)'/g)].map((m) => m[1]));
const used = new Set([...script.matchAll(/\$\('([A-Za-z][\w-]*)'\)/g)].map((m) => m[1]));
const missing = [...used].filter((id) => !ids.has(id));
check(!missing.length, `every looked-up id exists (${missing.join(', ') || 'all'})`);
// the fixed part of the page (outside the script) has each id once
const fixed = html.replace(/<script>[\s\S]*<\/script>/, '');
const seen = new Map<string, number>();
for (const m of fixed.matchAll(/\bid="([\w-]+)"/g)) seen.set(m[1], (seen.get(m[1]) ?? 0) + 1);
const twice = [...seen].filter(([, n]) => n > 1).map(([k]) => k);
check(!twice.length, `no id twice on the page (${twice.join(', ') || 'none'})`);
// the player's page writes the letter's text box with its own id (the old panel's "mbody" was the box's own id)
check(!/id="mbody" placeholder/.test(script) && script.includes('id="mtext"'), "the letter's text has its own id, not the box's");
// a phone: the menu stays on the screen as one row of buttons
check(/@media \(max-width:860px\)[\s\S]*#navList \{[^}]*overflow-x:auto/.test(html), 'on a phone the menu is one scrolling row, always visible');
console.log('admin panel page: all checks passed');
