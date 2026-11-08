import * as THREE from 'three';
import { STAGE1, makeRng } from './stage1.js';
import { loadCharacter, animateHuman, animateQuad } from './characters.js';
import * as Sound from './audio.js';

const A = '../assets/';
const $ = (id) => document.getElementById(id);
const SAVE_KEY = 'slowTraveler.v2';

// ---------- 경제 데이터 ----------
const ICON = { wood: '🪵', flower: '🌼' };
const NAME = { wood: '나무', flower: '꽃' };
const PRICE = { wood: 3, flower: 5 };
const COST = { shelter: { wood: 6, flower: 3 }, market: { wood: 8, flower: 0 } };
const BAG_UP = [{ cap: 15, cost: 30 }, { cap: 20, cost: 80 }, { cap: 30, cost: 160 }];
const WAGE = { rabbit: 2 };
const PLOT_NAME = { shelter: '쉼터 오두막', market: '장터 가판' };

// 도감: id → 정보. 처음 만나거나 모으면 등록돼요.
const CODEX = [
  { id: 'momo', cat: '친구', ic: '🐻', name: '구름 곰 모모', desc: '지도책을 물고 다니는 여행 길잡이. 낯을 전혀 안 가려요.' },
  { id: 'haru', cat: '친구', ic: '👵', name: '하루 할머니', desc: '꺼진 쉼표 등대를 지키던 등대지기. 차 한 잔이면 이야기가 끝나질 않아요.' },
  { id: 'rabbit', cat: '친구', ic: '🐰', name: '숲토끼', desc: '안개 숲의 수줍은 이웃. 빛나는 버섯 수프를 제일 좋아해요.' },
  { id: 'wild', cat: '식물', ic: '🌼', name: '들꽃', desc: '길가에 피는 작은 노란 꽃. 따뜻한 날엔 향이 나요.' },
  { id: 'daisy', cat: '식물', ic: '🌸', name: '데이지', desc: '아침 이슬을 머금는 하얀 꽃. 시장에서 인기가 많아요.' },
  { id: 'glow', cat: '식물', ic: '🍄', name: '빛나는 갓버섯', desc: '어둑한 나무 그늘에서 은은하게 빛나는 버섯.' },
  { id: 'fir', cat: '식물', ic: '🌲', name: '키 큰 소나무', desc: '흔들면 마른 가지가 후두둑 떨어져요. 좋은 땔감이 돼요.' },
  { id: 'birch', cat: '식물', ic: '🌳', name: '하얀 자작나무', desc: '껍질이 종이처럼 하얘서 옛 여행자들이 편지를 썼대요.' },
  { id: 'ember1', cat: '이야기', ic: '✨', name: '반딧불 불씨', desc: '안개 숲의 첫 번째 쉼표 불씨. 손바닥 위에서 따뜻하게 깜빡여요.' },
];
const CODEX_MILES = [{ n: 3, coins: 10 }, { n: 6, coins: 20 }, { n: 9, coins: 50 }];
const STAGE_INFO = [
  { n: 1, name: '아침 안개 숲', note: '줍기와 나무 흔들기, 마을 만들기 입문' },
  { n: 2, name: '초록 언덕 마을', note: '농사 타이밍: 씨앗을 심고 며칠 뒤 수확' },
  { n: 3, name: '고요한 호수', note: '낚시와 배 타기, 물고기 도감' },
  { n: 4, name: '옛 유적 계곡', note: '퍼즐과 점프, 숨은 방 찾기' },
  { n: 5, name: '눈꽃 산 정상', note: '온천과 별 보기로 휴식' },
];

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
const TIME_NAME = ['새벽', '한낮', '노을', '밤'];
const skyCur = { c: new THREE.Color(SKY[0].sky), fog: SKY[0].fog, si: SKY[0].si, hi: SKY[0].hi, sc: new THREE.Color(SKY[0].sun), p: new THREE.Vector3(...SKY[0].sunPos) };
let timeIdx = 0;
scene.fog = new THREE.FogExp2(skyCur.c, skyCur.fog);
scene.background = skyCur.c;
const tmpC = new THREE.Color(), tmpV = new THREE.Vector3();

const player = new THREE.Group();
const momo = new THREE.Group();

function updateSky(dt, snap) {
  const t = SKY[timeIdx], k = snap ? 1 : 1 - Math.pow(0.05, dt);
  skyCur.c.lerp(tmpC.set(t.sky), k);
  skyCur.sc.lerp(tmpC.set(t.sun), k);
  skyCur.fog += (t.fog - skyCur.fog) * k;
  skyCur.si += (t.si - skyCur.si) * k;
  skyCur.hi += (t.hi - skyCur.hi) * k;
  skyCur.p.lerp(tmpV.set(...t.sunPos), k);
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
const defaults = () => ({
  day: 1, coins: 0, inv: { wood: 0, flower: 0 }, store: { wood: 0, flower: 0 }, bag: 10, bagLv: 0,
  codex: {}, codexClaimed: [],
  picked: [], shaken: {}, mush: 0, questStep: 0, metHaru: false, emberTaken: false, stageClear: false,
  built: { shelter: false, market: false }, resident: { rabbit: false },
  savedAt: null, time: 0, pos: { x: STAGE1.start.x, z: STAGE1.start.z },
});
const state = defaults();
function loadSave() { try { return JSON.parse(localStorage.getItem(SAVE_KEY)); } catch { return null; } }
function writeSave() {
  state.pos = { x: STAGE1.campfire.x + 2.4, z: STAGE1.campfire.z + 2.4 };
  state.savedAt = new Date().toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' });
  state.time = timeIdx;
  try { localStorage.setItem(SAVE_KEY, JSON.stringify(state)); } catch {}
  refreshHud();
}

const bagUsed = () => state.inv.wood + state.inv.flower;
const have = (k) => state.inv[k] + state.store[k];
const canAfford = (c) => Object.entries(c).every(([k, n]) => have(k) >= n);
function spend(c) { for (const [k, n] of Object.entries(c)) { const a = Math.min(n, state.inv[k]); state.inv[k] -= a; state.store[k] -= n - a; } }
const costText = (c) => Object.entries(c).filter(([, n]) => n > 0).map(([k, n]) => `${ICON[k]}${n}`).join(' ');
function addItem(k, n) {
  const space = state.bag - bagUsed();
  if (space <= 0) { toast('🎒 가방이 가득 찼어요. 장터에서 팔거나 업그레이드해요.'); return 0; }
  const got = Math.min(n, space); state.inv[k] += got; return got;
}

// ---------- 월드 ----------
const interactables = []; // {x,z,r,label(str|fn),act,obj?,kind,pri?}
const blockers = [];
const treeObjs = [];
const fadables = []; // 카메라를 가리면 흐려지는 큰 물체 {x,z,R,mats,op,on,active?}
function makeFadable(obj, x, z, R, active) {
  const mats = [];
  obj.traverse((m) => { if (m.isMesh) { m.material = Array.isArray(m.material) ? m.material.map((x) => x.clone()) : m.material.clone(); (Array.isArray(m.material) ? m.material : [m.material]).forEach((x) => mats.push(x)); } });
  fadables.push({ x, z, R, mats, op: 1, on: false, active });
}
const plotObjs = {};
let ember, emberLight, rabbit, rabbitInt, rabbitBlock, haruObj, campfireLight, fireflies;
const rabbitPos = { x: STAGE1.rabbit.x, z: STAGE1.rabbit.z };
let playerRig, momoRig, haruRig;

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
  const w = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width), new THREE.MeshLambertMaterial({ color: 0x7ec8e3, transparent: true, opacity: 0.85 }));
  w.rotation.x = -Math.PI / 2; w.position.set(0, 0.04, STAGE1.stream.z);
  scene.add(w);
  const bank = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width + 1.2), new THREE.MeshLambertMaterial({ color: 0xc8b88a }));
  bank.rotation.x = -Math.PI / 2; bank.position.set(0, 0.02, STAGE1.stream.z);
  scene.add(bank);
}

