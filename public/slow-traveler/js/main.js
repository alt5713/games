import * as THREE from 'three';
import { STAGE1, makeRng } from './stage1.js';

const A = '../assets/';
const $ = (id) => document.getElementById(id);
const SAVE_KEY = 'slowTraveler.v1';

// ---------- 렌더러 / 씬 ----------
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.prepend(renderer.domElement);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(55, innerWidth / innerHeight, 0.1, 200);
const sun = new THREE.DirectionalLight(0xfff1d6, 2.2);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -30, right: 30, top: 30, bottom: -30, near: 1, far: 120 });
const hemi = new THREE.HemisphereLight(0xdff3ff, 0x6a8a55, 1.0);
scene.add(sun, sun.target, hemi);

// 시간대: 0 새벽 / 1 한낮 / 2 노을 / 3 밤
const SKY = [
  { sky: 0xe6efe4, fog: 0.035, sun: 0xffe3b8, si: 1.4, hi: 0.9, sunPos: [-30, 25, 20] },
  { sky: 0xa9d8f0, fog: 0.012, sun: 0xfff6dd, si: 2.4, hi: 1.1, sunPos: [10, 60, 20] },
  { sky: 0xf2b48a, fog: 0.02, sun: 0xffa760, si: 1.7, hi: 0.8, sunPos: [40, 18, -10] },
  { sky: 0x1d2547, fog: 0.025, sun: 0x8aa0ff, si: 0.5, hi: 0.35, sunPos: [-20, 40, -30] },
];
const skyCur = { c: new THREE.Color(SKY[0].sky), fog: SKY[0].fog, si: SKY[0].si, hi: SKY[0].hi, sc: new THREE.Color(SKY[0].sun), p: new THREE.Vector3(...SKY[0].sunPos) };
let timeIdx = 0;
scene.fog = new THREE.FogExp2(skyCur.c, skyCur.fog);
scene.background = skyCur.c;

function updateSky(dt, snap) {
  const t = SKY[timeIdx], k = snap ? 1 : 1 - Math.pow(0.05, dt);
  skyCur.c.lerp(new THREE.Color(t.sky), k);
  skyCur.sc.lerp(new THREE.Color(t.sun), k);
  skyCur.fog += (t.fog - skyCur.fog) * k;
  skyCur.si += (t.si - skyCur.si) * k;
  skyCur.hi += (t.hi - skyCur.hi) * k;
  skyCur.p.lerp(new THREE.Vector3(...t.sunPos), k);
  scene.fog.color.copy(skyCur.c);
  scene.fog.density = skyCur.fog * (state.stageClear ? 0.5 : 1);
  scene.background = skyCur.c;
  sun.color.copy(skyCur.sc);
  sun.intensity = skyCur.si;
  hemi.intensity = skyCur.hi;
  sun.position.copy(player.position).add(skyCur.p);
  sun.target.position.copy(player.position);
}

// ---------- 에셋 ----------
const cache = {};
async function loadAsset(id, opts) {
  const mod = await import(A + id + '.mjs');
  return mod.createAsset(opts);
}
function fit(obj, height) {
  const box = new THREE.Box3().setFromObject(obj);
  const h = box.max.y - box.min.y || 1;
  obj.scale.multiplyScalar(height / h);
  obj.updateMatrixWorld(true);
  const b2 = new THREE.Box3().setFromObject(obj);
  obj.position.y -= b2.min.y;
  const g = new THREE.Group();
  g.add(obj);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  return g;
}

// ---------- 상태 ----------
const state = {
  mush: 0, flowers: 0, picked: [], questStep: 0, // 0 미수락 1 수락 2 완료
  emberTaken: false, stageClear: false, time: 0, savedAt: null,
  pos: { x: STAGE1.start.x, z: STAGE1.start.z },
};
function loadSave() { try { return JSON.parse(localStorage.getItem(SAVE_KEY)); } catch { return null; } }
function writeSave() {
  state.pos = { x: STAGE1.campfire.x + 2.4, z: STAGE1.campfire.z + 2.4 };
  state.savedAt = new Date().toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' });
  try { localStorage.setItem(SAVE_KEY, JSON.stringify({ ...state, time: timeIdx })); } catch {}
  refreshHud();
}

