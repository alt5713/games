import * as THREE from 'three';

// 하루의 시각 → 하늘/안개/햇빛 키프레임: [시각, 하늘색, 안개 밀도, 햇빛색, 햇빛 세기, 반구광 세기]
const K = [
  [0, 0x121832, 0.024, 0x7f95ff, 0.40, 0.30],
  [4.5, 0x1e2748, 0.026, 0x7f95ff, 0.45, 0.33],
  [6, 0xf0c3a3, 0.040, 0xffc48a, 1.0, 0.70],
  [8, 0xe2eee4, 0.036, 0xffe6bb, 1.5, 0.92],
  [12, 0xa9d8f0, 0.012, 0xfff6dd, 2.4, 1.1],
  [16, 0xbfe2ef, 0.014, 0xfff0d0, 2.0, 1.0],
  [18.5, 0xf2a77f, 0.021, 0xff9a55, 1.5, 0.8],
  [20, 0x6a5a8c, 0.024, 0xb59cff, 0.8, 0.5],
  [22, 0x161c3a, 0.025, 0x7f95ff, 0.45, 0.32],
  [24, 0x121832, 0.024, 0x7f95ff, 0.40, 0.30],
].map(([h, sky, fog, sun, si, hi]) => ({ h, sky: new THREE.Color(sky), fog, sun: new THREE.Color(sun), si, hi }));

const PHASES = [
  [5, '깊은 밤', '🌙'], [7, '새벽', '🌅'], [11, '아침', '🌤️'], [16, '낮', '☀️'], [18.5, '저녁', '🌇'], [20.5, '노을', '🌆'], [24, '밤', '🌙'],
];
const smooth = (t) => t * t * (3 - 2 * t);

export function createTime({ scene, sun, hemi, getCenter }) {
  const skyCol = new THREE.Color(), sunCol = new THREE.Color();
  scene.fog = new THREE.FogExp2(0xffffff, 0.02);
  scene.background = skyCol;

  // 별
  const N = 420, pos = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) {
    const a = Math.random() * Math.PI * 2, e = 0.08 + Math.random() * 1.4;
    pos[i * 3] = Math.cos(a) * Math.cos(e) * 120; pos[i * 3 + 1] = Math.sin(e) * 120; pos[i * 3 + 2] = Math.sin(a) * Math.cos(e) * 120;
  }
  const sg = new THREE.BufferGeometry(); sg.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const stars = new THREE.Points(sg, new THREE.PointsMaterial({ color: 0xffffff, size: 1.8, sizeAttenuation: false, fog: false, transparent: true, opacity: 0, depthWrite: false }));
  stars.frustumCulled = false; scene.add(stars);

  const T = { hour: 6.3, hoursPerSec: 0.04, dark: 0, fogMul: 1, override: null };

  function sample(h) {
    let i = 0; while (i < K.length - 2 && K[i + 1].h <= h) i++;
    const a = K[i], b = K[i + 1], f = smooth((h - a.h) / (b.h - a.h));
    return {
      sky: skyCol.copy(a.sky).lerp(b.sky, f), sunC: sunCol.copy(a.sun).lerp(b.sun, f),
      fog: a.fog + (b.fog - a.fog) * f, si: a.si + (b.si - a.si) * f, hi: a.hi + (b.hi - a.hi) * f,
    };
  }
  T.apply = () => {
    const o = T.override, s = o ? { sky: skyCol.set(o.sky), sunC: sunCol.set(o.sun), fog: o.fog, si: o.si, hi: o.hi } : sample(T.hour), c = getCenter();
    scene.fog.color.copy(s.sky); scene.fog.density = s.fog * T.fogMul;
    sun.color.copy(s.sunC); sun.intensity = s.si; hemi.intensity = s.hi;
    const az = ((T.hour - 6) / 24) * Math.PI * 2;
    sun.position.set(c.x + Math.cos(az) * 60, c.y + Math.abs(Math.sin(az)) * 60 + 10, c.z + 22);
    sun.target.position.copy(c);
    T.dark = THREE.MathUtils.clamp((1.3 - s.si) / 0.9, 0, 1);
    stars.material.opacity = o ? 0 : THREE.MathUtils.clamp((T.dark - 0.45) / 0.45, 0, 1);
    stars.position.copy(c);
  };
  T.update = (dt) => { if (!T.override) T.hour = (T.hour + dt * T.hoursPerSec) % 24; T.apply(); };
  T.setDayMinutes = (m) => { T.hoursPerSec = m > 0 ? 24 / (m * 60) : 0; };
  T.clock = () => { const h = Math.floor(T.hour), m = Math.floor((T.hour - h) * 60 / 10) * 10; return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`; };
  T.phase = () => { const p = PHASES.find(([end]) => T.hour < end) || PHASES[PHASES.length - 1]; return { name: p[1], icon: p[2] }; };
  T.isNight = () => T.dark > 0.6;
  return T;
}
