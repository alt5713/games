import * as THREE from 'three';
import { STAGE1, makeRng } from './stage1.js';
import { loadCharacter, animateHuman, animateQuad } from './characters.js';
import * as Sound from './audio.js';
import { createTime } from './time.js';
import { buildStage2, buildCave } from './stage2.js';
import { buildStage3, buildGrotto } from './stage3.js';
import { addExtras, extraLines } from './extras.js';
import {
  ICON, ITEM_NAME, PRICE, COST, BAG_UP, WAGE, PLOT_NAME, SHOP, SLOT_NAME, SKILLS, CODEX, CODEX_MILES, STAGE_INFO,
  TRAIN, TRAIN_REWARD, TRAIN_GRAD, VIEWS, VIEW_ORDER, PROLOGUE,
  LV_MAX, XP_NEED, GROWTH, XP_GAIN, BOND_AT, BOND_PERK, BOLI_AT, BOLI_OUT,
} from './data.js';

const A = '../assets/';
const $ = (id) => document.getElementById(id);
const SAVE_KEY = 'slowTraveler.v3';
const SET_KEY = 'slowTraveler.settings';
const isTouch = () => matchMedia('(pointer:coarse)').matches;

// ---------- 설정 ----------
const settings = { vol: 0.8, sens: 1, invertY: false, fov: 55, shadows: true, dayMin: 10, hints: true };
try { Object.assign(settings, JSON.parse(localStorage.getItem(SET_KEY)) || {}); } catch {}
const saveSettings = () => { try { localStorage.setItem(SET_KEY, JSON.stringify(settings)); } catch {} };

// ---------- 렌더러 / 씬 ----------
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.prepend(renderer.domElement);

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(settings.fov, innerWidth / innerHeight, 0.1, 220);
const sun = new THREE.DirectionalLight(0xfff1d6, 2.2);
sun.castShadow = settings.shadows;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -30, right: 30, top: 30, bottom: -30, near: 1, far: 140 });
const hemi = new THREE.HemisphereLight(0xdff3ff, 0x6a8a55, 1.0);
scene.add(sun, sun.target, hemi);

const player = new THREE.Group();
const momo = new THREE.Group();
const timeSys = createTime({ scene, sun, hemi, getCenter: () => player.position });
timeSys.setDayMinutes(settings.dayMin);
Sound.setVolume(settings.vol);
const tmpV = new THREE.Vector3();
const stageRoot = new THREE.Group(); scene.add(stageRoot);
let W = null, currentStage = '1', loading = false, commonReady = false, anim = null;
const air = { on: false, y: 0 };

// ---------- 에셋 ----------
const cache = {};
async function loadAsset(id, opts) { const mod = await import(A + id + '.mjs'); return mod.createAsset(opts); }
function fit(obj, height) {
  const box = new THREE.Box3().setFromObject(obj);
  obj.scale.multiplyScalar(height / ((box.max.y - box.min.y) || 1));
  obj.updateMatrixWorld(true);
  obj.position.y -= new THREE.Box3().setFromObject(obj).min.y;
  const g = new THREE.Group(); g.add(obj);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  return g;
}

// ---------- 상태 ----------
const defaults = () => ({
  name: '여행자', day: 1, coins: 0, inv: { wood: 0, flower: 0, seed: 0, wheat: 0, bread: 0, ore: 0, egg: 0, fish_a: 0, fish_b: 0, fish_c: 0, fish_d: 0, fish_e: 0 }, store: { wood: 0, flower: 0, seed: 0, wheat: 0, bread: 0, ore: 0, egg: 0, fish_a: 0, fish_b: 0, fish_c: 0, fish_d: 0, fish_e: 0 }, bag: 10, bagLv: 0,
  codex: {}, codexClaimed: [], picked: [], shaken: {}, mush: 0, questStep: 0, metHaru: false, emberTaken: false, stageClear: false,
  built: { shelter: false, market: false }, resident: { rabbit: false },
  items: { axe: false, boots: false }, equip: { tool: null, shoes: null },
  skills: { sprint: true, lantern: false, whistle: false, climb: false }, hotbar: [null, null, null],
  sq: { wood: 0, woodDone: false, flowerDone: false, pet: 0, petDone: false },
  flags: {}, stat: { walk: 0, shake: 0, pick: 0 }, train: [], graduated: false,
  lv: 1, xp: 0, sp: 0, grow: { stamina: 0, forage: 0, stride: 0, sense: 0 }, bond: 0, boli: { days: 0 },
  board: {}, shards: {}, stage: '1', s2: { seedGiven: false, harvested: 0, duriDone: false, farm: [-1, -1, -1, -1, -1, -1], bread: { pending: 0, readyDay: 0 }, windPlanks: 0, windFed: false, windRepaired: false, letters: { got: false, d1: false, d2: false, done: false }, kite: { started: false, found: false, done: false }, eggs: [false, false, false], hermitDone: false, skyChest: false, cave: { crystals: [false, false, false], door: false, chest: false, oreDay: [-1, -1, -1, -1, -1], scholarMet: false }, ember: false, cleared: false },
  s3: { taught: false, rod: 0, caught: 0, species: { a: 0, b: 0, c: 0, d: 0, e: 0 }, anglerDone: false, masterDone: false, boatPlanks: 0, boatFixed: false, pearls: [false, false, false], pearlsGiven: false, lit: false, chest: false, ember: false, cleared: false },
  savedAt: null, hour: 6.3, seenPrologue: false, pos: { x: STAGE1.start.x, z: STAGE1.start.z },
});
const state = defaults();
function loadSave() { try { return JSON.parse(localStorage.getItem(SAVE_KEY)); } catch { return null; } }
function writeSave() {
  if (W && !currentStage.endsWith('c')) state.pos = { ...W.save }; state.stage = currentStage.replace('c', '');
  state.savedAt = new Date().toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' });
  state.hour = timeSys.hour;
  try { localStorage.setItem(SAVE_KEY, JSON.stringify(state)); } catch {}
  refreshHud();
}

// ---------- 파생 능력치 ----------
const maxStam = () => 100 + state.grow.stamina * 15;
const speedMul = () => (1 + state.grow.stride * 0.04) * (state.equip.shoes === 'boots' ? 1.15 : 1);
const bondLv = () => BOND_AT.filter((v) => state.bond >= v).length;
const boliLv = () => BOLI_AT.filter((v) => state.boli.days >= v).length;
const whistleCd = () => 25 - state.grow.sense * 3 - (bondLv() >= 2 ? 5 : 0);
const whistleRange = () => 28 + state.grow.sense * 4 + (bondLv() >= 4 ? 6 : 0);
const bagUsed = () => Object.values(state.inv).reduce((a, b) => a + b, 0);
const have = (k) => state.inv[k] + state.store[k];
const canAfford = (c) => Object.entries(c).every(([k, n]) => have(k) >= n);
function spend(c) { for (const [k, n] of Object.entries(c)) { const a = Math.min(n, state.inv[k]); state.inv[k] -= a; state.store[k] -= n - a; } }
const costText = (c) => Object.entries(c).filter(([, n]) => n > 0).map(([k, n]) => `${ICON[k]}${n}`).join(' ');
function addItem(k, n) {
  const space = state.bag - bagUsed();
  if (space <= 0) { toast('🎒 가방이 가득 찼어요. 장터에서 팔거나 업그레이드해요.'); return 0; }
  const got = Math.min(n, space); state.inv[k] += got; return got;
}
function gainXp(n) {
  if (state.lv >= LV_MAX) return;
  state.xp += n;
  while (state.lv < LV_MAX && state.xp >= XP_NEED(state.lv)) {
    state.xp -= XP_NEED(state.lv); state.lv++; state.sp++;
    Sound.sfx.levelup();
    setTimeout(() => toast(`⭐ 레벨 ${state.lv}! 성장 포인트 +1 (I → 성장)`), 500);
  }
  if (state.lv >= LV_MAX) state.xp = 0;
  refreshHud();
}

// ---------- 월드 ----------
const interactables = [];
const blockers = [];
const treeObjs = [];
const plotObjs = {};
const fadables = [];
function makeFadable(obj, x, z, R, active) {
  const mats = [];
  obj.traverse((m) => { if (m.isMesh) { m.material = Array.isArray(m.material) ? m.material.map((x) => x.clone()) : m.material.clone(); (Array.isArray(m.material) ? m.material : [m.material]).forEach((x) => mats.push(x)); } });
  fadables.push({ x, z, R, mats, op: 1, on: false, active });
}
let ember, emberLight, rabbit, rabbitInt, rabbitBlock, haruObj, campfireLight, fireflies, playerRig, momoRig, haruRig, lanternLight;
const rabbitPos = { x: STAGE1.rabbit.x, z: STAGE1.rabbit.z };

function pathDist(x, z) {
  let best = 1e9; const pts = STAGE1.path;
  for (let i = 0; i < pts.length - 1; i++) {
    const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
    const dx = bx - ax, dz = bz - az, t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)));
    best = Math.min(best, Math.hypot(x - (ax + dx * t), z - (az + dz * t)));
  }
  return best;
}
function buildGround() {
  const geo = new THREE.PlaneGeometry(120, 120, 80, 80); geo.rotateX(-Math.PI / 2);
  const col = [], p = geo.attributes.position, rng = makeRng(7);
  const base = new THREE.Color(0x86b36a), alt = new THREE.Color(0x9cc77a), path = new THREE.Color(0xd9c79a);
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), z = p.getZ(i);
    const c = base.clone().lerp(alt, (Math.sin(x * 0.2) * Math.cos(z * 0.17) + 1) / 2 * 0.7 + rng() * 0.15);
    const d = pathDist(x, z); if (d < 2.6) c.lerp(path, THREE.MathUtils.smoothstep(2.6 - d, 0, 1.4));
    col.push(c.r, c.g, c.b);
  }
  geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const m = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true })); m.receiveShadow = true; stageRoot.add(m);
  const w = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width), new THREE.MeshLambertMaterial({ color: 0x7ec8e3, transparent: true, opacity: 0.85 }));
  w.rotation.x = -Math.PI / 2; w.position.set(0, 0.04, STAGE1.stream.z); stageRoot.add(w);
  const bank = new THREE.Mesh(new THREE.PlaneGeometry(120, STAGE1.stream.width + 1.2), new THREE.MeshLambertMaterial({ color: 0xc8b88a }));
  bank.rotation.x = -Math.PI / 2; bank.position.set(0, 0.02, STAGE1.stream.z); stageRoot.add(bank);
}
const addBlocker = (x, z, r) => { const b = { x, z, r }; blockers.push(b); return b; };
function pushOut(b) { const dx = player.position.x - b.x, dz = player.position.z - b.z, d = Math.hypot(dx, dz) || 1; if (d < b.r + 0.6) player.position.set(b.x + (dx / d) * (b.r + 0.9), player.position.y, b.z + (dz / d) * (b.r + 0.9)); }
function place(obj, x, z, ry = 0) { obj.position.x = x; obj.position.z = z; obj.rotation.y = ry; stageRoot.add(obj); return obj; }
const faceTo = (from, to) => Math.atan2(to.x - from.x, to.z - from.z);

