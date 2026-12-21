/**
 * Tengri: War of Khans — online server.
 *
 * - REST API for accounts, lobbies and orders, WebSocket for "something changed" pings
 * - the game engine from ../src/game runs here: the server is the only one who
 *   resolves turns, and every player only receives what their fog of war allows
 * - games and users are kept in memory and saved as JSON files in DATA_DIR
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import express, { type NextFunction, type Request, type Response } from 'express';
import compression from 'compression';
import nodemailer from 'nodemailer';
import geoip from 'geoip-country';
import { WebSocket, WebSocketServer } from 'ws';
import { checkEmail, ipLimiter, type EmailVerdict } from './email-check';
import privacy from '../shared/privacy.json';

import { planAI } from '../src/game/ai';
import { CIV_LIST, CIVS } from '../src/game/civs';
import { DIFFICULTIES, MAP_SIZES, MAP_TYPES, SCORE_LIMITS, WIN_MODES, distinctColors, newGame } from '../src/game/mapgen';
import { score } from '../src/game/rules';
import { RULERS, validRuler } from '../src/game/rulers';
import { FREE_LEVEL1, RENAMED_CIVS, SALE_HOLD, bestOwnedRuler, buyBlocker, grant, revokeGifts, revokePurchase, type Entitlements, type Sources, itchExternalId, itchMarketOf, itchPaidEnough, listPrice, ownsLevel, parseItchExternalId, parseItchQut, parseProduct } from '../src/game/store';
import { Economy, type TxOptions } from './economy';
import { Analytics, sha256, type CatalogPrice } from './analytics';
import { mountAdminAnalytics, limiter, type AccountRow } from './admin-analytics';
import { admobConfig, fetchAdmobReport, fetchPlayOrder } from './revenue-sources';
import { QUT, ADMIN_GIFT_MAX_QUT, creditAdminGift, creditPromo, normPromo, addGame, buyRotation, buyRuler, claimLevel, claimMission, claimStarter, claimStreak, claimVideo, collectionState, completeCollection, creditOnline, creditPack, creditVideo, openChest, openWeekly, parseQutPack, payLeaderboard, refundPack, restoreStreak, rotationOf, rulerPrice, snapshot as walletSnapshot, standings, weekEnds, weekNumber, type OnlineResult, type Wallet } from '../src/game/wallet';
import { COLLECTIONS, ROSTER, RULER_BY_ID, ownsRuler, onSale, playable } from '../src/game/roster';
import { sendMail, mailOut, readMail, claimMail, claimAllMail, deleteMail, MAIL_MAX_QUT, type Mail } from './mail';
import { bakuDay, checkNew as checkComplaint, digestDue, digestEmail, forgetUser as forgetInComplaints, playerView as complaintsOf, prune as pruneComplaints, replyEmail, REPLY_MAX_CHARS, type Complaint, type ComplaintReply, type DigestState } from './complaints';
import { relation, removeOffer, refundOffer } from '../src/game/diplomacy';
import { ensureTurnOrder, isBot, turnOrder } from '../src/game/order';
import { refloatShips, resolveRound, type Frame } from '../src/game/turn';
import type { CivId, Difficulty, DiplomacyMode, GameState, MapType, Order, WinMode } from '../src/game/types';
import { compactFrames, remember, viewFor, type FogMemory } from '../src/game/view';
import {
  MAX_RECORD_BYTES,
  checkRecord,
  creditGame,
  creditPartial,
  ensureAch,
  onlineSummary,
  onlineTrack,
  offlineSummary,
  profileStats,
  recordKey,
  replayRecord,
  setProfile,
  snapshot,
  type AccountAch,
  type OfflineRecord,
  type OnlineAch,
} from './achievements';

// Load server/.env when running without Docker (Docker passes it via env_file).
// Values already set in the environment win.
for (const file of [path.join(process.cwd(), '.env'), path.join(process.cwd(), 'server', '.env')]) {
  if (!fs.existsSync(file)) continue;
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (m && !line.trim().startsWith('#') && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
  break;
}

const PORT = Number(process.env.PORT ?? 1313);
const DATA_DIR = process.env.DATA_DIR ?? path.join(process.cwd(), 'data');
fs.mkdirSync(path.join(DATA_DIR, 'games'), { recursive: true });

// The economy's record (Qut wallets, rulers, ledger): server/economy.ts. users.json keeps a copy.
const ECONOMY = new Economy(path.join(DATA_DIR, 'economy.sqlite'));
// Admin analytics (server/analytics.ts): installations, sessions, purchase records, ad revenue, the audit log. The
// same SQLite file; its tables come from numbered migrations. Report days follow REPORT_UTC_OFFSET_MIN (Baku: 240).
const envNum = (k: string, d: number) => { const v = Number(process.env[k]); return process.env[k] !== undefined && process.env[k] !== '' && Number.isFinite(v) ? v : d; };
const ANALYTICS = new Analytics(ECONOMY.db, {
  utcOffsetMin: envNum('REPORT_UTC_OFFSET_MIN', 240),
  playFeeRate: envNum('PLAY_FEE_RATE', 0.15),
  itchFeeRate: envNum('ITCH_FEE_RATE', 0.10),
  eventRetentionDays: envNum('ANALYTICS_EVENT_RETENTION_DAYS', 395),
});

// ---------- e-mail (verification codes) ----------
// Gmail SMTP: port 587 uses STARTTLS; port 465 uses implicit TLS.

const SMTP_HOST = process.env.SMTP_HOST ?? 'smtp.gmail.com';
const SMTP_PORT = Number(process.env.SMTP_PORT ?? 587);
const SMTP_SECURE = process.env.SMTP_SECURE === 'true' || SMTP_PORT === 465;
const SMTP_USER = process.env.SMTP_USER ?? '';
const SMTP_PASS = process.env.SMTP_PASS ?? '';
const MAIL_FROM = process.env.MAIL_FROM ?? SMTP_USER;
const EMAIL_AUTH = !!(SMTP_HOST && SMTP_PORT > 0 && SMTP_USER && SMTP_PASS && MAIL_FROM);
const mailer = EMAIL_AUTH ? nodemailer.createTransport({
  host: SMTP_HOST,
  port: SMTP_PORT,
  secure: SMTP_SECURE,
  auth: { user: SMTP_USER, pass: SMTP_PASS },
  connectionTimeout: 10_000,
  greetingTimeout: 10_000,
  socketTimeout: 15_000,
}) : null;
/** Only for local tests: return the code in the API response instead of mailing it */
const DEV_SHOW_CODE = process.env.DEV_SHOW_CODE === '1';

interface PendingCode {
  hash: string;
  expires: number;
  sentAt: number;
  tries: number;
}
const codes = new Map<string, PendingCode>(); // email -> code
const hashCode = (email: string, code: string) => crypto.createHash('sha256').update(`${email}:${code}`).digest('hex');
const normEmail = (e: unknown) => String(e ?? '').trim().toLowerCase();
const validEmail = (e: string) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e) && e.length <= 120;

// ---------- data ----------

interface User {
  id: string;
  name: string;
  token: string;
  createdAt: number;
  email?: string;
  /** login name, unique (case-insensitive); shown in games as `name` */
  username?: string;
  /** scrypt$salt$hash */
  passHash?: string;
  lastSeen?: number;
  /** blocked by an admin: cannot log in or play */
  banned?: boolean;
  /** friends (user ids) */
  friends?: string[];
  /** friend requests waiting for this user's answer (from user ids) */
  friendIn?: string[];
  /** requests this user sent and nobody answered yet */
  friendOut?: string[];
  /** invitations to online games waiting in the lobby */
  invites?: { gameId: string; from: string; at: number }[];
  /** bought or gifted ruler levels, "civId:level" (src/game/store.ts) */
  owned?: string[];
  /** premium account (set by an admin): every ruler is open */
  premium?: boolean;
  /** false for accounts made after the starter chest came: no free 1st rulers (missing = older account, keeps them) */
  freeLevel1?: boolean;
  /** Google Play purchases (token → product); verified = checked with Google */
  purchases?: { productId: string; token: string; at: number; verified: boolean; store?: 'play' | 'itch'; revoked?: number; orderId?: string; market?: 'world' | 'az' | 'high' }[];
  /** last Play Integrity verdict for this account's app (anti-tamper; see /api/integrity) */
  integrity?: { at: number; app?: string; device?: string[]; licensing?: string };
  /** gifts from an admin */
  gifts?: { civId: string; levels: number[]; at: number; by: string }[];
  /** admin gifts taken back in a reset (the record of what was given and when it was taken) */
  giftsRevoked?: { civId: string; levels: number[]; at: number; by: string; revokedAt: number }[];
  /** usage: logins, app opens, seconds in the app, offline games started */
  usage?: { logins?: number; sessions?: number; seconds?: number; offlineGames?: number; lastSession?: number };
  /** achievements: progress, unlocks, credited games, chosen cosmetics (server/achievements.ts) */
  ach?: AccountAch;
  /** when the player accepted the privacy rules (shared/privacy.json) and which version; missing = never */
  consentAt?: number;
  consentVersion?: number;
  /** the age check (shared/privacy.json ageByCountry / adultAge): when it was answered and whether the player was under 18
   *  then. The birth date itself is never kept. A minor ticked that a parent or guardian agreed (parentConsentAt). */
  ageCheckedAt?: number;
  minor?: boolean;
  parentConsentAt?: number;
  /** the minimum age that applied at the check (the player's country, shared/privacy.json ageByCountry) */
  minAgeApplied?: number;
  /** Qut: balance, levels, the login calendar, missions (src/game/wallet.ts) */
  wallet?: Wallet;
  /** the mailbox: rewards to take and notes from the game (server/mail.ts) */
  mail?: Mail[];
}

interface Seat {
  userId: string;
  name: string;
  civId: CivId;
  /** which of the civ's three rulers this player picked (missing = the civ's default) */
  ruler?: number;
  /** the roster ruler this player leads with (the 10+1 army); missing = an old ruler level */
  rulerId?: string;
  /** team mode: the team this player joined in the lobby (missing = let the game place them) */
  team?: number;
  /** rounds in a row this player sent no orders (reset when they send some) */
  missed?: number;
  /** when their last connection closed (missing = connected, or not known since a restart) */
  awaySince?: number;
  /** waiting room: this player pressed "Hazıram" */
  ready?: boolean;
  /** rounds this person sent orders for themselves (online Qut needs most of the game played in person) */
  ownRounds?: number;
  /** when this person surrendered, and in which round (a surrender after 15 minutes counts as a loss) */
  surrenderedAt?: number;
  surrenderRound?: number;
}

