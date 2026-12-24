// Friend invites: every account has a short code. A new player types it at sign-up or later (within
// qut.invite.days of making the account); the two become friends at once. When the new player finishes their
// first online game that counts (src/game/wallet.ts gameBlocker: another person, no early surrender, long
// enough, played in person), both get qut.invite.qut Qut, once. The numbers are in shared/store.json → qut.invite.
//
// Against abuse:
//   - a code works only while the new account is younger than `days`; an account types one code, ever
//   - one's own code is refused
//   - accounts on the same device get no reward: the app sends its random installation id (user://install.cfg,
//     the same id as the analytics one; a reinstall makes a new one) only with the invite requests, and the server
//     keeps a hash of it (never the id itself)
//   - the one who invites is paid for at most `maxRewards` invites; the new player still gets theirs
// Everything here is pure: the server (index.ts) keeps the accounts, pays through the economy and saves.
import crypto from 'node:crypto';
import { QUT } from '../src/game/wallet';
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

export const INVITE = QUT.invite;
const DAY = 86_400_000;
/** no 0/O, 1/I/L: a code read aloud or from a screenshot is typed right */
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const CODE_LENGTH = 6;
/** how many devices are kept per account (newest last) */
const DEVICES_KEPT = 5;

export interface InvitedBy {
  /** the account whose code was typed */
  id: string;
  at: number;
  /** hash of the device the code was typed on (missing = the app sent none) */
  device?: string;
  /** when the reward was decided (paid or refused): it is decided once */
  decidedAt?: number;
  /** what was decided: 'paid' (both), 'invitee-only' (the inviter had reached maxRewards), 'same-device' */
  result?: 'paid' | 'invitee-only' | 'same-device';
}

export interface InviteAccount {
  id: string;
  name: string;
  createdAt: number;
  banned?: boolean;
  inviteCode?: string;
  invitedBy?: InvitedBy;
  /** hashes of the devices this account used for invites (getting its code, typing one) */
  inviteDevices?: string[];
  /** how many accounts typed this account's code */
  invitedCount?: number;
  /** how many of those paid this account */
  invitesRewarded?: number;
}

/** A new code nobody has (rand: 0 ≤ r < 1) */
export function makeCode(rand: () => number, taken: (code: string) => boolean): string {
  for (;;) {
    let c = '';
    for (let i = 0; i < CODE_LENGTH; i++) c += ALPHABET[Math.floor(rand() * ALPHABET.length)];
    if (!taken(c)) return c;
  }
}

/** A code as typed: spaces and dashes out, capitals (a Turkish "i" too); null when it cannot be a code.
 *  Codes have no 0/O or 1/I/L, so a code with one of those was mistyped. */
export function normInviteCode(s: unknown): string | null {
  const c = String(s ?? '').replace(/[\s-]/g, '').replace(/[İı]/g, 'I').replace(/\u0307/g, '').toUpperCase();
  if (c.length !== CODE_LENGTH) return null;
  return [...c].every((ch) => ALPHABET.includes(ch)) ? c : null;
}

/** The hash kept for an installation id sent by the app ('' when it is not one) */
export function deviceHash(installationId: unknown): string {
  const id = String(installationId ?? '').trim();
  if (!/^i[0-9a-f]{16,64}$/.test(id)) return '';
  return crypto.createHash('sha256').update(`tengri-invite:${id}`).digest('hex').slice(0, 32);
}

/** Remember a device for this account (most recent last, a few kept) */
export function noteDevice(u: InviteAccount, hash: string) {
  if (!hash) return;
  const list = (u.inviteDevices ?? []).filter((h) => h !== hash);
  list.push(hash);
  u.inviteDevices = list.slice(-DEVICES_KEPT);
}

/** Can this account still type a code? */
export const canEnterCode = (u: InviteAccount, now: number) => !u.invitedBy && now - u.createdAt <= INVITE.days * DAY;
/** Whole days left to type a code (0 when it cannot) */
export const daysLeft = (u: InviteAccount, now: number) => (canEnterCode(u, now) ? Math.max(1, Math.ceil((u.createdAt + INVITE.days * DAY - now) / DAY)) : 0);

/** Why this account cannot use that code: { error, params } for the app to translate; null when it can */
export function redeemBlocker(u: InviteAccount, inviter: InviteAccount | undefined, now: number): { error: string; params?: Record<string, string | number> } | null {
  if (!inviter || inviter.banned) return { error: 'Bu dəvət kodu tapılmadı' };
  if (inviter.id === u.id) return { error: 'Öz dəvət kodunu yaza bilməzsən' };
  if (u.invitedBy) return { error: 'Sən artıq bir dəvət kodu yazmısan' };
  if (now - u.createdAt > INVITE.days * DAY) return { error: 'Dəvət kodu yalnız hesab açılandan sonra {days} gün ərzində yazıla bilər', params: { days: INVITE.days } };
  return null;
}

