// Phone notifications sent by the server (Firebase Cloud Messaging, HTTP v1; the Firebase project is Tengri's own).
//   - "turn": the player's turn in an online game while the app is closed
//   - "news": coupons and news (only for players who switched them on, never for under-18s)
// The app registers its device token after the player allows notifications (godot/scripts/push.gd). Without a
// project or a Google service account nothing is sent, and the game works as before.
import en from '../shared/i18n/en.json';
import de from '../shared/i18n/de.json';
import es from '../shared/i18n/es.json';
import fr from '../shared/i18n/fr.json';
import idn from '../shared/i18n/id.json';
import ja from '../shared/i18n/ja.json';
import ko from '../shared/i18n/ko.json';
import pt from '../shared/i18n/pt.json';
import ru from '../shared/i18n/ru.json';
import tr from '../shared/i18n/tr.json';
import zh from '../shared/i18n/zh.json';

export type PushKind = 'turn' | 'news';

/** One phone of an account */
export interface PushDevice {
  token: string;
  /** the app's language: the notification is written in it */
  lang: string;
  turn: boolean;
  news: boolean;
  at: number;
}

export interface PushAccount {
  id: string;
  banned?: boolean;
  minor?: boolean;
  push?: PushDevice[];
}

export interface PushText {
  title: string;
  body: string;
}

/** phones kept per account (the oldest goes first) */
export const PUSH_DEVICES = 5;
const TITLE = 'Tengri: War of Khans';

type Dict = Record<string, string>;
const DICTS: Record<string, Dict> = Object.fromEntries(
  Object.entries({ en, de, es, fr, id: idn, ja, ko, pt, ru, tr, zh }).map(([k, d]) => [k, (d as { ui: Dict }).ui]),
);

/** A text in the phone's language (Azerbaijani is the source language; one that is not translated stays as it is) */
export function say(lang: string, text: string, params: Record<string, string | number> = {}): string {
  let s = DICTS[lang]?.[text] ?? text;
  for (const [k, v] of Object.entries(params)) s = s.split(`{${k}}`).join(String(v));
  return s;
}

/** What the app sends, checked. null = not a device token */
export function deviceFrom(body: unknown, now: number): PushDevice | null {
  const b = (body ?? {}) as Record<string, unknown>;
  const token = String(b.token ?? '').trim();
  if (!/^[\w:.-]{20,1024}$/.test(token)) return null;
  const lang = String(b.lang ?? '');
  return { token, lang: lang === 'az' || lang in DICTS ? lang : 'en', turn: b.turn === true, news: b.news === true, at: now };
}

/** Keep a phone on this account and take it off every other one: a phone tells one player only */
export function register(accounts: Iterable<PushAccount>, u: PushAccount, d: PushDevice): void {
  for (const x of accounts) if (x.id !== u.id && x.push?.length) forget(x, d.token);
  const rest = (u.push ?? []).filter((x) => x.token !== d.token);
  u.push = d.turn || d.news ? [...rest, d].slice(-PUSH_DEVICES) : rest;
  if (!u.push.length) delete u.push;
}

/** Take a phone off an account. True when it was there */
export function forget(u: PushAccount, token: string): boolean {
  if (!u.push?.some((x) => x.token === token)) return false;
  u.push = u.push.filter((x) => x.token !== token);
  if (!u.push.length) delete u.push;
  return true;
}

/** The phones of an account that want this kind. News is promotional: never to an under-18 account */
export function devicesFor(u: PushAccount, kind: PushKind): PushDevice[] {
  if (u.banned || (kind === 'news' && u.minor)) return [];
  return (u.push ?? []).filter((d) => d[kind]);
}

export interface PushOptions {
  project: string;
  /** a Google access token with the firebase.messaging scope */
  accessToken: () => Promise<string>;
  /** the FCM address (tests put their own) */
  base?: string;
  /** a phone was dropped because the app is gone from it: save the accounts */
  onDropped?: () => void;
}

export class Push {
  sent = 0;
  failed = 0;
  lastError = '';
  constructor(private o: PushOptions) {}

  get on(): boolean {
    return !!this.o.project;
  }

  /**
   * Send to every phone of the account that wants this kind. `text` writes it in the phone's language.
   * `data` comes back to the app when the notification is tapped (strings only). `tag`: a newer notification
   * with the same tag takes the place of the older one on the phone. Returns how many phones took it.
   */
  async send(u: PushAccount, kind: PushKind, text: (lang: string) => PushText, data: Record<string, string> = {}, tag = kind as string): Promise<number> {
    if (!this.on) return 0;
    let n = 0;
    for (const d of devicesFor(u, kind)) {
      try {
        const r = await fetch(`${this.o.base ?? 'https://fcm.googleapis.com'}/v1/projects/${encodeURIComponent(this.o.project)}/messages:send`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${await this.o.accessToken()}` },
          body: JSON.stringify({
            message: {
              token: d.token,
              notification: text(d.lang),
              data: { ...data, kind },
              android: {
                priority: kind === 'turn' ? 'HIGH' : 'NORMAL',
                // a turn is no news a day later; a coupon may wait for the phone to come back
                ttl: kind === 'turn' ? '21600s' : '172800s',
                collapse_key: tag.slice(0, 60),
                notification: { channel_id: kind === 'turn' ? 'tengri_turn' : 'tengri_news', tag },
              },
            },
          }),
          signal: AbortSignal.timeout(15_000),
        });
        if (r.ok) {
          n++;
          this.sent++;
          continue;
        }
        const j = (await r.json().catch(() => ({}))) as { error?: { message?: string; details?: { errorCode?: string }[] } };
        this.failed++;
        this.lastError = `${r.status}: ${j.error?.message ?? ''}`.slice(0, 200);
        // the app was removed from this phone, or its token changed: this one will never work again
        if (r.status === 404 || j.error?.details?.some((x) => x.errorCode === 'UNREGISTERED')) {
          if (forget(u, d.token)) this.o.onDropped?.();
        } else console.error('push', this.lastError);
      } catch (e) {
        this.failed++;
        this.lastError = String((e as Error).message ?? e).slice(0, 200);
        console.error('push', this.lastError);
      }
    }
    return n;
  }
}

/** One "your turn" per game and player until they open the app again: rounds can be a minute long */
export class Nudges {
  private told = new Set<string>();
  /** true the first time (and again after seen) */
  first(userId: string, gameId: string): boolean {
    const k = `${userId} ${gameId}`;
    if (this.told.has(k)) return false;
    this.told.add(k);
    return true;
  }
  /** the player is in the app */
  seen(userId: string) {
    for (const k of this.told) if (k.startsWith(`${userId} `)) this.told.delete(k);
  }
}

export const turnText = (round: number) => (lang: string): PushText => ({ title: TITLE, body: say(lang, 'Növbə səndədir: {n}-ci tur səni gözləyir', { n: round }) });
export const couponText = (qut: number) => (lang: string): PushText => ({ title: TITLE, body: say(lang, 'Götürmədiyin kupon var: {n} Qut səni gözləyir', { n: qut }) });
