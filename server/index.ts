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
import { checkPassword, hashPassword } from './passwords';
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
import { ADMIN_PAGE_HEADERS, adminPathFrom } from './admin-path';
import { SiteCounter, isWebGameStart } from './site-counts';
import { PlayLive, type PlayTrack } from './play-live';
import { buildSitePages, SITE as SITE_ORIGIN } from './site-pages';
import { admobConfig, fetchAdmobReport, fetchPlayOrder } from './revenue-sources';
import { QUT, ADMIN_GIFT_MAX_QUT, creditAdminGift, creditInvite, creditPromo, gameBlocker, normPromo, addGame, buyRotation, buyRuler, claimLevel, claimMission, claimStarter, claimStreak, claimVideo, collectionState, completeCollection, creditOnline, creditPack, creditVideo, openChest, openWeekly, parseQutPack, payLeaderboard, refundPack, restoreStreak, rotationOf, rulerPrice, snapshot as walletSnapshot, standings, weekEnds, weekNumber, type OnlineResult, type Wallet } from '../src/game/wallet';
import { COLLECTIONS, ROSTER, RULER_BY_ID, ownsRuler, onSale, playable } from '../src/game/roster';
import { INVITE, canEnterCode, invitePage, pageLang, daysLeft, deviceHash, makeCode, noteDevice, normInviteCode, redeem as redeemInvite, redeemBlocker, decideInvite, type InviteAccount } from './invites';
import { sendMail, mailOut, readMail, claimMail, claimAllMail, deleteMail, MAIL_MAX_QUT, type Mail } from './mail';
import { Nudges, Push, couponText, deviceFrom, devicesFor, forget as forgetPhone, register as registerPhone, turnText, type PushDevice } from './push';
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
// SMTP (Brevo): port 587 uses STARTTLS; port 465 uses implicit TLS.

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

interface User extends InviteAccount {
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
  /** phones that get notifications, with what each one wants (server/push.ts) */
  push?: PushDevice[];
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
const byInviteCode = new Map<string, User>(); // friend invite code -> user (server/invites.ts)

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
      if (u.inviteCode) byInviteCode.set(u.inviteCode, u);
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
/** quiet: something only its own player sees changed (a draft). It is saved, but `rev` stays: a new rev makes
 *  everybody in the game download the whole state again */
function saveGame(g: Game, immediate = false, quiet = false): void {
  pendingGameObjects.set(g.id, g);
  if (!quiet) g.rev = (g.rev ?? 0) + 1;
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
        inviteReward(u, result);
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
  setTimeout(() => nudgeTurn(g), 3000); // whoever left the waiting room open and closed the app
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
  nudgeTurn(g);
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

// The official address is https://tengriwarofkhans.com: Caddy serves the website and passes the API, the WebSocket,
// the legal pages, the downloads and the private admin path to this server (server/Caddyfile, docs/domain-deploy.md).
// Older game builds still reach it through the old https://api.ocaq.net/ramilisaugur proxy. That proxy normally
// strips the prefix; if it ever passes it through, drop it here so both ways work.
const BASE_PATH = (process.env.BASE_PATH ?? '/ramilisaugur').replace(/\/+$/, '');
const stripBase = (url: string) => (BASE_PATH && (url === BASE_PATH || url.startsWith(BASE_PATH + '/') || url.startsWith(BASE_PATH + '?')) ? url.slice(BASE_PATH.length) || '/' : url);

const app = express();
// behind one HTTPS proxy (Caddy, or the old ocaq.net proxy): req.ip is the client from the last X-Forwarded-For hop
app.set('trust proxy', 1);
app.use(compression());
app.use((req, _res, next) => {
  req.url = stripBase(req.url);
  next();
});
app.use('/api/achievements/offline', express.json({ limit: MAX_RECORD_BYTES }));
app.use(express.json({ limit: '1mb' }));
app.use((req, res, next) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, Idempotency-Key, X-Installation-Id');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, DELETE, OPTIONS');
  if (req.method === 'OPTIONS') return void res.sendStatus(204);
  next();
});

type AuthedRequest = Request & { user: User };

/** The signed-in account of a request that does not need one (undefined = a visitor) */
function userOf(req: Request): User | undefined {
  const u = byToken.get((req.headers.authorization ?? '').replace(/^Bearer /, ''));
  return u && u.email && !u.banned ? u : undefined;
}

// ---------- AdMob server-side verification ----------
// https://developers.google.com/admob/android/ssv: the query up to "&signature=" is signed with ECDSA/SHA-256;
// key_id names one of Google's public keys (cached for a day).
const ADMOB_KEYS_URL = 'https://www.gstatic.com/admob/reward/verifier-keys.json';
let admobKeys: { at: number; keys: Map<string, string> } | undefined;
async function admobKey(id: string): Promise<string | undefined> {
  // tests sign with their own key (ADMOB_TEST_KEYS = the same JSON shape as Google's)
  if (process.env.ADMOB_TEST_KEYS) return new Map((JSON.parse(process.env.ADMOB_TEST_KEYS).keys as { keyId: number | string; pem: string }[]).map((k) => [String(k.keyId), k.pem])).get(id);
  if (!admobKeys || Date.now() - admobKeys.at > 86_400_000 || !admobKeys.keys.has(id)) {
    const r = await fetch(ADMOB_KEYS_URL);
    if (!r.ok) throw new Error(`admob keys ${r.status}`);
    const j = (await r.json()) as { keys: { keyId: number | string; pem: string }[] };
    admobKeys = { at: Date.now(), keys: new Map(j.keys.map((k) => [String(k.keyId), k.pem])) };
  }
  return admobKeys.keys.get(id);
}
async function verifyAdMob(query: string): Promise<boolean> {
  const i = query.indexOf('&signature=');
  if (i < 0) return false;
  const data = query.slice(0, i);
  const rest = new URLSearchParams(query.slice(i + 1));
  const sig = rest.get('signature');
  const keyId = rest.get('key_id');
  if (!sig || !keyId) return false;
  const pem = await admobKey(keyId);
  if (!pem) return false;
  return crypto.verify('sha256', Buffer.from(data), pem, Buffer.from(sig.replace(/-/g, '+').replace(/_/g, '/'), 'base64'));
}

// ---------- the weekly leaderboard's prizes ----------
// Once an hour: last week's standings are paid, each account once (a restart cannot pay twice).
function payLastWeek() {
  const now = Date.now();
  const week = weekNumber(now) - 1;
  const rows = standings([...users.values()].map((x) => ({ id: x.id, name: x.name, w: x.wallet })), week);
  let n = 0;
  for (const r of rows) {
    const u = users.get(r.id);
    if (!u || ECONOMY.claimed('leaderboard', `${week}:${u.id}`)) continue;
    const paid = econTx(u, { kind: 'leaderboard', once: [['leaderboard', `${week}:${u.id}`]] }, (w) => payLeaderboard(w, week, r.rank, r.games, now));
    if (paid.ok) { n++; pingUser(u.id, 'wallet'); }
  }
  if (n) { console.log(`leaderboard: week ${week} paid to ${n} players`); saveUsers(); }
}

function auth(req: Request, res: Response, next: NextFunction) {
  const token = (req.headers.authorization ?? '').replace(/^Bearer /, '');
  const u = byToken.get(token);
  // only accounts confirmed by an e-mail code can play. signedOut tells the app that this saved sign-in is
  // really gone (deleted account, new password, admin's sign-out): only then does it forget the token. Any other
  // 401 (a wrong password, or a proxy / hotel Wi-Fi page that answers 401) keeps the player signed in.
  if (!u || !u.email) return void res.status(401).json({ error: 'Qeydiyyat lazımdır — hesabına daxil ol', signedOut: true });
  if (u.banned) return void res.status(403).json({ error: 'Hesabın bloklanıb' });
  touch(u);
  linkInstallation(req, u);
  (req as AuthedRequest).user = u;
  next();
}

// The app sends its installation id (X-Installation-Id) while the admin collects analytics: the account is linked to
// that installation (at most every 10 minutes per pair). Older links stay: the history of who used it is kept.
const linkedRecently = new Map<string, number>();
function linkInstallation(req: Request, u: User) {
  const inst = req.get('X-Installation-Id');
  if (!inst || !ANALYTICS.collecting()) return;
  const k = `${inst}:${u.id}`;
  const now = Date.now();
  if ((linkedRecently.get(k) ?? 0) > now - 10 * 60_000) return;
  if (linkedRecently.size > 50_000) linkedRecently.clear();
  linkedRecently.set(k, now);
  try { ANALYTICS.linkAccount(inst, u.id, 'seen', now); } catch (e) { console.error('analytics: link failed', e); }
}

const bad = (res: Response, msg: string, code = 400) => void res.status(code).json({ error: msg });
/** an e-mail check failed: the template and its parameters, the app fills them in after translating */
const badEmail = (res: Response, v: EmailVerdict) => void res.status(400).json({ error: v.error, params: v.params });
/** codes mailed from one IP: 8 an hour (tests on one machine send more) */
const codeIpOk = ipLimiter(DEV_SHOW_CODE ? 1000 : 8);
const TOO_MANY_CODES = 'Bu cihazdan çox kod istənilib. 1 saat sonra yenidən cəhd et.';

app.get('/api/health', (_req, res) => void res.json({ ok: true, name: 'Tengri: War of Khans', games: games.size, emailAuth: EMAIL_AUTH || DEV_SHOW_CODE, itch: Boolean(process.env.ITCH_SECRET && process.env.ITCH_GAME_URL) }));

// ---------- accounts: username + e-mail + password, e-mail confirmed by a code ----------

const validUsername = (n: string) => /^[\p{L}\p{N}_.]{3,20}$/u.test(n);
const PASS_MIN = 6;

/** An async route: an error inside answers 500 like in a plain route (express 4 would leave it unhandled) */
const later = (fn: (req: Request, res: Response) => Promise<unknown>) => (req: Request, res: Response, next: NextFunction) => void fn(req, res).catch(next);

type Purpose = 'register' | 'reset' | 'email';
const codeKey = (purpose: Purpose, email: string) => `${purpose}:${email}`;
/** sign-ups waiting for their e-mail code, by e-mail */
const pendingSignups = new Map<string, { username: string; passHash: string; consentVersion: number; minor: boolean; minAge: number; inviteCode?: string }>();

/** Make, store and mail a 6-digit code. Returns an error text, or the dev code / null on success. */
async function sendCode(purpose: Purpose, email: string): Promise<{ error?: string; status?: number; devCode?: string }> {
  if (!EMAIL_AUTH && !DEV_SHOW_CODE) return { error: 'Serverdə e-poçt xidməti qurulmayıb', status: 503 };
  const key = codeKey(purpose, email);
  const old = codes.get(key);
  if (old && Date.now() - old.sentAt < 60_000) return { error: 'Kod artıq göndərilib, 1 dəqiqə sonra yenidən yoxla', status: 429 };
  const code = String(crypto.randomInt(100000, 1000000));
  codes.set(key, { hash: hashCode(key, code), expires: Date.now() + 10 * 60_000, sentAt: Date.now(), tries: 0 });
  if (DEV_SHOW_CODE) return { devCode: code };
  const what = purpose === 'register' ? 'Qeydiyyat kodun' : purpose === 'email' ? 'Yeni e-poçtu təsdiqləmək üçün kodun' : 'Şifrəni yeniləmək üçün kodun';
  try {
    await mailer!.sendMail({
      from: MAIL_FROM,
      replyTo: privacy.email,
      to: email,
      subject: `Tengri — ${what}: ${code}`,
      text: `${what}: ${code}. Kod 10 dəqiqə ərzində etibarlıdır.`,
      html: `<p>${what}:</p><p style="font-size:28px;font-weight:bold;letter-spacing:6px">${code}</p><p>Kod 10 dəqiqə ərzində etibarlıdır.</p>`,
    });
    return {};
  } catch (e) {
    codes.delete(key);
    console.error('SMTP delivery error', e);
    return { error: 'Təsdiq məktubu göndərilmədi — bir az sonra yenidən cəhd et', status: 502 };
  }
}

/** Check a code; deletes it when used up. Returns an error text or null. */
function useCode(purpose: Purpose, email: string, code: string): string | null {
  const key = codeKey(purpose, email);
  const p = codes.get(key);
  if (!p || Date.now() > p.expires) return 'Kodun vaxtı bitib, yenisini istə';
  if (++p.tries > 5) {
    codes.delete(key);
    return 'Çox səhv cəhd oldu, yeni kod istə';
  }
  if (hashCode(key, code) !== p.hash) return 'Kod səhvdir';
  codes.delete(key);
  return null;
}

/** The privacy rules (shared/privacy.json). The app shows the text it was built with and sends that version.
 *  An app from before the newest rules is not shut out: its acceptance counts for what that app does and is kept
 *  as the version it was (consentVersion), so the newer app asks for the new text once the player updates
 *  (Store.needs_privacy). Version 2 is the first one with the age check: a sign-up needs at least that one. */
const PRIVACY_VERSION = privacy.version;
/** the oldest rules a new account can accept: the first version with the age check (13+, a parent under 18) */
const SIGNUP_MIN_VERSION = Math.min(2, PRIVACY_VERSION);
/** The version an app's acceptance counts for. A phone is never told to update to accept the rules
 *  (huseyn, 20 Dec 2026: no forced updates on phones): an app newer than this server counts as this server's
 *  version, and one that sends no usable number counts as version 1 (the newer app asks again after an update). */
const acceptedVersion = (v: unknown) => {
  const n = Math.floor(Number(v) || 0);
  return Math.max(1, Math.min(n, PRIVACY_VERSION));
};
const NEEDS_CONSENT = 'Davam etmək üçün qaydaları qəbul et. Oyunun köhnə versiyasındasansa, oyunu yenilə.';
const consentOf = (u: User) => ({ consentVersion: u.consentVersion ?? 0, consentAt: u.consentAt ?? null, privacyVersion: PRIVACY_VERSION, minAge: MIN_AGE });

/**
 * The age check. A new account needs privacy.accountAge (16) in every country. An account that already exists keeps
 * the minimum age of its country (privacy.ageByCountry, e.g. 16 in Germany, 14 in Korea; 13 elsewhere:
 * privacy.minAge): accepting the rules again never deletes a player who was old enough at sign-up. The country is the stricter of the IP's country
 * (local GeoLite2) and the device's region the app sends; when neither is known, privacy.unknownCountryAge (16).
 * Under 18 (privacy.adultAge) a parent or legal guardian must agree. The app asks the birth year and month on a
 * neutral picker; the server works out the age and keeps only the answer (minor or not) and which minimum age
 * applied, never the date or the country. The day is not asked, so the birth month itself counts as "not yet".
 */
const MIN_AGE: number = privacy.minAge;
const ACCOUNT_AGE: number = privacy.accountAge;
const UNKNOWN_COUNTRY_AGE: number = privacy.unknownCountryAge;
const AGE_BY_COUNTRY: Record<string, number> = privacy.ageByCountry;
const ADULT_AGE: number = privacy.adultAge;
const UNDER_MIN_AGE = 'Hesab yalnız {age} yaşdan yuxarı oyunçular üçündür';
const NEEDS_BIRTH = 'Doğum ilini və ayını seç';
const NEEDS_PARENT = '18 yaşın tamam deyilsə, valideyninin və ya qanuni nümayəndənin razılığı lazımdır';
const isCountry = (c: string) => /^[A-Z]{2}$/.test(c) && c !== 'XX' && c !== 'T1' && c !== 'ZZ';
/** the minimum age for this request: accountAge for a new account; for an account that exists, the strictest of the
 *  IP's country and the device's region */
function minAgeFor(req: Request, existing: boolean): number {
  if (!existing) return Math.max(ACCOUNT_AGE, countryAge(req));
  return countryAge(req);
}
function countryAge(req: Request): number {
  const known = [countryOf(req), String(req.body?.country ?? '').toUpperCase()].filter(isCountry);
  if (!known.length) return UNKNOWN_COUNTRY_AGE;
  return Math.max(...known.map((c) => AGE_BY_COUNTRY[c] ?? MIN_AGE));
}
type AgeAnswer = { error: string; under?: boolean; minAge: number; minor?: undefined } | { error?: undefined; minor: boolean; minAge: number };
function ageOf(req: Request, existing = false, now = new Date()): AgeAnswer {
  const body = req.body as Record<string, unknown> | undefined;
  const minAge = minAgeFor(req, existing);
  const y = Math.floor(Number(body?.birthYear));
  const m = Math.floor(Number(body?.birthMonth));
  const year = now.getUTCFullYear();
  if (!(y >= year - 120 && y <= year) || !(m >= 1 && m <= 12)) return { error: NEEDS_BIRTH, minAge };
  const months = year * 12 + now.getUTCMonth() - (y * 12 + m - 1);
  if (months <= minAge * 12) return { error: UNDER_MIN_AGE, under: true, minAge };
  const minor = months <= ADULT_AGE * 12;
  if (minor && body?.parentConsent !== true) return { error: NEEDS_PARENT, minAge };
  return { minor, minAge };
}
const ageRefusal = (a: { error: string; under?: boolean; minAge: number }) => ({ error: a.error, params: { age: a.minAge }, underAge: a.under === true, minAge: a.minAge });
// The minimum age that applies to this player (the app asks first, so its form and warnings name the same age)
app.get('/api/age', (req, res) => {
  req.body = { country: String(req.query.country ?? '') };
  const token = String(req.headers.authorization ?? '').replace(/^Bearer /, '');
  res.json({ minAge: minAgeFor(req, token !== '' && byToken.has(token)), adultAge: ADULT_AGE });
});
/** the answer of the age check, written on the account */
function setAge(u: User, minor: boolean, minAge: number) {
  u.ageCheckedAt = Date.now();
  u.minor = minor;
  u.minAgeApplied = minAge;
  if (minor) u.parentConsentAt = u.ageCheckedAt;
  else delete u.parentConsentAt;
}
const session = (u: User) => ({ token: u.token, user: { id: u.id, name: u.name, email: u.email, ...consentOf(u) } });

// Sign-up step 1: username, e-mail, password -> a code is mailed
app.post('/api/auth/register', later(async (req, res) => {
  const username = String(req.body?.username ?? '').trim();
  const email = normEmail(req.body?.email);
  const password = String(req.body?.password ?? '');
  // the box «Qaydaları oxudum və qəbul edirəm»: the app sends the version of the rules the player accepted
  // (an app newer than the server sends a higher version: it showed at least this server's text)
  const sent = Math.floor(Number(req.body?.consentVersion) || 0);
  const consentVersion = Math.min(sent, PRIVACY_VERSION);
  if (!validUsername(username)) return bad(res, 'İstifadəçi adı 3–20 simvol olmalıdır: hərf, rəqəm, _ və ya .');
  if (!validEmail(email)) return bad(res, 'E-poçt ünvanı düzgün deyil');
  if (password.length < PASS_MIN) return bad(res, `Şifrə ən azı ${PASS_MIN} simvol olmalıdır`);
  if (byEmail.has(email)) return bad(res, 'Bu e-poçtla artıq hesab var — daxil ol', 409);
  const taken = byUsername.get(username.toLowerCase());
  if (taken) return bad(res, 'Bu istifadəçi adı artıq tutulub', 409);
  const v = await checkEmail(email, !DEV_SHOW_CODE);
  if (v.error) return badEmail(res, v);
  if (consentVersion < SIGNUP_MIN_VERSION) return bad(res, NEEDS_CONSENT);
  // a friend's invite code (optional): checked now, used when the account is made
  const rawInvite = String(req.body?.inviteCode ?? '').trim();
  const inviteCode = rawInvite ? normInviteCode(rawInvite) : undefined;
  if (rawInvite && (!inviteCode || !byInviteCode.get(inviteCode) || byInviteCode.get(inviteCode)!.banned)) return bad(res, 'Bu dəvət kodu tapılmadı');
  // under the minimum age nothing is kept and no code is mailed
  const age = ageOf(req);
  if (age.error !== undefined) return void res.status(400).json(ageRefusal(age));
  if (!codeIpOk(String(req.ip ?? ''))) return bad(res, TOO_MANY_CODES, 429);
  const r = await sendCode('register', email);
  if (r.error) return bad(res, r.error, r.status);
  pendingSignups.set(email, { username, passHash: await hashPassword(password), consentVersion, minor: age.minor, minAge: age.minAge, ...(inviteCode ? { inviteCode } : {}) });
  res.json({ ok: true, devCode: r.devCode });
}));

