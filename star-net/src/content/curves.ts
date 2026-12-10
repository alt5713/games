import type { JournalId } from '../core/types.ts';

export const TARGET_CURVES = {
  current: [25, 65, 160, 380, 850, 1800, 3600, 7000],
  fable_40_3200: [40, 75, 140, 260, 490, 915, 1710, 3200],
} as const satisfies Record<string, readonly number[]>;

export type TargetCurveId = keyof typeof TARGET_CURVES;

export const ACTIVE_TARGET_CURVE: TargetCurveId = 'current';

export const ENDLESS_GROWTH = 2.6;

export const JOURNAL_TARGET_SCALE: Record<JournalId, number> = {
  calm: 1,
  long_night: 1.5,
  dew_rain: 1,
  one_needle: 1,
};