async function buildStage1(onProgress) {
  buildGround();
  const rng = makeRng(42);
  const ids = {
    fir: 'tall-pine-tree-ab4108', ginkgo: 'birch-tree-181b33', mush: 'mushroom-679e55', glow: 'glowing-bonnet-mushroom-13f518',
    wild: 'wildflower-68d3a1', daisy: 'common-daisy-6b2004', rabbit: 'forest-rabbit-ea2da0', bridge: 'log-plank-bridge-a5f74f',
    camp: 'stone-ring-campfire-8a0c6f', lantern: 'camping-lantern-21d14b', cottage: 'thatched-cottage-0e63f5', cart: 'flower-seller-s-hand-d617f9', sign: 'signpost-0bf523',
  };
  const heights = { fir: 9, ginkgo: 7, mush: 0.35, glow: 0.7, wild: 0.6, daisy: 0.45, rabbit: 0.7, bridge: 1.2, camp: 0.7, lantern: 0.6, cottage: 4.6, cart: 1.5, sign: 2.4 };
  const total = Object.keys(ids).length + 3; let n = 0;
  for (const k of Object.keys(ids)) {
    if (!cache[k]) { try { cache[k] = fit(await loadAsset(ids[k]), heights[k]); } catch (e) { console.warn('asset fail', k, e); cache[k] = new THREE.Group(); } }
    onProgress(++n / total);
  }
  const clone = (k) => cache[k].clone(true);

  if (!commonReady) {
    commonReady = true;
    try { const hero = await loadCharacter('hiker-visitor-d10aa5', { colorway: 'sage', hat: true, wear: 0.3 }); player.add(hero.group); playerRig = hero.rig; } catch (e) { console.warn('hero fail', e); }
    try {
      const bear = await loadCharacter('black-bear-adbdc7', { coat: '#f6f3fb', flank: '#e7e2f0', points: '#d9d3e6', muzzle: '#ffe3d6', inner: '#d6cfe2', dark: '#4a4458', withers: 0.9 }, 0.4);
      momo.add(bear.group); momoRig = bear.rig;
    } catch (e) { console.warn('momo fail', e); }
    player.position.set(state.pos.x, 0, state.pos.z); scene.add(player);
    lanternLight = new THREE.PointLight(0xffe2a8, 0, 26, 1.5); lanternLight.position.set(0, 2.2, 0.3); player.add(lanternLight);
    momo.position.set(state.pos.x + 1.2, 0, state.pos.z + 1.2); scene.add(momo);
  }
  onProgress(++n / total); onProgress(++n / total);
  try {
    haruObj = await loadCharacter('grandmother-in-a-rebozo-4d5190', { vigil: 'dawn' }); haruRig = haruObj.rig;
    place(haruObj.group, STAGE1.haru.x, STAGE1.haru.z, faceTo(STAGE1.haru, STAGE1.campfire));
    addBlocker(STAGE1.haru.x, STAGE1.haru.z, 0.6);
    interactables.push({ kind: 'haru', x: STAGE1.haru.x, z: STAGE1.haru.z, r: 2.8, label: '👵 하루 할머니와 이야기', act: talkHaru });
  } catch (e) { console.warn('haru fail', e); }
  onProgress(++n / total);
  addMomoInt();

  const bridge = clone('bridge');
  const bb = new THREE.Box3().setFromObject(bridge); const bw = bb.max.x - bb.min.x, bd = bb.max.z - bb.min.z;
  if (bw > bd) bridge.rotation.y = Math.PI / 2;
  bridge.scale.multiplyScalar((STAGE1.stream.width + 2.2) / Math.max(bw, bd));
  place(bridge, STAGE1.bridge.x, STAGE1.stream.z, bridge.rotation.y);
  // 다리 위를 걸을 때 캐릭터 높이를 다리 바닥에 맞춘다 (레이캐스트)
  const bridgeMeshes = []; bridge.traverse((o) => { if (o.isMesh) bridgeMeshes.push(o); });
  const rc = new THREE.Raycaster(), down = new THREE.Vector3(0, -1, 0), org = new THREE.Vector3();
  bridge.updateMatrixWorld(true);
  let deckY = 0;
  for (const dz of [-1.8, -1.2, -0.6, 0.3, 0.9, 1.5, 2.1]) for (const dx of [-0.4, 0, 0.4]) { rc.set(new THREE.Vector3(STAGE1.bridge.x + dx, 12, STAGE1.stream.z + dz), down); for (const h of rc.intersectObjects(bridgeMeshes, false)) deckY = Math.max(deckY, h.point.y); }
  const deckHalf = 2.9, rampLen = 1.7;
  const bridgeBase = () => {
    // 다리 바닥(deckY)은 평평하고, 입구·출구 1.7m는 완만한 경사로 오르내린다
    if (!deckY || Math.abs(player.position.x - STAGE1.bridge.x) > 1.3) return 0;
    const dz = Math.abs(player.position.z - STAGE1.stream.z);
    return dz <= deckHalf ? deckY : dz < deckHalf + rampLen ? deckY * (1 - (dz - deckHalf) / rampLen) : 0;
  };

  const camp = place(clone('camp'), STAGE1.campfire.x, STAGE1.campfire.z); camp.scale.multiplyScalar(2);
  campfireLight = new THREE.PointLight(0xffa24a, 6, 14, 1.6); campfireLight.position.set(STAGE1.campfire.x, 1.3, STAGE1.campfire.z); stageRoot.add(campfireLight);
  addBlocker(STAGE1.campfire.x, STAGE1.campfire.z, 1.0);
  interactables.push({ kind: 'camp', x: STAGE1.campfire.x, z: STAGE1.campfire.z, r: 3.2, label: '🔥 모닥불 (쉬기·저장·장작)', act: openCamp });

  STAGE1.trees.forEach((t, i) => {
    const o = place(clone(t.k), t.x, t.z, t.ry); o.scale.multiplyScalar(t.s);
    addBlocker(t.x, t.z, 0.7 * t.s);
    makeFadable(o, t.x, t.z, (t.k === 'fir' ? 2.4 : 1.4) * t.s);
    treeObjs[i] = { obj: o, shake: 0 };
    if (!t.edge) interactables.push({ kind: 'tree', x: t.x, z: t.z, r: 2.3, pri: 1.5, label: () => (state.shaken[i] === state.day ? '🌲 오늘은 더 떨어질 게 없어요' : '🌲 나무 흔들기 (🪵)'), act: () => shakeTree(i) });
  });
  STAGE1.flowers.forEach((f, i) => {
    const o = place(clone(f.k), f.x, f.z, rng() * 6.28); o.scale.multiplyScalar(2.6);
    if (state.picked.includes('f' + i)) o.visible = false;
    interactables.push({ kind: 'flower', x: f.x, z: f.z, r: 1.6, rf: () => 1.6 + state.grow.forage * 0.25, obj: o, label: '🌼 꽃 줍기', act: () => pickFlower(i, o) });
  });
  STAGE1.mushrooms.forEach((m, i) => {
    const o = place(clone('glow'), m.x, m.z, rng() * 6.28); o.scale.multiplyScalar(2.2);
    const l = new THREE.PointLight(0x9bffd8, 1.2, 4); l.position.set(m.x, 0.6, m.z); stageRoot.add(l); o.userData.light = l;
    if (state.picked.includes('m' + i)) { o.visible = false; l.visible = false; }
    interactables.push({ kind: 'mush', x: m.x, z: m.z, r: 1.7, obj: o, label: '🍄 빛나는 버섯 줍기', act: () => pickMush(i, o) });
  });
  STAGE1.shrooms.forEach((m) => place(clone('mush'), m.x, m.z, m.ry).scale.multiplyScalar(2.4));

  for (const key of ['shelter', 'market']) {
    const pos = STAGE1.plots[key];
    const grp = new THREE.Group(); grp.position.set(pos.x, 0, pos.z);
    const ring = new THREE.Mesh(new THREE.RingGeometry(1.7, 2.1, 40), new THREE.MeshBasicMaterial({ color: 0xffe08a, transparent: true, opacity: 0.8, side: THREE.DoubleSide }));
    ring.rotation.x = -Math.PI / 2; ring.position.y = 0.06;
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.08, 1.4, 8), new THREE.MeshLambertMaterial({ color: 0x8a5a2c })); post.position.y = 0.7;
    const flag = new THREE.Mesh(new THREE.PlaneGeometry(0.7, 0.4), new THREE.MeshLambertMaterial({ color: 0xffcf4a, side: THREE.DoubleSide })); flag.position.set(0.38, 1.2, 0);
    const marker = new THREE.Group(); marker.add(ring, post, flag);
    const building = clone(key === 'shelter' ? 'cottage' : 'cart'); building.rotation.y = faceTo(pos, STAGE1.campfire);
    grp.add(marker, building); stageRoot.add(grp);
    if (key === 'shelter') makeFadable(building, pos.x, pos.z, 3.8, () => state.built.shelter);
    plotObjs[key] = { marker, building, ring, block: null };
    interactables.push({ kind: 'plot', x: pos.x, z: pos.z, r: key === 'shelter' ? 4.6 : 3.2, label: () => (state.built[key] ? `${PLOT_NAME[key]} 열기` : `🔨 ${PLOT_NAME[key]} 건설 터`), act: () => openPlot(key) });
  }
  applyBuilt();

  rabbit = place(clone('rabbit'), rabbitPos.x, rabbitPos.z, 0.6); rabbit.scale.multiplyScalar(1.5);
  rabbitBlock = addBlocker(rabbitPos.x, rabbitPos.z, 0.6);
  rabbitInt = { kind: 'rabbit', x: rabbitPos.x, z: rabbitPos.z, r: 2.6, label: '🐰 보리에게 말 걸기', act: talkRabbit };
  interactables.push(rabbitInt);
  if (state.resident.rabbit) placeRabbitAtHome();

  const g = new THREE.Group();
  ember = new THREE.Mesh(new THREE.IcosahedronGeometry(0.28, 1), new THREE.MeshBasicMaterial({ color: 0xfff0a0 })); ember.position.y = 1.4; g.add(ember);
  const lan = clone('lantern'); lan.scale.multiplyScalar(2); g.add(lan);
  place(g, STAGE1.ember.x, STAGE1.ember.z);
  emberLight = new THREE.PointLight(0xffe08a, 0, 14); emberLight.position.set(STAGE1.ember.x, 1.5, STAGE1.ember.z); stageRoot.add(emberLight);
  interactables.push({ kind: 'ember', x: STAGE1.ember.x, z: STAGE1.ember.z, r: 2.6, label: '✨ 반딧불 불씨 받기', act: takeEmber });
  if (state.emberTaken) ember.visible = false;

  const N = 90, pos = new Float32Array(N * 3);
  for (let i = 0; i < N; i++) { pos[i * 3] = (rng() - 0.5) * 70; pos[i * 3 + 1] = 0.5 + rng() * 3; pos[i * 3 + 2] = (rng() - 0.5) * 80; }
  const fg = new THREE.BufferGeometry(); fg.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  fireflies = new THREE.Points(fg, new THREE.PointsMaterial({ color: 0xfff3a0, size: 0.25, transparent: true, opacity: 0.9, depthWrite: false }));
  stageRoot.add(fireflies);

  const gx = STAGE1.ember.x + 4, gz = STAGE1.ember.z - 4;
  place(clone('sign'), gx, gz, 0.3); addBlocker(gx, gz, 0.5);
  interactables.push({ kind: 'gate', x: gx, z: gz, r: 2.8, label: '🧭 이정표: 초록 언덕 마을 (2장)', act: () => { if (!state.stageClear) toast('🧭 "초록 언덕 마을 →" 먼저 이 숲의 불씨를 밝혀 보자. (테스트: 지도책 → 지도 탭에서 바로 이동)'); else loadStage('2'); } });

  addExtras(engine, '1', { board: { x: 5.8, z: 21 }, shards: [{ x: -30, z: 18, idx: 0 }, { x: 26, z: -4, idx: 1 }, { x: -26, z: -14, idx: 2 }, { x: 14, z: -34, idx: 3 }, { x: 6.5, z: -4.6, idx: 4 }] });
  const stage1Step = (dt, t, dark) => {
    if (haruRig) animateHuman(haruRig, 0, 0, t + 1.3);
    const rd = Math.hypot(player.position.x - rabbitPos.x, player.position.z - rabbitPos.z);
    if (rd < 9) { let a = faceTo(rabbitPos, player.position) - rabbit.rotation.y; a = Math.atan2(Math.sin(a), Math.cos(a)); rabbit.rotation.y += a * Math.min(1, dt * 4); }
    rabbit.position.y = Math.max(0, Math.sin(t * 2.4)) * 0.03;
    ember.rotation.y = t; ember.position.y = 1.5 + Math.sin(t * 2) * 0.12;
    const on = state.questStep >= 2 && !state.emberTaken;
    emberLight.intensity += ((on ? 9 + dark * 8 : 1.5) - emberLight.intensity) * Math.min(1, dt * 2);
    ember.material.color.set(on ? 0xfff0a0 : 0x8a8672);
    for (const key of ['shelter', 'market']) { const o = plotObjs[key]; if (o && o.marker.visible) o.ring.material.opacity = 0.55 + Math.sin(t * 3) * 0.25; }
    const fp = fireflies.geometry.attributes.position;
    for (let i = 0; i < fp.count; i++) { fp.setY(i, fp.getY(i) + Math.sin(t * 1.3 + i) * 0.003); fp.setX(i, fp.getX(i) + Math.cos(t * 0.8 + i * 1.7) * 0.004); }
    fp.needsUpdate = true; fireflies.material.opacity = 0.25 + dark * 0.75; fireflies.material.size = 0.2 + dark * 0.18;
  };
  W = {
    id: '1', name: '아침 안개 숲', half: STAGE1.half, camTrees: STAGE1.trees, fire: STAGE1.campfire,
    save: { x: STAGE1.campfire.x + 2.4, z: STAGE1.campfire.z + 2.4 }, spawn: { x: STAGE1.start.x, z: STAGE1.start.z },
    extraCollide: (x, z) => { const sz = STAGE1.stream.z, hw = STAGE1.stream.width / 2 + 0.2; return !(Math.abs(z - sz) < hw && Math.abs(x - STAGE1.bridge.x) > 1.3); },
    onStep: stage1Step, questLines: stage1Quests, baseY: bridgeBase,
    bridgeProbe: (x, z) => { bridge.updateMatrixWorld(true); rc.set(new THREE.Vector3(x, 12, z), down); return rc.intersectObjects(bridgeMeshes, false).map((h) => +h.point.y.toFixed(2)); },
  };
}
function addMomoInt() { interactables.push({ kind: 'momo', follow: momo, x: 0, z: 0, r: 1.9, pri: 2.6, label: '🐻 모모와 놀기', act: openMomo }); }
function applyBuilt() {
  for (const key of ['shelter', 'market']) {
    const o = plotObjs[key]; if (!o) continue;
    const done = state.built[key]; o.marker.visible = !done; o.building.visible = done;
    if (done && !o.block) { o.block = addBlocker(STAGE1.plots[key].x, STAGE1.plots[key].z, key === 'shelter' ? 2.7 : 1.3); pushOut(o.block); }
  }
}
function placeRabbitAtHome() {
  const p = STAGE1.plots.shelter; rabbitPos.x = p.x + 3.4; rabbitPos.z = p.z - 0.6;
  rabbit.position.set(rabbitPos.x, 0, rabbitPos.z);
  rabbitBlock.x = rabbitPos.x; rabbitBlock.z = rabbitPos.z; rabbitInt.x = rabbitPos.x; rabbitInt.z = rabbitPos.z;
}