const addBlocker = (x, z, r) => { const b = { x, z, r }; blockers.push(b); return b; };
function place(obj, x, z, ry = 0) { obj.position.x = x; obj.position.z = z; obj.rotation.y = ry; scene.add(obj); return obj; }
const faceTo = (from, to) => Math.atan2(to.x - from.x, to.z - from.z);

async function buildWorld(onProgress) {
  buildGround();
  const rng = makeRng(42);
  const ids = {
    fir: 'tall-pine-tree-ab4108', ginkgo: 'birch-tree-181b33', mush: 'mushroom-679e55', glow: 'glowing-bonnet-mushroom-13f518',
    wild: 'wildflower-68d3a1', daisy: 'common-daisy-6b2004', rabbit: 'forest-rabbit-ea2da0', bridge: 'log-plank-bridge-a5f74f',
    camp: 'stone-ring-campfire-8a0c6f', lantern: 'camping-lantern-21d14b', cottage: 'thatched-cottage-0e63f5', cart: 'flower-seller-s-hand-d617f9',
  };
  const heights = { fir: 9, ginkgo: 7, mush: 0.35, glow: 0.7, wild: 0.6, daisy: 0.45, rabbit: 0.7, bridge: 1.2, camp: 0.7, lantern: 0.6, cottage: 4.6, cart: 1.5 };
  const total = Object.keys(ids).length + 3;
  let n = 0;
  for (const k of Object.keys(ids)) {
    try { cache[k] = fit(await loadAsset(ids[k]), heights[k]); }
    catch (e) { console.warn('asset fail', k, e); cache[k] = new THREE.Group(); }
    onProgress(++n / total);
  }
  const clone = (k) => cache[k].clone(true);

  // 캐릭터 (polyfork 휴머노이드/곰 리그)
  try {
    const hero = await loadCharacter('hiker-visitor-d10aa5', { colorway: 'sage', hat: true, wear: 0.3 });
    player.add(hero.group); playerRig = hero.rig;
  } catch (e) { console.warn('hero fail', e); }
  onProgress(++n / total);
  try {
    const bear = await loadCharacter('black-bear-adbdc7', {
      coat: '#f6f3fb', flank: '#e7e2f0', points: '#d9d3e6', muzzle: '#ffe3d6', inner: '#d6cfe2', dark: '#4a4458', withers: 0.9,
    }, 0.4);
    momo.add(bear.group); momoRig = bear.rig;
  } catch (e) { console.warn('momo fail', e); }
  onProgress(++n / total);
  try {
    haruObj = (await loadCharacter('grandmother-in-a-rebozo-4d5190', { vigil: 'dawn' }));
    haruRig = haruObj.rig;
    const h = haruObj.group;
    place(h, STAGE1.haru.x, STAGE1.haru.z, faceTo(STAGE1.haru, STAGE1.campfire));
    addBlocker(STAGE1.haru.x, STAGE1.haru.z, 0.6);
    interactables.push({ kind: 'haru', x: STAGE1.haru.x, z: STAGE1.haru.z, r: 2.8, label: '하루 할머니와 이야기', act: talkHaru });
  } catch (e) { console.warn('haru fail', e); }
  onProgress(++n / total);
  player.position.set(state.pos.x, 0, state.pos.z);
  scene.add(player);
  momo.position.set(state.pos.x + 1.2, 0, state.pos.z + 1.2);
  scene.add(momo);

  // 다리
  const bridge = clone('bridge');
  const bb = new THREE.Box3().setFromObject(bridge);
  const bw = bb.max.x - bb.min.x, bd = bb.max.z - bb.min.z;
  if (bw > bd) bridge.rotation.y = Math.PI / 2;
  bridge.scale.multiplyScalar((STAGE1.stream.width + 2.2) / Math.max(bw, bd));
  place(bridge, STAGE1.bridge.x, STAGE1.stream.z, bridge.rotation.y);

  // 모닥불 (세이브포인트 + 하루 정산)
  const camp = place(clone('camp'), STAGE1.campfire.x, STAGE1.campfire.z);
  camp.scale.multiplyScalar(2);
  campfireLight = new THREE.PointLight(0xffa24a, 6, 14, 1.6);
  campfireLight.position.set(STAGE1.campfire.x, 1.3, STAGE1.campfire.z);
  scene.add(campfireLight);
  addBlocker(STAGE1.campfire.x, STAGE1.campfire.z, 1.0);
  interactables.push({ kind: 'camp', x: STAGE1.campfire.x, z: STAGE1.campfire.z, r: 3.2, label: '모닥불에서 쉬기 (저장·하루 지남)', act: sitCamp });

  // 나무: 장식 + 흔들어 🪵 채집
  STAGE1.trees.forEach((t, i) => {
    const o = place(clone(t.k), t.x, t.z, t.ry);
    o.scale.multiplyScalar(t.s);
    addBlocker(t.x, t.z, 0.7 * t.s);
    makeFadable(o, t.x, t.z, (t.k === 'fir' ? 2.4 : 1.4) * t.s);
    const rec = { obj: o, s: t.s, shake: 0, base: o.rotation.y };
    treeObjs[i] = rec;
    if (!t.edge) interactables.push({ kind: 'tree', x: t.x, z: t.z, r: 2.3, pri: 1.5, label: () => (state.shaken[i] === state.day ? '🌲 오늘은 더 떨어질 게 없어요' : '🌲 나무 흔들기 (🪵)'), act: () => shakeTree(i) });
  });

  // 풀꽃
  STAGE1.flowers.forEach((f, i) => {
    const o = place(clone(f.k), f.x, f.z, rng() * 6.28);
    o.scale.multiplyScalar(2.6);
    if (state.picked.includes('f' + i)) o.visible = false;
    interactables.push({ kind: 'flower', x: f.x, z: f.z, r: 1.6, obj: o, label: '🌼 꽃 줍기', act: () => pickFlower(i, o) });
  });
  // 빛나는 버섯 (퀘스트)
  STAGE1.mushrooms.forEach((m, i) => {
    const o = place(clone('glow'), m.x, m.z, rng() * 6.28);
    o.scale.multiplyScalar(2.2);
    const l = new THREE.PointLight(0x9bffd8, 1.2, 4);
    l.position.set(m.x, 0.6, m.z); scene.add(l); o.userData.light = l;
    if (state.picked.includes('m' + i)) { o.visible = false; l.visible = false; }
    interactables.push({ kind: 'mush', x: m.x, z: m.z, r: 1.7, obj: o, label: '🍄 빛나는 버섯 줍기', act: () => pickMush(i, o) });
  });
  STAGE1.shrooms.forEach((m) => place(clone('mush'), m.x, m.z, m.ry).scale.multiplyScalar(2.4));

  // 건설 터: 표식(미건설) / 건물(건설 후)
  for (const key of ['shelter', 'market']) {
    const pos = STAGE1.plots[key];
    const grp = new THREE.Group(); grp.position.set(pos.x, 0, pos.z);
    const ring = new THREE.Mesh(new THREE.RingGeometry(1.7, 2.1, 40), new THREE.MeshBasicMaterial({ color: 0xffe08a, transparent: true, opacity: 0.8, side: THREE.DoubleSide }));
    ring.rotation.x = -Math.PI / 2; ring.position.y = 0.06;
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.08, 1.4, 8), new THREE.MeshLambertMaterial({ color: 0x8a5a2c }));
    post.position.y = 0.7;
    const flag = new THREE.Mesh(new THREE.PlaneGeometry(0.7, 0.4), new THREE.MeshLambertMaterial({ color: 0xffcf4a, side: THREE.DoubleSide }));
    flag.position.set(0.38, 1.2, 0);
    const marker = new THREE.Group(); marker.add(ring, post, flag);
    const building = clone(key === 'shelter' ? 'cottage' : 'cart');
    building.rotation.y = faceTo(pos, STAGE1.campfire);
    grp.add(marker, building); scene.add(grp);
    if (key === 'shelter') makeFadable(building, pos.x, pos.z, 3.8, () => state.built.shelter);
    plotObjs[key] = { marker, building, ring, block: null };
    interactables.push({ kind: 'plot', x: pos.x, z: pos.z, r: key === 'shelter' ? 4.6 : 3.2, label: () => (state.built[key] ? `${PLOT_NAME[key]} 열기` : `🔨 ${PLOT_NAME[key]} 건설 터`), act: () => openPlot(key) });
  }
  applyBuilt();

  // 토끼 친구 (주민 후보)
  rabbit = place(clone('rabbit'), rabbitPos.x, rabbitPos.z, 0.6);
  rabbit.scale.multiplyScalar(1.5);
  rabbitBlock = addBlocker(rabbitPos.x, rabbitPos.z, 0.6);
  rabbitInt = { kind: 'rabbit', x: rabbitPos.x, z: rabbitPos.z, r: 2.6, label: '🐰 토끼에게 말 걸기', act: talkRabbit };
  interactables.push(rabbitInt);
  if (state.resident.rabbit) placeRabbitAtHome();

  // 반딧불 불씨 (목표)
  const g = new THREE.Group();
  ember = new THREE.Mesh(new THREE.IcosahedronGeometry(0.28, 1), new THREE.MeshBasicMaterial({ color: 0xfff0a0 }));
  ember.position.y = 1.4; g.add(ember);
  const lan = clone('lantern'); lan.scale.multiplyScalar(2); g.add(lan);
  place(g, STAGE1.ember.x, STAGE1.ember.z);
  emberLight = new THREE.PointLight(0xffe08a, 0, 14);
  emberLight.position.set(STAGE1.ember.x, 1.5, STAGE1.ember.z); scene.add(emberLight);
  interactables.push({ kind: 'ember', x: STAGE1.ember.x, z: STAGE1.ember.z, r: 2.6, label: '✨ 반딧불 불씨 받기', act: takeEmber });
  if (state.emberTaken) ember.visible = false;

  // 반딧불이
  const N = 90, pos = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) { pos[i * 3] = (rng() - 0.5) * 70; pos[i * 3 + 1] = 0.5 + rng() * 3; pos[i * 3 + 2] = (rng() - 0.5) * 80; }
  const fg = new THREE.BufferGeometry(); fg.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  fireflies = new THREE.Points(fg, new THREE.PointsMaterial({ color: 0xfff3a0, size: 0.25, transparent: true, opacity: 0.9, depthWrite: false }));
  scene.add(fireflies);
}

