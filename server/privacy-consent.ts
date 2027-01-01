// Sign-up needs the box «Qaydaları oxudum və qəbul edirəm»: the app sends the version of the privacy rules
// (shared/privacy.json) and the server keeps when and which version the player accepted. An account made before
// the rules (or before a newer version) tells the app so on sign-in and in /api/me; /api/me/consent records the
// new acceptance and survives a restart. /privacy shows the same text the game shows.
// Since version 2 the rules are global (GDPR, KVKK, COPPA, CCPA, LGPD, PIPA): an account needs 13+, a player
// under 18 needs a parent's consent, only the "minor" flag is kept (not the birth date). Players can report each
// other, download their data, and find the contact page.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';

const PORT = 3995;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-privacy-'));
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1' },
  stdio: 'inherit',
});
let srv = startServer();
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitHealthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
async function raw(method: string, p: string, token?: string, body?: unknown) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, json: await r.json() };
}
async function call(method: string, p: string, token?: string, body?: unknown) {
  const r = await raw(method, p, token, body);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${JSON.stringify(r.json)}`);
  return r.json;
}
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
const V = privacy.version;
const Y = new Date().getUTCFullYear();
const ADULT = { birthYear: Y - 30, birthMonth: 5 };

try {
  await waitHealthy();
  check(V >= 1, `the rules have a version (${V})`);
  for (const [lang, t] of Object.entries(privacy.texts)) check(t.sections.length === 18 && t.title !== '', `${lang}: a title and 18 sections`);

  // without the box (an old app, or a hand-made request) no code is mailed and no account is made
  const none = await raw('POST', '/api/auth/register', undefined, { username: 'Qaydasiz', email: 'qaydasiz@example.com', password: 'parol123' });
  check(none.status === 400 && String(none.json.error).includes('qaydaları qəbul et') && !none.json.devCode, 'sign-up without consent is refused');
  // rules of version 1 asked no age: an app that old cannot make an account
  const v1 = await raw('POST', '/api/auth/register', undefined, { username: 'Qaydasiz', email: 'qaydasiz@example.com', password: 'parol123', consentVersion: 1, ...ADULT });
  check(V < 2 || (v1.status === 400 && !v1.json.devCode), 'sign-up with the rules of version 1 (no age check) is refused');
  // the field checks still answer first, so the player fixes the form before the box
  const bad = await raw('POST', '/api/auth/register', undefined, { username: 'a b', email: 'x@example.com', password: 'parol123' });
  check(String(bad.json.error).includes('İstifadəçi adı'), 'a bad username is still reported first');


  // age: 13+ only; under 18 with a parent's consent; the birth date itself is not kept
  const reg = (username: string, extra: Record<string, unknown>) => raw('POST', '/api/auth/register', undefined, { username, email: `${username.toLowerCase()}@example.com`, password: 'parol123', consentVersion: V, ...extra });
  const noBirth = await reg('Yassiz', {});
  check(noBirth.status === 400 && String(noBirth.json.error).includes('Doğum') && !noBirth.json.devCode, 'sign-up without a birth year and month is refused');
  const kid = await reg('Usaq', { birthYear: Y - 10, birthMonth: 1, country: 'AZ' });
  check(kid.status === 400 && kid.json.underAge === true && kid.json.minAge === 16 && !kid.json.devCode, 'a player under 16 gets no account');
  // a new account needs 16 in every country, known or not
  const de = await reg('Alman', { birthYear: Y - 15, birthMonth: 1, country: 'DE', parentConsent: true });
  check(de.status === 400 && de.json.underAge === true && de.json.minAge === 16 && de.json.params?.age === 16, 'Germany: 15 is under the minimum age 16');
  const kr = await reg('Koreli', { birthYear: Y - 13, birthMonth: 1, country: 'KR', parentConsent: true });
  check(kr.status === 400 && kr.json.minAge === 16, 'Korea: 13 is under the minimum age 16');
  check((await call('GET', '/api/age?country=NL')).minAge === 16 && (await call('GET', '/api/age?country=TR')).minAge === 16, '/api/age names 16 for a new account');
  const nowhere = await reg('Bilinmez', { birthYear: Y - 15, birthMonth: 1, parentConsent: true });
  check(nowhere.status === 400 && nowhere.json.minAge === privacy.unknownCountryAge, 'an unknown country takes the strictest age (16)');
  const teenNo = await reg('Yeniyetme', { birthYear: Y - 17, birthMonth: 1, country: 'AZ' });
  check(teenNo.status === 400 && String(teenNo.json.error).includes('valideyn') && !teenNo.json.underAge, 'a player under 18 needs a parent\'s consent');
  const teenSt = await call('POST', '/api/auth/register', undefined, { username: 'Yeniyetme', email: 'yeniyetme@example.com', password: 'parol123', consentVersion: V, birthYear: Y - 17, birthMonth: 1, parentConsent: true, country: 'AZ' });
  const teen = await call('POST', '/api/auth/register/verify', undefined, { email: 'yeniyetme@example.com', code: teenSt.devCode });
  check(!!teen.token, 'a player under 18 with a parent\'s consent gets an account');

  // with the box: the account keeps when and which version was accepted
  const before = Date.now();
  const st = await call('POST', '/api/auth/register', undefined, { username: 'Razi', email: 'razi@example.com', password: 'parol123', consentVersion: V, ...ADULT });
  const s = await call('POST', '/api/auth/register/verify', undefined, { email: 'razi@example.com', code: st.devCode });
  check(s.user.consentVersion === V && s.user.privacyVersion === V && s.user.consentAt >= before, 'the new account carries consentVersion and consentAt');
  const me = await call('GET', '/api/me', s.token);
  check(me.consentVersion === V && me.privacyVersion === V, '/api/me reports the accepted version');
  const login = await call('POST', '/api/auth/login', undefined, { login: 'razi', password: 'parol123' });
  check(login.user.consentVersion === V, 'sign-in reports the accepted version');

  // an app from before the newest rules is not shut out: it signs up with the version it showed (2 or newer,
  // the age check), the account keeps that version, and the newer app sees it is lower and asks again
  if (V > 2) {
    const ost = await call('POST', '/api/auth/register', undefined, { username: 'KohneTetbiq', email: 'kohnetetbiq@example.com', password: 'parol123', consentVersion: V - 1, ...ADULT });
    const os2 = await call('POST', '/api/auth/register/verify', undefined, { email: 'kohnetetbiq@example.com', code: ost.devCode });
    check(os2.user.consentVersion === V - 1 && os2.user.privacyVersion === V, 'an older app signs up; the account keeps the older version, so the newer app asks again');
    const later = await call('POST', '/api/me/consent', os2.token, { version: V, ...ADULT });
    check(later.consentVersion === V, 'after the update the new text is accepted');
    const back = await call('POST', '/api/me/consent', os2.token, { version: V - 1, ...ADULT });
    check(back.consentVersion === V, 'an older app accepting again does not lower a newer acceptance');
  }
  const future = await call('POST', '/api/auth/register', undefined, { username: 'Gelecek', email: 'gelecek@example.com', password: 'parol123', consentVersion: V + 1, ...ADULT });
  const fs2 = await call('POST', '/api/auth/register/verify', undefined, { email: 'gelecek@example.com', code: future.devCode });
  check(fs2.user.consentVersion === V, 'an app newer than the server signs up with the server\'s version');

  // an account from before the rules: the server forgets nothing else, the app asks again
  const st2 = await call('POST', '/api/auth/register', undefined, { username: 'Kohne', email: 'kohne@example.com', password: 'parol123', consentVersion: V, ...ADULT });
  const k = await call('POST', '/api/auth/register/verify', undefined, { email: 'kohne@example.com', code: st2.devCode });
  await sleep(1500);
  let exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  const file = path.join(dir, 'users.json');
  const list = JSON.parse(fs.readFileSync(file, 'utf8')) as { id: string; consentAt?: number; consentVersion?: number }[];
  const saved = list.find((u) => u.id === s.user.id) as Record<string, unknown> | undefined;
  check(saved?.consentVersion === V && typeof saved.consentAt === 'number', 'the consent is written to users.json');
  check(saved?.minor === false && typeof saved.ageCheckedAt === 'number' && !JSON.stringify(list).includes(String(Y - 30)), 'only the age check is kept, not the birth year');
  const savedTeen = list.find((u) => u.id === teen.user.id) as Record<string, unknown> | undefined;
  check(savedTeen?.minor === true && typeof savedTeen.parentConsentAt === 'number' && savedTeen.minAgeApplied === 16, 'a minor keeps when the parent agreed and which minimum age applied');
  check(!JSON.stringify(list).includes('"AZ"') && !JSON.stringify(list).includes('"DE"'), 'the country is not kept');
  for (const u of list) if (u.id === k.user.id) { delete u.consentAt; delete u.consentVersion; }
  fs.writeFileSync(file, JSON.stringify(list));
  srv = startServer();
  await waitHealthy();
  const kl = await call('POST', '/api/auth/login', undefined, { login: 'kohne', password: 'parol123' });
  check(kl.user.consentVersion === 0 && kl.user.consentAt === null && kl.user.privacyVersion === V, 'an old account signs in with consentVersion 0');
  // an app newer than the server is not told to update: it counts as the server's version (the age is still asked)
  const newerNoAge = await raw('POST', '/api/me/consent', kl.token, { version: V + 1 });
  check(newerNoAge.status === 400 && !String(newerNoAge.json?.error ?? '').includes('köhnə'), 'a newer app is asked the age, never told to update');
  const noAuth = await raw('POST', '/api/me/consent', undefined, { version: V });
  check(noAuth.status === 401, 'consent needs a sign-in');
  const noAge = await raw('POST', '/api/me/consent', kl.token, { version: V });
  check(noAge.status === 400, 'accepting again needs the birth year and month');
  if (V > 2) {
    // the app the player has is older than the server's rules: its text is accepted, the player keeps playing
    const older = await call('POST', '/api/me/consent', kl.token, { version: V - 1, ...ADULT });
    check(older.consentVersion === V - 1 && older.privacyVersion === V, 'an older app\'s acceptance is recorded as its own version');
    const olderNoAge = await raw('POST', '/api/me/consent', kl.token, { version: 2 });
    check(olderNoAge.status === 400, 'rules with the age check still need the birth year and month');
  }
  // the rules of version 1 asked no age: an app that old sends none
  const v1ok = await call('POST', '/api/me/consent', kl.token, { version: 1 });
  check(v1ok.consentVersion >= 1, 'an app with the rules of version 1 can accept them (no age asked)');
  const v0 = await raw('POST', '/api/me/consent', kl.token, { version: 0 });
  check(v0.status === 200 && v0.json?.consentVersion >= 1, 'an app that sends no version is not shut out (counts as version 1)');
  const ok = await call('POST', '/api/me/consent', kl.token, { version: V, ...ADULT });
  check(ok.consentVersion === V && ok.consentAt > 0, 'accepting again records the version');
  check((await call('GET', '/api/me', kl.token)).consentVersion === V, '/api/me sees the new consent');

  // it stays after a restart
  await sleep(1500);
  exited = new Promise((r) => srv.once('exit', r));
  srv.kill();
  await exited;
  srv = startServer();
  await waitHealthy();
  check((await call('POST', '/api/auth/login', undefined, { login: 'kohne', password: 'parol123' })).user.consentVersion === V, 'the new consent survives a restart');

  // the public page shows the same text as the game, in every language, with the contact address
  const html = await (await fetch(base + '/privacy')).text();
  for (const t of Object.values(privacy.texts)) check(html.includes(t.sections[15].title.replace(/&/g, '&amp;')), `/privacy shows «${t.sections[15].title}»`);
  check(html.includes(privacy.email) && html.includes('GeoLite2') && html.includes('delete-account') && html.includes('href="contact"') && html.includes('my-data'), '/privacy has the contact, the GeoLite2 credit and the contact, data and deletion links');
  check(!html.includes('**'), '/privacy turns **bold** into HTML');

  // an old account whose player says they are under 13 is deleted on the spot
  const st3 = await call('POST', '/api/auth/register', undefined, { username: 'Kicik', email: 'kicik@example.com', password: 'parol123', consentVersion: V, ...ADULT });
  const kc = await call('POST', '/api/auth/register/verify', undefined, { email: 'kicik@example.com', code: st3.devCode });
  const gone = await raw('POST', '/api/me/consent', kc.token, { version: V, birthYear: Y - 9, birthMonth: 3 });
  check(gone.status === 401 && gone.json.underAge === true && gone.json.deleted === true && gone.json.signedOut === true, 'an account of a player under 13 is deleted');
  const after = await raw('POST', '/api/auth/login', undefined, { login: 'kicik', password: 'parol123' });
  check(after.status >= 400, 'the deleted account cannot sign in');

  // an account made before the 16+ rule keeps its country's age: a 14-year-old in Azerbaijan is not deleted
  const old14 = { birthYear: Y - 14, birthMonth: 1, parentConsent: true, country: 'AZ' };
  const st4 = await call('POST', '/api/auth/register', undefined, { username: 'KohneHesab', email: 'kohnehesab@example.com', password: 'parol123', consentVersion: V, ...ADULT });
  const oh = await call('POST', '/api/auth/register/verify', undefined, { email: 'kohnehesab@example.com', code: st4.devCode });
  const asked = await call('GET', '/api/age?country=AZ', oh.token);
  check(asked.minAge === 13, '/api/age names the country\'s age for an account that exists');
  const kept = await raw('POST', '/api/me/consent', oh.token, { version: V, ...old14, birthYear: Y - 15 });
  check(kept.status === 200, 'an account that exists keeps its country\'s minimum age and is not deleted');

  // reports: about a player the reporter knows; an admin renames the reported name
  await call('POST', '/api/friends/request', teen.token, { name: 'Razi' });
  const r0 = await raw('POST', '/api/report', teen.token, { userId: s.user.id });
  check(r0.status === 400, 'a report needs a reason');
  const stranger = await raw('POST', '/api/report', teen.token, { userId: kl.user.id, reason: 'name' });
  check(stranger.status === 404, 'a player one does not know cannot be reported by id');
  const self = await raw('POST', '/api/report', teen.token, { userId: teen.user.id, reason: 'name' });
  check(self.status >= 400, 'one cannot report oneself');
  check((await call('POST', '/api/report', teen.token, { userId: s.user.id, reason: 'name', note: 'pis ad' })).ok === true, 'a report is filed');
  check((await call('POST', '/api/report', teen.token, { userId: s.user.id, reason: 'name' })).already === true, 'the same open report is not filed twice');
  const admin = await call('POST', '/api/auth/login', undefined, { login: 'razi', password: 'parol123' });
  const list2 = await raw('GET', '/api/admin/reports', admin.token);
  check(list2.status === 403 || list2.status === 401, 'only an admin reads the reports');

  // download my data: in the app and on the web page with a password
  const mine = await call('GET', '/api/me/export', teen.token);
  check(mine.account?.username === 'Yeniyetme' && mine.account?.email === 'yeniyetme@example.com' && mine.reportsFiled?.length === 1 && !JSON.stringify(mine).includes('passHash'), 'the export holds the account and the reports filed, not the password');
  const web = await call('POST', '/api/auth/export', undefined, { login: 'yeniyetme', password: 'parol123' });
  check(web.account?.username === 'Yeniyetme', 'the web export works with the password');
  const webBad = await raw('POST', '/api/auth/export', undefined, { login: 'yeniyetme', password: 'sehv-parol' });
  check(webBad.status >= 400, 'the web export refuses a wrong password');
  const contact = await (await fetch(base + '/contact')).text();
  check(contact.includes(privacy.owner) && contact.includes(privacy.email) && contact.includes('my-data'), '/contact names the owner and the address');
  check((await fetch(base + '/my-data')).status === 200, '/my-data opens');
  console.log('PRIVACY CONSENT OK');
} catch (e) {
  console.error('PRIVACY CONSENT FAILED', e);
  process.exitCode = 1;
} finally {
  srv.kill();
}
