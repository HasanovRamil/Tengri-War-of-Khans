// Phone notifications: which phones get what, the text's language, a phone that lost the app, one nudge per game,
// and the whole way through the running server with a stand-in for Firebase. npx tsx push-test.ts
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import privacy from '../shared/privacy.json';
import { Nudges, Push, PUSH_DEVICES, couponText, deviceFrom, devicesFor, forget, register, say, turnText, type PushAccount } from './push';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
const tok = (n: number) => `device-token-${String(n).padStart(8, '0')}:abc_DEF`;
const dev = (n: number, x: object = {}) => deviceFrom({ token: tok(n), lang: 'az', turn: true, news: true, ...x }, n)!;

check(deviceFrom({ token: 'x' }, 1) === null && deviceFrom({ token: 'a b'.repeat(20) }, 1) === null && deviceFrom(null, 1) === null, 'only a device token is taken');
check(dev(1, { lang: 'xx' }).lang === 'en' && dev(1, { lang: 'tr' }).lang === 'tr' && dev(1, { turn: 1 }).turn === false, 'an unknown language is English; a switch is on only when it says so');
const a: PushAccount = { id: 'a' }, b: PushAccount = { id: 'b' };
register([a, b], a, dev(1));
register([a, b], b, dev(1));
check(!a.push && b.push!.length === 1, 'a phone tells one account only: the one signed in last');
for (let i = 2; i < 10; i++) register([a, b], b, dev(i));
check(b.push!.length === PUSH_DEVICES && b.push!.at(-1)!.token === tok(9), 'the newest phones are kept');
register([a, b], b, dev(9, { turn: false, news: false }));
check(!b.push!.some((d) => d.token === tok(9)), 'both switches off: the phone goes');
check(!forget(b, 'nope') && forget(b, tok(8)), 'a phone is taken off once');
const kid: PushAccount = { id: 'k', minor: true };
register([kid], kid, dev(20));
check(devicesFor(kid, 'turn').length === 1 && devicesFor(kid, 'news').length === 0, 'no news to an under-18 account');
check(devicesFor({ ...kid, banned: true }, 'turn').length === 0, 'nothing to a blocked account');
check(turnText(7)('az').body.includes('7') && turnText(7)('en').body === 'Your turn: round 7 is waiting for you' && couponText(1000)('tr').body.includes('1000 Kut'), 'the text is in the phone\'s language');
check(say('de', 'Bilinməyən {n}', { n: 1 }) === 'Bilinməyən 1', 'an untranslated text stays as it is');
const nd = new Nudges();
check(nd.first('u', 'g') && !nd.first('u', 'g') && nd.first('u', 'g2'), 'one nudge per game');
nd.seen('u');
check(nd.first('u', 'g'), 'again after the player was in the app');

// a stand-in for Firebase
type Msg = { token: string; notification: { title: string; body: string }; data: Record<string, string>; android: { priority: string; notification: { channel_id: string; tag: string } } };
const got: Msg[] = [];
const dead = new Set<string>();
const fcm = http.createServer((req, res) => {
  let s = '';
  req.on('data', (c) => (s += c));
  req.on('end', () => {
    const m = JSON.parse(s).message as Msg;
    if (req.url !== '/v1/projects/tengri-war-of-khans/messages:send' || req.headers.authorization !== 'Bearer test') { res.writeHead(400); return void res.end('{}'); }
    if (dead.has(m.token)) { res.writeHead(404); return void res.end(JSON.stringify({ error: { message: 'gone', details: [{ errorCode: 'UNREGISTERED' }] } })); }
    got.push(m);
    res.end('{"name":"x"}');
  });
});
await new Promise<void>((r) => fcm.listen(0, '127.0.0.1', r));
const FCM = `http://127.0.0.1:${(fcm.address() as { port: number }).port}`;

let dropped = 0;
const push = new Push({ project: 'tengri-war-of-khans', accessToken: async () => 'test', base: FCM, onDropped: () => dropped++ });
const c: PushAccount = { id: 'c' };
register([c], c, dev(30, { lang: 'en' }));
register([c], c, dev(31, { lang: 'tr', news: false }));
dead.add(tok(30));
check((await push.send(c, 'turn', turnText(3), { game: 'G' }, 'turn-G')) === 1 && dropped === 1 && c.push!.length === 1, 'a phone without the app is dropped, the other is told');
check(got[0].notification.body.startsWith('Sıra sende') && got[0].data.game === 'G' && got[0].data.kind === 'turn' && got[0].android.notification.channel_id === 'tengri_turn' && got[0].android.priority === 'HIGH', 'the message as the app needs it');
check((await new Push({ project: '', accessToken: async () => { throw new Error('asked'); } }).send(c, 'turn', turnText(1))) === 0, 'not set up: nothing is sent');