function applyBuilt() {
  for (const key of ['shelter', 'market']) {
    const o = plotObjs[key]; if (!o) continue;
    const done = state.built[key];
    o.marker.visible = !done; o.building.visible = done;
    if (done && !o.block) o.block = addBlocker(STAGE1.plots[key].x, STAGE1.plots[key].z, key === 'shelter' ? 2.7 : 1.3);
  }
}
function placeRabbitAtHome() {
  const p = STAGE1.plots.shelter;
  rabbitPos.x = p.x + 3.4; rabbitPos.z = p.z - 0.6;
  rabbit.position.set(rabbitPos.x, 0, rabbitPos.z);
  rabbitBlock.x = rabbitPos.x; rabbitBlock.z = rabbitPos.z;
  rabbitInt.x = rabbitPos.x; rabbitInt.z = rabbitPos.z;
}

// ---------- 대화 / 메뉴 / UI ----------
let dlgOpen = false, dlgLines = [], dlgIdx = 0, dlgDone = null, menuOpen = false;
function say(who, lines, done) { dlgLines = lines; dlgLines.who = who; dlgIdx = 0; dlgDone = done; dlgOpen = true; showLine(); }
function showLine() {
  const d = $('dlg'); d.style.display = 'block';
  d.innerHTML = `<b>${dlgLines.who}</b>${dlgLines[dlgIdx]}<small>${dlgIdx < dlgLines.length - 1 ? '▶ E / 탭' : '확인 E / 탭'}</small>`;
}
function advance() {
  if (!dlgOpen) return false;
  Sound.sfx.blip();
  dlgIdx++;
  if (dlgIdx >= dlgLines.length) { dlgOpen = false; $('dlg').style.display = 'none'; const f = dlgDone; dlgDone = null; f && f(); }
  else showLine();
  return true;
}
let toastT;
function toast(t) { const e = $('toast'); e.textContent = t; e.classList.add('on'); clearTimeout(toastT); toastT = setTimeout(() => e.classList.remove('on'), 2400); }