interface Game {
  id: string;
  code: string;
  hostId: string;
  status: 'lobby' | 'playing' | 'over';
  createdAt: number;
  /** Incremented whenever persisted game data changes; used by lightweight state polling. */
  rev?: number;
  /** Last API activity, used to evict cold games from RAM. */
  lastActivity?: number;
  /** When the game ended; retain its in-memory replay for a short grace period. */
  endedAt?: number;
  settings: {
    sizeId: string;
    aiCount: number;
    maxHumans: number;
    turnSeconds: number;
    mapType?: MapType;
    winMode?: WinMode;
    scoreLimit?: number;
    difficulty?: Difficulty;
    /** team mode: players per alliance (2-4); missing = everyone for themselves */
    teamSize?: number;
    /** Sadə (missing) / İttifaq / İttifaqsız — see DiplomacyMode */
    diplomacyMode?: DiplomacyMode;
    /** public = listed in the open lobby for anyone to join; private (or missing, older games) = join by code only,
     *  or, with a room password (Game.passHash), listed with a lock: the password or the code lets a player in */
    visibility?: 'public' | 'private';
    /** true = several players may sit with the same state (and the same ruler); missing = each state once */
    sameCivs?: boolean;
    /** the room's name in the games list (3-24 letters, digits, spaces and - _ . ' ! ? #); missing = the host's name */
    name?: string;
  };
  /** a hidden room's password (scrypt, like account passwords); never sent to anyone */
  passHash?: string;
  seats: Seat[];
  state?: GameState;
  /** orders submitted for the current round, by player id */
  orders: Record<string, Order[]>;
  drafts?: Record<string, Order[]>;
  deadline?: number;
  /** frames of the last resolved round, for replays */
  lastFrames?: Frame[];
  lastRound?: number;
  /** per player: what they last saw of places now out of sight */
  memory?: Record<string, FogMemory>;
  /** the same, as it was before the last round (for the replay's first frame) */
  memoryBefore?: Record<string, FogMemory>;
  /** achievements: what every player did, counted round by round (server/achievements.ts) */
  ach?: OnlineAch;
  /** waiting room: the last quick messages. No free text: only the index of a preset phrase or an emoji */
  talk?: LobbyTalk[];
  /** when the game left the lobby */
  startedAt?: number;
}

/** One quick message in a waiting room: a preset phrase (p) or an emoji (e), by index into the client's lists */
interface LobbyTalk {
  userId: string;
  name: string;
  kind: 'p' | 'e';
  i: number;
  at: number;
}
/** How many preset phrases and emoji the clients offer (godot/scripts/lobby.gd PHRASES / EMOJI) */
const LOBBY_PHRASES = 5;
const LOBBY_EMOJI = 8;
const LOBBY_TALK_KEEP = 20;
/** one quick message per player at most this often */
const LOBBY_TALK_GAP_MS = 1500;

/** Update every player's fog memory with what they see now */
function rememberAll(g: Game) {
  const s = g.state!;
  g.memory ??= {};
  for (const p of s.players) remember(s, p.id, (g.memory[p.id] ??= { tiles: {}, cities: {} }));
}

const users = new Map<string, User>();
const byToken = new Map<string, User>();
const games = new Map<string, Game>();
const byEmail = new Map<string, User>();
const byUsername = new Map<string, User>(); // lower-case username -> user

const USERS_FILE = path.join(DATA_DIR, 'users.json');

/** Seats and players of a state that was merged into another sit with that one (Massagetae → Saka) */
function renameOldCivs(g: Game) {
  const fix = (o: { civId: string }) => { const to = RENAMED_CIVS[o.civId]; if (to) o.civId = to as CivId; };
  g.seats.forEach(fix);
  g.state?.players.forEach(fix);
}

/** Ruler levels bought for a merged state belong to the state it joined */
function renameOwned(u: User) {
  if (!u.owned) return;
  const owned = u.owned.map((x) => { const [c, l] = x.split(':'); return RENAMED_CIVS[c] ? `${RENAMED_CIVS[c]}:${l}` : x; });
  u.owned = [...new Set(owned)];
}

// ---------- game index ----------
// A small record of every game on disk (who sits where, status, result), kept in RAM and in games-index.json.
// Lists, the profile and the admin panel read this instead of parsing every game file on each request.
interface GameMeta {
  id: string;
  code: string;
  hostId: string;
  status: Game['status'];
  createdAt: number;
  endedAt?: number;
  settings: Game['settings'];
  seats: Seat[];
  round?: number;
  maxRounds?: number;
  winner?: string | null;
  winners?: string[];
  /** mtime of the game file this record was taken from (missing = not written yet) */
  mtime?: number;
}
const gameIndex = new Map<string, GameMeta>();
const INDEX_FILE = path.join(DATA_DIR, 'games-index.json');
let indexDirty = false;
function indexGame(g: Game, mtime?: number) {
  gameIndex.set(g.id, {
    id: g.id, code: g.code, hostId: g.hostId, status: g.status, createdAt: g.createdAt, endedAt: g.endedAt,
    settings: g.settings, seats: g.seats.map((x) => ({ ...x })),
    round: g.state?.round, maxRounds: g.state?.maxRounds, winner: g.state?.winner, winners: g.state?.winners,
    mtime,
  });
  indexDirty = true;
}
function removeGameFile(id: string) {
  // a save still waiting (saveGame writes after 1 s) would bring the file back
  const t = gameSaveTimers.get(id);
  if (t) clearTimeout(t);
  gameSaveTimers.delete(id);
  pendingGameObjects.delete(id);
  gameIndex.delete(id);
  indexDirty = true;
  try { fs.rmSync(path.join(DATA_DIR, 'games', `${id}.json`), { force: true }); } catch { /* already gone */ }
}
async function saveIndex() {
  if (!indexDirty) return;
  indexDirty = false;
  await atomicWrite(INDEX_FILE, JSON.stringify([...gameIndex.values()]));
}
/** A finished game that is only on disk, as far as lists and the profile need it */
function gameFromMeta(m: GameMeta): Game {
  return {
    id: m.id, code: m.code, hostId: m.hostId, status: m.status, createdAt: m.createdAt, endedAt: m.endedAt,
    settings: m.settings, seats: m.seats, orders: {},
    state: { round: m.round, maxRounds: m.maxRounds, winner: m.winner, winners: m.winners } as unknown as GameState,
  };
}

function load() {
  let backfill = 0;
  let skipped = 0;
  const known = new Map<string, GameMeta>();
  if (fs.existsSync(INDEX_FILE)) {
    try { for (const m of JSON.parse(fs.readFileSync(INDEX_FILE, 'utf8')) as GameMeta[]) known.set(m.id, m); }
    catch (e) { console.error('games-index.json unreadable, rebuilding', e); }
  }
  if (fs.existsSync(USERS_FILE)) {
    for (const u of JSON.parse(fs.readFileSync(USERS_FILE, 'utf8')) as User[]) {
      ECONOMY.attach(u);
      // rulers of a merged state move to the state that took it in (recorded like any other change)
      const moved = { owned: [...(u.owned ?? [])] } as User;
      renameOwned(moved);
      if ((moved.owned ?? []).join() !== (u.owned ?? []).join()) ECONOMY.tx(u, { kind: 'rename' }, (d) => { d.owned = moved.owned ?? []; return {}; });
      users.set(u.id, u);
      byToken.set(u.token, u);
      if (u.email) byEmail.set(u.email, u);
      if (u.username) byUsername.set(u.username.toLowerCase(), u);
    }
  }
  for (const f of fs.readdirSync(path.join(DATA_DIR, 'games'))) {
    if (!f.endsWith('.json')) continue;
    const file = path.join(DATA_DIR, 'games', f);
    const mtime = fs.statSync(file).mtimeMs;
    // a finished game already indexed from this very file: nothing to load (its achievements were credited then)
    const m = known.get(f.slice(0, -5));
    if (m && m.status === 'over' && m.mtime === mtime) { gameIndex.set(m.id, m); skipped++; continue; }
    let g: Game;
    try { g = JSON.parse(fs.readFileSync(file, 'utf8')) as Game; }
    catch (e) { console.error('load game failed', f, e); continue; }
    renameOldCivs(g);
    // older games: rivals with look-alike colours get clearly different ones, stranded ships go back to sea
    if (g.state) {
      distinctColors(g.state.players);
      refloatShips(g.state);
      // games saved before the fair turn order (turnOrder or turnPlan missing): make them once, keeping the current order
      ensureTurnOrder(g.state);
    }
    g.rev ??= 0;
    g.lastActivity ??= g.createdAt;
    if (g.status !== 'over') games.set(g.id, g);
    // finished games from before achievements (or whose credit was not saved yet) count once
    else if (g.state) backfill += creditOnlineGame(g, false);
    indexGame(g, mtime);
  }
  void saveIndex();
  console.log(`loaded ${users.size} users, ${games.size} games, ${gameIndex.size} indexed (${skipped} finished from the index)${backfill ? `, ${backfill} achievement credits from finished games` : ''}`);
  if (backfill) void saveUsers();
}

// All persistence is asynchronous and atomic. Per-file queues prevent an older write
// from finishing after a newer snapshot and replacing it on disk.
const writeQueues = new Map<string, Promise<void>>();
async function atomicWrite(file: string, content: string): Promise<void> {
  const previous = writeQueues.get(file) ?? Promise.resolve();
  const next = previous.catch(() => undefined).then(async () => {
    const temp = `${file}.${process.pid}.tmp`;
    await fs.promises.writeFile(temp, content, 'utf8');
    await fs.promises.rename(temp, file);
  });
  writeQueues.set(file, next);
  try { await next; } finally { if (writeQueues.get(file) === next) writeQueues.delete(file); }
}

// "last seen" changes on every request: keep it in memory, write at most once a minute.
let usersDirty = false;
let usersSaveQueue: Promise<void> = Promise.resolve();
function touch(u: User) {
  u.lastSeen = Date.now();
  usersDirty = true;
}
async function saveUsers(): Promise<void> {
  const snapshot = JSON.stringify([...users.values()]);
  usersDirty = false;
  usersSaveQueue = usersSaveQueue.catch(() => undefined).then(() => atomicWrite(USERS_FILE, snapshot));
  try { await usersSaveQueue; }
  catch (e) {
    usersDirty = true;
    console.error('save users failed', e);
  }
}
async function flushUsers(): Promise<void> {
  if (usersDirty) await saveUsers();
  else await usersSaveQueue;
}
setInterval(() => { if (usersDirty) void saveUsers(); }, 60_000);
setInterval(() => { void saveIndex(); }, 30_000);