// Sign-up step 2: the code from the e-mail creates the account
app.post('/api/auth/register/verify', (req, res) => {
  const email = normEmail(req.body?.email);
  const pending = pendingSignups.get(email);
  if (!pending) return bad(res, 'Qeydiyyatı yenidən başla');
  const err = useCode('register', email, String(req.body?.code ?? '').trim());
  if (err) return bad(res, err);
  if (byEmail.has(email) || byUsername.has(pending.username.toLowerCase())) return bad(res, 'Bu ad və ya e-poçt artıq istifadə olunur', 409);
  pendingSignups.delete(email);
  const u: User = {
    id: newId(),
    name: pending.username,
    username: pending.username,
    email,
    passHash: pending.passHash,
    token: crypto.randomBytes(24).toString('base64url'),
    createdAt: Date.now(),
    consentAt: Date.now(),
    consentVersion: pending.consentVersion,
    // new players start from the starter chest, with no free rulers
    freeLevel1: false,
  };
  setAge(u, pending.minor, pending.minAge);
  // the first letter: a welcome (no reward: the free starter chest is in the store)
  sendMail(u, { kind: 'system', key: 'Xoş gəldin, {name}!', bodyKey: 'Tengri yurduna xoş gəldin. Akademiyada oyunu addım-addım öyrən, sonra dostlarınla onlayn döyüşə çıx. Mükafatlar və xəbərlər bura gələcək.', params: { name: pending.username } }, Date.now());
  users.set(u.id, u);
  byToken.set(u.token, u);
  byEmail.set(email, u);
  byUsername.set(u.username!.toLowerCase(), u);
  // the friend's code typed at sign-up: friends at once, the reward after the first online game that counts
  const inviter = pending.inviteCode ? byInviteCode.get(pending.inviteCode) : undefined;
  if (inviter && !redeemBlocker(u, inviter, Date.now())) useInvite(u, inviter, inviteDeviceOf(req));
  saveUsers();
  res.json(session(u));
});

// Login with username or e-mail + password; too many misses lock the login for 15 minutes
const loginFails = new Map<string, { n: number; until: number }>();
/** The account for a username / e-mail + password, or the error to answer (the same lock as the app's sign-in) */
async function passwordLogin(body: Record<string, unknown> | undefined): Promise<User | { error: string; status: number }> {
  const login = String(body?.login ?? '').trim().toLowerCase();
  const password = String(body?.password ?? '');
  const f = loginFails.get(login);
  if (f && f.until > Date.now()) return { error: 'Çox səhv cəhd oldu. 15 dəqiqə sonra yenidən yoxla və ya şifrəni yenilə', status: 429 };
  // the try counts before the password is checked: many tries sent at once must not all get in under the lock
  const n = (f?.n ?? 0) + 1;
  loginFails.set(login, { n: n >= 8 ? 0 : n, until: n >= 8 ? Date.now() + 15 * 60_000 : 0 });
  const u = login.includes('@') ? byEmail.get(login) : byUsername.get(login);
  const stored = u?.passHash;
  // the account may be deleted or get a new password while this one is being checked
  if (!u || !(await checkPassword(password, stored)) || users.get(u.id) !== u || u.passHash !== stored) return { error: 'İstifadəçi adı / e-poçt və ya şifrə səhvdir', status: 401 };
  loginFails.delete(login);
  return u;
}
app.post('/api/auth/login', later(async (req, res) => {
  const u = await passwordLogin(req.body);
  if ('error' in u) return bad(res, u.error, u.status);
  if (u.banned) return bad(res, 'Hesabın bloklanıb', 403);
  touch(u);
  (u.usage ??= {}).logins = (u.usage.logins ?? 0) + 1;
  res.json(session(u));
}));

// Forgotten password: a code to the account's e-mail, then a new password
app.post('/api/auth/reset', async (req, res) => {
  const email = normEmail(req.body?.email);
  if (!validEmail(email)) return bad(res, 'E-poçt ünvanı düzgün deyil');
  if (!byEmail.has(email)) return bad(res, 'Bu e-poçtla hesab yoxdur', 404);
  if (!codeIpOk(String(req.ip ?? ''))) return bad(res, TOO_MANY_CODES, 429);
  const r = await sendCode('reset', email);
  if (r.error) return bad(res, r.error, r.status);
  res.json({ ok: true, devCode: r.devCode });
});

app.post('/api/auth/reset/verify', later(async (req, res) => {
  const email = normEmail(req.body?.email);
  const password = String(req.body?.password ?? '');
  const u = byEmail.get(email);
  if (!u) return bad(res, 'Bu e-poçtla hesab yoxdur', 404);
  if (password.length < PASS_MIN) return bad(res, `Şifrə ən azı ${PASS_MIN} simvol olmalıdır`);
  const err = useCode('reset', email, String(req.body?.code ?? '').trim());
  if (err) return bad(res, err);
  const passHash = await hashPassword(password);
  if (users.get(u.id) !== u) return bad(res, 'Bu e-poçtla hesab yoxdur', 404); // deleted meanwhile
  // a new password also signs out every other device
  byToken.delete(u.token);
  u.token = crypto.randomBytes(24).toString('base64url');
  u.passHash = passHash;
  byToken.set(u.token, u);
  loginFails.delete(email);
  if (u.username) loginFails.delete(u.username.toLowerCase());
  saveUsers();
  res.json(session(u));
}));

// ---------- changing the username or the e-mail (Profil) ----------

// A new username: shown everywhere at once, also in lobbies and running games
app.post('/api/me/username', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const username = String(req.body?.username ?? '').trim();
  if (!validUsername(username)) return bad(res, 'İstifadəçi adı 3–20 simvol olmalıdır: hərf, rəqəm, _ və ya .');
  if (username === u.username) return res.json(session(u));
  const taken = byUsername.get(username.toLowerCase());
  if (taken && taken !== u) return bad(res, 'Bu istifadəçi adı artıq tutulub', 409);
  renameUser(u, username);
  res.json(session(u));
});

/** A new username, shown at once everywhere: lobbies, running games, friends' lists */
function renameUser(u: User, username: string) {
  if (u.username) byUsername.delete(u.username.toLowerCase());
  u.username = username;
  u.name = username;
  byUsername.set(username.toLowerCase(), u);
  for (const g of games.values()) {
    if (g.status === 'over') continue;
    const i = g.seats.findIndex((st) => st.userId === u.id);
    if (i < 0) continue;
    g.seats[i].name = username;
    const pl = g.state?.players[i];
    if (pl) pl.name = username;
    saveGame(g);
    ping(g);
  }
  for (const f of u.friends ?? []) pingUser(f);
  pingUser(u.id);
  saveUsers();
}

/** e-mail changes waiting for the code mailed to the new address, by user id */
const pendingEmails = new Map<string, string>();

// E-mail change step 1: the password and the new address -> a code goes to the new address
app.post('/api/me/email', auth, later(async (req, res) => {
  const u = (req as AuthedRequest).user;
  const email = normEmail(req.body?.email);
  if (!(await checkPassword(String(req.body?.password ?? ''), u.passHash))) return bad(res, 'Şifrə səhvdir', 403);
  if (!validEmail(email)) return bad(res, 'E-poçt ünvanı düzgün deyil');
  if (email === u.email) return bad(res, 'Bu, onsuz da sənin e-poçtundur');
  if (byEmail.has(email)) return bad(res, 'Bu e-poçtla artıq hesab var', 409);
  const v = await checkEmail(email, !DEV_SHOW_CODE);
  if (v.error) return badEmail(res, v);
  if (!codeIpOk(String(req.ip ?? ''))) return bad(res, TOO_MANY_CODES, 429);
  const r = await sendCode('email', email);
  if (r.error) return bad(res, r.error, r.status);
  pendingEmails.set(u.id, email);
  res.json({ ok: true, devCode: r.devCode });
}));

// E-mail change step 2: the code from the new address switches the account over to it
app.post('/api/me/email/verify', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const email = pendingEmails.get(u.id);
  if (!email) return bad(res, 'E-poçt dəyişməyi yenidən başla');
  const err = useCode('email', email, String(req.body?.code ?? '').trim());
  if (err) return bad(res, err);
  if (byEmail.has(email)) return bad(res, 'Bu e-poçtla artıq hesab var', 409);
  pendingEmails.delete(u.id);
  if (u.email) byEmail.delete(u.email);
  u.email = email;
  byEmail.set(email, u);
  saveUsers();
  res.json(session(u));
});

// ---------- account deletion (Google Play requires it in the app and on the web) ----------

/**
 * Forget a user: login data is erased; in running games their empire is handed to the computer.
 * Every unfinished game they sit in counts, also the ones that left RAM (gamesOf loads them back from disk).
 * Finished games keep the result, but the seat is renamed "Silinmiş oyunçu" (no name stays after deletion).
 */
function deleteUser(u: User) {
  for (const g0 of gamesOf(u.id)) {
    // a finished game keeps its result, but not the name: the seat becomes "Silinmiş oyunçu" there too
    const g = g0.status === 'over' ? getGame(g0.id) : g0;
    if (!g) continue;
    const i = g.seats.findIndex((st) => st.userId === u.id);
    if (i < 0) continue;
    if (g.status === 'over') {
      g.seats[i] = { ...g.seats[i], userId: `deleted-${crypto.randomBytes(6).toString('hex')}`, name: 'Silinmiş oyunçu' };
      const pl = g.state?.players[i];
      if (pl) pl.name = 'Silinmiş oyunçu';
      saveGame(g);
      continue;
    }
    if (g.status === 'lobby') {
      g.seats.splice(i, 1);
      if (!g.seats.length) {
        games.delete(g.id);
        removeGameFile(g.id);
        continue;
      }
      if (g.hostId === u.id) g.hostId = g.seats[0].userId;
      // their quick messages go with them
      if (g.talk) g.talk = g.talk.filter((t) => t.userId !== u.id);
    } else {
      g.seats[i] = { ...g.seats[i], userId: `deleted-${crypto.randomBytes(6).toString('hex')}`, name: 'Silinmiş oyunçu' };
      const pl = g.state?.players[i];
      if (pl) {
        pl.isAI = true;
        pl.name = 'Silinmiş oyunçu';
      }
      delete g.orders[`p${i}`];
    }
    saveGame(g);
    ping(g);
    maybeResolve(g);
  }
  // forget the account in everyone's friend lists
  for (const o of users.values()) {
    const had = [o.friends, o.friendIn, o.friendOut].some((l) => l?.includes(u.id));
    o.friends = o.friends?.filter((x) => x !== u.id);
    o.friendIn = o.friendIn?.filter((x) => x !== u.id);
    o.friendOut = o.friendOut?.filter((x) => x !== u.id);
    o.invites = o.invites?.filter((x) => x.from !== u.id);
    if (had) pingUser(o.id);
  }
  ECONOMY.forget(u.id);
  ANALYTICS.forgetUser(u.id);
  users.delete(u.id);
  byToken.delete(u.token);
  if (u.email) {
    byEmail.delete(u.email);
    // e-mail codes still waiting (sign-up, password reset, new address) no longer lead anywhere
    for (const purpose of ['register', 'reset', 'email'] as const) codes.delete(codeKey(purpose, u.email));
  }
  if (u.username) byUsername.delete(u.username.toLowerCase());
  if (u.inviteCode) byInviteCode.delete(u.inviteCode);
  forgetInReports(u.id);
  if (forgetInComplaints(complaints, u.id)) void saveComplaints();
  for (const ws of sockets.get(u.id) ?? []) ws.close(4001, 'deleted');
  sockets.delete(u.id);
  saveUsers();
}

// from the app: signed in, confirm with the password
app.post('/api/me/delete', auth, later(async (req, res) => {
  const u = (req as AuthedRequest).user;
  if (!(await checkPassword(String(req.body?.password ?? ''), u.passHash))) return bad(res, 'Şifrə səhvdir', 401);
  if (users.get(u.id) === u) deleteUser(u); // not twice when the button was pressed twice
  res.json({ ok: true });
}));

// from the web page: username / e-mail + password
app.post('/api/auth/delete', later(async (req, res) => {
  const u = await passwordLogin(req.body);
  if ('error' in u) return bad(res, u.error, u.status);
  deleteUser(u);
  res.json({ ok: true });
}));

// ---------- a copy of the player's data (GDPR art. 15 and 20, CCPA "right to know", KVKK m.11, LGPD art. 18) ----------

/** Everything the server keeps about an account, as one JSON the player can read or take elsewhere.
 *  Login secrets (password hash, sign-in token, purchase tokens) stay out: they are not "about" the player. */
function exportOf(u: User) {
  const nameOf = (id: string) => users.get(id)?.name ?? '';
  const games = gamesOf(u.id).map((g) => {
    const i = g.seats.findIndex((s) => s.userId === u.id);
    return { id: g.id, code: g.code, status: g.status, createdAt: g.createdAt, endedAt: g.endedAt, civId: g.seats[i]?.civId, round: g.state?.round, players: g.seats.length };
  });
  return {
    exportedAt: new Date().toISOString(),
    game: 'Tengri: War of Khans',
    controller: { name: privacy.owner, email: privacy.email },
    account: {
      id: u.id, username: u.username, email: u.email, createdAt: u.createdAt, lastSeen: u.lastSeen ?? null, banned: !!u.banned,
      consentVersion: u.consentVersion ?? 0, consentAt: u.consentAt ?? null,
      ageCheckedAt: u.ageCheckedAt ?? null, minorAtCheck: u.minor ?? null, parentConsentAt: u.parentConsentAt ?? null, minAgeApplied: u.minAgeApplied ?? null,
    },
    friends: (u.friends ?? []).map(nameOf),
    friendRequestsIn: (u.friendIn ?? []).map(nameOf),
    friendRequestsOut: (u.friendOut ?? []).map(nameOf),
    gameInvites: (u.invites ?? []).map((x) => ({ gameId: x.gameId, from: nameOf(x.from), at: x.at })),
    friendInvite: { code: u.inviteCode ?? null, invitedBy: u.invitedBy ? { name: nameOf(u.invitedBy.id), at: u.invitedBy.at, result: u.invitedBy.result ?? null } : null, invited: u.invitedCount ?? 0, rewarded: u.invitesRewarded ?? 0 },
    owned: u.owned ?? [],
    premium: !!u.premium,
    purchases: (u.purchases ?? []).map((x) => ({ productId: x.productId, at: x.at, store: x.store ?? 'play', verified: x.verified, refunded: x.revoked ?? null })),
    gifts: (u.gifts ?? []).map((x) => ({ civId: x.civId, levels: x.levels, at: x.at })),
    usage: u.usage ?? {},
    integrityCheck: u.integrity ?? null,
    achievements: u.ach ?? null,
    qut: u.wallet ?? null,
    notificationPhones: (u.push ?? []).map((d) => ({ token: d.token, language: d.lang, turn: d.turn, news: d.news, at: d.at })),
    mail: (u.mail ?? []).map((m) => ({ at: m.at, kind: m.kind, title: m.title ?? m.key, qut: m.qut ?? 0, read: !!m.read, claimed: !!m.claimed })),
    qutLedger: ECONOMY.ledgerAll(u.id).map((r) => ({ at: r.at, kind: r.kind, delta: r.delta, balance: r.balance, note: r.note })),
    // installations this account used, its app sessions and app events (only while analytics collection is on)
    devicesAndSessions: ANALYTICS.exportUser(u.id),
    onlineGames: games,
    reportsFiled: reports.filter((r) => r.reporterId === u.id).map((r) => ({ at: r.at, about: r.targetName, reason: r.reason, note: r.note, status: r.status })),
    complaintsFiled: complaintsOf(complaints, u.id).map((c) => ({ at: c.at, category: c.category, text: c.text, status: c.status, answers: c.replies })),
  };
}
const sendExport = (res: Response, u: User) => {
  res.setHeader('Content-Disposition', `attachment; filename="tengri-data-${u.username ?? u.id}.json"`);
  res.type('application/json').send(JSON.stringify(exportOf(u), null, 2));
};
app.get('/api/me/export', auth, (req, res) => sendExport(res, (req as AuthedRequest).user));
// from the web page /my-data: username / e-mail + password
app.post('/api/auth/export', later(async (req, res) => {
  const u = await passwordLogin(req.body);
  if ('error' in u) return bad(res, u.error, u.status);
  sendExport(res, u);
}));

const PAGE = (title: string, body: string) => `<!doctype html><html lang="az"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title>
<style>body{font-family:system-ui,sans-serif;background:#1b1410;color:#f4e9d8;max-width:720px;margin:0 auto;padding:24px;line-height:1.6}h1,h2{color:#e8b64c}a{color:#e8b64c}input,button{font:inherit;padding:10px;border-radius:8px;border:1px solid #5b4a3c;width:100%;box-sizing:border-box;margin:6px 0}button{background:#c0392b;color:#fff;border:0;cursor:pointer}#msg{margin-top:12px}</style></head><body>${body}</body></html>`;

app.get('/delete-account', (_req, res) => {
  res.type('html').send(
    PAGE(
      'Hesabı sil — Tengri: War of Khans',
      `<h1>Hesabı sil</h1><p>Tengri: War of Khans hesabını və ona aid məlumatları (istifadəçi adı, e-poçt, şifrə) silmək üçün daxil ol. Davam edən online oyunlarda imperiyan kompüterə verilir. Bu əməliyyat geri qaytarılmır.</p>
<p><i>Delete your Tengri: War of Khans account and its data (username, e-mail, password). Running online games are handed to the computer. This cannot be undone.</i></p>
<form id="f"><input name="login" placeholder="İstifadəçi adı və ya e-poçt" required><input name="password" type="password" placeholder="Şifrə" required><button>Hesabı həmişəlik sil</button></form><div id="msg"></div>
<script>document.getElementById('f').onsubmit=async(e)=>{e.preventDefault();const d=Object.fromEntries(new FormData(e.target));const r=await fetch(location.pathname.replace(/delete-account$/,'api/auth/delete'),{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d)});const j=await r.json().catch(()=>({}));document.getElementById('msg').textContent=r.ok?'Hesab silindi. / Account deleted.':(j.error||'Xəta');};</script>`,
    ),
  );
});