// ---------- 대화 / 토스트 ----------
let dlgOpen = false, dlgLines = [], dlgIdx = 0, dlgDone = null, menuOpen = false, inPrologue = false;
const sub = (l) => l.replaceAll('{name}', state.name);
function say(who, lines, done) { dlgLines = lines.map(sub); dlgLines.who = who; dlgIdx = 0; dlgDone = done; dlgOpen = true; showLine(); }
function showLine() {
  const d = $('dlg'); d.style.display = 'block'; $('hotbar').classList.add('hide');
  d.innerHTML = `<b>${dlgLines.who}</b>${dlgLines[dlgIdx]}<small>${dlgIdx < dlgLines.length - 1 ? '▶ E / 탭' : '확인 E / 탭'}</small>`;
}
function advance() {
  if (!dlgOpen) return false;
  Sound.sfx.blip(); dlgIdx++;
  if (dlgIdx >= dlgLines.length) { dlgOpen = false; $('dlg').style.display = 'none'; $('hotbar').classList.remove('hide'); const f = dlgDone; dlgDone = null; f && f(); }
  else showLine();
  return true;
}
let toastT;
function toast(t) { const e = $('toast'); e.textContent = t; e.classList.add('on'); clearTimeout(toastT); toastT = setTimeout(() => e.classList.remove('on'), 2600); }

// ---------- 메뉴(간단 선택창) ----------
function openMenu(title, desc, rows) {
  const m = $('menu'); m.innerHTML = '';
  const h = document.createElement('h3'); h.textContent = title; m.appendChild(h);
  const p = document.createElement('p'); p.textContent = desc; m.appendChild(p);
  rows.forEach((r) => { const b = document.createElement('button'); b.textContent = r.label; b.disabled = !!r.disabled; b.onclick = r.run; m.appendChild(b); });
  const c = document.createElement('button'); c.className = 'close'; c.textContent = '닫기'; c.onclick = closeMenu; m.appendChild(c);
  m.style.display = 'block'; menuOpen = true;
}
function closeMenu() { $('menu').style.display = 'none'; $('book').classList.remove('on'); menuOpen = false; panelKind = null; }

// ---------- 훈련 ----------
function setFlag(k) { if (!state.flags[k]) { state.flags[k] = true; trainTick(); } }
let trainBusy = false;
function trainTick() {
  if (trainBusy) return; trainBusy = true; let changed = false;
  for (const s of TRAIN) {
    if (state.train.includes(s.id) || !s.done(state)) continue;
    changed = true; state.train.push(s.id); state.coins += TRAIN_REWARD; Sound.sfx.quest();
    toast(`🎓 훈련 완료: ${s.t} (+${TRAIN_REWARD}🪙)`); gainXp(XP_GAIN.train);
    if (state.train.length === TRAIN.length) graduate();
  }
  trainBusy = false; if (changed) refreshHud();
}
function graduate() {
  if (state.graduated) return; state.graduated = true;
  const go = () => {
    if (dlgOpen || menuOpen) { setTimeout(go, 1200); return; }
    say('모모', ['짝짝짝! {name}, 훈련 수첩이 전부 채워졌어!', '걷고, 줍고, 쉬고, 스킬까지… 이제 어엿한 수습 졸업이야. (🪙 +30)', '남은 건 이 숲의 불씨. 그리고 천천히, 마을 만들기!'], () => {
      state.coins += TRAIN_GRAD; Sound.sfx.clear(); addCodex('training'); gainXp(XP_GAIN.grad); refreshHud();
    });
  };
  setTimeout(go, 1800);
}

// ---------- 도감 ----------
const codexCount = () => CODEX.filter((c) => state.codex[c.id]).length;
function addCodex(id, n = 1) {
  const first = !state.codex[id]; state.codex[id] = (state.codex[id] || 0) + n;
  if (!first) return;
  const e = CODEX.find((c) => c.id === id); Sound.sfx.quest(); toast(`📖 도감 등록: ${e ? e.name : id}`); gainXp(XP_GAIN.codex);
  const cnt = codexCount();
  for (const m of CODEX_MILES) if (cnt >= m.n && !state.codexClaimed.includes(m.n)) {
    state.codexClaimed.push(m.n); state.coins += m.coins; setTimeout(() => toast(`🎁 도감 ${m.n}종 달성! 🪙 +${m.coins}`), 1600);
  }
  refreshHud();
}

// ---------- 퀘스트 목록 / HUD ----------
let questMain = null, lastQuestHtml = '';
function stage1Quests() {
  const L = [], R = rabbitPos;
  if (!state.metHaru) L.push({ t: '🔥 모닥불 옆 하루 할머니에게 인사하기', x: STAGE1.haru.x, z: STAGE1.haru.z, main: true });
  else if (state.questStep === 0) L.push({ t: '🐰 시냇물 건너편의 토끼를 찾아가 보자.', x: R.x, z: R.z, main: true });
  else if (state.questStep === 1) L.push(state.mush >= 3 ? { t: '🐰 버섯 3개를 보리에게 가져가자', x: R.x, z: R.z, main: true } : { t: `🍄 빛나는 버섯 모으기 (${state.mush}/3)`, main: true });
  else if (!state.emberTaken) L.push({ t: '🔥 숲 끝의 등불에서 반딧불 불씨를 받아오자.', x: STAGE1.ember.x, z: STAGE1.ember.z, main: true });
  else L.push({ t: '✨ 1장 완료! 북쪽 이정표에서 2장으로 갈 수 있어요.', x: STAGE1.ember.x + 4, z: STAGE1.ember.z - 4, main: true });
  if (state.metHaru) {
    if (!state.sq.woodDone) L.push({ t: `🔥 하루의 심부름: 모닥불에 장작 넣기 (${state.sq.wood}/2)` });
    if (!state.sq.flowerDone) L.push({ t: `🌼 하루의 심부름: 꽃 3송이 건네기 (${Math.min(3, state.inv.flower)}/3)` });
    if (!state.sq.petDone) L.push({ t: `🐻 모모와 친해지기 (${state.sq.pet}/3)` });
    if (!state.built.shelter) L.push({ t: `🏠 쉼터 오두막 짓기 ${costText(COST.shelter)}` });
    else if (!state.built.market) L.push({ t: `🛒 장터 가판 짓기 ${costText(COST.market)}` });
    else if (state.questStep >= 2 && !state.resident.rabbit) L.push({ t: '🐰 보리에게 쉼터로 이사 오자고 말해보자' });
  }
  return L;
}
function questLines() {
  const L = [], touch = isTouch();
  const cur = TRAIN.find((s) => !state.train.includes(s.id));
  if (cur) L.push({ t: `🎓 훈련 ${state.train.length + 1}/${TRAIN.length}: ${cur.t} — ${touch ? cur.touch : cur.hint}`, train: true });
  if (W && W.questLines) L.push(...W.questLines());
  L.push(...extraLines(state, currentStage.replace('c', '')));
  if (state.sp > 0) L.push({ t: `⭐ 성장 포인트 ${state.sp}개가 있어요 (I → 성장)` });
  return L;
}
function renderQuest() {
  const lines = questLines().slice(0, 6), m = questLines().find((l) => l.main && l.x !== undefined);
  questMain = m || null;
  let d = ''; if (m) d = ` · ${Math.round(Math.hypot(player.position.x - m.x, player.position.z - m.z))}m`;
  const html = lines.map((l) => (l.train ? `<span style="color:#2b7a4b">${l.t}</span>` : l.main ? l.t + d : `<span style="opacity:.82">${l.t}</span>`)).join('<br>');
  if (html !== lastQuestHtml) { $('quest').innerHTML = html; lastQuestHtml = html; }
}
function refreshHud() {
  $('p-lv').textContent = `⭐ Lv.${state.lv}${state.sp ? ` (+${state.sp})` : ''}`;
  $('xpbar').firstElementChild.style.width = state.lv >= LV_MAX ? '100%' : `${state.xp / XP_NEED(state.lv) * 100}%`;
  $('p-day').textContent = `📅 ${state.day}일차`;
  $('p-coin').textContent = `🪙 ${state.coins}`;
  $('p-wood').textContent = `🪵 ${state.inv.wood}`;
  $('p-flower').textContent = `🌼 ${state.inv.flower}`;
  $('p-bag').textContent = `🎒 ${bagUsed()}/${state.bag}`;
  $('p-mush').textContent = `🍄 ${state.mush}/3`; $('p-mush').style.display = state.questStep === 1 ? '' : 'none';
  $('p-save').textContent = state.savedAt ? `💾 ${state.savedAt}` : '💾 저장 없음';
  $('p-view').textContent = `🎥 ${VIEWS[viewMode].name}`;
  renderQuest(); renderHotbar();
  if (panelKind) openPanel(panelKind, panelTab, true);
}

// ---------- 핫바 / 스킬 ----------
let lanternOn = false, whistleCdLeft = 0, lastHotKey = '';
function renderHotbar() {
  const key = JSON.stringify([state.hotbar, lanternOn, Math.ceil(whistleCdLeft)]);
  if (key === lastHotKey) return; lastHotKey = key;
  $('hotbar').innerHTML = state.hotbar.map((id, i) => {
    if (!id) return `<div class="slot empty" data-i="${i}"><b>${i + 1}</b>비움</div>`;
    const sk = SKILLS[id], cd = id === 'whistle' && whistleCdLeft > 0 ? `<span class="cd">${Math.ceil(whistleCdLeft)}</span>` : '';
    return `<div class="slot ${id === 'lantern' && lanternOn ? 'on' : ''}" data-i="${i}"><b>${i + 1}</b>${sk.ic}${cd}</div>`;
  }).join('');
  $('hotbar').querySelectorAll('.slot').forEach((el) => el.addEventListener('pointerdown', (e) => { e.stopPropagation(); useSkill(+el.dataset.i); }));
}
function useSkill(i) {
  if (!started || dlgOpen || menuOpen) return;
  const id = state.hotbar[i];
  if (!id) { toast('빈 슬롯이에요. 인벤토리 → 장비·스킬에서 장착해요.'); return; }
  if (id === 'lantern') toggleLantern(); else if (id === 'whistle') castWhistle();
  setFlag('skill');
}
function toggleLantern() {
  if (!state.skills.lantern) { toast('아직 손전등이 없어요.'); return; }
  lanternOn = !lanternOn; toast(lanternOn ? '🔦 손전등을 켰어요' : '🔦 손전등을 껐어요'); Sound.sfx.blip(); renderHotbar();
}
const beams = [];
function addBeam(x, z, color, big) {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(big ? 0.28 : 0.14, big ? 0.28 : 0.14, 18, 10, 1, true), new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.55, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  m.position.set(x, 9, z); scene.add(m); beams.push({ m, life: 12 });
}
let momoHop = 0;
function castWhistle() {
  if (!state.skills.whistle) { toast('아직 휘파람을 몰라요.'); return; }
  if (whistleCdLeft > 0) { toast(`🎵 휘파람 쿨타임 ${Math.ceil(whistleCdLeft)}초`); return; }
  whistleCdLeft = whistleCd(); Sound.sfx.whistle(); momoHop = 0.6;
  const range = whistleRange(); let n = 0;
  for (const it of interactables) {
    if (it.kind !== 'flower' && it.kind !== 'mush' && it.kind !== 'shard') continue;
    if (it.obj && !it.obj.visible) continue; if (it.kind === 'mush' && state.questStep < 1) continue;
    if (Math.hypot(player.position.x - it.x, player.position.z - it.z) > range) continue;
    addBeam(it.x, it.z, it.kind === 'mush' ? 0x9bffd8 : it.kind === 'shard' ? 0xffd24a : 0xfff3a0, false); n++;
  }
  if (questMain) addBeam(questMain.x, questMain.z, 0xffffff, true);
  toast(n ? `🎵 모모가 ${n}곳을 찾았어요!` : '🎵 근처엔 아무것도 없어요. 조금 더 걸어 볼까?'); renderHotbar();
}

