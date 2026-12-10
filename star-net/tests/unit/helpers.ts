import * as run from '../../src/core/run.ts';
import { THREAD_IDS } from '../../src/core/types.ts';
import type { TargetCurveId } from '../../src/content/curves.ts';

export function createRun(curve: TargetCurveId): run.RunState {
  const s = run.createRun({ seed: 3, journal: 'calm', pool: [...THREAD_IDS], curve });
  run.pickStartThread(s, null);
  return s;
}

export function playBotStage(curve: TargetCurveId): number {
  const s = createRun(curve);
  s.jar = s.target;
  s.phase = 'shop';
  run.leaveShop(s);
  return s.target;
}
