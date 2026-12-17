// The fixed order-only game (scripts/turn-order-lib.ts → orderTrace) must give the same
// hash that godot/tests/run_tests.gd checks, so both engines drop rulers and start new
// schedules the same way. npx tsx scripts/turn-order-check.ts
import crypto from 'node:crypto';
import { orderTrace } from './turn-order-lib';

const EXPECTED = '2e528ebd1036479e';
const got = crypto.createHash('sha256').update(orderTrace()).digest('hex').slice(0, 16);
if (got !== EXPECTED) {
  console.error(`FAIL order trace hash ${got}, expected ${EXPECTED} (godot/tests/run_tests.gd checks the same value)`);
  process.exit(1);
}
console.log(`order trace ok (${got}, same value as the Godot check)`);
