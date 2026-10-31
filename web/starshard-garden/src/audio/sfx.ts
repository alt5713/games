/**
 * Procedural sound (WebAudio oscillators only, no audio files).
 *
 * Signal chain: voices → master gain → soft low-pass → compressor → speakers, with a
 * quiet feedback-delay "garden air" send so chimes ring a little. The AudioContext is
 * created lazily on the first user gesture (mobile autoplay rules) and suspended
 * while the tab is hidden. A voice budget keeps low-end phones from stacking up
 * dozens of oscillators during big blooms.
 */
import { AMBIENT, ambientChord, ambientPhrase, type AmbientNote } from './ambient';

type Ctx = AudioContext;
export type AudioFactory = () => Ctx | null;

/** Major pentatonic steps (semitones) — every combination sounds gentle. */
export const PENTA = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24];
/** Upper bound of overlapping oscillators. Extra notes are dropped, never queued. */
export const MAX_VOICES = 24;

/** Counts live voices so bursts cannot exceed {@link MAX_VOICES}. Pure (testable). */
export class VoiceBudget {
  private ends: number[] = [];
  constructor(readonly max = MAX_VOICES) {}

  /** Reserves `n` oscillators from `start` to `end` (seconds); false when they do not fit. */
  take(start: number, end: number, n = 1): boolean {
    this.ends = this.ends.filter((e) => e > start);
    if (this.ends.length + n > this.max) return false;
    for (let i = 0; i < n; i++) this.ends.push(end);
    return true;
  }

  get live(): number {
    return this.ends.length;
  }
}

function defaultFactory(): Ctx | null {
  if (typeof window === 'undefined') return null;
  const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
  if (!AC) return null;
  try {
    return new AC();
  } catch {
    return null;
  }
}

interface ToneOpts {
  type?: OscillatorType;
  vol?: number;
  slideTo?: number;
  attack?: number;
  /** Detuned twin oscillator (cents) for a warmer chime. 0 = single voice. */
  detune?: number;
  /** Amount sent to the delay "air" (0..1). */
  air?: number;
}

export class Sfx {
  /** Effect sounds on/off (settings.sound). */
  enabled = true;
  /** Background ambient on/off (settings.music). */
  musicOn = true;
  /** Master mute from the HUD button (settings.muted). */
  muted = false;
  private ctx: Ctx | null = null;
  private master: GainNode | null = null;
  private air: GainNode | null = null;
  private voices = new VoiceBudget();
  private ambientTimer: ReturnType<typeof setTimeout> | null = null;
  private ambientStep = 0;
  private ambientSeed = 1;
  private hidden = false;
  /** Created oscillators (diagnostics/tests). */
  oscCount = 0;

  constructor(private factory: AudioFactory = defaultFactory) {}

  private get fxOn(): boolean {
    return this.enabled && !this.muted;
  }

  private get ambientOn(): boolean {
    return this.musicOn && !this.muted && !this.hidden;
  }

  /** Call from a user gesture (pointerdown/keydown) to unlock audio on mobile. */
  unlock(): void {
    if (!this.fxOn && !this.ambientOn) return;
    if (!this.ctx) {
      const ctx = this.factory();
      if (!ctx) return;
      try {
        this.ctx = ctx;
        this.master = ctx.createGain();
        this.master.gain.value = 0.3;
        const lp = ctx.createBiquadFilter();
        lp.type = 'lowpass';
        lp.frequency.value = 5200;
        lp.Q.value = 0.4;
        const comp = ctx.createDynamicsCompressor();
        comp.threshold.value = -18;
        comp.ratio.value = 4;
        this.master.connect(lp);
        lp.connect(comp);
        comp.connect(ctx.destination);
        // Garden air: a soft feedback delay on a send bus.
        this.air = ctx.createGain();
        this.air.gain.value = 0.22;
        const delay = ctx.createDelay(1);
        delay.delayTime.value = 0.23;
        const fb = ctx.createGain();
        fb.gain.value = 0.32;
        const tone = ctx.createBiquadFilter();
        tone.type = 'lowpass';
        tone.frequency.value = 2600;
        this.air.connect(delay);
        delay.connect(tone);
        tone.connect(fb);
        fb.connect(delay);
        tone.connect(this.master);
      } catch {
        this.ctx = null;
        this.master = null;
        return;
      }
    }
    if (this.ctx.state === 'suspended' && !this.hidden) void this.ctx.resume();
    this.syncAmbient();
  }

  /** Applies on/off flags (call after changing enabled/musicOn/muted). */
  refresh(): void {
    if (this.ctx && (this.fxOn || this.ambientOn)) this.unlock();
    this.syncAmbient();
  }

  /** Tab hidden/visible: suspend the context and pause the ambient loop. */
  setHidden(hidden: boolean): void {
    this.hidden = hidden;
    if (!this.ctx) return;
    if (hidden) void this.ctx.suspend?.();
    else if (this.fxOn || this.musicOn) void this.ctx.resume?.();
    this.syncAmbient();
  }

