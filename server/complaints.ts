/**
 * Complaints about the game ("Şikayətlər" in the app): a player writes what went wrong (a bug, a payment, the
 * game's balance, anything else), an admin reads it in the panel, answers (the answer reaches the player as a
 * game letter and at the account's e-mail) and may send a Qut gift as thanks for the player's attention.
 * Once a day the admins get one e-mail with the count of new complaints since the last report.
 *
 * Not the same as reports (index.ts, /api/report): a report is about another player; a complaint is about the game.
 * This file holds the rules and the texts; index.ts holds the routes, the file and the mail delivery.
 */

export const COMPLAINT_CATEGORIES = ['bug', 'payment', 'gameplay', 'other'] as const;
export type ComplaintCategory = (typeof COMPLAINT_CATEGORIES)[number];

/** the categories as the admin panel and the daily e-mail name them */
export const CATEGORY_AZ: Record<ComplaintCategory, string> = {
  bug: 'Xəta / texniki problem',
  payment: 'Ödəniş və Qut',
  gameplay: 'Oyun və balans',
  other: 'Başqa',
};

/** how the e-mail copy of an answer went: sent, the account has no e-mail, the server has no mail set up, or it failed */
export type MailStatus = 'sent' | 'no-email' | 'off' | 'failed';

export interface ComplaintReply {
  at: number;
  /** the admin's e-mail (only the panel shows it) */
  by: string;
  /** the answer as written ("" for a gift alone) */
  text: string;
  qut?: number;
  email: MailStatus;
}

export interface Complaint {
  id: string;
  at: number;
  /** who wrote it (null once that account is deleted) */
  userId: string | null;
  userName: string;
  category: ComplaintCategory;
  text: string;
  /** open = waiting for an answer; answered = an admin answered; closed = nothing more to do */
  status: 'open' | 'answered' | 'closed';
  replies: ComplaintReply[];
  closedAt?: number;
}

export const COMPLAINT_MIN_CHARS = 10;
export const COMPLAINT_MAX_CHARS = 1000;
export const REPLY_MAX_CHARS = 2000;
/** a player can send this many complaints in 24 hours */
export const COMPLAINTS_PER_DAY = 5;
/** like reports: a closed or answered complaint is kept 1 year, then deleted */
export const COMPLAINT_KEEP_MS = 365 * 24 * 3600_000;

export function checkNew(list: Complaint[], userId: string, category: unknown, text: unknown, now: number): { error: string } | { category: ComplaintCategory; text: string } {
  const cat = String(category ?? '') as ComplaintCategory;
  if (!COMPLAINT_CATEGORIES.includes(cat)) return { error: 'Şikayətin növünü seç' };
  const words = String(text ?? '').replace(/\r\n?/g, '\n').trim();
  if (words.length < COMPLAINT_MIN_CHARS) return { error: 'Şikayəti bir az ətraflı yaz (ən az 10 hərf)' };
  if (list.filter((c) => c.userId === userId && c.at > now - 24 * 3600_000).length >= COMPLAINTS_PER_DAY) return { error: 'Bu gün çox şikayət göndərmisən. Sabah yenidən cəhd et.' };
  return { category: cat, text: words.slice(0, COMPLAINT_MAX_CHARS) };
}

/** What the player sees of their own complaints: newest first, the answers without the admin's e-mail */
export function playerView(list: Complaint[], userId: string) {
  return list
    .filter((c) => c.userId === userId)
    .sort((a, b) => b.at - a.at)
    .map((c) => ({ id: c.id, at: c.at, category: c.category, text: c.text, status: c.status, replies: c.replies.map((r) => ({ at: r.at, text: r.text, qut: r.qut ?? 0 })) }));
}

/** A deleted account leaves no trace: its id and name go from its complaints (the words stay for the statistics) */
export function forgetUser(list: Complaint[], userId: string): boolean {
  let changed = false;
  for (const c of list) {
    if (c.userId !== userId) continue;
    c.userId = null;
    c.userName = '';
    if (c.status === 'open') { c.status = 'closed'; c.closedAt = Date.now(); }
    changed = true;
  }
  return changed;
}

export function prune(list: Complaint[], now: number): Complaint[] {
  return list.filter((c) => c.status === 'open' || (c.closedAt ?? c.replies.at(-1)?.at ?? c.at) > now - COMPLAINT_KEEP_MS);
}

// ---------- the answer ----------

const esc = (s: string) => s.replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch]!);

