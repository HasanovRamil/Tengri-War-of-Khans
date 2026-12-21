// Complaints about the game: a player writes one from the app, sees it with the answers; an admin sees them all in
// the panel, answers with a game letter and an e-mail (and a Qut gift taken from the letter); a daily e-mail counts
// them for the admins. No real letter leaves: MAIL_TEST_OUTBOX collects every e-mail in a file.
import { spawn } from 'node:child_process';
import privacy from '../shared/privacy.json';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { bakuDay, bakuStamp, checkNew, digestDue, digestEmail, forgetUser, playerView, prune, replyEmail, type Complaint } from './complaints';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };

// ---------- the rules, without a server ----------
{
  const now = Date.UTC(2026, 11, 21, 10, 0); // 14:00 in Baku
  const mk = (over: Partial<Complaint>): Complaint => ({ id: 'x', at: now, userId: 'u1', userName: 'Ramil', category: 'bug', text: 'Oyun dondu, düymə işləmir', status: 'open', replies: [], ...over });
  check('error' in checkNew([], 'u1', 'nope', 'Uzun bir mətn buradadır', now), 'an unknown kind is refused');
  check('error' in checkNew([], 'u1', 'bug', '  qısa  ', now), 'a too short text is refused');
  const ok = checkNew([], 'u1', 'payment', '  Qut aldım, gəlmədi, pul çıxıldı  ', now);
  check(!('error' in ok) && ok.text === 'Qut aldım, gəlmədi, pul çıxıldı', 'a good complaint is trimmed and taken');
  const five = Array.from({ length: 5 }, (_, i) => mk({ id: `c${i}`, at: now - i * 3600_000 }));
  check('error' in checkNew(five, 'u1', 'bug', 'Altıncı şikayət bu gün', now), 'six in a day are too many');
  check(!('error' in checkNew(five, 'u2', 'bug', 'Başqa oyunçunun şikayəti', now)), 'another player is not limited by them');
  check(!('error' in checkNew(five.map((c) => ({ ...c, at: c.at - 25 * 3600_000 })), 'u1', 'bug', 'Dünənkilər sayılmır', now)), 'yesterday does not count');

  const view = playerView([mk({ replies: [{ at: now, by: 'admin@example.com', text: 'Düzəltdik', qut: 100, email: 'sent' }] }), mk({ id: 'y', userId: 'u2' })], 'u1');
  check(view.length === 1 && view[0].replies[0].qut === 100 && !('by' in view[0].replies[0]), 'a player sees only their own, without the admin\'s e-mail');

  const list = [mk({}), mk({ id: 'y', userId: 'u2' })];
  check(forgetUser(list, 'u1') && list[0].userId === null && list[0].userName === '' && list[0].status === 'closed' && list[1].userId === 'u2', 'a deleted account leaves no name');
  const old = mk({ id: 'old', status: 'closed', closedAt: now - 400 * 24 * 3600_000 });
  check(prune([old, mk({ id: 'open', at: now - 400 * 24 * 3600_000 })], now).map((c) => c.id).join() === 'open', 'closed complaints go after a year, open ones stay');

  // the daily report: from 9 o'clock Baku, once a day, not before a retry time
  const at = (h: number) => Date.UTC(2026, 11, 21, h - 4, 30);
  check(bakuDay(Date.UTC(2026, 11, 21, 21, 0)) === '2026-12-22', 'Baku is 4 hours ahead');
  check(bakuStamp(Date.UTC(2026, 11, 21, 10, 5)) === '21.12.2026 14:05', 'times are written in Baku time');
  check(!digestDue(at(8), 9, {}), 'not before 9');
  check(digestDue(at(9), 9, {}), 'due from 9');
  check(!digestDue(at(15), 9, { lastDay: '2026-12-21' }), 'only once a day');
  check(digestDue(at(9), 9, { lastDay: '2026-12-20' }), 'again the next day');
  check(!digestDue(at(10), 9, { retryAt: at(11) }), 'after a failure, waits for the retry time');
  const from = now - 24 * 3600_000;
  const d = digestEmail([mk({ id: 'a' }), mk({ id: 'b', category: 'payment', status: 'answered' }), mk({ id: 'c', at: from - 1 })], [{ at: now - 60_000 }, { at: from - 5 }], from, now);
  check(d.count === 2 && /2 yeni şikayət/.test(d.subject) && /Ödəniş və Qut: 1/.test(d.text) && /Oyunçular haqqında şikayət[^\n]*: 1/.test(d.text) && /Cavab gözləyən[^\n]*: 2/.test(d.text), 'the daily e-mail counts what came since the last one');
  check(/0 yeni şikayət/.test(digestEmail([], [], from, now).subject), 'a quiet day still sends a report with 0');

  const e = replyEmail(mk({ text: 'Mətn <b>' }), 'Ramil', 'Düzəltdik', 200);
  check(/Düzəltdik/.test(e.text) && /200 Qut/.test(e.text) && /&lt;b&gt;/.test(e.html) && !/<b>/.test(e.html), 'the answer e-mail carries the answer and the gift, safely');
}