// ---------- 월드 구성 ----------
const player = new THREE.Group();
const momo = new THREE.Group();
const interactables = []; // {pos, r, label, act(), obj, kind}
const blockers = [];      // {x,z,r}
let ember, emberLight, rabbit, campfireLight, fireflies;

function buildGround() {
  const geo = new THREE.PlaneGeometry(120, 120, 80, 80);
  geo.rotateX(-Math.PI / 2);
  const col = [], p = geo.attributes.position, rng = makeRng(7);
  const base = new THREE.Color(0x86b36a), alt = new THREE.Color(0x9cc77a), path = new THREE.Color(0xd9c79a);
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), z = p.getZ(i);
    const c = base.clone().lerp(alt, (Math.sin(x * 0.2) * Math.cos(z * 0.17) + 1) / 2 * 0.7 + rng() * 0.15);
    const d = pathDist(x, z);
    if (d < 2.6) c.lerp(path, THREE.MathUtils.smoothstep(2.6 - d, 0, 1.4));
    col.push(c.r, c.g, c.b);
  }
  geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const m = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true }));
  m.receiveShadow = true;
  scene.add(m);

  // 시냇물
  const w = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width), new THREE.MeshLambertMaterial({ color: 0x7ec8e3, transparent: true, opacity: 0.85 }));
  w.rotation.x = -Math.PI / 2; w.position.set(0, 0.04, STAGE1.stream.z);
  scene.add(w);
  const bank = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width + 1.2), new THREE.MeshLambertMaterial({ color: 0xc8b88a }));
  bank.rotation.x = -Math.PI / 2; bank.position.set(0, 0.02, STAGE1.stream.z);
  scene.add(bank);
}
function pathDist(x, z) {
  let best = 1e9;
  const pts = STAGE1.path;
  for (let i = 0; i < pts.length - 1; i++) {
    const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
    const dx = bx - ax, dz = bz - az, t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)));
    best = Math.min(best, Math.hypot(x - (ax + dx * t), z - (az + dz * t)));
  }
  return best;
}

function buildPlayer() {
  const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.32, 0.7, 4, 10), new THREE.MeshLambertMaterial({ color: 0x5aa469 }));
  body.position.y = 0.75;
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.28, 14, 12), new THREE.MeshLambertMaterial({ color: 0xffd9b5 }));
  head.position.y = 1.4;
  const hat = new THREE.Mesh(new THREE.ConeGeometry(0.38, 0.4, 12), new THREE.MeshLambertMaterial({ color: 0xe9b949 }));
  hat.position.y = 1.78;
  const brim = new THREE.Mesh(new THREE.CylinderGeometry(0.46, 0.46, 0.05, 16), new THREE.MeshLambertMaterial({ color: 0xe9b949 }));
  brim.position.y = 1.6;
  const pack = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.55, 0.28), new THREE.MeshLambertMaterial({ color: 0xb4793c }));
  pack.position.set(0, 0.85, -0.34);
  player.add(body, head, hat, brim, pack);
  player.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  player.position.set(state.pos.x, 0, state.pos.z);
  scene.add(player);

  // 모모: 구름 곰
  const white = new THREE.MeshLambertMaterial({ color: 0xfdfcff });
  const mk = (r, x, y, z) => { const s = new THREE.Mesh(new THREE.SphereGeometry(r, 12, 10), white); s.position.set(x, y, z); s.castShadow = true; return s; };
  momo.add(mk(0.32, 0, 0.4, 0), mk(0.24, 0.12, 0.62, 0.18), mk(0.22, -0.16, 0.55, -0.1), mk(0.2, 0, 0.82, 0.2));
  [-0.12, 0.12].forEach((x) => momo.add(mk(0.08, x, 1.0, 0.2)));
  const eye = new THREE.MeshBasicMaterial({ color: 0x3b3a2e });
  [-0.07, 0.07].forEach((x) => { const e = new THREE.Mesh(new THREE.SphereGeometry(0.03, 8, 8), eye); e.position.set(x, 0.84, 0.38); momo.add(e); });
  momo.position.set(state.pos.x + 1, 0, state.pos.z + 1);
  scene.add(momo);
}