const gameSaveTimers = new Map<string, NodeJS.Timeout>();
const gameSaveQueues = new Map<string, Promise<void>>();
const pendingGameObjects = new Map<string, Game>();
async function flushGame(g: Game): Promise<void> {
  const timer = gameSaveTimers.get(g.id);
  if (timer) clearTimeout(timer);
  gameSaveTimers.delete(g.id);
  const file = path.join(DATA_DIR, 'games', `${g.id}.json`);
  const previous = gameSaveQueues.get(g.id) ?? Promise.resolve();
  const next = previous.catch(() => undefined).then(async () => {
    const { lastFrames: _lastFrames, memoryBefore: _memoryBefore, ...persisted } = g;
    await atomicWrite(file, JSON.stringify(persisted));
    indexGame(g, fs.statSync(file).mtimeMs);
  });
  gameSaveQueues.set(g.id, next);
  try { await next; } finally {
    if (gameSaveQueues.get(g.id) === next) gameSaveQueues.delete(g.id);
    if (!gameSaveTimers.has(g.id) && pendingGameObjects.get(g.id) === g) pendingGameObjects.delete(g.id);
  }
}
function saveGame(g: Game, immediate = false): void {
  pendingGameObjects.set(g.id, g);
  g.rev = (g.rev ?? 0) + 1;
  g.lastActivity = Date.now();
  if (g.status === 'over') g.endedAt ??= g.lastActivity;
  indexGame(g);
  const old = gameSaveTimers.get(g.id);
  if (old) clearTimeout(old);
  if (immediate) {
    void flushGame(g).catch((e) => console.error(`save game ${g.id} failed`, e));
  } else {
    gameSaveTimers.set(g.id, setTimeout(() => {
      void flushGame(g).catch((e) => console.error(`save game ${g.id} failed`, e));
    }, 1000));
  }
}
async function flushAllSaves(): Promise<void> {
  for (const timer of gameSaveTimers.values()) clearTimeout(timer);
  const pending = new Map<string, Game>(games);
  for (const [id, g] of pendingGameObjects) pending.set(id, g);
  for (const g of pending.values()) await flushGame(g);
  await saveIndex();
  await flushUsers();
}

const newId = () => crypto.randomBytes(9).toString('base64url');
const newCode = () => {
  let c: string;
  do c = String(crypto.randomInt(100000, 1000000));
  while ([...games.values()].some((g) => g.code === c && g.status === 'lobby'));
  return c;
};

// ---------- pings over WebSocket ----------

const sockets = new Map<string, Set<WebSocket>>(); // userId -> sockets

/** Tell one user that something about friends/invites changed */
function pingUser(userId: string, type = 'friends') {
  const msg = JSON.stringify({ type });
  for (const ws of sockets.get(userId) ?? []) if (ws.readyState === WebSocket.OPEN) ws.send(msg);
}

function ping(g: Game) {
  // Every seat gets the same message: the server's save number (grows with every change), the round and
  // the order it is played in, read from the saved schedule (src/game/order.ts). Clients never make an order.
  const s = g.state;
  const msg = JSON.stringify({ type: 'game', id: g.id, rev: g.rev ?? 0, round: s?.round, order: s && g.status === 'playing' ? turnOrder(s).map((p) => p.id) : undefined });
  for (const s of g.seats) for (const ws of sockets.get(s.userId) ?? []) if (ws.readyState === WebSocket.OPEN) ws.send(msg);
}

/** Tell everyone in the game who the computer plays for now (or who took their empire back) */
function pingBot(g: Game, playerId: string, bot: boolean, by: string, surrender = false) {
  const p = g.state?.players.find((pp) => pp.id === playerId);
  const msg = JSON.stringify({ type: 'bot', id: g.id, playerId, name: p?.name ?? playerId, bot, by, surrender });
  for (const s of g.seats) for (const ws of sockets.get(s.userId) ?? []) if (ws.readyState === WebSocket.OPEN) ws.send(msg);
}

// ---------- game logic ----------

function pidOf(g: Game, userId: string): string | undefined {
  const i = g.seats.findIndex((s) => s.userId === userId);
  return i >= 0 ? `p${i}` : undefined;
}

// ---------- achievements (server/achievements.ts) ----------

/** Tell the app that new achievements were unlocked, and keep them on disk right away */
function achievementsChanged(userIds: string[]) {
  if (!userIds.length) return;
  void saveUsers();
  for (const id of userIds) pingUser(id, 'achievements');
}

/** Credit a finished online game to every person who sat in it (once per game). Returns how many were credited. */
function creditOnlineGame(g: Game, live: boolean): number {
  const s = g.state;
  if (!s) return 0;
  let n = 0;
  const changed: string[] = [];
  g.seats.forEach((seat, i) => {
    const u = users.get(seat.userId);
    if (!u) return;
    const a = ensureAch(u);
    if (a.games.includes(`online:${g.id}`)) return;
    try {
      const sum = onlineSummary(g, s, `p${i}`, s.over && !!s.winner);
      const r = creditGame(a, `online:${g.id}`, sum);
      if (r.credited && live) {
        econTx(u, { kind: 'game', once: [['game-xp', `online:${g.id}:${u.id}`]] }, (w) => ({ xp: addGame(w, sum, Date.now()) }));
        const p = s.players[i];
        const result: OnlineResult = {
          gameId: g.id,
          humans: g.seats.length,
          won: Number(sum.won) > 0,
          surrendered: !!p?.surrendered,
          surrenderMinutes: seat.surrenderedAt ? (seat.surrenderedAt - (g.startedAt ?? g.createdAt)) / 60_000 : 0,
          surrenderRound: seat.surrenderRound ?? s.round,
          rounds: s.round,
          ownRounds: seat.ownRounds ?? 0,
          minutes: (Date.now() - (g.startedAt ?? g.createdAt)) / 60_000,
          opponents: g.seats.filter((o) => o.userId !== u.id).map((o) => o.userId),
        };
        const paid = econTx(u, { kind: 'online', once: [['online', `${g.id}:${u.id}`]] }, (w) => creditOnline(w, result, Date.now()));
        if (paid.ok) pingUser(u.id, 'wallet');
      }
      if (r.credited) n++;
      if (r.fresh.length) changed.push(u.id);
    } catch (e) { console.error(`achievements: credit ${g.id} failed`, e); }
  });
  if (live) {
    if (n) usersDirty = true;
    achievementsChanged(changed);
  }
  return n;
}

/** After every online round: unlock what each person has reached so far in this game */
function creditOnlinePartial(g: Game) {
  const s = g.state;
  if (!s || !g.ach) return;
  const changed: string[] = [];
  g.seats.forEach((seat, i) => {
    const u = users.get(seat.userId);
    if (!u) return;
    try {
      if (creditPartial(ensureAch(u), `online:${g.id}`, onlineSummary(g, s, `p${i}`, false)).length) changed.push(u.id);
    } catch (e) { console.error(`achievements: round ${g.id} failed`, e); }
  });
  achievementsChanged(changed);
}

// Offline games wait here to be replayed, one at a time. Each job is also a file, so a restart loses none.
const ACH_QUEUE_DIR = path.join(DATA_DIR, 'ach-queue');
fs.mkdirSync(ACH_QUEUE_DIR, { recursive: true });
const ACH_QUEUE_MAX = 500;
const ACH_QUEUE_PER_USER = 5;
interface AchJob { userId: string; key: string; pid: string; rec: OfflineRecord; file: string }
const achQueue: AchJob[] = [];
let achBusy = false;

function queueFile(userId: string, key: string) {
  return path.join(ACH_QUEUE_DIR, `${userId.replace(/[^\w-]/g, '_')}_${key.replace(/[^\w-]/g, '_')}.json`);
}

function loadAchQueue() {
  for (const f of fs.readdirSync(ACH_QUEUE_DIR)) {
    if (!f.endsWith('.json')) continue;
    const file = path.join(ACH_QUEUE_DIR, f);
    try {
      const job = JSON.parse(fs.readFileSync(file, 'utf8')) as Omit<AchJob, 'file'>;
      achQueue.push({ ...job, file });
    } catch (e) { console.error('achievements: bad queue file', f, e); fs.rmSync(file, { force: true }); }
  }
  if (achQueue.length) console.log(`achievements: ${achQueue.length} offline games to replay`);
  void runAchQueue();
}

async function runAchQueue() {
  if (achBusy) return;
  achBusy = true;
  try {
    while (achQueue.length) {
      const job = achQueue[0];
      const u = users.get(job.userId);
      if (u) {
        try {
          const r = await replayRecord(job.rec, job.pid);
          const sum = offlineSummary(r, job.pid);
          const res = creditGame(ensureAch(u), job.key, sum);
          if (res.credited) { usersDirty = true; econTx(u, { kind: 'game', once: [['game-xp', `${job.key}:${u.id}`]] }, (w) => ({ xp: addGame(w, sum, Date.now()) })); pingUser(u.id, 'wallet'); }
          achievementsChanged(res.fresh.length ? [u.id] : []);
          if (res.credited && !res.fresh.length) pingUser(u.id, 'achievements');
          if (res.credited) await flushUsers();
        } catch (e) { console.error('achievements: replay failed', job.key, e); }
      }
      achQueue.shift();
      fs.rmSync(job.file, { force: true });
    }
  } finally { achBusy = false; }
}

/** team mode: how many alliances the lobby offers */
function teamCount(g: Game): number {
  const size = g.settings.teamSize ?? 0;
  return size ? Math.max(1, Math.ceil(g.settings.maxHumans / size)) : 0;
}

/** team mode: players who chose no team are dealt out at random to the teams with room */
function dealTeams(g: Game) {
  const size = g.settings.teamSize ?? 0;
  if (!size) return;
  const n = teamCount(g);
  const count = (t: number) => g.seats.filter((x) => x.team === t).length;
  const free = g.seats.filter((x) => x.team === undefined || x.team >= n).sort(() => Math.random() - 0.5);
  for (const seat of free) {
    // the smallest team with room (ties at random)
    const open = Array.from({ length: n }, (_, i) => i).filter((t) => count(t) < size);
    const pick = open.sort((a, b) => count(a) - count(b) || Math.random() - 0.5)[0];
    seat.team = pick ?? 0;
  }
}

