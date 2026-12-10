export interface Tween {
  t: number;
  dur: number;
  delay: number;
  step: (p: number) => void;
  done?: () => void;
}

export const easeOut = (p: number) => 1 - (1 - p) ** 3;
export const easeBack = (p: number) => 1 + 2.2 * (p - 1) ** 3 + 1.2 * (p - 1) ** 2;
export const pulse = (p: number) => Math.sin(p * Math.PI);

export class Tweens {
  private list: Tween[] = [];

  add(dur: number, delay: number, step: (p: number) => void, done?: () => void): void {
    step(0);
    this.list.push({ t: 0, dur: Math.max(1, dur), delay, step, ...(done ? { done } : {}) });
  }

  get active(): boolean {
    return this.list.length > 0;
  }

  tick(dt: number): void {
    const live: Tween[] = [];
    for (const tw of this.list) {
      if (tw.delay > 0) {
        tw.delay -= dt;
        live.push(tw);
        continue;
      }
      tw.t += dt;
      const p = Math.min(1, tw.t / tw.dur);
      tw.step(p);
      if (p < 1) live.push(tw);
      else tw.done?.();
    }
    this.list = live;
  }
}
