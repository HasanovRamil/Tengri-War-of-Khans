// Yük testi: neçə nəfər eyni anda oynaya bilər. Serverin LOKAL nüsxəsini özü açır, saxta hesablar və oyunlar yaradır,
// hər saxta oyunçu real tətbiq kimi davranır: WebSocket, state, qaralama əmrlər, 15 saniyəlik yoxlama, "Göndər".
// Canlı serverə heç vaxt qoşulmur.
//   LOGIN=1 əlavə edilsə: bütün oyunçular eyni anda şifrə ilə daxil olur (reklamdan sonra axın kimi)
//   cd server && npx tsx load-test.ts [oyunçu=1000] [saniyə=90] [oyunda insan=4] [bot=2] [xəritə=medium] [düşünmə san=40]
import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { performance, monitorEventLoopDelay } from 'node:perf_hooks';
import { WebSocket } from 'ws';
import { planAI } from '../src/game/ai';
import { CIV_LIST } from '../src/game/civs';
import { MAP_SIZES, newGame } from '../src/game/mapgen';
import { resolveRound } from '../src/game/turn';
import type { CivId, GameState, Order } from '../src/game/types';

const [N, SECS, HUMANS, BOTS] = [1000, 90, 4, 2].map((d, i) => Number(process.argv[i + 2] ?? d));
const SIZE = process.argv[6] ?? 'medium';
const THINK = Number(process.argv[7] ?? 40) * 1000;
const PORT = 3997;
const START_ROUND = 20; // ortada olan oyun: şəhər və əsgər çoxdur, tur ağırdır
const nGames = Math.ceil(N / HUMANS);
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-load-'));
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

// ---- hazırlıq: 6 fərqli oyun 20-ci tura qədər oynanır, sonra surətləri çıxarılır
fs.mkdirSync(path.join(dir, 'games'));
const size = MAP_SIZES.find((m) => m.id === SIZE)!;
const samples: GameState[] = [];
for (let k = 0; samples.length < 6; k++) {
  const civs = CIV_LIST.slice(k * 3, k * 3 + HUMANS + BOTS).map((c) => c.id as CivId);
  let s = newGame({ seed: 100 + k, size: size.size, maxRounds: 999, players: civs.map((civId) => ({ civId, isAI: true })) } as never);
  while (s.round < START_ROUND && !s.over) s = resolveRound(s, Object.fromEntries(s.players.filter((p) => p.alive).map((p) => [p.id, planAI(s, p.id)])) as Record<string, Order[]>);
  if (s.over || s.players.slice(0, HUMANS).some((p) => !p.alive)) continue;
  s.players.forEach((p, i) => { p.isAI = i >= HUMANS; });
  samples.push(s);
}
const now = Date.now();
const passHash = `scrypt$loadsalt$${crypto.scryptSync('load1234', 'loadsalt', 32).toString('base64url')}`;
const users = Array.from({ length: nGames * HUMANS }, (_, i) => ({ id: `u${i}`, name: `Load${i}`, username: `Load${i}`, email: `load${i}@example.com`, token: `load-token-${i}`, createdAt: now, premium: true, passHash }));
fs.writeFileSync(path.join(dir, 'users.json'), JSON.stringify(users));
for (let g = 0; g < nGames; g++) {
  const state = samples[g % samples.length];
  const seats = Array.from({ length: HUMANS }, (_, i) => ({ userId: `u${g * HUMANS + i}`, name: `Load${g * HUMANS + i}`, civId: state.players[i].civId, ruler: 0 }));
  fs.writeFileSync(path.join(dir, 'games', `g${g}.json`), JSON.stringify({ id: `g${g}`, code: String(100000 + g), hostId: seats[0].userId, status: 'playing', createdAt: now, startedAt: now, rev: 1, settings: { sizeId: SIZE, aiCount: BOTS, maxHumans: HUMANS, turnSeconds: 0, winMode: 'score', scoreLimit: 999999, visibility: 'public' }, seats, state, orders: {}, drafts: {} }));
}