function openMenu(title, desc, rows) {
  const m = $('menu'); m.innerHTML = '';
  const h = document.createElement('h3'); h.textContent = title; m.appendChild(h);
  const p = document.createElement('p'); p.textContent = desc; m.appendChild(p);
  rows.forEach((r) => { const b = document.createElement('button'); b.textContent = r.label; b.disabled = !!r.disabled; b.onclick = r.run; m.appendChild(b); });
  const c = document.createElement('button'); c.className = 'close'; c.textContent = '닫기'; c.onclick = closeMenu; m.appendChild(c);
  m.style.display = 'block'; menuOpen = true;
}
function closeMenu() { $('menu').style.display = 'none'; $('book').classList.remove('on'); menuOpen = false; }

// ---------- 도감 ----------
const codexCount = () => CODEX.filter((c) => state.codex[c.id]).length;
function addCodex(id, n = 1) {
  const first = !state.codex[id];
  state.codex[id] = (state.codex[id] || 0) + n;
  if (!first) return;
  const e = CODEX.find((c) => c.id === id);
  Sound.sfx.quest();
  toast(`📖 도감 등록: ${e ? e.name : id}`);
  const have = codexCount();
  for (const m of CODEX_MILES) {
    if (have >= m.n && !state.codexClaimed.includes(m.n)) {
      state.codexClaimed.push(m.n); state.coins += m.coins;
      setTimeout(() => toast(`🎁 도감 ${m.n}종 달성! 🪙 +${m.coins}`), 1600);
    }
  }
  refreshHud();
}

// ---------- 지도책 ----------
let bookTab = 'map';
function toggleBook() {
  if ($('book').classList.contains('on')) { closeMenu(); return; }
  if (!started || dlgOpen || menuOpen) return;
  openBook(bookTab);
}
function openBook(tab) {
  bookTab = tab;
  const b = $('book');
  const tabs = [['map', '🗺️ 지도'], ['codex', '📖 도감'], ['town', '🏘️ 마을']];
  let html = '<div class="tabs">' + tabs.map(([k, l]) => `<button data-tab="${k}" class="${k === tab ? 'sel' : ''}">${l}</button>`).join('') + '</div><div class="body">';
  if (tab === 'map') html += renderMapTab();
  else if (tab === 'codex') html += renderCodexTab();
  else html += renderTownTab();
  html += '</div><button class="closebtn">닫기 (B / Esc)</button>';
  b.innerHTML = html;
  b.querySelectorAll('.tabs button').forEach((el) => { el.onclick = () => openBook(el.dataset.tab); });
  b.querySelector('.closebtn').onclick = closeMenu;
  b.classList.add('on'); menuOpen = true;
}
const check = (ok) => (ok ? '✅' : '⬜');
function renderMapTab() {
  const embers = Array.from({ length: 5 }, (_, i) => (i === 0 && state.emberTaken ? '🔥' : '⚪')).join('');
  const got = state.emberTaken ? 1 : 0;
  let h = `<h4>쉼표 불씨 ${got}/5</h4><div class="embers">${embers}</div>`;
  for (const s of STAGE_INFO) {
    if (s.n === 1) {
      h += `<div class="stage cur"><b>${s.n}장 · ${s.name}</b> ${state.stageClear ? '— 클리어 ✨' : '— 진행 중'}<br><small>${s.note}</small><br>
        ${check(state.metHaru)} 하루 할머니에게 인사<br>
        ${check(state.questStep >= 2)} 토끼의 빛나는 버섯 부탁 (${state.questStep >= 2 ? '완료' : `${state.mush}/3`})<br>
        ${check(state.emberTaken)} 숲 끝에서 반딧불 불씨 받기<br>
        ${check(state.built.shelter)} 쉼터 오두막 건설 · ${check(state.built.market)} 장터 가판 건설 · ${check(state.resident.rabbit)} 토끼 이주</div>`;
    } else h += `<div class="stage lock">🔒 <b>${s.n}장 · ${s.name}</b> — 준비 중<br><small>${s.note}</small></div>`;
  }
  return h;
}
function renderCodexTab() {
  const have = codexCount(), total = CODEX.length;
  const next = CODEX_MILES.find((m) => !state.codexClaimed.includes(m.n));
  let h = `<h4>도감 ${have}/${total} (${Math.round(have / total * 100)}%)</h4><div class="prog"><i style="width:${have / total * 100}%"></i></div>`;
  h += `<small style="color:#8a7a52;display:block;margin-bottom:8px">${next ? `${next.n}종 달성 보상: 🪙 ${next.coins}` : '모든 도감 보상을 받았어요!'}</small>`;
  for (const cat of ['친구', '식물', '이야기']) {
    h += `<h4>${cat}</h4>`;
    for (const c of CODEX.filter((x) => x.cat === cat)) {
      const n = state.codex[c.id];
      h += n ? `<div class="row"><span class="ic">${c.ic}</span><div><b>${c.name}</b>${cat === '식물' ? ` <small style="display:inline">· ${n}번 만남</small>` : ''}<small>${c.desc}</small></div></div>`
        : `<div class="row lock"><span class="ic">❓</span><div><b>???</b><small>아직 만나지 못했어요.</small></div></div>`;
    }
  }
  return h;
}
function renderTownTab() {
  let h = `<h4>쉼표 마을 · ${state.day}일차</h4>
    <div class="row"><span class="ic">🪙</span><div><b>코인 ${state.coins}</b><small>가방 ${bagUsed()}/${state.bag} · 창고 🪵${state.store.wood} 🌼${state.store.flower}</small></div></div>`;
  h += '<h4>건물</h4>';
  for (const k of ['shelter', 'market']) {
    h += state.built[k]
      ? `<div class="row"><span class="ic">${k === 'shelter' ? '🏠' : '🛒'}</span><div><b>${PLOT_NAME[k]}</b><small>건설 완료</small></div></div>`
      : `<div class="row lock"><span class="ic">🔨</span><div><b>${PLOT_NAME[k]}</b><small>건설 전 · 필요: ${costText(COST[k])}</small></div></div>`;
  }
  h += '<h4>주민</h4>';
  h += state.resident.rabbit
    ? `<div class="row"><span class="ic">🐰</span><div><b>숲토끼 — 정찰·채집</b><small>하루 간식 ${WAGE.rabbit}🪙 · 쉴 때마다 꽃 2, 나무 1을 창고에 둬요</small></div></div>`
    : `<div class="row lock"><span class="ic">🏠</span><div><b>빈 자리</b><small>쉼터를 짓고 이웃을 초대해 보세요.</small></div></div>`;
  return h;
}