// ---------- 지도책 / 인벤토리 / 설정 패널 ----------
let panelKind = null, panelTab = '';
const PANEL_TABS = {
  book: [['map', '🗺️ 지도'], ['codex', '📖 도감'], ['town', '🏘️ 마을'], ['train', '🎓 훈련']],
  inv: [['bag', '🎒 소지품'], ['gear', '🛠️ 장비·스킬'], ['grow', '🌱 성장']],
  set: [['set', '⚙️ 설정']],
};
function togglePanel(kind) {
  if (panelKind === kind) { closeMenu(); return; }
  if (!started || dlgOpen || (menuOpen && !panelKind)) return;
  openPanel(kind, kind === panelKind ? panelTab : PANEL_TABS[kind][0][0]);
}
const lastTab = { book: 'map', inv: 'bag', set: 'set' };
function openPanel(kind, tab, keep) {
  tab = tab || lastTab[kind]; lastTab[kind] = tab;
  const b = $('book'); const scroll = keep ? b.querySelector('.body')?.scrollTop : 0;
  panelKind = kind; panelTab = tab;
  const tabs = PANEL_TABS[kind];
  let html = '<div class="tabs">' + tabs.map(([k, l]) => `<button data-tab="${k}" class="${k === tab ? 'sel' : ''}">${l}</button>`).join('') + '</div><div class="body">';
  html += ({ map: renderMap, codex: renderCodex, town: renderTown, train: renderTrain, bag: renderBag, gear: renderGear, grow: renderGrow, set: renderSet })[tab]();
  html += '</div><button class="closebtn">닫기 (Esc)</button>';
  b.innerHTML = html;
  if (scroll) b.querySelector('.body').scrollTop = scroll;
  b.classList.add('on'); menuOpen = true;
  if (!keep) { if (kind === 'book') setFlag('book'); if (kind === 'inv') setFlag('inv'); if (kind === 'set') setFlag('settings'); }
}
const check = (ok) => (ok ? '✅' : '⬜');
function renderMap() {
  const got = (state.emberTaken ? 1 : 0) + (state.s2.ember ? 1 : 0);
  const embers = Array.from({ length: 5 }, (_, i) => (i < got ? '🔥' : '⚪')).join('');
  const S = state.s2;
  const goBtn = (n, label) => `<div class="btns"><button class="btn ${String(n) === currentStage || (n === 2 && currentStage === '2c') ? 'ghost' : ''}" data-act="goto" data-a="${n}" ${String(n) === currentStage ? 'disabled' : ''}>${label}</button></div>`;
  let h = `<h4>쉼표 불씨 ${got}/5</h4><div class="embers">${embers}</div>`;
  for (const si of STAGE_INFO) {
    const here = (si.n === 1 && currentStage === '1') || (si.n === 2 && (currentStage === '2' || currentStage === '2c'));
    if (si.n === 1) h += `<div class="stage ${here ? 'cur' : ''}"><b>${si.n}장 · ${si.name}</b> ${state.stageClear ? '— 클리어 ✨' : '— 진행 중'}<br><small>${si.note}</small><br>
      ${check(state.metHaru)} 하루 할머니에게 인사 · ${check(state.questStep >= 2)} 보리의 버섯 부탁 · ${check(state.emberTaken)} 불씨<br>${check(state.sq.woodDone)} 장작 · ${check(state.sq.flowerDone)} 꽃다발 · ${check(state.sq.petDone)} 모모와 친해지기<br>
      ${check(state.built.shelter)} 쉼터 · ${check(state.built.market)} 장터 · ${check(state.resident.rabbit)} 보리 이주 · ${check(state.graduated)} 훈련 수료${goBtn(1, '🚪 1장으로 이동')}</div>`;
    else if (si.n === 2) h += `<div class="stage ${here ? 'cur' : ''}"><b>${si.n}장 · ${si.name}</b> ${S.cleared ? '— 클리어 ✨' : '— 진행 중'}<br><small>${si.note}</small><br>
      ${check(S.seedGiven)} 두리의 씨앗 · ${check(S.harvested >= 3)} 밀 3개 수확 · ${check(S.windRepaired)} 풍차 수리 · ${check(S.ember)} 불씨<br>
      ${check(S.letters.done)} 편지 배달 · ${check(S.kite.done)} 다래의 연 · ${check(S.hermitDone)} 금빛 알 3개 · ${check(S.cave.chest)} 지하 유적 보물${goBtn(2, state.stageClear ? '🚪 2장으로 이동' : '🧪 2장으로 바로 이동 (테스트)')}</div>`;
    else if (si.n === 3) h += `<div class="stage ${currentStage.startsWith('3') ? 'cur' : ''}"><b>${si.n}장 · ${si.name}</b> ${state.s3.cleared ? '— 클리어 ✨' : '— 진행 중'}<br><small>${si.note}</small><br>
      ${check(state.s3.taught)} 강태의 낚시 수업 · ${check(state.s3.anglerDone)} 물고기 3마리 · ${check(state.s3.boatFixed)} 배 수리 · ${check(state.s3.pearlsGiven)} 진주 3개 · ${check(state.s3.ember)} 불씨<br>
      물고기 도감 ${Object.values(state.s3.species).filter((n) => n > 0).length}/5${goBtn(3, state.s2.cleared ? '🚪 3장으로 이동' : '🧪 3장으로 바로 이동 (테스트)')}</div>`;
    else h += `<div class="stage lock">🔒 <b>${si.n}장 · ${si.name}</b> — 준비 중<br><small>${si.note}</small></div>`;
  }
  return h;
}
function renderCodex() {
  const have_ = codexCount(), total = CODEX.length, next = CODEX_MILES.find((m) => !state.codexClaimed.includes(m.n));
  let h = `<h4>도감 ${have_}/${total} (${Math.round(have_ / total * 100)}%)</h4><div class="prog"><i style="width:${have_ / total * 100}%"></i></div>`;
  h += `<small style="color:#8a7a52;display:block;margin-bottom:8px">${next ? `${next.n}종 달성 보상: 🪙 ${next.coins}` : '모든 도감 보상을 받았어요!'}</small>`;
  for (const cat of ['친구', '식물', '생물', '이야기']) {
    h += `<h4>${cat}</h4>`;
    for (const c of CODEX.filter((x) => x.cat === cat)) {
      const n = state.codex[c.id];
      h += n ? `<div class="row"><span class="ic">${c.ic}</span><div><b>${c.name}</b>${cat === '식물' ? ` <small style="display:inline">· ${n}번 만남</small>` : cat === '생물' ? ` <small style="display:inline">· ${n}마리 낚음</small>` : ''}<small>${c.desc}</small></div></div>`
        : `<div class="row lock"><span class="ic">❓</span><div><b>???</b><small>아직 만나지 못했어요.</small></div></div>`;
    }
  }
  return h;
}
function renderTown() {
  let h = `<h4>쉼표 마을 · ${state.day}일차</h4><div class="row"><span class="ic">🪙</span><div><b>코인 ${state.coins}</b><small>가방 ${bagUsed()}/${state.bag} · 창고 🪵${state.store.wood} 🌼${state.store.flower}</small></div></div><h4>건물</h4>`;
  for (const k of ['shelter', 'market']) h += state.built[k]
    ? `<div class="row"><span class="ic">${k === 'shelter' ? '🏠' : '🛒'}</span><div><b>${PLOT_NAME[k]}</b><small>건설 완료</small></div></div>`
    : `<div class="row lock"><span class="ic">🔨</span><div><b>${PLOT_NAME[k]}</b><small>건설 전 · 필요: ${costText(COST[k])}</small></div></div>`;
  h += '<h4>주민</h4>';
  const bl = boliLv(), out = BOLI_OUT[bl - 1];
  h += state.resident.rabbit
    ? `<div class="row"><span class="ic">🐰</span><div><b>보리 Lv.${bl} — 정찰·채집</b><small>하루 간식 ${WAGE.rabbit}🪙 · 쉴 때마다 꽃 ${out.flower}, 나무 ${out.wood}을 창고에 둬요</small></div></div>`
    : `<div class="row lock"><span class="ic">🏠</span><div><b>빈 자리</b><small>쉼터를 짓고 이웃을 초대해 보세요.</small></div></div>`;
  return h;
}
function renderTrain() {
  const touch = isTouch();
  let h = `<h4>🎓 수습 여행자 훈련 ${state.train.length}/${TRAIN.length}</h4><div class="prog"><i style="width:${state.train.length / TRAIN.length * 100}%"></i></div>
    <small style="color:#8a7a52;display:block;margin-bottom:8px">순서는 상관없어요. 하나 끝낼 때마다 🪙${TRAIN_REWARD}과 경험치를 받고, 전부 끝내면 🪙${TRAIN_GRAD}와 수료증을 줘요.</small>`;
  for (const s of TRAIN) {
    const ok = state.train.includes(s.id);
    h += `<div class="row ${ok ? '' : 'lock'}" style="opacity:${ok ? 1 : 0.85}"><span class="ic">${ok ? '✅' : '⬜'}</span><div><b>${s.t}</b><small>${touch ? s.touch : s.hint}</small></div></div>`;
  }
  return h;
}
function renderBag() {
  const items = Object.entries(state.inv).flatMap(([k, n]) => Array(n).fill(ICON[k]));
  let cells = ''; for (let i = 0; i < state.bag; i++) cells += `<div class="cell ${items[i] ? '' : 'empty'}">${items[i] || ''}</div>`;
  const key = ['📖 지도책', ...(state.skills.lantern ? ['🔦 손전등'] : []), ...SHOP.filter((s) => state.items[s.id]).map((s) => `${s.ic} ${s.name}`)];
  return `<h4>가방 ${bagUsed()}/${state.bag}</h4><div class="grid">${cells}</div>
    <div class="row"><span class="ic">📦</span><div><b>마을 창고</b><small>${Object.entries(state.store).filter(([, n]) => n).map(([k, n]) => `${ICON[k]}${n}`).join(' ') || '비어 있음'} (쉼터에서 가방으로 옮길 수 있어요)</small></div></div>
    <div class="row"><span class="ic">🧰</span><div><b>중요한 물건</b><small>${key.join(' · ')}</small></div></div>
    <div class="row"><span class="ic">🪙</span><div><b>코인 ${state.coins}</b><small>장터에서 물건을 팔거나 도구를 살 수 있어요.</small></div></div>`;
}
function renderGear() {
  let h = '<h4>장비</h4>';
  for (const slot of ['tool', 'shoes']) {
    const owned = SHOP.filter((s) => s.slot === slot && state.items[s.id]), eq = state.equip[slot];
    h += `<div class="stat"><span class="ic">${slot === 'tool' ? '🛠️' : '👞'}</span><div style="flex:1"><b>${SLOT_NAME[slot]}: ${eq ? SHOP.find((s) => s.id === eq).name : '맨손/기본'}</b>`;
    if (!owned.length) h += `<small style="display:block;color:#8a7a52">장터에서 살 수 있어요.</small>`;
    h += `<div class="btns">${owned.map((s) => `<button class="btn ${eq === s.id ? 'sel' : ''}" data-act="equip" data-a="${slot}" data-b="${eq === s.id ? '' : s.id}">${eq === s.id ? '해제' : '장착'} ${s.ic} ${s.name}</button>`).join('')}</div></div></div>`;
  }
  h += '<h4>스킬 · 핫바 (1·2·3 키)</h4>';
  h += `<div class="row">${state.hotbar.map((id, i) => `<div style="flex:1;text-align:center"><b>${i + 1}</b><br>${id ? SKILLS[id].ic : '·'}</div>`).join('')}</div>`;
  for (const [id, sk] of Object.entries(SKILLS)) {
    const learned = state.skills[id];
    h += `<div class="stat ${learned ? '' : 'lock'}" style="${learned ? '' : 'opacity:.55'}"><span class="ic">${learned ? sk.ic : '🔒'}</span><div style="flex:1"><b>${sk.name}</b>${sk.passive ? ' <small style="display:inline">패시브</small>' : ''}<small style="display:block;color:#7a6a3c">${sk.desc}</small>`;
    if (!learned) h += `<small style="display:block">얻는 방법: ${sk.learn}</small>`;
    else if (!sk.passive) h += `<div class="btns">${[0, 1, 2].map((i) => `<button class="btn ${state.hotbar[i] === id ? 'sel' : ''}" data-act="hot" data-a="${id}" data-b="${i}">${i + 1}칸</button>`).join('')}<button class="btn ghost" data-act="hotclear" data-a="${id}">빼기</button></div>`;
    h += '</div></div>';
  }
  return h;
}
function renderGrow() {
  const need = state.lv >= LV_MAX ? 0 : XP_NEED(state.lv);
  let h = `<div class="lvbox"><span class="big">Lv.${state.lv}</span><div style="flex:1"><div class="prog" style="margin:0 0 4px"><i style="width:${need ? state.xp / need * 100 : 100}%"></i></div><small style="color:#8a7a52">${need ? `경험치 ${state.xp}/${need}` : '최고 레벨!'} · 성장 포인트 <b>${state.sp}</b></small></div></div>
    <small style="color:#8a7a52;display:block;margin-bottom:8px">채집, 퀘스트, 훈련, 도감, 건설, 휴식으로 경험치를 얻어요. 레벨이 오르면 포인트 1개를 받아요.</small>`;
  for (const [k, g] of Object.entries(GROWTH)) {
    const lv = state.grow[k];
    h += `<div class="stat"><span class="ic">${g.ic}</span><div style="flex:1"><b>${g.name}</b> <span class="pips">${'●'.repeat(lv)}${'○'.repeat(g.max - lv)}</span><small style="display:block;color:#7a6a3c">${g.desc}</small></div><button class="btn" data-act="grow" data-a="${k}" ${state.sp < 1 || lv >= g.max ? 'disabled' : ''}>+1</button></div>`;
  }
  const bl = bondLv(), nextB = BOND_AT[bl], bo = boliLv(), nextO = BOLI_AT[bo];
  h += `<h4>동료 육성</h4><div class="stat"><span class="ic">🐻</span><div style="flex:1"><b>모모 친밀도 Lv.${bl}</b> <span class="pips">${'●'.repeat(bl)}${'○'.repeat(5 - bl)}</span><small style="display:block;color:#7a6a3c">${BOND_PERK[bl - 1]}${nextB !== undefined ? ` · 다음(${nextB - state.bond}점 더): ${BOND_PERK[bl]}` : ' · 최고!'}</small><small style="display:block">쓰다듬기 +1 · 꽃 간식 +2 (모모 곁에서 E)</small></div></div>`;
  h += state.resident.rabbit
    ? `<div class="stat"><span class="ic">🐰</span><div style="flex:1"><b>보리 숙련도 Lv.${bo}</b> <span class="pips">${'●'.repeat(bo)}${'○'.repeat(4 - bo)}</span><small style="display:block;color:#7a6a3c">하루 생산: 꽃 ${BOLI_OUT[bo - 1].flower}, 나무 ${BOLI_OUT[bo - 1].wood}${nextO !== undefined ? ` · 다음 단계까지 ${nextO - state.boli.days}일 더 일하기` : ' · 최고!'}</small></div></div>`
    : `<div class="stat" style="opacity:.55"><span class="ic">🐰</span><div><b>보리</b><small style="display:block">이주시키면 일을 시키며 키울 수 있어요.</small></div></div>`;
  return h;
}
function renderSet() {
  const on = (v) => (v ? '켜짐' : '꺼짐');
  const rng = (key, min, max, step, label) => `<div class="set"><span>${label}</span><input type="range" min="${min}" max="${max}" step="${step}" value="${settings[key]}" data-range="${key}"><b id="v-${key}">${settings[key]}</b></div>`;
  return `<h4>소리 · 화면 · 조작</h4>
    ${rng('vol', 0, 1, 0.05, '🔊 소리 크기')}${rng('sens', 0.4, 2, 0.1, '🖱️ 시점 감도')}${rng('fov', 45, 85, 1, '🔭 시야각(FOV)')}
    <div class="set"><span>↕️ 시점 상하 반전</span><button class="btn ghost" data-act="tog" data-a="invertY">${on(settings.invertY)}</button></div>
    <div class="set"><span>🌲 그림자 (끄면 가벼워져요)</span><button class="btn ghost" data-act="tog" data-a="shadows">${on(settings.shadows)}</button></div>
    <div class="set"><span>💬 상호작용 안내 말풍선</span><button class="btn ghost" data-act="tog" data-a="hints">${on(settings.hints)}</button></div>
    <div class="set"><span>⏱️ 하루 길이</span><div class="btns">${[[0, '멈춤'], [5, '5분'], [10, '10분'], [20, '20분']].map(([m, l]) => `<button class="btn ${settings.dayMin === m ? 'sel' : 'ghost'}" data-act="day" data-a="${m}">${l}</button>`).join('')}</div></div>
    <div class="set"><span>🎥 시점 모드 (C)</span><div class="btns">${VIEW_ORDER.map((v) => `<button class="btn ${viewMode === v ? 'sel' : 'ghost'}" data-act="view" data-a="${v}">${VIEWS[v].name}</button>`).join('')}</div></div>
    <div class="set"><span>🕐 지금 시각</span><b>${timeSys.phase().icon} ${timeSys.phase().name} ${timeSys.clock()}</b></div>
    <h4 style="margin-top:14px">🧪 테스트 도구</h4>
    <div class="set"><span>빠른 이동</span><div class="btns">${[['1', '1장'], ['2', '2장'], ['3', '3장']].map(([n, l]) => `<button class="btn ghost" data-act="goto" data-a="${n}">${l}</button>`).join('')}</div></div>
    <div class="set"><span>시간 이동</span><div class="btns">${[[6.3, '새벽'], [10, '아침'], [13, '낮'], [18.2, '노을'], [23, '밤']].map(([h, l]) => `<button class="btn ghost" data-act="dev" data-a="t${h}">${l}</button>`).join('')}</div></div>
    <div class="set"><span>지급</span><div class="btns"><button class="btn ghost" data-act="dev" data-a="res">자원·코인</button><button class="btn ghost" data-act="dev" data-a="skills">스킬 전부</button><button class="btn ghost" data-act="dev" data-a="xp">경험치 +100</button></div></div>
    <div class="set"><span>🗑️ 저장 지우고 처음부터</span><button class="btn ghost" data-act="reset">초기화</button></div>`;
}
let resetArmed = false;
$('book').addEventListener('click', (e) => {
  const tab = e.target.closest('[data-tab]'); if (tab) { openPanel(panelKind, tab.dataset.tab); return; }
  if (e.target.closest('.closebtn')) { closeMenu(); return; }
  const t = e.target.closest('[data-act]'); if (!t || t.disabled) return;
  const a = t.dataset.a, b = t.dataset.b;
  switch (t.dataset.act) {
    case 'equip': state.equip[a] = b || null; Sound.sfx.blip(); toast(b ? `${SHOP.find((s) => s.id === b).name} 장착` : '장비 해제'); break;
    case 'hot': { const i = +b; state.hotbar = state.hotbar.map((x) => (x === a ? null : x)); state.hotbar[i] = a; Sound.sfx.blip(); toast(`${SKILLS[a].name}을(를) ${i + 1}번 칸에 장착`); trainTick(); break; }
    case 'hotclear': state.hotbar = state.hotbar.map((x) => (x === a ? null : x)); break;
    case 'grow': if (state.sp > 0 && state.grow[a] < GROWTH[a].max) { state.sp--; state.grow[a]++; stam = Math.min(stam + 15, maxStam()); Sound.sfx.quest(); toast(`${GROWTH[a].ic} ${GROWTH[a].name} +1`); } break;
    case 'tog': settings[a] = !settings[a]; if (a === 'shadows') sun.castShadow = settings.shadows; saveSettings(); break;
    case 'day': settings.dayMin = +a; timeSys.setDayMinutes(settings.dayMin); saveSettings(); break;
    case 'view': setView(a); break;
    case 'goto': closeMenu(); loadStage(a); return;
    case 'dev':
      if (a === 'res') { for (const [k, n] of Object.entries({ wood: 20, flower: 10, seed: 6, wheat: 6, bread: 2, ore: 4 })) state.store[k] += n; state.coins += 300; toast('🧪 창고에 자원을 넣고 🪙+300 지급 (쉼터 창고에서 가방으로 옮기거나 건설에 바로 사용)'); }
      else if (a === 'skills') { state.skills.lantern = state.skills.whistle = state.skills.climb = true; toast('🧪 스킬(손전등·휘파람·나무 오르기) 습득'); }
      else if (a === 'xp') gainXp(100);
      else if (a[0] === 't') { timeSys.hour = +a.slice(1); timeSys.apply(); toast(`🧪 시각 이동: ${timeSys.clock()}`); }
      break;
    case 'reset':
      if (!resetArmed) { resetArmed = true; toast('한 번 더 누르면 저장이 지워져요.'); setTimeout(() => (resetArmed = false), 3000); return; }
      try { localStorage.removeItem(SAVE_KEY); } catch {} location.reload(); return;
  }
  refreshHud();
});
$('book').addEventListener('input', (e) => {
  const k = e.target.dataset.range; if (!k) return;
  settings[k] = +e.target.value; $('v-' + k).textContent = settings[k];
  if (k === 'vol') Sound.setVolume(settings.vol);
  if (k === 'fov') { camera.fov = settings.fov; camera.updateProjectionMatrix(); }
  saveSettings();
});

