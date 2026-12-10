import type { JournalId, ViewMode } from './types.ts';
import { JOURNAL_TARGET_SCALE } from '../content/curves.ts';

export interface JournalRules {
  observations: number;
  targetScale: number;
  startDew: number;
  shakes: Record<ViewMode, number>;
  maxLocks: number;
  patternBonus: number;
}

const BASE: JournalRules = {
  observations: 3,
  targetScale: 1,
  startDew: 4,
  shakes: { wide: 5, deep: 3 },
  maxLocks: 1,
  patternBonus: 0,
};

export const JOURNALS: Record<JournalId, JournalRules> = {
  calm: { ...BASE, targetScale: JOURNAL_TARGET_SCALE.calm },
  long_night: { ...BASE, observations: 5, targetScale: JOURNAL_TARGET_SCALE.long_night },
  dew_rain: { ...BASE, startDew: BASE.startDew + 8, shakes: { wide: 4, deep: 2 }, targetScale: JOURNAL_TARGET_SCALE.dew_rain },
  one_needle: { ...BASE, maxLocks: 0, patternBonus: 1, targetScale: JOURNAL_TARGET_SCALE.one_needle },
};

export const DEW_RATE: Record<ViewMode, number> = { wide: 0.05, deep: 0.1 };