function questLines() {
  const L = [];
  const R = rabbitPos;
  if (!state.metHaru) L.push({ t: '🔥 모닥불 옆 하루 할머니에게 인사하기', x: STAGE1.haru.x, z: STAGE1.haru.z });
  else if (state.questStep === 0) L.push({ t: '🐰 시냇물 건너편의 토끼를 찾아가 보자.', x: R.x, z: R.z });
  else if (state.questStep === 1) L.push(state.mush >= 3 ? { t: '🐰 버섯 3개를 토끼에게 가져가자', x: R.x, z: R.z } : { t: `🍄 빛나는 버섯 모으기 (${state.mush}/3)` });
  else if (!state.emberTaken) L.push({ t: '🔥 숲 끝의 등불에서 반딧불 불씨를 받아오자.', x: STAGE1.ember.x, z: STAGE1.ember.z });
  else L.push({ t: '✨ 1장 완료! 마을을 키우며 숲을 거닐어 보세요.' });
  if (state.metHaru) {
    if (!state.built.shelter) L.push({ t: `🏠 쉼터 오두막 짓기 ${costText(COST.shelter)}`, x: STAGE1.plots.shelter.x, z: STAGE1.plots.shelter.z });
    else if (!state.built.market) L.push({ t: `🛒 장터 가판 짓기 ${costText(COST.market)}`, x: STAGE1.plots.market.x, z: STAGE1.plots.market.z });
    else if (state.questStep >= 2 && !state.resident.rabbit) L.push({ t: '🐰 토끼에게 쉼터로 이사 오자고 말해보자', x: R.x, z: R.z });
    else if (state.bagLv < BAG_UP.length) L.push({ t: `🎒 장터에서 가방 키우기 (${BAG_UP[state.bagLv].cost}🪙)` });
  }
  return L;
}
let questMain = null;
function refreshHud() {
  $('p-day').textContent = `📅 ${state.day}일차`;
  $('p-coin').textContent = `🪙 ${state.coins}`;
  $('p-wood').textContent = `🪵 ${state.inv.wood}`;
  $('p-flower').textContent = `🌼 ${state.inv.flower}`;
  $('p-bag').textContent = `🎒 ${bagUsed()}/${state.bag}`;
  $('p-mush').textContent = `🍄 ${state.mush}/3`;
  $('p-mush').style.display = state.questStep === 1 ? '' : 'none';
  $('p-save').textContent = state.savedAt ? `💾 ${state.savedAt}` : '💾 저장 없음';
  const L = questLines();
  questMain = L[0] && L[0].x !== undefined ? L[0] : null;
  $('quest').dataset.lines = JSON.stringify(L.map((l) => l.t));
  renderQuest();
}
let lastDist = '';
function renderQuest() {
  const lines = JSON.parse($('quest').dataset.lines || '[]');
  let d = '';
  if (questMain && player) d = ` · ${Math.round(Math.hypot(player.position.x - questMain.x, player.position.z - questMain.z))}m`;
  const html = lines.map((t, i) => (i === 0 ? t + d : '<span style="opacity:.8">' + t + '</span>')).join('<br>');
  if (html !== lastDist) { $('quest').innerHTML = html; lastDist = html; }
}