// ---------- 게임 행동 ----------
function openCamp() {
  openMenu('🔥 모닥불', `따뜻한 불 옆이에요. ${timeSys.phase().icon} ${timeSys.phase().name} ${timeSys.clock()} · ${state.day}일차\n쉬면 다음 날 아침이 되고, 주민들이 일하고, 기록이 저장돼요.`, [
    { label: '🛌 쉬기 (저장 · 다음 날 아침)', run: rest },
    { label: '💾 저장만 하기', run: () => { writeSave(); Sound.sfx.save(); toast('💾 지도책에 저장했어요.'); closeMenu(); } },
    { label: `🪵 장작 넣기 (가방 🪵${state.inv.wood})`, disabled: !state.inv.wood, run: feedFire },
  ]);
}
let campFlare = 0;
function feedFire() {
  state.inv.wood--; state.sq.wood++; campFlare = 1.6; Sound.sfx.pick(); gainXp(2); toast('🔥 불길이 활활 살아났어요');
  if (state.sq.wood >= 2 && !state.sq.woodDone) {
    state.sq.woodDone = true; closeMenu();
    say('하루 할머니', ['오오, 불이 아주 좋구나. 땔감 넣는 손길이 따뜻한 사람이야.', '이건 내가 젊을 때 쓰던 손전등이라오. 어두운 숲길에 쓸모가 있을 게야. (🔦 손전등 스킬 습득!)', '인벤토리의 장비·스킬 탭에서 핫바에 꽂아 두게. 키는 1·2·3, 손전등은 F로도 켜져.'], () => {
      state.skills.lantern = true; state.coins += 15; gainXp(XP_GAIN.quest); Sound.sfx.quest(); refreshHud();
    });
  } else { refreshHud(); openCamp(); }
}
function rest() {
  closeMenu(); menuOpen = true; $('fade').style.opacity = 1;
  setTimeout(() => {
    timeSys.hour = 6.3; timeSys.apply(); state.day++;
    const lines = [`따뜻한 차를 마시며 푹 잤다. 아침이 밝았다. (${state.day}일차)`];
    if (state.resident.rabbit) {
      const wage = WAGE.rabbit;
      if (state.coins >= wage) {
        const bl0 = boliLv(), out = BOLI_OUT[bl0 - 1];
        state.coins -= wage; state.store.wood += out.wood; state.store.flower += out.flower; state.boli.days++;
        lines.push(`🐰 보리가 꽃 ${out.flower}송이와 나무 ${out.wood}개를 창고에 두고 갔어요. (간식비 -${wage}🪙)`);
        if (boliLv() > bl0) lines.push(`🐰 보리가 일에 익숙해졌어요! (숙련도 Lv.${boliLv()})`);
      } else lines.push('🐰 보리는 간식이 모자라 오늘은 쉬었어요. (코인이 필요해요)');
    }
    const bl = bondLv();
    if (bl >= 3) { const f = bl >= 5 ? 2 : 1, w = bl >= 5 ? 1 : 0; state.store.flower += f; state.store.wood += w; lines.push(`🐻 모모가 꽃 ${f}송이${w ? `와 나무 ${w}개` : ''}를 물어왔어요.`); }
    gainXp(XP_GAIN.rest); writeSave(); Sound.sfx.save(); lines.push('💾 여행 기록이 지도책에 저장되었어요.');
    $('fade').style.opacity = 0; menuOpen = false;
    setTimeout(() => say('아침', lines), 700);
  }, 950);
}
function shakeTree(i) {
  if (state.shaken[i] === state.day) { toast('🌲 오늘은 더 떨어질 게 없어요. 내일 다시!'); return; }
  const lucky = Math.random() < 0.18 + state.grow.forage * 0.08, n = (lucky ? 2 : 1) + (state.equip.tool === 'axe' ? 1 : 0);
  const got = addItem('wood', n); treeObjs[i].shake = 0.5; if (!got) return;
  state.shaken[i] = state.day; state.stat.shake++; Sound.sfx.pick(); gainXp(XP_GAIN.shake);
  toast(`${lucky ? '🪵 반짝이는 나뭇가지! ' : '🪵 '}나무 +${got}`); refreshHud();
  addCodex(STAGE1.trees[i].k === 'fir' ? 'fir' : 'birch'); trainTick();
}
function pickFlower(i, o) {
  if (!addItem('flower', 1)) return;
  o.visible = false; state.picked.push('f' + i); state.stat.pick++; Sound.sfx.pick(); gainXp(XP_GAIN.flower); toast('🌼 꽃 +1'); refreshHud();
  addCodex(STAGE1.flowers[i].k); trainTick();
}
function pickMush(i, o) {
  if (state.questStep < 1) { toast('아직 어디에 쓰는지 몰라… 보리가 알지도?'); return; }
  if (state.picked.includes('m' + i)) return;
  o.visible = false; if (o.userData.light) o.userData.light.visible = false;
  state.picked.push('m' + i); state.mush++; Sound.sfx.pick(); gainXp(XP_GAIN.mush); toast(`🍄 빛나는 버섯 ${state.mush}/3`); refreshHud(); addCodex('glow');
}
function openMomo() {
  const bl = bondLv(), next = BOND_AT[bl];
  openMenu(`🐻 모모 — 친밀도 Lv.${bl}`, `현재 효과: ${BOND_PERK[bl - 1]}\n${next !== undefined ? `다음 단계까지 ${next - state.bond}점 · 효과: ${BOND_PERK[bl]}` : '최고 친밀도예요!'}`, [
    { label: '🤲 쓰다듬기 (+1)', run: () => bondUp(1, false) },
    { label: `🌼 꽃 간식 주기 (+2) — 가방 🌼${state.inv.flower}`, disabled: state.inv.flower < 1, run: () => bondUp(2, true) },
  ]);
}
function bondUp(n, gift) {
  const before = bondLv();
  if (gift) state.inv.flower--; state.bond += n; state.sq.pet++; momoHop = 0.5; Sound.sfx.pick(); gainXp(XP_GAIN.pet);
  toast(gift ? '🌼 모모가 꽃을 오물오물 먹었어요 ❤️' : '❤️ 모모가 꼬리를 흔들어요'); refreshHud();
  if (bondLv() > before) { Sound.sfx.levelup(); setTimeout(() => toast(`🐻 모모 친밀도 Lv.${bondLv()}! ${BOND_PERK[bondLv() - 1]}`), 900); }
  if (state.sq.pet >= 3 && !state.sq.petDone) {
    state.sq.petDone = true; closeMenu();
    say('모모', ['(모모가 {name}의 손에 코를 비빈다)', '헤헤, 이제 {name}랑은 완전 친구야. 내 휘파람 신호도 알려 줄게.', '꽃 3송이를 하루 할머니께 가져가 봐. 할머니가 휘파람 부는 법을 알려 주실 거야!'], () => { state.coins += 10; gainXp(XP_GAIN.quest); Sound.sfx.quest(); refreshHud(); });
  } else openMomo();
}
function talkHaru() {
  addCodex('haru');
  if (!state.metHaru) {
    say('하루 할머니', [
      '어이구, 이 숲에서 불빛을 보다니… {name}(이)라고? 먼 길 오셨구려. 앉아서 차 한 잔 하시게.',
      '나는 하루. 쉼표 등대의 등대지기라오. 그 등대는 아주 오래전부터 길 잃은 이들에게 "쉬어 가도 괜찮다"고 알려 주던 불빛이었지.',
      '그런데 사람들이 쉬는 법을 잊어 가면서 불빛이 하나둘 사그라들었어. 마지막 날, 등대의 불씨 다섯 개가 대륙 곳곳으로 흩어졌다네.',
      '나는 등대 곁을 못 떠나 이 모닥불만 지키며 살았지. 몇십 년 만에 이 불을 보고 찾아온 사람이 {name}(이)야.',
      '서두를 것 없네. 수습 여행자부터 시작해 보세. 나무는 흔들면 땔감이 떨어지고, 꽃은 길가에서 주울 수 있어. 가방은 작으니 장터를 지어 팔면 되고.',
      '심부름이 몇 가지 있다네. 모닥불에 장작 2개, 나에게 꽃 3송이, 그리고 모모와 친해지기. 해 두면 쓸모 있는 선물을 주지.',
      '자, 첫 용돈이야. (🪙 +10) 모닥불에서 쉬면 아침이 오고 기록도 남는다오.',
    ], () => { state.metHaru = true; state.coins += 10; gainXp(XP_GAIN.quest); Sound.sfx.quest(); toast('🪙 +10 · 하루 할머니의 심부름이 시작됐어요'); trainTick(); refreshHud(); });
    return;
  }
  if (!state.sq.flowerDone && state.inv.flower >= 3) {
    say('하루 할머니', ['어머, 꽃다발이구나! 이걸 오랜만에 탁자 위에 올려 보네.', '고마운 마음에 모모의 휘파람 부는 법을 알려 주마. (🎵 모모 휘파람 스킬 습득!)', '핫바에 꽂아 쓰면 모모가 근처의 꽃과 버섯을 반짝이는 빛기둥으로 찾아 준다네. 쿨타임은 좀 있어.'], () => {
      spend({ flower: 3 }); state.sq.flowerDone = true; state.skills.whistle = true; state.coins += 15; gainXp(XP_GAIN.quest); Sound.sfx.quest(); refreshHud();
    });
    return;
  }
  const lines = [];
  if (!state.sq.woodDone) lines.push('모닥불에 장작을 두 개 넣어 보게. 불꽃이 커지는 걸 보면 마음도 풀린다오.');
  else if (!state.sq.flowerDone) lines.push('꽃 3송이를 가져오면 모모의 휘파람을 가르쳐 주마. 길가의 들꽃이면 충분해.');
  else if (!state.built.shelter) lines.push('저기 노란 깃발 꽂힌 터가 보이지? 쉼터 오두막을 지어 이웃을 맞이할 자리라오. 나무 6개, 꽃 3송이면 충분해.');
  else if (!state.built.market) lines.push('오두막이 생겼구려! 이제 길가에 장터 가판을 지어 보세. 나무 8개면 된다오.');
  else if (state.questStep >= 2 && !state.resident.rabbit) lines.push('쉼터가 비어 있네. 보리에게 이사 오라고 권해 보게나.');
  else if (state.emberTaken) lines.push('첫 불씨가 돌아왔어. 저 멀리 호수 쪽에서 두 번째 불빛이 깜빡이는 게 보여… 하지만 아직 준비 중이라오.', '그때까지는 이 숲에서 천천히 쉬며 마을을 키워 보게나.');
  else lines.push('천천히, 천천히. 오늘 뭘 못 해도 숲은 내일도 여기 있을 테니.');
  say('하루 할머니', lines);
}
function talkRabbit() {
  addCodex('rabbit');
  if (state.resident.rabbit) {
    const bl = boliLv();
    say('보리', bl >= 3 ? ['{name}! 오늘은 숲 구석구석에서 꽃을 한 아름 따 왔어.', '이젠 하루 일이 제법 손에 붙었지?'] : ['오늘도 숲을 한 바퀴 돌고 올게!', `간식 ${WAGE.rabbit}🪙이면 꽃이랑 나무를 가져다 놓을 수 있어.`]);
    return;
  }
  if (state.questStep === 0) {
    say('보리', ['으앗! 사람이다… 아, 아니, 여행자구나. (귀를 쫑긋)', '난 보리. 우리 집은 대대로 숲의 불씨지기였어. 우리 할머니가 쉼표 등대의 불씨를 지켰지.', '불씨가 꺼진 뒤로 숲이 조용해졌고, 나는 사람이 무서워졌어… 또 누군가 사라질까 봐.', '그래도 {name}은(는) 지도책을 들고 있네. 할머니가 그랬거든. 지도책을 든 사람이 불을 다시 데려온다고.', '부탁이 있어. 할머니의 빛나는 버섯 수프가 먹고 싶어졌어. 빛나는 버섯 세 송이만 가져다줄래?'],
      () => { state.questStep = 1; Sound.sfx.quest(); refreshHud(); toast('퀘스트: 빛나는 버섯 모으기'); });
  } else if (state.questStep === 1) {
    if (state.mush >= 3) say('보리', ['이 반짝임… 할머니 수프 냄새가 나는 것 같아.', '고마워, {name}. 답례로 알려줄게. 숲 끝 등불 속에 할머니의 불씨가 잠들어 있어.', '버섯의 빛을 쬐면 불씨가 깨어날 거야. 가 봐, 길은 계속 북쪽이야.'],
      () => { state.questStep = 2; state.mush = 0; gainXp(XP_GAIN.quest); Sound.sfx.quest(); refreshHud(); toast('등불이 켜졌어요!'); });
    else say('보리', [`버섯은 ${state.mush}/3송이구나. 천천히 해도 돼.`, '빛나는 버섯은 나무 그늘 아래에 있어. 휘파람 스킬이 있으면 빛기둥으로 찾기 쉬울 거야.']);
  } else if (state.built.shelter) {
    say('보리', ['쉼터가 생겼다고? 사람들과 같이 사는 건 아직 무섭지만…', '{name}이(가) 있다면 해볼게. 숲은 내가 제일 잘 아니까, 꽃이랑 나무는 맡겨 줘!', '하루에 간식 2🪙만 주면 숲을 돌며 모아 올게.'],
      () => { state.resident.rabbit = true; placeRabbitAtHome(); Sound.sfx.clear(); gainXp(XP_GAIN.quest); toast('🐰 보리가 쉼터에 입주했어요!'); refreshHud(); });
  } else say('보리', ['불씨는 잘 받았어?', '마을에 쉼터가 생기면 나도 이사 가고 싶어. 하루 할머니께 물어봐!']);
}
function takeEmber() {
  if (state.questStep < 2) { toast('등불이 아직 잠들어 있어요…'); return; }
  if (state.emberTaken) return;
  state.emberTaken = true; state.stageClear = true; ember.visible = false; Sound.sfx.clear(); addCodex('ember1'); gainXp(XP_GAIN.ember);
  say('반딧불 불씨', ['포옥… 따뜻한 불씨가 손바닥 위에 내려앉았다.', '(멀리서 하루 할머니의 목소리가 들리는 것 같다) "…불이 켜졌구나. 오랜만에, 참 따뜻하네."', '📖 지도책의 첫 장이 채워졌어요. — 1장 · 아침 안개 숲 클리어 —', '(2장 "초록 언덕 마을"은 준비 중이에요. 마을을 키우고 도감을 채우며 숲을 거닐어 봐요.)'], refreshHud);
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
    openMenu('🏠 쉼터 오두막', `입주민: ${r ? `🐰 보리 (정찰·채집 Lv.${boliLv()}, 일당 ${WAGE.rabbit}🪙)` : '아직 없음'}\n창고: 🪵${state.store.wood} 🌼${state.store.flower}\n보유 코인: 🪙${state.coins}\n\n모닥불에서 쉬면 하루가 지나 주민이 일해요.`, [
      { label: '창고 → 가방으로 옮기기', disabled: !Object.values(state.store).some(Boolean) || bagUsed() >= state.bag, run: () => { for (const k of Object.keys(state.store)) { const mv = Math.min(state.store[k], state.bag - bagUsed()); state.store[k] -= mv; state.inv[k] += mv; } refreshHud(); openPlot('shelter'); } },
    ]);
  } else openMarket();
}
function build(key) {
  spend(COST[key]); state.built[key] = true; applyBuilt(); closeMenu(); Sound.sfx.clear(); gainXp(XP_GAIN.build); refreshHud(); writeSave();
  say('하루 할머니', key === 'shelter' ? ['호오, 멋진 오두막이 올라갔구려!', state.questStep >= 2 ? '이제 보리에게 가서 이사 오라고 권해 보게나.' : '보리를 도와주고 나면 이곳에 이웃으로 맞아 보세.'] : ['장터가 열렸어! 모은 걸 팔고, 도구도 사고, 가방도 키울 수 있다오.']);
}
function openMarket() {
  const sum = (o) => Object.entries(o).reduce((a, [k, n]) => a + n * (PRICE[k] || 0), 0), up = BAG_UP[state.bagLv];
  const rows = [
    { label: `가방 물건 팔기 (+${sum(state.inv)}🪙)`, disabled: !sum(state.inv), run: () => sell('inv') },
    { label: `창고 물건 팔기 (+${sum(state.store)}🪙)`, disabled: !sum(state.store), run: () => sell('store') },
    up ? { label: `🎒 가방 키우기 → ${up.cap}칸 (${up.cost}🪙)`, disabled: state.coins < up.cost, run: () => { state.coins -= up.cost; state.bag = up.cap; state.bagLv++; Sound.sfx.quest(); refreshHud(); writeSave(); openMarket(); } } : { label: '🎒 가방은 최대 크기예요', disabled: true, run() {} },
    ...SHOP.map((s) => (state.items[s.id]
      ? { label: `${s.ic} ${s.name} — 구매 완료 (인벤토리에서 장착)`, disabled: true, run() {} }
      : { label: `${s.ic} ${s.name} ${s.cost}🪙 — ${s.desc}`, disabled: state.coins < s.cost, run: () => { state.coins -= s.cost; state.items[s.id] = true; Sound.sfx.quest(); toast(`${s.ic} ${s.name} 구매! 인벤토리 → 장비·스킬에서 장착해요.`); refreshHud(); openMarket(); } })),
  ];
  openMenu('🛒 장터 가판', `시세: ${ICON.wood}${PRICE.wood}🪙 · ${ICON.flower}${PRICE.flower}🪙\n가방 🎒${bagUsed()}/${state.bag} · 창고 🪵${state.store.wood} 🌼${state.store.flower}\n보유 코인: 🪙${state.coins}`, rows);
}
function sell(src) {
  const o = state[src], gain = Object.entries(o).reduce((a, [k, n]) => a + n * (PRICE[k] || 0), 0);
  for (const k of Object.keys(o)) o[k] = 0; state.coins += gain; Sound.sfx.pick(); gainXp(XP_GAIN.sell); toast(`🪙 +${gain}`); refreshHud(); openMarket();
}