function addBlocker(x, z, r) { blockers.push({ x, z, r }); }
function place(obj, x, z, ry = 0) { obj.position.x = x; obj.position.z = z; obj.rotation.y = ry; scene.add(obj); return obj; }

async function buildWorld(onProgress) {
  buildGround();
  const rng = makeRng(42);
  const ids = {
    fir: 'tall-pine-tree-ab4108', ginkgo: 'birch-tree-181b33', mush: 'mushroom-679e55', glow: 'glowing-bonnet-mushroom-13f518',
    wild: 'wildflower-68d3a1', daisy: 'common-daisy-6b2004', rabbit: 'forest-rabbit-ea2da0', bridge: 'log-plank-bridge-a5f74f',
    camp: 'stone-ring-campfire-8a0c6f', lantern: 'camping-lantern-21d14b',
  };
  const heights = { fir: 9, ginkgo: 7, mush: 0.35, glow: 0.7, wild: 0.6, daisy: 0.45, rabbit: 0.7, bridge: 1.2, camp: 0.7, lantern: 0.6 };
  let n = 0;
  for (const k of Object.keys(ids)) {
    try {
      const raw = await loadAsset(ids[k]);
      cache[k] = fit(raw, heights[k]);
    } catch (e) { console.warn('asset fail', k, e); cache[k] = new THREE.Group(); }
    onProgress(++n / Object.keys(ids).length);
  }
  const clone = (k) => cache[k].clone(true);

  // 다리: 시냇물 위, 폭을 맞춰 스케일
  const bridge = clone('bridge');
  const bb = new THREE.Box3().setFromObject(bridge);
  const bw = bb.max.x - bb.min.x, bd = bb.max.z - bb.min.z;
  // 긴 축이 시내를 가로지르도록 (z 방향으로 건넘)
  if (bw > bd) bridge.rotation.y = Math.PI / 2;
  const longest = Math.max(bw, bd);
  bridge.scale.multiplyScalar((STAGE1.stream.width + 2.2) / longest);
  place(bridge, STAGE1.bridge.x, STAGE1.stream.z, bridge.rotation.y);

  // 모닥불
  const camp = place(clone('camp'), STAGE1.campfire.x, STAGE1.campfire.z);
  camp.scale.multiplyScalar(2);
  campfireLight = new THREE.PointLight(0xffa24a, 6, 14, 1.6);
  campfireLight.position.set(STAGE1.campfire.x, 1.3, STAGE1.campfire.z);
  scene.add(campfireLight);
  addBlocker(STAGE1.campfire.x, STAGE1.campfire.z, 1.0);
  interactables.push({ kind: 'camp', x: STAGE1.campfire.x, z: STAGE1.campfire.z, r: 3.2, label: '모닥불에서 쉬기 (저장)', act: sitCamp });

  // 나무 (고정 배치: 시드 고정)
  for (const t of STAGE1.trees) {
    const o = place(clone(t.k), t.x, t.z, t.ry);
    o.scale.multiplyScalar(t.s);
    addBlocker(t.x, t.z, 0.7 * t.s);
  }
  // 풀꽃 (수집: 도감)
  STAGE1.flowers.forEach((f, i) => {
    const o = place(clone(f.k), f.x, f.z, rng() * 6.28);
    o.scale.multiplyScalar(2.6);
    if (state.picked.includes('f' + i)) { o.visible = false; }
    interactables.push({ kind: 'flower', id: 'f' + i, x: f.x, z: f.z, r: 1.6, obj: o, label: '꽃 줍기', act: () => pickFlower(i, o) });
  });
  // 빛나는 버섯 (퀘스트)
  STAGE1.mushrooms.forEach((m, i) => {
    const o = place(clone('glow'), m.x, m.z, rng() * 6.28);
    o.scale.multiplyScalar(2.2);
    const l = new THREE.PointLight(0x9bffd8, 1.2, 4);
    l.position.set(m.x, 0.6, m.z); scene.add(l); o.userData.light = l;
    if (state.picked.includes('m' + i)) { o.visible = false; l.visible = false; }
    interactables.push({ kind: 'mush', id: 'm' + i, x: m.x, z: m.z, r: 1.7, obj: o, label: '빛나는 버섯 줍기', act: () => pickMush(i, o) });
  });
  // 장식 버섯
  STAGE1.shrooms.forEach((m) => place(clone('mush'), m.x, m.z, m.ry).scale.multiplyScalar(2.4));

  // 토끼 친구
  rabbit = place(clone('rabbit'), STAGE1.rabbit.x, STAGE1.rabbit.z, 0.6);
  rabbit.scale.multiplyScalar(1.5);
  addBlocker(STAGE1.rabbit.x, STAGE1.rabbit.z, 0.6);
  interactables.push({ kind: 'rabbit', x: STAGE1.rabbit.x, z: STAGE1.rabbit.z, r: 2.6, label: '토끼에게 말 걸기', act: talkRabbit });

  // 반딧불 불씨 (목표)
  const g = new THREE.Group();
  ember = new THREE.Mesh(new THREE.IcosahedronGeometry(0.28, 1), new THREE.MeshBasicMaterial({ color: 0xfff0a0 }));
  ember.position.y = 1.4; g.add(ember);
  const lan = clone('lantern'); lan.scale.multiplyScalar(2); g.add(lan);
  place(g, STAGE1.ember.x, STAGE1.ember.z);
  emberLight = new THREE.PointLight(0xffe08a, 0, 14);
  emberLight.position.set(STAGE1.ember.x, 1.5, STAGE1.ember.z); scene.add(emberLight);
  interactables.push({ kind: 'ember', x: STAGE1.ember.x, z: STAGE1.ember.z, r: 2.6, label: '반딧불 불씨 받기', act: takeEmber });
  if (state.emberTaken) ember.visible = false;

  // 반딧불이
  const N = 90, pos = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) { pos[i * 3] = (rng() - 0.5) * 70; pos[i * 3 + 1] = 0.5 + rng() * 3; pos[i * 3 + 2] = (rng() - 0.5) * 80; }
  const fg = new THREE.BufferGeometry(); fg.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  fireflies = new THREE.Points(fg, new THREE.PointsMaterial({ color: 0xfff3a0, size: 0.25, transparent: true, opacity: 0.9, depthWrite: false }));
  scene.add(fireflies);

  // 경계 숲 벽 블로커
  STAGE1.bounds.forEach((b) => addBlocker(b.x, b.z, b.r));
}

