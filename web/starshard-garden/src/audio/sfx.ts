/**
 * Procedural sound effects (WebAudio oscillators, no audio files).
 * The AudioContext is created lazily on the first user gesture.
 */
type Ctx = AudioContext;

const PENTA = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21];

export class Sfx {
  enabled = true;
  private ctx: Ctx | null = null;
  private master: GainNode | null = null;

  /** Call from a user gesture (pointerdown/click) to unlock audio on mobile. */
  unlock(): void {
    if (!this.enabled) return;
    if (!this.ctx) {
      const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!AC) return;
      try {
        this.ctx = new AC();
        this.master = this.ctx.createGain();
        this.master.gain.value = 0.32;
        this.master.connect(this.ctx.destination);
      } catch {
        this.ctx = null;
        return;
      }
    }
    if (this.ctx.state === 'suspended') void this.ctx.resume();
  }

  private tone(freq: number, start: number, dur: number, type: OscillatorType = 'sine', vol = 0.5, slideTo?: number): void {
    const ctx = this.ctx;
    if (!ctx || !this.master || !this.enabled) return;
    const t0 = ctx.currentTime + start;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, t0);
    if (slideTo) osc.frequency.exponentialRampToValueAtTime(slideTo, t0 + dur);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(vol, t0 + 0.012);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    osc.connect(g);
    g.connect(this.master);
    osc.start(t0);
    osc.stop(t0 + dur + 0.02);
  }

  private note(semi: number, base = 523.25): number {
    return base * 2 ** (semi / 12);
  }

  pick(): void {
    this.tone(660, 0, 0.07, 'triangle', 0.25);
  }

  place(size: number): void {
    this.tone(this.note(-12 + (4 - size) * 2), 0, 0.14, 'triangle', 0.45);
    this.tone(this.note(-5 + (4 - size) * 2), 0.02, 0.1, 'sine', 0.2);
  }

  invalid(): void {
    this.tone(180, 0, 0.12, 'sine', 0.3, 140);
  }

  bloom(lines: number): void {
    const n = Math.min(6, 3 + lines);
    for (let i = 0; i < n; i++) this.tone(this.note(PENTA[i]), i * 0.06, 0.32, 'sine', 0.35);
  }

  cross(dirs: number): void {
    for (const [i, s] of [0, 4, 7, 12, 16].slice(0, 3 + dirs).entries()) this.tone(this.note(s), i * 0.03, 0.6, 'triangle', 0.3);
    this.tone(this.note(24), 0.18, 0.4, 'sine', 0.18);
  }

  constellation(): void {
    for (let i = 0; i < 4; i++) this.tone(this.note(PENTA[5 + i]), i * 0.08, 0.5, 'sine', 0.22);
  }

  combo(): void {
    this.cross(3);
    this.constellation();
  }

  newHand(): void {
    this.tone(this.note(7), 0, 0.16, 'sine', 0.18);
    this.tone(this.note(12), 0.07, 0.2, 'sine', 0.18);
  }

  nightEnd(): void {
    [12, 9, 7, 4, 0].forEach((s, i) => this.tone(this.note(s, 392), i * 0.14, 0.45, 'sine', 0.3));
  }

  click(): void {
    this.tone(880, 0, 0.05, 'sine', 0.15);
  }
}
