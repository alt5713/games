/**
 * 프로시저럴 사운드 (Web Audio). 외부 음원 파일 없이 모든 효과음과 배경 비트를 합성한다.
 * 첫 사용자 입력 전에는 AudioContext 를 만들지 않는다 (브라우저 자동재생 정책).
 */

// 색마다 펜타토닉 음을 배정해 사격 소리가 자연스럽게 멜로디가 되도록 한다.
const PENTA = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26];
const BASE_FREQ = 523.25; // C5
const midiRatio = (semi: number) => Math.pow(2, semi / 12);

type Ctx = AudioContext;

export class SoundFx {
  sfxOn = true;
  musicOn = true;
  private ctx: Ctx | null = null;
  private master: GainNode | null = null;
  private musicGain: GainNode | null = null;
  private noiseBuf: AudioBuffer | null = null;
  private lastShot = 0;
  private musicTimer: number | null = null;
  private nextBeatTime = 0;
  private beatIndex = 0;
  readonly bpm = 112;
  /** 비트마다 호출 (컨베이어 조명 연출용) */
  onBeat: ((beat: number) => void) | null = null;

  /** 사용자 제스처 안에서 호출. */
  unlock(): void {
    if (this.ctx) {
      if (this.ctx.state === 'suspended') void this.ctx.resume();
      return;
    }
    const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!AC) return;
    this.ctx = new AC();
    this.master = this.ctx.createGain();
    this.master.gain.value = 0.5;
    this.master.connect(this.ctx.destination);
    this.musicGain = this.ctx.createGain();
    this.musicGain.gain.value = 0.32;
    this.musicGain.connect(this.master);
    const len = this.ctx.sampleRate * 0.5;
    this.noiseBuf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const d = this.noiseBuf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    if (this.musicOn) this.startMusic();
  }

  /** 탭이 숨겨지면 오디오 전체 정지, 돌아오면 재개 */
  setSuspended(hidden: boolean) {
    if (!this.ctx) return;
    if (hidden) void this.ctx.suspend();
    else void this.ctx.resume();
  }

  setSfx(on: boolean) {
    this.sfxOn = on;
  }

  setMusic(on: boolean) {
    this.musicOn = on;
    if (on) this.startMusic();
    else this.stopMusic();
  }

  private tone(freq: number, dur: number, type: OscillatorType, vol: number, when = 0, slideTo?: number, dest?: AudioNode) {
    const ctx = this.ctx;
    if (!ctx || !this.master) return;
    const t0 = ctx.currentTime + when;
    const o = ctx.createOscillator();
    const g = ctx.createGain();
    o.type = type;
    o.frequency.setValueAtTime(freq, t0);
    if (slideTo) o.frequency.exponentialRampToValueAtTime(slideTo, t0 + dur);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(vol, t0 + 0.008);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    o.connect(g).connect(dest ?? this.master);
    o.start(t0);
    o.stop(t0 + dur + 0.02);
  }

  private noise(dur: number, vol: number, when = 0, hp = 4000, dest?: AudioNode) {
    const ctx = this.ctx;
    if (!ctx || !this.noiseBuf || !this.master) return;
    const t0 = ctx.currentTime + when;
    const src = ctx.createBufferSource();
    src.buffer = this.noiseBuf;
    const f = ctx.createBiquadFilter();
    f.type = 'highpass';
    f.frequency.value = hp;
    const g = ctx.createGain();
    g.gain.setValueAtTime(vol, t0);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    src.connect(f).connect(g).connect(dest ?? this.master);
    src.start(t0);
    src.stop(t0 + dur + 0.02);
  }

  tap() {
    if (this.sfxOn) this.tone(880, 0.06, 'triangle', 0.25);
  }

  launch() {
    if (this.sfxOn) this.tone(392, 0.12, 'square', 0.08, 0, 784);
  }

  shot(color: number) {
    if (!this.sfxOn || !this.ctx) return;
    const now = this.ctx.currentTime;
    if (now - this.lastShot < 0.035) return; // 과도한 중첩 방지
    this.lastShot = now;
    const f = BASE_FREQ * midiRatio(PENTA[color % PENTA.length]);
    this.tone(f, 0.09, 'triangle', 0.16);
    this.tone(f * 2, 0.05, 'sine', 0.05);
  }

  depleted() {
    if (!this.sfxOn) return;
    [0, 4, 7].forEach((s, i) => this.tone(BASE_FREQ * midiRatio(s + 12), 0.08, 'sine', 0.12, i * 0.04));
  }

  toSlot() {
    if (this.sfxOn) this.tone(220, 0.12, 'square', 0.07, 0, 165);
  }

  error() {
    if (this.sfxOn) this.tone(140, 0.18, 'sawtooth', 0.09, 0, 110);
  }

  booster() {
    if (!this.sfxOn) return;
    [0, 7, 12, 19].forEach((s, i) => this.tone(BASE_FREQ * midiRatio(s), 0.12, 'triangle', 0.12, i * 0.05));
  }

  win() {
    if (!this.sfxOn) return;
    const seq = [0, 4, 7, 12, 7, 12, 16, 19];
    seq.forEach((s, i) => this.tone(BASE_FREQ * midiRatio(s), 0.22, 'triangle', 0.16, i * 0.09));
    this.noise(0.6, 0.05, 0.7, 6000);
  }

  lose() {
    if (!this.sfxOn) return;
    [7, 4, 0, -5].forEach((s, i) => this.tone(BASE_FREQ * 0.5 * midiRatio(s), 0.25, 'square', 0.07, i * 0.14));
  }

  coin() {
    if (!this.sfxOn) return;
    this.tone(1318, 0.07, 'square', 0.06);
    this.tone(1760, 0.12, 'square', 0.06, 0.06);
  }

  // ---- 배경 비트 (간단한 룩어헤드 스케줄러) ----
  private startMusic() {
    if (!this.ctx || this.musicTimer !== null || !this.musicOn) return;
    this.nextBeatTime = this.ctx.currentTime + 0.1;
    this.musicTimer = window.setInterval(() => this.schedule(), 50);
  }

  private stopMusic() {
    if (this.musicTimer !== null) window.clearInterval(this.musicTimer);
    this.musicTimer = null;
  }

  private schedule() {
    const ctx = this.ctx;
    if (!ctx || !this.musicGain) return;
    const eighth = 60 / this.bpm / 2;
    // 타이머가 밀렸으면 놓친 박자를 한꺼번에 울리지 않고 현재 시각에 다시 맞춘다
    if (this.nextBeatTime < ctx.currentTime) this.nextBeatTime = ctx.currentTime + 0.05;
    while (this.nextBeatTime < ctx.currentTime + 0.15) {
      const i = this.beatIndex;
      const when = this.nextBeatTime - ctx.currentTime;
      const step = i % 16;
      if (step % 4 === 0) {
        this.tone(120, 0.18, 'sine', 0.5, when, 45, this.musicGain); // kick
        const beat = i / 2;
        window.setTimeout(() => this.onBeat?.(beat), Math.max(0, when * 1000));
      }
      if (step === 4 || step === 12) this.noise(0.12, 0.18, when, 1800, this.musicGain); // clap
      this.noise(0.03, step % 2 ? 0.05 : 0.09, when, 7000, this.musicGain); // hat
      const bassLine = [0, 0, 7, 0, 5, 5, 3, 5];
      const bar = Math.floor(i / 16) % 4;
      const root = [0, -3, -7, -5][bar];
      if (step % 2 === 0) this.tone(65.4 * midiRatio(root + bassLine[(step / 2) % 8]), eighth * 0.9, 'triangle', 0.22, when, undefined, this.musicGain);
      if (step === 2 || step === 10) {
        const chord = [12, 16, 19].map((s) => s + root + 12);
        for (const s of chord) this.tone(130.8 * midiRatio(s), eighth * 1.6, 'square', 0.025, when, undefined, this.musicGain);
      }
      this.nextBeatTime += eighth;
      this.beatIndex++;
    }
  }
}

export const sound = new SoundFx();
