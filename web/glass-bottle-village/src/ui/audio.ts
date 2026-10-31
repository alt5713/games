/** WebAudio로 즉석에서 만드는 부드러운 효과음(파일 없음, 외부 요청 없음) */
let ctx: AudioContext | null = null;

function ac(): AudioContext | null {
  if (ctx) return ctx;
  const C = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
  if (!C) return null;
  try { ctx = new C(); } catch { return null; }
  return ctx;
}

function tone(freq: number, at: number, dur: number, type: OscillatorType = 'sine', gain = 0.12, glide = 0) {
  const a = ac();
  if (!a) return;
  const t0 = a.currentTime + at;
  const o = a.createOscillator();
  const g = a.createGain();
  o.type = type;
  o.frequency.setValueAtTime(freq, t0);
  if (glide) o.frequency.exponentialRampToValueAtTime(Math.max(40, freq + glide), t0 + dur);
  g.gain.setValueAtTime(0.0001, t0);
  g.gain.exponentialRampToValueAtTime(gain, t0 + 0.015);
  g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
  o.connect(g).connect(a.destination);
  o.start(t0);
  o.stop(t0 + dur + 0.05);
}

function noise(at: number, dur: number, gain = 0.05, hp = 1200) {
  const a = ac();
  if (!a) return;
  const len = Math.floor(a.sampleRate * dur);
  const buf = a.createBuffer(1, len, a.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
  const src = a.createBufferSource();
  src.buffer = buf;
  const f = a.createBiquadFilter();
  f.type = 'highpass';
  f.frequency.value = hp;
  const g = a.createGain();
  g.gain.value = gain;
  src.connect(f).connect(g).connect(a.destination);
  src.start(a.currentTime + at);
}

// 펜타토닉 음계(C D E G A)만 써서 어떤 소리도 서로 어울리게
const P = [523.25, 587.33, 659.25, 783.99, 880, 1046.5, 1174.66, 1318.5];

export const SFX: Record<string, () => void> = {
  rub: () => noise(0, 0.08, 0.025, 2500),
  wipe: () => { noise(0, 0.35, 0.03, 3000); tone(P[2], 0.1, 0.4, 'sine', 0.06, 300); },
  plant: () => { tone(220, 0, 0.12, 'triangle', 0.12, -80); tone(P[0], 0.05, 0.15, 'sine', 0.06); },
  water: () => { tone(900, 0, 0.12, 'sine', 0.08, -500); tone(1200, 0.1, 0.1, 'sine', 0.05, -700); },
  harvest: () => { tone(P[2], 0, 0.18, 'triangle', 0.1); tone(P[4], 0.08, 0.3, 'triangle', 0.1); },
  craft: () => { tone(330, 0, 0.08, 'square', 0.04); tone(392, 0.09, 0.08, 'square', 0.04); tone(P[3], 0.18, 0.25, 'triangle', 0.08); },
  place: () => tone(180, 0, 0.14, 'triangle', 0.14, -60),
  rotate: () => tone(P[5], 0, 0.06, 'square', 0.03),
  chime: () => [0, 2, 4].forEach((n, i) => tone(P[n], i * 0.09, 0.4, 'sine', 0.08)),
  movein: () => [0, 2, 3, 4, 5].forEach((n, i) => tone(P[n], i * 0.1, 0.5, 'triangle', 0.08)),
  hint: () => { tone(P[3], 0, 0.2, 'sine', 0.07); tone(P[2], 0.15, 0.3, 'sine', 0.07); },
  give: () => { tone(P[1], 0, 0.15, 'triangle', 0.08); tone(P[3], 0.1, 0.25, 'triangle', 0.08); },
  chat: () => { tone(P[4], 0, 0.07, 'sine', 0.06, 120); tone(P[3], 0.08, 0.08, 'sine', 0.05, 80); },
  unlock: () => [0, 1, 2, 3, 4, 5, 6, 7].forEach((n, i) => tone(P[n], i * 0.06, 0.3, 'sine', 0.05)),
  lid: () => { tone(196, 0, 0.3, 'triangle', 0.1, -40); tone(P[0], 0.2, 0.5, 'sine', 0.05); },
  shutter: () => { noise(0, 0.06, 0.12, 1800); noise(0.08, 0.05, 0.08, 2400); },
  knock: () => { tone(150, 0, 0.08, 'triangle', 0.16, -40); tone(150, 0.16, 0.08, 'triangle', 0.16, -40); [2, 4].forEach((n, i) => tone(P[n], 0.36 + i * 0.1, 0.35, 'sine', 0.07)); },
  grow: () => { tone(P[1], 0, 0.12, 'sine', 0.05, 200); tone(P[4], 0.07, 0.18, 'sine', 0.04); },
  sparkle: () => [5, 7, 6].forEach((n, i) => tone(P[n], i * 0.07, 0.25, 'sine', 0.035)),
  pop: () => tone(P[3], 0, 0.1, 'triangle', 0.08, 400),
  coin: () => { tone(P[4], 0, 0.1, 'triangle', 0.07); tone(P[6], 0.08, 0.2, 'triangle', 0.07); },
};

export function playSfx(name: string, enabled: boolean) {
  if (!enabled) return;
  const a = ac();
  if (!a) return;
  if (a.state === 'suspended') a.resume().catch(() => {});
  SFX[name]?.();
}
