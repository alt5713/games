import { DT } from './sim';

/**
 * Real-time -> fixed-tick driver for a run: speed (1x/2x), pause reasons and
 * the prep countdown. Pure (no Phaser), so pause/speed edge cases are testable.
 */
export type PauseReason = 'user' | 'hidden' | 'rotate' | 'overlay' | 'tutorial';
export type Speed = 1 | 2;

export const PREP_FIRST = 20;
export const PREP_NEXT = 10;
/** Frame deltas above this (tab switch, debugger, slow device) are clamped. */
export const MAX_FRAME_MS = 100;
export const MAX_STEPS_PER_FRAME = 12;

export class RunClock {
  speed: Speed = 1;
  prepTimer = PREP_FIRST;
  private acc = 0;
  private reasons = new Set<PauseReason>();

  get paused(): boolean {
    return this.reasons.size > 0;
  }

  has(reason: PauseReason): boolean {
    return this.reasons.has(reason);
  }

  pause(reason: PauseReason): void {
    this.reasons.add(reason);
  }

  resume(reason: PauseReason): void {
    this.reasons.delete(reason);
  }

  toggleSpeed(): Speed {
    this.speed = this.speed === 1 ? 2 : 1;
    return this.speed;
  }

  /**
   * Advance by a real frame delta. Returns how many fixed sim steps to run and
   * whether the prep countdown expired (caller starts the wave).
   */
  advance(deltaMs: number, inPrep: boolean): { steps: number; prepExpired: boolean } {
    if (this.paused || !(deltaMs > 0)) return { steps: 0, prepExpired: false };
    const dt = (Math.min(deltaMs, MAX_FRAME_MS) / 1000) * this.speed;
    let prepExpired = false;
    if (inPrep) {
      this.prepTimer -= dt;
      if (this.prepTimer <= 1e-9) prepExpired = true;
    }
    this.acc += dt;
    let steps = Math.floor(this.acc / DT + 1e-9);
    if (steps >= MAX_STEPS_PER_FRAME) {
      steps = MAX_STEPS_PER_FRAME;
      this.acc = 0; // drop the backlog instead of spiralling on slow devices
    } else {
      this.acc -= steps * DT;
    }
    return { steps, prepExpired };
  }

  /** After a wave starts, the next prep countdown is shorter. */
  waveStarted(): void {
    this.prepTimer = PREP_NEXT;
  }
}
