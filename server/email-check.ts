// Checks an e-mail address before a code is mailed to it, so codes do not go to addresses that
// cannot exist (each bounce comes back to the sender's Gmail and hurts its reputation).
// Without sending a letter nobody can tell whether a well-formed Gmail mailbox exists; this only
// catches what can be caught: bad format, impossible Gmail names, typos in common domains,
// throwaway-mail services and domains that take no mail at all (no MX record).
import { promises as dns } from 'node:dns';

export interface EmailVerdict {
  /** Azerbaijani template for the app to translate */
  error?: string;
  params?: Record<string, string>;
}

/** common misspellings of the big providers → the right domain */
const TYPOS: Record<string, string> = {
  'gmial.com': 'gmail.com', 'gmai.com': 'gmail.com', 'gamil.com': 'gmail.com', 'gmali.com': 'gmail.com',
  'gmaill.com': 'gmail.com', 'gmail.co': 'gmail.com', 'gmail.cm': 'gmail.com', 'gmail.con': 'gmail.com',
  'gmail.om': 'gmail.com', 'gmail.ru': 'gmail.com', 'gmail.az': 'gmail.com', 'gmail.com.tr': 'gmail.com',
  'gmail.net': 'gmail.com', 'gmail.org': 'gmail.com', 'gmal.com': 'gmail.com', 'gnail.com': 'gmail.com',
  'gmil.com': 'gmail.com', 'gmeil.com': 'gmail.com', 'gimail.com': 'gmail.com', 'g.mail.com': 'gmail.com',
  'gmail.c': 'gmail.com', 'gmail.comm': 'gmail.com', 'gmail.coom': 'gmail.com', 'gmaik.com': 'gmail.com',
  'hotmial.com': 'hotmail.com', 'hotmai.com': 'hotmail.com', 'hotmail.co': 'hotmail.com', 'hotmal.com': 'hotmail.com',
  'outlok.com': 'outlook.com', 'outlook.co': 'outlook.com', 'yaho.com': 'yahoo.com', 'yahoo.co': 'yahoo.com',
  'yandex.com.tr': 'yandex.com', 'yandx.ru': 'yandex.ru', 'mail.r': 'mail.ru', 'mial.ru': 'mail.ru',
  'icloud.co': 'icloud.com', 'iclod.com': 'icloud.com',
};

/** throwaway-mail services (the commonest; a full list is not the point) */
const DISPOSABLE = new Set([
  'mailinator.com', '10minutemail.com', '10minutemail.net', 'guerrillamail.com', 'guerrillamail.net', 'sharklasers.com',
  'tempmail.com', 'temp-mail.org', 'temp-mail.io', 'tempmail.net', 'tempmailo.com', 'tempr.email', 'throwawaymail.com',
  'yopmail.com', 'yopmail.net', 'getnada.com', 'nada.email', 'trashmail.com', 'dispostable.com', 'maildrop.cc',
  'mintemail.com', 'fakeinbox.com', 'mohmal.com', 'emailondeck.com', 'mailnesia.com', 'mytemp.email', 'tmail.ws',
  'burnermail.io', 'spamgourmet.com', 'moakt.com', 'mail.tm', 'emailfake.com', 'crazymailing.com', 'tmpmail.org',
]);

/** Gmail's own rules for a name: 6–30 letters, digits and dots, no dot at either end or twice in a row */
function gmailNameOk(local: string): boolean {
  const plain = local.split('+')[0];
  if (!/^[a-z0-9.]+$/.test(plain)) return false;
  if (plain.startsWith('.') || plain.endsWith('.') || plain.includes('..')) return false;
  const len = plain.replace(/\./g, '').length;
  return len >= 6 && len <= 30;
}

const mxCache = new Map<string, { ok: boolean; at: number }>();