function startGame(g: Game) {
  g.startedAt = Date.now();
  const size = MAP_SIZES.find((m) => m.id === g.settings.sizeId) ?? MAP_SIZES[1];
  const taken = new Set(g.seats.map((s) => s.civId));
  const aiCivs = CIV_LIST.filter((c) => !taken.has(c.id))
    .sort(() => Math.random() - 0.5)
    .slice(0, g.settings.aiCount);
  dealTeams(g);
  g.state = newGame({
    size: size.size,
    mapType: g.settings.mapType,
    winMode: g.settings.winMode,
    scoreLimit: g.settings.scoreLimit,
    difficulty: g.settings.difficulty,
    teamMode: !!g.settings.teamSize,
    diplomacyMode: g.settings.diplomacyMode,
    players: [
      ...g.seats.map((s) => ({ civId: s.civId, isAI: false, name: s.name, ruler: s.ruler, rulerId: s.rulerId, team: g.settings.teamSize ? s.team : undefined })),
      ...aiCivs.map((c) => ({ civId: c.id, isAI: true, ruler: Math.floor(Math.random() * 3) })), // the computer leads with any of the 3 rulers
    ],
    // the turn order is drawn here, on the server, so nobody can pick their own number
    pick: (n) => crypto.randomInt(0, n),
  });
  g.status = 'playing';
  g.orders = {};
  g.drafts = {};
  rememberAll(g);
  armDeadline(g);
}

/** Humans who still have to send orders this round */
function waitingFor(g: Game): string[] {
  const s = g.state!;
  return s.players.filter((p) => !isBot(p) && p.alive && !(p.id in g.orders)).map((p) => p.id);
}

/** A player counts as gone after this many silent rounds, or this long without a connection while the round waits for them */
const AWAY_ROUNDS = 3;
const AWAY_MS = 5 * 60_000;

/** People who seem to have left: their seat can be handed to the computer */
function awayPlayers(g: Game): string[] {
  const s = g.state;
  if (!s || g.status !== 'playing') return [];
  const waiting = new Set(waitingFor(g));
  const now = Date.now();
  return g.seats.flatMap((seat, i) => {
    const p = s.players[i];
    if (!p || !p.alive || isBot(p)) return [];
    const silent = (seat.missed ?? 0) >= AWAY_ROUNDS;
    const gone = !!seat.awaySince && now - seat.awaySince >= AWAY_MS && waiting.has(p.id);
    return silent || gone ? [p.id] : [];
  });
}

/** After five minutes without a live connection, automatically let the computer manage the player's empire. */
function autoTakeoverAway(g: Game): void {
  const s = g.state;
  if (!s || g.status !== 'playing') return;
  const now = Date.now();
  let changed = false;
  for (let i = 0; i < g.seats.length; i++) {
    const seat = g.seats[i];
    const p = s.players[i];
    if (!p || !p.alive || isBot(p) || !seat.awaySince) continue;
    if (online(seat.userId) || now - seat.awaySince < AWAY_MS) continue;
    // orders already sent this round are played as sent: a phone that went to sleep while the others
    // were still thinking must not lose them (a "Tut" lost this way, a bot taking towns in your name)
    if (p.id in g.orders) continue;
    p.controlledBy = 'bot';
    delete g.orders[p.id];
    if (g.drafts) delete g.drafts[p.id];
    pingBot(g, p.id, true, 'TENGRI');
    changed = true;
  }
  if (changed) {
    saveGame(g);
    ping(g);
    maybeResolve(g);
  }
}

/** Nobody is really playing any more: every human empire is dead, run by the computer, or silent for several rounds.
 *  Then the bots would only play against each other, so the game is closed. */
function abandoned(g: Game): boolean {
  const s = g.state;
  if (!s || g.status !== 'playing') return false;
  return !g.seats.some((seat, i) => {
    const p = s.players[i];
    return !!p && p.alive && !isBot(p) && (seat.missed ?? 0) < AWAY_ROUNDS;
  });
}

function closeAbandoned(g: Game): boolean {
  if (!abandoned(g)) return false;
  g.status = 'over';
  g.state!.over = true;
  g.deadline = undefined;
  g.orders = {};
  g.drafts = {};
  saveGame(g, true);
  creditOnlineGame(g, true);
  ping(g);
  return true;
}

/** A game nobody started: closed after an hour in the waiting room (LOBBY_MAX_SECONDS overrides it, for tests) */
const LOBBY_MAX_MS = (Number(process.env.LOBBY_MAX_SECONDS) > 0 ? Number(process.env.LOBBY_MAX_SECONDS) : 60 * 60) * 1000;
/** How often waiting rooms are checked, so a room closes at most this much after its hour */
const LOBBY_CHECK_MS = Math.max(1000, Math.min(60_000, Math.floor(LOBBY_MAX_MS / 4)));
/** Why a waiting room that closed by itself is gone, shown to the people who sat in it */
const LOBBY_CLOSED = 'Oyun {m} dəqiqə ərzində başlamadığı üçün bağlandı';
const lobbyMinutes = () => Math.round(LOBBY_MAX_MS / 60_000);
/** Waiting rooms that closed by themselves: id -> when and who sat there (kept a day, in RAM) */
const closedLobbies = new Map<string, { at: number; users: string[] }>();

/** Milliseconds left before a waiting room closes by itself */
const lobbyClosesIn = (g: Game, now = Date.now()) => Math.max(0, g.createdAt + LOBBY_MAX_MS - now);

function dropStaleLobbies() {
  const now = Date.now();
  for (const [id, c] of closedLobbies) if (now - c.at > 24 * 60 * 60_000) closedLobbies.delete(id);
  for (const g of [...games.values()]) {
    if (g.status !== 'lobby' || lobbyClosesIn(g, now) > 0) continue;
    // a change saved a moment ago must not write the room back to disk after it is removed
    const timer = gameSaveTimers.get(g.id);
    if (timer) clearTimeout(timer);
    gameSaveTimers.delete(g.id);
    pendingGameObjects.delete(g.id);
    games.delete(g.id);
    removeGameFile(g.id);
    closedLobbies.set(g.id, { at: now, users: g.seats.map((s) => s.userId) });
    // friends invited to it: the invitation goes away
    for (const u of users.values()) {
      if (!u.invites?.some((iv) => iv.gameId === g.id)) continue;
      u.invites = u.invites.filter((iv) => iv.gameId !== g.id);
      usersDirty = true;
      pingUser(u.id);
    }
    ping(g);
    console.log(`lobby ${g.id} (${g.code}) closed: not started in ${lobbyMinutes()} min`);
  }
}

function armDeadline(g: Game) {
  g.deadline = g.settings.turnSeconds > 0 ? Date.now() + g.settings.turnSeconds * 1000 : undefined;
}

function resolve(g: Game) {
  if (g.drafts) {
    for (const [dpid, dord] of Object.entries(g.drafts)) {
      if (!(dpid in g.orders) && Array.isArray(dord) && dord.length > 0) {
        g.orders[dpid] = dord;
      }
    }
  }
  const s = g.state!;
  const all: Record<string, Order[]> = {};
  for (const p of s.players) {
    if (!p.alive) continue;
    all[p.id] = isBot(p) ? planAI(s, p.id) : (g.orders[p.id] ?? []);
  }
  // count silent rounds: after a few the others may hand the seat to the computer
  g.seats.forEach((seat, i) => {
    const p = s.players[i];
    if (!p || !p.alive || isBot(p)) return;
    seat.missed = p.id in g.orders ? 0 : (seat.missed ?? 0) + 1;
    if (p.id in g.orders) seat.ownRounds = (seat.ownRounds ?? 0) + 1;
  });
  const frames: Frame[] = [{ state: s, events: 0 }];
  g.memoryBefore = JSON.parse(JSON.stringify(g.memory ?? {}));
  g.state = resolveRound(s, all, frames);
  g.lastFrames = frames;
  try { onlineTrack(g, s, g.state); } catch (e) { console.error(`achievements: track ${g.id} failed`, e); }
  // what each player saw during the round's steps
  g.memory ??= {};
  for (const p of s.players) for (const f of frames) remember(f.state, p.id, (g.memory[p.id] ??= { tiles: {}, cities: {} }));
  g.lastRound = s.round;
  g.orders = {};
  g.drafts = {};
  if (g.state.over) {
    g.status = 'over';
    g.deadline = undefined;
  } else armDeadline(g);
  saveGame(g, true);
  if (g.status === 'over') creditOnlineGame(g, true);
  else creditOnlinePartial(g);
  // the others surrendered or fell this round: the one person still playing wins
  if (lastStandingWins(g)) return;
  if (closeAbandoned(g)) return;
  ping(g);
  // every human is gone: nobody can send orders, keep the game moving
  if (g.status === 'playing' && waitingFor(g).length === 0) setTimeout(() => maybeResolve(g), 1500);
}

function maybeResolve(g: Game) {
  if (g.status !== 'playing' || !g.state || closeAbandoned(g)) return;
  if (waitingFor(g).length === 0 || (g.deadline && Date.now() >= g.deadline)) resolve(g);
}

// turn timers
setInterval(() => {
  for (const g of games.values()) {
    if (g.status !== 'playing') continue;
    autoTakeoverAway(g);
    if (g.status === 'playing' && g.deadline && Date.now() >= g.deadline && !closeAbandoned(g)) resolve(g);
  }
}, 2000);
// lobbies nobody started
setInterval(dropStaleLobbies, LOBBY_CHECK_MS);

/** How the viewer stands with another player: friends, a request sent, a request waiting for the viewer */
function friendState(viewer: string | undefined, other: string): 'yes' | 'sent' | 'in' | undefined {
  const v = viewer ? users.get(viewer) : undefined;
  if (!v || viewer === other) return undefined;
  if (v.friends?.includes(other)) return 'yes';
  if (v.friendOut?.includes(other)) return 'sent';
  if (v.friendIn?.includes(other)) return 'in';
  return undefined;
}

