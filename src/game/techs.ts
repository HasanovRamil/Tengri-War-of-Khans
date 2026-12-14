import { CIVS } from './civs';
import type { BuildingType, CivId, DiplomacyMode, UnitType } from './types';
import techsJson from '../../shared/techs.json';

export type Branch = 'economy' | 'riding' | 'forest' | 'mining' | 'navy' | 'state';

export const BRANCH_NAMES = techsJson.branches as Record<Branch, string>;

export interface Tech {
  id: string;
  name: string;
  branch: Branch;
  tier: number;
  requires?: string;
  unlocksUnits?: UnitType[];
  unlocksBuildings?: BuildingType[];
  text: string;
  /** Only for one civ – replaces a common tech in the same slot */
  unique?: boolean;
  /** Priced as this tier instead of its own (a tech moved deeper in the tree keeps its old price) */
  costTier?: number;
  /** Price multiplier (the intelligence branch is dear: ×1.5) */
  costMult?: number;
  /** A second parent: both must be researched (drawn as a second line in the tree) */
  requires2?: string;
  /** A fork: researching this locks the other one for the rest of the game (and back) */
  excludes?: string;
}

/**
 * The research tree grows from one trunk into five branches (like Polytopia):
 * only the five first techs are open at the start, everything else needs its parent.
 */
const COMMON = techsJson.common as Tech[];

/** Parent → children, for drawing the tree */
export function techChildren(tree: Tech[], parent: string | undefined): Tech[] {
  return tree.filter((t) => t.requires === parent);
}

const UNIQUE = techsJson.unique as Tech[];

export const ALL_TECHS: Record<string, Tech> = Object.fromEntries([...COMMON, ...UNIQUE].map((t) => [t.id, t]));

/** Elçilik, Andlaşma, İttifaq ticarəti: open from the start in İttifaq mode, gone in İttifaqsız mode */
export const ALLIANCE_TECHS = ['embassy', 'covenant', 'allianceTrade'];

/** İttifaqsız mode: the alliance techs leave the tree and the intelligence branch grows from Törə */
function commonFor(mode: DiplomacyMode | undefined): Tech[] {
  if (mode !== 'noAlliance') return COMMON;
  return COMMON.filter((t) => !ALLIANCE_TECHS.includes(t.id)).map((t) => (t.requires === 'embassy' ? { ...t, requires: 'tore' } : t));
}

/** The research tree a civ sees: common techs with its unique ones swapped in (and the diplomacy mode applied). */
export function techTreeFor(civId: CivId, mode?: DiplomacyMode): Tech[] {
  const civ = CIVS[civId];
  return commonFor(mode).map((t) => {
    const requires = t.requires ? civTechId(civId, t.requires) : undefined;
    const requires2 = t.requires2 ? civTechId(civId, t.requires2) : undefined;
    const excludes = t.excludes ? civTechId(civId, t.excludes) : undefined;
    const uid = civ.uniqueTechs[t.id];
    if (!uid) return requires === t.requires && requires2 === t.requires2 && excludes === t.excludes ? t : { ...t, requires, requires2, excludes };
    const u = ALL_TECHS[uid];
    return { ...u, branch: t.branch, tier: t.tier, requires, requires2, excludes };
  });
}

/** The leading ruler's start tech: his own (civs.json levels[i].startTech) or the state's. No ruler (the computer, old saves) = the 3rd. */
export function civStartTech(civId: CivId, ruler?: number): string {
  const civ = CIVS[civId];
  const lvl = ruler === 0 || ruler === 1 || ruler === 2 ? ruler : 2;
  return civ.levels[lvl]?.startTech ?? civ.startTech;
}

/** Starting techs for a civ: its ruler's start tech + any common unit-only tech already unlocked on Turn 1 (+ the alliance techs in İttifaq mode). */
export function startingTechs(civId: CivId, mode?: DiplomacyMode, ruler?: number): string[] {
  const startTech = civStartTech(civId, ruler);
  const startId = civTechId(civId, startTech);
  const out: string[] = [startId];
  if (mode === 'alliance') for (const id of ALLIANCE_TECHS) out.push(civTechId(civId, id));
  const startUnits = new Set<UnitType>(ALL_TECHS[startId]?.unlocksUnits ?? []);
  if (startId !== startTech) {
    for (const u of ALL_TECHS[startTech]?.unlocksUnits ?? []) startUnits.add(u);
  }
  if (startUnits.size === 0) return out;
  for (const t of techTreeFor(civId, mode)) {
    if (t.unique) continue;
    if (!t.unlocksUnits?.length || t.unlocksBuildings?.length) continue;
    if (t.unlocksUnits.every((u) => startUnits.has(u)) && !out.includes(t.id)) {
      out.push(t.id);
    }
  }
  return out;
}

/** How many techs a player has researched (the free starting techs do not count). */
export function researchedCount(techs: string[], civId: CivId, mode?: DiplomacyMode): number {
  // the free starting techs of any of the state's rulers (the price does not depend on who leads)
  const free = new Set([0, 1, 2].flatMap((r) => startingTechs(civId, mode, r)));
  return techs.filter((t) => !free.has(t)).length;
}

/**
 * Gold cost grows with tier and number of cities (like Polytopia), every
 * two techs already researched make the next one 1 gold dearer, and
 * Yazı / Mədrəsə give a discount.
 */
export function techCost(tech: Tech, cityCount: number, civId: CivId, techs: string[], mode?: DiplomacyMode): number {
  const base = (tech.costTier ?? tech.tier) * 2 + Math.max(0, cityCount - 1) + Math.floor(researchedCount(techs, civId, mode) / 2);
  const discount = (techs.includes('writing') ? 0.1 : 0) + (techs.includes('madrasa') ? 0.15 : 0);
  const civMult = civId === 'maratha' && tech.id === 'mountaineering' ? 0.5 : doctrineTechMult(civId, tech);
  return Math.max(1, Math.round(base * (1 - discount) * civMult * (tech.costMult ?? 1)));
}

/** Doctrine research prices: Rusiya +10%; Göytürk sea techs +20%; Yaponiya diplomacy and intelligence +20% */
const DIPLOMACY_TECHS = ['embassy', 'covenant', 'spies', 'informers', 'greatMap', 'spyNetwork'];
function doctrineTechMult(civId: CivId, tech: Tech): number {
  if (civId === 'russia') return 1.1;
  if (civId === 'gokturk' && tech.branch === 'navy') return 1.2;
  if (civId === 'japan' && DIPLOMACY_TECHS.includes(tech.id)) return 1.2;
  return 1;
}

/** Resolve a common tech id to the one a civ actually has (e.g. 'trade' -> 'silkRoad'). */
export function civTechId(civId: CivId, commonId: string): string {
  return CIVS[civId].uniqueTechs[commonId] ?? commonId;
}

/** The fork partner this civ has locked by its choice (undefined = still open) */
export function lockedBy(techs: string[], civId: CivId, techId: string, mode?: DiplomacyMode): string | undefined {
  const t = techTreeFor(civId, mode).find((x) => x.id === techId);
  return t?.excludes && techs.includes(t.excludes) ? t.excludes : undefined;
}

export function hasTech(techs: string[], civId: CivId, commonId: string): boolean {
  return techs.includes(civTechId(civId, commonId)) || techs.includes(commonId);
}