// The site notice (Turkey 5651 art. 3 "künye", EU DSA art. 11–12, Germany DDG §5 style): who runs the game and how to
// reach them. The same owner, e-mail and address as the privacy rules (shared/privacy.json).
app.get('/contact', (_req, res) => {
  const p = privacy as typeof privacy & { address?: string; website?: string };
  const block = (h: string, owner: string, mail: string, addr: string, report: string, langs: string) => `<h2>${h}</h2><p>${owner}: <b>${esc(p.owner)}</b><br>${mail}: <a href="mailto:${esc(p.email)}">${esc(p.email)}</a>${p.address ? `<br>${addr}: ${esc(p.address)}` : ''}</p><p>${report}</p><p>${langs}</p>`;
  res.type('html').send(PAGE('Əlaqə — Tengri: War of Khans', `<h1>Tengri: War of Khans</h1>`
    + block('Əlaqə və künye', 'Oyunu hazırlayan və məlumatlara cavabdeh şəxs', 'E-poçt', 'Ünvan', 'Oyunçu haqqında şikayət: oyunda oyunçunun yanındakı «Şikayət et» düyməsi və ya bu e-poçt. Hüquqi müraciətlər, məlumat sorğuları və səlahiyyətli orqanlar üçün də bu e-poçt işləyir.', 'Müraciət dilləri: azərbaycan, türk, ingilis, rus.')
    + block('İletişim ve künye', 'Oyunu geliştiren ve veri sorumlusu', 'E-posta', 'Adres', 'Oyuncu şikâyeti: oyunda oyuncunun yanındaki «Şikâyet et» düğmesi veya bu e-posta. Hukuki başvurular, veri talepleri ve yetkili makamlar için de bu e-posta kullanılır.', 'Başvuru dilleri: Azerbaycan Türkçesi, Türkçe, İngilizce, Rusça.')
    + block('Contact and site notice', 'Developer and data controller', 'E-mail', 'Address', 'To report a player: the «Report» button next to the player in the game, or this e-mail. Legal notices, data requests and authorities can use this e-mail too.', 'Languages: Azerbaijani, Turkish, English, Russian.')
    + block('Контакты и выходные данные', 'Разработчик и оператор данных', 'Эл. почта', 'Адрес', 'Жалоба на игрока: кнопка «Пожаловаться» рядом с игроком в игре или эта почта. Юридические обращения, запросы о данных и обращения госорганов — тоже на эту почту.', 'Языки: азербайджанский, турецкий, английский, русский.')
    + '<p><a href="privacy">Məxfilik siyasəti / Privacy</a> · <a href="my-data">Məlumatlarım / My data</a> · <a href="delete-account">Hesabı sil / Delete account</a></p>'));
});

// A copy of everything kept about the account, as a JSON file, after signing in with the password
app.get('/my-data', (_req, res) => {
  res.type('html').send(
    PAGE(
      'Məlumatlarım — Tengri: War of Khans',
      `<h1>Məlumatlarımı yüklə</h1><p>Tengri: War of Khans hesabın haqqında saxladığımız bütün məlumatların surətini JSON faylı kimi yüklə: hesab, dostlar, alışlar, nailiyyətlər, oyunlar.</p>
<p><i>Download a copy of everything we keep about your Tengri: War of Khans account, as a JSON file. / Verilerinin bir kopyasını indir. / Скачать копию своих данных.</i></p>
<form id="f"><input name="login" placeholder="İstifadəçi adı və ya e-poçt" required><input name="password" type="password" placeholder="Şifrə" required><button style="background:#2e7d5b">Yüklə / Download</button></form><div id="msg"></div>
<script>document.getElementById('f').onsubmit=async(e)=>{e.preventDefault();const d=Object.fromEntries(new FormData(e.target));const r=await fetch(location.pathname.replace(/my-data$/,'api/auth/export'),{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d)});if(!r.ok){const j=await r.json().catch(()=>({}));document.getElementById('msg').textContent=j.error||'Xəta';return;}const b=await r.blob();const a=document.createElement('a');a.href=URL.createObjectURL(b);a.download='tengri-data.json';a.click();document.getElementById('msg').textContent='Hazırdır. / Done.';};</script>`,
    ),
  );
});

// AdMob's app-ads.txt (the same line as website/app-ads.txt): AdMob reads it from the root of the
// developer website listed on Google Play, so this only counts when that site's root reaches this server.
app.get('/app-ads.txt', (_req, res) => res.type('text/plain').send('google.com, pub-9978462588406677, DIRECT, f08c47fec0942fa0\n'));

// Windows version: the game build the desktop app updates itself from (deploy.sh puts it here)
app.use(
  '/desktop',
  express.static(path.join(DATA_DIR, 'desktop'), {
    setHeaders: (res, file) => {
      if (file.endsWith('version.json')) res.setHeader('Cache-Control', 'no-store');
    },
  }),
);

// Which build players should have. `latest`: the newest main build (godot-dist version.json, put here by
// deploy.sh) — the debug APK from the android-latest release follows it. `android`: the newest build already
// live on Google Play: read from Google itself every few minutes (playTrackWatch below; a build counts only
// after the track has shown it as completed for PLAY_LIVE_HOURS, because the API shows a build still in
// review as completed too: server/play-live.ts), or confirmed by hand in the admin panel.
// Older Play builds show "Yeni versiya var" from `android` when they open (scripts/boot.gd); newer ones ask
// Play itself (in-app updates) and only fall back to `android` when Play cannot be asked.
const APP_VERSION_FILE = path.join(DATA_DIR, 'app-version.json');
const PLAY_LIVE = new PlayLive(
  path.join(DATA_DIR, 'play-live.json'),
  Math.max(0, Number(process.env.PLAY_LIVE_HOURS ?? 72) || 0) * 3600_000,
  (file, text) => { fs.writeFileSync(file + '.tmp', text); fs.renameSync(file + '.tmp', file); },
);
/** what Google Play said last: the build that counts as live, the newest one still waiting
 *  (maybe in review) and since when, or why the track could not be read */
const playAuto: { build: number; pending: number; pendingSince: number; checkedAt: number; error: string; track: string } = {
  build: PLAY_LIVE.build, pending: 0, pendingSince: 0, checkedAt: 0, error: '', track: '',
};
function readBuildFile(file: string): Record<string, unknown> {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')) as Record<string, unknown>; } catch { return {}; }
}
const latestBuild = () => Number(readBuildFile(path.join(DATA_DIR, 'desktop', 'godot', 'version.json')).build) || 0;
const playBuild = () => Math.max(playAuto.build, Number(readBuildFile(APP_VERSION_FILE).android) || 0);
app.get('/api/app-version', (_req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  res.json({ latest: latestBuild(), android: playBuild() });
});

// The website's counters (server/site-counts.ts): totals per day, shown on the admin analytics page «Sayt».
// The site's own script reports a visit and each platform-card click here (a beacon, so the link is not slowed).
const SITE = new SiteCounter((key, now) => {
  try { ANALYTICS.countSite(key, now); } catch (e) { console.error('site counts: write failed', e); }
});
const sitePerIp = limiter(60, 60_000);
app.post('/api/site/hit', (req, res) => {
  // a click from another site, or too many from one address, is answered the same way and not counted
  const ip = String(req.ip ?? '');
  if (req.get('sec-fetch-site') !== 'cross-site' && sitePerIp(ip)) SITE.hit(req.query.k, ip);
  res.setHeader('Cache-Control', 'no-store');
  res.status(204).end();
});

// Playable Godot Web (HTML5) game at /tengriwarofkhans/ (the website's «Web version» card). Without the slash the
// page's own files (index.js, the pack) would be looked for at the root, so that address moves to the slash.
// (Express also matches the address with the slash here: that one goes on to the files below.)
app.get('/tengriwarofkhans', (req, res, next) => {
  const [p, q] = req.originalUrl.split('?');
  if (p.endsWith('/')) return next();
  res.redirect(301, 'tengriwarofkhans/' + (q !== undefined ? '?' + q : ''));
});
app.use(
  '/tengriwarofkhans',
  (req, res, next) => {
    res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
    res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    // the engine fetches the game pack only once it runs in a browser: that is one game started on the website
    if (isWebGameStart(req.method, req.path, req.get('range'))) SITE.hit('web_play', String(req.ip ?? ''));
    next();
  },
  express.static(path.join(DATA_DIR, 'desktop', 'godot', 'web'), {
    redirect: false,
    setHeaders: (res, file) => {
      if (file.endsWith('.html') || file.endsWith('.js')) res.setHeader('Cache-Control', 'no-store');
    },
  }),
);

// a short link to the Windows installer: …/windows. Over GitHub's 100 MB limit for a file in git, so main builds put it
// on the release windows-latest and version.json names that address; an older build kept it next to version.json.
app.get('/windows', (_req, res) => {
  const installer = String(readBuildFile(path.join(DATA_DIR, 'desktop', 'godot', 'version.json')).installer ?? '');
  res.redirect(302, installer.startsWith('https://github.com/') ? installer : 'desktop/godot/Tengri-Setup.exe');
});
// …/mac: the macOS game (a zipped .app over 100 MB, so a GitHub release asset made by CI; not notarized, so the first start is right-click → Open)
app.get('/mac', (_req, res) => res.redirect(302, 'https://github.com/HasanovRamil/Tengri-War-of-Khans/releases/download/mac-latest/Tengri-macOS.zip'));

/** The privacy text (shared/privacy.json, the same text the game shows) as HTML: **bold**, "• " = a list line */
const esc = (t: string) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
function privacyHtml(): string {
  const names: Record<string, string> = { az: 'Azərbaycanca', en: 'English', tr: 'Türkçe', ru: 'Русский' };
  const texts = privacy.texts as Record<string, { title: string; updated: string; intro: string[]; sections: { title: string; paras: string[] }[] }>;
  const line = (t: string) => esc(t).replace(/\*\*(.+?)\*\*/g, '<b>$1</b>');
  const paras = (list: string[]) => {
    let html = '';
    let open = false;
    for (const t of list) {
      const item = t.startsWith('• ');
      if (item && !open) html += '<ul>';
      if (!item && open) html += '</ul>';
      open = item;
      html += item ? `<li>${line(t.slice(2))}</li>` : `<p>${line(t)}</p>`;
    }
    return html + (open ? '</ul>' : '');
  };
  const langs = Object.keys(texts);
  let html = `<p>${langs.map((l) => `<a href="#${l}">${names[l] ?? l}</a>`).join(' · ')}</p>`;
  for (const l of langs) {
    const t = texts[l];
    html += `<section id="${l}" lang="${l}"><h1>${esc(t.title)}</h1><p><i>${esc(t.updated)}</i></p>${paras(t.intro)}`;
    for (const sec of t.sections) html += `<h2>${esc(sec.title)}</h2>${paras(sec.paras)}`;
    html += '</section><hr>';
  }
  return html + '<p><a href="contact">Əlaqə / Contact / İletişim / Контакты</a> · <a href="my-data">Məlumatlarım / My data / Verilerim / Мои данные</a> · <a href="delete-account">Hesabı sil / Delete account / Hesabı sil / Удалить аккаунт</a> · <a href="https://www.maxmind.com">maxmind.com</a></p>';
}

app.get('/privacy', (_req, res) => {
  res.type('html').send(PAGE('Məxfilik siyasəti — Tengri: War of Khans', privacyHtml()));
});
// The terms of use are part of the same rules text (shared/privacy.json: "Terms of Use and Privacy Policy"):
// the website's Terms of Service link opens the same page, so there is one text and nothing new to agree to.
app.get('/terms', (_req, res) => {
  res.type('html').send(PAGE('İstifadə şərtləri və məxfilik siyasəti — Tengri: War of Khans', privacyHtml()));
});

app.get('/api/me', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  // profile numbers: every online game this account sat in (also ones no longer in memory) and its verified offline games
  const { played, won, playing } = profileStats(gamesOf(u.id), u.id, u.ach);
  res.json({ id: u.id, name: u.name, email: u.email, createdAt: u.createdAt, stats: { played, won, playing, friends: u.friends?.length ?? 0 }, owned: u.owned ?? [], premium: hasPremium(u), freeLevel1: u.freeLevel1 !== false, saleHold: SALE_HOLD, ...consentOf(u) });
});

// The player accepted the privacy rules again (a new version, or an account made before the rules existed)
// From version 2 the rules ask the age too: an account under its country's minimum age is deleted (no data is kept about a child under
// the minimum age); the app warns before it sends such a date.
// An older app sends the older version it showed: that is recorded as it is (never lowering a newer acceptance),
// so the player keeps playing and the newer app asks for the new text after an update. Version 1 had no age check,
// so an app that old sends no age and none is asked.
app.post('/api/me/consent', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const version = acceptedVersion(req.body?.version);
  if (version >= 2) {
    const age = ageOf(req, true);
    if (age.error !== undefined) {
      if (!age.under) return void res.status(400).json(ageRefusal(age));
      deleteUser(u);
      return void res.status(401).json({ ...ageRefusal(age), deleted: true, signedOut: true });
    }
    setAge(u, age.minor, age.minAge);
  }
  u.consentAt = Date.now();
  u.consentVersion = Math.max(u.consentVersion ?? 0, version);
  saveUsers();
  res.json({ ok: true, ...consentOf(u) });
});

// ---------- usage (app opens, time in the app, offline games) ----------

app.post('/api/me/session', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = (u.usage ??= {});
  g.sessions = (g.sessions ?? 0) + 1;
  g.lastSession = Date.now();
  usersDirty = true;
  res.json({ ok: true });
});

// the app sends this about once a minute while it is open
app.post('/api/me/ping', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const sec = Math.max(0, Math.min(120, Math.floor(Number(req.body?.seconds) || 0)));
  (u.usage ??= {}).seconds = (u.usage.seconds ?? 0) + sec;
  usersDirty = true;
  res.json({ ok: true });
});

// ---------- app analytics (installations, sessions, events): server/analytics.ts ----------
// The app asks /api/t/config first and sends nothing while collection is off (the admin's switch; the privacy
// policy has to describe it before it is turned on). A batch: { installationId, sessionId, device, events[] }.
// Sign-in is optional (an anonymous installation counts too); events are stored once per installation + event id.
const eventsPerIp = limiter(120, 60_000);
/** an error code for staff tools and the app's background requests (never shown to players, so not translated) */
const errCode = (error: string) => ({ error });
const eventsPerInstallation = limiter(30, 60_000);
app.get('/api/t/config', (_req, res) => void res.json({ collect: ANALYTICS.collecting(), heartbeatSeconds: 60, maxBatch: 100 }));
app.post('/api/t/events', (req, res) => {
  if (!ANALYTICS.collecting()) return void res.json({ ok: true, collect: false, accepted: 0 });
  if (!eventsPerIp(String(req.ip)) || !eventsPerInstallation(String(req.body?.installationId ?? ''))) return void res.status(429).json(errCode('rate_limited'));
  const u = userOf(req);
  let r: ReturnType<typeof ANALYTICS.ingest>;
  try { r = ANALYTICS.ingest(req.body ?? {}, { userId: u?.id, country: countryOf(req) || undefined }); }
  catch (e) { console.error('analytics: ingest failed', e); return void res.status(500).json(errCode('failed')); }
  if ('error' in r) return void res.status(400).json({ error: r.error });
  res.json({ ok: true, collect: true, ...r });
});

app.post('/api/me/offline-game', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  (u.usage ??= {}).offlineGames = (u.usage.offlineGames ?? 0) + 1;
  usersDirty = true;
  res.json({ ok: true });
});

// ---------- store: Google Play purchases ----------
// With GOOGLE_PLAY_PACKAGE and GOOGLE_SERVICE_ACCOUNT_FILE (a service-account JSON with access to the
// Play Console) every purchase token is checked with Google. Without them a purchase is accepted and
// marked verified: false (the admin panel shows it).
const PLAY_PACKAGE = process.env.GOOGLE_PLAY_PACKAGE ?? '';
const PLAY_SA_FILE = process.env.GOOGLE_SERVICE_ACCOUNT_FILE ?? '';
const googleTokens = new Map<string, { value: string; until: number }>();
const PLAY_SCOPE = 'https://www.googleapis.com/auth/androidpublisher https://www.googleapis.com/auth/playintegrity';

const playAccessToken = () => googleAccessToken(PLAY_SCOPE);
async function googleAccessToken(scope: string): Promise<string> {
  const kept = googleTokens.get(scope);
  if (kept && kept.until > Date.now() + 60_000) return kept.value;
  const sa = JSON.parse(fs.readFileSync(PLAY_SA_FILE, 'utf8')) as { client_email: string; private_key: string; token_uri?: string };
  const now = Math.floor(Date.now() / 1000);
  const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = b64({ alg: 'RS256', typ: 'JWT' });
  const claim = b64({ iss: sa.client_email, scope, aud: sa.token_uri ?? 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 });
  const sig = crypto.createSign('RSA-SHA256').update(`${head}.${claim}`).sign(sa.private_key).toString('base64url');
  const r = await fetch(sa.token_uri ?? 'https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claim}.${sig}` }),
  });
  const j = (await r.json()) as { access_token?: string; expires_in?: number };
  if (!j.access_token) throw new Error('Google token');
  googleTokens.set(scope, { value: j.access_token, until: Date.now() + (j.expires_in ?? 3600) * 1000 });
  return j.access_token;
}

// ---------- phone notifications (server/push.ts) ----------
// Firebase Cloud Messaging of the Firebase project "tengri-war-of-khans". The Play service account may send through
// it (role "Firebase Cloud Messaging API Admin" there). FCM_PROJECT_ID="" switches the notifications off.
// FCM_TEST_BASE: tests send to their own address, without Google.
const FCM_TEST_BASE = process.env.FCM_TEST_BASE ?? '';
const PUSH = new Push({
  project: PLAY_SA_FILE || FCM_TEST_BASE ? process.env.FCM_PROJECT_ID ?? 'tengri-war-of-khans' : '',
  accessToken: () => (FCM_TEST_BASE ? Promise.resolve('test') : googleAccessToken('https://www.googleapis.com/auth/firebase.messaging')),
  base: FCM_TEST_BASE || undefined,
  onDropped: () => saveUsers(),
});
const NUDGES = new Nudges();
/** Tell the players this round waits for, when their app is closed: once per game until they open it again */
function nudgeTurn(g: Game) {
  if (!PUSH.on || g.status !== 'playing' || !g.state) return;
  const round = g.state.round;
  for (const pid of waitingFor(g)) {
    const u = users.get(g.seats[Number(pid.slice(1))]?.userId ?? '');
    if (!u || online(u.id) || !devicesFor(u, 'turn').length || !NUDGES.first(u.id, g.id)) continue;
    void PUSH.send(u, 'turn', turnText(round), { game: g.id }, `turn-${g.id}`);
  }
}
// the app after the player allowed notifications (and when the language or a switch changes)
app.post('/api/push/device', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const d = deviceFrom(req.body, Date.now());
  if (!d) return bad(res, 'Əməliyyat səhvdir');
  registerPhone(users.values(), u, d);
  saveUsers();
  res.json({ ok: true });
});
// signing out, or notifications switched off
app.post('/api/push/forget', auth, (req, res) => {
  if (forgetPhone((req as AuthedRequest).user, String(req.body?.token ?? ''))) saveUsers();
  res.json({ ok: true });
});

// ---------- the newest build on Google Play (for the in-game update notice) ----------
// Every PLAY_CHECK_MINUTES (default 10) the server opens a read-only edit, reads the release track
// (PLAY_UPDATE_TRACK, default production) and throws the edit away. Only "completed" releases count:
// a staged rollout or a draft would tell players about an update Play does not offer them yet. And a completed
// one only after PLAY_LIVE_HOURS: until Google's review ends it is "completed" in the API but not on Play.
const PLAY_TRACK = process.env.PLAY_UPDATE_TRACK || 'production';
const PLAY_API = process.env.PLAY_API_BASE || 'https://androidpublisher.googleapis.com'; // a test may point it elsewhere

