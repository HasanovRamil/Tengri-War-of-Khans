// Which replay steps a player may see: their own actions, and rivals' events
// that happened inside their sight. Shared by the app (local and online games).
import { visibleTiles } from './rules';
import type { Frame } from './turn';
import type { GameEvent, GameState } from './types';

/**
 * Where an event happened on the map. A rival's event is shown to a player only
 * if one of these tiles was in that player's sight — nobody gets a report of
 * what happens out of view.
 */
function eventSpots(e: GameEvent, f: Frame, prev: Frame): [number, number][] {
  const at = (id: string) => {
    const u = prev.state.units[id] ?? f.state.units[id];
    return u ? ([u.x, u.y] as [number, number]) : undefined;
  };
  const city = (id: string) => {
    const c = f.state.cities[id] ?? prev.state.cities[id];
    return c ? ([c.x, c.y] as [number, number]) : undefined;
  };
  const list = (...xs: ([number, number] | undefined)[]) => xs.filter((x): x is [number, number] => !!x);
  switch (e.kind) {
    case "move":
      return [e.from, e.to];
    case "attack":
      return list(at(e.unitId), at(e.targetId));
    case "capture":
    case "train":
    case "levelUp":
    case "kingReturns":
      return list(city(e.cityId));
    case "build":
    case "upgrade":
    case "assign":
    case "demolish":
    case "clearForest":
      return [[e.x, e.y]];
    case "commander":
      return list(at(e.unitId));
    case "embark":
      return list(at(e.shipId));
    case "disembark":
    case "raid":
      return [[e.x, e.y]];
    default:
      return [];
  }
}

export function eventVisible(e: GameEvent, me: string, f: Frame, prev: Frame, sight: (st: GameState) => Set<number>): boolean {
  if (e.playerId === me) return e.kind !== "phase";
  if (e.kind === "offer") return e.to === me;
  if (e.kind === "deal") return e.from === me;
  if (e.kind === "war") return e.target === me;
  if (e.kind === "eliminated") return true; // a fallen kingdom is announced to everyone
  const spots = eventSpots(e, f, prev);
  if (!spots.length) return false;
  const w = f.state.width;
  const now = sight(f.state);
  const before = sight(prev.state);
  return spots.some(([x, y]) => now.has(y * w + x) || before.has(y * w + x));
}

/**
 * Keep only the replay steps this player can actually see, and remember which
 * events they saw: the log under the map lists only those.
 */
export function framesFor(frames: Frame[], events: GameEvent[], me: string): { frames: Frame[]; seen: Set<number> } {
  const seen = new Set<number>();
  if (frames.length < 2) return { frames, seen };
  const cache = new Map<GameState, Set<number>>();
  const sight = (st: GameState) => {
    let v = cache.get(st);
    if (!v) cache.set(st, (v = visibleTiles(st, me)));
    return v;
  };
  const out: Frame[] = [frames[0]];
  for (let i = 1; i < frames.length; i++) {
    const f = frames[i];
    let any = false;
    for (let k = frames[i - 1].events; k < f.events; k++) {
      if (eventVisible(events[k], me, f, frames[i - 1], sight)) {
        seen.add(k);
        any = true;
      }
    }
    if (any || i === frames.length - 1) out.push(f);
  }
  return { frames: out, seen };
}

