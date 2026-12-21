/**
 * Guard: no server secret may leak into anything that ships to a player's device.
 *
 * The client (the Godot game and the Expo/React sources) is handed to players and can be
 * unpacked — a .pck, an .apk, a web bundle. So nothing sensitive is allowed to live there:
 * SMTP/app passwords, the itch redeem secret, admin e-mails, private keys, API tokens.
 * Those belong only on the server, behind server/.env (git-ignored).
 *
 * This fails the build if:
 *   1. a real .env is tracked by git (only *.example may be), or
 *   2. a secret-shaped value appears in any file that ships to the client.
 *
 * Run: npx tsx scripts/check-secrets.ts
 */
import { execSync } from 'node:child_process';
import { readFileSync, existsSync } from 'node:fs';

const ROOT = new URL('..', import.meta.url).pathname;

/** Everything here is bundled into the client and reaches the player's device. */
const CLIENT_DIRS = ['src', 'shared', 'godot/scripts', 'godot/shared', 'godot/tests'];
const CLIENT_FILE_RE = /\.(ts|tsx|js|jsx|gd|json)$/;

/** Secret-shaped values. Each must be specific enough not to fire on ordinary code. */
const SECRET_PATTERNS: { name: string; re: RegExp }[] = [
  { name: 'private key block', re: /-----BEGIN (?:RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----/ },
  { name: 'Google API key', re: /\bAIza[0-9A-Za-z_-]{35}\b/ },
  { name: 'AWS access key id', re: /\bAKIA[0-9A-Z]{16}\b/ },
  { name: 'GitHub token', re: /\b(?:ghp|gho|ghu|ghs|ghr)_[0-9A-Za-z]{36}\b/ },
  { name: 'GitHub fine-grained PAT', re: /\bgithub_pat_[0-9A-Za-z_]{22,}\b/ },
  { name: 'Slack token', re: /\bxox[baprs]-[0-9A-Za-z-]{10,}\b/ },
  { name: 'Stripe secret key', re: /\bsk_(?:live|test)_[0-9A-Za-z]{16,}\b/ },
  { name: 'JSON Web Token', re: /\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b/ },
  { name: 'Google service-account JSON', re: /"type"\s*:\s*"service_account"/ },
  // a server env name assigned a non-empty string literal in client code, e.g. ITCH_SECRET = "abc"
  {
    name: 'hardcoded server secret',
    re: /\b(ITCH_SECRET|SMTP_PASS|SMTP_USER|ADMIN_EMAILS|ADMIN_PATH|MAIL_FROM|CONTACT_EMAIL|JWT_SECRET|SESSION_SECRET|DB_PASSWORD)\b\s*[:=]\s*["'`][^"'`]+["'`]/,
  },
];

function tracked(): string[] {
  return execSync('git ls-files', { cwd: ROOT, encoding: 'utf8' }).split('\n').filter(Boolean);
}

const problems: string[] = [];

// 1. no real .env in the repo (only *.example is allowed)
for (const f of tracked()) {
  const base = f.split('/').pop()!;
  if ((base === '.env' || base.startsWith('.env.')) && !base.endsWith('.example')) {
    problems.push(`tracked env file: ${f} — move real secrets to server/.env (git-ignored)`);
  }
  if (/\.(jks|p12|keystore|pepk)$/.test(base) || base === 'google-services.json' || base === 'google-play-key.json') {
    problems.push(`tracked signing/secret file: ${f}`);
  }
}

// 2. no secret-shaped value in anything that ships to the client
for (const f of tracked()) {
  if (!CLIENT_FILE_RE.test(f)) continue;
  if (!CLIENT_DIRS.some((d) => f === d || f.startsWith(d + '/'))) continue;
  const full = ROOT + f;
  if (!existsSync(full)) continue;
  const text = readFileSync(full, 'utf8');
  for (const { name, re } of SECRET_PATTERNS) {
    const m = text.match(re);
    if (m) {
      const line = text.slice(0, m.index).split('\n').length;
      problems.push(`${name} in client file ${f}:${line} — this would ship to players' devices`);
    }
  }
}

if (problems.length) {
  console.error('✗ secret-leak guard failed:\n' + problems.map((p) => '  - ' + p).join('\n'));
  console.error('\nSecrets belong only on the server (server/.env). The client is unpackable by players.');
  process.exit(1);
}
console.log('✓ no secrets leak into the client');