async function readPlayTrack(): Promise<void> {
  playAuto.track = PLAY_TRACK;
  if (!PLAY_PACKAGE || !PLAY_SA_FILE) { playAuto.error = 'Google Play açarı qurulmayıb'; return; }
  const base = `${PLAY_API}/androidpublisher/v3/applications/${encodeURIComponent(PLAY_PACKAGE)}/edits`;
  try {
    const headers = { Authorization: `Bearer ${await playAccessToken()}` };
    const e = await fetch(base, { method: 'POST', headers });
    const edit = (await e.json().catch(() => ({}))) as { id?: string; error?: { message?: string } };
    if (!e.ok || !edit.id) throw new Error(`edits.insert ${e.status}: ${edit.error?.message ?? ''}`);
    try {
      const t = await fetch(`${base}/${encodeURIComponent(edit.id)}/tracks/${encodeURIComponent(PLAY_TRACK)}`, { headers });
      const track = (await t.json().catch(() => ({}))) as PlayTrack & { error?: { message?: string } };
      if (!t.ok) throw new Error(`tracks.get ${t.status}: ${track.error?.message ?? ''}`);
      playAuto.build = PLAY_LIVE.update(track, Date.now());
      const p = PLAY_LIVE.pending;
      playAuto.pending = p.build;
      playAuto.pendingSince = p.since;
      playAuto.error = '';
    } finally {
      await fetch(`${base}/${encodeURIComponent(edit.id)}`, { method: 'DELETE', headers }).catch(() => undefined);
    }
  } catch (err) {
    playAuto.error = String((err as Error).message ?? err).slice(0, 300);
    console.warn('Play track check:', playAuto.error);
  }
  playAuto.checkedAt = Date.now();
}

function playTrackWatch(): void {
  if (!PLAY_PACKAGE || !PLAY_SA_FILE) { playAuto.error = 'Google Play açarı qurulmayıb'; return; }
  const minutes = Math.max(1, Number(process.env.PLAY_CHECK_MINUTES) || 10);
  void readPlayTrack();
  setInterval(() => void readPlayTrack(), minutes * 60_000).unref();
}

/** true = paid, false = not a real purchase, undefined = cannot check (not configured) */
async function verifyPlayPurchase(productId: string, token: string): Promise<boolean | undefined> {
  if (!PLAY_PACKAGE || !PLAY_SA_FILE) return undefined;
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(PLAY_PACKAGE)}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`;
  const r = await fetch(url, { headers: { Authorization: `Bearer ${await playAccessToken()}` } });
  if (!r.ok) return false;
  const j = (await r.json()) as { purchaseState?: number; orderId?: string };
  if (j.orderId) playOrderIds.set(token, j.orderId);
  return j.purchaseState === 0;
}
/** the Play order id of each token verified since the start (kept on the purchase for the Orders API) */
const playOrderIds = new Map<string, string>();

// ---------- purchase records for the admin analytics (server/analytics.ts) ----------
// The list price is the catalogue's (shared/store.json), in USD: an estimate until Google's order is read.
function catalogPrice(productId: string, market?: 'world' | 'az' | 'high'): CatalogPrice | undefined {
  const m = market ?? 'world';
  const pack = parseQutPack(productId);
  if (pack) return { usd: m === 'az' ? Math.max(0.3, Math.round(pack.usd * 50) / 100) : m === 'high' ? Math.round(pack.usd * 150) / 100 : pack.usd, market: m };
  const p = parseProduct(productId) ?? parseItchExternalId(productId)?.product;
  return p ? { usd: listPrice(p, m), market: m } : undefined;
}
/** Bring the account's purchases into the analytics record (new ones added, refunds marked). Idempotent. */
function recordPurchases(u: User) {
  for (const x of u.purchases ?? []) {
    try {
      ANALYTICS.upsertPurchase({ userId: u.id, store: x.store ?? 'play', productId: x.productId, token: x.token, at: x.at, verified: x.verified, refundedAt: x.revoked, orderId: x.orderId, market: x.market }, catalogPrice(x.productId, x.market));
    } catch (e) { console.error('analytics: purchase record failed', e); }
  }
}

// A purchase accepted while Google could not be asked (no service account yet) is kept as unverified. Once Google can
// be asked, it is asked again: at the start, every 30 minutes, and from the admin panel's button. Only a "paid" answer
// changes anything (unverified → verified); the player's rulers and Qut are never touched here.
interface RecheckResult { checked: number; verified: number; notPaid: number; notFound: number; left: number }
const PLAY_ON = !!(PLAY_PACKAGE && PLAY_SA_FILE);
let recheckRun: Promise<RecheckResult> | undefined;
function recheckPlayPurchases(): Promise<RecheckResult> {
  // one run at a time: a click during the timer's run waits for the same answer
  recheckRun ??= recheckPlayNow().finally(() => { recheckRun = undefined; });
  return recheckRun;
}
async function recheckPlayNow(): Promise<RecheckResult> {
  const out: RecheckResult = { checked: 0, verified: 0, notPaid: 0, notFound: 0, left: 0 };
  if (!PLAY_ON) return out;
  const open: { u: User; x: NonNullable<User['purchases']>[number] }[] = [];
  for (const u of users.values()) for (const x of u.purchases ?? []) if ((x.store ?? 'play') === 'play' && !x.verified && !x.revoked) open.push({ u, x });
  open.sort((a, b) => b.x.at - a.x.at);
  try {
    for (const { u, x } of open.slice(0, 100)) {
      const url = `${PLAY_API}/androidpublisher/v3/applications/${encodeURIComponent(PLAY_PACKAGE)}/purchases/products/${encodeURIComponent(x.productId)}/tokens/${encodeURIComponent(x.token)}`;
      const r = await fetch(url, { headers: { Authorization: `Bearer ${await playAccessToken()}` }, signal: AbortSignal.timeout(15_000) });
      // Google does not know this token; any other failure (no permission, Google down) says nothing about the purchase
      if (r.status === 400 || r.status === 404 || r.status === 410) { out.checked++; out.notFound++; continue; }
      if (!r.ok) throw new Error(`purchases.products.get ${r.status}`);
      const j = (await r.json()) as { purchaseState?: number; orderId?: string };
      out.checked++;
      if (j.purchaseState !== 0) { out.notPaid++; continue; }
      x.verified = true;
      if (j.orderId && !x.orderId) x.orderId = j.orderId;
      out.verified++;
      recordPurchases(u);
    }
  } finally {
    if (out.verified) saveUsers();
  }
  out.left = open.length - out.verified;
  return out;
}
const recheckQuietly = () => void recheckPlayPurchases().catch((e) => console.error('Play recheck failed', e));
setTimeout(recheckQuietly, 30_000).unref();
setInterval(recheckQuietly, 30 * 60_000).unref();

// Google's order for each Play purchase (total, tax, the developer's revenue): GOOGLE_PLAY_PACKAGE and the service
// account, with "View financial data" in Play Console. PLAY_ORDERS_API=0 turns it off.
const ORDERS_ON = !!(PLAY_PACKAGE && PLAY_SA_FILE) && process.env.PLAY_ORDERS_API !== '0';
async function playOrderIdOf(productId: string, token: string): Promise<string | undefined> {
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(PLAY_PACKAGE)}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`;
  const r = await fetch(url, { headers: { Authorization: `Bearer ${await playAccessToken()}` } });
  if (!r.ok) return undefined;
  return ((await r.json()) as { orderId?: string }).orderId;
}
async function readPlayOrders(): Promise<void> {
  if (!ORDERS_ON) return;
  const byHash = new Map<string, { u: User; x: NonNullable<User['purchases']>[number] }>();
  for (const u of users.values()) for (const x of u.purchases ?? []) if ((x.store ?? 'play') === 'play') byHash.set(sha256(`play:${x.token}`), { u, x });
  for (const p of ANALYTICS.ordersToCheck(50)) {
    const hit = byHash.get(p.tokenHash);
    if (!hit) continue;
    try {
      const orderId = p.orderId ?? hit.x.orderId ?? (await playOrderIdOf(hit.x.productId, hit.x.token));
      if (!orderId) { ANALYTICS.setOrder('play', hit.x.token, { state: 'NO_ORDER_ID' }); continue; }
      if (!hit.x.orderId) { hit.x.orderId = orderId; usersDirty = true; recordPurchases(hit.u); }
      const o = await fetchPlayOrder(PLAY_PACKAGE, orderId, await playAccessToken());
      ANALYTICS.setOrder('play', hit.x.token, o ?? { state: 'NOT_FOUND' });
    } catch (e) {
      console.error('Play orders: read failed (does the service account have "View financial data"?)', e);
      return;
    }
  }
}
setTimeout(() => void readPlayOrders(), 2 * 60_000);
setInterval(() => void readPlayOrders(), 30 * 60_000);

// ---------- refunds: take back what Google paid back ----------
// Google sends no message when a one-time product is refunded or charged back, so every few hours we
// read the Voided Purchases list (the last 30 days, the most Google keeps) and take the levels of each
// refunded purchase off the account. Needs the same service account as the purchase check.
const VOIDED_EVERY_MS = 6 * 3600_000;

async function voidedPlayPurchases(): Promise<{ purchaseToken: string; voidedTimeMillis?: string }[]> {
  const out: { purchaseToken: string; voidedTimeMillis?: string }[] = [];
  const startTime = Date.now() - 30 * 24 * 3600_000 + 60_000;
  let page = '';
  for (let i = 0; i < 50; i++) {
    const q = new URLSearchParams({ startTime: String(startTime), maxResults: '1000', type: '0' });
    if (page) q.set('token', page);
    const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(PLAY_PACKAGE)}/purchases/voidedpurchases?${q}`;
    const r = await fetch(url, { headers: { Authorization: `Bearer ${await playAccessToken()}` } });
    if (!r.ok) throw new Error(`voidedpurchases ${r.status} ${(await r.text()).slice(0, 200)}`);
    const j = (await r.json()) as { voidedPurchases?: { purchaseToken: string; voidedTimeMillis?: string }[]; tokenPagination?: { nextPageToken?: string } };
    out.push(...(j.voidedPurchases ?? []));
    page = j.tokenPagination?.nextPageToken ?? '';
    if (!page) break;
  }
  return out;
}

/** Mark the refunded purchases and take their levels back; returns how many were new */
function applyVoided(list: { purchaseToken: string; voidedTimeMillis?: string }[]): number {
  const voided = new Map(list.map((v) => [v.purchaseToken, Number(v.voidedTimeMillis) || Date.now()]));
  let n = 0;
  for (const u of users.values()) {
    for (const x of u.purchases ?? []) {
      if (x.revoked || x.store === 'itch' || !voided.has(x.token)) continue;
      x.revoked = voided.get(x.token)!;
      recordPurchases(u);
      const pack = parseQutPack(x.productId);
      if (pack) {
        econTx(u, { kind: 'refund', once: [['refund', x.token]] }, (w) => { refundPack(w, pack, Date.now()); return {}; });
        console.log('refund: Qut taken back', { user: u.id, product: x.productId });
        n++;
        continue;
      }
      const p = parseProduct(x.productId);
      let gone: number[] = [];
      if (p) econTx(u, { kind: 'refund', once: [['refund', x.token]] }, (_w, e) => { gone = revokePurchase(e, p); return {}; });
      console.log('refund: purchase taken back', { user: u.id, product: x.productId, levels: gone });
      n++;
    }
  }
  if (n) saveUsers();
  return n;
}

async function checkRefunds(): Promise<void> {
  if (!PLAY_PACKAGE || !PLAY_SA_FILE) return;
  try {
    applyVoided(await voidedPlayPurchases());
  } catch (e) {
    console.error('Refund check failed', e);
  }
}
setTimeout(() => void checkRefunds(), 60_000);
setInterval(() => void checkRefunds(), VOIDED_EVERY_MS);

// ---------- Play Integrity: is this really our unmodified app from Google Play? ----------
// Anti-tamper for Android. The app asks Google Play for an integrity token and POSTs it here; we decode
// it with the same service account (needs the Play Integrity API enabled for it). Recorded on the
// account and shown in the admin panel. Enforcement is opt-in (INTEGRITY_ENFORCE=1): off by default so
// a failed check never locks anyone out (no Play Store, offline, etc.).
const INTEGRITY_ENFORCE = process.env.INTEGRITY_ENFORCE === '1';

type IntegrityVerdict = { app?: string; device?: string[]; licensing?: string };

/** Decoded verdict, or undefined when Integrity is not configured / cannot be checked. */
async function verifyIntegrity(token: string): Promise<IntegrityVerdict | undefined> {
  if (!PLAY_PACKAGE || !PLAY_SA_FILE || !token) return undefined;
  const url = `https://playintegrity.googleapis.com/v1/${encodeURIComponent(PLAY_PACKAGE)}:decodeIntegrityToken`;
  const r = await fetch(url, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await playAccessToken()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ integrity_token: token }),
  });
  if (!r.ok) return undefined;
  const j = (await r.json()) as { tokenPayloadExternal?: { appIntegrity?: { appRecognitionVerdict?: string }; deviceIntegrity?: { deviceRecognitionVerdict?: string[] }; accountDetails?: { appLicensingVerdict?: string } } };
  const pl = j.tokenPayloadExternal ?? {};
  return { app: pl.appIntegrity?.appRecognitionVerdict, device: pl.deviceIntegrity?.deviceRecognitionVerdict, licensing: pl.accountDetails?.appLicensingVerdict };
}

/** A verdict we are sure is a tampered / unrecognized build (only meaningful once configured). */
function integrityTampered(v: IntegrityVerdict | undefined): boolean {
  return !!v && v.app === 'UNRECOGNIZED_VERSION';
}

// The app sends the Play Integrity token it got from Google; we record the verdict on the account.
app.post('/api/integrity', auth, async (req, res) => {
  const u = (req as AuthedRequest).user;
  let v: IntegrityVerdict | undefined;
  try {
    v = await verifyIntegrity(String(req.body?.token ?? ''));
  } catch (e) {
    console.error('Integrity check failed', e);
    return bad(res, 'Yoxlama alınmadı', 503);
  }
  if (v === undefined) return void res.json({ ok: true, configured: false });
  u.integrity = { at: Date.now(), app: v.app, device: v.device, licensing: v.licensing };
  saveUsers();
  res.json({ ok: true, configured: true, app: v.app });
});

app.post('/api/store/purchase', auth, async (req, res) => {
  const u = (req as AuthedRequest).user;
  const productId = String(req.body?.productId ?? '');
  const token = String(req.body?.purchaseToken ?? '');
  const p = parseProduct(productId);
  if (!p || !token) return bad(res, 'Məhsul tapılmadı');
  // the same purchase sent again (e.g. restored on a new phone) just answers with what is owned
  if ((u.purchases ?? []).some((x) => x.token === token)) return void res.json({ owned: u.owned ?? [], premium: hasPremium(u) });
  let verified: boolean | undefined;
  try {
    verified = await verifyPlayPurchase(productId, token);
  } catch (e) {
    console.error('Play verification failed', e);
    return bad(res, 'Ödənişi yoxlamaq olmadı, bir az sonra yenidən cəhd et', 503);
  }
  if (verified === false) return bad(res, 'Ödəniş təsdiqlənmədi', 402);
  if (INTEGRITY_ENFORCE && integrityTampered(u.integrity)) return bad(res, 'Tətbiq Google Play tərəfindən tanınmadı', 403);
  const done = econTx(u, { kind: 'play', once: [['store', token]] }, (_w, e) => { grant(e, p.levels, p.civId); return {}; });
  if (!done.ok) return void res.json({ owned: u.owned ?? [], premium: hasPremium(u) });
  (u.purchases ??= []).push({ productId, token, at: Date.now(), verified: verified === true, orderId: playOrderIds.get(token) });
  recordPurchases(u);
  saveUsers();
  res.json({ owned: u.owned ?? [], premium: hasPremium(u) });
});

// ---------- itch.io (Windows / web): sub-products sold with itch's own payment ----------
// itch dashboard → the game → Sub-products & DLC: one sub-product per Play product id, with the
// product id as its "external ID"; redeem URL = <server>/api/store/itch-redeem. The secret shown there
// goes to ITCH_SECRET, the game page to ITCH_GAME_URL (e.g. https://ramilhasanov00.itch.io/tengri).
const ITCH_SECRET = process.env.ITCH_SECRET ?? '';
const ITCH_GAME_URL = (process.env.ITCH_GAME_URL ?? '').replace(/\/+$/, '');
const b64url = (b: Buffer | string) => Buffer.from(b).toString('base64url');
function signJwt(payload: object, secret: string): string {
  const head = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify({ ...payload, iat: Math.floor(Date.now() / 1000) }));
  return `${head}.${body}.${b64url(crypto.createHmac('sha256', secret).update(`${head}.${body}`).digest())}`;
}
function verifyJwt(token: string, secret: string): Record<string, any> | undefined {
  const [head, body, sig] = String(token).split('.');
  if (!head || !body || !sig || !secret) return undefined;
  try {
    const alg = JSON.parse(Buffer.from(head, 'base64url').toString()).alg;
    const hash = ({ HS256: 'sha256', HS384: 'sha384', HS512: 'sha512' } as Record<string, string>)[alg];
    if (!hash) return undefined;
    const got = Buffer.from(sig, 'base64url');
    // itch's docs don't say whether the secret is used as text or base64-decoded: accept either
    const keys: Buffer[] = [Buffer.from(secret)];
    if (/^[A-Za-z0-9+/_-]+={0,2}$/.test(secret)) keys.push(Buffer.from(secret, 'base64'));
    const ok = keys.some((k) => {
      const want = crypto.createHmac(hash, k).update(`${head}.${body}`).digest();
      return got.length === want.length && crypto.timingSafeEqual(got, want);
    });
    if (!ok) return undefined;
    const p = JSON.parse(Buffer.from(body, 'base64url').toString());
    if (typeof p.exp === 'number' && p.exp < Date.now() / 1000) return undefined;
    return p;
  } catch {
    return undefined;
  }
}

// The buyer's country from the IP (local GeoLite2 database, nothing is sent out); '' when unknown
function countryOf(req: Request): string {
  const cf = String(req.headers['cf-ipcountry'] ?? '').toUpperCase();
  if (/^[A-Z]{2}$/.test(cf) && cf !== 'XX' && cf !== 'T1') return cf;
  return geoip.lookup(String(req.ip ?? '').replace(/^::ffff:/, ''))?.country ?? '';
}

// itch price market for the Windows / web store: the game shows these prices
app.get('/api/store/market', (req, res) => {
  const country = countryOf(req);
  res.json({ country, market: itchMarketOf(country) });
});

// The game asks for a purchase link for the buyer's market; the account id and the External ID
// it was given travel inside signed metadata, so a link edited to a cheaper market is caught
app.post('/api/store/itch-url', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  if (!ITCH_SECRET || !ITCH_GAME_URL) return bad(res, 'itch.io satışı hələ qurulmayıb', 503);
  const id = String(req.body?.productId ?? '');
  const pack = parseQutPack(id);
  const p = pack ? undefined : parseProduct(id);
  if (!pack && !p) return bad(res, 'Məhsul tapılmadı');
  const why = p ? buyBlocker(u, p) : undefined;
  if (why) return bad(res, why);
  const market = itchMarketOf(countryOf(req));
  const ext = itchExternalId(pack ? pack.id : p!.id, market);
  const metadata = signJwt({ uid: u.id, ext }, ITCH_SECRET);
  res.json({ market, url: `${ITCH_GAME_URL}/purchase?external_product_id=${encodeURIComponent(ext)}&metadata=${encodeURIComponent(metadata)}` });
});

