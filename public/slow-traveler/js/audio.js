// 가벼운 절차적 사운드 (파일 없이 WebAudio로 생성). 첫 입력 후 init() 호출.
let ctx, master, wind, windGain, fireGain, muted = false, vol = 0.8;
const KEY = 'slowTraveler.mute';
try { muted = localStorage.getItem(KEY) === '1'; } catch {}

function noiseBuffer(sec = 2) {
  const b = ctx.createBuffer(1, ctx.sampleRate * sec, ctx.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  return b;
}
export function init() {
  if (ctx) { ctx.resume(); return; }
  const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
  ctx = new AC(); master = ctx.createGain(); master.gain.value = muted ? 0 : vol; master.connect(ctx.destination);
  // 바람(필터 노이즈) + 모닥불 지직거림
  const mk = (freq, q, type) => {
    const src = ctx.createBufferSource(); src.buffer = noiseBuffer(); src.loop = true;
    const f = ctx.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
    const g = ctx.createGain(); g.gain.value = 0; src.connect(f).connect(g).connect(master); src.start(); return { g, f };
  };
  const w = mk(500, 0.6, 'lowpass'); windGain = w.g; wind = w.f; windGain.gain.value = 0.05;
  const fr = mk(2600, 1.2, 'bandpass'); fireGain = fr.g;
  startMusic();
  // 새소리
  setInterval(() => { if (Math.random() < 0.6) chirp(); }, 4200);
  // 느린 패드 화음
  [196, 247, 294].forEach((f, i) => {
    const o = ctx.createOscillator(); o.type = 'sine'; o.frequency.value = f;
    const g = ctx.createGain(); g.gain.value = 0.012; o.connect(g).connect(master); o.start();
    const lfo = ctx.createOscillator(); lfo.frequency.value = 0.07 + i * 0.03;
    const lg = ctx.createGain(); lg.gain.value = 0.008; lfo.connect(lg).connect(g.gain); lfo.start();
  });
}
function tone(freq, dur, type = 'sine', vol = 0.15, delay = 0, slideTo) {
  if (!ctx) return;
  const t = ctx.currentTime + delay, o = ctx.createOscillator(), g = ctx.createGain();
  o.type = type; o.frequency.setValueAtTime(freq, t); if (slideTo) o.frequency.exponentialRampToValueAtTime(slideTo, t + dur);
  g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.02); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g).connect(master); o.start(t); o.stop(t + dur + 0.05);
}
function chirp() { const f = 2200 + Math.random() * 1200; tone(f, 0.12, 'sine', 0.03); tone(f * 1.25, 0.1, 'sine', 0.025, 0.14); if (Math.random() < 0.5) tone(f * 1.1, 0.1, 'sine', 0.025, 0.28); }
export const sfx = {
  pick() { tone(660, 0.18, 'triangle', 0.12); tone(990, 0.25, 'triangle', 0.1, 0.09); },
  blip() { tone(520 + Math.random() * 80, 0.06, 'square', 0.025); },
  save() { [392, 494, 587, 784].forEach((f, i) => tone(f, 0.7, 'sine', 0.1, i * 0.14)); },
  quest() { [523, 659, 784].forEach((f, i) => tone(f, 0.35, 'triangle', 0.1, i * 0.1)); },
  clear() { [523, 659, 784, 1046, 1318].forEach((f, i) => tone(f, 1.1, 'sine', 0.09, i * 0.16)); },
  levelup() { [523, 659, 784, 988, 1175].forEach((f, i) => tone(f, 0.5, 'triangle', 0.1, i * 0.08)); },
  whistle() { tone(1500, 0.25, 'sine', 0.1, 0, 2300); tone(2300, 0.3, 'sine', 0.08, 0.28, 1700); },
  step() { tone(110 + Math.random() * 30, 0.05, 'sine', 0.03); },
};
// 모닥불과의 거리(m)에 따라 지직거림 크기 조절
export function ambient(fireDist) { if (!ctx) return; fireGain.gain.value = Math.max(0, 1 - fireDist / 14) * 0.035 * (0.6 + Math.random() * 0.8); }
export function toggleMute() { muted = !muted; try { localStorage.setItem(KEY, muted ? '1' : '0'); } catch {} if (master) master.gain.value = muted ? 0 : vol; return muted; }
export function setVolume(v) { vol = v; if (master) master.gain.value = muted ? 0 : vol; }
export const isMuted = () => muted;

// ---- 배경음악(절차 생성): 장면별 오음계 멜로디 ----
const MODES = {
  forest: { root: 196, scale: [0, 2, 4, 7, 9], ms: 560, wave: 'sine', vol: 0.045, chord: [0, 7] },
  village: { root: 233, scale: [0, 2, 4, 7, 9], ms: 400, wave: 'triangle', vol: 0.05, chord: [0, 4, 7] },
  cave: { root: 110, scale: [0, 3, 5, 7, 10], ms: 980, wave: 'sine', vol: 0.06, chord: [0, 7] },
  lake: { root: 175, scale: [0, 2, 5, 7, 9], ms: 700, wave: 'sine', vol: 0.045, chord: [0, 5, 9] },
};
let musicTimer = null, musicMode = null, mi = 4, mstep = 0;
function startMusic() {
  clearInterval(musicTimer); const m = MODES[musicMode]; if (!m || !ctx) return;
  musicTimer = setInterval(() => {
    mstep++; const r = Math.random();
    mi = Math.max(0, Math.min(9, mi + (r < 0.4 ? 1 : r < 0.75 ? -1 : r < 0.9 ? 2 : -2)));
    const oct = mi >= 5 ? 2 : 1, deg = m.scale[mi % 5], f = m.root * oct * Math.pow(2, deg / 12);
    if (Math.random() < 0.82) tone(f, m.ms / 1000 * 2.4, m.wave, m.vol);
    if (mstep % 8 === 1) m.chord.forEach((d, i) => tone(m.root * 0.5 * Math.pow(2, d / 12), m.ms / 1000 * 7, 'sine', m.vol * 0.7, i * 0.06));
  }, m.ms);
}
export function setMusic(mode) { musicMode = mode; startMusic(); }