// ---------- 게임 행동 ----------
function sitCamp() {
  timeIdx = (timeIdx + 1) % 4;
  state.day++;
  const lines = ['따뜻한 차를 한 잔 마시며 잠시 쉬었다…', `하늘이 ${TIME_NAME[timeIdx]}빛으로 바뀌었다. (${state.day}일차)`];
  if (state.resident.rabbit) {
    const wage = WAGE.rabbit;
    if (state.coins >= wage) {
      state.coins -= wage; state.store.wood += 1; state.store.flower += 2;
      lines.push(`🐰 토끼가 꽃 2송이와 나무 1개를 창고에 두고 갔어요. (간식비 -${wage}🪙)`);
    } else lines.push('🐰 토끼는 간식이 모자라 오늘은 쉬었어요. (코인이 필요해요)');
  }
  writeSave();
  Sound.sfx.save();
  lines.push('💾 여행 기록이 지도책에 저장되었어요.');
  say('모닥불', lines);
}
function shakeTree(i) {
  if (state.shaken[i] === state.day) { toast('🌲 오늘은 더 떨어질 게 없어요. 내일 다시!'); return; }
  const lucky = Math.random() < 0.18, n = lucky ? 2 : 1;
  const got = addItem('wood', n);
  treeObjs[i].shake = 0.5;
  if (!got) return;
  state.shaken[i] = state.day;
  Sound.sfx.pick();
  toast(lucky ? '🪵 반짝이는 나뭇가지! 나무 +2' : '🪵 나무 +1'); refreshHud();
  addCodex(STAGE1.trees[i].k === 'fir' ? 'fir' : 'birch');
}
function pickFlower(i, o) {
  if (!addItem('flower', 1)) return;
  o.visible = false; state.picked.push('f' + i); Sound.sfx.pick(); toast('🌼 꽃 +1'); refreshHud();
  addCodex(STAGE1.flowers[i].k);
}
function pickMush(i, o) {
  if (state.questStep < 1) { toast('아직 어디에 쓰는지 몰라…'); return; }
  if (state.picked.includes('m' + i)) return;
  o.visible = false; if (o.userData.light) o.userData.light.visible = false;
  state.picked.push('m' + i); state.mush++; Sound.sfx.pick(); toast(`🍄 빛나는 버섯 ${state.mush}/3`); refreshHud();
  addCodex('glow');
}
function talkHaru() {
  addCodex('haru');
  if (!state.metHaru) {
    say('하루 할머니', [
      '어이구, 이 숲에서 불빛을 보다니… 먼 길 오셨구려. 앉아서 차 한 잔 하시게.',
      '나는 하루. 꺼진 \'쉼표 등대\'를 지키던 등대지기라오. 불씨 다섯 개가 모이면 다시 켤 수 있지.',
      '불씨는 다 고마운 이웃들이 쥐고 있어. 그러니 급할 것 없이, 이웃도 돕고 마을도 다시 일으켜 보세.',
      '나무는 흔들면 하루에 한 번씩 가지를 떨구고, 꽃은 길가에 피어 있다네. 가방은 작으니 장터에서 팔아 돈으로 바꾸시게.',
      '자, 이건 첫 용돈이야. (🪙 +10) 모닥불에서 쉬면 하루가 지나고 기록도 남는다오.',
    ], () => { state.metHaru = true; state.coins += 10; Sound.sfx.quest(); toast('🪙 +10 · 지도책에 하루 할머니가 기록됐어요'); refreshHud(); });
    return;
  }
  const lines = [];
  if (!state.built.shelter) lines.push('저기 노란 깃발 꽂힌 터가 보이지? 쉼터 오두막을 지어 이웃을 맞이할 자리라오. 나무 6개, 꽃 3송이면 충분해.');
  else if (!state.built.market) lines.push('오두막이 생겼구려! 이제 길가에 장터 가판을 지어 보세. 나무 8개면 된다오.');
  else if (state.questStep >= 2 && !state.resident.rabbit) lines.push('쉼터가 비어 있네. 토끼에게 이사 오라고 권해 보게나.');
  else lines.push('천천히, 천천히. 오늘 뭘 못 해도 숲은 내일도 여기 있을 테니.', '꽃과 나무는 하루가 지나면 다시 돋아난다오.');
  say('하루 할머니', lines);
}
function talkRabbit() {
  addCodex('rabbit');
  const home = state.resident.rabbit;
  if (home) { say('토끼', ['오늘도 숲을 한 바퀴 돌고 올게!', `간식 ${WAGE.rabbit}🪙이면 꽃이랑 나무를 가져다 놓을 수 있어.`]); return; }
  if (state.questStep === 0) {
    say('토끼', ['어, 여행자? 이 숲에 사람이 오다니 오랜만이야.', '요즘 숲이 조용해서 밤마다 마음이 쓸쓸했거든.', '빛나는 버섯 세 송이만 가져다줄래? 수프를 끓여 먹으면 힘이 날 것 같아.'], () => { state.questStep = 1; Sound.sfx.quest(); refreshHud(); toast('퀘스트: 빛나는 버섯 모으기'); });
  } else if (state.questStep === 1) {
    if (state.mush >= 3) {
      say('토끼', ['와, 이렇게 예쁘게 빛나는 버섯이라니!', '고마워. 이건 답례야. 숲 끝 등불에 가면 반딧불 불씨가 널 기다리고 있을 거야.'], () => { state.questStep = 2; state.mush = 0; Sound.sfx.quest(); refreshHud(); toast('등불이 켜졌어요!'); });
    } else say('토끼', [`버섯은 ${state.mush}/3송이구나. 천천히 해도 돼.`, '빛나는 버섯은 숲 곳곳, 나무 그늘 아래에 있어.']);
  } else if (state.built.shelter) {
    say('토끼', ['여행자네 마을에 쉼터가 생겼다고? 나도 가도 돼?', '하루에 간식 2🪙만 주면 숲을 돌며 꽃이랑 나무를 모아 올게!'], () => { state.resident.rabbit = true; placeRabbitAtHome(); Sound.sfx.clear(); toast('🐰 토끼가 쉼터에 입주했어요!'); refreshHud(); });
  } else say('토끼', ['불씨는 잘 받았어?', '마을에 쉼터가 생기면 나도 이사 가고 싶어. 하루 할머니께 물어봐!']);
}
function takeEmber() {
  if (state.questStep < 2) { toast('등불이 아직 잠들어 있어요…'); return; }
  if (state.emberTaken) return;
  state.emberTaken = true; state.stageClear = true; ember.visible = false; Sound.sfx.clear(); addCodex('ember1');
  say('반딧불 불씨', ['포옥… 따뜻한 불씨가 손바닥 위에 내려앉았다.', '📖 지도책의 첫 장이 채워졌어요.', '— 1장 · 아침 안개 숲 클리어 —', '(2장 "초록 언덕 마을"은 준비 중이에요. 마을을 키우고 도감을 채우며 숲을 거닐어 봐요.)'], refreshHud);
}

// ---------- 건설 / 장터 ----------
function openPlot(key) {
  if (!state.metHaru) { toast('먼저 하루 할머니께 인사드리자.'); return; }
  if (!state.built[key]) {
    const c = COST[key];
    openMenu(`🔨 ${PLOT_NAME[key]} 건설`, `필요한 재료: ${costText(c)}\n보유: 🪵${have('wood')} 🌼${have('flower')} (가방+창고)`, [{ label: `건설하기 (${costText(c)})`, disabled: !canAfford(c), run: () => build(key) }]);
    return;
  }
  if (key === 'shelter') {
    const r = state.resident.rabbit;
    openMenu('🏠 쉼터 오두막', `입주민: ${r ? `🐰 토끼 (정찰·채집, 일당 ${WAGE.rabbit}🪙)` : '아직 없음'}\n창고: 🪵${state.store.wood} 🌼${state.store.flower}\n보유 코인: 🪙${state.coins}\n\n모닥불에서 쉬면 하루가 지나 주민이 일해요.`, [
      { label: '창고 → 가방으로 옮기기', disabled: !(state.store.wood + state.store.flower) || bagUsed() >= state.bag, run: () => { for (const k of ['wood', 'flower']) { const mv = Math.min(state.store[k], state.bag - bagUsed()); state.store[k] -= mv; state.inv[k] += mv; } refreshHud(); openPlot('shelter'); } },
    ]);
  } else openMarket();
}
function build(key) {
  spend(COST[key]); state.built[key] = true; applyBuilt(); closeMenu(); Sound.sfx.clear(); refreshHud(); writeSave();
  say('하루 할머니', key === 'shelter'
    ? ['호오, 멋진 오두막이 올라갔구려!', state.questStep >= 2 ? '이제 토끼에게 가서 이사 오라고 권해 보게나.' : '토끼를 도와주고 나면 이곳에 이웃으로 맞아 보세.']
    : ['장터가 열렸어! 모은 걸 팔고 가방도 키울 수 있다오.']);
}
function openMarket() {
  const sum = (o) => o.wood * PRICE.wood + o.flower * PRICE.flower;
  const up = BAG_UP[state.bagLv];
  openMenu('🛒 장터 가판', `시세: ${ICON.wood}${PRICE.wood}🪙 · ${ICON.flower}${PRICE.flower}🪙\n가방 🎒${bagUsed()}/${state.bag} · 창고 🪵${state.store.wood} 🌼${state.store.flower}\n보유 코인: 🪙${state.coins}`, [
    { label: `가방 물건 팔기 (+${sum(state.inv)}🪙)`, disabled: !sum(state.inv), run: () => sell('inv') },
    { label: `창고 물건 팔기 (+${sum(state.store)}🪙)`, disabled: !sum(state.store), run: () => sell('store') },
    up ? { label: `🎒 가방 키우기 → ${up.cap}칸 (${up.cost}🪙)`, disabled: state.coins < up.cost, run: () => { state.coins -= up.cost; state.bag = up.cap; state.bagLv++; Sound.sfx.quest(); refreshHud(); writeSave(); openMarket(); } } : { label: '🎒 가방은 최대 크기예요', disabled: true, run() {} },
  ]);
}
function sell(src) {
  const o = state[src]; const gain = o.wood * PRICE.wood + o.flower * PRICE.flower;
  o.wood = 0; o.flower = 0; state.coins += gain; Sound.sfx.pick(); toast(`🪙 +${gain}`); refreshHud(); openMarket();
}