function summary(g: Game, userId?: string) {
  return {
    id: g.id,
    code: g.code,
    status: g.status,
    hostId: g.hostId,
    settings: g.settings,
    seats: g.seats.map((s) => ({ name: s.name, civId: s.civId, ruler: s.ruler, rulerId: s.rulerId, isYou: s.userId === userId, team: s.team, host: s.userId === g.hostId, ready: !!s.ready || s.userId === g.hostId, friend: friendState(userId, s.userId), friendId: friendState(userId, s.userId) === 'in' ? s.userId : undefined })),
    teams: teamCount(g),
    /** a hidden room with a password: listed with a lock */
    locked: !!g.passHash,
    host: users.get(g.hostId)?.name ?? g.seats.find((s) => s.userId === g.hostId)?.name ?? g.seats[0]?.name ?? '?',
    round: g.state?.round,
    maxRounds: g.state?.maxRounds,
    yourTurn: !!(g.state && userId && g.status === 'playing' && waitingFor(g).includes(pidOf(g, userId) ?? '')),
    deadline: g.deadline,
    /** waiting room: milliseconds left before it closes by itself if nobody starts it */
    closesIn: g.status === 'lobby' ? lobbyClosesIn(g) : undefined,
    /** waiting room: the quick messages (phrase / emoji indexes), oldest first */
    talk: g.status === 'lobby' ? (g.talk ?? []).map((t) => ({ name: t.name, kind: t.kind, i: t.i, at: t.at, isYou: t.userId === userId })) : undefined,
  };
}

// ---------- HTTP ----------

// The public API, policy pages and WebSocket share https://tengriwarofkhans.com.
// Keep BASE_PATH empty for the official same-domain deployment; set only for a legacy proxy transition.
const ADMIN_PATH = (process.env.ADMIN_PATH ?? '').trim().replace(/^\\/+|\\/+$/g, '');
if (ADMIN_PATH && !/^[A-Za-z0-9_-]{64}$/.test(ADMIN_PATH)) {
  throw new Error('ADMIN_PATH must be exactly 64 URL-safe random characters');
}
if (ADMIN_PATH) {
  app.get([`/${ADMIN_PATH}`, `/${ADMIN_PATH}/`], (_req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
    res.setHeader('X-Frame-Options', 'DENY');
    res.sendFile(path.join(path.dirname(fileURLToPath(import.meta.url)), 'admin.html'));
  });
  app.get(`/${ADMIN_PATH}/analytics`, (_req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
    res.setHeader('X-Frame-Options', 'DENY');
    res.sendFile(path.join(path.dirname(fileURLToPath(import.meta.url)), 'admin-analytics.html'));
  });
}
app.get(['/admin', '/admin/analytics', '/'], (_req, res) => res.sendStatus(404));

app.get('/api/admin/me', adminAuth, (req, res) => {
  const u = (req as AuthedRequest).user;
  res.json({ name: u.name, email: u.email, premium: hasPremium(u), role: staffRole(u) });
});

// ---------- analytics API (server/admin-analytics.ts) ----------
{
  const civShort = new Map(CIV_LIST.map((c) => [c.id as string, c.short]));
  const catalog = ROSTER.map((r) => ({ id: r.id, name: r.name, rarity: r.rarity, civId: r.civId, civName: civShort.get(r.civId) ?? r.civId }));
  const legacyOf = new Map(ROSTER.filter((r) => r.legacy).map((r) => [r.legacy as string, r.id]));
  const label = new Map<string, string>();
  for (const r of catalog) { const t = `${r.name} (${r.civName})`; label.set(r.id, t); }
  for (const [old, id] of legacyOf) label.set(old, label.get(id) ?? old);
  const row = (u: User): AccountRow => ({ id: u.id, name: u.name, username: u.username, email: u.email, createdAt: u.createdAt, lastSeen: u.lastSeen, banned: u.banned, premium: hasPremium(u), usage: u.usage, qut: u.wallet?.qut ?? 0 });
  const admob = admobConfig(process.env);
  mountAdminAnalytics(app, {
    analytics: ANALYTICS,
    staffOf(req) {
      const u = byToken.get((req.headers.authorization ?? '').replace(/^Bearer /, ''));
      if (!u || !u.email) return undefined;
      if (u.banned) return 'banned';
      const role = staffRole(u);
      if (!role) return 'forbidden';
      touch(u);
      return { id: u.id, email: u.email, role };
    },
    accounts: () => [...users.values()].map(row),
    account(id) {
      const u = users.get(id);
      if (!u) return undefined;
      // the rulers the account holds by its own records (premium opens the rest without a record)
      const e = { owned: u.owned, premium: false, freeLevel1: u.freeLevel1 };
      return { ...row(u), ownedRulers: ROSTER.filter((r) => ownsRuler(e, r)).map((r) => r.id) };
    },
    catalog,
    legacyOf,
    chestConfig: [...QUT.chests.map((c) => ({ id: c.id, cost: c.cost, odds: c.odds })), { id: 'weekly', cost: QUT.weeklyChest.cost, odds: ['standard', 'rare', 'epic', 'legendary'].map((k) => Number((QUT.weeklyChest.size as Record<string, number>)[k] ?? 0)) }],
    named: (note) => (note ? note.replace(/[A-Za-z]+\.[a-z0-9-]+|[A-Za-z]+:\d+/g, (k) => label.get(k) ?? k) : note),
    adjustQut(userId, delta, _reason, by, key) {
      const u = users.get(userId);
      if (!u) return { ok: false, ...errCode('not_found'), status: 404 };
      const r = econTx(u, { kind: 'admin:adjust', idemKey: `adjust:${key}` }, (w) => {
        if (w.qut + delta < 0) return errCode('insufficient_balance');
        const before = w.qut;
        w.qut += delta;
        (w.log ??= []).push({ at: Date.now(), what: 'admin:adjust', qut: delta, note: by || undefined });
        return { before, after: w.qut };
      });
      if (!r.ok) return { ok: false, error: r.error };
      if (!r.replayed) { saveUsers(); pingUser(u.id, 'wallet'); }
      const out = r.result as { before: number; after: number };
      return { ok: true, before: out.before, after: out.after, replayed: r.replayed };
    },
    maxAdjust: ADMIN_GIFT_MAX_QUT,
    envSupers: ADMIN_EMAILS,
    envModerators: MODERATOR_EMAILS,
    admob: {
      configured: !!admob,
      async sync(from, to) {
        if (!admob) throw new Error('AdMob API is not configured');
        return ANALYTICS.importAdRevenue(await fetchAdmobReport(admob, from, to), 'admob_api', 'admob-api');
      },
    },
    orders: { configured: ORDERS_ON },
    cacheMs: envNum('ANALYTICS_CACHE_MS', 30_000),
  });
  // AdMob revises the last days: the last 7 are read again every 6 hours (only with the API's settings)
  const syncAdmob = async () => {
    if (!admob) return;
    try { await ANALYTICS.importAdRevenue(await fetchAdmobReport(admob, ANALYTICS.clock.day(Date.now() - 7 * 86_400_000), ANALYTICS.clock.day(Date.now())), 'admob_api', 'admob-api'); }
    catch (e) { console.error('AdMob report sync failed', e); }
  };
  setTimeout(() => void syncAdmob(), 3 * 60_000);
  setInterval(() => void syncAdmob(), 6 * 3600_000);
  // sessions with no heartbeat end; client events past their retention go
  setInterval(() => { try { ANALYTICS.sweepSessions(); } catch (e) { console.error('analytics: sweep failed', e); } }, 60_000);
  const prune = () => { try { ANALYTICS.prune(); } catch (e) { console.error('analytics: prune failed', e); } };
  prune();
  setInterval(prune, 24 * 3600_000);
  // purchases made before the analytics record existed, and any refund the record has not seen
  for (const u of users.values()) recordPurchases(u);
}

app.get('/api/admin/stats', adminAuth, (_req, res) => {
  const all = [...users.values()];
  const day = Date.now() - 24 * 3600_000;
  const week = Date.now() - 7 * 24 * 3600_000;
  // every online game ever saved (gameIndex), not only the ones cached in RAM:
  // finished games leave RAM 10 minutes after the end and idle ones after 2 hours
  const gs = [...gameIndex.values()];
  const civCount: Record<string, number> = {};
  for (const g of gs) for (const seat of g.seats) civCount[seat.civId] = (civCount[seat.civId] ?? 0) + 1;
  res.json({
    users: all.length,
    newToday: all.filter((u) => u.createdAt > day).length,
    newWeek: all.filter((u) => u.createdAt > week).length,
    activeToday: all.filter((u) => (u.lastSeen ?? 0) > day).length,
    onlineNow: all.filter((u) => online(u.id)).length,
    banned: all.filter((u) => u.banned).length,
    games: gs.length,
    lobby: gs.filter((g) => g.status === 'lobby').length,
    playing: gs.filter((g) => g.status === 'playing').length,
    over: gs.filter((g) => g.status === 'over').length,
    topCivs: Object.entries(civCount)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 8)
      .map(([id, n]) => ({ id, name: CIVS[id as CivId]?.short ?? id, n })),
    server: {
      uptime: Math.round((Date.now() - STARTED_AT) / 1000),
      memoryMB: Math.round(process.memoryUsage().rss / 1048576),
      node: process.version,
      emailAuth: EMAIL_AUTH,
    },
  });
});

// Android update notice: "the newest build is on Google Play now" (players with an older Play build get the notice)
app.get('/api/admin/app-version', adminAuth, (_req, res) => {
  res.json({ latest: latestBuild(), android: playBuild(), play: playAuto });
});
app.post('/api/admin/app-version', adminAuth, async (req, res) => {
  const want = Number((req.body ?? {}).android ?? latestBuild());
  if (!Number.isInteger(want) || want < 0) return void res.status(400).json({ error: 'Yanlış versiya nömrəsi' });
  await atomicWrite(APP_VERSION_FILE, JSON.stringify({ android: want, at: Date.now() }));
  res.json({ latest: latestBuild(), android: Math.max(want, playAuto.build), play: playAuto });
});

app.get('/api/admin/users', adminAuth, (_req, res) => {
  res.json(
    [...users.values()]
      .sort((a, b) => b.createdAt - a.createdAt)
      .map((u) => {
        const gs = metasOf(u.id);
        return {
          id: u.id,
          name: u.name,
          username: u.username,
          email: u.email,
          createdAt: u.createdAt,
          lastSeen: u.lastSeen,
          online: online(u.id),
          banned: !!u.banned,
          admin: isAdmin(u),
          games: gs.length,
          playing: gs.filter((g) => g.status === 'playing').length,
          onlinePlayed: gs.filter((g) => g.status !== 'lobby').length,
          hasPassword: !!u.passHash,
          premium: hasPremium(u),
          owned: (u.owned ?? []).length,
          purchases: (u.purchases ?? []).length,
          logins: u.usage?.logins ?? 0,
          sessions: u.usage?.sessions ?? 0,
          seconds: u.usage?.seconds ?? 0,
          offlineGames: u.usage?.offlineGames ?? 0,
        };
      }),
  );
});