// ---- server (Linux-da ayrıca nüvədə, saxta oyunçular onu yavaşıtmasın)
const pin = process.platform === 'linux' && os.cpus().length > 1;
const node = [process.execPath, ...(process.env.SERVER_NODE_ARGS ?? '').split(' ').filter(Boolean), '--import', 'tsx', 'index.ts'];
const cmd = pin ? ['taskset', '-c', '0', ...node] : node;
const env = { PATH: process.env.PATH, HOME: process.env.HOME, PORT: String(PORT), DATA_DIR: dir, DEV_SHOW_CODE: '1', BASE_PATH: '' } as NodeJS.ProcessEnv;
const t0 = performance.now();
const srv = spawn(cmd[0], cmd.slice(1), { env, stdio: ['ignore', 'ignore', 'pipe'] });
let errText = '';
srv.stderr.on('data', (d) => { errText += d; });

const agent = new http.Agent({ keepAlive: true, maxSockets: 4000 });
const lat: Record<string, number[]> = {};
let bytes = 0, fails = 0, wsDown = 0, rounds = 0, reqs = 0, measuring = false;
const failWhy: Record<string, number> = {};
const oops = (why: string) => { if (!measuring) return; fails++; failWhy[why] = (failWhy[why] ?? 0) + 1; };
function call(kind: string, method: string, url: string, token?: string, body?: unknown): Promise<any> {
  return new Promise((done) => {
    const t = performance.now();
    const data = body ? JSON.stringify(body) : undefined;
    const r = http.request({ host: '127.0.0.1', port: PORT, path: url, method, agent, timeout: 30_000, headers: { 'accept-encoding': 'gzip', ...(token ? { authorization: `Bearer ${token}` } : {}), ...(data ? { 'content-type': 'application/json', 'content-length': Buffer.byteLength(data) } : {}) } }, (res) => {
      const parts: Buffer[] = [];
      res.on('data', (c) => parts.push(c));
      res.on('end', () => {
        const raw = Buffer.concat(parts);
        if (measuring) { (lat[kind] ??= []).push(performance.now() - t); bytes += raw.length; reqs++; }
        // 409 = tur bu arada bitib: oyunda normal haldır
        if (res.statusCode !== 200 && res.statusCode !== 409) oops(`${kind} HTTP ${res.statusCode}`);
        try { done(res.statusCode === 200 ? JSON.parse((res.headers['content-encoding'] === 'gzip' ? zlib.gunzipSync(raw) : raw).toString()) : undefined); } catch { oops(`${kind} JSON`); done(undefined); }
      });
    });
    r.on('timeout', () => r.destroy(new Error('timeout 30s')));
    r.on('error', (e) => { oops(`${kind} ${e.message}`); done(undefined); });
    r.end(data);
  });
}

for (let ok = false; !ok;) {
  await sleep(100);
  if (srv.exitCode !== null) throw new Error('server açılmadı: ' + errText);
  ok = !!(await call('health', 'GET', '/api/health'));
}
const boot = performance.now() - t0;