const itchPage = (title: string, text: string) =>
  `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>${title}</title>` +
  `<body style="font-family:system-ui;background:#1b1410;color:#f0e8dc;text-align:center;padding:48px 16px">` +
  `<h1 style="color:#e8b64c">${title}</h1><p>${text}</p></body>`;

// itch sends the buyer here after paying (GET ?jwt=...)
app.get('/api/store/itch-redeem', (req, res) => {
  const p = verifyJwt(String(req.query.jwt ?? ''), ITCH_SECRET);
  if (!p || !p.purchase_id) {
    console.error('itch redeem: JWT rejected', ITCH_SECRET ? '(check ITCH_SECRET)' : '(ITCH_SECRET is empty)');
    return void res.status(400).send(itchPage('Xəta', 'Alış təsdiqlənmədi. Bizə yaz: info@tengriwarofkhans.com'));
  }
  let meta = p.metadata;
  if (typeof meta === 'string') meta = verifyJwt(meta, ITCH_SECRET);
  const u = meta?.uid ? users.get(String(meta.uid)) : undefined;
  const qb = parseItchQut(String(p.external_id ?? ''));
  if (qb && u) return redeemItchQut(req, res, u, p, meta, qb);
  const bought = parseItchExternalId(String(p.external_id ?? ''));
  const prod = bought?.product;
  if (!u || !prod) {
    console.error('itch redeem: no account or product', { purchase: p.purchase_id, external_id: p.external_id, uid: meta?.uid });
    return void res.status(400).send(itchPage('Xəta', 'Hesab və ya məhsul tapılmadı. Bizə yaz: info@tengriwarofkhans.com'));
  }
  // the link was made for one market; a cheaper sub-product bought instead (edited link) gets nothing
  const due = parseItchExternalId(String(meta?.ext ?? ''));
  if (!due || due.product.id !== prod.id || !itchPaidEnough(bought.market, due.market)) {
    console.error('itch redeem: wrong sub-product', { purchase: p.purchase_id, bought: p.external_id, due: meta?.ext, uid: u.id });
    return void res.status(400).send(itchPage('Xəta', 'Bu alış sənin hesabın üçün verilən linklə uyğun gəlmir. Bizə yaz: info@tengriwarofkhans.com'));
  }
  // itch sends the buyer's browser here right after paying: check the country again, so a cheaper
  // market's link opened from another country (shared link, VPN only for the link) is not granted.
  // Unknown country (no IP match) is let through rather than blocking a real buyer.
  const nowCountry = countryOf(req);
  if (nowCountry && !itchPaidEnough(bought.market, itchMarketOf(nowCountry))) {
    console.error('itch redeem: country changed', { purchase: p.purchase_id, bought: p.external_id, country: nowCountry, uid: u.id });
    return void res.status(400).send(itchPage('Xəta', `Bu qiymət sənin ölkən (${nowCountry}) üçün deyil, ona görə hökmdar açılmadı. VPN istifadə edirsənsə, söndür və bu səhifəni yenilə. Kömək lazımdırsa, bizə yaz: info@tengriwarofkhans.com`));
  }
  const token = `itch:${p.purchase_id}`;
  // each itch payment is claimed once
  if ([...users.values()].some((o) => (o.purchases ?? []).some((x) => x.token === token))) {
    return void res.send(itchPage('Artıq alınıb', 'Bu alış hesabına əlavə olunub. Oyuna qayıt.'));
  }
  if (!econTx(u, { kind: 'itch', once: [['store', token]] }, (_w, e) => { grant(e, prod.levels, prod.civId); return {}; }).ok) {
    return void res.send(itchPage('Artıq alınıb', 'Bu alış hesabına əlavə olunub. Oyuna qayıt.'));
  }
  (u.purchases ??= []).push({ productId: prod.id, token, at: Date.now(), verified: true, store: 'itch', market: bought.market });
  recordPurchases(u);
  saveUsers();
  res.send(itchPage('Təşəkkürlər!', 'Hökmdar hesabına əlavə olundu. Oyuna qayıt.'));
});

/** itch: a Qut pack paid; the same checks as a ruler (the link's market, the buyer's country, once) */
function redeemItchQut(req: Request, res: Response, u: User, p: Record<string, any>, meta: Record<string, any>, bought: { id: string; market: 'world' | 'az' | 'high' }) {
  const due = parseItchQut(String(meta?.ext ?? ''));
  if (!due || due.id !== bought.id || !itchPaidEnough(bought.market, due.market)) {
    console.error('itch redeem: wrong Qut sub-product', { purchase: p.purchase_id, bought: p.external_id, due: meta?.ext, uid: u.id });
    return void res.status(400).send(itchPage('Xəta', 'Bu alış sənin hesabın üçün verilən linklə uyğun gəlmir. Bizə yaz: info@tengriwarofkhans.com'));
  }
  const nowCountry = countryOf(req);
  if (nowCountry && !itchPaidEnough(bought.market, itchMarketOf(nowCountry))) {
    console.error('itch redeem: country changed', { purchase: p.purchase_id, bought: p.external_id, country: nowCountry, uid: u.id });
    return void res.status(400).send(itchPage('Xəta', `Bu qiymət sənin ölkən (${nowCountry}) üçün deyil, ona görə Qut əlavə olunmadı. VPN istifadə edirsənsə, söndür və bu səhifəni yenilə. Kömək lazımdırsa, bizə yaz: info@tengriwarofkhans.com`));
  }
  const token = `itch:${p.purchase_id}`;
  if ([...users.values()].some((o) => (o.purchases ?? []).some((x) => x.token === token))) {
    return void res.send(itchPage('Artıq alınıb', 'Bu alış hesabına əlavə olunub. Oyuna qayıt.'));
  }
  const pack = parseQutPack(bought.id)!;
  if (!econTx(u, { kind: 'itch', once: [['store', token]] }, (w) => { creditPack(w, pack, Date.now(), token); return {}; }).ok) {
    return void res.send(itchPage('Artıq alınıb', 'Bu alış hesabına əlavə olunub. Oyuna qayıt.'));
  }
  (u.purchases ??= []).push({ productId: pack.id, token, at: Date.now(), verified: true, store: 'itch', market: bought.market });
  recordPurchases(u);
  saveUsers();
  pingUser(u.id, 'wallet');
  res.send(itchPage('Təşəkkürlər!', 'Qut hesabına əlavə olundu. Oyuna qayıt.'));
}

// ---------- Qut (src/game/wallet.ts) ----------

const walletGate = (u: User, req: Request) => ({ country: countryOf(req), minor: u.minor === true, minAge: QUT.chestMinAge });
const walletOut = (u: User, req: Request) => ({ ...walletSnapshot(u.wallet, { ...u, premium: hasPremium(u) }, walletGate(u, req), Date.now()), owned: u.owned ?? [], premium: hasPremium(u) });
const dice = (n: number) => crypto.randomInt(0, Math.max(1, n));
/** Run a Qut action: an error answers 400 (with {age} for the age rule), otherwise the result and the new wallet */
function walletAction(req: Request, res: Response, act: (u: User, w: Wallet, e: Held) => { error: string } | object) {
  const u = (req as AuthedRequest).user;
  const key = idemKeyOf(req);
  if (key === null) return bad(res, 'Sorğu açarı səhvdir');
  const r = econTx(u, { kind: `wallet:${req.path.split('/').pop()}`, idemKey: key }, (w, e) => act(u, w, e));
  if (!r.ok) return void res.status(400).json({ error: r.error, params: { age: QUT.chestMinAge } });
  saveUsers();
  res.json({ result: r.result, wallet: walletOut(u, req), replayed: r.replayed || undefined });
}

/** What an economic action may read and change: the draft wallet, the draft rulers, and where purchases came from */
type Held = Entitlements & Sources & { wallet: Wallet };
/** Run one economic action on an account atomically (server/economy.ts); users.json follows */
function econTx<T>(u: User, opts: TxOptions, act: (w: Wallet, e: Held) => T | { error: string }) {
  const r = ECONOMY.tx<T>(u, opts, (d) => {
    const e: Held = { owned: d.owned, premium: hasPremium(u), freeLevel1: u.freeLevel1, wallet: d.wallet, purchases: u.purchases, gifts: u.gifts };
    const out = act(d.wallet, e);
    d.owned = e.owned ?? [];
    return out;
  });
  if (r.ok && !r.replayed) usersDirty = true;
  return r;
}
/** The request's Idempotency-Key: undefined when none was sent, null when it is malformed */
function idemKeyOf(req: Request): string | undefined | null {
  const k = req.get('Idempotency-Key');
  if (k === undefined || k === '') return undefined;
  return /^[\w.:-]{8,100}$/.test(k) ? k : null;
}

// the week's rulers, for everyone (a signed-out visitor sees them too)
app.get('/api/store/rotation', (_req, res) => {
  const now = Date.now();
  res.json({ rulers: rotationOf(now).map((id) => ({ id, price: rulerPrice(RULER_BY_ID.get(id)!, now) })), ends: weekEnds(now), discount: QUT.rotation.discount });
});
// ---------- the mailbox (server/mail.ts) ----------

/** Qut from a letter into the wallet: one economy transaction per letter, its once-only key the letter
 *  (server/economy.ts), so a letter can never pay twice; true when it paid or had already paid */
function mailPay(u: User, m: Mail): boolean {
  const q = m.qut ?? 0;
  const r = econTx(u, { kind: 'mail', once: [['mail', `${u.id}:${m.id}`]] }, (w) => {
    w.qut += q;
    (w.log ??= []).push({ at: Date.now(), what: 'mail', qut: q, note: m.id });
    return { qut: q };
  });
  return r.ok || !!(r as { already?: boolean }).already;
}
/** claimMail / claimAllMail's credit: the letter is marked taken only after the transaction committed */
const mailCredit = (u: User) => (_qut: number, id: string) => {
  const m = (u.mail ?? []).find((x) => x.id === id)!;
  if (!mailPay(u, m)) throw new Error('mail credit failed');
};
app.get('/api/mail', auth, (req, res) => void res.json(mailOut((req as AuthedRequest).user)));
app.post('/api/mail/read', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const r = readMail(u, String(req.body?.id ?? ''));
  if ('error' in r) return bad(res, r.error, 404);
  saveUsers();
  res.json(mailOut(u));
});
app.post('/api/mail/claim', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const r = claimMail(u, String(req.body?.id ?? ''), mailCredit(u));
  if ('error' in r) return bad(res, r.error);
  saveUsers();
  pingUser(u.id, 'wallet');
  res.json({ ...mailOut(u), got: r.qut, wallet: walletOut(u, req) });
});
app.post('/api/mail/claim-all', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const r = claimAllMail(u, mailCredit(u));
  if (r.n) {
    saveUsers();
    pingUser(u.id, 'wallet');
  }
  res.json({ ...mailOut(u), got: r.qut, wallet: walletOut(u, req) });
});
app.post('/api/mail/delete', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const r = deleteMail(u, String(req.body?.id ?? ''));
  if ('error' in r) return bad(res, r.error);
  saveUsers();
  res.json(mailOut(u));
});

app.get('/api/wallet', auth, (req, res) => void res.json(walletOut((req as AuthedRequest).user, req)));
// the account's Qut history, newest first (?before=<id> for older rows)
app.get('/api/wallet/ledger', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  res.json({ rows: ECONOMY.ledger(u.id, Number(req.query.limit) || 50, Number(req.query.before) || undefined) });
});
// A promo code (Instagram etc.): its Qut once per account, within the admin's dates and total uses.
// Ten wrong codes an hour per account at most, so codes can't be guessed.
const promoMisses = new Map<string, number[]>();
app.post('/api/wallet/promo', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const now = Date.now();
  const misses = (promoMisses.get(u.id) ?? []).filter((t) => now - t < 3_600_000);
  promoMisses.set(u.id, misses);
  if (misses.length >= 10) return bad(res, 'Çox səhv kupon yazıldı. 1 saat sonra yenidən yoxla', 429);
  const code = normPromo(req.body?.code);
  const p = code ? ECONOMY.promoGet(code) : undefined;
  if (!code || !p) { misses.push(now); return bad(res, 'Belə kupon yoxdur', 404); }
  if (ECONOMY.claimed(`promo:${code}`, u.id)) return bad(res, 'Bu kuponu artıq istifadə etmisən', 409);
  if (p.disabled || (p.ends && now > p.ends)) return bad(res, 'Bu kuponun vaxtı bitib');
  if (p.starts && now < p.starts) return bad(res, 'Bu kupon hələ aktiv deyil');
  if (p.maxUses && p.uses >= p.maxUses) return bad(res, 'Bu kupon tükənib');
  const r = econTx(u, { kind: 'promo', once: [[`promo:${code}`, u.id]] }, (w) => creditPromo(w, code, p.qut, now));
  if (!r.ok) return bad(res, r.already ? 'Bu kuponu artıq istifadə etmisən' : r.error, 409);
  void saveUsers();
  pingUser(u.id, 'wallet');
  res.json({ result: { qut: p.qut, code }, wallet: walletOut(u, req) });
});

// the login streak: today's gift (body { restart: true } to start again when a broken streak could still be restored)
app.post('/api/wallet/daily', auth, (req, res) => walletAction(req, res, (u, w, e) => claimStreak(w, e, walletGate(u, req), dice, Date.now(), req.body?.restart === true)));
// keep a broken streak: { cost } = the price the player saw
app.post('/api/wallet/streak/restore', auth, (req, res) => walletAction(req, res, (_u, w) => restoreStreak(w, Number(req.body?.cost), Date.now())));
// the starter chest, once per account
app.post('/api/wallet/starter', auth, (req, res) => walletAction(req, res, (u, w, e) => claimStarter(w, e, walletGate(u, req), dice, Date.now())));
app.post('/api/wallet/level', auth, (req, res) => walletAction(req, res, (_u, w) => claimLevel(w, Date.now())));
app.post('/api/wallet/mission', auth, (req, res) => walletAction(req, res, (_u, w) => claimMission(w, String(req.body?.id ?? ''), Date.now())));
app.post('/api/wallet/chest', auth, (req, res) => walletAction(req, res, (u, w, e) => {
  if (hasPremium(u)) return { error: 'Bütün hökmdarlar artıq səndədir' };
  return openChest(w, e, String(req.body?.id ?? ''), walletGate(u, req), dice, Date.now());
}));
app.post('/api/wallet/rotation', auth, (req, res) => walletAction(req, res, (_u, w, e) => buyRotation(w, e, String(req.body?.rulerId ?? ''), Date.now())));
// a ruler for Qut
app.post('/api/shop/ruler', auth, (req, res) => walletAction(req, res, (u, w, e) => {
  if (hasPremium(u)) return { error: 'Bütün hökmdarlar artıq səndədir' };
  return buyRuler(w, e, String(req.body?.rulerId ?? ''), Date.now());
}));
// a crate (the same as /api/wallet/chest, under the shop's name)
app.post('/api/shop/crate', auth, (req, res) => walletAction(req, res, (u, w, e) => {
  if (hasPremium(u)) return { error: 'Bütün hökmdarlar artıq səndədir' };
  return openChest(w, e, String(req.body?.id ?? ''), walletGate(u, req), dice, Date.now());
}));
// the week's chest: each opening takes one ruler out of this player's chest for the week
app.post('/api/shop/weekly', auth, (req, res) => walletAction(req, res, (u, w, e) => {
  if (hasPremium(u)) return { error: 'Bütün hökmdarlar artıq səndədir' };
  return openWeekly(w, e, walletGate(u, req), dice, Date.now());
}));
// complete a collection: { cost } = the total the player saw
app.post('/api/collections/:civId/complete', auth, (req, res) => walletAction(req, res, (u, w, e) => {
  if (hasPremium(u)) return { error: 'Bütün hökmdarlar artıq səndədir' };
  return completeCollection(w, e, String(req.params.civId), Number(req.body?.cost), Date.now());
}));
// every ruler, its price and whether it is on sale (for everyone; `owned` when signed in)
app.get('/api/rulers', (req, res) => {
  const u = userOf(req);
  const now = Date.now();
  const e = u ? { owned: u.owned, premium: hasPremium(u), freeLevel1: u.freeLevel1 } : undefined;
  res.json(ROSTER.map((r) => ({ id: r.id, civId: r.civId, name: r.name, rarity: r.rarity, portrait: r.portrait, unique: r.unique, price: rulerPrice(r, now), onSale: onSale(r), playable: playable(r), owned: e ? ownsRuler(e, r) : false })));
});
app.get('/api/collections', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const e = { owned: u.owned, premium: hasPremium(u), freeLevel1: u.freeLevel1 };
  res.json(COLLECTIONS.map((c) => collectionState(e, c, Date.now())));
});
app.get('/api/leaderboard', (req, res) => {
  const now = Date.now();
  const week = req.query.week === 'last' ? weekNumber(now) - 1 : weekNumber(now);
  const rows = standings([...users.values()].map((x) => ({ id: x.id, name: x.name, w: x.wallet })), week);
  const u = userOf(req);
  res.json({ week, ends: weekEnds(now), rows: rows.slice(0, QUT.leaderboard.show).map(({ id, ...r }) => ({ ...r, me: u?.id === id || undefined })), me: u ? rows.find((r) => r.id === u.id)?.rank : undefined, rewards: QUT.leaderboard.rewards, participation: QUT.leaderboard.participation });
});
// a rewarded video: only the ad network's server-side verification pays (/api/ads/ssv). A dev server may
// trust the app (ADS_TRUST_CLIENT=1) to test the screens without an ad account.
app.post('/api/wallet/video', auth, (req, res) => {
  if (process.env.ADS_TRUST_CLIENT !== '1') return bad(res, 'Video mükafatı reklam şəbəkəsindən gəlir', 403);
  walletAction(req, res, (_u, w) => claimVideo(w, Date.now()));
});
// AdMob server-side verification: Google calls this when a rewarded video was watched to its end. The query
// is signed by Google (ECDSA, keys at gstatic); custom_data carries the account id the app set. Each
// transaction pays once, within the day's limit.
app.get('/api/ads/ssv', async (req, res) => {
  const raw = req.originalUrl.split('?')[1] ?? '';
  let ok = false;
  try { ok = await verifyAdMob(raw); } catch (e) { console.error('ssv: verify failed', e); return void res.status(503).json({ ok: false }); }
  if (!ok) return void res.status(403).json({ ok: false });
  const q = new URLSearchParams(raw);
  const tx = q.get('transaction_id') ?? '';
  const u = users.get(q.get('custom_data') ?? q.get('user_id') ?? '');
  if (!tx || !u) return void res.json({ ok: true, credited: false });
  const r = econTx(u, { kind: 'video', once: [['ad', tx]] }, (w) => creditVideo(w, Date.now()));
  if (r.ok) { saveUsers(); pingUser(u.id, 'wallet'); }
  res.json({ ok: true, credited: r.ok });
});