// ---------- 카메라 / 시점 ----------
let viewMode = 'follow', camYaw = 0, camPitch = VIEWS.follow.pitch, camZoom = 1, camDistK = 1, yawAccum = 0;
function setView(v) {
  viewMode = v; camPitch = VIEWS[v].pitch; camDistK = 1; setFlag('view'); refreshHud(); toast(`🎥 시점: ${VIEWS[v].name}`);
  player.visible = v !== 'first';
}
const cycleView = () => setView(VIEW_ORDER[(VIEW_ORDER.indexOf(viewMode) + 1) % VIEW_ORDER.length]);
const rotYaw = (d) => { camYaw += d; yawAccum += Math.abs(d); if (yawAccum > 1.2) setFlag('look'); };

// ---------- 입력 ----------
const keys = {};
addEventListener('keydown', (e) => {
  if (inPrologue) { if (['Space', 'Enter', 'KeyE'].includes(e.code)) { e.preventDefault(); plNext(); } return; }
  if (e.target.tagName === 'INPUT' && e.target.type !== 'range') return;
  if (e.metaKey) releaseInputs();
  keys[e.code] = true;
  if (e.code === 'Escape' && menuOpen) { closeMenu(); return; }
  if (!started) return;
  if (e.code === 'KeyB' || e.code === 'Tab') { e.preventDefault(); togglePanel('book'); return; }
  if (e.code === 'KeyI') { togglePanel('inv'); return; }
  if (e.code === 'KeyO') { togglePanel('set'); return; }
  if (e.code === 'KeyC' && !menuOpen && !dlgOpen) { cycleView(); return; }
  if (e.code === 'KeyF' && !menuOpen && !dlgOpen && state.skills.lantern) { toggleLantern(); setFlag('skill'); return; }
  if (['Digit1', 'Digit2', 'Digit3'].includes(e.code)) { useSkill(+e.code.slice(5) - 1); return; }
  if (e.code === 'KeyE' || e.code === 'Space' || e.code === 'Enter') { e.preventDefault(); doAct(); }
});
addEventListener('keyup', (e) => { keys[e.code] = false; if (e.code === 'MetaLeft' || e.code === 'MetaRight') releaseInputs(); });
let dragging = false, lx = 0, ly = 0;
renderer.domElement.addEventListener('pointerdown', (e) => { dragging = true; lx = e.clientX; ly = e.clientY; });
addEventListener('pointerup', () => { dragging = false; });
addEventListener('pointermove', (e) => {
  if (!dragging) return;
  const V = VIEWS[viewMode], s = settings.sens * (settings.invertY ? -1 : 1);
  rotYaw(-(e.clientX - lx) * 0.006 * settings.sens);
  const dy = (e.clientY - ly) * 0.004 * s;
  camPitch = THREE.MathUtils.clamp(camPitch + (viewMode === 'first' ? -dy : dy), V.pmin, V.pmax);
  lx = e.clientX; ly = e.clientY;
});
renderer.domElement.addEventListener('wheel', (e) => { camZoom = THREE.MathUtils.clamp(camZoom * (1 + e.deltaY * 0.001), 0.55, 1.6); }, { passive: true });
$('dlg').addEventListener('pointerdown', (e) => { e.stopPropagation(); advance(); });
$('p-mute').addEventListener('pointerdown', (e) => { e.stopPropagation(); $('p-mute').textContent = Sound.toggleMute() ? '🔇' : '🔊'; });
$('p-mute').textContent = Sound.isMuted() ? '🔇' : '🔊';
for (const [id, fn] of [['p-book', () => togglePanel('book')], ['p-bag', () => togglePanel('inv')], ['p-lv', () => togglePanel('inv')], ['p-set', () => togglePanel('set')], ['p-view', () => { if (!menuOpen && !dlgOpen) cycleView(); }]]) {
  const el = $(id); if (el) { el.style.pointerEvents = 'auto'; el.style.cursor = 'pointer'; el.addEventListener('pointerdown', (e) => { e.stopPropagation(); if (started) fn(); }); }
}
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
let runHeld = false;
const runBtn = $('btn-run');
runBtn.addEventListener('pointerdown', (e) => { e.stopPropagation(); runHeld = true; runBtn.classList.add('on'); });
for (const ev of ['pointerup', 'pointercancel', 'pointerleave']) runBtn.addEventListener(ev, () => { runHeld = false; runBtn.classList.remove('on'); });