  private tone(freq: number, start: number, dur: number, o: ToneOpts = {}, ambient = false): void {
    const ctx = this.ctx;
    if (!ctx || !this.master || (ambient ? !this.ambientOn : !this.fxOn)) return;
    const t0 = ctx.currentTime + start;
    const pair = o.detune ? 2 : 1;
    if (!this.voices.take(t0, t0 + dur + 0.05, pair)) return;
    const vol = (o.vol ?? 0.5) / pair;
    const attack = o.attack ?? 0.008;
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(vol, t0 + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    g.connect(this.master);
    if (o.air && this.air) {
      const send = ctx.createGain();
      send.gain.value = o.air;
      g.connect(send);
      send.connect(this.air);
    }
    for (let k = 0; k < pair; k++) {
      const osc = ctx.createOscillator();
      this.oscCount++;
      osc.type = o.type ?? 'sine';
      osc.frequency.setValueAtTime(freq, t0);
      if (k === 1 && o.detune) osc.detune.setValueAtTime(o.detune, t0);
      if (o.slideTo) osc.frequency.exponentialRampToValueAtTime(o.slideTo, t0 + dur);
      osc.connect(g);
      osc.start(t0);
      osc.stop(t0 + dur + 0.03);
    }
  }

  private note(semi: number, base = 523.25): number {
    return base * 2 ** (semi / 12);
  }

  /** Picking up a shard: a light, slightly varied tick. */
  pick(): void {
    this.tone(this.note(PENTA[3 + Math.floor(Math.random() * 3)]), 0, 0.08, { type: 'triangle', vol: 0.18 });
  }

  /** Planting: a soft wooden "tok" — bigger shards sound lower. */
  place(size: number): void {
    const s = -12 + (4 - size) * 2;
    this.tone(this.note(s), 0, 0.16, { type: 'triangle', vol: 0.42, slideTo: this.note(s - 1) });
    this.tone(this.note(s + 7), 0.015, 0.12, { vol: 0.16 });
  }

  /** The drop snapped onto a new spot while dragging (very quiet). */
  snap(): void {
    this.tone(this.note(19), 0, 0.04, { vol: 0.06 });
  }

  invalid(): void {
    this.tone(220, 0, 0.14, { vol: 0.22, slideTo: 165 });
  }

  /** Row bloom: a rising pentatonic run, longer with more rows. */
  bloom(lines: number): void {
    const n = Math.min(7, 3 + lines);
    for (let i = 0; i < n; i++) this.tone(this.note(PENTA[i]), i * 0.055, 0.42, { vol: 0.3, detune: 6, air: 0.5 });
  }

  cross(dirs: number): void {
    for (const [i, s] of [0, 4, 7, 12, 16].slice(0, 3 + dirs).entries()) this.tone(this.note(s), i * 0.03, 0.7, { type: 'triangle', vol: 0.26, air: 0.6 });
    this.tone(this.note(24), 0.18, 0.6, { vol: 0.16, detune: 8, air: 0.8 });
  }

  /** Constellation: high twinkling bells. */
  constellation(): void {
    for (let i = 0; i < 4; i++) this.tone(this.note(PENTA[6 + i]), i * 0.09, 0.6, { vol: 0.18, detune: 9, air: 0.9 });
  }

  combo(): void {
    this.cross(3);
    this.constellation();
  }

  newHand(): void {
    this.tone(this.note(7), 0, 0.18, { vol: 0.14, air: 0.3 });
    this.tone(this.note(12), 0.07, 0.22, { vol: 0.14, air: 0.3 });
  }

  /** Night end: a slow falling lullaby. */
  nightEnd(): void {
    [12, 9, 7, 4, 0].forEach((s, i) => this.tone(this.note(s, 392), i * 0.16, 0.6, { vol: 0.24, detune: 5, air: 0.7 }));
  }

  /** New best: a short bright fanfare. */
  fanfare(): void {
    [0, 4, 7, 12].forEach((s, i) => this.tone(this.note(s), i * 0.09, 0.45, { type: 'triangle', vol: 0.24, air: 0.6 }));
    this.tone(this.note(16), 0.4, 0.8, { vol: 0.18, detune: 7, air: 0.9 });
  }

  /** Tutorial step done. */
  step(): void {
    this.tone(this.note(12), 0, 0.2, { vol: 0.18, air: 0.4 });
    this.tone(this.note(16), 0.08, 0.3, { vol: 0.18, air: 0.4 });
  }

  click(): void {
    this.tone(880, 0, 0.05, { vol: 0.12 });
  }

  // ------------------------------------------------------------ ambient

  /** Starts/stops the ambient loop to match the flags. */
  private syncAmbient(): void {
    const want = !!this.ctx && this.ambientOn;
    if (want && this.ambientTimer === null) {
      this.ambientSeed = (Math.random() * 2 ** 31) >>> 0;
      this.ambientStep = 0;
      this.ambientTick();
    } else if (!want && this.ambientTimer !== null) {
      clearTimeout(this.ambientTimer);
      this.ambientTimer = null;
    }
  }

  private ambientTick(): void {
    const phrase = ambientPhrase(this.ambientSeed + Math.floor(this.ambientStep / AMBIENT.phraseLength), AMBIENT.phraseLength);
    const n: AmbientNote = phrase[this.ambientStep % AMBIENT.phraseLength];
    if (this.ambientStep % AMBIENT.phraseLength === 0) {
      for (const semi of ambientChord(n.semi)) this.tone(this.note(semi, AMBIENT.baseHz), 0, AMBIENT.padSeconds, { vol: AMBIENT.padVolume, attack: 1.4, detune: 4 }, true);
    }
    this.tone(this.note(n.semi, AMBIENT.baseHz * 2), 0, n.seconds, { vol: AMBIENT.bellVolume, attack: 0.05, air: 1 }, true);
    this.ambientStep++;
    this.ambientTimer = setTimeout(() => this.ambientTick(), n.gapMs);
  }
}