// ---------- 게임 로직 ----------
let dlgOpen = false, dlgLines = [], dlgIdx = 0, dlgDone = null;
function say(who, lines, done) {
  dlgLines = lines; dlgIdx = 0; dlgDone = done; dlgOpen = true; showLine(who);
  dlgLines.who = who;
}
function showLine(who) {
  const d = $('dlg'); d.style.display = 'block';
  d.innerHTML = `<b>${dlgLines.who || who}</b>${dlgLines[dlgIdx]}<small>${dlgIdx < dlgLines.length - 1 ? '▶ E / 탭' : '확인 E / 탭'}</small>`;
}
function advance() {
  if (!dlgOpen) return false;
  dlgIdx++;
  if (dlgIdx >= dlgLines.length) { dlgOpen = false; $('dlg').style.display = 'none'; const f = dlgDone; dlgDone = null; f && f(); }
  else showLine();
  return true;
}
let toastT;
function toast(t) { const e = $('toast'); e.textContent = t; e.classList.add('on'); clearTimeout(toastT); toastT = setTimeout(() => e.classList.remove('on'), 2200); }

function refreshHud() {
  $('p-mush').textContent = `🍄 ${state.mush}/3`;
  $('p-flower').textContent = `🌼 ${state.flowers}/${STAGE1.flowers.length}`;
  $('p-save').textContent = state.savedAt ? `💾 ${state.savedAt}` : '💾 저장 없음';
  const q = $('quest');
  const text = !state.questStep ? '🐰 시냇물 건너편의 토끼를 찾아가 보자.'
    : state.questStep === 1 ? `🐰 빛나는 버섯 모으기 (${state.mush}/3)` + (state.mush >= 3 ? ' → 토끼에게 가져가자' : '')
    : !state.emberTaken ? '🔥 숲 끝의 등불에서 반딧불 불씨를 받아오자.'
    : '✨ 1장 완료! 모닥불에서 쉬어가도 좋아요.';
  q.textContent = text;
}