/** big providers: always take mail, no lookup needed */
const KNOWN = new Set([
  'gmail.com', 'googlemail.com', 'hotmail.com', 'outlook.com', 'live.com', 'msn.com', 'yahoo.com', 'icloud.com', 'me.com',
  'mail.ru', 'bk.ru', 'inbox.ru', 'list.ru', 'yandex.ru', 'yandex.com', 'ya.ru', 'proton.me', 'protonmail.com', 'gmx.com', 'aol.com',
]);

/** A broken resolver answers "not found" for everything: only trust a "no" when gmail.com still resolves */
async function resolverWorks(): Promise<boolean> {
  const hit = mxCache.get('#resolver');
  if (hit && Date.now() - hit.at < 600_000) return hit.ok;
  const ok = await dns.resolveMx('gmail.com').then((mx) => mx.length > 0, () => false);
  mxCache.set('#resolver', { ok, at: Date.now() });
  return ok;
}

/** true / false = the domain does / does not take mail; undefined = DNS did not answer (let it through) */
async function domainTakesMail(domain: string): Promise<boolean | undefined> {
  const hit = mxCache.get(domain);
  if (KNOWN.has(domain)) return true;
  if (hit && Date.now() - hit.at < 6 * 3600_000) return hit.ok;
  const timeout = new Promise<'timeout'>((r) => setTimeout(() => r('timeout'), 4000));
  const lookup = (async () => {
    try {
      const mx = await dns.resolveMx(domain);
      // a "null MX" (RFC 7505) means the domain refuses all mail
      return mx.some((m) => m.exchange && m.exchange !== '.');
    } catch (e: any) {
      if (e?.code === 'ENOTFOUND' || e?.code === 'ENODATA') {
        // no MX: mail may still go to the domain's own address (A record)
        try {
          return (await dns.resolve4(domain)).length > 0;
        } catch {
          return false;
        }
      }
      return undefined;
    }
  })();
  const ok = await Promise.race([lookup, timeout]);
  if (ok === 'timeout' || ok === undefined) return undefined;
  if (!ok && !(await resolverWorks())) return undefined;
  mxCache.set(domain, { ok, at: Date.now() });
  return ok;
}

/** Check an address (already trimmed and lower-cased). `dnsCheck` = false in tests. */
export async function checkEmail(email: string, dnsCheck = true): Promise<EmailVerdict> {
  const at = email.lastIndexOf('@');
  if (at < 1 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 120) return { error: 'E-poçt ünvanı düzgün deyil' };
  const local = email.slice(0, at);
  const domain = email.slice(at + 1);
  const fix = TYPOS[domain];
  if (fix) return { error: 'E-poçtda səhv var. Bunu nəzərdə tutursan: {email}?', params: { email: `${local}@${fix}` } };
  if (DISPOSABLE.has(domain)) return { error: 'Müvəqqəti (birdəfəlik) e-poçt qəbul olunmur. Öz Gmail ünvanını yaz.' };
  if ((domain === 'gmail.com' || domain === 'googlemail.com') && !gmailNameOk(local)) {
    return { error: 'Belə Gmail ünvanı ola bilməz: Gmail adı 6–30 simvoldur, yalnız latın hərfi, rəqəm və nöqtə.' };
  }
  if (dnsCheck && (await domainTakesMail(domain)) === false) {
    return { error: '{domain} ünvanı məktub qəbul etmir. E-poçtu yoxla.', params: { domain } };
  }
  return {};
}

/** Codes mailed from one IP address: at most `max` an hour (stops one person spraying fake addresses) */
export function ipLimiter(max: number) {
  const hits = new Map<string, number[]>();
  return (ip: string): boolean => {
    const now = Date.now();
    const list = (hits.get(ip) ?? []).filter((t) => now - t < 3600_000);
    if (list.length >= max) {
      hits.set(ip, list);
      return false;
    }
    list.push(now);
    hits.set(ip, list);
    if (hits.size > 5000) for (const [k, v] of hits) if (!v.some((t) => now - t < 3600_000)) hits.delete(k);
    return true;
  };
}