// ---------- through the server ----------
const PORT = 3994;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-complaints-'));
const outbox = path.join(dir, 'outbox.jsonl');
const startServer = () => spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  // the report is due at once (hour 0), so the first tick sends it
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'admin@example.com', MAIL_TEST_OUTBOX: outbox, COMPLAINTS_REPORT_HOUR: '0', COMPLAINTS_REPORT_TO: 'boss@example.com' },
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
const letters = () => (fs.existsSync(outbox) ? fs.readFileSync(outbox, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l)) : []);

try {
  await waitHealthy();
  const signup = async (username: string, email: string) => {
    const st = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1 });
    return call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode });
  };
  const admin = await signup('Admin', 'admin@example.com');
  const pl = await signup('Oyuncu', 'oyuncu@example.com');

  // the first tick (5 s after the start) sends the day's report: no complaints yet
  for (let i = 0; i < 40 && !letters().length; i++) await sleep(250);
  const first = letters();
  check(first.length === 1 && first[0].to.join() === 'boss@example.com' && /0 yeni şikayət/.test(first[0].subject), 'the daily report goes to COMPLAINTS_REPORT_TO');

  check((await raw('POST', '/api/complaints', undefined, { category: 'bug', text: 'Hesabsız şikayət olmaz' })).status === 401, 'a complaint needs an account');
  check((await raw('POST', '/api/complaints', pl.token, { category: 'bug', text: 'qısa' })).status === 400, 'a short complaint is refused');
  const sent = await call('POST', '/api/complaints', pl.token, { category: 'payment', text: 'Qut paketi aldım, amma balansa gəlmədi.' });
  check(sent.ok && sent.complaints.length === 1 && sent.complaints[0].status === 'open', 'a player sends a complaint and sees it');
  await call('POST', '/api/complaints', pl.token, { category: 'bug', text: 'Xəritə bəzən qara görünür.' });

  check((await raw('GET', '/api/admin/complaints', pl.token)).status === 403, 'a player cannot read the panel\'s list');
  const all = await call('GET', '/api/admin/complaints', admin.token);
  check(all.length === 2 && all.every((c: { userName: string; hasEmail: boolean }) => c.userName === 'Oyuncu' && c.hasEmail), 'the admin sees every complaint');
  const payId = all.find((c: { category: string }) => c.category === 'payment').id;

  check((await raw('POST', `/api/admin/complaints/${payId}/reply`, pl.token, { text: 'yox' })).status === 403, 'a player cannot answer');
  check((await raw('POST', `/api/admin/complaints/${payId}/reply`, admin.token, {})).status === 400, 'an empty answer is refused');
  check((await raw('POST', `/api/admin/complaints/${payId}/reply`, admin.token, { text: 'x', qut: 999999 })).status === 400, 'too big a gift is refused');
  const before = letters().length;
  const rep = await call('POST', `/api/admin/complaints/${payId}/reply`, admin.token, { text: 'Yoxladıq, Qut balansına əlavə olundu.', qut: 150 });
  check(rep.ok && rep.email === 'sent', 'the admin answers with a gift');
  const again = await call('POST', `/api/admin/complaints/${payId}/reply`, admin.token, { text: 'Yoxladıq, Qut balansına əlavə olundu.', qut: 150 });
  check(again.replayed === true, 'a double click sends once');
  const mails = letters().slice(before);
  check(mails.length === 1 && mails[0].to === 'oyuncu@example.com' && /Yoxladıq/.test(mails[0].text) && /150 Qut/.test(mails[0].text) && /Qut paketi aldım/.test(mails[0].text), 'the answer reaches the player\'s e-mail');

  const box = await call('GET', '/api/mail', pl.token);
  const letter = box.mail.find((m: { key?: string }) => m.key === 'Şikayətinə cavab');
  check(!!letter && letter.kind === 'reward' && letter.qut === 150 && letter.body === 'Yoxladıq, Qut balansına əlavə olundu.', 'the answer is a game letter with the gift');
  const q0 = (await call('GET', '/api/wallet', pl.token)).qut;
  await call('POST', '/api/mail/claim', pl.token, { id: letter.id });
  const q1 = (await call('GET', '/api/wallet', pl.token)).qut;
  check(q1 - q0 === 150, 'the player takes the gift');

  const mine = await call('GET', '/api/complaints', pl.token);
  const answered = mine.complaints.find((c: { id: string }) => c.id === payId);
  check(answered.status === 'answered' && answered.replies[0].qut === 150 && !answered.replies[0].by, 'the player sees the answer on the complaints page');

  // a gift alone: a thank-you letter
  const bugId = all.find((c: { category: string }) => c.category === 'bug').id;
  await call('POST', `/api/admin/complaints/${bugId}/reply`, admin.token, { qut: 50 });
  const thanks = (await call('GET', '/api/mail', pl.token)).mail.find((m: { qut?: number; bodyKey?: string }) => m.qut === 50);
  check(!!thanks && /təşəkkür/.test(thanks.bodyKey), 'a gift alone comes with a thank-you letter');
  await call('POST', `/api/admin/complaints/${bugId}/status`, admin.token, { status: 'closed' });
  check((await call('GET', '/api/admin/complaints', admin.token)).find((c: { id: string }) => c.id === bugId).status === 'closed', 'the admin closes a complaint');

  const preview = await call('GET', '/api/admin/complaints/report', admin.token);
  check(preview.count === 2 && preview.to.join() === 'boss@example.com' && preview.lastSent > 0, 'the panel shows what the next report will say');

  // after a restart the complaints are still there and today's report is not sent again
  srv.kill();
  await new Promise((r) => srv.once('exit', r));
  const sentBefore = letters().length;
  srv = startServer();
  await waitHealthy();
  await sleep(6_000);
  check((await call('GET', '/api/admin/complaints', admin.token)).length === 2, 'complaints survive a restart');
  check(letters().length === sentBefore, 'the day\'s report is not sent twice');

  // a deleted account leaves no name on its complaints
  await call('POST', '/api/me/delete', pl.token, { password: 'parol123' });
  const left = await call('GET', '/api/admin/complaints', admin.token);
  check(left.every((c: { userId: string | null; userName: string }) => c.userId === null && c.userName === ''), 'a deleted account leaves no name');
  console.log('COMPLAINTS_OK');
} finally {
  // the server writes its files once more when it stops: remove the folder only after it has exited
  if (srv.exitCode === null && srv.signalCode === null) {
    const gone = new Promise((r) => srv.once('exit', r));
    srv.kill();
    await gone;
  }
  fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