// the running server
const PORT = 3987;
const base = `http://127.0.0.1:${PORT}`;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-push-'));
const srv = spawn(process.execPath, ['--import', 'tsx', 'index.ts'], {
  env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', ADMIN_EMAILS: 'boss@example.com', FCM_TEST_BASE: FCM },
  stdio: 'inherit',
});
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const until = async (f: () => boolean) => { for (let i = 0; i < 60 && !f(); i++) await sleep(100); return f(); };
async function raw(method: string, p: string, token?: string, body?: unknown) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const text = await r.text();
  let json: any = text;
  try { json = JSON.parse(text); } catch { /* html */ }
  return { status: r.status, json };
}
async function call(method: string, p: string, token?: string, body?: unknown) {
  const r = await raw(method, p, token, body);
  if (r.status < 200 || r.status >= 300) throw new Error(`${method} ${p}: ${JSON.stringify(r.json)}`);
  return r.json;
}
async function signUp(username: string, email: string, birthYear = 1990): Promise<string> {
  const s = await call('POST', '/api/auth/register', undefined, { username, email, password: 'parol-12345', consentVersion: privacy.version, birthYear, birthMonth: 1, parentConsent: true });
  return (await call('POST', '/api/auth/register/verify', undefined, { email, code: s.devCode })).token;
}
try {
  for (let i = 0; i < 80; i++) { try { await fetch(base + '/api/health'); break; } catch { await sleep(250); } }
  const boss = await signUp('Boss', 'boss@example.com');
  const one = await signUp('Bir', 'bir@example.com');
  const two = await signUp('Iki', 'iki@example.com');
  check((await raw('POST', '/api/push/device', undefined, { token: tok(50) })).status === 401, 'a phone needs an account');
  check((await raw('POST', '/api/push/device', one, { token: '?' })).status === 400, 'a bad token is refused');
  await call('POST', '/api/push/device', one, { token: tok(50), lang: 'en', turn: true, news: true });
  await call('POST', '/api/push/device', two, { token: tok(51), lang: 'tr', turn: true, news: false });
  check((await call('GET', '/api/me/export', one)).notificationPhones.length === 1, '«my data» lists the phone');
  got.length = 0;
  check((await raw('POST', '/api/admin/push', one, { title: 'a', body: 'b' })).status === 403, 'only an admin tells everyone');
  const dry = await call('POST', '/api/admin/push', boss, { dry: true });
  check(dry.on && dry.players === 1 && dry.phones === 1 && got.length === 0, 'the count sends nothing');
  check((await raw('POST', '/api/admin/push', boss, { title: 'x' })).status === 400, 'a notification needs words');
  const all = await call('POST', '/api/admin/push', boss, { title: 'Salam', body: 'Yeni kupon' });
  check(all.sent === 1 && got.length === 1 && got[0].token === tok(50) && got[0].notification.body === 'Yeni kupon', 'it reaches the phones that take news, no others');
  got.length = 0;
  await call('POST', '/api/admin/promos', boss, { code: 'PUSHTEST', qut: 70 });
  await call('POST', '/api/admin/promos/remind', boss, {});
  check(await until(() => got.length === 1) && got[0].token === tok(50) && got[0].notification.body.includes('70 Qut'), 'the coupon letter also tells the phone');

  // an online game: both apps are closed (no socket), the start tells them, the next round does not repeat it
  got.length = 0;
  await call('POST', '/api/store/purchase', one, { productId: 'king_ottoman_1', purchaseToken: 'tok-1' });
  await call('POST', '/api/store/purchase', two, { productId: 'king_rome_1', purchaseToken: 'tok-2' });
  const g = await call('POST', '/api/games', one, { civId: 'ottoman', ruler: 0, sizeId: 'small', aiCount: 0, maxHumans: 2, turnSeconds: 0 });
  const id = g.id;
  await call('POST', '/api/games/join', two, { code: g.code, civId: 'rome', ruler: 0 });
  await raw('POST', `/api/games/${id}/ready`, two, { ready: true });
  await call('POST', `/api/games/${id}/start`, one, {});
  check(await until(() => got.length === 2) && got.every((m) => m.data.kind === 'turn' && m.data.game === id), 'a game started: the players whose app is closed are told');
  await call('POST', `/api/games/${id}/orders`, one, { orders: [], round: 1 });
  await call('POST', `/api/games/${id}/orders`, two, { orders: [], round: 1 });
  await sleep(1500);
  check(got.length === 2, 'not told again before they open the app');
  await call('POST', '/api/push/forget', one, { token: tok(50) });
  check((await call('GET', '/api/me/export', one)).notificationPhones.length === 0, 'sign-out takes the phone off');
  console.log('PUSH_OK');
} finally {
  srv.kill('SIGTERM');
  fcm.close();
}
