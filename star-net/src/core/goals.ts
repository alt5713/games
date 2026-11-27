export const NIGHT_STAGES = 8;

export const TARGETS = [25, 65, 160, 380, 850, 1800, 3600, 7000] as const;

export const ENDLESS_GROWTH = 2.6;

export function targetFor(stage: number, scale = 1): number {
  const base =
    stage <= NIGHT_STAGES
      ? (TARGETS[stage - 1] as number)
      : (TARGETS[NIGHT_STAGES - 1] as number) * ENDLESS_GROWTH ** (stage - NIGHT_STAGES);
  return Math.round((base * scale) / 5) * 5 || 5;
}