// A Qut pack bought on Google Play: checked with Google like a ruler, credited once per token. The app
// consumes the purchase only after this answers (an unconsumed one comes back at the next start).
app.post('/api/wallet/purchase', auth, async (req, res) => {
  const u = (req as AuthedRequest).user;
  const productId = String(req.body?.productId ?? '');
  const token = String(req.body?.purchaseToken ?? '');
  const pack = parseQutPack(productId);
  if (!pack || !token) return bad(res, 'Məhsul tapılmadı');
  const mine = (u.purchases ?? []).find((x) => x.token === token);
  if (mine) return void res.json({ credited: false, wallet: walletOut(u, req) });
  if ([...users.values()].some((o) => o !== u && (o.purchases ?? []).some((x) => x.token === token))) return bad(res, 'Bu alış başqa hesaba yazılıb', 409);
  let verified: boolean | undefined;
  try {
    verified = await verifyPlayPurchase(productId, token);
  } catch (e) {
    console.error('Play verification failed', e);
    return bad(res, 'Ödənişi yoxlamaq olmadı, bir az sonra yenidən cəhd et', 503);
  }
  if (verified === false) return bad(res, 'Ödəniş təsdiqlənmədi', 402);
  if (INTEGRITY_ENFORCE && integrityTampered(u.integrity)) return bad(res, 'Tətbiq Google Play tərəfindən tanınmadı', 403);
  const done = econTx(u, { kind: 'play', once: [['store', token]] }, (w) => { creditPack(w, pack, Date.now(), verified === true ? 'play' : 'play-unchecked'); return {}; });
  if (!done.ok) return void res.json({ credited: false, wallet: walletOut(u, req) });
  (u.purchases ??= []).push({ productId, token, at: Date.now(), verified: verified === true, orderId: playOrderIds.get(token) });
  recordPurchases(u);
  saveUsers();
  res.json({ credited: true, wallet: walletOut(u, req) });
});

// ---------- friends ----------

const ONLINE_MS = 3 * 60_000;
const isOnline = (o: User) => (sockets.get(o.id)?.size ?? 0) > 0 || Date.now() - (o.lastSeen ?? 0) < ONLINE_MS;
const brief = (id: string) => {
  const o = users.get(id);
  return o ? { id: o.id, name: o.name, online: isOnline(o), lastSeen: o.lastSeen } : undefined;
};
const without = (list: string[] | undefined, id: string) => (list ?? []).filter((x) => x !== id);

// how many players are online now (the home screen shows it under "Onlayn"); a count, no names
app.get('/api/online', (_req, res) => {
  let players = 0;
  for (const u of users.values()) if (isOnline(u)) players++;
  res.json({ players });
});

app.get('/api/friends', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const invites = (u.invites ?? [])
    .map((iv) => {
      const g = getGame(iv.gameId);
      if (!g || g.status !== 'lobby' || g.seats.some((s) => s.userId === u.id)) return undefined;
      return { gameId: g.id, code: g.code, from: users.get(iv.from)?.name ?? '?', fromId: iv.from, at: iv.at, seats: g.seats.length, maxHumans: g.settings.maxHumans };
    })
    .filter(Boolean);
  res.json({
    friends: (u.friends ?? []).map(brief).filter(Boolean).sort((a, b) => Number(b!.online) - Number(a!.online) || a!.name.localeCompare(b!.name)),
    incoming: (u.friendIn ?? []).map(brief).filter(Boolean),
    outgoing: (u.friendOut ?? []).map(brief).filter(Boolean),
    invites,
  });
});

app.post('/api/friends/request', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const name = String(req.body?.name ?? '').trim().toLowerCase();
  const o = byUsername.get(name) ?? [...users.values()].find((x) => x.name.toLowerCase() === name);
  if (!o || !o.email) return bad(res, 'Bu adda oyunçu tapılmadı', 404);
  if (o.id === u.id) return bad(res, 'Özünü dost əlavə edə bilməzsən');
  if (u.friends?.includes(o.id)) return bad(res, 'Artıq dostsunuz');
  if (u.friendIn?.includes(o.id)) {
    // they asked first: this is a yes
    u.friendIn = without(u.friendIn, o.id);
    o.friendOut = without(o.friendOut, u.id);
    u.friends = [...(u.friends ?? []), o.id];
    o.friends = [...(o.friends ?? []), u.id];
  } else {
    if (u.friendOut?.includes(o.id)) return bad(res, 'İstək artıq göndərilib');
    if ((u.friendOut?.length ?? 0) >= 100) return bad(res, 'Çox istək göndərmisən');
    u.friendOut = [...(u.friendOut ?? []), o.id];
    o.friendIn = [...(o.friendIn ?? []), u.id];
  }
  saveUsers();
  pingUser(o.id);
  res.json({ ok: true });
});

app.post('/api/friends/accept', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const o = users.get(String(req.body?.id ?? ''));
  if (!o || !u.friendIn?.includes(o.id)) return bad(res, 'İstək tapılmadı', 404);
  u.friendIn = without(u.friendIn, o.id);
  o.friendOut = without(o.friendOut, u.id);
  if (!u.friends?.includes(o.id)) u.friends = [...(u.friends ?? []), o.id];
  if (!o.friends?.includes(u.id)) o.friends = [...(o.friends ?? []), u.id];
  saveUsers();
  pingUser(o.id);
  res.json({ ok: true });
});

/** decline a request, cancel your own, or remove a friend */
app.post('/api/friends/remove', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const id = String(req.body?.id ?? '');
  const o = users.get(id);
  u.friends = without(u.friends, id);
  u.friendIn = without(u.friendIn, id);
  u.friendOut = without(u.friendOut, id);
  u.invites = (u.invites ?? []).filter((x) => x.from !== id);
  if (o) {
    o.friends = without(o.friends, u.id);
    o.friendIn = without(o.friendIn, u.id);
    o.friendOut = without(o.friendOut, u.id);
    o.invites = (o.invites ?? []).filter((x) => x.from !== u.id);
    pingUser(o.id);
  }
  saveUsers();
  res.json({ ok: true });
});

// ---------- friend invites (server/invites.ts) ----------

/** The account's invite code, made the first time it is asked for */
function inviteCodeOf(u: User): string {
  if (!u.inviteCode) {
    u.inviteCode = makeCode(() => crypto.randomInt(0, 1 << 30) / (1 << 30), (c) => byInviteCode.has(c));
    byInviteCode.set(u.inviteCode, u);
    usersDirty = true;
  }
  return u.inviteCode;
}
/** The hash of the device the app says it is (X-Invite-Device: its random installation id), '' when none */
const inviteDeviceOf = (req: Request) => deviceHash(req.get('X-Invite-Device'));
/** The link a code is shared with: a page with the code and where to get the game */
const inviteLink = (code: string) => `${SITE_ORIGIN}/invite/${code}`;

/** Two accounts become friends (requests between them are done with) */
function makeFriends(u: User, o: User) {
  u.friendIn = without(u.friendIn, o.id);
  u.friendOut = without(u.friendOut, o.id);
  o.friendIn = without(o.friendIn, u.id);
  o.friendOut = without(o.friendOut, u.id);
  if (!u.friends?.includes(o.id)) u.friends = [...(u.friends ?? []), o.id];
  if (!o.friends?.includes(u.id)) o.friends = [...(o.friends ?? []), u.id];
  pingUser(u.id);
  pingUser(o.id);
}

/** `u` typed `inviter`'s code (already checked): written down, and the two are friends */
function useInvite(u: User, inviter: User, device: string) {
  redeemInvite(u, inviter, device, Date.now());
  makeFriends(u, inviter);
  usersDirty = true;
}

/** After an online game of `u`: the first one that counts decides the invite's reward, once */
function inviteReward(u: User, result: OnlineResult) {
  const ib = u.invitedBy;
  const inviter = ib ? users.get(ib.id) : undefined;
  const now = Date.now();
  const plan = ib ? decideInvite(u, inviter, gameBlocker(result), now) : null;
  if (!ib || !plan) return;
  usersDirty = true;
  if (plan.invitee) {
    const r = econTx(u, { kind: 'invite', once: [['invite', `${u.id}:invitee`]] }, (w) => creditInvite(w, 'invitee', ib.id, now));
    if (r.ok && !r.replayed) {
      sendMail(u, { kind: 'system', key: 'Dəvət hədiyyəsi: +{qut} Qut', bodyKey: 'İlk onlayn oyununu bitirdin. Səni dəvət edən {name} ilə birlikdə hədiyyə aldınız.', params: { qut: INVITE.qut, name: inviter?.name ?? '' } }, now);
      pingUser(u.id, 'wallet');
    }
  }
  if (plan.inviter && inviter) {
    const r = econTx(inviter, { kind: 'invite', once: [['invite', `${u.id}:inviter`]] }, (w) => creditInvite(w, 'inviter', u.id, now));
    if (r.ok && !r.replayed) {
      inviter.invitesRewarded = (inviter.invitesRewarded ?? 0) + 1;
      sendMail(inviter, { kind: 'system', key: 'Dəvət hədiyyəsi: +{qut} Qut', bodyKey: 'Dəvət etdiyin {name} ilk onlayn oyununu bitirdi. İkiniz də hədiyyə aldınız.', params: { qut: INVITE.qut, name: u.name } }, now);
      pingUser(inviter.id, 'wallet');
    }
  }
  void saveUsers();
}

/** For the admin's player page: who invited this account and whom it invited */
function inviteAdmin(u: User) {
  const invited = [...users.values()].filter((o) => o.invitedBy?.id === u.id)
    .map((o) => ({ id: o.id, name: o.name, at: o.invitedBy!.at, result: o.invitedBy!.result ?? null }))
    .sort((a, b) => b.at - a.at);
  const by = u.invitedBy ? users.get(u.invitedBy.id) : undefined;
  return {
    code: u.inviteCode ?? null,
    invitedBy: u.invitedBy ? { id: u.invitedBy.id, name: by?.name ?? '?', at: u.invitedBy.at, result: u.invitedBy.result ?? null } : null,
    invited,
    rewarded: u.invitesRewarded ?? 0,
  };
}

// the Friends screen's «Dostunu dəvət et»: my code and link, and whether I can still type a friend's code
app.get('/api/invite', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  noteDevice(u, inviteDeviceOf(req));
  const code = inviteCodeOf(u);
  const now = Date.now();
  usersDirty = true;
  res.json({
    code, link: inviteLink(code), qut: INVITE.qut, days: INVITE.days, maxRewards: INVITE.maxRewards,
    invited: u.invitedCount ?? 0, rewarded: u.invitesRewarded ?? 0,
    canEnter: canEnterCode(u, now), daysLeft: daysLeft(u, now),
    invitedBy: u.invitedBy ? { name: users.get(u.invitedBy.id)?.name ?? '', rewarded: u.invitedBy.result === 'paid' || u.invitedBy.result === 'invitee-only' } : null,
  });
});

// a friend's code typed after sign-up (within the first days)
// the page a shared invite link opens (the code, how to use it, where to get the game)
app.get('/invite/:code', (req, res) => {
  const code = normInviteCode(req.params.code);
  if (!code || !byInviteCode.has(code)) return void res.redirect(302, '/');
  res.set('Cache-Control', 'no-store').type('html').send(invitePage(code, pageLang(req.query.lang, req.get('accept-language')), SITE_ORIGIN));
});

app.post('/api/invite/redeem', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const code = normInviteCode(req.body?.code);
  const inviter = code ? byInviteCode.get(code) : undefined;
  const why = redeemBlocker(u, inviter, Date.now());
  if (why) return void res.status(400).json(why);
  useInvite(u, inviter!, inviteDeviceOf(req));
  void saveUsers();
  res.json({ ok: true, friend: inviter!.name, qut: INVITE.qut });
});

app.post('/api/games/:id/invite', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g || !g.seats.some((s) => s.userId === u.id)) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  const o = users.get(String(req.body?.friendId ?? ''));
  if (!o || !u.friends?.includes(o.id)) return bad(res, 'Yalnız dostlarını dəvət edə bilərsən');
  if (g.seats.some((s) => s.userId === o.id)) return bad(res, 'Bu dost artıq oyundadır');
  o.invites = [...(o.invites ?? []).filter((x) => x.gameId !== g.id), { gameId: g.id, from: u.id, at: Date.now() }].slice(-20);
  saveUsers();
  pingUser(o.id);
  res.json({ ok: true });
});

app.post('/api/invites/dismiss', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  u.invites = (u.invites ?? []).filter((x) => x.gameId !== String(req.body?.gameId ?? ''));
  saveUsers();
  res.json({ ok: true });
});

/** Online play needs at least one ruler bought (or gifted, or a premium account); the free level-1 rulers don't count */
const canPlayOnline = (u: User) => hasPremium(u) || (u.owned?.length ?? 0) > 0;
const ONLINE_LOCKED = 'Onlayn oynamaq üçün ən azı bir hökmdar almalısan — bir dəfə alandan sonra istədiyin qədər oynaya bilərsən';

/** The ruler this player may sit with: the one asked for if owned, else their best owned one; undefined = none owned */
function pickRuler(u: User, civId: string, asked: unknown): number | undefined {
  const r = validRuler(asked);
  const entitlements = { ...u, premium: hasPremium(u) };
  if (r !== undefined) return ownsLevel(entitlements, civId, r + 1) ? r : undefined;
  return bestOwnedRuler(entitlements, civId);
}

/** The seat a player asks for: a roster ruler (rulerId, the 10+1 army) if owned and of this state,
 * else an old ruler level; undefined = not owned */
function pickSeat(u: User, civId: string, body: any): { ruler?: number; rulerId?: string } | undefined {
  const asked = body?.rulerId;
  if (asked === undefined || asked === null || asked === '') {
    const ruler = pickRuler(u, civId, body?.ruler);
    return ruler === undefined ? undefined : { ruler };
  }
  const r = RULER_BY_ID.get(String(asked));
  if (!r || r.civId !== civId || !playable(r)) return undefined;
  if (!ownsRuler({ ...u, premium: hasPremium(u) }, r)) return undefined;
  const lvl = r.legacy ? Number(r.legacy.split(':')[1]) - 1 : undefined;
  return { rulerId: r.id, ...(validRuler(lvl) !== undefined ? { ruler: validRuler(lvl) } : {}) };
}

/** Game settings from a request body (create, or the host changing them in the lobby); a string = what is wrong */
function settingsFrom(body: any, minHumans = 2): Game['settings'] | string {
  const { sizeId, aiCount, maxHumans, turnSeconds, mapType, winMode, scoreLimit, difficulty, teamSize, visibility, diplomacyMode, name, sameCivs } = body ?? {};
  const roomName = cleanRoomName(name);
  if (roomName === false) return ROOM_NAME_BAD;
  const mode: DiplomacyMode | undefined = diplomacyMode === 'alliance' || diplomacyMode === 'noAlliance' ? diplomacyMode : undefined;
  const size = MAP_SIZES.find((m) => m.id === sizeId);
  if (!size) return 'Xəritə ölçüsü səhvdir';
  // as many people as the map takes (bots included): small 4 … massive 16
  const cap = size.maxRivals + 1;
  const humans = Math.max(2, minHumans, Math.min(cap, Number(maxHumans) || 2));
  if (humans > cap) return 'Otaqda artıq çox oyunçu var';
  const ai = Math.max(0, Math.min(size.maxRivals + 1 - humans, Number(aiCount) || 0));
  return {
    sizeId: size.id,
    aiCount: ai,
    maxHumans: humans,
    turnSeconds: Math.max(0, Number(turnSeconds) || 0),
    mapType: MAP_TYPES.some((m) => m.id === mapType) ? mapType : 'pangea',
    winMode: WIN_MODES.some((m) => m.id === winMode) ? winMode : 'score',
    scoreLimit: SCORE_LIMITS.includes(Number(scoreLimit)) ? Number(scoreLimit) : 5000,
    difficulty: DIFFICULTIES.some((d) => d.id === difficulty) ? difficulty : 'normal',
    // alliances of 2-4 (none in İttifaqsız mode); a single alliance only makes sense against the computer
    teamSize: mode !== 'noAlliance' && [2, 3, 4].includes(Number(teamSize)) && Number(teamSize) <= humans && (Math.ceil(humans / Number(teamSize)) > 1 || ai > 0) ? Number(teamSize) : undefined,
    visibility: visibility === 'public' ? 'public' : 'private',
    ...(mode ? { diplomacyMode: mode } : {}),
    ...(roomName ? { name: roomName } : {}),
    ...(sameCivs === true ? { sameCivs: true } : {}),
  };
}

/** Two seats on one state: only in a room that allows it */
const civTaken = (g: Game, civId: string, except?: Seat) => !g.settings.sameCivs && g.seats.some((s) => s !== except && s.civId === civId);

const ROOM_NAME_BAD = "Otaq adı 3–24 simvol olmalıdır: hərf, rəqəm, boşluq və - _ . ' ! ? #";
const ROOM_PASS_BAD = 'Otaq şifrəsi 4–32 simvol olmalıdır';
/** A room name as typed: '' = none (the host's name is shown), false = not allowed */
function cleanRoomName(raw: unknown): string | false {
  if (raw === undefined || raw === null) return '';
  const n = String(raw).normalize('NFC').replace(/\s+/gu, ' ').trim();
  if (n === '') return '';
  const len = [...n].length;
  if (len < 3 || len > 24) return false;
  if (!/^[\p{L}\p{M}\p{N} _.'!?#-]+$/u.test(n)) return false;
  return n;
}

/** The room password from a request: undefined = not given, false = not allowed, else the password */
function roomPassword(raw: unknown): string | undefined | false {
  if (raw === undefined || raw === null || raw === '') return undefined;
  const p = String(raw);
  return p.length >= 4 && p.length <= 32 ? p : false;
}

/** The hash of a room password from a request (undefined = none given). Made before a route looks at the room:
 *  everything after it runs in one go, so nobody can start or leave the room in between */
async function roomPassHash(raw: unknown): Promise<string | undefined | false> {
  const pw = roomPassword(raw);
  return pw ? hashPassword(pw) : pw;
}

/** Set or drop a room's password: a public room has none; a hidden one keeps the old one unless a new one is given */
function applyRoomPassword(g: Game, passHash: string | undefined) {
  if (g.settings.visibility === 'public') delete g.passHash;
  else if (passHash) g.passHash = passHash;
}

app.post('/api/games', auth, later(async (req, res) => {
  const u = (req as AuthedRequest).user;
  const { civId } = req.body ?? {};
  if (!canPlayOnline(u)) return bad(res, ONLINE_LOCKED, 402);
  if (!(civId in CIVS)) return bad(res, 'Dövlət tapılmadı');
  const pick = pickSeat(u, civId, req.body);
  if (pick === undefined) return bad(res, 'Bu hökmdar səndə yoxdur — mağazadan al');
  const settings = settingsFrom(req.body);
  if (typeof settings === 'string') return bad(res, settings);
  const passHash = await roomPassHash(req.body?.password);
  if (passHash === false) return bad(res, ROOM_PASS_BAD);
  const g: Game = {
    id: newId(),
    code: newCode(),
    hostId: u.id,
    status: 'lobby',
    createdAt: Date.now(),
    settings,
    seats: [{ userId: u.id, name: u.name, civId, ...pick }],
    orders: {},
  };
  applyRoomPassword(g, passHash);
  games.set(g.id, g);
  saveGame(g, true);
  res.json(summary(g, u.id));
}));

app.post('/api/games/join', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const code = String(req.body?.code ?? '').trim();
  const civId = req.body?.civId as CivId;
  const g = [...games.values()].find((x) => x.code === code && x.status === 'lobby');
  if (!g) return bad(res, 'Bu kodla gözləyən oyun tapılmadı', 404);
  if (g.seats.some((s) => s.userId === u.id)) return void res.json(summary(g, u.id));
  if (!canPlayOnline(u)) return bad(res, ONLINE_LOCKED, 402);
  if (g.seats.length >= g.settings.maxHumans) return bad(res, 'Oyun doludur');
  if (!(civId in CIVS)) return bad(res, 'Dövlət tapılmadı');
  if (civTaken(g, civId)) return bad(res, `${CIVS[civId].short} artıq seçilib, başqa dövlət seç`);
  const pick = pickSeat(u, civId, req.body);
  if (pick === undefined) return bad(res, 'Bu hökmdar səndə yoxdur — mağazadan al');
  g.seats.push({ userId: u.id, name: u.name, civId, ...pick });
  u.invites = u.invites?.filter((x) => x.gameId !== g.id);
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
});

// lobby: change my state and ruler without leaving the room
app.post('/api/games/:id/seat', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  const seat = g.seats.find((x) => x.userId === u.id);
  if (!seat) return bad(res, 'Bu otaqda deyilsən');
  const civId = req.body?.civId as CivId;
  if (!(civId in CIVS)) return bad(res, 'Dövlət tapılmadı');
  if (civTaken(g, civId, seat)) return bad(res, `${CIVS[civId].short} artıq seçilib, başqa dövlət seç`);
  const pick = pickSeat(u, civId, req.body);
  if (pick === undefined) return bad(res, 'Bu hökmdar səndə yoxdur — mağazadan al');
  seat.civId = civId;
  seat.ruler = pick.ruler;
  seat.rulerId = pick.rulerId;
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
});

