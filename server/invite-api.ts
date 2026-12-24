// Friend invites through the server: a code and a link for every account, the invite page, a code typed at
// sign-up or later (friends at once), and what is refused (one's own code, a second code, after 7 days, an
// unknown code). The reward itself (paid once, not on the same device, at most 10) is in invite-test.ts.
// npx tsx invite-api.ts
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';

const PORT = 3989;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-invite-api-'));
// an account made 8 days ago: too old to type a code
fs.writeFileSync(path.join(dir, 'users.json'), JSON.stringify([
  { id: 'old1', name: 'Qoca', username: 'Qoca', email: 'qoca@example.com', token: 'old-token-123456789', createdAt: Date.now() - 8 * 86_400_000, consentAt: Date.now(), consentVersion: privacy.version },
]));
const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'boss@example.com' },
  stdio: 'inherit',
});
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitHealthy() {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); return; } catch { await sleep(250); } }
  throw new Error('server did not start');
}
async function raw(method: string, p: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const r = await fetch(base + p, { method, redirect: 'manual', headers: { 'Content-Type': 'application/json', ...headers, ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const text = await r.text();
  let json: any = text;
  try { json = JSON.parse(text); } catch { /* html */ }
  return { status: r.status, json, text };
}
async function call(method: string, p: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const r = await raw(method, p, token, body, headers);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${JSON.stringify(r.json)}`);
  return r.json;
}
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
async function reg(name: string, email: string, extra: Record<string, unknown> = {}, headers: Record<string, string> = {}) {
  const st = await call('POST', '/api/auth/register', undefined, { username: name, email, password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1, ...extra });
  return (await call('POST', '/api/auth/register/verify', undefined, { email, code: st.devCode }, headers)).token as string;
}
const PHONE_A = { 'X-Invite-Device': 'i1111111111111111' };
const PHONE_B = { 'X-Invite-Device': 'i2222222222222222' };

try {
  await waitHealthy();
  const A = await reg('Aydan', 'aydan@example.com');
  const inv = await call('GET', '/api/invite', A, undefined, PHONE_A);
  check(/^[A-HJKMNP-Z2-9]{6}$/.test(inv.code) && inv.link.endsWith('/invite/' + inv.code), 'every account has a short code and a link');
  check(inv.qut === 500 && inv.days === 7 && inv.maxRewards === 10 && inv.invited === 0 && inv.canEnter && inv.daysLeft === 7, 'the reward, the limits, and a new account can still type a code');
  check((await call('GET', '/api/invite', A)).code === inv.code, 'the code stays the same');

  const page = await raw('GET', `/invite/${inv.code.toLowerCase()}?lang=en`);
  check(page.status === 200 && page.text.includes(inv.code) && page.text.includes('play.google.com') && page.text.includes('500'), 'the invite link opens a page with the code, the reward and where to get the game');
  const pageAz = await raw('GET', `/invite/${inv.code}`, undefined, undefined, { 'Accept-Language': 'az-AZ,az;q=0.9' });
  check(pageAz.text.includes('Dəvət kodu'), 'the page follows the browser\'s language');
  check((await raw('GET', '/invite/ZZZZZZ')).status === 302, 'an unknown code\'s page goes to the home page');

  check((await raw('POST', '/api/invite/redeem', A, { code: inv.code }, PHONE_A)).json.error === 'Öz dəvət kodunu yaza bilməzsən', 'one\'s own code is refused');

  // a code typed later
  const B = await reg('Bəhruz', 'behruz@example.com');
  const bad = await raw('POST', '/api/invite/redeem', B, { code: 'ZZZZZZ' }, PHONE_B);
  check(bad.status === 400 && bad.json.error === 'Bu dəvət kodu tapılmadı', 'an unknown code is refused');
  const ok = await call('POST', '/api/invite/redeem', B, { code: inv.code.toLowerCase() }, PHONE_B);
  check(ok.friend === 'Aydan' && ok.qut === 500, 'a friend\'s code is accepted (small letters too)');
  const fb = await call('GET', '/api/friends', B);
  const fa = await call('GET', '/api/friends', A);
  check(fb.friends.some((f: any) => f.name === 'Aydan') && fa.friends.some((f: any) => f.name === 'Bəhruz'), 'the two are friends at once');
  const bInv = await call('GET', '/api/invite', B);
  check(!bInv.canEnter && bInv.invitedBy?.name === 'Aydan' && !bInv.invitedBy.rewarded, 'after one code the account cannot type another; the reward waits for the first online game');
  const C = await reg('Cəlil', 'celil@example.com');
  const cCode = (await call('GET', '/api/invite', C)).code;
  check((await raw('POST', '/api/invite/redeem', B, { code: cCode })).json.error === 'Sən artıq bir dəvət kodu yazmısan', 'a second code is refused');
  check((await call('GET', '/api/invite', A)).invited === 1, 'the inviter sees one invited friend');

  // too old
  const late = await raw('POST', '/api/invite/redeem', 'old-token-123456789', { code: inv.code });
  check(late.status === 400 && late.json.params?.days === 7, 'an account older than 7 days cannot type a code');

  // at sign-up
  check((await raw('POST', '/api/auth/register', undefined, { username: 'Yanlis', email: 'yanlis@example.com', password: 'parol123', consentVersion: privacy.version, birthYear: 2000, birthMonth: 1, inviteCode: 'ZZZZZZ' })).json.error === 'Bu dəvət kodu tapılmadı', 'a wrong code at sign-up is said before the e-mail code is sent');
  const D = await reg('Dilara', 'dilare@example.com', { inviteCode: inv.code }, PHONE_A);
  const dInv = await call('GET', '/api/invite', D);
  check(dInv.invitedBy?.name === 'Aydan' && (await call('GET', '/api/friends', D)).friends.some((f: any) => f.name === 'Aydan'), 'a code typed at sign-up: friends at once');

  // the admin's player page
  const boss = await reg('Boss', 'boss@example.com');
  const aId = (await call('GET', '/api/me', A)).id;
  const dId = (await call('GET', '/api/me', D)).id;
  const ad = await call('GET', '/api/admin/users/' + aId, boss);
  check(ad.invite.code === inv.code && ad.invite.invited.length === 2 && ad.invite.invited.some((x: any) => x.name === 'Dilara'), 'the admin sees whom the player invited and how many');
  const dd = await call('GET', '/api/admin/users/' + dId, boss);
  check(dd.invite.invitedBy?.name === 'Aydan', 'the admin sees who invited the player');
  // the export
  const ex = await call('GET', '/api/me/export', D);
  check(ex.friendInvite?.invitedBy?.name === 'Aydan', 'the data export says who invited the player');
  console.log('invite-api: all ok');
} finally {
  srv.kill();
  await sleep(300);
  fs.rmSync(dir, { recursive: true, force: true });
}
