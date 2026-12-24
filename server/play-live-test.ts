// A build Google still reviews must not count as live on Play (server/play-live.ts). npx tsx play-live-test.ts
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { PlayLive, newestCompleted, type PlayTrack } from './play-live';

const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log('ok:', what); };
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tengri-play-live-'));
const file = path.join(dir, 'play-live.json');
const write = (f: string, t: string) => fs.writeFileSync(f, t);
const H = 3600_000;
const track = (...rs: [string, number[]][]): PlayTrack => ({ releases: rs.map(([status, codes]) => ({ status, versionCodes: codes.map(String) })) });

check(newestCompleted(track(['completed', [2399]], ['inProgress', [2436]], ['draft', [2440]])) === 2399, 'only completed releases count');

let t = 1_000_000;
let p = new PlayLive(file, 72 * H, write);
check(p.build === 0, 'nothing known at first');
// 2436 was just sent for review: the API already calls it completed
check(p.update(track(['completed', [2436]]), t) === 0, 'a build the API just started calling completed does not count');
check(p.pending.build === 2436 && p.pending.since === t, 'it waits as pending');
check(p.update(track(['completed', [2436]]), t + 71 * H) === 0, 'still not live before the wait is over');

// a server restart keeps when it was first seen
p = new PlayLive(file, 72 * H, write);
check(p.pending.build === 2436 && p.pending.since === t, 'pending survives a restart');
check(p.update(track(['completed', [2436]]), t + 72 * H) === 2436, 'counts once it has been completed for the whole wait');
check(p.pending.build === 0, 'nothing pending then');

// a newer upload goes into review: the live build stays, the new one waits
t += 100 * H;
check(p.update(track(['completed', [2450]]), t) === 2436, 'the next upload does not raise the live build at once');
// Google rejects it and a fixed build replaces it: the clock starts again for the new one
check(p.update(track(['completed', [2455]]), t + 50 * H) === 2436, 'a replaced build is forgotten');
check(p.pending.build === 2455 && p.pending.since === t + 50 * H, 'the replacement waits from when it showed up');
check(p.update(track(['completed', [2455]]), t + 122 * H) === 2455, 'the replacement counts after its own wait');

// a track that shows nothing (or an older build) never lowers what is live
check(p.update(track(), t + 200 * H) === 2455, 'an empty track keeps the live build');
check(p.update(track(['completed', [2399]]), t + 201 * H) === 2455, 'an older build keeps the live build');
check(new PlayLive(file, 72 * H, write).build === 2455, 'the live build survives a restart');

// PLAY_LIVE_HOURS=0: the old behaviour (counts at once)
const q = new PlayLive(path.join(dir, 'zero.json'), 0, write);
check(q.update(track(['completed', [2500]]), 5) === 2500, 'no wait counts at once');

fs.rmSync(dir, { recursive: true, force: true });
console.log('PLAY LIVE OK');
