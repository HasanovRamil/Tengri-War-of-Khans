import type { CivId, UnitStats, UnitType } from './types';

// The tables live in shared/*.json: the app, the server and the Godot client all read the same file.
import civsJson from '../../shared/civs.json';
import units from '../../shared/units.json';

/** Normal (baseline) unit stats. Civs override parts of these. */
export const BASE_UNITS = units.base as Record<UnitType, UnitStats>;

export const UNIT_NAMES = units.names as Record<UnitType, string>;

export interface CivLevel {
  level: 1 | 2 | 3;
  title: string;
  hero: string;
  text: string;
  /** This ruler's own start tech (Krum: Törə, Asparux: Atçılıq); none = the state's startTech */
  startTech?: string;
}

/** Hərbi, iqtisadi, müdafiə, manevr, dəniz */
export type PlayStyle = 'military' | 'economy' | 'defense' | 'maneuver' | 'naval';

export interface Civ {
  id: CivId;
  group: 'turk' | 'world';
  name: string;
  short: string;
  color: string;
  king: string;
  /** How the ruler is addressed: Sultan, Şah, Xan, Kraliça, Çar... */
  title: string;
  startTech: string;
  /** How this nation plays: the computer picks its side of each research fork by this */
  style: PlayStyle;
  /** commonTechId -> uniqueTechId */
  uniqueTechs: Record<string, string>;
  units: Partial<Record<UnitType, Partial<UnitStats>>>;
  /** Display name of the ship for this civ */
  shipName: string;
  strengths: string[];
  weakness: string;
  cityNames: string[];
  levels: CivLevel[];
  /** +1 attack when fighting inside someone else's land (Malazgird) */
  enemyLandAttack?: boolean;
  /** Extra gold when capturing an enemy city */
  conquestLoot?: number;
  /** Gold for capturing a neutral village (default 2) */
  villageReward?: number;
  /** +2 attack against kings (Bulqar Krum: 811-də imperator Nikeforu öldürdü) */
  kingHunter?: boolean;
  /** Soldiers history does not know here, added so that everyone leads the same army (scripts/equal-units.py) */
  added?: UnitType[];
  /** Rulers whose age did know the catapult: no such note for them */
  addedNot?: string[];
}

export const CIVS = civsJson as unknown as Record<CivId, Civ>;

export const CIV_LIST: Civ[] = Object.values(CIVS);
