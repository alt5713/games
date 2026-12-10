import { ACTIVE_TARGET_CURVE, ENDLESS_GROWTH, TARGET_CURVES, type TargetCurveId } from '../content/curves.ts';

export const NIGHT_STAGES = 8;

export const TARGETS = TARGET_CURVES[ACTIVE_TARGET_CURVE];

export function curveValues(curve: TargetCurveId = ACTIVE_TARGET_CURVE): readonly number[] {
  return TARGET_CURVES[curve];
}

export function targetFor(stage: number, scale = 1, curve: TargetCurveId = ACTIVE_TARGET_CURVE): number {
  const values = curveValues(curve);
  const base =
    stage <= NIGHT_STAGES
      ? (values[stage - 1] as number)
      : (values[NIGHT_STAGES - 1] as number) * ENDLESS_GROWTH ** (stage - NIGHT_STAGES);
  return Math.round((base * scale) / 5) * 5 || 5;
}
