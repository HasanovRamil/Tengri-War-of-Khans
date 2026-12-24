// Which build is really live on Google Play (for the in-game "Yeni versiya var" notice of older Play builds).
//
// The Play Developer API cannot tell a release that is still in Google's review from one players can download:
// as soon as an upload is committed, tracks.get shows it as "completed". So a versionCode only counts once the
// track has shown it as completed for `delayMs` (PLAY_LIVE_HOURS, default 72 h): reviews are mostly shorter, and
// a late notice is harmless while a notice for a build players cannot get yet sends them to a Play page with no
// update. The admin panel's «Play-də X yayımlandı» button still confirms a build at once.
// New Play builds ask Play itself (in-app updates, godot/scripts/boot.gd); this value is for the older ones.
import fs from 'node:fs';

export type PlayTrack = { releases?: { status?: string; versionCodes?: (string | number)[] }[] };

/** the newest versionCode of the fully rolled out releases of a track (Play API tracks resource) */
export function newestCompleted(track: PlayTrack): number {
  let best = 0;
  for (const r of track.releases ?? []) {
    if (r.status !== 'completed') continue;
    for (const c of r.versionCodes ?? []) best = Math.max(best, Number(c) || 0);
  }
  return best;
}

type Saved = { live: number; seen: Record<string, number> };

export class PlayLive {
  private live = 0;
  /** versionCode → when the track first showed it as completed (ms) */
  private seen: Record<string, number> = {};

  constructor(private readonly file: string, private readonly delayMs: number, private readonly write: (file: string, text: string) => void) {
    try {
      const s = JSON.parse(fs.readFileSync(file, 'utf8')) as Partial<Saved>;
      this.live = Number(s.live) || 0;
      for (const [k, v] of Object.entries(s.seen ?? {})) if (Number(k) > 0 && Number(v) > 0) this.seen[k] = Number(v);
    } catch { /* no file yet */ }
  }

  /** a fresh read of the track: returns the build that counts as live now */
  update(track: PlayTrack, now: number): number {
    const code = newestCompleted(track);
    let changed = false;
    if (code > this.live && !this.seen[code]) { this.seen[code] = now; changed = true; }
    for (const [k, at] of Object.entries(this.seen)) {
      const c = Number(k);
      if (c > this.live && now - at >= this.delayMs) { this.live = c; changed = true; }
    }
    // a code at or below the live one is settled; one the track no longer shows was replaced or taken back
    for (const k of Object.keys(this.seen)) {
      if (Number(k) <= this.live || Number(k) > code) { delete this.seen[k]; changed = true; }
    }
    if (changed) this.write(this.file, JSON.stringify({ live: this.live, seen: this.seen } satisfies Saved));
    return this.live;
  }

  /** the build that counts as live on Play */
  get build(): number { return this.live; }

  /** the newest build the track shows that does not count yet (0 = none), and since when */
  get pending(): { build: number; since: number } {
    let build = 0;
    let since = 0;
    for (const [k, at] of Object.entries(this.seen)) if (Number(k) > build) { build = Number(k); since = at; }
    return { build, since };
  }
}