// 키/조이스틱을 뗀 신호를 놓쳐서 계속 걷는 문제 방지: 포커스·메뉴·장 이동 때 입력을 모두 해제
function releaseInputs() { for (const k of Object.keys(keys)) keys[k] = false; joy.x = joy.y = 0; joyId = null; knob.style.transform = ''; runHeld = false; runBtn.classList.remove('on'); }
addEventListener('blur', releaseInputs);
document.addEventListener('visibilitychange', () => { if (document.hidden) releaseInputs(); });
for (const ev of ['pointerup', 'pointercancel']) addEventListener(ev, (e) => { if (e.pointerId === joyId) releaseInputs(); });
let nearest = null;
function doAct() { if (engine.capture) { engine.capture(); return; } if (!started || menuOpen) return; if (advance()) return; if (nearest) nearest.act(); }

// ---------- 메인 루프 ----------
let started = false, phase = 0, walkAmp = 0, momoAmp = 0, lastStep = 0, hudT = 0, stam = 100, exhausted = false, sprintTotal = 0, sprintIdle = 0, nightHinted = false;
const clock = new THREE.Clock();
const prevMomo = new THREE.Vector3();
let uiWas = false;
function collide(x, z, ox, oz) {
  if (W.extraCollide && !W.extraCollide(x, z)) return false;
  for (const b of blockers) {
    const rr = b.r + 0.35, dn = Math.hypot(x - b.x, z - b.z);
    // 이미 충돌체 안에 있어도 '멀어지는' 방향이면 이동 허용 → 끼어서 못 움직이는 문제 방지
    if (dn < rr && (ox === undefined || dn <= Math.hypot(ox - b.x, oz - b.z))) return false;
  }
  return true;
}
const canWalk = (x, z, ox, oz) => { if (W.walkOverride) { const r = W.walkOverride(x, z); if (r !== undefined) return r; } return air.on ? (W.collideAir ? W.collideAir(x, z) : true) : collide(x, z, ox, oz); };
function startAnim(to, dur, cb, arc = 0) { anim = { t: 0, dur, from: player.position.clone(), to, cb, arc }; }
function step(dt) {
  const t = clock.elapsedTime;
  if (!W || loading) { timeSys.update(dt); return; }
  document.body.classList.toggle('ui-open', menuOpen);
  if (menuOpen || dlgOpen) { if (!uiWas) releaseInputs(); uiWas = true; } else uiWas = false;
  if (Math.abs(keys.KeyQ ? 1 : 0) || keys.KeyR) rotYaw(((keys.KeyQ ? 1 : 0) - (keys.KeyR ? 1 : 0)) * 1.9 * dt * settings.sens);
  let ix = (keys.KeyD || keys.ArrowRight ? 1 : 0) - (keys.KeyA || keys.ArrowLeft ? 1 : 0) + joy.x;
  let iz = (keys.KeyS || keys.ArrowDown ? 1 : 0) - (keys.KeyW || keys.ArrowUp ? 1 : 0) + joy.y;
  if (dlgOpen || menuOpen || anim || engine.lock) ix = iz = 0;
  const m = Math.hypot(ix, iz); let moving = false, sprinting = false;
  const sMax = maxStam(); if (stam > sMax) stam = sMax;
  if (m > 0.05) {
    moving = true; ix /= Math.max(m, 1); iz /= Math.max(m, 1);
    sprinting = (keys.ShiftLeft || keys.ShiftRight || runHeld) && state.skills.sprint && !exhausted && stam > 0;
    const sp = 5.2 * speedMul() * (sprinting ? 1.7 : 1), c = Math.cos(camYaw), s = Math.sin(camYaw);
    const wx = ix * c + iz * s, wz = -ix * s + iz * c;
    const nx = player.position.x + wx * sp * dt, nz = player.position.z + wz * sp * dt;
    const ox = player.position.x, oz = player.position.z;
    if (canWalk(nx, oz, ox, oz)) player.position.x = nx;
    if (canWalk(player.position.x, nz, player.position.x, oz)) player.position.z = nz;
    state.stat.walk += Math.hypot(player.position.x - ox, player.position.z - oz);
    const ty = Math.atan2(wx, wz); let d = ty - player.rotation.y; d = Math.atan2(Math.sin(d), Math.cos(d));
    player.rotation.y += d * Math.min(1, dt * 12);
    phase += dt * (sprinting ? 13 : 9);
    const sgn = Math.sign(Math.sin(phase)); if (sgn !== lastStep) { lastStep = sgn; Sound.sfx.step(); }
  }
  if (anim) {
    anim.t += dt; const kk = Math.min(1, anim.t / anim.dur), e = kk * kk * (3 - 2 * kk);
    player.position.set(anim.from.x + (anim.to.x - anim.from.x) * e, anim.from.y + (anim.to.y - anim.from.y) * e + Math.sin(kk * Math.PI) * anim.arc, anim.from.z + (anim.to.z - anim.from.z) * e);
    if (Math.hypot(anim.to.x - anim.from.x, anim.to.z - anim.from.z) > 0.1) player.rotation.y = Math.atan2(anim.to.x - anim.from.x, anim.to.z - anim.from.z);
    phase += dt * 11; moving = true;
    if (kk >= 1) { const cb = anim.cb; anim = null; cb && cb(); }
  } else if (air.on) player.position.y = air.y;
  else { const by = W.baseY ? W.baseY() : 0; player.position.y += (by - player.position.y) * Math.min(1, dt * 14); if (Math.abs(by - player.position.y) < 0.002) player.position.y = by; }
  // 스태미나
  if (sprinting) { stam -= 28 * dt; sprintTotal += dt; sprintIdle = 0; if (sprintTotal >= 2) setFlag('sprint'); if (stam <= 0) { stam = 0; exhausted = true; toast('😮‍💨 숨이 차요. 잠시 쉬면 회복돼요.'); } }
  else { sprintIdle += dt; if (sprintIdle > 0.5) stam = Math.min(sMax, stam + (14 + state.grow.stamina * 3) * dt); if (exhausted && stam > 25) exhausted = false; }
  $('stam').classList.toggle('on', stam < sMax - 0.5); $('stam').firstElementChild.style.width = `${stam / sMax * 100}%`;
  $('stam').firstElementChild.style.background = exhausted ? '#e08a5a' : '#7fcf6a';

  walkAmp += ((moving ? (sprinting ? 1.25 : 1) : 0) - walkAmp) * Math.min(1, dt * 10);
  if (playerRig) animateHuman(playerRig, phase, walkAmp, t);
  const lim = W.half; player.position.x = THREE.MathUtils.clamp(player.position.x, -lim, lim); player.position.z = THREE.MathUtils.clamp(player.position.z, -lim, lim);

  // 모모
  const k = moving ? 1 : 0.55;
  const tx = player.position.x - (Math.sin(player.rotation.y) * 1.8 - Math.cos(player.rotation.y) * 1.3) * k;
  const tz = player.position.z - (Math.cos(player.rotation.y) * 1.8 + Math.sin(player.rotation.y) * 1.3) * k;
  prevMomo.copy(momo.position);
  momo.position.x += (tx - momo.position.x) * Math.min(1, dt * 3); momo.position.z += (tz - momo.position.z) * Math.min(1, dt * 3);
  const mv = Math.hypot(momo.position.x - prevMomo.x, momo.position.z - prevMomo.z) / Math.max(dt, 1e-3);
  momoAmp += (Math.min(1, mv / 2.5) - momoAmp) * Math.min(1, dt * 8);
  const fx = mv > 0.4 ? momo.position.x - prevMomo.x : player.position.x - momo.position.x, fz = mv > 0.4 ? momo.position.z - prevMomo.z : player.position.z - momo.position.z;
  let md = Math.atan2(fx, fz) - momo.rotation.y; md = Math.atan2(Math.sin(md), Math.cos(md)); momo.rotation.y += md * Math.min(1, dt * 8);
  const my0 = player.position.y;
  if (momoHop > 0) { momoHop -= dt; momo.position.y = my0 + Math.abs(Math.sin(momoHop * 12)) * 0.35 * (momoHop / 0.6); } else momo.position.y = my0;
  if (momoRig) animateQuad(momoRig, t * 9, momoAmp, t);
  for (const r of treeObjs) if (r && r.shake > 0) { r.shake -= dt; r.obj.rotation.z = r.shake > 0 ? Math.sin(r.shake * 40) * 0.04 * (r.shake / 0.5) : 0; }

  // 상호작용 탐색
  nearest = null; let best = 1e9;
  for (const it of interactables) {
    if (it.follow) { it.x = it.follow.position.x; it.z = it.follow.position.z; }
    if (it.obj && !it.obj.visible) continue; if (it.kind === 'ember' && state.emberTaken) continue; if (!!it.air !== air.on) continue; if (it.when && !it.when()) continue;
    const d = Math.hypot(player.position.x - it.x, player.position.z - it.z), score = d + (it.pri || 0), r = it.rf ? it.rf() : it.r;
    if (d < r && score < best) { best = score; nearest = it; }
  }
  const hint = $('hint');
  if (nearest && !dlgOpen && !menuOpen && settings.hints) {
    const lab = typeof nearest.label === 'function' ? nearest.label() : nearest.label;
    hint.textContent = (isTouch() ? '버튼: ' : 'E: ') + lab; hint.classList.add('on');
  } else hint.classList.remove('on');

  // 시간 / 연출
  timeSys.fogMul = state.stageClear ? 0.55 : 1; timeSys.update(dt);
  const dark = timeSys.dark;
  campFlare = Math.max(0, campFlare - dt * 0.6);
  if (campfireLight) campfireLight.intensity = (5 + Math.sin(t * 13) * 0.7 + Math.sin(t * 7.3) * 0.5) * (1 + dark * 0.7) + campFlare * 8;
  Sound.ambient(W.fire ? Math.hypot(player.position.x - W.fire.x, player.position.z - W.fire.z) : 99);
  if (W.onStep) W.onStep(dt, t, dark);
  lanternLight.intensity += ((lanternOn ? 8 + dark * 22 : 0) - lanternLight.intensity) * Math.min(1, dt * 6);
  if (whistleCdLeft > 0) { whistleCdLeft = Math.max(0, whistleCdLeft - dt); }
  for (let i = beams.length - 1; i >= 0; i--) { const b = beams[i]; b.life -= dt; b.m.material.opacity = 0.55 * Math.min(1, b.life / 2) * (0.75 + Math.sin(t * 6) * 0.25); if (b.life <= 0) { scene.remove(b.m); b.m.geometry.dispose(); b.m.material.dispose(); beams.splice(i, 1); } }
  const h = timeSys.hour;
  if (h >= 22.3 && h < 23.5 && !nightHinted) { nightHinted = true; toast('🌙 밤이 깊었어요. 모닥불에서 쉬면 아침이 와요.'); }
  if (h > 5 && h < 6) nightHinted = false;

  hudT += dt;
  if (hudT > 0.4) { hudT = 0; const ph = timeSys.phase(); $('p-clock').textContent = `${ph.icon} ${ph.name} ${timeSys.clock()}`; renderQuest(); renderHotbar(); trainTick(); }

  // 카메라
  const V = VIEWS[viewMode], px = player.position.x, pz = player.position.z, dx = Math.sin(camYaw), dz = Math.cos(camYaw);
  if (viewMode === 'first') {
    const py = player.position.y; camera.position.set(px - dx * 0.05, 1.68 + py, pz - dz * 0.05);
    const cp = Math.cos(camPitch); camera.lookAt(px - dx * cp * 4, 1.68 + py - Math.sin(camPitch) * 4, pz - dz * cp * 4);
  } else {
    const dist0 = V.dist * camZoom, hh = 1.6 + player.position.y, L = dist0 * Math.cos(camPitch);
    let allowed = L;
    for (const tr of W.camTrees) {
      const R = (tr.k === 'fir' ? 2.0 : 1.2) * tr.s, vx = tr.x - px, vz = tr.z - pz, u = vx * dx + vz * dz;
      if (u <= 0.5 || u >= L + R) continue;
      const dd = Math.abs(vx * dz - vz * dx); if (dd < R) allowed = Math.min(allowed, u - Math.sqrt(R * R - dd * dd) - 0.3);
    }
    const f = THREE.MathUtils.clamp(allowed / L, 0.6, 1);
    camDistK += (f - camDistK) * Math.min(1, dt * (f < camDistK ? 12 : 3));
    const dist = dist0 * camDistK;
    camera.position.lerp(tmpV.set(px + dx * Math.cos(camPitch) * dist, hh + Math.sin(camPitch) * dist, pz + dz * Math.cos(camPitch) * dist), Math.min(1, dt * 10));
    camera.lookAt(px, 1.3 + player.position.y, pz);
  }
  // 카메라를 가리는 큰 물체는 반투명하게
  const cx0 = camera.position.x, cz0 = camera.position.z, sx = px - cx0, sz = pz - cz0, len = Math.hypot(sx, sz) || 1, ux = sx / len, uz = sz / len;
  for (const f of fadables) {
    if (f.active && !f.active()) continue;
    const vx = f.x - cx0, vz = f.z - cz0, u = vx * ux + vz * uz, d = Math.abs(vx * uz - vz * ux);
    const occl = viewMode !== 'first' && ((u > -f.R * 0.5 && u < len - 0.5 && d < f.R) || Math.hypot(vx, vz) < f.R + 0.8 || (viewMode === 'top' && Math.hypot(f.x - px, f.z - pz) < f.R + 1.6));
    const target = occl ? 0.16 : 1;
    if (Math.abs(f.op - target) < 0.005) continue;
    f.op += (target - f.op) * Math.min(1, dt * 9);
    const trans = f.op < 0.99;
    for (const mt of f.mats) { mt.opacity = f.op; if (trans !== f.on) { mt.transparent = trans; mt.depthWrite = !trans; mt.needsUpdate = true; } }
    f.on = trans;
  }
}
function loop() {
  requestAnimationFrame(loop);
  const dt = Math.min(clock.getDelta(), 0.05);
  if (started) step(dt); else timeSys.update(dt);
  renderer.render(scene, camera);
}
addEventListener('resize', () => { camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); });