let stop = false;
async function player(i: number) {
  const token = users[i].token, game = `g${Math.floor(i / HUMANS)}`, first = i % HUMANS === 0;
  await sleep(Math.random() * 15_000); // hamı eyni millisaniyədə girmir
  let round = 0, rev = -1, busy = false, again = false, turn = 0;
  const look = async (kind: string) => {
    if (busy) { again = true; return; }
    busy = true;
    const s = await call(kind, 'GET', `/api/games/${game}/state?since=${round}&rev=${rev}`, token);
    busy = false;
    if (again && !stop) { again = false; void look('state'); }
    if (!s || s.unchanged) return;
    rev = s.rev;
    if (s.view.round === round || s.status !== 'playing') return;
    if (first && round && measuring) rounds++;
    round = s.view.round;
    void play(s.view, s.me, ++turn);
  };
  const play = async (view: GameState, me: string, mine: number) => {
    const r = view.round;
    let orders: Order[] = [];
    try { orders = planAI(view, me); } catch { /* duman içində plan alınmadı: boş tur */ }
    const think = THINK * (0.5 + Math.random());
    for (let d = 1; d <= 4; d++) { // oyunçu əmr verdikcə tətbiq qaralama saxlayır
      await sleep(think / 5);
      if (stop || mine !== turn) return;
      await call('qaralama', 'POST', `/api/games/${game}/orders/draft`, token, { round: r, orders: orders.slice(0, Math.ceil((orders.length * d) / 4)) });
    }
    await sleep(think / 5);
    if (stop || mine !== turn) return;
    await call('göndər', 'POST', `/api/games/${game}/orders`, token, { round: r, orders });
  };
  await call('giriş', 'GET', '/api/me', token);
  await call('otaqlar', 'GET', '/api/rooms', token);
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws?token=${token}`);
  ws.on('message', (m) => { if (!stop && JSON.parse(m.toString()).type === 'game') void look('state'); });
  ws.on('error', () => undefined);
  ws.on('close', () => { if (!stop) wsDown++; });
  await look('state');
  while (!stop) { await sleep(15_000); if (!stop) await look('yoxlama'); }
  ws.terminate();
}
const cpu = () => { // yalnız Linux
  try {
    const f = fs.readFileSync(`/proc/${srv.pid}/stat`, 'utf8').split(') ')[1].split(' ');
    return { cpu: (Number(f[11]) + Number(f[12])) / 100, rss: Number(fs.readFileSync(`/proc/${srv.pid}/status`, 'utf8').match(/VmRSS:\s+(\d+)/)![1]) / 1024 };
  } catch { return { cpu: NaN, rss: NaN }; }
};
if (process.env.LOGIN) {
  measuring = true;
  const t = performance.now();
  const beat = setInterval(() => void call('health', 'GET', '/api/health'), 200);
  await Promise.all(users.map((u) => call('şifrə', 'POST', '/api/auth/login', undefined, { login: u.username, password: 'load1234' })));
  clearInterval(beat);
  const a = lat['şifrə'].sort((x, y) => x - y), h = (lat.health ?? [0]).sort((x, y) => x - y);
  console.log(`== ${users.length} nəfər eyni anda şifrə ilə girir: hamısı ${((performance.now() - t) / 1000).toFixed(1)} san, orta gözləmə ${(a[a.length >> 1] / 1000).toFixed(1)} san, xəta ${fails}, bu vaxt başqa sorğu ən çox ${(h[h.length - 1] / 1000).toFixed(1)} san gözlədi`, failWhy);
  srv.kill('SIGKILL');
  fs.rmSync(dir, { recursive: true, force: true });
  process.exit(0);
}
for (let i = 0; i < users.length; i++) void player(i);
await sleep(25_000); // qızışma
const lag = monitorEventLoopDelay(); lag.enable();
measuring = true;
const c0 = cpu(), m0 = performance.now();
const probe = setInterval(() => void call('health', 'GET', '/api/health'), 200); // serverin "donması" burada görünür
let peak = 0;
const mem = setInterval(() => { peak = Math.max(peak, cpu().rss || 0); }, 1000);
await sleep(SECS * 1000);
const c1 = cpu(), wall = (performance.now() - m0) / 1000;
measuring = false; stop = true; clearInterval(probe); clearInterval(mem);
const q = (a: number[], p: number) => a.length ? Math.round(a[Math.min(a.length - 1, Math.floor(a.length * p))]) : 0;
console.log(`\n== ${users.length} oyunçu, ${nGames} oyun (${HUMANS} insan + ${BOTS} bot, ${SIZE}), ${SECS} san, düşünmə ~${THINK / 1000} san`);
console.log(`server açılışı ${(boot / 1000).toFixed(1)} san | CPU ${(((c1.cpu - c0.cpu) / wall) * 100).toFixed(0)}% (1 nüvə = 100%) | yaddaş ən çox ${Math.round(peak)} MB | sorğu ${(reqs / wall).toFixed(0)}/san | trafik ${((bytes * 8) / wall / 1e6).toFixed(1)} Mbit/s (gzip) | tur ${(rounds / wall).toFixed(2)}/san | xəta ${fails} | qopan WS ${wsDown} | test tərəfin gecikməsi p99 ${Math.round(lag.percentile(99) / 1e6)} ms`);
for (const [k, a] of Object.entries(lat)) { a.sort((x, y) => x - y); console.log(`  ${k.padEnd(9)} n=${String(a.length).padStart(6)}  p50 ${q(a, 0.5)}  p95 ${q(a, 0.95)}  p99 ${q(a, 0.99)}  max ${q(a, 1)} ms`); }
if (fails) console.log('  xətalar:', failWhy);
if (errText) console.log('  server stderr:', errText.slice(0, 600));
srv.kill(process.env.SERVER_NODE_ARGS ? 'SIGTERM' : 'SIGKILL');
if (process.env.SERVER_NODE_ARGS) await new Promise((r) => srv.on('exit', r)); // profil faylı yazılsın
fs.rmSync(dir, { recursive: true, force: true });
process.exit(0);