// ---------- 입력 ----------
const keys = {};
addEventListener('keydown', (e) => {
  keys[e.code] = true;
  if (e.code === 'Escape' && menuOpen) { closeMenu(); return; }
  if (e.code === 'KeyB' || e.code === 'Tab') { e.preventDefault(); toggleBook(); return; }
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
$('p-mute').addEventListener('pointerdown', (e) => { e.stopPropagation(); $('p-mute').textContent = Sound.toggleMute() ? '🔇' : '🔊'; });
$('p-mute').textContent = Sound.isMuted() ? '🔇' : '🔊';
$('p-book').addEventListener('pointerdown', (e) => { e.stopPropagation(); toggleBook(); });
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
  if (!started || menuOpen) return;
  if (advance()) return;
  if (nearest) nearest.act();
}

// ---------- 메인 루프 ----------
let camDistK = 1;
let started = false, phase = 0, walkAmp = 0, momoAmp = 0, lastStep = 0, hudT = 0;
const clock = new THREE.Clock();
const prevMomo = new THREE.Vector3();
function collide(x, z) {
  const sz = STAGE1.stream.z, hw = STAGE1.stream.width / 2 + 0.2;
  if (Math.abs(z - sz) < hw && Math.abs(x - STAGE1.bridge.x) > 1.3) return false;
  for (const b of blockers) { if (Math.hypot(x - b.x, z - b.z) < b.r + 0.35) return false; }
  return true;
}
function step(dt) {
  const t = clock.elapsedTime;
  let ix = (keys.KeyD || keys.ArrowRight ? 1 : 0) - (keys.KeyA || keys.ArrowLeft ? 1 : 0) + joy.x;
  let iz = (keys.KeyS || keys.ArrowDown ? 1 : 0) - (keys.KeyW || keys.ArrowUp ? 1 : 0) + joy.y;
  if (dlgOpen || menuOpen) ix = iz = 0;
  const m = Math.hypot(ix, iz);
  let moving = false;
  if (m > 0.05) {
    moving = true;
    ix /= Math.max(m, 1); iz /= Math.max(m, 1);
    const sp = 5.2, c = Math.cos(camYaw), s = Math.sin(camYaw);
    const wx = ix * c + iz * s, wz = -ix * s + iz * c;
    const nx = player.position.x + wx * sp * dt, nz = player.position.z + wz * sp * dt;
    if (collide(nx, player.position.z)) player.position.x = nx;
    if (collide(player.position.x, nz)) player.position.z = nz;
    const ty = Math.atan2(wx, wz);
    let d = ty - player.rotation.y; d = Math.atan2(Math.sin(d), Math.cos(d));
    player.rotation.y += d * Math.min(1, dt * 12);
    phase += dt * 9;
    const sgn = Math.sign(Math.sin(phase));
    if (sgn !== lastStep) { lastStep = sgn; Sound.sfx.step(); }
  }
  walkAmp += ((moving ? 1 : 0) - walkAmp) * Math.min(1, dt * 10);
  if (playerRig) animateHuman(playerRig, phase, walkAmp, t);
  const lim = STAGE1.half; player.position.x = THREE.MathUtils.clamp(player.position.x, -lim, lim); player.position.z = THREE.MathUtils.clamp(player.position.z, -lim, lim);

  // 모모 따라오기
  const tx = player.position.x - Math.sin(player.rotation.y) * 1.8 + Math.cos(player.rotation.y) * 1.3;
  const tz = player.position.z - Math.cos(player.rotation.y) * 1.8 - Math.sin(player.rotation.y) * 1.3;
  prevMomo.copy(momo.position);
  momo.position.x += (tx - momo.position.x) * Math.min(1, dt * 3); momo.position.z += (tz - momo.position.z) * Math.min(1, dt * 3);
  const mv = Math.hypot(momo.position.x - prevMomo.x, momo.position.z - prevMomo.z) / Math.max(dt, 1e-3);
  momoAmp += (Math.min(1, mv / 2.5) - momoAmp) * Math.min(1, dt * 8);
  const fx = mv > 0.4 ? momo.position.x - prevMomo.x : player.position.x - momo.position.x;
  const fz = mv > 0.4 ? momo.position.z - prevMomo.z : player.position.z - momo.position.z;
  let md = Math.atan2(fx, fz) - momo.rotation.y; md = Math.atan2(Math.sin(md), Math.cos(md));
  momo.rotation.y += md * Math.min(1, dt * 8);
  if (momoRig) animateQuad(momoRig, t * 9, momoAmp, t);
  if (haruRig) animateHuman(haruRig, 0, 0, t + 1.3);

  // 토끼: 가까워지면 쳐다보고 살짝 숨쉬기
  const rd = Math.hypot(player.position.x - rabbitPos.x, player.position.z - rabbitPos.z);
  if (rd < 9) { let a = faceTo(rabbitPos, player.position) - rabbit.rotation.y; a = Math.atan2(Math.sin(a), Math.cos(a)); rabbit.rotation.y += a * Math.min(1, dt * 4); }
  rabbit.position.y = Math.max(0, Math.sin(t * 2.4)) * 0.03;

  // 나무 흔들림
  for (const r of treeObjs) {
    if (r && r.shake > 0) { r.shake -= dt; r.obj.rotation.z = Math.sin(r.shake * 40) * 0.04 * (r.shake / 0.5); if (r.shake <= 0) r.obj.rotation.z = 0; }
  }

  // 상호작용 탐색
  nearest = null; let best = 1e9;
  for (const it of interactables) {
    if (it.obj && !it.obj.visible) continue;
    if (it.kind === 'ember' && state.emberTaken) continue;
    const d = Math.hypot(player.position.x - it.x, player.position.z - it.z);
    const score = d + (it.pri || 0);
    if (d < it.r && score < best) { best = score; nearest = it; }
  }
  const hint = $('hint');
  if (nearest && !dlgOpen && !menuOpen) {
    const lab = typeof nearest.label === 'function' ? nearest.label() : nearest.label;
    hint.textContent = (matchMedia('(pointer:coarse)').matches ? '버튼: ' : 'E: ') + lab; hint.classList.add('on');
  } else hint.classList.remove('on');

  // 연출
  campfireLight.intensity = 5 + Math.sin(t * 13) * 0.7 + Math.sin(t * 7.3) * 0.5;
  Sound.ambient(Math.hypot(player.position.x - STAGE1.campfire.x, player.position.z - STAGE1.campfire.z));
  ember.rotation.y = t; ember.position.y = 1.5 + Math.sin(t * 2) * 0.12;
  const on = state.questStep >= 2 && !state.emberTaken;
  emberLight.intensity += ((on ? 9 : 1.5) - emberLight.intensity) * Math.min(1, dt * 2);
  ember.material.color.set(on ? 0xfff0a0 : 0x8a8672);
  for (const key of ['shelter', 'market']) { const o = plotObjs[key]; if (o && o.marker.visible) o.ring.material.opacity = 0.55 + Math.sin(t * 3) * 0.25; }
  const fp = fireflies.geometry.attributes.position;
  for (let i = 0; i < fp.count; i++) { fp.setY(i, fp.getY(i) + Math.sin(t * 1.3 + i) * 0.003); fp.setX(i, fp.getX(i) + Math.cos(t * 0.8 + i * 1.7) * 0.004); }
  fp.needsUpdate = true;
  fireflies.material.opacity = timeIdx === 3 ? 1 : timeIdx === 2 ? 0.7 : 0.35;
  fireflies.material.size = timeIdx === 3 ? 0.35 : 0.22;
  updateSky(dt);
  hudT += dt; if (hudT > 0.25) { hudT = 0; renderQuest(); }

  // 카메라
  const dist0 = 9, h = 1.6;
  const px = player.position.x, pz = player.position.z;
  const dx = Math.sin(camYaw), dz = Math.cos(camYaw);
  const L = dist0 * Math.cos(camPitch);
  // 나무가 카메라와 주인공 사이를 가리면 카메라를 당긴다 (xz 평면에서 선분-원 교차)
  let allowed = L;
  for (const t of STAGE1.trees) {
    const R = (t.k === 'fir' ? 2.0 : 1.2) * t.s;
    const vx = t.x - px, vz = t.z - pz;
    const u = vx * dx + vz * dz;
    if (u <= 0.5 || u >= L + R) continue;
    const d = Math.abs(vx * dz - vz * dx);
    if (d < R) allowed = Math.min(allowed, u - Math.sqrt(R * R - d * d) - 0.3);
  }
  const f = THREE.MathUtils.clamp(allowed / L, 0.6, 1);
  camDistK += (f - camDistK) * Math.min(1, dt * (f < camDistK ? 12 : 3));
  const dist = dist0 * camDistK;
  const cx = px + dx * Math.cos(camPitch) * dist;
  const cz = pz + dz * Math.cos(camPitch) * dist;
  const cy = h + Math.sin(camPitch) * dist;
  camera.position.lerp(tmpV.set(cx, cy, cz), Math.min(1, dt * 10));
  camera.lookAt(player.position.x, 1.3, player.position.z);

  // 카메라와 주인공 사이를 가리는 큰 물체는 반투명하게
  const cx0 = camera.position.x, cz0 = camera.position.z, sx = px - cx0, sz = pz - cz0, len = Math.hypot(sx, sz) || 1, ux = sx / len, uz = sz / len;
  for (const f of fadables) {
    if (f.active && !f.active()) continue;
    const vx = f.x - cx0, vz = f.z - cz0, u = vx * ux + vz * uz, d = Math.abs(vx * uz - vz * ux);
    const occl = (u > -f.R * 0.5 && u < len - 0.5 && d < f.R) || Math.hypot(vx, vz) < f.R + 0.8;
    const target = occl ? 0.16 : 1;
    if (Math.abs(f.op - target) < 0.005) continue;
    f.op += (target - f.op) * Math.min(1, dt * 9);
    const trans = f.op < 0.99;
    for (const m of f.mats) { m.opacity = f.op; if (trans !== f.on) { m.transparent = trans; m.depthWrite = !trans; m.needsUpdate = true; } }
    f.on = trans;
  }
}
function loop() {
  requestAnimationFrame(loop);
  const dt = Math.min(clock.getDelta(), 0.05);
  if (started) step(dt); else updateSky(dt);
  renderer.render(scene, camera);
}
addEventListener('resize', () => { camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); });

// ---------- 시작 ----------
const saved = loadSave();
if (saved) {
  for (const k of Object.keys(saved)) {
    if (state[k] && typeof state[k] === 'object' && !Array.isArray(state[k])) Object.assign(state[k], saved[k]); else state[k] = saved[k];
  }
  timeIdx = saved.time || 0;
  $('reset').style.display = 'inline-block';
}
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
  Sound.init();
  $('title').style.display = 'none'; started = true; clock.getDelta();
  if (!state.codex.momo) setTimeout(() => addCodex('momo'), 800);
  if (!saved) say('모모', ['(구름 곰 모모가 지도책을 물고 다가온다)', '여행자! 이 낡은 지도책, 한 장씩 채워 보지 않을래?', '서두를 필요 없어. 걷고, 줍고, 쉬다 보면 길이 열릴 거야.', '먼저 모닥불 옆의 하루 할머니께 인사드려 볼까?']);
};
window.__game = { openBook, toggleBook, state, player, momo, camera, get timeIdx() { return timeIdx; }, interactables, plotObjs };
loop();
