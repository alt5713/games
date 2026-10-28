/**
 * Procedural sound: every effect and the background loop are synthesized with
 * WebAudio oscillators/noise at runtime. No audio files are shipped.
 */
type Wave = OscillatorType;

class Sfx {
  private ctx: AudioContext | null = null;
  private master: GainNode | null = null;
  private musicGain: GainNode | null = null;
  private lastPlayed = new Map<string, number>();
  private musicTimer: number | null = null;
  private nextNoteTime = 0;
  private step = 0;
  soundOn = true;
  musicOn = true;

  /** Must be called from a user gesture (browser autoplay rules). */
  unlock(): void {
    if (typeof window === 'undefined') return;
    if (!this.ctx) {
      const Ctor = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!Ctor) return;
      this.ctx = new Ctor();
      this.master = this.ctx.createGain();
      this.master.gain.value = 0.35;
      this.master.connect(this.ctx.destination);
      this.musicGain = this.ctx.createGain();
      this.musicGain.gain.value = 0.18;
      this.musicGain.connect(this.master);
    }
    if (this.ctx.state === 'suspended') void this.ctx.resume();
    if (this.musicOn) this.startMusic();
  }

  /** App hidden: silence everything (scheduled music notes included) until resume(). */
  suspend(): void {
    this.stopMusic();
    if (this.ctx && this.ctx.state === 'running') void this.ctx.suspend();
  }

  resume(): void {
    if (!this.ctx) return;
    if (this.ctx.state === 'suspended') void this.ctx.resume();
    if (this.musicOn) this.startMusic();
  }

  setSound(on: boolean): void {
    this.soundOn = on;
  }

  setMusic(on: boolean): void {
    this.musicOn = on;
    if (on) this.startMusic();
    else this.stopMusic();
  }

  /** Rate-limit an effect key so dense combat does not turn into noise. */
  private gate(key: string, minMs: number): boolean {
    if (!this.ctx || !this.soundOn) return false;
    const now = performance.now();
    if (now - (this.lastPlayed.get(key) ?? -1e9) < minMs) return false;
    this.lastPlayed.set(key, now);
    return true;
  }

  private tone(freq: number, dur: number, type: Wave, vol: number, when = 0, slideTo?: number, dest?: AudioNode): void {
    const ctx = this.ctx!;
    const t0 = ctx.currentTime + when;
    const o = ctx.createOscillator();
    const g = ctx.createGain();
    o.type = type;
    o.frequency.setValueAtTime(freq, t0);
    if (slideTo) o.frequency.exponentialRampToValueAtTime(slideTo, t0 + dur);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(vol, t0 + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    o.connect(g).connect(dest ?? this.master!);
    o.start(t0);
    o.stop(t0 + dur + 0.02);
  }

  private noise(dur: number, vol: number, filterFreq: number): void {
    const ctx = this.ctx!;
    const len = Math.floor(ctx.sampleRate * dur);
    const buf = ctx.createBuffer(1, len, ctx.sampleRate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < len; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / len);
    const src = ctx.createBufferSource();
    src.buffer = buf;
    const f = ctx.createBiquadFilter();
    f.type = 'bandpass';
    f.frequency.value = filterFreq;
    const g = ctx.createGain();
    g.gain.value = vol;
    src.connect(f).connect(g).connect(this.master!);
    src.start();
  }

  ui(): void {
    if (this.gate('ui', 40)) this.tone(880, 0.06, 'triangle', 0.3);
  }
  summon(): void {
    if (this.gate('summon', 50)) this.tone(440, 0.15, 'triangle', 0.35, 0, 880);
  }
  merge(tier: number): void {
    if (!this.gate('merge', 60)) return;
    const base = 330 * Math.pow(1.122, tier);
    [1, 1.25, 1.5, 2].forEach((m, i) => this.tone(base * m, 0.18, 'sine', 0.3, i * 0.05));
  }
  shoot(type: string): void {
    if (!this.gate('shoot', 70)) return;
    const f: Record<string, number> = { beat: 1200, chord: 600, tempo: 800, spark: 1600, echo: 1000 };
    this.tone(f[type] ?? 900, 0.04, 'square', 0.05, 0, (f[type] ?? 900) * 0.7);
  }
  kill(boss: boolean): void {
    if (!this.gate(boss ? 'bossKill' : 'kill', boss ? 0 : 45)) return;
    this.noise(boss ? 0.6 : 0.12, boss ? 0.6 : 0.25, boss ? 300 : 1800);
    if (boss) [523, 659, 784, 1046].forEach((f, i) => this.tone(f, 0.3, 'triangle', 0.3, i * 0.1));
  }
  leak(): void {
    if (this.gate('leak', 120)) this.tone(160, 0.25, 'sawtooth', 0.25, 0, 80);
  }
  wave(): void {
    if (this.gate('wave', 200)) [392, 523].forEach((f, i) => this.tone(f, 0.2, 'triangle', 0.3, i * 0.12));
  }
  boss(): void {
    if (this.gate('boss', 500)) this.tone(70, 1.0, 'sawtooth', 0.35, 0, 50);
  }
  card(): void {
    if (this.gate('card', 80)) this.tone(660, 0.12, 'sine', 0.3, 0, 990);
  }
  win(): void {
    if (this.gate('win', 1000)) [523, 659, 784, 1046, 1318].forEach((f, i) => this.tone(f, 0.35, 'triangle', 0.35, i * 0.12));
  }
  lose(): void {
    if (this.gate('lose', 1000)) [392, 330, 262, 196].forEach((f, i) => this.tone(f, 0.4, 'sine', 0.3, i * 0.18));
  }
  error(): void {
    if (this.gate('error', 150)) this.tone(200, 0.12, 'square', 0.15);
  }

  // ---- background loop: original chord loop + pentatonic arpeggio, synthesized live
  private static readonly BPM = 104;
  private static readonly CHORDS = [
    [57, 60, 64], // A minor
    [53, 57, 60], // F
    [48, 52, 55], // C
    [55, 59, 62], // G
  ];
  private static readonly ARP = [0, 1, 2, 1, 0, 2, 1, 2];

  startMusic(): void {
    if (!this.ctx || this.musicTimer !== null || !this.musicOn) return;
    this.nextNoteTime = this.ctx.currentTime + 0.1;
    this.musicTimer = window.setInterval(() => this.schedule(), 50);
  }

  stopMusic(): void {
    if (this.musicTimer !== null) window.clearInterval(this.musicTimer);
    this.musicTimer = null;
  }

  private schedule(): void {
    const ctx = this.ctx;
    if (!ctx || !this.musicGain) return;
    const stepDur = 60 / Sfx.BPM / 2;
    while (this.nextNoteTime < ctx.currentTime + 0.2) {
      const bar = Math.floor(this.step / 8) % Sfx.CHORDS.length;
      const chord = Sfx.CHORDS[bar];
      const i = this.step % 8;
      const midi = chord[Sfx.ARP[i]] + 12;
      const when = this.nextNoteTime - ctx.currentTime;
      this.tone(midiHz(midi), stepDur * 0.9, 'triangle', 0.25, when, undefined, this.musicGain);
      if (i === 0) this.tone(midiHz(chord[0] - 12), stepDur * 7, 'sine', 0.35, when, undefined, this.musicGain);
      this.nextNoteTime += stepDur;
      this.step++;
    }
  }
}

const midiHz = (m: number): number => 440 * Math.pow(2, (m - 69) / 12);

export const sfx = new Sfx();
