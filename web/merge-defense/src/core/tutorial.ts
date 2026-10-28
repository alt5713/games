import type { SimEvent } from './sim';

/**
 * First-play tutorial in three steps:
 * 1. summon two units  2. drag one onto the other to merge  3. start the first wave.
 * Pure state machine driven by sim events; the scene only draws hints.
 */
export type TutorialStep = 'summon' | 'merge' | 'wave' | 'done';
export const TUTORIAL_STEPS: readonly TutorialStep[] = ['summon', 'merge', 'wave'];
/** First two summons are forced to the same type so step 2 is always possible. */
export const TUTORIAL_UNIT = 'beat' as const;

export class Tutorial {
  step: TutorialStep;

  constructor(active: boolean) {
    this.step = active ? 'summon' : 'done';
  }

  get active(): boolean {
    return this.step !== 'done';
  }

  /** 1-based index for "1/3" style display. */
  get index(): number {
    return TUTORIAL_STEPS.indexOf(this.step) + 1;
  }

  /** Feed sim events; returns true when the step changed. */
  onEvent(ev: SimEvent, unitCount: number): boolean {
    const before = this.step;
    if (this.step === 'summon' && ev.type === 'summon' && unitCount >= 2) this.step = 'merge';
    else if (this.step === 'merge' && ev.type === 'merge') this.step = 'wave';
    else if ((this.step === 'wave' || this.step === 'merge' || this.step === 'summon') && ev.type === 'waveStart') this.step = 'done';
    return this.step !== before;
  }

  skip(): void {
    this.step = 'done';
  }
}