// lobby: the host changes the room's settings
app.post('/api/games/:id/settings', auth, later(async (req, res) => {
  const u = (req as AuthedRequest).user;
  const passHash = await roomPassHash(req.body?.password);
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  if (g.hostId !== u.id) return bad(res, 'Ayarları yalnız otağı quran dəyişə bilər', 403);
  const settings = settingsFrom({ ...g.settings, ...(req.body ?? {}) }, g.seats.length);
  if (typeof settings === 'string') return bad(res, settings);
  if (passHash === false) return bad(res, ROOM_PASS_BAD);
  // each state once again: not while two players already sit with one
  if (!settings.sameCivs && new Set(g.seats.map((x) => x.civId)).size < g.seats.length) return bad(res, 'Otaqda iki oyunçu eyni dövlətlə oturub: əvvəl biri dövlətini dəyişsin');
  // a new alliance size deals everyone in again
  if (settings.teamSize !== g.settings.teamSize) for (const x of g.seats) delete x.team;
  g.settings = settings;
  applyRoomPassword(g, passHash);
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
}));

// lobby: leave the room (a host leaving hands the room to the next player, or closes it)
app.post('/api/games/:id/leave', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  const i = g.seats.findIndex((x) => x.userId === u.id);
  if (i < 0) return void res.json({ ok: true });
  g.seats.splice(i, 1);
  if (!g.seats.length) {
    games.delete(g.id);
    removeGameFile(g.id);
    return void res.json({ ok: true, closed: true });
  }
  if (g.talk) g.talk = g.talk.filter((t) => t.userId !== u.id);
  if (g.hostId === u.id) g.hostId = g.seats[0].userId;
  saveGame(g);
  ping(g);
  res.json({ ok: true });
});

// team mode lobby: join an alliance, or step back to "deal me in at random" (team: null)
app.post('/api/games/:id/team', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g || !g.seats.some((s) => s.userId === u.id)) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  if (!g.settings.teamSize) return bad(res, 'Bu oyunda ittifaq modu yoxdur');
  const seat = g.seats.find((s) => s.userId === u.id)!;
  const raw = req.body?.team;
  if (raw === null || raw === undefined) delete seat.team;
  else {
    const team = Number(raw);
    if (!Number.isInteger(team) || team < 0 || team >= teamCount(g)) return bad(res, 'Belə ittifaq yoxdur');
    if (seat.team !== team && g.seats.filter((s) => s.team === team).length >= g.settings.teamSize) return bad(res, 'Bu ittifaq doludur');
    seat.team = team;
  }
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
});

// waiting room: "Hazıram" on or off (the host counts as ready; the host can start at any time)
app.post('/api/games/:id/ready', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const seat = g?.seats.find((s) => s.userId === u.id);
  if (!g || !seat) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  if (req.body?.ready === false) delete seat.ready;
  else seat.ready = true;
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
});

// waiting room: a quick message. There is no free text: only a preset phrase or an emoji, by index
app.post('/api/games/:id/say', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const seat = g?.seats.find((s) => s.userId === u.id);
  if (!g || !seat) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  const kind = req.body?.kind === 'e' ? 'e' : req.body?.kind === 'p' ? 'p' : undefined;
  const i = Number(req.body?.i);
  if (!kind || !Number.isInteger(i) || i < 0 || i >= (kind === 'p' ? LOBBY_PHRASES : LOBBY_EMOJI)) return bad(res, 'Belə mesaj yoxdur');
  const now = Date.now();
  const last = [...(g.talk ?? [])].reverse().find((t) => t.userId === u.id);
  if (last && now - last.at < LOBBY_TALK_GAP_MS) return bad(res, 'Bir az gözlə', 429);
  g.talk = [...(g.talk ?? []), { userId: u.id, name: seat.name, kind, i, at: now }].slice(-LOBBY_TALK_KEEP);
  saveGame(g);
  ping(g);
  res.json(summary(g, u.id));
});

app.get('/api/games', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const mine = gamesOf(u.id)
    .sort((a, b) => b.createdAt - a.createdAt)
    .slice(0, 30)
    .map((g) => summary(g, u.id));
  res.json(mine);
});

// the open lobby: public games still waiting for players, with a free seat, that I am not in yet
app.get('/api/lobby', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const open = [...games.values()]
    .filter((g) => g.status === 'lobby' && g.settings.visibility === 'public' && g.seats.length < g.settings.maxHumans && !g.seats.some((s) => s.userId === u.id))
    .sort((a, b) => b.createdAt - a.createdAt)
    .slice(0, 30)
    .map((g) => ({ ...summary(g, u.id), host: users.get(g.hostId)?.name ?? g.seats[0]?.name ?? '?' }));
  res.json(open);
});

// The games list of the online screen: every room others can see, newest first. Waiting rooms with a free
// seat come first (open ones with their code, hidden ones with a lock and no code), then the full ones,
// then the games being played. Hidden rooms without a password (older apps) stay off the list: code only.
// My own games come from /api/games.
app.get('/api/rooms', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const listed = (g: Game) => g.settings.visibility === 'public' || !!g.passHash;
  const rank = (g: Game) => (g.status === 'lobby' ? (g.seats.length < g.settings.maxHumans ? 0 : 1) : 2);
  const rooms = [...games.values()]
    .filter((g) => (g.status === 'lobby' || g.status === 'playing') && listed(g) && !g.seats.some((s) => s.userId === u.id))
    .sort((a, b) => rank(a) - rank(b) || b.createdAt - a.createdAt)
    .slice(0, 60)
    .map((g) => ({
      id: g.id,
      name: g.settings.name ?? '',
      host: users.get(g.hostId)?.name ?? g.seats[0]?.name ?? '?',
      status: g.status,
      locked: !!g.passHash,
      full: g.seats.length >= g.settings.maxHumans,
      settings: g.settings,
      seats: g.seats.length,
      round: g.state?.round,
      // the code lets anyone in: only open rooms show it
      code: g.status === 'lobby' && !g.passHash && g.settings.visibility === 'public' ? g.code : undefined,
    }));
  res.json(rooms);
});

/** wrong room passwords per player and room: after ROOM_TRIES misses the room stays shut for ROOM_LOCK_MS */
const roomMisses = new Map<string, { n: number; until: number }>();
const ROOM_TRIES = 8;
const ROOM_LOCK_MS = 10 * 60_000;

// A hidden room from the list: the right password answers the room's code (then the usual join)
app.post('/api/rooms/:id/unlock', auth, later(async (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g || g.status !== 'lobby') return bad(res, 'Bu otaq artıq gözləmir', 404);
  if (!g.passHash) return void res.json({ id: g.id, code: g.code });
  const key = `${u.id}:${g.id}`;
  const now = Date.now();
  const m = roomMisses.get(key);
  if (m && m.until > now) return void res.status(429).json({ error: 'Çox səhv şifrə: {m} dəqiqə sonra yenə yoxla', params: { m: Math.ceil((m.until - now) / 60_000) } });
  // the try counts before the password is checked (see passwordLogin); a lock that ran out starts the count again
  const n = (m && !m.until ? m.n : 0) + 1;
  if (roomMisses.size > 10_000) roomMisses.clear();
  roomMisses.set(key, n >= ROOM_TRIES ? { n: 0, until: now + ROOM_LOCK_MS } : { n, until: 0 });
  const stored = g.passHash;
  if (!(await checkPassword(String(req.body?.password ?? ''), stored)) || (g.passHash && g.passHash !== stored)) return bad(res, 'Otaq şifrəsi səhvdir', 403);
  roomMisses.delete(key);
  if (games.get(g.id) !== g || g.status !== 'lobby') return bad(res, 'Bu otaq artıq gözləmir', 404);
  res.json({ id: g.id, code: g.code });
}));

app.get('/api/games/:id', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const id = String(req.params.id);
  const g = getGame(id);
  if (!g || !g.seats.some((s) => s.userId === u.id)) {
    // a waiting room that closed by itself: say why, to the people who sat in it
    if (!g && closedLobbies.get(id)?.users.includes(u.id)) return void res.status(410).json({ error: LOBBY_CLOSED, params: { m: lobbyMinutes() }, closed: true });
    return bad(res, 'Oyun tapılmadı', 404);
  }
  res.json(summary(g, u.id));
});

app.post('/api/games/:id/start', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g) return bad(res, 'Oyun tapılmadı', 404);
  if (g.hostId !== u.id) return bad(res, 'Oyunu ancaq yaradan başlada bilər', 403);
  if (g.status !== 'lobby') return bad(res, 'Oyun artıq başlayıb');
  if (g.seats.length + g.settings.aiCount < 2) return bad(res, 'Ən azı 2 oyunçu lazımdır');
  startGame(g);
  delete g.talk;
  saveGame(g, true);
  ping(g);
  res.json(summary(g, u.id));
});

app.get('/api/games/:id/state', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid) return bad(res, 'Oyun tapılmadı', 404);
  if (!g.state) return bad(res, 'Oyun hələ başlamayıb');
  const clientRev = Number(req.query.rev);
  if (Number.isInteger(clientRev) && clientRev >= 0 && clientRev === (g.rev ?? 0)) {
    return void res.json({ unchanged: true, rev: g.rev ?? 0 });
  }
  const sinceRound = Number(req.query.since ?? 0);
  res.json({
    rev: g.rev ?? 0,
    me: pid,
    view: viewFor(g.state, pid, g.memory?.[pid]),
    status: g.status,
    submitted: pid in g.orders,
    draftOrders: (pid in g.orders) ? [] : (g.drafts?.[pid] ?? []),
    waitingFor: waitingFor(g).map((id) => g.state!.players.find((p) => p.id === id)?.name ?? id),
    deadline: g.deadline,
    // people who seem to have left (their seat can be handed to the computer)
    away: awayPlayers(g).filter((id) => id !== pid),
    host: g.hostId === u.id,
    // replay of the last round, only if the client hasn't seen it yet
    replay:
      g.lastFrames && g.lastRound && g.lastRound > sinceRound
        ? { round: g.lastRound, frames: compactFrames(g.lastFrames, pid, g.memoryBefore?.[pid]), before: viewFor(g.lastFrames[0].state, pid, g.memoryBefore?.[pid]) }
        : undefined,
  });
});

app.post('/api/games/:id/orders', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  if (Number(req.body?.round) !== g.state.round) return bad(res, 'Bu tur artıq bitib', 409);
  if (isBot(g.state.players.find((p) => p.id === pid)!)) return bad(res, 'Dövlətini indi kompüter idarə edir. Əvvəlcə idarəni geri al', 409);
  const orders = Array.isArray(req.body?.orders) ? (req.body.orders as Order[]).slice(0, 300) : [];
  g.orders[pid] = orders;
  if (g.drafts) delete g.drafts[pid];
  g.seats[Number(pid.slice(1))].missed = 0;
  saveGame(g);
  maybeResolve(g);
  if (g.status === 'playing' && g.state.round === Number(req.body?.round)) ping(g);
  res.json({ ok: true, round: g.state.round });
});

// Changed your mind after "Göndər": take your orders back while the others are still playing.
// Gives back what was sent so the client can show it again; refused once the round has been played.
app.post('/api/games/:id/orders/withdraw', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  if (Number(req.body?.round) !== g.state.round) return bad(res, 'Bu tur artıq bitib', 409);
  const orders = g.orders[pid];
  if (!orders) return void res.json({ ok: true, orders: [] });
  delete g.orders[pid];
  g.drafts ??= {};
  g.drafts[pid] = orders;
  saveGame(g);
  ping(g);
  res.json({ ok: true, orders });
});

// Auto-save draft orders as the player builds/moves (does NOT submit the turn)
app.post('/api/games/:id/orders/draft', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  if (Number(req.body?.round) !== g.state.round) return bad(res, 'Bu tur artıq bitib', 409);
  if (pid in g.orders) return void res.json({ ok: true, round: g.state.round });
  if (isBot(g.state.players.find((p) => p.id === pid)!)) return void res.json({ ok: true, round: g.state.round });
  const orders = Array.isArray(req.body?.orders) ? (req.body.orders as Order[]).slice(0, 300) : [];
  g.drafts ??= {};
  g.drafts[pid] = orders;
  saveGame(g, false, true);
  res.json({ ok: true, round: g.state.round });
});

// Withdraw one of your own pending diplomacy offers. Refund any resources reserved when it was sent.
app.post('/api/games/:id/offers/withdraw', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  const offerId = String(req.body?.offerId ?? '');
  if (!offerId) return bad(res, 'Təklif tapılmadı');
  const offer = g.state.diplomacy?.offers.find((item) => item.id === offerId);
  if (!offer || offer.from !== pid) return bad(res, 'Təklif tapılmadı və ya sənə aid deyil', 404);
  refundOffer(g.state, offer);
  removeOffer(g.state, offerId);
  saveGame(g);
  ping(g);
  res.json({ ok: true });
});

// A player left: the computer plays their empire (units, cities, resources, treaties and team stay as they are).
// Anyone still playing in the game may do it, but only for a seat that looks gone (silent rounds or no connection).
app.post('/api/games/:id/replace-with-bot', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  const me = g.state.players.find((p) => p.id === pid);
  if (!me || !me.alive || isBot(me)) return bad(res, 'Bunu ancaq oyunda olan oyunçu edə bilər', 403);
  // only the room's owner hands a seat to the computer (a joiner could put the host or anyone out);
  // when the owner is the one away, the server's own five-minute rule (autoTakeoverAway) still applies
  if (g.hostId !== u.id) return bad(res, 'Oyunçunu yalnız otağı quran kompüterə verə bilər', 403);
  const target = g.state.players.find((p) => p.id === String(req.body?.playerId ?? ''));
  if (!target || target.isAI || !target.alive) return bad(res, 'Oyunçu tapılmadı', 404);
  if (target.id === pid) return bad(res, 'Öz yerini kompüterə verə bilməzsən');
  if (isBot(target)) return void res.json({ ok: true });
  if (!awayPlayers(g).includes(target.id)) return bad(res, 'Bu oyunçu hələ oyundadır', 409);
  target.controlledBy = 'bot';
  delete g.orders[target.id];
  saveGame(g);
  pingBot(g, target.id, true, me.name);
  ping(g);
  maybeResolve(g);
  res.json({ ok: true });
});

/** Everyone else gave up: when every other person in the game has surrendered (or is out of the game),
 *  the one person still playing wins, with their allies. Computer rivals don't stop it: the people
 *  surrendered to this player. Returns true when the game ended. */
function lastStandingWins(g: Game): boolean {
  const s = g.state;
  if (!s || g.status !== 'playing' || g.seats.length < 2) return false;
  const humans = g.seats.map((_, i) => s.players[i]).filter((p): p is NonNullable<typeof p> => !!p);
  if (!humans.some((p) => p.surrendered)) return false;
  const left = humans.filter((p) => p.alive && !p.surrendered);
  if (left.length !== 1) return false;
  const win = left[0];
  s.over = true;
  s.winner = win.id;
  s.winners = [win.id, ...s.players.filter((p) => p.alive && p.id !== win.id && relation(s, win.id, p.id) === 'alliance').map((p) => p.id)];
  g.status = 'over';
  g.deadline = undefined;
  g.orders = {};
  g.drafts = {};
  saveGame(g, true);
  creditOnlineGame(g, true);
  ping(g);
  return true;
}

// "Təslim ol": the player gives up. The computer plays their empire from now on (units, cities and
// treaties stay) and they can't take it back. If only one person is left playing, that person wins.
app.post('/api/games/:id/surrender', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  const me = g.state.players.find((p) => p.id === pid);
  if (!me || !me.alive) return bad(res, 'Bunu ancaq oyunda olan oyunçu edə bilər', 403);
  if (me.surrendered) return void res.json({ ok: true });
  me.surrendered = true;
  me.controlledBy = 'bot';
  delete g.orders[pid];
  if (g.drafts) delete g.drafts[pid];
  const seat = g.seats[Number(pid.slice(1))];
  seat.missed = 0;
  delete seat.awaySince;
  seat.surrenderedAt = Date.now();
  seat.surrenderRound = g.state.round;
  pingBot(g, pid, true, me.name, true);
  if (lastStandingWins(g)) return void res.json({ ok: true, over: true });
  saveGame(g);
  ping(g);
  maybeResolve(g);
  res.json({ ok: true });
});

// Before the "Təslim ol" question: would giving up now still count as a loss (Qut, a point), or pay nothing?
app.get('/api/games/:id/surrender', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  if (!g || !pidOf(g, u.id) || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  const minutes = (Date.now() - (g.startedAt ?? g.createdAt)) / 60_000;
  const min = QUT.online.surrenderMinMinutes;
  res.json({ minutes: Math.floor(minutes), minMinutes: min, counts: minutes >= min, minutesLeft: Math.max(0, Math.ceil(min - minutes)), lossQut: QUT.online.loss });
});

// back in the game: take your empire back from the computer (from the next orders on)
app.post('/api/games/:id/take-back', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const g = getGame(String(req.params.id));
  const pid = g ? pidOf(g, u.id) : undefined;
  if (!g || !pid || !g.state) return bad(res, 'Oyun tapılmadı', 404);
  if (g.status !== 'playing') return bad(res, 'Oyun bitib');
  const me = g.state.players.find((p) => p.id === pid)!;
  if (me.surrendered) return bad(res, 'Təslim olmusan — idarəni geri almaq olmaz', 409);
  if (me.controlledBy === 'bot') {
    me.controlledBy = 'human';
    const seat = g.seats[Number(pid.slice(1))];
    seat.missed = 0;
    delete seat.awaySince;
    saveGame(g);
    pingBot(g, pid, false, me.name);
    ping(g);
  }
  res.json({ ok: true });
});

// ---------- achievements ----------

app.get('/api/achievements', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const queued = achQueue.filter((j) => j.userId === u.id).length;
  res.json({ ...snapshot(u.ach), queued });
});

