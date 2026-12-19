// The economy record (server/economy.ts): atomic actions, idempotent retries, once-only keys, a ledger that
// adds up, migration from users.json and persistence across a restart.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Economy, type EconomyAccount } from './economy';

let failed = 0;
const ok = (cond: unknown, what: string) => {
  if (cond) console.log(`ok: ${what}`);
  else { failed++; console.error(`FAIL: ${what}`); }
};

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-econ-'));
const file = path.join(dir, 'economy.sqlite');
let eco = new Economy(file);

// migration: an account from users.json moves in with its balance and rulers
const u: EconomyAccount = { id: 'u1', wallet: { qut: 700, xp: 10, levelPaid: 1, log: [{ at: 1, what: 'daily:1', qut: 10 }] }, owned: ['ottoman:1', 'ottoman:1', 'safavid:2'] };
ok(eco.attach(u) === 'migrated', 'a users.json account is migrated');
ok(u.owned!.length === 2, 'migration drops a doubled inventory entry');
ok(eco.audit('u1').ok && eco.audit('u1').balance === 700, 'the migrated balance has its ledger row');

// a spend
const spend = (key?: string) => eco.tx(u, { kind: 'test:spend', idemKey: key }, (d) => {
  if (d.wallet.qut < 500) return { error: 'Qut çatmır' };
  d.wallet.qut -= 500;
  (d.wallet.log ??= []).push({ at: 2, what: 'chest:small', qut: -500 });
  d.owned.push('seljuk:1');
  return { got: 'seljuk:1' };
});
const r1 = spend('k1');
ok(r1.ok && !r1.replayed && u.wallet!.qut === 200, 'a spend takes 500 Qut');
ok(u.owned!.includes('seljuk:1'), 'the ruler is in the inventory');

// the same request again (lost answer, double tap): the first answer, no second charge
const r2 = spend('k1');
ok(r2.ok && r2.replayed && u.wallet!.qut === 200, 'a retry with the same key is not charged again');
ok(r2.ok && (r2.result as { got: string }).got === 'seljuk:1', 'the retry gets the first answer');

// a new request without enough Qut fails and changes nothing
const r3 = spend('k2');
ok(!r3.ok && u.wallet!.qut === 200, 'not enough Qut: refused, balance unchanged');

// a throwing action writes nothing
let threw = false;
try {
  eco.tx(u, { kind: 'test:boom' }, (d) => { d.wallet.qut += 1_000_000; d.owned.push('x:1'); throw new Error('boom'); });
} catch { threw = true; }
ok(threw && u.wallet!.qut === 200 && !u.owned!.includes('x:1'), 'an action that throws leaves the account as it was');

// once-only: the same online game cannot pay twice
const pay = () => eco.tx(u, { kind: 'online', once: [['online', 'g1:u1']] }, (d) => { d.wallet.qut += 30; (d.wallet.log ??= []).push({ at: 3, what: 'online:win', qut: 30 }); return { qut: 30 }; });
ok(pay().ok && u.wallet!.qut === 230, 'a once-only reward pays');
const again = pay();
ok(!again.ok && again.already && u.wallet!.qut === 230, 'the same once-only reward is refused the second time');

// a change the log does not explain still has a ledger row
eco.tx(u, { kind: 'admin:adjust' }, (d) => { d.wallet.qut += 5; return {}; });
ok(eco.audit('u1').ok, 'an unlogged change is still in the ledger');
ok(eco.ledger('u1', 1)[0].kind === 'admin:adjust', 'it is written under the action kind');

// a ruler taken back
eco.tx(u, { kind: 'refund' }, (d) => { d.owned = d.owned.filter((x) => x !== 'safavid:2'); return {}; });
ok(!u.owned!.includes('safavid:2'), 'a ruler can be taken back');

// many requests one after another, each its own key: the balance never goes below zero
const v: EconomyAccount = { id: 'u2', wallet: { qut: 1200, xp: 0, levelPaid: 1 }, owned: [] };
eco.attach(v);
let wins = 0;
for (let i = 0; i < 10; i++) {
  const r = eco.tx(v, { kind: 'chest', idemKey: `c${i}` }, (d) => {
    if (d.wallet.qut < 500) return { error: 'Qut çatmır' };
    d.wallet.qut -= 500;
    (d.wallet.log ??= []).push({ at: 4, what: 'chest:small', qut: -500 });
    return {};
  });
  if (r.ok) wins++;
}
ok(wins === 2 && v.wallet!.qut === 200, 'ten chest requests on 1200 Qut: exactly two open');
ok(eco.audit('u2').ok, 'the ledger adds up after many requests');

// restart: the file is the truth, users.json copies are replaced by it
eco.close();
eco = new Economy(file);
const stale: EconomyAccount = { id: 'u1', wallet: { qut: 999_999, xp: 0, levelPaid: 1 }, owned: ['everything:3'] };
ok(eco.attach(stale) === 'loaded', 'after a restart the account is loaded from the file');
ok(stale.wallet!.qut === 235 && !stale.owned!.includes('everything:3') && stale.owned!.includes('seljuk:1'), 'a tampered users.json copy is ignored');
const r4 = eco.tx(stale, { kind: 'test:spend', idemKey: 'k1' }, () => ({ got: 'new' }));
ok(r4.ok && r4.replayed, 'idempotent answers survive a restart');

// deleting an account removes its record but keeps its once-only keys
eco.forget('u1');
ok(eco.ledger('u1').length === 0 && eco.claimed('online', 'g1:u1'), 'a deleted account: record gone, once-only keys kept');

eco.close();
fs.rmSync(dir, { recursive: true, force: true });
if (failed) { console.error(`${failed} economy checks failed`); process.exit(1); }
console.log('ECONOMY_OK');