app.post('/api/admin/users/create', adminAuth, (req, res) => {
  const name = String(req.body?.name ?? '').trim();
  const username = String(req.body?.username ?? '').trim();
  const email = normEmail(req.body?.email);
  const password = String(req.body?.password ?? '');
  const premium = req.body?.premium === true;

  if (!name || name.length > 40) return bad(res, 'Ad 1–40 simvol olmalıdır');
  if (!validUsername(username)) return bad(res, 'Username 3–20 simvol olmalıdır');
  if (!validEmail(email)) return bad(res, 'E-poçt ünvanı düzgün deyil');
  if (password.length < PASS_MIN || password.length > 128) {
    return bad(res, 'Şifrə 6–128 simvol olmalıdır');
  }
  if (byEmail.has(email)) return bad(res, 'Bu e-poçt artıq istifadə olunur', 409);
  if (byUsername.has(username.toLowerCase())) {
    return bad(res, 'Bu username artıq tutulub', 409);
  }

  const u: User = {
    id: newId(),
    name,
    username,
    email,
    passHash: hashPassword(password),
    token: crypto.randomBytes(24).toString('base64url'),
    createdAt: Date.now(),
    premium,
    freeLevel1: false,
  };

  users.set(u.id, u);
  byToken.set(u.token, u);
  byEmail.set(email, u);
  byUsername.set(username.toLowerCase(), u);
  saveUsers();

  res.status(201).json({
    ok: true,
    user: {
      id: u.id,
      name: u.name,
      username: u.username,
      email: u.email,
      premium: hasPremium(u),
    },
  });
});

/** The account's rulers and economy history for the admin panel: each ruler once, by name, with where and when it
 *  came (the inventory keeps a ruler's roster id and its old "civ:level" id side by side), and the ledger rows
 *  with ruler ids turned into names */
function adminHistory(u: User) {
  const civName = new Map(CIV_LIST.map((c) => [c.id as string, c.short]));
  const label = new Map<string, string>();
  for (const r of ROSTER) {
    const t = `${r.name} (${civName.get(r.civId) ?? r.civId})`;
    label.set(r.id, t);
    if (r.legacy) label.set(r.legacy, t);
  }
  const inv = ECONOMY.inventory(u.id);
  const came = new Map(inv.map((x) => [x.item, x]));
  const e = { owned: u.owned, premium: false, freeLevel1: u.freeLevel1 };
  const rulers = ROSTER.filter((r) => ownsRuler(e, r)).map((r) => {
    const src = came.get(r.id) ?? (r.legacy ? came.get(r.legacy) : undefined);
    // not in the inventory: a free 1st ruler of an older account (or a ruler held before the inventory began)
    const held = (u.owned ?? []).some((x) => x === r.id || x === r.legacy);
    return { id: r.id, name: label.get(r.id), rarity: r.rarity, source: src?.source ?? (held ? 'owned' : 'free'), at: src?.at };
  });
  const named = (note: string | null) => note ? note.replace(/[A-Za-z]+\.[a-z0-9-]+|[A-Za-z]+:\d+/g, (k) => label.get(k) ?? k) : note;
  const ledger = ECONOMY.ledger(u.id, 200).map((r) => ({ ...r, note: named(r.note) }));
  return { rulers, ledger };
}

app.get('/api/admin/users/:id', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  res.json({
    id: u.id,
    name: u.name,
    username: u.username,
    email: u.email,
    admin: isAdmin(u),
    createdAt: u.createdAt,
    lastSeen: u.lastSeen,
    online: online(u.id),
    banned: !!u.banned,
    games: gamesOf(u.id).map((g) => summary(g, u.id)),
    premium: !!u.premium,
    qut: u.wallet?.qut ?? 0,
    owned: u.owned ?? [],
    purchases: u.purchases ?? [],
    gifts: u.gifts ?? [],
    usage: u.usage ?? {},
    onlinePlayed: gamesOf(u.id).filter((g) => g.status !== 'lobby').length,
    ...adminHistory(u),
  });
});

// states and their three rulers, for the gift picker
app.get('/api/admin/civs', adminAuth, (_req, res) => {
  res.json(CIV_LIST.map((c) => ({ id: c.id, name: c.short, rulers: RULERS[c.id as CivId]?.az ?? [], free1: FREE_LEVEL1.includes(c.id) })));
});

// premium: every ruler open for this account
// an admin's letter to one player or to everyone ("all"), with an optional Qut gift
app.post('/api/admin/mail', adminAuth, (req, res) => {
  const title = String(req.body?.title ?? '').trim().slice(0, 120);
  const body = String(req.body?.body ?? '').trim().slice(0, 2000);
  const qut = Math.floor(Number(req.body?.qut) || 0);
  if (!title) return bad(res, 'Başlıq lazımdır');
  if (qut < 0 || qut > MAIL_MAX_QUT) return bad(res, `Qut 0–${MAIL_MAX_QUT} olmalıdır`);
  const to = String(req.body?.to ?? '');
  const list = to === 'all' ? [...users.values()].filter((x) => !x.banned) : [users.get(to)].filter((x): x is User => !!x);
  if (!list.length) return bad(res, 'Tapılmadı', 404);
  const now = Date.now();
  for (const x of list) {
    sendMail(x, { kind: qut > 0 ? 'reward' : 'system', title, body, qut: qut > 0 ? qut : undefined }, now);
    pingUser(x.id, 'mail');
  }
  saveUsers();
  res.json({ ok: true, sent: list.length });
});

app.post('/api/admin/users/:id/premium', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  if (isAdmin(u)) {
    // Admin Premium is mandatory and cannot be switched off from the panel.
    u.premium = true;
    saveUsers();
    return void res.json({ ok: true, premium: true });
  }
  u.premium = !!req.body?.premium;
  saveUsers();
  res.json({ ok: true, premium: u.premium });
});

// Reset: every player's Premium and every ruler an admin gifted, in one go (Qut gifts go by mail from now on).
// GET shows what would change; POST { confirm: "SIFIRLA" } does it. Admin accounts keep their Premium.
// Rulers that were also bought, or came from Qut, stay. Qut balances are not touched.
function giftResetPlan() {
  const rows: { id: string; name: string; premium: boolean; gifted: string[]; goes: string[] }[] = [];
  for (const u of users.values()) {
    if (isAdmin(u)) continue;
    const gifted = (u.gifts ?? []).flatMap((g) => g.levels.map((l) => `${g.civId}:${l}`));
    if (!u.premium && !gifted.length) continue;
    const e = { owned: [...(u.owned ?? [])], purchases: u.purchases, gifts: u.gifts, wallet: u.wallet };
    rows.push({ id: u.id, name: u.name, premium: !!u.premium, gifted, goes: revokeGifts(e) });
  }
  return {
    players: rows.length,
    premium: rows.filter((r) => r.premium).length,
    withGifts: rows.filter((r) => r.gifted.length).length,
    rulersTaken: rows.reduce((a, r) => a + r.goes.length, 0),
    rulersKept: rows.reduce((a, r) => a + r.gifted.length - r.goes.length, 0),
    rows,
  };
}
app.get('/api/admin/reset-gifts', adminAuth, (_req, res) => void res.json(giftResetPlan()));
app.post('/api/admin/reset-gifts', adminAuth, (req, res) => {
  if (req.body?.confirm !== 'SIFIRLA') return bad(res, 'Təsdiq üçün SIFIRLA yaz');
  const plan = giftResetPlan();
  const now = Date.now();
  for (const r of plan.rows) {
    const u = users.get(r.id)!;
    if (u.gifts?.length) {
      econTx(u, { kind: 'admin:reset-gifts' }, (_w, e) => { revokeGifts(e); return {}; });
      (u.giftsRevoked ??= []).push(...u.gifts.map((g) => ({ ...g, revokedAt: now })));
      u.gifts = [];
    }
    u.premium = false;
  }
  void saveUsers();
  res.json({ ok: true, ...plan, rows: undefined });
});

// gift: one ruler level (1..3) or the whole state ("all"); with "revoke": take it back
app.post('/api/admin/users/:id/gift', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  const civId = String(req.body?.civId ?? '');
  if (!(civId in CIVS)) return bad(res, 'Dövlət tapılmadı');
  const lv = req.body?.level;
  const levels = lv === 'all' ? [1, 2, 3] : [1, 2, 3].includes(Number(lv)) ? [Number(lv)] : [];
  if (!levels.length) return bad(res, 'Səviyyə səhvdir');
  if (req.body?.revoke) {
    econTx(u, { kind: 'admin:revoke' }, (_w, e) => { e.owned = (e.owned ?? []).filter((x) => !levels.some((l) => x === `${civId}:${l}`)); return {}; });
  } else {
    econTx(u, { kind: 'admin:gift' }, (_w, e) => { grant(e, levels, civId); return {}; });
    (u.gifts ??= []).push({ civId, levels, at: Date.now(), by: (req as AuthedRequest).user.email ?? '' });
  }
  saveUsers();
  res.json({ ok: true, owned: u.owned ?? [] });
});

// Qut straight into one account's wallet: { qut } from 1 to ADMIN_GIFT_MAX_QUT. Nothing to take from a letter: the
// player has it at once, and a game letter tells them. The panel sends an Idempotency-Key, so a double click
// pays once. On the ledger as admin:qut, with the admin's e-mail.
app.post('/api/admin/users/:id/qut', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  const raw = req.body?.qut;
  const qut = typeof raw === 'number' || (typeof raw === 'string' && /^\s*\d+\s*$/.test(raw)) ? Number(raw) : NaN;
  if (!Number.isInteger(qut) || qut < 1 || qut > ADMIN_GIFT_MAX_QUT) return bad(res, `Qut 1 ilə ${ADMIN_GIFT_MAX_QUT} arasında tam ədəd olmalıdır`);
  const key = idemKeyOf(req);
  if (key === null) return bad(res, 'Sorğu açarı səhvdir');
  const by = (req as AuthedRequest).user.email ?? '';
  const r = econTx(u, { kind: 'admin:qut', idemKey: key }, (w) => creditAdminGift(w, qut, by, Date.now()));
  if (!r.ok) return bad(res, r.error);
  if (!r.replayed) {
    sendMail(u, { kind: 'system', key: 'Sənə {qut} Qut hədiyyə gəldi', bodyKey: 'Admin sənə {qut} Qut hədiyyə etdi. Qut artıq balansındadır.', params: { qut } }, Date.now());
    pingUser(u.id, 'wallet');
    pingUser(u.id, 'mail');
  }
  saveUsers();
  res.json({ ok: true, qut, balance: u.wallet?.qut ?? 0, replayed: r.replayed || undefined });
});