// an offline game played to its end (or left): its settings and the person's orders, replayed here
app.post('/api/achievements/offline', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const entitlements = { ...u, premium: hasPremium(u) };
  const checked = checkRecord(req.body?.record, (civId, level) => ownsLevel(entitlements, civId, level));
  if ('error' in checked) return bad(res, checked.error);
  const key = recordKey(checked.rec);
  const a = ensureAch(u);
  if (a.games.includes(key) || achQueue.some((j) => j.userId === u.id && j.key === key)) return void res.json({ ok: true, duplicate: true });
  if (achQueue.filter((j) => j.userId === u.id).length >= ACH_QUEUE_PER_USER || achQueue.length >= ACH_QUEUE_MAX) return bad(res, 'Server məşğuldur: oyun bir az sonra yoxlanılacaq', 429);
  const file = queueFile(u.id, key);
  const job = { userId: u.id, key, pid: checked.pid, rec: checked.rec };
  try { fs.writeFileSync(file, JSON.stringify(job)); }
  catch (e) { console.error('achievements: queue write failed', e); return bad(res, 'Server məşğuldur: oyun bir az sonra yoxlanılacaq', 503); }
  achQueue.push({ ...job, file });
  void runAchQueue();
  res.json({ ok: true, queued: true });
});

// the title and frame shown on the profile (only earned ones)
app.post('/api/achievements/profile', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const err = setProfile(ensureAch(u), req.body ?? {});
  if (err) return bad(res, err);
  usersDirty = true;
  void saveUsers();
  res.json(snapshot(u.ach));
});

// ---------- reports: a player tells us about another player (an offensive name, cheating, abuse) ----------
// Usernames are the only text players write that others see, so a report is about a player. It reaches the admins
// at once (an e-mail when mail is set up, and the admin panel's «Şikayətlər» list); an admin renames the player,
// blocks them or closes the report as unfounded. Turkey's law 5651 art. 5 and the EU DSA art. 16 ask for a way to
// report content and for action on it; the privacy rules say how long that takes.

interface Report {
  id: string;
  at: number;
  /** who reported (null once that account is deleted) */
  reporterId: string | null;
  reporterName: string;
  targetId: string | null;
  /** the name the player had when reported (what the admin judges) */
  targetName: string;
  reason: 'name' | 'cheat' | 'abuse' | 'other';
  note: string;
  gameId?: string;
  status: 'open' | 'done';
  action?: 'rename' | 'ban' | 'dismiss';
  doneAt?: number;
  by?: string;
}
const REPORTS_FILE = path.join(DATA_DIR, 'reports.json');
let reports: Report[] = [];
function loadReports() {
  try { reports = JSON.parse(fs.readFileSync(REPORTS_FILE, 'utf8')) as Report[]; } catch { reports = []; }
  pruneReports();
}
/** The rules promise that a closed report is kept 1 year, then deleted */
const REPORT_KEEP_MS = 365 * 24 * 3600 * 1000;
function pruneReports(now = Date.now()) {
  const before = reports.length;
  reports = reports.filter((r) => r.status === 'open' || (r.doneAt ?? r.at) > now - REPORT_KEEP_MS);
  return reports.length !== before;
}
const saveReports = () => { pruneReports(); return atomicWrite(REPORTS_FILE, JSON.stringify(reports)).catch((e) => console.error('save reports', e)); };
setInterval(() => { if (pruneReports()) void saveReports(); }, 24 * 3600 * 1000).unref();
/** A deleted account leaves no trace in reports: its id goes, a report about it is closed */
function forgetInReports(id: string) {
  let changed = false;
  for (const r of reports) {
    if (r.reporterId === id) { r.reporterId = null; r.reporterName = ''; changed = true; }
    if (r.targetId === id) {
      r.targetId = null;
      if (r.status === 'open') { r.status = 'done'; r.doneAt = Date.now(); r.by = 'hesab silindi'; }
      changed = true;
    }
  }
  if (changed) saveReports();
}
const REPORT_REASONS = ['name', 'cheat', 'abuse', 'other'] as const;
const REPORTS_PER_DAY = 10;

/** Who a report is about: a player the reporter knows (friend, request, invite) or sits with in a game */
function reportTarget(u: User, body: Record<string, unknown> | undefined): { target?: User; gameId?: string; error?: string } {
  const gameId = String(body?.gameId ?? '');
  if (gameId) {
    const g = games.get(gameId) ?? getGame(gameId);
    if (!g || !g.seats.some((s) => s.userId === u.id)) return { error: 'Oyun tapılmadı' };
    const seat = g.seats[Math.floor(Number(body?.seat))];
    const target = seat ? users.get(seat.userId) : undefined;
    return target ? { target, gameId } : { error: 'Oyunçu tapılmadı' };
  }
  const id = String(body?.userId ?? '');
  const known = [u.friends, u.friendIn, u.friendOut].some((l) => l?.includes(id)) || (u.invites ?? []).some((x) => x.from === id);
  const target = known ? users.get(id) : undefined;
  return target ? { target } : { error: 'Oyunçu tapılmadı' };
}

async function mailAdmins(subject: string, text: string) {
  if (!mailer) return;
  const to = ADMIN_EMAILS.size ? [...ADMIN_EMAILS] : [privacy.email];
  try { await mailer.sendMail({ from: MAIL_FROM, to, subject, text }); } catch (e) { console.error('admin mail', e); }
}

app.post('/api/report', auth, (req, res) => {
  const u = (req as AuthedRequest).user;
  const reason = String(req.body?.reason ?? '') as Report['reason'];
  if (!REPORT_REASONS.includes(reason)) return bad(res, 'Şikayətin səbəbini seç');
  const t = reportTarget(u, req.body);
  if (!t.target) return bad(res, t.error ?? 'Oyunçu tapılmadı', 404);
  if (t.target.id === u.id) return bad(res, 'Özündən şikayət edə bilməzsən');
  const day = Date.now() - 24 * 3600_000;
  if (reports.filter((r) => r.reporterId === u.id && r.at > day).length >= REPORTS_PER_DAY) return bad(res, 'Bu gün çox şikayət göndərmisən. Sabah yenidən cəhd et.', 429);
  if (reports.some((r) => r.status === 'open' && r.reporterId === u.id && r.targetId === t.target!.id)) return void res.json({ ok: true, already: true });
  const r: Report = {
    id: crypto.randomBytes(8).toString('hex'),
    at: Date.now(),
    reporterId: u.id,
    reporterName: u.name,
    targetId: t.target.id,
    targetName: t.target.name,
    reason,
    note: String(req.body?.note ?? '').trim().slice(0, 300),
    gameId: t.gameId,
    status: 'open',
  };
  reports.push(r);
  saveReports();
  const why = { name: 'təhqiramiz ad', cheat: 'saxtakarlıq', abuse: 'təhqir / təhdid', other: 'başqa' }[reason];
  void mailAdmins(`Tengri — yeni şikayət: ${r.targetName}`, `${r.reporterName} oyunçu «${r.targetName}» haqqında şikayət etdi.\nSəbəb: ${why}${r.note ? `\nQeyd: ${r.note}` : ''}\n\nAdmin panelində «Şikayətlər» bölməsinə bax.`);
  res.json({ ok: true });
});

// ---------- start ----------

load();
loadReports();
loadAchQueue();
payLastWeek();
setInterval(payLastWeek, 3_600_000);
// games left only to the computer before this rule existed, and old empty lobbies
for (const g of games.values()) closeAbandoned(g);
dropStaleLobbies();

// ---------- admin panel: /admin (page) and /api/admin/* ----------
// Admins are normal accounts whose e-mail is listed in ADMIN_EMAILS (server/.env).
const ADMIN_EMAILS = new Set(
  (process.env.ADMIN_EMAILS ?? '')
    .split(/[,\s]+/)
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean),
);
// Moderators (MODERATOR_EMAILS, or given the role in the panel) see the analytics pages without money, e-mail
// addresses or any change. A super admin can also be given in the panel; the env's admins always stay super.
const MODERATOR_EMAILS = new Set(
  (process.env.MODERATOR_EMAILS ?? '')
    .split(/[,\s]+/)
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean),
);
const STARTED_AT = Date.now();
function staffRole(u: User): 'super' | 'moderator' | undefined {
  if (!u.email) return undefined;
  if (ADMIN_EMAILS.has(u.email)) return 'super';
  return ANALYTICS.roleOf(u.email) ?? (MODERATOR_EMAILS.has(u.email) ? 'moderator' : undefined);
}
const isAdmin = (u: User) => staffRole(u) === 'super';
/** Admin accounts always receive Premium entitlements, independently of the stored flag. */
const hasPremium = (u: User) => !!u.premium || isAdmin(u);

function adminAuth(req: Request, res: Response, next: NextFunction) {
  auth(req, res, () => {
    if (!isAdmin((req as AuthedRequest).user)) return void res.status(403).json({ error: 'Admin icazəsi yoxdur' });
    next();
  });
}

const online = (id: string) => [...(sockets.get(id) ?? [])].some((w) => w.readyState === WebSocket.OPEN);
/**
 * A person's games, from the index: games in RAM as they are, unfinished ones loaded from disk (they are few and
 * the callers change them), finished ones as their index record. No game file is parsed just to list games.
 */
const gamesOf = (id: string): Game[] => {
  const out: Game[] = [];
  for (const m of gameIndex.values()) {
    if (!m.seats.some((s) => s.userId === id)) continue;
    const g = games.get(m.id) ?? (m.status !== 'over' ? getGame(m.id) : undefined);
    out.push(g ?? gameFromMeta(m));
  }
  for (const g of games.values()) if (!gameIndex.has(g.id) && g.seats.some((s) => s.userId === id)) out.push(g);
  return out;
};
/** Only the index records (for counts): loads nothing */
const metasOf = (id: string): GameMeta[] => [...gameIndex.values()].filter((m) => m.seats.some((s) => s.userId === id));

// ---------- the admin audit log ----------
// Every POST to /api/admin/* by a staff member is recorded once the answer is sent: who, what, which account, the
// account's state before and after (Qut, premium, ban, rulers), the request without secrets, the reason and the
// answer's status. The analytics routes write their own, more detailed, entries.
const auditSnap = (x?: User) => (x ? { qut: x.wallet?.qut ?? 0, premium: !!x.premium, banned: !!x.banned, rulers: (x.owned ?? []).length, gifts: (x.gifts ?? []).length, refunds: (x.purchases ?? []).filter((p) => p.revoked).length } : null);
const auditBody = (b: unknown) => {
  if (!b || typeof b !== 'object') return null;
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(b as Record<string, unknown>)) {
    if (/pass|token|secret|confirm/i.test(k)) { out[k] = '[hidden]'; continue; }
    out[k] = typeof v === 'string' ? v.slice(0, 200) : v;
  }
  return out;
};
app.use('/api/admin', (req, res, next) => {
  if (req.method !== 'POST' || req.path.startsWith('/analytics/')) return next();
  const route = req.path;
  const m = /^\/users\/([^/]+)(?:\/[a-z-]+)?$/.exec(route);
  const targetId = m && m[1] !== 'create' ? decodeURIComponent(m[1]) : typeof req.body?.to === 'string' && req.body.to !== 'all' ? req.body.to : null;
  const before = auditSnap(targetId ? users.get(targetId) : undefined);
  res.on('finish', () => {
    const who = (req as Partial<AuthedRequest>).user;
    // nobody signed in, or not an admin: the request changed nothing
    if (!who || res.statusCode === 401 || res.statusCode === 403) return;
    try {
      ANALYTICS.audit({
        adminId: who.id, adminEmail: who.email, role: staffRole(who), action: `POST ${targetId && m ? route.replace(/^\/users\/[^/]+/, '/users/:id') : route}`,
        targetUser: targetId, previousValue: before ?? undefined,
        newValue: { request: auditBody(req.body), after: targetId ? auditSnap(users.get(targetId)) : undefined },
        reason: typeof req.body?.reason === 'string' ? req.body.reason : null, ref: req.get('Idempotency-Key') ?? null, status: res.statusCode,
      });
    } catch (e) { console.error('audit: write failed', e); }
  });
  next();
});

// The admin panel lives only at the private ADMIN_PATH from server/.env (server/admin-path.ts):
//   …/<ADMIN_PATH>/            the panel (server/admin.html): one page, one menu, the numbers first
//   …/<ADMIN_PATH>/analytics   the same page (old bookmarks of the former analytics page keep working)
// /admin and /admin/analytics are not routes any more and answer 404 like any unknown page. Without a valid
// ADMIN_PATH the panel pages are closed everywhere. The /api/admin/* calls keep their own sign-in and e-mail check.
const ADMIN = adminPathFrom(process.env.ADMIN_PATH);
if (ADMIN.error) console.error(`Admin panel closed: ${ADMIN.error}`);
if (ADMIN.path) {
  // the pages learn how many path parts the panel address has (never the address itself), so they can find the
  // server's root in front of it: <html … data-admin-depth="N">
  const html = new Map<string, string>();
  const page = (file: string) => (_req: Request, res: Response) => {
    for (const [k, v] of Object.entries(ADMIN_PAGE_HEADERS)) res.setHeader(k, v);
    let text = html.get(file);
    if (text === undefined) {
      text = fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), file), 'utf8').replace('<html lang="az">', `<html lang="az" data-admin-depth="${ADMIN.depth}">`);
      html.set(file, text);
    }
    res.type('html').send(text);
  };
  // without the trailing slash the panel's relative links would lose the last part: add it (relative redirect to
  // the last part + "/", so it also works behind a proxy that keeps a prefix in front)
  app.get(`/${ADMIN.path}`, (req, res, next) => (req.path === `/${ADMIN.path}` ? res.redirect(301, `${ADMIN.path.split('/').pop()}/`) : next()));
  app.get(`/${ADMIN.path}/`, page('admin.html'));
  app.get(`/${ADMIN.path}/analytics`, page('admin.html'));
}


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
    play: { configured: PLAY_ON, recheck: recheckPlayPurchases },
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

app.post('/api/admin/users/create', adminAuth, later(async (req, res) => {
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
  const passHash = await hashPassword(password);
  if (byEmail.has(email)) return bad(res, 'Bu e-poçt artıq istifadə olunur', 409);
  if (byUsername.has(username.toLowerCase())) {
    return bad(res, 'Bu username artıq tutulub', 409);
  }

  const u: User = {
    id: newId(),
    name,
    username,
    email,
    passHash,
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
}));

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
    invite: inviteAdmin(u),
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

// a notification to every phone that takes news (coupons, a new version, an event). {dry:true} only counts
app.post('/api/admin/push', adminAuth, later(async (req, res) => {
  const title = String(req.body?.title ?? '').trim().slice(0, 60);
  const body = String(req.body?.body ?? '').trim().slice(0, 180);
  const list = [...users.values()].filter((x) => devicesFor(x, 'news').length);
  const phones = list.reduce((a, x) => a + devicesFor(x, 'news').length, 0);
  if (req.body?.dry === true) return void res.json({ ok: true, on: PUSH.on, players: list.length, phones, dry: true });
  if (!title || !body) return bad(res, 'Başlıq lazımdır');
  let sent = 0;
  for (const x of list) sent += await PUSH.send(x, 'news', () => ({ title, body }));
  res.json({ ok: true, players: list.length, phones, sent, error: sent < phones ? PUSH.lastError : '' });
}));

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

// A letter about the codes a player has not used yet, to every account that still has one: only codes that work
// now (on, in their dates, with uses left), each account its own list. The letter's button takes them
// (godot/scripts/mail.gd). A second click does not write the same list to anyone again. { dry: true } only counts.
const PROMO_LETTER = 'Götürmədiyin kupon var: {codes}. «Kuponu götür» düyməsinə bas və ya kodu Kupon bölməsində yaz.';
app.post('/api/admin/promos/remind', adminAuth, (req, res) => {
  const now = Date.now();
  const open = ECONOMY.promoList().filter((p) => !p.disabled && !(p.starts && now < p.starts) && !(p.ends && now > p.ends) && !(p.maxUses && p.uses >= p.maxUses));
  const used = new Map(open.map((p) => [p.code, new Set(ECONOMY.promoRedeemers(p.code).map((r) => r.userId))]));
  const dry = req.body?.dry === true;
  let sent = 0;
  for (const u of users.values()) {
    if (u.banned) continue;
    const left = open.filter((p) => !used.get(p.code)!.has(u.id));
    const codes = left.map((p) => p.code).sort().join(', ');
    if (!codes || (u.mail ?? []).some((m) => m.bodyKey === PROMO_LETTER && m.params?.codes === codes)) continue;
    sent++;
    if (dry) continue;
    sendMail(u, { kind: 'system', key: 'Kupon kodu', bodyKey: PROMO_LETTER, params: { codes, qut: left.reduce((a, p) => a + p.qut, 0) } }, now);
    pingUser(u.id, 'mail');
    if (!online(u.id)) void PUSH.send(u, 'news', couponText(left.reduce((a, p) => a + p.qut, 0)));
  }
  if (sent && !dry) saveUsers();
  res.json({ ok: true, sent, codes: open.map((p) => p.code), dry });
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
  try { await mailer.sendMail({ from: MAIL_FROM, replyTo: privacy.email, ...m }); return 'sent'; } catch (e) { console.error('complaint mail', e); return 'failed'; }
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
  delete u.push;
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

// The website's ruler, kingdom and translated home pages (server/site-pages.ts), made when asked for
{
  const { pages, sitemap } = buildSitePages(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'website'));
  app.get('/sitemap-rulers.xml', (_req, res) => void res.type('application/xml').send(sitemap()));
  app.get(/^\/(?:(?:az|tr|ru|es|pt|de|fr|id|zh|ja|ko)(?:\/|$)|rulers(?:\/|$)|kingdoms(?:\/|$))/, (req, res, next) => {
    const page = pages.get(req.path);
    if (page) return void res.type('html').setHeader('Cache-Control', 'no-cache').send(page());
    // one address per page: without the last slash → with it
    if (pages.has(req.path + '/')) return void res.redirect(301, req.path + '/');
    next();
  });
}

// The official website (website/: the home page, its styles and scripts, robots.txt, sitemap.xml). Caddy can serve
// these files itself, but the server serves them too, so https://tengriwarofkhans.com/ shows the site whatever
// proxy is in front. After every route above, so a file never shadows the API, the legal pages or the admin panel.
// README.md and hidden files are not served.
{
  const site = express.static(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'website'), {
    index: 'index.html',
    dotfiles: 'ignore',
    redirect: false,
    setHeaders: (res, file) => {
      if (file.endsWith('.html')) res.setHeader('Cache-Control', 'no-cache');
    },
  });
  app.use((req, res, next) => (/^\/readme\.md$/i.test(req.path) ? next() : site(req, res, next)));
}

// Anything else: a plain 404 (no framework page that names the software)
app.use((req, res) => {
  if (req.path.startsWith('/api/')) return void res.status(404).json({ error: 'Tapılmadı' });
  res.status(404).type('text/plain').send('Not found');
});

const server = http.createServer(app);
const wss = new WebSocketServer({ server, verifyClient: ({ req }) => new URL(stripBase(req.url ?? '/'), 'http://x').pathname === '/ws' });
wss.on('connection', (ws, req) => {
  const token = new URL(req.url ?? '', 'http://x').searchParams.get('token') ?? '';
  const u = byToken.get(token);
  if (!u || !u.email || u.banned) return ws.close(4001, 'auth');
  if (!sockets.has(u.id)) sockets.set(u.id, new Set());
  sockets.get(u.id)!.add(ws);
  NUDGES.seen(u.id);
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
  console.log(`Tengri server on :${PORT}, data in ${DATA_DIR}, admins: ${ADMIN_EMAILS.size}, admin panel: ${ADMIN.path ? 'on (private ADMIN_PATH)' : 'closed (no valid ADMIN_PATH)'}, e-mail login: ${EMAIL_AUTH ? `SMTP (${SMTP_HOST}:${SMTP_PORT})` : DEV_SHOW_CODE ? 'dev codes' : 'OFF — configure SMTP_HOST / SMTP_USER / SMTP_PASS / MAIL_FROM'}`),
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