/** The e-mail a player gets with an admin's answer (and the gift, if any). Azerbaijani, like the game's other mail. */
export function replyEmail(c: Pick<Complaint, 'at' | 'text'>, playerName: string, text: string, qut: number) {
  const parts: string[] = [`Salam, ${playerName}!`, ''];
  if (text) parts.push('Şikayətinə cavabımız:', '', text, '');
  else parts.push('Şikayətin üçün təşəkkür edirik. Oyunumuza diqqət yetirdiyin bizim üçün dəyərlidir.', '');
  if (qut > 0) parts.push(`Sənə ${qut} Qut hədiyyə göndərdik. Oyunda «Mesajlar» bölməsini aç və «Götür» düyməsinə bas.`, '');
  parts.push(`Sənin şikayətin (${bakuStamp(c.at)}, Bakı vaxtı):`, `«${c.text}»`, '', 'Bu cavab oyunda «Mesajlar» bölməsində də var.', '', 'Tengri: War of Khans');
  const html = parts.map((p) => (p ? `<p>${esc(p).replace(/\n/g, '<br>')}</p>` : '')).join('');
  return { subject: 'Tengri — şikayətinə cavab', text: parts.join('\n'), html };
}

// ---------- the daily report to the admins ----------

/** Baku keeps UTC+4 all year */
export const BAKU_OFFSET_MS = 4 * 3600_000;
const bakuDate = (t: number) => new Date(t + BAKU_OFFSET_MS);
const two = (n: number) => String(n).padStart(2, '0');
/** the calendar day in Baku, "2026-12-21" */
export const bakuDay = (t: number) => bakuDate(t).toISOString().slice(0, 10);
/** "21.12.2026 14:05" in Baku time */
export function bakuStamp(t: number): string {
  const d = bakuDate(t);
  return `${two(d.getUTCDate())}.${two(d.getUTCMonth() + 1)}.${d.getUTCFullYear()} ${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`;
}

export interface DigestState {
  /** the Baku day the last report went out */
  lastDay?: string;
  /** when it went out: the next report counts from here */
  lastAt?: number;
  /** after a failed delivery, the next try is not before this */
  retryAt?: number;
}

/** Is today's report due? Once a day, from `hour` o'clock Baku time */
export function digestDue(now: number, hour: number, st: DigestState): boolean {
  if (st.retryAt && now < st.retryAt) return false;
  if (st.lastDay === bakuDay(now)) return false;
  return bakuDate(now).getUTCHours() >= hour;
}

/** The daily e-mail: how many complaints came since the last report, by kind, how many still wait, and the newest ones */
export function digestEmail(list: Complaint[], playerReports: { at: number }[], from: number, to: number) {
  const fresh = list.filter((c) => c.at > from && c.at <= to).sort((a, b) => b.at - a.at);
  const reportsIn = playerReports.filter((r) => r.at > from && r.at <= to).length;
  const waiting = list.filter((c) => c.status === 'open').length;
  const lines: string[] = [
    `Dövr: ${bakuStamp(from)} – ${bakuStamp(to)} (Bakı vaxtı)`,
    '',
    `Yeni şikayət: ${fresh.length}`,
  ];
  for (const cat of COMPLAINT_CATEGORIES) {
    const n = fresh.filter((c) => c.category === cat).length;
    if (n) lines.push(`  • ${CATEGORY_AZ[cat]}: ${n}`);
  }
  lines.push(`Oyunçular haqqında şikayət (ad, saxtakarlıq, təhqir): ${reportsIn}`, `Cavab gözləyən oyun şikayətləri (cəmi): ${waiting}`);
  if (fresh.length) {
    lines.push('', 'Yeni şikayətlər:');
    for (const c of fresh.slice(0, 30)) {
      const words = c.text.replace(/\s+/g, ' ');
      lines.push(`• ${bakuStamp(c.at).slice(11)} ${c.userName || 'silinmiş hesab'} (${CATEGORY_AZ[c.category]}): ${words.length > 200 ? `${words.slice(0, 200)}…` : words}`);
    }
    if (fresh.length > 30) lines.push(`… və daha ${fresh.length - 30} şikayət`);
  }
  lines.push('', 'Hamısı, cavab və hədiyyə üçün: admin paneli → «Oyun şikayətləri».');
  return {
    subject: `Tengri — gündəlik şikayət hesabatı: ${fresh.length} yeni şikayət (${bakuDay(to)})`,
    text: lines.join('\n'),
    count: fresh.length,
  };
}