// ---------- promo codes in the admin panel ----------
app.get('/api/admin/promos', adminAuth, (_req, res) => void res.json(ECONOMY.promoList()));
// who used a code: each account once, with when (a deleted account keeps its row, without a name)
app.get('/api/admin/promos/:code/uses', adminAuth, (req, res) => {
  const code = String(req.params.code).toUpperCase();
  if (!ECONOMY.promoGet(code)) return bad(res, 'Tapılmadı', 404);
  res.json(ECONOMY.promoRedeemers(code).map((r) => { const x = users.get(r.userId); return { userId: r.userId, at: r.at, name: x?.name ?? null, username: x?.username ?? null }; }));
});
// make or change a code: { code, qut, maxUses?, starts?, ends? (ms), disabled?, note? }
app.post('/api/admin/promos', adminAuth, (req, res) => {
  const b = req.body ?? {};
  const code = normPromo(b.code);
  if (!code) return bad(res, 'Kod 3–32 hərf, rəqəm, - və ya _ olmalıdır');
  const qut = Math.floor(Number(b.qut));
  if (!(qut >= 1 && qut <= 100_000)) return bad(res, 'Qut 1 ilə 100 000 arasında olmalıdır');
  const opt = (v: unknown) => (v === undefined || v === null || v === '' ? undefined : Math.floor(Number(v)));
  const maxUses = opt(b.maxUses), starts = opt(b.starts), ends = opt(b.ends);
  if (maxUses !== undefined && !(maxUses >= 1)) return bad(res, 'Say ən az 1 olmalıdır');
  if ([starts, ends].some((t) => t !== undefined && !Number.isFinite(t))) return bad(res, 'Tarix səhvdir');
  if (starts !== undefined && ends !== undefined && ends <= starts) return bad(res, 'Bitmə tarixi başlanğıcdan sonra olmalıdır');
  const note = b.note ? String(b.note).slice(0, 200) : undefined;
  res.json(ECONOMY.promoSave({ code, qut, maxUses, starts, ends, disabled: !!b.disabled, note }, (req as AuthedRequest).user.email ?? ''));
});

// ---------- reports in the admin panel ----------
app.get('/api/admin/reports', adminAuth, (_req, res) => {
  res.json([...reports].sort((a, b) => (a.status === b.status ? b.at - a.at : a.status === 'open' ? -1 : 1)).map((r) => {
    const t = r.targetId ? users.get(r.targetId) : undefined;
    return { ...r, currentName: t?.name ?? null, banned: !!t?.banned };
  }));
});

/** a free username for a player whose name was removed: Oyuncu123456 */
function freeName(): string {
  for (;;) {
    const n = `Oyuncu${crypto.randomInt(100000, 1000000)}`;
    if (!byUsername.has(n.toLowerCase())) return n;
  }
}

// rename: the reported name goes (an anonymous one takes its place); ban: the account is blocked; dismiss: unfounded.
// Renaming or blocking closes every open report about the same player.
app.post('/api/admin/reports/:id', adminAuth, (req, res) => {
  const r = reports.find((x) => x.id === String(req.params.id));
  if (!r) return bad(res, 'Tapılmadı', 404);
  const action = String(req.body?.action ?? '') as NonNullable<Report['action']>;
  if (!['rename', 'ban', 'dismiss'].includes(action)) return bad(res, 'Əməliyyat səhvdir');
  const t = r.targetId ? users.get(r.targetId) : undefined;
  if (action !== 'dismiss' && !t) return bad(res, 'Oyunçu artıq yoxdur', 404);
  if (action === 'rename') renameUser(t!, freeName());
  if (action === 'ban') {
    t!.banned = true;
    for (const w of sockets.get(t!.id) ?? []) w.close(4001, 'banned');
    saveUsers();
  }
  const by = (req as AuthedRequest).user.email ?? '';
  for (const x of reports) {
    if (x.status !== 'open' || (x !== r && (action === 'dismiss' || x.targetId !== r.targetId))) continue;
    x.status = 'done';
    x.action = action;
    x.doneAt = Date.now();
    x.by = by;
  }
  saveReports();
  res.json({ ok: true, name: t?.name ?? null });
});

// ---------- complaints about the game (server/complaints.ts) ----------
// A player writes from the game's «Şikayətlər» page; the admins see every complaint in the panel («Oyun
// şikayətləri»), answer it (a game letter and an e-mail to the account's address) and may add a Qut gift that the
// player takes from the letter. Once a day the admins get one e-mail: how many complaints came since the last one.
const COMPLAINTS_FILE = path.join(DATA_DIR, 'complaints.json');
let complaints: Complaint[] = [];
let complaintDigest: DigestState = {};
function loadComplaints() {
  try {
    const j = JSON.parse(fs.readFileSync(COMPLAINTS_FILE, 'utf8')) as { list?: Complaint[]; digest?: DigestState };
    complaints = j.list ?? [];
    complaintDigest = j.digest ?? {};
  } catch { complaints = []; complaintDigest = {}; }
  complaints = pruneComplaints(complaints, Date.now());
}
const saveComplaints = () => {
  complaints = pruneComplaints(complaints, Date.now());
  return atomicWrite(COMPLAINTS_FILE, JSON.stringify({ list: complaints, digest: complaintDigest })).catch((e) => console.error('save complaints', e));
};
loadComplaints();
setInterval(() => void saveComplaints(), 24 * 3600_000).unref();

// Test runs set MAIL_TEST_OUTBOX: then no letter leaves the server, each one is written to that file instead.
const MAIL_TEST_OUTBOX = process.env.MAIL_TEST_OUTBOX ?? '';
async function deliverMail(m: { to: string | string[]; subject: string; text: string; html?: string }): Promise<'sent' | 'off' | 'failed'> {
  if (MAIL_TEST_OUTBOX) {
    fs.appendFileSync(MAIL_TEST_OUTBOX, `${JSON.stringify(m)}\n`);
    return 'sent';
  }
  if (!mailer) return 'off';
  try { await mailer.sendMail({ from: MAIL_FROM, ...m }); return 'sent'; } catch (e) { console.error('complaint mail', e); return 'failed'; }
}

app.get('/api/complaints', auth, (req, res) => {
  res.json({ complaints: complaintsOf(complaints, (req as AuthedRequest).user.id) });
});

app.post('/api/complaints', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const now = Date.now();
  const v = checkComplaint(complaints, u.id, req.body?.category, req.body?.text, now);
  if ('error' in v) return bad(res, v.error, v.error.startsWith('Bu gün') ? 429 : 400);
  complaints.push({ id: crypto.randomBytes(8).toString('hex'), at: now, userId: u.id, userName: u.name, category: v.category, text: v.text, status: 'open', replies: [] });
  void saveComplaints();
  res.json({ ok: true, complaints: complaintsOf(complaints, u.id) });
});

app.get('/api/admin/complaints', adminAuth, (_req, res) => {
  res.json([...complaints].sort((a, b) => (a.status === 'open') !== (b.status === 'open') ? (a.status === 'open' ? -1 : 1) : b.at - a.at).map((c) => {
    const u = c.userId ? users.get(c.userId) : undefined;
    return { ...c, currentName: u?.name ?? null, hasEmail: !!u?.email, banned: !!u?.banned };
  }));
});

// An answer and/or a gift: { text, qut }. The player gets a game letter (with the gift to take) and the same
// answer at the account's e-mail. A gift alone sends a thank-you letter.
app.post('/api/admin/complaints/:id/reply', adminAuth, async (req, res) => {
  const c = complaints.find((x) => x.id === String(req.params.id));
  if (!c) return bad(res, 'Tapılmadı', 404);
  const u = c.userId ? users.get(c.userId) : undefined;
  if (!u) return bad(res, 'Oyunçu artıq yoxdur', 404);
  const text = String(req.body?.text ?? '').replace(/\r\n?/g, '\n').trim().slice(0, REPLY_MAX_CHARS);
  const raw = req.body?.qut ?? 0;
  const qut = typeof raw === 'number' || (typeof raw === 'string' && /^\s*\d*\s*$/.test(raw)) ? Number(raw || 0) : NaN;
  if (!Number.isInteger(qut) || qut < 0 || qut > MAIL_MAX_QUT) return bad(res, `Qut 0–${MAIL_MAX_QUT} olmalıdır`);
  if (!text && !qut) return bad(res, 'Cavab yaz və ya hədiyyə seç');
  const now = Date.now();
  // a double click sends once
  const last = c.replies.at(-1);
  if (last && last.text === text && (last.qut ?? 0) === qut && now - last.at < 15_000) return void res.json({ ok: true, replayed: true, email: last.email });
  const by = (req as AuthedRequest).user.email ?? '';
  const reply: ComplaintReply = { at: now, by, text, qut: qut || undefined, email: u.email ? 'sent' : 'no-email' };
  c.replies.push(reply);
  c.status = 'answered';
  sendMail(u, {
    kind: qut > 0 ? 'reward' : 'system',
    key: 'Şikayətinə cavab',
    ...(text ? { body: text } : { bodyKey: 'Şikayətin üçün təşəkkür edirik. Oyunumuza diqqət yetirdiyin bizim üçün dəyərlidir.' }),
    qut: qut > 0 ? qut : undefined,
  }, now);
  pingUser(u.id, 'mail');
  saveUsers();
  void saveComplaints();
  if (u.email) {
    reply.email = await deliverMail({ to: u.email, ...replyEmail(c, u.name, text, qut) });
    void saveComplaints();
  }
  res.json({ ok: true, email: reply.email });
});

// open again / close: { status: 'open' | 'closed' }
app.post('/api/admin/complaints/:id/status', adminAuth, (req, res) => {
  const c = complaints.find((x) => x.id === String(req.params.id));
  if (!c) return bad(res, 'Tapılmadı', 404);
  const status = String(req.body?.status ?? '');
  if (status !== 'open' && status !== 'closed') return bad(res, 'Əməliyyat səhvdir');
  c.status = status;
  c.closedAt = status === 'closed' ? Date.now() : undefined;
  void saveComplaints();
  res.json({ ok: true, status: c.status });
});

