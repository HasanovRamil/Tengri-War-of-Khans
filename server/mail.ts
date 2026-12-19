/**
 * The account's mailbox (mock-up 17 "Mesajlar"): rewards to take and notes from the game.
 *
 * A mail is either written by the game, by an i18n key and its params (the app shows it in the
 * player's language), or by an admin, as plain title and body. A reward mail carries Qut that the
 * player takes with "Götür"; a reward cannot be deleted before it is taken. Players never write mail.
 */

export interface Mail {
  id: string;
  /** reward = carries Qut to take; system = only a note */
  kind: 'reward' | 'system';
  /** game mail: the i18n keys of the title and the body, with their params */
  key?: string;
  bodyKey?: string;
  params?: Record<string, string | number>;
  /** admin mail: the words as written */
  title?: string;
  body?: string;
  qut?: number;
  at: number;
  read?: boolean;
  claimed?: boolean;
}

export interface MailBox {
  mail?: Mail[];
}

/** at most this many letters are kept; the oldest taken or plain ones go first */
export const MAIL_KEEP = 60;
/** an admin's gift is at most this many Qut */
export const MAIL_MAX_QUT = 5000;

let seq = 0;
const newMailId = (now: number) => `m${now.toString(36)}${(seq++ % 1296).toString(36).padStart(2, '0')}${Math.floor(Math.random() * 1296).toString(36)}`;

const waiting = (m: Mail) => m.kind === 'reward' && !m.claimed && (m.qut ?? 0) > 0;

export function sendMail(u: MailBox, m: Omit<Mail, 'id' | 'at'>, now: number): Mail {
  const mail: Mail = { ...m, id: newMailId(now), at: now };
  if (mail.kind === 'reward') mail.qut = Math.max(0, Math.floor(Number(mail.qut) || 0));
  const box = (u.mail ??= []);
  box.push(mail);
  // too many: drop the oldest that hold nothing to take, then (only if still too many) the oldest at all
  while (box.length > MAIL_KEEP) {
    const i = box.findIndex((x) => !waiting(x));
    box.splice(i >= 0 ? i : 0, 1);
  }
  return mail;
}

/** What the app gets: newest first, and how many are unread / still hold a reward */
export function mailOut(u: MailBox) {
  const list = [...(u.mail ?? [])].sort((a, b) => b.at - a.at);
  return {
    mail: list,
    unread: list.filter((m) => !m.read).length,
    rewards: list.filter(waiting).length,
  };
}

const find = (u: MailBox, id: string) => (u.mail ?? []).find((m) => m.id === id);

export function readMail(u: MailBox, id: string): { error: string } | Mail {
  const m = find(u, id);
  if (!m) return { error: 'Məktub tapılmadı' };
  m.read = true;
  return m;
}

/** Take a reward: the Qut go to the wallet (credit adds them and writes the wallet's log) */
export function claimMail(u: MailBox, id: string, credit: (qut: number, id: string) => void): { error: string } | { qut: number } {
  const m = find(u, id);
  if (!m) return { error: 'Məktub tapılmadı' };
  if (!waiting(m)) return { error: 'Bu məktubda götürüləcək mükafat yoxdur' };
  // pay first: if paying fails (throws), the letter keeps its reward
  credit(m.qut!, m.id);
  m.claimed = true;
  m.read = true;
  return { qut: m.qut! };
}

export function claimAllMail(u: MailBox, credit: (qut: number, id: string) => void): { qut: number; n: number } {
  let qut = 0;
  let n = 0;
  for (const m of u.mail ?? []) {
    if (!waiting(m)) continue;
    credit(m.qut!, m.id);
    m.claimed = true;
    m.read = true;
    qut += m.qut!;
    n++;
  }
  return { qut, n };
}

export function deleteMail(u: MailBox, id: string): { error: string } | { ok: true } {
  const box = u.mail ?? [];
  const i = box.findIndex((m) => m.id === id);
  if (i < 0) return { error: 'Məktub tapılmadı' };
  if (waiting(box[i])) return { error: 'Əvvəl mükafatı götür' };
  box.splice(i, 1);
  return { ok: true };
}
