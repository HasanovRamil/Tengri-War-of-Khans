// The friend invite's rules without a server: codes, who may type one, who is paid, and that it pays once.
// npx tsx invite-test.ts
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Economy } from './economy';
import { INVITE, canEnterCode, daysLeft, decideInvite, deviceHash, makeCode, normInviteCode, noteDevice, redeem, redeemBlocker, rewardPlan, type InviteAccount } from './invites';
import { creditInvite, gameBlocker, type OnlineResult } from '../src/game/wallet';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(what); console.log('ok:', what); };
const DAY = 86_400_000;
const now = Date.UTC(2026, 11, 24, 12);
const acc = (id: string, ageDays = 0): InviteAccount => ({ id, name: id, createdAt: now - ageDays * DAY });

check(INVITE.qut === 500 && INVITE.days === 7 && INVITE.maxRewards === 10, 'the numbers come from shared/store.json qut.invite: 500 Qut, 7 days, 10 rewards');

// codes
const taken = new Set<string>();
let seed = 1;
const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
for (let i = 0; i < 2000; i++) taken.add(makeCode(rand, (c) => taken.has(c)));
check(taken.size === 2000 && [...taken].every((c) => normInviteCode(c) === c), '2000 codes, all different, all readable back');
check([...taken].every((c) => !/[01OIL]/.test(c)), 'no 0/O, 1/I/L in a code');
check(normInviteCode(' ab3-k7 m ') === 'AB3K7M' && normInviteCode('ab3k7m') === 'AB3K7M' && normInviteCode('ab3-k7m') === 'AB3K7M', 'typed in small letters, with a dash or spaces: the same code');
check(normInviteCode('AB0K7M') === null && normInviteCode('AB3K7') === null && normInviteCode('') === null, 'a code with a 0, too short or empty is no code');

// devices
const devA = deviceHash('i0123456789abcdef');
check(devA.length === 32 && devA === deviceHash('i0123456789abcdef') && !devA.includes('0123456789abcdef'), 'the device is kept as a hash, never the id itself');
check(deviceHash('') === '' && deviceHash('hello') === '' && deviceHash(undefined) === '', 'no device hash from a missing or odd id');

// who may type a code
const inviter = acc('ali', 30);
const fresh = acc('vali', 0);
check(redeemBlocker(fresh, undefined, now)?.error === 'Bu dəvət kodu tapılmadı', 'an unknown code is refused');
check(redeemBlocker(fresh, fresh, now)?.error === 'Öz dəvət kodunu yaza bilməzsən', 'one\'s own code is refused');
check(redeemBlocker(acc('old', 8), inviter, now)?.params?.days === 7, 'an account older than 7 days cannot type a code');
check(redeemBlocker(acc('edge', 7), inviter, now) === null && canEnterCode(acc('edge', 7), now), 'on the 7th day it still can');
check(daysLeft(fresh, now) === 7 && daysLeft(acc('d6', 6.5), now) === 1 && daysLeft(acc('old', 8), now) === 0, 'days left to type a code');
check(redeemBlocker(fresh, { ...inviter, banned: true }, now)?.error === 'Bu dəvət kodu tapılmadı', 'a blocked account\'s code is refused');
redeem(fresh, inviter, '', now);
check(fresh.invitedBy?.id === 'ali' && inviter.invitedCount === 1, 'the code is written down on the new account; the inviter has 1 invite');
check(redeemBlocker(fresh, acc('third', 40), now)?.error === 'Sən artıq bir dəvət kodu yazmısan' && !canEnterCode(fresh, now), 'an account types one code only');

// the reward: only for a game that counts
const game = (o: Partial<OnlineResult> = {}): OnlineResult => ({ gameId: 'g1', humans: 2, won: false, surrendered: false, rounds: 12, ownRounds: 12, minutes: 25, opponents: ['x'], ...o });
check(gameBlocker(game()) === '', 'a 12-round, 25-minute game with another person counts');
check(gameBlocker(game({ surrendered: true, surrenderMinutes: 2, surrenderRound: 2 })) === 'surrendered', 'surrendering at once does not count (the online reward\'s rule)');
check(gameBlocker(game({ humans: 1 })) === 'solo' && gameBlocker(game({ rounds: 4 })) === 'short' && gameBlocker(game({ ownRounds: 3 })) === 'absent', 'alone, too short or played by the computer does not count');
check(decideInvite(fresh, inviter, 'surrendered', now) === null && !fresh.invitedBy?.decidedAt, 'a game that does not count decides nothing: the next one may');
const plan = decideInvite(fresh, inviter, '', now);
check(!!plan && plan.invitee && plan.inviter && fresh.invitedBy?.result === 'paid', 'the first game that counts: both are paid');
check(decideInvite(fresh, inviter, '', now + 1000) === null, 'a second game decides nothing: the reward is given once');

// same device
const phone = deviceHash('iaaaaaaaaaaaaaaaa');
const host = acc('host', 20);
noteDevice(host, phone);
const alt = acc('alt', 0);
redeem(alt, host, phone, now);
check(rewardPlan(alt, host).result === 'same-device' && !rewardPlan(alt, host).invitee && !rewardPlan(alt, host).inviter, 'accounts on the same device get nothing');
const later = acc('later', 0);
redeem(later, host, '', now);
noteDevice(later, phone);
check(rewardPlan(later, host).result === 'same-device', 'the same device seen afterwards (getting a code) also counts');
for (let i = 0; i < 8; i++) noteDevice(host, deviceHash('i' + String(i).repeat(16)));
check((host.inviteDevices ?? []).length === 5, 'a few devices are kept per account');

// the inviter's limit
const star = { ...acc('star', 60), invitesRewarded: 10 };
const tenth = acc('n11', 0);
redeem(tenth, star, deviceHash('ibbbbbbbbbbbbbbbb'), now);
const p11 = rewardPlan(tenth, star);
check(p11.invitee && !p11.inviter && p11.result === 'invitee-only', 'after 10 paid invites the inviter gets no more; the new player still does');

// paid once: the economy's once-only key
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-invite-'));
const eco = new Economy(path.join(dir, 'economy.sqlite'));
const u = { id: 'vali', wallet: { qut: 0, xp: 0, levelPaid: 1 } };
const t1 = eco.tx(u, { kind: 'invite', once: [['invite', 'vali:invitee']] }, (d) => creditInvite(d.wallet, 'invitee', 'ali', now));
const t2 = eco.tx(u, { kind: 'invite', once: [['invite', 'vali:invitee']] }, (d) => creditInvite(d.wallet, 'invitee', 'ali', now));
check(t1.ok && !t2.ok && u.wallet.qut === 500, 'the invite pays 500 Qut once; a second try is refused');
const rows = eco.ledger('vali', 10);
check(rows.length === 1 && rows[0].kind === 'invite:invitee' && rows[0].delta === 500 && rows[0].note === 'ali', 'it is on the Qut history as invite:invitee, with the other account');
eco.db.close();
fs.rmSync(dir, { recursive: true, force: true });
console.log('invite-test: all ok');
