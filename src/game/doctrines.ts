// Doctrines: one built-in advantage and one drawback per civ (see rules.ts / turn.ts for the effects).
import type { CivId } from './types';
import doctrinesJson from '../../shared/doctrines.json';

export type DoctrineLang = 'az' | 'en' | 'ru' | 'tr';

export const DOCTRINES = doctrinesJson as unknown as Partial<Record<CivId, Record<DoctrineLang, [string, string]>>>;