function sitCamp() {
  timeIdx = (timeIdx + 1) % 4;
  writeSave();
  const names = ['새벽', '한낮', '노을', '밤'];
  say('모닥불', ['따뜻한 차를 한 잔 마시며 잠시 쉬었다…', `하늘이 ${names[timeIdx]}빛으로 바뀌었다.`, '💾 여행 기록이 지도책에 저장되었어요.']);
}
function pickFlower(i, o) {
  o.visible = false; state.picked.push('f' + i); state.flowers++; toast('🌼 꽃을 주웠어요'); refreshHud();
}
function pickMush(i, o) {
  if (state.questStep < 1) { toast('아직 어디에 쓰는지 몰라…'); return; }
  if (state.picked.includes('m' + i)) return;
  o.visible = false; if (o.userData.light) o.userData.light.visible = false;
  state.picked.push('m' + i); state.mush++; toast(`🍄 빛나는 버섯 ${state.mush}/3`); refreshHud();
}
function talkRabbit() {
  if (state.questStep === 0) {
    say('토끼', ['어, 여행자? 이 숲에 사람이 오다니 오랜만이야.', '요즘 숲이 조용해서 밤마다 마음이 쓸쓸했거든.', '빛나는 버섯 세 송이만 가져다줄래? 수프를 끓여 먹으면 힘이 날 것 같아.'], () => { state.questStep = 1; refreshHud(); toast('퀘스트: 빛나는 버섯 모으기'); });
  } else if (state.questStep === 1) {
    if (state.mush >= 3) {
      say('토끼', ['와, 이렇게 예쁘게 빛나는 버섯이라니!', '고마워. 이건 답례야. 숲 끝 등불에 가면 반딧불 불씨가 널 기다리고 있을 거야.'], () => { state.questStep = 2; refreshHud(); toast('등불이 켜졌어요!'); });
    } else say('토끼', [`버섯은 ${state.mush}/3송이구나. 천천히 해도 돼.`, '빛나는 버섯은 숲 곳곳, 나무 그늘 아래에 있어.']);
  } else say('토끼', ['불씨는 잘 받았어? 또 놀러와.']);
}
function takeEmber() {
  if (state.questStep < 2) { toast('등불이 아직 잠들어 있어요…'); return; }
  if (state.emberTaken) return;
  state.emberTaken = true; state.stageClear = true; ember.visible = false;
  say('반딧불 불씨', ['포옥… 따뜻한 불씨가 손바닥 위에 내려앉았다.', '📖 지도책의 첫 장이 채워졌어요.', '— 1장 · 아침 안개 숲 클리어 —', '(다음 장 "초록 언덕 마을"은 준비 중이에요. 모닥불에서 저장하고 숲을 더 거닐어 봐요.)'], refreshHud);
}

