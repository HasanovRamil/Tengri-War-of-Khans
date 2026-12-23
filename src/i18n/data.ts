/**
 * Game data in the chosen language: civs, techs, units, buildings.
 * Azerbaijani comes straight from the game tables; other languages from ./data/*.
 * Commanders' and cities' names are proper names and stay as they are.
 */
import { CIVS, UNIT_NAMES } from '@/game/civs';
import { DOCTRINES } from '@/game/doctrines';
import { commanderTitle, rulersOf } from '@/game/rulers';
import { BUILDING_NAMES } from '@/game/rules';
import { ALL_TECHS, BRANCH_NAMES, type Branch, type Tech } from '@/game/techs';
import type { BuildingType, CivId, GameState, Player, UnitType } from '@/game/types';
import { getLang, setRefResolver, t } from './index';
import { DATA_EN } from './data/en';
import { DATA_RU } from './data/ru';
import { DATA_TR } from './data/tr';
import type { DataTable } from './data/types';

const TABLES: Record<'en' | 'ru' | 'tr', DataTable> = { en: DATA_EN, ru: DATA_RU, tr: DATA_TR };
const table = (): DataTable | undefined => {
  const l = getLang();
  return l === 'az' ? undefined : TABLES[l];
};

export const civName = (id: CivId) => table()?.civs[id]?.[0] ?? CIVS[id].name;
export const civShort = (id: CivId) => table()?.civs[id]?.[1] ?? CIVS[id].short;
export const civTitle = (id: CivId) => table()?.civs[id]?.[2] ?? CIVS[id].title;
export const civKing = (id: CivId) => table()?.civs[id]?.[3] ?? CIVS[id].king;
/** The ruler a player (or lobby seat) picked, in the chosen language; the civ's default king otherwise */
export const kingOf = (p: { civId: CivId; ruler?: number }) =>
  p.ruler !== undefined && p.ruler >= 0 && p.ruler <= 2 ? rulersOf(p.civId, getLang())[p.ruler] : civKing(p.civId);
export const civShip = (id: CivId) => table()?.civs[id]?.[4] ?? CIVS[id].shipName;
export function civStrengths(id: CivId): string[] {
  const r = table()?.civs[id];
  return (r ? [r[5], r[6], r[7]] : CIVS[id].strengths).filter(Boolean);
}
export const civWeakness = (id: CivId) => table()?.civs[id]?.[8] ?? CIVS[id].weakness;
/** The civ's doctrine: [advantage, drawback] in the chosen language */
export const civDoctrine = (id: CivId): [string, string] | undefined => DOCTRINES[id]?.[getLang()];
export function civLevels(id: CivId): { level: number; title: string; hero: string; text: string }[] {
  const r = table()?.civs[id];
  return CIVS[id].levels.map((l, i) => (r ? { level: l.level, title: r[9 + i * 3], hero: r[10 + i * 3], text: r[11 + i * 3] } : l));
}

export const techName = (tech: Pick<Tech, 'id' | 'name'>) => table()?.techs[tech.id]?.[0] ?? tech.name;
export const techText = (tech: Pick<Tech, 'id' | 'text'>) => table()?.techs[tech.id]?.[1] ?? tech.text;
export const techNameById = (id: string) => (ALL_TECHS[id] ? techName(ALL_TECHS[id]) : id);

/** Unit name; ships show the civ's own ship name and commanders its own title (Paşa, Noyan…) when the civ is known */
export function unitName(type: UnitType | 'villager', civ?: CivId): string {
  if (type === 'ship' && civ) return civShip(civ);
  if (type === 'commander' && civ) return commanderTitle(civ, getLang()) || (table()?.units.commander ?? UNIT_NAMES.commander);
  if (type === 'villager') return table()?.units.villager ?? 'Kəndli';
  return table()?.units[type] ?? UNIT_NAMES[type];
}
export const buildingName = (b: BuildingType) => table()?.buildings[b] ?? BUILDING_NAMES[b];
export const branchName = (b: Branch) => table()?.branches[b] ?? BRANCH_NAMES[b];

/**
 * How a player is shown: computer rulers by their nation, "Sən" in the chosen
 * language, people by the name they picked.
 */
export function playerName(p: Pick<Player, 'isAI' | 'name' | 'civId'>): string {
  if (p.isAI || p.name === CIVS[p.civId].short) return civShort(p.civId);
  if (p.name === 'Sən') return t('Sən');
  const m = /^Oyunçu (\d+)$/.exec(p.name);
  if (m) return t('Oyunçu {n}', { n: m[1] });
  return p.name;
}

let currentState: GameState | undefined;
/** The game the "@player:p1" references in engine messages point to */
export function setMessageState(s: GameState | undefined) {
  currentState = s;
}

// engine messages carry references like "@tech:farming" in their params
setRefResolver((v) => {
  const [kind, id] = [v.slice(1, v.indexOf(':')), v.slice(v.indexOf(':') + 1)];
  if (kind === 'tech') return techNameById(id);
  if (kind === 'unit') return unitName(id as UnitType);
  if (kind === 'building') return buildingName(id as BuildingType);
  if (kind === 'civ') return civShort(id as CivId);
  if (kind === 'player') {
    const p = currentState?.players.find((pp) => pp.id === id);
    return p ? playerName(p) : id;
  }
  return v;
});

/** Translate an engine message (Azerbaijani template + params) */
export function engineText(text: string, params?: Record<string, string | number>): string {
  return t(text, params);
}

/** "🪙5 🏠Bursa" — a deal side; resources are icons, cities are names */
export function dealTextT(d: { food?: number; wood?: number; stone?: number; gold?: number; cities?: string[] }, s: GameState): string {
  const icon = { food: '🍖', wood: '🪵', stone: '🪨', gold: '🪙' } as const;
  const parts = (['food', 'wood', 'stone', 'gold'] as const).filter((k) => (d[k] ?? 0) > 0).map((k) => `${icon[k]}${d[k]}`);
  for (const id of d.cities ?? []) parts.push(`🏠${s.cities[id]?.name ?? '?'}`);
  return parts.join(' ') || t('heç nə');
}
