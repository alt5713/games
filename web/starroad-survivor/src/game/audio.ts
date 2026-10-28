/**
 * 프로시저럴 효과음 (WebAudio 오실레이터만 사용, 음원 파일 없음).
 * 같은 소리가 한 프레임에 몰리면 시끄럽고 비싸므로 종류별 최소 간격을 둔다.
 */
export type Sfx = 'hit' | 'kill' | 'pickup' | 'levelup' | 'hurt' | 'boss' | 'click' | 'coin' | 'boom' | 'zap' | 'win' | 'lose';

interface Tone {
  wave: OscillatorType;
  from: number;
  to: number;
  dur: number;
  vol: number;
  gap: number;
  /** 아르페지오 음 (반음 단위) */
  notes?: number[];
}

const TONES: Record<Sfx, Tone> = {
  hit: { wave: 'square', from: 320, to: 180, dur: 0.04, vol: 0.03, gap: 0.05 },
  kill: { wave: 'triangle', from: 660, to: 990, dur: 0.06, vol: 0.05, gap: 0.04 },
  pickup: { wave: 'sine', from: 1200, to: 1700, dur: 0.05, vol: 0.04, gap: 0.03 },
  levelup: { wave: 'triangle', from: 523, to: 523, dur: 0.09, vol: 0.08, gap: 0.2, notes: [0, 4, 7, 12] },
  hurt: { wave: 'sawtooth', from: 220, to: 90, dur: 0.15, vol: 0.07, gap: 0.2 },
  boss: { wave: 'sawtooth', from: 110, to: 70, dur: 0.6, vol: 0.09, gap: 1 },
  click: { wave: 'sine', from: 880, to: 660, dur: 0.05, vol: 0.05, gap: 0.03 },
  coin: { wave: 'square', from: 988, to: 988, dur: 0.06, vol: 0.04, gap: 0.1, notes: [0, 5] },
  boom: { wave: 'sawtooth', from: 160, to: 40, dur: 0.25, vol: 0.06, gap: 0.12 },
  zap: { wave: 'square', from: 1400, to: 300, dur: 0.07, vol: 0.03, gap: 0.08 },
  win: { wave: 'triangle', from: 523, to: 523, dur: 0.14, vol: 0.09, gap: 1, notes: [0, 4, 7, 12, 16, 19, 24] },
  lose: { wave: 'triangle', from: 392, to: 392, dur: 0.18, vol: 0.08, gap: 1, notes: [0, -3, -7, -12] },
};

export class Audio {
  enabled = true;
  private ctx: AudioContext | null = null;
  private last: Partial<Record<Sfx, number>> = {};

  /** 첫 사용자 입력 이후에 호출 (자동재생 정책) */
  unlock(): void {
    if (this.ctx || typeof window === 'undefined') return;
    const Ctor = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctor) return;
    try {
      this.ctx = new Ctor();
    } catch {
      this.ctx = null;
    }
  }

  /** 탭이 가려졌을 때 소리 장치를 쉬게 한다 (다음 play 에서 자동 재개) */
  suspend(): void {
    if (this.ctx && this.ctx.state === 'running') void this.ctx.suspend();
  }

  play(name: Sfx): void {
    if (!this.enabled || !this.ctx) return;
    const ctx = this.ctx;
    if (ctx.state === 'suspended') void ctx.resume();
    const tone = TONES[name];
    const now = ctx.currentTime;
    if ((this.last[name] ?? -1) + tone.gap > now) return;
    this.last[name] = now;
    const notes = tone.notes ?? [0];
    notes.forEach((semi, i) => {
      const t0 = now + i * tone.dur * 0.9;
      const k = 2 ** (semi / 12);
      const osc = ctx.createOscillator();
      const g = ctx.createGain();
      osc.type = tone.wave;
      osc.frequency.setValueAtTime(tone.from * k, t0);
      osc.frequency.exponentialRampToValueAtTime(Math.max(20, tone.to * k), t0 + tone.dur);
      g.gain.setValueAtTime(tone.vol, t0);
      g.gain.exponentialRampToValueAtTime(0.0001, t0 + tone.dur);
      osc.connect(g).connect(ctx.destination);
      osc.start(t0);
      osc.stop(t0 + tone.dur + 0.02);
    });
  }
}