/** Write down that `u` typed `inviter`'s code from that device (the caller makes them friends and saves) */
export function redeem(u: InviteAccount, inviter: InviteAccount, device: string, now: number) {
  u.invitedBy = device ? { id: inviter.id, at: now, device } : { id: inviter.id, at: now };
  noteDevice(u, device);
  inviter.invitedCount = (inviter.invitedCount ?? 0) + 1;
}

/** Do the two accounts share a device the invite requests came from? */
export function sameDevice(u: InviteAccount, inviter: InviteAccount): boolean {
  const theirs = new Set(inviter.inviteDevices ?? []);
  if (u.invitedBy?.device && theirs.has(u.invitedBy.device)) return true;
  return (u.inviteDevices ?? []).some((h) => theirs.has(h));
}

/** Who gets the invite's Qut when the new player has finished their first game that counts */
export function rewardPlan(u: InviteAccount, inviter: InviteAccount | undefined): { invitee: boolean; inviter: boolean; result: NonNullable<InvitedBy['result']> } {
  if (inviter && sameDevice(u, inviter)) return { invitee: false, inviter: false, result: 'same-device' };
  if (!inviter || inviter.banned || (inviter.invitesRewarded ?? 0) >= INVITE.maxRewards) return { invitee: true, inviter: false, result: 'invitee-only' };
  return { invitee: true, inviter: true, result: 'paid' };
}

/** The new player finished an online game; `blocker` is why it does not count ('' = it counts: gameBlocker).
 *  The first game that counts decides the reward, once: the plan is written on the account and returned;
 *  null when there is nothing to decide (no code typed, decided before, or the game does not count). */
export function decideInvite(u: InviteAccount, inviter: InviteAccount | undefined, blocker: string, now: number) {
  const ib = u.invitedBy;
  if (!ib || ib.decidedAt || blocker) return null;
  const plan = rewardPlan(u, inviter);
  ib.decidedAt = now;
  ib.result = plan.result;
  return plan;
}

// ---------- the page a shared link opens: /invite/<CODE> ----------

const UI: Record<string, Record<string, string>> = { de: de.ui, en: en.ui, es: es.ui, fr: fr.ui, id: idn.ui, ja: ja.ui, ko: ko.ui, pt: pt.ui, ru: ru.ui, tr: tr.ui, zh: zh.ui } as never;
export const PAGE_LANGS = ['az', ...Object.keys(UI)];
const PLAY_URL = 'https://play.google.com/store/apps/details?id=net.ocaq.tengri';
const esc = (v: unknown) => String(v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);

/** The page's language: ?lang=, else the browser's first language the game has, else English */
export function pageLang(query: unknown, acceptLanguage: string | undefined): string {
  const q = String(query ?? '').toLowerCase();
  if (PAGE_LANGS.includes(q)) return q;
  for (const part of String(acceptLanguage ?? '').split(',')) {
    const l = part.trim().slice(0, 2).toLowerCase();
    if (PAGE_LANGS.includes(l)) return l;
  }
  return 'en';
}

/** The invite page: the code in large letters, how to use it, where to get the game. `code` is already a valid code. */
export function invitePage(code: string, lang: string, site: string): string {
  const t = (s: string, p: Record<string, string | number> = {}) =>
    (lang === 'az' ? s : (UI[lang]?.[s] ?? s)).replace(/\{(\w+)\}/g, (_, k) => String(p[k] ?? ''));
  const title = t('Dostun səni Tengri: War of Khans oyununa dəvət edir');
  return `<!doctype html><html lang="${esc(lang)}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)}</title><meta name="robots" content="noindex">
<style>body{margin:0;font-family:system-ui,sans-serif;background:#1c1510;color:#f3e6cc;display:flex;min-height:100vh;align-items:center;justify-content:center}
main{max-width:460px;padding:28px 22px;text-align:center}h1{font-size:24px;line-height:1.3;color:#e8b64c}p{font-size:17px;line-height:1.5}
.code{font-size:40px;letter-spacing:6px;font-weight:700;background:#2b2017;border:2px solid #e8b64c;border-radius:14px;padding:14px 10px;margin:8px 0 20px;user-select:all}
a.btn{display:block;margin:12px 0;padding:14px;border-radius:12px;background:#e8b64c;color:#1c1510;font-weight:700;text-decoration:none;font-size:18px}a.btn.alt{background:#3a2c20;color:#f3e6cc}</style></head>
<body><main><h1>${esc(title)}</h1>
<p>${esc(t('Oyunu yüklə, qeydiyyatda bu dəvət kodunu yaz. İlk onlayn oyunundan sonra ikiniz də {qut} Qut alacaqsınız.', { qut: INVITE.qut }))}</p>
<div>${esc(t('Dəvət kodu'))}</div><div class="code">${esc(code)}</div>
<a class="btn" href="${PLAY_URL}">${esc(t('Google Play-dən yüklə'))}</a>
<a class="btn alt" href="${esc(site)}/tengriwarofkhans/">${esc(t('Brauzerdə oyna'))}</a>
</main></body></html>`;
}
