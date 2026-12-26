// Password hashing (scrypt) that does not stop the server. One hash takes ~30 ms of a processor: the synchronous
// version froze every game for that long, and a crowd signing in at once froze them for half a minute.
import crypto from 'node:crypto';
import os from 'node:os';

// The hashes run on Node's 4 background threads, which also write the save files: one always stays free for those.
const AT_ONCE = Math.max(1, Math.min(3, os.cpus().length - 1));
let running = 0;
const waiting: (() => void)[] = [];
async function scrypt(pw: string, salt: string): Promise<Buffer> {
  if (running >= AT_ONCE) await new Promise<void>((go) => waiting.push(go)); // the one that ends hands its place over
  else running++;
  try {
    return await new Promise<Buffer>((ok, no) => crypto.scrypt(pw, salt, 32, (e, key) => (e ? no(e) : ok(key))));
  } finally {
    const next = waiting.shift();
    if (next) next();
    else running--;
  }
}

/** scrypt$salt$hash */
export async function hashPassword(pw: string): Promise<string> {
  const salt = crypto.randomBytes(16).toString('base64url');
  return `scrypt$${salt}$${(await scrypt(pw, salt)).toString('base64url')}`;
}

export async function checkPassword(pw: string, stored?: string): Promise<boolean> {
  const [kind, salt, hash] = (stored ?? '').split('$');
  if (kind !== 'scrypt' || !salt || !hash) return false;
  const a = await scrypt(pw, salt);
  const b = Buffer.from(hash, 'base64url');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}