// ---------- 입력 ----------
const keys = {};
addEventListener('keydown', (e) => {
  keys[e.code] = true;
  if (e.code === 'KeyE' || e.code === 'Space' || e.code === 'Enter') { e.preventDefault(); doAct(); }
});
addEventListener('keyup', (e) => { keys[e.code] = false; });
let camYaw = 0, camPitch = 0.42, dragging = false, lx = 0, ly = 0;
renderer.domElement.addEventListener('pointerdown', (e) => { dragging = true; lx = e.clientX; ly = e.clientY; });
addEventListener('pointerup', () => { dragging = false; });
addEventListener('pointermove', (e) => {
  if (!dragging) return;
  camYaw -= (e.clientX - lx) * 0.006; camPitch = THREE.MathUtils.clamp(camPitch + (e.clientY - ly) * 0.004, 0.12, 1.0);
  lx = e.clientX; ly = e.clientY;
});
$('dlg').addEventListener('pointerdown', (e) => { e.stopPropagation(); advance(); });
const stick = $('stick'), knob = $('knob'); const joy = { x: 0, y: 0 }; let joyId = null;
stick.addEventListener('pointerdown', (e) => { joyId = e.pointerId; stick.setPointerCapture(e.pointerId); moveJoy(e); e.stopPropagation(); });
stick.addEventListener('pointermove', (e) => { if (e.pointerId === joyId) moveJoy(e); });
const endJoy = (e) => { if (e.pointerId === joyId) { joyId = null; joy.x = joy.y = 0; knob.style.transform = ''; } };
stick.addEventListener('pointerup', endJoy); stick.addEventListener('pointercancel', endJoy);
function moveJoy(e) {
  const r = stick.getBoundingClientRect(); let dx = e.clientX - (r.left + r.width / 2), dy = e.clientY - (r.top + r.height / 2);
  const m = Math.hypot(dx, dy), max = 42; if (m > max) { dx = dx / m * max; dy = dy / m * max; }
  joy.x = dx / max; joy.y = dy / max; knob.style.transform = `translate(${dx}px,${dy}px)`;
}
$('act').addEventListener('pointerdown', (e) => { e.stopPropagation(); doAct(); });

let nearest = null;
function doAct() {
  if (!started) return;
  if (advance()) return;
  if (nearest) nearest.act();
}