// ---------- 장(스테이지) 이동 / 엔진 API ----------
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function loadAssets(ids, heights) {
  for (const k of Object.keys(ids)) {
    if (cache[k]) continue;
    try { cache[k] = fit(await loadAsset(ids[k]), heights[k]); } catch (e) { console.warn('asset fail', k, e); cache[k] = new THREE.Group(); }
  }
}
const engine = {
  THREE, root: stageRoot, state, cache, fit, makeRng, Sound, timeSys, player, momo, air, interactables, blockers, SKILLS, ICON, ITEM_NAME, PRICE,
  loadAssets, loadCharacter, animateHuman, animateQuad, clone: (k) => cache[k].clone(true), place, addBlocker, makeFadable, faceTo, addMomoInt,
  say, toast, openMenu, closeMenu, addItem, have, spend, bagUsed, gainXp, addCodex, refreshHud, trainTick, openCamp, writeSave, loadStage, startAnim,
  addExtras: (key, cfg) => addExtras(engine, key, cfg), lock: false, capture: null, isNight: () => timeSys.hour >= 21.2 || timeSys.hour < 5.4, setCampfire: (l) => { campfireLight = l; }, isAnimating: () => !!anim, camBoost: (v) => { camZoom = v; },
};
async function loadStage(id, opts = {}) {
  if (loading) return; loading = true;
  releaseInputs(); closeMenu(); menuOpen = true; dlgOpen = false; $('dlg').style.display = 'none';
  $('fade').style.opacity = 1; await sleep(opts.quick ? 60 : 850);
  stageRoot.clear(); interactables.length = 0; blockers.length = 0; treeObjs.length = 0; fadables.length = 0;
  for (const k of Object.keys(plotObjs)) delete plotObjs[k];
  for (const b of beams) { scene.remove(b.m); } beams.length = 0;
  campfireLight = null; W = null; anim = null; air.on = false; air.y = 0; timeSys.override = null; engine.capture = null; engine.lock = false; const fu = document.getElementById('fishui'); if (fu) fu.remove();
  currentStage = id;
  try {
    if (id === '1') await buildStage1(() => {}); else if (id === '2') W = await buildStage2(engine); else if (id === '2c') W = await buildCave(engine); else if (id === '3') W = await buildStage3(engine); else if (id === '3c') W = await buildGrotto(engine);
  } catch (e) { console.error('stage load fail', e); }
  const sp = opts.spawn || W.spawn;
  player.position.set(sp.x, 0, sp.z); momo.position.set(sp.x + 1.2, 0, sp.z + 1.2);
  timeSys.override = W.override || null; timeSys.apply(); Sound.setMusic({ '1': 'forest', '2': 'village', '2c': 'cave', '3': 'lake', '3c': 'cave' }[id]);
  camera.position.set(sp.x, 6, sp.z + 9); camDistK = 1;
  loading = false; menuOpen = false; refreshHud();
  $('fade').style.opacity = 0;
  if (!opts.quick) setTimeout(() => toast(`📍 ${W.name}`), 400);
}

// ---------- 프롤로그 / 시작 ----------
let plNext = () => {};
function runPrologue(done) {
  inPrologue = true;
  const el = $('prologue'), tx = $('pl-text'); el.style.display = 'flex';
  let i = 0, full = '', timer = null;
  const show = () => { full = sub(PROLOGUE[i]); let n = 0; clearInterval(timer); tx.textContent = ''; timer = setInterval(() => { n++; tx.textContent = full.slice(0, n); if (n >= full.length) clearInterval(timer); }, 36); };
  const finish = () => { clearInterval(timer); inPrologue = false; el.style.display = 'none'; el.onpointerdown = null; $('pl-skip').onclick = null; plNext = () => {}; done(); };
  plNext = () => { if (tx.textContent.length < full.length) { clearInterval(timer); tx.textContent = full; return; } i++; if (i >= PROLOGUE.length) finish(); else show(); };
  el.onpointerdown = () => plNext();
  $('pl-skip').onpointerdown = (e) => { e.stopPropagation(); finish(); };
  show();
}
function begin(first) {
  started = true; clock.getDelta(); timeSys.hour = first ? 6.3 : state.hour; Sound.setMusic('forest'); refreshHud();
  if (first) {
    $('fade').style.transition = 'none'; $('fade').style.opacity = 1; void $('fade').offsetWidth; $('fade').style.transition = ''; $('fade').style.opacity = 0;
    say('모모', ['(구름 곰 모모가 지도책을 물고 다가온다)', '{name}! 드디어 일어났구나. 여긴 \'아침 안개 숲\', 쉼표 대륙의 첫 번째 쉼터야.', '이 지도책은 걸을수록, 쉬어 갈수록 한 장씩 채워져. 급할 거 하나 없어.', '먼저 걷는 법부터! 이동은 WASD(모바일은 조이스틱). 화면 왼쪽 위에 🎓 훈련 안내가 계속 떠 있을 거야.', '준비되면 모닥불 옆의 하루 할머니께 인사드리자.'], () => setTimeout(() => addCodex('momo'), 300));
  } else if (!state.codex.momo) addCodex('momo');
}
const saved = loadSave();
if (saved) {
  for (const k of Object.keys(saved)) { if (state[k] && typeof state[k] === 'object' && !Array.isArray(state[k])) Object.assign(state[k], saved[k]); else state[k] = saved[k]; }
  $('reset').style.display = 'inline-block'; $('name').style.display = 'none';
  timeSys.hour = state.hour;
}
const startBtn = $('start');
$('reset').onclick = () => { try { localStorage.removeItem(SAVE_KEY); } catch {} location.reload(); };
buildStage1((p) => { $('load').textContent = `에셋 불러오는 중 ${Math.round(p * 100)}%`; }).then(() => {
  $('load').textContent = ''; startBtn.disabled = false; startBtn.textContent = saved ? '이어서 여행하기' : '여행 시작';
  camera.position.set(player.position.x, 6, player.position.z + 9); camera.lookAt(player.position.x, 1.3, player.position.z);
  timeSys.apply(); refreshHud();
});
startBtn.onclick = () => {
  Sound.init();
  if (!saved) state.name = ($('name').value || '').trim().slice(0, 8) || '여행자';
  $('title').style.display = 'none';
  if (!saved && !state.seenPrologue) { state.seenPrologue = true; runPrologue(() => begin(true)); } else { begin(false); if (state.stage !== '1') loadStage(state.stage, { spawn: state.pos, quick: true }); }
};
window.__game = {
  state, player, momo, camera, timeSys, interactables, plotObjs, settings, air, loadStage, blockers, get W() { return W; }, get stage() { return currentStage; }, openPanel, togglePanel, useSkill, gainXp, trainTick, setView, castWhistle,
  get viewMode() { return viewMode; }, get stam() { return stam; }, get started() { return started; }, get lanternOn() { return lanternOn; },
  get questMain() { return questMain; }, bondLv, boliLv, skipPrologue: () => $('pl-skip').onpointerdown && $('pl-skip').onpointerdown({ stopPropagation() {} }),
};
loop();