// The daily report: COMPLAINTS_REPORT_TO (e-mails, comma-separated; the env's admins when empty), from
// COMPLAINTS_REPORT_HOUR o'clock Baku time (9 when not set). Counts what came since the last report.
const COMPLAINTS_REPORT_HOUR = Math.min(23, Math.max(0, Math.floor(envNum('COMPLAINTS_REPORT_HOUR', 9))));
const complaintReportTo = () => {
  const own = (process.env.COMPLAINTS_REPORT_TO ?? '').split(/[,\s]+/).map((e) => e.trim().toLowerCase()).filter((e) => e.includes('@'));
  return own.length ? own : [...ADMIN_EMAILS];
};
/** what the next report would say (the panel shows it), from the last report until now */
const complaintDigestNow = (now = Date.now()) => digestEmail(complaints, reports, complaintDigest.lastAt ?? now - 24 * 3600_000, now);
let digestBusy = false;
async function complaintDigestTick(now = Date.now()) {
  if (digestBusy || !digestDue(now, COMPLAINTS_REPORT_HOUR, complaintDigest)) return;
  const to = complaintReportTo();
  if (!to.length) return;
  digestBusy = true;
  try {
    const d = complaintDigestNow(now);
    const r = await deliverMail({ to, subject: d.subject, text: d.text });
    if (r === 'sent') complaintDigest = { lastDay: bakuDay(now), lastAt: now };
    else complaintDigest = { ...complaintDigest, retryAt: now + 3600_000 };
    void saveComplaints();
  } finally { digestBusy = false; }
}
app.get('/api/admin/complaints/report', adminAuth, (_req, res) => {
  const d = complaintDigestNow();
  res.json({ ...d, to: complaintReportTo(), hour: COMPLAINTS_REPORT_HOUR, lastSent: complaintDigest.lastAt ?? null, mail: !!mailer || !!MAIL_TEST_OUTBOX });
});
setTimeout(() => void complaintDigestTick(), 5_000).unref();
setInterval(() => void complaintDigestTick(), 5 * 60_000).unref();

// a purchase that was paid back (itch refunds, or a Play one before the automatic check sees it)
app.post('/api/admin/users/:id/refund', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  const x = (u.purchases ?? []).find((p) => p.token === String(req.body?.token ?? ''));
  if (!x) return bad(res, 'Alış tapılmadı', 404);
  if (!x.revoked) {
    x.revoked = Date.now();
    const p = parseProduct(x.productId);
    if (p) econTx(u, { kind: 'admin:refund', once: [['refund', x.token]] }, (_w, e) => { revokePurchase(e, p); return {}; });
    recordPurchases(u);
    saveUsers();
  }
  res.json({ ok: true, owned: u.owned ?? [] });
});

// delete an account for good. The panel first asks "Dəqiq silmək istəyirsən?" naming the account, and only then
// sends the account's own id back as `confirm`: a request without it (a stray click, an old page) deletes nothing.
app.post('/api/admin/users/:id/delete', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  if (isAdmin(u)) return bad(res, 'Admin hesabını silmək olmaz');
  if (String(req.body?.confirm ?? '') !== u.id) return bad(res, 'Silmə təsdiqlənmədi');
  deleteUser(u);
  console.log(`admin ${(req as AuthedRequest).user.id} deleted account ${u.id}`);
  res.json({ ok: true });
});

app.post('/api/admin/users/:id/ban', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  if (isAdmin(u)) return bad(res, 'Admini bloklamaq olmaz');
  u.banned = !!req.body?.banned;
  if (u.banned) for (const w of sockets.get(u.id) ?? []) w.close(4001, 'banned');
  saveUsers();
  res.json({ ok: true, banned: u.banned });
});

// sign the user out on every device (new token)
app.post('/api/admin/users/:id/logout', adminAuth, (req, res) => {
  const u = users.get(String(req.params.id));
  if (!u) return bad(res, 'Tapılmadı', 404);
  byToken.delete(u.token);
  u.token = crypto.randomBytes(24).toString('base64url');
  byToken.set(u.token, u);
  for (const w of sockets.get(u.id) ?? []) w.close(4001, 'logout');
  saveUsers();
  res.json({ ok: true });
});

// every game on disk (from the index), not only the ones in RAM: finished and idle games leave RAM
app.get('/api/admin/games', adminAuth, (_req, res) => {
  const all = new Map<string, Game>();
  for (const m of gameIndex.values()) all.set(m.id, gameFromMeta(m));
  for (const g of games.values()) all.set(g.id, g);
  res.json(
    [...all.values()]
      .sort((a, b) => b.createdAt - a.createdAt)
      .map((g) => ({
        ...summary(g),
        createdAt: g.createdAt,
        host: users.get(g.hostId)?.name ?? '?',
        waitingFor: g.state && g.status === 'playing' && games.has(g.id) ? waitingFor(g).map((id) => g.state!.players.find((p) => p.id === id)?.name ?? id) : [],
        players: g.state?.players?.length ?? g.seats.length,
      })),
  );
});

app.get('/api/admin/games/:id', adminAuth, (req, res) => {
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Tapılmadı', 404);
  const st = g.state;
  res.json({
    ...summary(g),
    createdAt: g.createdAt,
    host: users.get(g.hostId)?.name ?? '?',
    mapSize: st ? `${st.width}×${st.height}` : undefined,
    players: st
      ? st.players.map((p) => ({
          id: p.id,
          name: p.isAI ? `${CIVS[p.civId].king} (AI)` : p.name,
          civ: CIVS[p.civId].short,
          color: p.color,
          isAI: p.isAI,
          bot: isBot(p),
          alive: p.alive,
          rebellion: p.rebellion,
          score: score(st, p.id),
          cities: Object.values(st.cities).filter((c) => c.owner === p.id).length,
          units: Object.values(st.units).filter((u) => u.owner === p.id).length,
          villagers: p.villagers,
          techs: p.techs.length,
          resources: p.resources,
          submitted: p.id in g.orders,
        }))
      : g.seats.map((seat) => ({ name: seat.name, civ: CIVS[seat.civId].short })),
  });
});

app.post('/api/admin/games/:id/delete', adminAuth, (req, res) => {
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Tapılmadı', 404);
  games.delete(g.id);
  removeGameFile(g.id);
  ping(g);
  res.json({ ok: true });
});

const server = http.createServer(app);
const wss = new WebSocketServer({ server, verifyClient: ({ req }) => new URL(stripBase(req.url ?? '/'), 'http://x').pathname === '/ws' });
wss.on('connection', (ws, req) => {
  const token = new URL(req.url ?? '', 'http://x').searchParams.get('token') ?? '';
  const u = byToken.get(token);
  if (!u || !u.email || u.banned) return ws.close(4001, 'auth');
  if (!sockets.has(u.id)) sockets.set(u.id, new Set());
  sockets.get(u.id)!.add(ws);
  // Reconnecting players automatically reclaim any empire currently controlled by the bot.
  for (const g of gamesOf(u.id)) {
    if (g.status === 'over') continue;
    let changed = false;
    for (let i = 0; i < g.seats.length; i++) {
      const seat = g.seats[i];
      if (seat.userId !== u.id) continue;
      const wasAway = seat.awaySince !== undefined;
      delete seat.awaySince;
      if (wasAway) changed = true;
      const player = g.state?.players[i];
      // never a knocked-out ruler (alive=false) and never a seat given up for good (surrendered)
      if (g.status === 'playing' && player?.alive && !player.surrendered && player.controlledBy === 'bot') {
        player.controlledBy = 'human';
        seat.missed = 0;
        delete g.orders[player.id];
        if (g.drafts) delete g.drafts[player.id];
        pingBot(g, player.id, false, player.name);
        changed = true;
      }
    }
    if (changed) {
      saveGame(g);
      ping(g);
    }
  }
  ws.on('close', () => {
    sockets.get(u.id)?.delete(ws);
    if (online(u.id)) return;
    // the last connection is gone: note the time, and tell the others once they may hand the seat over
    for (const g of gamesOf(u.id)) {
      if (g.status !== 'playing') continue;
      for (const seat of g.seats) if (seat.userId === u.id) seat.awaySince = Date.now();
      setTimeout(() => {
        if (awayPlayers(g).length) {
          saveGame(g);
          ping(g);
        }
      }, AWAY_MS + 1000);
    }
  });
  ws.send(JSON.stringify({ type: 'hello', name: u.name }));
});
// keep connections alive through proxies
setInterval(() => wss.clients.forEach((c) => c.readyState === WebSocket.OPEN && c.ping()), 25000);

server.listen(PORT, () =>
  console.log(`Tengri server on :${PORT}, data in ${DATA_DIR}, admins: ${ADMIN_EMAILS.size}, e-mail login: ${EMAIL_AUTH ? `SMTP (${SMTP_HOST}:${SMTP_PORT})` : DEV_SHOW_CODE ? 'dev codes' : 'OFF — configure SMTP_HOST / SMTP_USER / SMTP_PASS / MAIL_FROM'}`),
);
// the newest build on Google Play, for the in-game update notice
playTrackWatch();

// Finished games keep their last-round replay in RAM briefly; cold active games stay on disk.
const GAME_IDLE_MS = 2 * 60 * 60_000;
const GAME_OVER_GRACE_MS = 10 * 60_000;
function getGame(id: string): Game | undefined {
  let g = games.get(id);
  if (!g) {
    const file = path.join(DATA_DIR, 'games', `${id}.json`);
    if (!fs.existsSync(file)) return undefined;
    try {
      g = JSON.parse(fs.readFileSync(file, 'utf8')) as Game;
      renameOldCivs(g);
      if (g.state) {
        distinctColors(g.state.players);
        refloatShips(g.state);
        ensureTurnOrder(g.state);
      }
      g.rev ??= 0;
      g.lastActivity ??= g.createdAt;
      if (g.status !== 'over') games.set(id, g);
    } catch (e) { console.error('load game failed', id, e); return undefined; }
  }
  g.lastActivity = Date.now();
  return g;
}
setInterval(() => {
  const now = Date.now();
  for (const [id, g] of games) {
    // Lobby rooms have a separate 24-hour lifetime; do not evict them after 2 hours.
    // dropStaleLobbies() removes them from RAM and disk when that lifetime expires.
    if (g.status === 'lobby') continue;
    if (g.status === 'over') {
      const endedAt = g.endedAt ?? g.lastActivity ?? g.createdAt;
      if (now - endedAt > GAME_OVER_GRACE_MS) games.delete(id);
      continue;
    }
    if (now - (g.lastActivity ?? g.createdAt) > GAME_IDLE_MS) games.delete(id);
  }
}, 5 * 60_000);

async function shutdown(signal: string) {
  console.log(`Received ${signal}; flushing data...`);
  server.close();
  wss.close();
  try { await flushAllSaves(); }
  catch (e) { console.error('final save failed', e); }
  process.exit(0);
}
process.once('SIGINT', () => { void shutdown('SIGINT'); });
process.once('SIGTERM', () => { void shutdown('SIGTERM'); });