// ---------- 메인 루프 ----------
let started = false;
const clock = new THREE.Clock();
const vel = new THREE.Vector3();
function collide(x, z) {
  // 시냇물: 다리 위에서만 통과
  const sz = STAGE1.stream.z, hw = STAGE1.stream.width / 2 + 0.2;
  if (Math.abs(z - sz) < hw && Math.abs(x - STAGE1.bridge.x) > 1.3) return false;
  for (const b of blockers) { if (Math.hypot(x - b.x, z - b.z) < b.r + 0.35) return false; }
  return true;
}
function step(dt) {
  const t = clock.elapsedTime;
  let ix = (keys.KeyD || keys.ArrowRight ? 1 : 0) - (keys.KeyA || keys.ArrowLeft ? 1 : 0) + joy.x;
  let iz = (keys.KeyS || keys.ArrowDown ? 1 : 0) - (keys.KeyW || keys.ArrowUp ? 1 : 0) + joy.y;
  if (dlgOpen) ix = iz = 0;
  const m = Math.hypot(ix, iz);
  if (m > 0.05) {
    ix /= Math.max(m, 1); iz /= Math.max(m, 1);
    const sp = 5.2, c = Math.cos(camYaw), s = Math.sin(camYaw);
    const wx = ix * c + iz * s, wz = -ix * s + iz * c;
    const nx = player.position.x + wx * sp * dt, nz = player.position.z + wz * sp * dt;
    if (collide(nx, player.position.z)) player.position.x = nx;
    if (collide(player.position.x, nz)) player.position.z = nz;
    const ty = Math.atan2(wx, wz);
    let d = ty - player.rotation.y; d = Math.atan2(Math.sin(d), Math.cos(d));
    player.rotation.y += d * Math.min(1, dt * 12);
    player.position.y = Math.abs(Math.sin(t * 10)) * 0.06;
  } else player.position.y = 0;
  const lim = STAGE1.half; player.position.x = THREE.MathUtils.clamp(player.position.x, -lim, lim); player.position.z = THREE.MathUtils.clamp(player.position.z, -lim, lim);

  // 모모 따라오기
  const tx = player.position.x - Math.sin(player.rotation.y) * 1.5 + Math.cos(player.rotation.y) * 1.1;
  const tz = player.position.z - Math.cos(player.rotation.y) * 1.5 - Math.sin(player.rotation.y) * 1.1;
  momo.position.x += (tx - momo.position.x) * Math.min(1, dt * 3); momo.position.z += (tz - momo.position.z) * Math.min(1, dt * 3);
  momo.position.y = 0.25 + Math.sin(t * 2.2) * 0.12;
  momo.rotation.y = Math.atan2(player.position.x - momo.position.x, player.position.z - momo.position.z);

  // 상호작용 탐색
  nearest = null; let best = 1e9;
  for (const it of interactables) {
    if (it.obj && !it.obj.visible) continue;
    if (it.kind === 'ember' && state.emberTaken) continue;
    const d = Math.hypot(player.position.x - it.x, player.position.z - it.z);
    if (d < it.r && d < best) { best = d; nearest = it; }
  }
  const hint = $('hint');
  if (nearest && !dlgOpen) { hint.textContent = (matchMedia('(pointer:coarse)').matches ? '버튼: ' : 'E: ') + nearest.label; hint.classList.add('on'); } else hint.classList.remove('on');

  // 연출
  campfireLight.intensity = 5 + Math.sin(t * 13) * 0.7 + Math.sin(t * 7.3) * 0.5;
  ember.rotation.y = t; ember.position.y = 1.5 + Math.sin(t * 2) * 0.12;
  const on = state.questStep >= 2 && !state.emberTaken;
  emberLight.intensity += ((on ? 9 : 1.5) - emberLight.intensity) * Math.min(1, dt * 2);
  ember.material.color.set(on ? 0xfff0a0 : 0x8a8672);
  rabbit.position.y = Math.max(0, Math.sin(t * 3)) * 0.0;
  const fp = fireflies.geometry.attributes.position;
  for (let i = 0; i < fp.count; i++) { fp.setY(i, fp.getY(i) + Math.sin(t * 1.3 + i) * 0.003); fp.setX(i, fp.getX(i) + Math.cos(t * 0.8 + i * 1.7) * 0.004); }
  fp.needsUpdate = true;
  fireflies.material.opacity = timeIdx === 3 ? 1 : timeIdx === 2 ? 0.7 : 0.35;
  fireflies.material.size = timeIdx === 3 ? 0.35 : 0.22;
  updateSky(dt);

  // 카메라
  const dist = 9, h = 1.6;
  const cx = player.position.x + Math.sin(camYaw) * Math.cos(camPitch) * dist;
  const cz = player.position.z + Math.cos(camYaw) * Math.cos(camPitch) * dist;
  const cy = h + Math.sin(camPitch) * dist;
  camera.position.lerp(new THREE.Vector3(cx, cy, cz), Math.min(1, dt * 8));
  camera.lookAt(player.position.x, 1.3, player.position.z);
}
function loop() {
  requestAnimationFrame(loop);
  const dt = Math.min(clock.getDelta(), 0.05);
  if (started) step(dt); else { updateSky(dt); }
  renderer.render(scene, camera);
}
addEventListener('resize', () => { camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); });

// ---------- 시작 ----------
const saved = loadSave();
if (saved) {
  Object.assign(state, saved); timeIdx = saved.time || 0;
  $('reset').style.display = 'inline-block';
}
buildPlayer();
const startBtn = $('start');
$('reset').onclick = () => { try { localStorage.removeItem(SAVE_KEY); } catch {} location.reload(); };
buildWorld((p) => { $('load').textContent = `에셋 불러오는 중 ${Math.round(p * 100)}%`; }).then(() => {
  $('load').textContent = '';
  startBtn.disabled = false; startBtn.textContent = saved ? '이어서 여행하기' : '여행 시작';
  camera.position.set(player.position.x, 6, player.position.z + 9);
  camera.lookAt(player.position.x, 1.3, player.position.z);
  updateSky(0, true);
  refreshHud();
});
startBtn.onclick = () => {
  $('title').style.display = 'none'; started = true; clock.getDelta();
  if (!saved) say('모모', ['(구름 곰 모모가 지도책을 물고 다가온다)', '여행자! 이 낡은 지도책, 한 장씩 채워 보지 않을래?', '서두를 필요 없어. 걷고, 줍고, 쉬다 보면 길이 열릴 거야.', '일단 이 길을 따라 시냇물을 건너가 보자. 모닥불에선 언제든 쉬어 갈 수 있어!']);
};
window.__game = { state, player, camera, get timeIdx() { return timeIdx; } };
loop();
