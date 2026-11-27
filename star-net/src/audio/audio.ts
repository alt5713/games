export type Sfx = 'shake' | 'lock' | 'pattern' | 'jar' | 'clear' | 'lose' | 'buy' | 'click' | 'seal';

const PENTA = [0, 2, 4, 7, 9, 12, 14, 16];
const CHORDS = [
  [53, 57, 60, 64],
  [57, 60, 64, 67],
  [50, 53, 57, 60],
  [46, 50, 53, 57],
];
const midi = (n: number) => 440 * 2 ** ((n - 69) / 12);

export class AudioEngine {
  private ctx: AudioContext | null = null;
  private sfxGain: GainNode | null = null;
  private bgmGain: GainNode | null = null;
  private noise: AudioBuffer | null = null;
  private bgmTimer: number | null = null;
  private nextBeat = 0;
  private beat = 0;
  private volumes = { bgm: 0.6, sfx: 0.8 };
  private wantBgm = false;

  unlock(): void {
    if (this.ctx) {
      if (this.ctx.state === 'suspended') void this.ctx.resume();
      return;
    }
    const Ctor = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctor) return;
    try {
      this.ctx = new Ctor();
    } catch {
      return;
    }
    this.sfxGain = this.ctx.createGain();
    this.bgmGain = this.ctx.createGain();
    this.sfxGain.connect(this.ctx.destination);
    this.bgmGain.connect(this.ctx.destination);
    const len = this.ctx.sampleRate;
    this.noise = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const data = this.noise.getChannelData(0);
    for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
    this.applyVolumes();
    if (this.wantBgm) this.startBgm();
  }

  setVolumes(bgm: number, sfx: number): void {
    this.volumes = { bgm, sfx };
    this.applyVolumes();
  }

  private applyVolumes(): void {
    if (!this.ctx || !this.sfxGain || !this.bgmGain) return;
    const now = this.ctx.currentTime;
    this.sfxGain.gain.setTargetAtTime(this.volumes.sfx * 0.5, now, 0.02);
    this.bgmGain.gain.setTargetAtTime(this.volumes.bgm * 0.22, now, 0.05);
  }

  private tone(freq: number, start: number, dur: number, type: OscillatorType, vol: number, out: AudioNode, attack = 0.005): void {
    if (!this.ctx) return;
    const o = this.ctx.createOscillator();
    const g = this.ctx.createGain();
    o.type = type;
    o.frequency.setValueAtTime(freq, start);
    g.gain.setValueAtTime(0.0001, start);
    g.gain.linearRampToValueAtTime(vol, start + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, start + dur);
    o.connect(g).connect(out);
    o.start(start);
    o.stop(start + dur + 0.05);
  }

  private hiss(start: number, dur: number, from: number, to: number, vol: number): void {
    if (!this.ctx || !this.noise || !this.sfxGain) return;
    const src = this.ctx.createBufferSource();
    src.buffer = this.noise;
    const f = this.ctx.createBiquadFilter();
    f.type = 'bandpass';
    f.Q.value = 2.5;
    f.frequency.setValueAtTime(from, start);
    f.frequency.exponentialRampToValueAtTime(to, start + dur);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.0001, start);
    g.gain.linearRampToValueAtTime(vol, start + dur * 0.3);
    g.gain.exponentialRampToValueAtTime(0.0001, start + dur);
    src.connect(f).connect(g).connect(this.sfxGain);
    src.start(start);
    src.stop(start + dur + 0.05);
  }

  play(name: Sfx, intensity = 1): void {
    if (!this.ctx || !this.sfxGain || this.volumes.sfx <= 0) return;
    const t = this.ctx.currentTime + 0.01;
    const out = this.sfxGain;
    switch (name) {
      case 'shake':
        this.hiss(t, 0.32, 900, 4200, 0.35);
        for (let i = 0; i < 4; i++) this.tone(midi(84 + (PENTA[i * 2] ?? 0)), t + 0.05 + i * 0.05, 0.25, 'sine', 0.05, out);
        break;
      case 'lock':
        this.tone(midi(81), t, 0.12, 'triangle', 0.18, out);
        this.tone(midi(88), t + 0.03, 0.1, 'sine', 0.08, out);
        break;
      case 'pattern': {
        const n = Math.min(6, 2 + Math.floor(intensity));
        for (let i = 0; i < n; i++) this.tone(midi(72 + (PENTA[i] ?? 0)), t + i * 0.07, 0.4, 'triangle', 0.12, out);
        break;
      }
      case 'jar':
        this.hiss(t, 0.35, 400, 1200, 0.18);
        this.tone(1568, t + 0.12, 0.6, 'sine', 0.16, out);
        this.tone(2093 * 1.003, t + 0.14, 0.5, 'sine', 0.1, out);
        this.tone(3136, t + 0.15, 0.3, 'sine', 0.05, out);
        break;
      case 'seal':
        this.tone(midi(67), t, 0.25, 'triangle', 0.14, out);
        this.tone(midi(74), t + 0.08, 0.3, 'triangle', 0.14, out);
        this.tone(midi(79), t + 0.16, 0.5, 'sine', 0.14, out);
        break;
      case 'clear':
        [60, 64, 67, 72, 76].forEach((m, i) => this.tone(midi(m + 12), t + i * 0.09, 0.7, 'triangle', 0.13, out));
        this.tone(midi(48), t, 1.2, 'sine', 0.12, out, 0.05);
        break;
      case 'lose':
        [67, 63, 60].forEach((m, i) => this.tone(midi(m), t + i * 0.22, 0.7, 'sine', 0.13, out, 0.03));
        break;
      case 'buy':
        this.tone(midi(76), t, 0.2, 'triangle', 0.14, out);
        this.tone(midi(83), t + 0.07, 0.35, 'sine', 0.12, out);
        break;
      case 'click':
        this.tone(midi(91), t, 0.05, 'sine', 0.06, out);
        break;
    }
  }

  startBgm(): void {
    this.wantBgm = true;
    if (!this.ctx || this.bgmTimer !== null) return;
    this.nextBeat = this.ctx.currentTime + 0.1;
    this.bgmTimer = window.setInterval(() => this.schedule(), 100);
  }

  stopBgm(): void {
    this.wantBgm = false;
    if (this.bgmTimer !== null) window.clearInterval(this.bgmTimer);
    this.bgmTimer = null;
  }

  private schedule(): void {
    if (!this.ctx || !this.bgmGain) return;
    const spb = 60 / 76;
    while (this.nextBeat < this.ctx.currentTime + 0.4) {
      const bar = Math.floor(this.beat / 4) % 8;
      const chord = CHORDS[bar % 4] as number[];
      const t = this.nextBeat;
      const out = this.bgmGain;
      if (this.beat % 4 === 0) {
        for (const n of chord) this.tone(midi(n), t, spb * 4.2, 'triangle', 0.05, out, 0.6);
        this.tone(midi((chord[0] as number) - 12), t, spb * 4, 'sine', 0.09, out, 0.1);
      }
      const step = (this.beat * 5 + bar * 3) % 8;
      if (this.beat % 2 === 0 || bar % 2 === 1) {
        this.tone(midi((chord[0] as number) + 12 + (PENTA[step] ?? 0)), t, spb * 1.6, 'sine', 0.06, out);
      }
      this.nextBeat += spb;
      this.beat = (this.beat + 1) % 32;
    }
  }
}
