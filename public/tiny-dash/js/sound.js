/**
 * Web Audio API를 활용한 효과음 신디사이저
 */
class SoundController {
  constructor() {
    this.ctx = null;
    this.isMuted = false;
  }

  init() {
    if (!this.ctx) {
      const AudioContext = window.AudioContext || window.webkitAudioContext;
      if (AudioContext) {
        this.ctx = new AudioContext();
      }
    }
    if (this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume();
    }
  }

  // 오실레이터 한 음: f0 → f1 으로 미끄러지고 dur 동안 사라짐 (오디오 파일 없음)
  tone(type, f0, f1, dur, vol, delay = 0) {
    const ctx = this.ctx, t = ctx.currentTime + delay;
    const osc = ctx.createOscillator(), gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(f0, t);
    if (f1 !== f0) osc.frequency.exponentialRampToValueAtTime(f1, t + dur * 0.9);
    gain.gain.setValueAtTime(0.0001, ctx.currentTime);
    gain.gain.setValueAtTime(vol, t);
    gain.gain.exponentialRampToValueAtTime(0.001, t + dur);
    osc.connect(gain); gain.connect(ctx.destination);
    osc.start(t); osc.stop(t + dur + 0.02);
  }

  ready() {
    this.init();
    return !!this.ctx && !this.isMuted;
  }

  // 통통 튀는 점프 소리 (뒤로 갈 땐 살짝 낮게)
  playJump(pitch = 1) {
    if (this.ready()) this.tone('sine', 260 * pitch, 620 * pitch, 0.13, 0.18);
  }

  // 나무에 막힘: 짧고 낮은 '툭'
  playBump() {
    if (this.ready()) this.tone('triangle', 150, 70, 0.1, 0.2);
  }

  // 콰직/충돌 소리 (차량/기차 충돌)
  playCrash() {
    this.init();
    if (!this.ctx || this.isMuted) return;
    const now = this.ctx.currentTime;
    const bufferSize = this.ctx.sampleRate * 0.25;
    const buffer = this.ctx.createBuffer(1, bufferSize, this.ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < bufferSize; i++) {
      data[i] = (Math.random() * 2 - 1) * Math.exp(-i / (bufferSize * 0.25));
    }

    const noise = this.ctx.createBufferSource();
    noise.buffer = buffer;

    const filter = this.ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(900, now);
    filter.frequency.linearRampToValueAtTime(100, now + 0.25);

    const gain = this.ctx.createGain();
    gain.gain.setValueAtTime(0.5, now);
    gain.gain.linearRampToValueAtTime(0.01, now + 0.25);

    noise.connect(filter);
    filter.connect(gain);
    gain.connect(this.ctx.destination);

    noise.start(now);
  }

  // 물에 풍덩 빠지는 소리
  playSplash() {
    if (this.ready()) this.tone('sine', 500, 120, 0.35, 0.35);
  }

  // 철길 경고음 (삐- 삐-)
  playTrainWarning() {
    if (this.ready()) this.tone('square', 880, 880, 0.1, 0.08);
  }

  // 기차 경적음 (뿌우우웅~)
  playTrainHorn() {
    if (this.ready()) [440, 554].forEach(f => this.tone('sawtooth', f, f, 0.5, 0.12));
  }

  // 스테이지 클리어 팡파레
  playStageClear() {
    if (this.ready()) [523, 659, 784, 1047].forEach((f, i) => this.tone('square', f, f, 0.25, 0.12, i * 0.09));
  }

  // 최고 기록 / 목표 달성 알림음
  playChime(kind = 'best') {
    if (!this.ready()) return;
    const notes = kind === 'goal' ? [659, 784, 988, 1319] : [784, 988, 1175];
    notes.forEach((f, i) => this.tone('triangle', f, f, 0.3, 0.18, i * 0.11));
  }

  // 허리케인 바람 소리 (필터링된 노이즈 + 저음 럼블)
  playHurricane() {
    this.init();
    if (!this.ctx || this.isMuted) return;
    const ctx = this.ctx, now = ctx.currentTime, dur = 2.6;
    const buf = ctx.createBuffer(1, Math.floor(ctx.sampleRate * dur), ctx.sampleRate);
    const data = buf.getChannelData(0);
    let last = 0;
    for (let i = 0; i < data.length; i++) { last = (last + 0.04 * (Math.random() * 2 - 1)) / 1.04; data[i] = last * 3.2; }
    const noise = ctx.createBufferSource(); noise.buffer = buf;
    const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.Q.value = 1.4;
    bp.frequency.setValueAtTime(250, now);
    bp.frequency.exponentialRampToValueAtTime(1400, now + 1.2);
    bp.frequency.exponentialRampToValueAtTime(300, now + dur);
    const ng = ctx.createGain();
    ng.gain.setValueAtTime(0.001, now);
    ng.gain.exponentialRampToValueAtTime(0.5, now + 0.8);
    ng.gain.exponentialRampToValueAtTime(0.001, now + dur);
    noise.connect(bp); bp.connect(ng); ng.connect(ctx.destination);
    const osc = ctx.createOscillator(); osc.type = 'triangle';
    osc.frequency.setValueAtTime(45, now);
    osc.frequency.linearRampToValueAtTime(70, now + 1.2);
    osc.frequency.linearRampToValueAtTime(35, now + dur);
    const og = ctx.createGain();
    og.gain.setValueAtTime(0.001, now);
    og.gain.exponentialRampToValueAtTime(0.25, now + 0.6);
    og.gain.exponentialRampToValueAtTime(0.001, now + dur);
    osc.connect(og); og.connect(ctx.destination);
    noise.start(now); noise.stop(now + dur);
    osc.start(now); osc.stop(now + dur);
  }
}

const sound = new SoundController();
