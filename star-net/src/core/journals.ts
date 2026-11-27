import type { JournalId, ViewMode } from './types.ts';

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
  calm: BASE,
  long_night: { ...BASE, observations: 5, targetScale: 1.5 },
  dew_rain: { ...BASE, startDew: BASE.startDew + 8, shakes: { wide: 4, deep: 2 } },
  one_needle: { ...BASE, maxLocks: 0, patternBonus: 1 },
};

export const DEW_RATE: Record<ViewMode, number> = { wide: 0.05, deep: 0.1 };
