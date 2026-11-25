// Lantern Pass (asset edition). Game code is original; 3D models are Polyfork GLBs (see CREDITS.md).
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';

const KO = (() => { const q = new URLSearchParams(location.search).get('lang'); return q ? q === 'ko' : /^ko/i.test(navigator.language || ''); })();
if (KO) document.documentElement.lang = 'ko';
const N = 10, RG = 2, T = N + 2 * RG, VX = 5, VS = 1 / VX, NV = T * VX, PT = .22, PD = .3, GL = .08;
const hash = (x, y) => { let h = Math.imul(x * 374761393 + y * 668265263, 1274126177); h ^= h >>> 13; h = Math.imul(h, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967295; };
const key = (x, y) => x + ',' + y, $ = id => document.getElementById(id);
const hsl = (h, s, l) => new THREE.Color().setHSL(h, s, l);
const jit = (c, a, r) => c.clone().offsetHSL(0, 0, (r - .5) * a);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const W3 = (x, y, h = 0) => new THREE.Vector3(x - N / 2, h, y - N / 2);

// ---------- renderer ----------
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 2));
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.25;
document.body.prepend(renderer.domElement);
const scene = new THREE.Scene(); scene.background = new THREE.Color(0x07090f); scene.fog = new THREE.FogExp2(0x07090f, .026);
const camera = new THREE.PerspectiveCamera(28, 1, .1, 120);
const hemi = new THREE.HemisphereLight(0x7a6a8a, 0x2a1408, 1); scene.add(hemi);
const moon = new THREE.DirectionalLight(0xaab8ff, 1); moon.position.set(-9, 15, 7); moon.castShadow = true; moon.shadow.mapSize.set(2048, 2048);
Object.assign(moon.shadow.camera, { left: -13, right: 13, top: 13, bottom: -13, near: 1, far: 45 }); moon.shadow.bias = -.0008; moon.shadow.normalBias = .03; scene.add(moon);
const composer = new EffectComposer(renderer);
composer.addPass(new RenderPass(scene, camera));
const bloom = new UnrealBloomPass(new THREE.Vector2(Math.max(2, innerWidth), Math.max(2, innerHeight)), .38, .5, 1.0); composer.addPass(bloom);
composer.addPass(new OutputPass());
function glowTex() { const c = document.createElement('canvas'); c.width = c.height = 64; const x = c.getContext('2d'), g = x.createRadialGradient(32, 32, 0, 32, 32, 32); g.addColorStop(0, 'rgba(255,255,255,1)'); g.addColorStop(.25, 'rgba(255,225,140,.9)'); g.addColorStop(.55, 'rgba(255,120,30,.35)'); g.addColorStop(1, 'rgba(255,60,10,0)'); x.fillStyle = g; x.fillRect(0, 0, 64, 64); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t; }
const GT = glowTex();
function glow(color, size, op = 1) { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: GT, color, transparent: true, opacity: op, blending: THREE.AdditiveBlending, depthWrite: false, fog: false })); s.scale.set(size, size, 1); s.userData.b = size; return s; }
const std = (c, o = {}) => new THREE.MeshStandardMaterial({ color: c, roughness: .9, metalness: 0, flatShading: true, ...o });
const bas = c => new THREE.MeshBasicMaterial({ color: c, fog: false });
const TMAT = new THREE.MeshStandardMaterial({ vertexColors: true, flatShading: true, roughness: 1, metalness: 0, side: THREE.DoubleSide });
const BOX = new THREE.BoxGeometry(1, 1, 1), SPH = new THREE.SphereGeometry(.5, 8, 6);

// ---------- themes, maps ----------
const THEMES = {
  ash: { bg: 0x0b0706, fog: .024, hemiS: 0xb08a6a, hemiG: 0x3a1c0c, hemiI: 1.15, moon: 0xffcfa0, moonI: 1.5, exp: 1.3, ground: hsl(.055, .34, .23), cliff: hsl(.045, .32, .17), path: hsl(.075, .36, .33), soil: hsl(.06, .4, .16), b1: hsl(.04, .3, .11), b2: hsl(.03, .25, .06), glow: [1.5, .2, .02], glowC: 0xff5a18, lightC: 0xff5a1a, part: 'ember', partC: 0xff9040 },
  frost: { bg: 0x070b14, fog: .024, hemiS: 0x93aedc, hemiG: 0x1c2538, hemiI: .95, moon: 0xc0d0ff, moonI: 1.15, exp: 1.15, ground: hsl(.6, .3, .8), cliff: hsl(.6, .12, .34), path: hsl(.08, .12, .42), soil: hsl(.07, .22, .22), b1: hsl(.6, .1, .2), b2: hsl(.62, .12, .11), glow: [.3, .75, 1.2], glowC: 0x55b8ff, lightC: 0x4aa8ff, part: 'snow', partC: 0xdce8ff },
  gloom: { bg: 0x050a07, fog: .03, hemiS: 0x6a8a78, hemiG: 0x142018, hemiI: 1.0, moon: 0x9ae0b8, moonI: 1.0, exp: 1.4, ground: hsl(.3, .32, .15), cliff: hsl(.27, .12, .1), path: hsl(.09, .3, .24), soil: hsl(.08, .3, .1), b1: hsl(.3, .08, .07), b2: hsl(.3, .1, .04), glow: [.1, .8, .18], glowC: 0x4aff7a, lightC: 0x5aff7a, part: 'spore', partC: 0xa0ff90 }
};
THEMES.ash.cobble = hsl(.075, .26, .36); THEMES.ash.ground2 = hsl(.04, .3, .17); THEMES.ash.b1b = hsl(.07, .42, .26);
THEMES.frost.cobble = hsl(.6, .06, .5); THEMES.frost.ground2 = hsl(.6, .32, .68); THEMES.frost.b1b = hsl(.6, .14, .32);
THEMES.gloom.cobble = hsl(.1, .1, .27); THEMES.gloom.ground2 = hsl(.1, .3, .13); THEMES.gloom.b1b = hsl(.1, .2, .13);
const PROPS = {
  ash: { trees: [['twisted-dead-oak-49457b', .085], ['dead-tree-6795fa', .15], ['dead-tree-6795fa', .11]], rocks: [['lair-stalagmite-7d4d95', .17], ['obsidian-fang-rock-67e326', .2], ['claw-scored-boulder-c756f3', .2]],
    deco: [['skull-and-bone-scatter-3dea4c', .3], ['smouldering-ash-heap-b3243e', .18], ['broken-stone-column-c91287', .16], ['tattered-warning-banner-772efa', .15]], fence: ['wooden-fence-3d8ee7', .3],
    tuft: [['scorched-grass-tuft-994376', .5], ['skull-and-bone-scatter-3dea4c', .14]], houses: [['ruined-lair-wall-176561', .13], ['broken-stone-column-c91287', .24]], land: [['ancient-dragon-skull-7be378', .24], ['giant-dragon-rib-0e42d9', .13], ['ruined-lair-wall-176561', .16]] },
  frost: { trees: [['snow-laden-spruce-36716e', .17], ['snow-laden-spruce-36716e', .22], ['windblown-larch-abb99c', .11], ['bare-mountain-rowan-10e72e', .13]], rocks: [['rock-outcrop-158ac3', .2], ['boulder-field-cluster-08e364', .2], ['stone-cairn-a9bf48', .22]],
    deco: [['snow-capped-log-pile-8719e7', .2], ['dwarf-pine-mat-faee77', .16], ['stone-cairn-a9bf48', .2]], fence: ['snow-fence-run-55a09a', .3],
    tuft: [['dwarf-pine-mat-faee77', .08], ['boulder-field-cluster-08e364', .07]], houses: [['mountain-refuge-hut-32ab1e', .12], ['thatched-cottage-0e63f5', .13], ['alpine-chalet-47d59e', .085]], land: [['rock-outcrop-158ac3', .36], ['stone-cairn-a9bf48', .42]] },
  gloom: { trees: [['tall-pine-tree-ab4108', .13], ['tall-pine-tree-ab4108', .17], ['broadleaf-oak-997c22', .14], ['twisted-dead-oak-49457b', .08]], rocks: [['large-boulder-a29b99', .22], ['weeping-stone-angel-644ce3', .22]],
    deco: [['carved-headstone-09d9f8', .32], ['bare-thorn-bush-91a238', .3], ['jack-o-lantern-0b1ddb', .6], ['carved-headstone-09d9f8', .26]], fence: ['wrought-iron-cemetery-fence-f1a113', .22],
    tuft: [['fern-plant-1559b8', .3], ['toadstool-257a4a', .9], ['mushroom-cluster-18dc1d', .9]], houses: [['family-mausoleum-c2a009', .19], ['log-cabin-4fac3b', .11]], land: [['haunted-victorian-house-886931', .075], ['weeping-stone-angel-644ce3', .3], ['family-mausoleum-c2a009', .22]] }
};
const MAPS = [
  { name: 'Ashfall Vale', ko: '재의 계곡', theme: 'ash', wp: [[0, 1], [8, 1], [8, 4], [1, 4], [1, 7], [9, 7]], pads: [[2, 2], [5, 2], [3, 3], [6, 3], [2, 5], [4, 5], [7, 5], [3, 6], [6, 6], [4, 8], [7, 8], [2, 8]], glow: [[0, 3], [9, 3], [9, 5], [0, 8], [5, 9], [8, 9], [0, 6]], houses: [[4, 3], [8, 9]], ruins: [[0, 0], [3, 9], [9, 0], [-2, 4], [11, 2], [6, -2]] },
  { name: 'Frostmere', ko: '서리 호수', theme: 'frost', wp: [[9, 1], [2, 1], [2, 3], [7, 3], [7, 6], [1, 6], [1, 8], [9, 8]], pads: [[4, 2], [6, 2], [3, 4], [5, 4], [8, 5], [4, 7], [6, 7], [0, 5], [8, 2], [5, 0], [3, 0], [9, 6]], glow: [[0, 2], [9, 4], [9, 9], [0, 9]], houses: [[4, 5], [2, 9], [8, 0]], ruins: [[0, 0], [6, 9], [-2, 5], [11, 3]] },
  { name: 'Gloomwood', ko: '어둠 숲', theme: 'gloom', wp: [[0, 2], [6, 2], [6, 5], [2, 5], [2, 8], [9, 8]], pads: [[3, 3], [5, 3], [8, 3], [8, 5], [4, 6], [0, 6], [7, 6], [4, 0], [8, 0], [1, 3], [4, 9], [7, 9]], glow: [[0, 0], [9, 4], [0, 9], [9, 6], [5, 7]], houses: [[9, 0], [0, 4]], ruins: [[6, 0], [-2, 7], [11, 5], [4, 11]] }
];
const mname = m => KO ? m.ko : m.name;
const CHARS = { skeleton: ['skeleton-warrior-8d22eb', .25, 'Walk'], rat: ['dungeon-rat-cbb03c', .5, 'Run'], spider: ['tarantula-base', 1.15, 'Walk'], slime: ['leopard-slug-base', .075, 'Crawl'], bat: ['bat-65af1a', .75, 'Fly'], boss: ['orc-brute-08c6ca', .42, 'Walk'], guard: ['village-guard-5f0f6f', .25, 'Idle'] };
const EXTRA = ['watchtower-140f78', 'deck-cannon-17849e', 'lair-crystal-column-877d1a', 'glowing-rune-stone-5a5558', 'camp-tent-3c5c89', 'signal-beacon-tower-9c0d1a', 'arched-cemetery-gate-bdca7c', 'gold-coin-29afc1', 'flame-brazier-bbf74a', 'tattered-warning-banner-772efa'];

// ---------- asset loading ----------
const G = {};
async function loadAll() {
  const ids = new Set(EXTRA); for (const k in CHARS) ids.add(CHARS[k][0]);
  for (const th in PROPS) for (const g in PROPS[th]) { const v = PROPS[th][g]; (typeof v[0] === 'string' ? [v] : v).forEach(e => ids.add(e[0])); }
  const list = [...ids], L = new GLTFLoader(); let done = 0;
  const one = async id => { for (let tryN = 0; tryN < 4; tryN++) { try { const ac = new AbortController(), tm = setTimeout(() => ac.abort(), 15000); const buf = await (await fetch('assets/' + id + '.glb', { signal: ac.signal })).arrayBuffer(); clearTimeout(tm); const g = await L.parseAsync(buf, ''); G[id] = g; g.scene.updateMatrixWorld(true); done++; $('lfill').style.width = (done / list.length * 100) + '%'; $('lmsg').textContent = (KO ? '불러오는 중 ' : 'Loading ') + done + '/' + list.length; return; } catch (err) { if (tryN === 3) throw err; } } };
  let next = 0; const worker = async () => { while (next < list.length) await one(list[next++]); };
  await Promise.all([0, 1, 2, 3, 4].map(worker));
}
function partsOf(id) { const g = G[id]; if (!g.parts) { g.parts = []; g.scene.traverse(o => { if (o.isMesh && !o.isSkinnedMesh) g.parts.push({ geo: o.geometry, mat: o.material, m: o.matrixWorld.clone() }); }); } return g.parts; }
function cloneStatic(id, s) { const o = G[id].scene.clone(true); o.scale.setScalar(s); o.traverse(m => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } }); return o; }

// ---------- map building ----------
let MAP, TH, mapIdx = 0, MO = null, path = [], padList = [], seed = 0, VH = null, padMeshes = [], rings = {}, CURVE = null, RS = [], LAKES = [], PLOTS = [];
function vn(x, y) { const x0 = Math.floor(x), y0 = Math.floor(y), fx = x - x0, fy = y - y0, s = t => t * t * (3 - 2 * t), a = hash(x0 + seed, y0), b = hash(x0 + 1 + seed, y0), c = hash(x0 + seed, y0 + 1), d = hash(x0 + 1 + seed, y0 + 1); return a + (b - a) * s(fx) + (c - a) * s(fy) + (a - b - c + d) * s(fx) * s(fy); }
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
function buildRoad() { const pts = path.map((q, i) => { const jj = (i === 0 || i === path.length - 1) ? 0 : .26; return new THREE.Vector3(q[0] + .5 + (hash(i + seed, 3) - .5) * jj, 0, q[1] + .5 + (hash(i * 7 + seed, 5) - .5) * jj); });
  CURVE = new THREE.CatmullRomCurve3(pts, false, 'catmullrom', .5); RS = []; const n = (path.length - 1) * 8; for (let i = 0; i <= n; i++) { const q = CURVE.getPoint(i / n); RS.push([q.x, q.z]); } }
function posAt(d) { const q = CURVE.getPoint(clamp(d / (path.length - 1), 0, 1)); return [q.x, q.z]; }
function roadDist(x, y) { let m = 1e9; for (const q of RS) { const d = (q[0] - x) * (q[0] - x) + (q[1] - y) * (q[1] - y); if (d < m) m = d; } return Math.sqrt(m); }
function padDist(x, y) { let m = 99; for (const q of padList) { const d = Math.hypot(q[0] + .5 - x, q[1] + .5 - y); if (d < m) m = d; } for (const q of PLOTS) { const d = Math.hypot(q[0] + .5 - x, q[1] + .5 - y) - .12; if (d < m) m = d; } return m; }
function lakeD(x, y) { let m = 99; for (const q of LAKES) { const d = Math.hypot(q[0] + .5 - x, q[1] + .5 - y) - q[2]; if (d < m) m = d; } return m + (vn(x * 1.7 + 9, y * 1.7) - .5) * .3; }
function groundH(x, y) { const dr = roadDist(x, y), pd = padDist(x, y); if (pd < .48) return PD;
  const n = vn(x * .33, y * .33) * 1.1 + vn(x * .8, y * .8) * .4 + vn(x * 2.1, y * 2.1) * .12, f = (x + y) / (2 * N), front = clamp((f - .5) * 2, 0, 1), back = clamp((.5 - f) * 2.2, 0, 1);
  const mount = back * back * 2.1 * smooth(1.1, 2.6, dr) * (.6 + vn(x * .5 + 3, y * .5) * .7);
  let h = PT + (Math.min(.08 + n * .6 + Math.max(0, dr - 1.6) * .25, (.18 + dr * .36) * (1 - front * .55)) + mount) * smooth(.5, 1.35, dr);
  if (pd < .95) h = PD + (h - PD) * smooth(.48, .95, pd);
  if (dr > .85 && pd > .8) { const ld = lakeD(x, y); if (ld < 0) h = GL; else if (ld < .3) h = GL + (h - GL) * smooth(0, .3, ld); }
  return h; }
function hAt(x, y) { const fx = clamp((x + RG) * VX, 0, NV - .001), fy = clamp((y + RG) * VX, 0, NV - .001), i = Math.floor(fx), j = Math.floor(fy), u = fx - i, v = fy - j, W = NV + 1;
  return VH[j * W + i] * (1 - u) * (1 - v) + VH[j * W + i + 1] * u * (1 - v) + VH[(j + 1) * W + i] * (1 - u) * v + VH[(j + 1) * W + i + 1] * u * v; }
function buildChunk(cx, cy, glowMat) {
  const pos = [], col = [], gpos = [], bi = (cx + RG) * VX, bj = (cy + RG) * VX, W = NV + 1;
  const P = (a, b) => [a * VS - .5, VH[(bj + b) * W + bi + a], b * VS - .5];
  const tri = (p, q, r, c) => { pos.push(...p, ...q, ...r); for (let i = 0; i < 3; i++) col.push(c.r, c.g, c.b); };
  for (let a = 0; a < VX; a++) for (let b = 0; b < VX; b++) {
    const p00 = P(a, b), p10 = P(a + 1, b), p01 = P(a, b + 1), p11 = P(a + 1, b + 1), flip = (a + b + cx + cy) & 1;
    const ts = flip ? [[p00, p01, p11], [p00, p11, p10]] : [[p00, p01, p10], [p10, p01, p11]], qhi = Math.max(p00[1], p10[1], p01[1], p11[1]), qlo = Math.min(p00[1], p10[1], p01[1], p11[1]);
    ts.forEach((t, ti) => { const r = hash((bi + a) * 5 + ti + seed, (bj + b) * 7), hi = Math.max(t[0][1], t[1][1], t[2][1]), steep = qhi - qlo > .17;
      if (hi <= GL + .012) { gpos.push(...t[0], ...t[1], ...t[2]); return; }
      const mx = (t[0][0] + t[1][0] + t[2][0]) / 3 + cx + .5, my = (t[0][2] + t[1][2] + t[2][2]) / 3 + cy + .5, dr = roadDist(mx, my), pd = padDist(mx, my); let c;
      if (pd < .5) c = jit(TH.cobble, .1, r).offsetHSL(0, 0, -.04);
      else if (dr < .36) { c = jit(TH.cobble, .22, r); if (r > .86) c.offsetHSL(0, 0, .07); }
      else if (dr < .54) c = jit(TH.path, .1, r);
      else if (steep) c = jit(hi > 1.2 ? TH.cliff.clone().lerp(TH.b1b, .5) : TH.cliff, .12, r);
      else if (dr < .82) c = jit(TH.path, .08, r).lerp(TH.ground, .55);
      else c = jit(vn(mx * 1.2 + 4, my * 1.2) > .6 ? TH.ground2 : TH.ground, .1, r);
      tri(t[0], t[1], t[2], c); });
  }
  const edges = []; for (let s = 0; s < VX; s++) { edges.push([P(s, 0), P(s + 1, 0)], [P(s, VX), P(s + 1, VX)], [P(0, s), P(0, s + 1)], [P(VX, s), P(VX, s + 1)]); }
  const lv = [0, -.24, -.5, -.8, -1.15, -1.6], cs = [TH.soil, TH.b1b, TH.b1, TH.b1b, TH.b2];
  edges.forEach(([A, B], ei) => { const r = hash(bi * 3 + ei + seed, bj * 5 + ei), ys = (q, l) => l === 0 ? q[1] : l === 1 ? q[1] + lv[1] : Math.min(q[1] + lv[1], lv[l]);
    for (let l = 0; l < 5; l++) { const c = jit(cs[l], .08, r + l * .2), a0 = [A[0], ys(A, l), A[2]], b0 = [B[0], ys(B, l), B[2]], a1 = [A[0], ys(A, l + 1), A[2]], b1 = [B[0], ys(B, l + 1), B[2]]; tri(a0, b0, b1, c); tri(a0, b1, a1, c); } });
  const g = new THREE.Group(), geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); geo.computeVertexNormals();
  const m = new THREE.Mesh(geo, TMAT); m.castShadow = m.receiveShadow = true; g.add(m);
  if (gpos.length) { const gg = new THREE.BufferGeometry(); gg.setAttribute('position', new THREE.Float32BufferAttribute(gpos, 3)); g.add(new THREE.Mesh(gg, glowMat)); }
  g.position.copy(W3(cx + .5, cy + .5, 0)); return g;
}
const padStone = std(0x7c8492), padStone2 = std(0x9aa2b0);
function makeMap(idx) {
  mapIdx = idx; MAP = MAPS[idx]; TH = THEMES[MAP.theme]; seed = idx * 13 + 5;
  path = []; const wp = MAP.wp; for (let i = 0; i < wp.length - 1; i++) { let [x, y] = wp[i]; const [tx, ty] = wp[i + 1]; while (x !== tx || y !== ty) { path.push([x, y]); x += Math.sign(tx - x); y += Math.sign(ty - y); } } path.push(wp[wp.length - 1]);
  padList = MAP.pads.slice(); PLOTS = MAP.houses.slice(); buildRoad();
  LAKES = []; MAP.glow.forEach(([x, y]) => { LAKES.push([x, y, .5 + hash(x + seed, y) * .2]); [[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(([a, b]) => { if (hash(x + a + seed, (y + b) * 3) < .5) LAKES.push([x + a * .7, y + b * .7, .4]); }); });
  scene.background.set(TH.bg); scene.fog.color.set(TH.bg); scene.fog.density = TH.fog; hemi.color.set(TH.hemiS); hemi.groundColor.set(TH.hemiG); hemi.intensity = TH.hemiI; moon.color.set(TH.moon); moon.intensity = TH.moonI; renderer.toneMappingExposure = TH.exp;
  VH = new Float32Array((NV + 1) * (NV + 1)); for (let j = 0; j <= NV; j++) for (let i = 0; i <= NV; i++) VH[j * (NV + 1) + i] = groundH(i * VS - RG, j * VS - RG);
  const mo = { group: new THREE.Group(), cells: {}, places: [], batches: [], sprites: [], lights: [], extras: [], fallers: [], glowMat: new THREE.MeshBasicMaterial({ color: new THREE.Color(...TH.glow), fog: false }) };
  scene.add(mo.group); padMeshes = []; rings = {};
  const padKeys = new Set(padList.map(q => key(...q))), keep = (cx, cy) => { const dx = Math.abs(cx + .5 - N / 2) / (N / 2 + RG - .15), dy = Math.abs(cy + .5 - N / 2) / (N / 2 + RG - .15), m = Math.pow(dx * dx * dx + dy * dy * dy, 1 / 3) + (hash(cx + seed, cy * 3) - .5) * .2; return m < .97 || roadDist(cx + .5, cy + .5) < 1.3 || padDist(cx + .5, cy + .5) < 1.2; };
  let maxD = 0;
  for (let cx = -RG; cx < N + RG; cx++) for (let cy = -RG; cy < N + RG; cy++) { if (!keep(cx, cy)) continue;
    const g = buildChunk(cx, cy, mo.glowMat), c = { x: cx, y: cy, g, delay: (cx + cy + 2 * RG) / (2 * T) * 2.1 + hash(cx + seed, cy) * .3, odelay: hash(cx * 3 + seed, cy * 7) * .9 + (Math.abs(cx - 4.5) + Math.abs(cy - 4.5)) * .06 };
    maxD = Math.max(maxD, c.delay); mo.cells[key(cx, cy)] = c; mo.group.add(g);
    if (padKeys.has(key(cx, cy))) { const d1 = new THREE.Mesh(new THREE.CylinderGeometry(.42, .47, .07, 10), padStone); d1.position.y = PD + .035; d1.receiveShadow = true; const d2 = new THREE.Mesh(new THREE.CylinderGeometry(.3, .3, .08, 10), padStone2); d2.position.y = PD + .04; d2.receiveShadow = true;
      const ring = new THREE.Mesh(new THREE.RingGeometry(.33, .4, 28), new THREE.MeshBasicMaterial({ color: new THREE.Color(1.5, 1.05, .3), transparent: true, opacity: .9, depthWrite: false, fog: false })); ring.rotation.x = -Math.PI / 2; ring.position.y = PD + .085;
      const hit = new THREE.Mesh(new THREE.CylinderGeometry(.5, .5, 2, 8), new THREE.MeshBasicMaterial({ visible: false })); hit.position.y = 1; hit.userData.pad = [cx, cy]; g.add(d1, d2, ring, hit); rings[key(cx, cy)] = ring; padMeshes.push(hit); }
  }
  mo.maxD = maxD;
  // ---- props ----
  const PR = PROPS[MAP.theme], used = new Set();
  const cellKey = (x, y) => key(clamp(Math.floor(x), -RG, N + RG - 1), clamp(Math.floor(y), -RG, N + RG - 1));
  const put = (e, x, y, ry, sm = 1, dy = 0) => { const ck = cellKey(x, y); if (!mo.cells[ck]) return; mo.places.push({ id: e[0], s: e[1] * sm, x, y, h: hAt(x, y) + dy, ry, cell: ck, j: hash(Math.floor(x * 31) + seed, Math.floor(y * 17)) * .25 }); };
  const pick = (arr, r) => arr[Math.floor(r * arr.length) % arr.length];
  const free = (x, y, rd = .6, pm = .65) => roadDist(x, y) > rd && padDist(x, y) > pm && lakeD(x, y) > .12;
  const flame = (x, y, hh, c, size, light) => { const ck = cellKey(x, y); if (!mo.cells[ck]) return; const s = glow(c, size, .6); mo.sprites.push({ s, x, y, h: hh, cell: ck }); mo.group.add(s); if (light && mo.lights.length < 7) { const l = new THREE.PointLight(0xff8a30, 0, 4.5, 2); l.userData.i = 7; l.position.copy(W3(x, y, hh + .15)); mo.group.add(l); mo.lights.push(l); } };
  MAP.houses.forEach(([x, y], i) => { const e = PR.houses[i % PR.houses.length]; used.add(key(x, y)); put(e, x + .5, y + .5, (i % 2) * Math.PI / 2); put(pick(PR.deco, hash(x, y)), x + .5 + .4, y + .5 + .4, hash(x, y) * 6, .8); flame(x + .5, y + .5, PD + .35, 0xffb040, .55, false); });
  MAP.ruins.forEach(([x, y], i) => { if (!free(x + .5, y + .5, 1, 1)) return; used.add(key(x, y)); put(PR.land[i % PR.land.length], x + .5, y + .5, hash(x + 3, y) * 6); });
  const L = path.length - 1;
  for (let d = .7; d < L - .6; d += .5) { const u = d / L, q = CURVE.getPoint(u), tg = CURVE.getTangent(u), i = Math.round(d * 2), side = i % 2 ? 1 : -1, r = hash(i + seed, 11), nx = -tg.z, nz = tg.x, x = q.x + nx * side * .6, y = q.z + nz * side * .6;
    if (!free(x, y, .5, .72)) continue;
    if (i % 6 === 3) { put(['flame-brazier-bbf74a', .34], x, y, 0); flame(x, y, hAt(x, y) + .36, 0xffa030, .7, true); }
    else if (r < .45) put(PR.fence, x, y, Math.atan2(-tg.z, tg.x));
    else if (r < .7) put(pick(PR.tuft, (r * 7) % 1), x, y, r * 6, 1.3);
    else if (r < .88) put(pick(PR.deco, (r * 13) % 1), q.x + nx * side * .8, q.z + nz * side * .8, r * 6, .8); }
  for (let x = -RG; x < N + RG; x++) for (let y = -RG; y < N + RG; y++) { if (used.has(key(x, y)) || !mo.cells[key(x, y)]) continue; const R = n => hash(x * 7 + n + seed, y * 11 + n * 3), dc = roadDist(x + .5, y + .5), cnt = dc > 2.2 ? 3 : dc > 1.3 ? 2 : 1;
    for (let i = 0; i < cnt; i++) { const px = x + R(20 + i), py = y + R(30 + i); if (!free(px, py, .8, .78)) continue; const hh = hAt(px, py);
      if (hh > 1.25) { if (R(40 + i) < .6) put(pick(PR.rocks, R(10 + i)), px, py, R(50 + i) * 6, 1 + R(60 + i) * .8); }
      else if (roadDist(px, py) > 1.15) put(pick(PR.trees, R(10 + i)), px, py, R(40 + i) * 6, .8 + R(50 + i) * .45, -.02);
      else if (R(60 + i) < .5) put(pick(PR.rocks, R(10 + i)), px, py, R(40 + i) * 6, .65); else put(pick(PR.deco, R(10 + i)), px, py, R(40 + i) * 6, .85); }
    if (R(6) < .35) { const px = x + R(7), py = y + R(8); if (free(px, py, .8, .78)) put(pick(PR.rocks, R(9)), px, py, R(3) * 6, .7 + R(4) * .6); }
    for (let i = 0; i < 3; i++) { const px = x + R(80 + i), py = y + R(90 + i); if (R(70 + i) < .75 && free(px, py, .45, .58)) put(pick(PR.tuft, R(75 + i)), px, py, R(95 + i) * 6); } }
  MAP.glow.forEach(([x, y], i) => { if (!mo.cells[key(x, y)]) return; const s = glow(TH.glowC, 2.6, .16); mo.sprites.push({ s, x: x + .5, y: y + .5, h: .5, cell: key(x, y) }); mo.group.add(s); if (i % 2 === 0) { const l = new THREE.PointLight(TH.lightC, 0, 6, 2); l.userData.i = 5; l.position.copy(W3(x + .5, y + .5, .6)); mo.group.add(l); mo.lights.push(l); } });
  const cnt = {}; mo.places.forEach(q => { q.i = cnt[q.id] = (cnt[q.id] || 0) + 1; q.i--; });
  for (const id in cnt) mo.batches[id] = partsOf(id).map(pt => { const im = new THREE.InstancedMesh(pt.geo, pt.mat, cnt[id]); im.castShadow = im.receiveShadow = true; im.frustumCulled = false; mo.group.add(im); return { im, m: pt.m }; });
  // ---- entrance gate and beacon (land last) ----
  const a0 = path[0], t0 = CURVE.getTangent(0), gate = new THREE.Group(); gate.add(cloneStatic('arched-cemetery-gate-bdca7c', .3)); gate.rotation.y = Math.atan2(-t0.z, t0.x) + Math.PI / 2; gate.position.copy(W3(a0[0] + .5, a0[1] + .5, PT));
  [-1, 1].forEach(s => { const f = glow(0xffa030, .7, .7); f.position.set(s * .55, 1.25, 0); gate.add(f); });
  const ge = path[path.length - 1], beacon = new THREE.Group(); beacon.add(cloneStatic('signal-beacon-tower-9c0d1a', .27)); beacon.position.copy(W3(ge[0] + .5, ge[1] + .5, PT));
  mo.bflame = [0xffe9a0, 0xffb040, 0xff7a20].map((c, i) => { const s = glow(c, [1.2, 1.9, 2.9][i], [1, .6, .35][i]); s.position.y = 2.75; beacon.add(s); return s; });
  mo.blight = new THREE.PointLight(0xff9a40, 0, 15, 2); mo.blight.position.set(0, 3, 0); beacon.add(mo.blight);
  [gate, beacon].forEach((o, i) => { mo.group.add(o); mo.extras.push({ o, y0: PT, delay: maxD + .9 + i * .45, landed: false, cell: key(...(i ? ge : a0)) }); });
  // ---- particles ----
  const EN = 260, pp = new Float32Array(EN * 3); for (let i = 0; i < EN; i++) { pp[i * 3] = (Math.random() - .5) * T; pp[i * 3 + 1] = Math.random() * 5; pp[i * 3 + 2] = (Math.random() - .5) * T; }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pp, 3)); mo.pp = pp;
  mo.pts = new THREE.Points(geo, new THREE.PointsMaterial({ map: GT, color: TH.partC, size: TH.part === 'snow' ? .09 : .11, transparent: true, opacity: 0, blending: TH.part === 'snow' ? THREE.NormalBlending : THREE.AdditiveBlending, depthWrite: false })); mo.pts.frustumCulled = false; mo.group.add(mo.pts);
  return mo;
}
function disposeMap(mo) { scene.remove(mo.group); mo.group.traverse(o => { if (o.isInstancedMesh) o.dispose(); else if (o.isMesh && o.material === TMAT) o.geometry.dispose(); }); }

// ---------- map transition: pieces fall away, new pieces drop in, gate and beacon land last ----------
let TR = null, shake = 0;
const M4 = new THREE.Matrix4(), Q4 = new THREE.Quaternion(), E4 = new THREE.Euler(), V4 = new THREE.Vector3(), S4 = new THREE.Vector3(), M5 = new THREE.Matrix4();
function dropY(u) { if (u < 0) return null; if (u < .45) { const k = 1 - u / .45; return 15 * k * k; } if (u < .7) { const k = (u - .45) / .25; return .1 * Math.sin(k * Math.PI) * (1 - k); } return 0; }
function setPlaces(mo, fn) { for (const p of mo.places) { const o = fn(p); if (o === null) S4.set(0, 0, 0); else S4.setScalar(p.s); V4.copy(W3(p.x, p.y, p.h + (o || 0))); Q4.setFromEuler(E4.set(0, p.ry, 0)); M4.compose(V4, Q4, S4); for (const pt of mo.batches[p.id]) { M5.multiplyMatrices(M4, pt.m); pt.im.setMatrixAt(p.i, M5); } } for (const id in mo.batches) for (const pt of mo.batches[id]) pt.im.instanceMatrix.needsUpdate = true; }
function animMap(dt) {
  if (!TR) return; TR.t += dt; const t = TR.t, mo = MO;
  if (TR.phase === 'in') {
    for (const k in mo.cells) { const c = mo.cells[k], o = dropY(t - c.delay); c.g.visible = o !== null; c.g.position.y = o || 0; c.off = o; }
    setPlaces(mo, p => { const c = mo.cells[p.cell]; return dropY(t - c.delay - .35 - p.j); });
    for (const s of mo.sprites) { const o = dropY(t - mo.cells[s.cell].delay - .5); s.s.visible = o !== null; s.s.position.copy(W3(s.x, s.y, s.h + (o || 0))); }
    for (const e of mo.extras) { const o = dropY(t - e.delay); e.o.visible = o !== null; e.o.position.y = e.y0 + (o || 0); if (o !== null && t - e.delay > .45 && !e.landed) { e.landed = true; shake = .28; const p = e.o.position.clone(); for (let i = 0; i < 18; i++) spark(p, (Math.random() - .5) * 4, .8 + Math.random() * 2, (Math.random() - .5) * 4, 0xc8b89a, .7, .07); sfx('land'); } }
    const lit = clamp((t - mo.maxD - .6) / 1.2, 0, 1); mo.lights.forEach(l => l.intensity = l.userData.i * lit); mo.lit = lit; mo.pts.material.opacity = lit * (TH.part === 'snow' ? .9 : 1);
    if (t > mo.maxD + 2.4) { TR = null; for (const k in mo.cells) mo.cells[k].off = 0; onMapReady(); }
  } else {
    for (const k in mo.cells) { const c = mo.cells[k], u = t - c.odelay; c.off = u < 0 ? Math.sin(t * 40 + c.x) * .012 : -11 * u * u; c.g.position.y = c.off; c.g.rotation.z = u > 0 ? u * (hash(c.x, c.y) - .5) * .8 : 0; }
    setPlaces(mo, p => mo.cells[p.cell].off);
    for (const s of mo.sprites) { s.s.position.copy(W3(s.x, s.y, s.h + mo.cells[s.cell].off)); }
    for (const e of mo.extras) e.o.position.y = e.y0 + mo.cells[e.cell].off;
    for (const f of mo.fallers) f.o.position.y = f.y0 + mo.cells[f.cell].off;
    const lit = clamp(1 - t / 1.2, 0, 1); mo.lights.forEach(l => l.intensity = l.userData.i * lit); mo.lit = lit; mo.pts.material.opacity = lit; if (t < .5) shake = .12;
    if (t > 2.7) { const nx = TR.next; mo.fallers.forEach(f => scene.remove(f.o)); disposeMap(mo); MO = makeMap(nx.idx); nx.then && nx.then(); TR = { phase: 'in', t: 0 }; animMap(0); }
  }
}

// ---------- towers / enemies data ----------
const TD = {
  archer: { name: 'Flarebow loft', nk: '불화살 망루', cost: 60, range: [2.8, 3.1, 3.4], dmg: [10, 14, 19], cd: .6, up: [0,80,130], fly: 1, desc: 'Quick fire arrows. Reaches flying foes too.', dk: '불화살을 빠르게 쏴요. 하늘의 적도 맞혀요.', sym: '➶', col: 0xffd27a },
  bombard: { name: 'Powder mortar', nk: '화약 박격포', cost: 130, range: [2.6, 2.9, 3.2], dmg: [28, 40, 56], cd: 2.1, up: [0,160,230], splash: [.8, .9, 1], desc: 'A slow shell that bursts where it lands. Ground only.', dk: '느린 포탄이 떨어진 자리에서 터져요. 땅 위의 적만 맞혀요.', sym: '✹', col: 0xff8a3a },
  storm: { name: 'Stormglass pylon', nk: '폭풍 수정탑', cost: 100, range: [2.4, 2.7, 3], dmg: [8, 11, 15], cd: 1.2, up: [0,130,190], chain: [3, 4, 5], fly: 1, desc: 'Lightning leaps between foes and slows them. Reaches flyers.', dk: '번개가 적 사이를 튀면서 느리게 만들어요. 하늘의 적도 맞혀요.', sym: 'ϟ', col: 0x8ad0ff },
  guard: { name: 'Warden camp', nk: '파수꾼 막사', cost: 75, range: [1.5, 1.5, 1.5], dmg: [4, 6, 8], men: [2, 2, 3], hp: [60, 90, 130], up: [0,90,150], desc: 'Wardens stand on the road and hold foes in a fight.', dk: '파수꾼이 길에 서서 적을 붙잡고 싸워요.', sym: '⚔', col: 0x6aa0ff }
};
const tn = k => KO ? TD[k].nk : TD[k].name, td = k => KO ? TD[k].dk : TD[k].desc, TKEYS = ['archer', 'bombard', 'storm', 'guard'];
const ED = { skeleton: { hp: 16, sp: .65, dps: 4, coin: 4 }, rat: { hp: 7, sp: 1.2, dps: 2, coin: 2, intro: ['Cinder rat', 'Weak alone, but they pour in as a swarm.', '재불 쥐', '하나는 약하지만 떼로 쏟아져 들어와요.'] },
  spider: { hp: 14, sp: .95, dps: 3, coin: 4, ignore: 1, intro: ['Crypt spider', 'Too nimble for wardens to catch.', '지하 거미', '너무 날래서 파수꾼이 못 잡아요.'] }, slime: { hp: 32, sp: .5, dps: 4, coin: 5, split: 1, intro: ['Mire slug', 'Beat it and two smaller ones crawl out.', '늪 민달팽이', '쓰러뜨리면 작은 놈 둘이 기어 나와요.'] },
  bat: { hp: 12, sp: .85, dps: 0, coin: 5, fly: 1, intro: ['Ash bat', 'Flies over the road. Only flarebows and stormglass reach it.', '재 박쥐', '길 위를 날아서 지나가요. 불화살 망루와 폭풍 수정탑만 맞힐 수 있어요.'] }, boss: { hp: 150, sp: .45, dps: 14, coin: 30, intro: ['Orc warlord', 'Huge and slow. Hits hard.', '오크 대장', '크고 느려요. 아프게 때려요.'] } };

// ---------- state ----------
let S, speed = 1, paused = 0, zoom = 1, tool = null, sound = 0, actx = null, panX = 0, panZ = 0;
const AU={ctx:null,on:false,last:{}};
function auInit(){if(AU.ctx)return;const C=window.AudioContext||window.webkitAudioContext;if(!C)return;const c=new C();AU.ctx=c;
  AU.master=c.createGain();AU.master.gain.value=.55;const comp=c.createDynamicsCompressor();AU.master.connect(comp);comp.connect(c.destination);
  const len=Math.floor(c.sampleRate*1.7),ir=c.createBuffer(2,len,c.sampleRate);for(let ch=0;ch<2;ch++){const d=ir.getChannelData(ch);for(let i=0;i<len;i++)d[i]=(Math.random()*2-1)*Math.pow(1-i/len,2.6)}
  AU.rev=c.createConvolver();AU.rev.buffer=ir;const rg=c.createGain();rg.gain.value=.32;AU.rev.connect(rg);rg.connect(AU.master);
  const nb=c.createBuffer(1,c.sampleRate*2,c.sampleRate),nd=nb.getChannelData(0);for(let i=0;i<nd.length;i++)nd[i]=Math.random()*2-1;AU.noise=nb;
  const w=c.createBufferSource();w.buffer=nb;w.loop=true;const wf=c.createBiquadFilter();wf.type='lowpass';wf.frequency.value=380;const wg=c.createGain();wg.gain.value=.045;w.connect(wf);wf.connect(wg);wg.connect(AU.master);w.start();
  const lfo=c.createOscillator(),lg=c.createGain();lfo.frequency.value=.13;lg.gain.value=160;lfo.connect(lg);lg.connect(wf.frequency);lfo.start()}
function auEnv(g,t,a,d,v){g.gain.setValueAtTime(.0001,t);g.gain.exponentialRampToValueAtTime(v,t+a);g.gain.exponentialRampToValueAtTime(.0001,t+a+d)}
function auTone(type,f0,f1,dur,vol,rev,delay){const c=AU.ctx,t=c.currentTime+(delay||0),o=c.createOscillator(),g=c.createGain();o.type=type;o.frequency.setValueAtTime(f0,t);if(f1!==f0)o.frequency.exponentialRampToValueAtTime(Math.max(1,f1),t+dur);auEnv(g,t,.006,dur,vol);o.connect(g);g.connect(AU.master);if(rev)g.connect(AU.rev);o.start(t);o.stop(t+dur+.08)}
function auNoise(ft,f0,f1,q,dur,vol,rev,delay){const c=AU.ctx,t=c.currentTime+(delay||0),s=c.createBufferSource(),f=c.createBiquadFilter(),g=c.createGain();s.buffer=AU.noise;s.loop=true;f.type=ft;f.Q.value=q;f.frequency.setValueAtTime(f0,t);if(f1!==f0)f.frequency.exponentialRampToValueAtTime(Math.max(20,f1),t+dur);auEnv(g,t,.004,dur,vol);s.connect(f);f.connect(g);g.connect(AU.master);if(rev)g.connect(AU.rev);s.start(t,Math.random());s.stop(t+dur+.08)}
const SFX={
  click:()=>{auTone('triangle',880,660,.05,.14)},
  build:()=>{auNoise('bandpass',950,520,2.2,.07,.5);auNoise('bandpass',760,420,2.2,.07,.45,0,.1);auTone('sine',150,68,.2,.55,1,.19);auNoise('lowpass',600,150,.7,.16,.3,1,.19)},
  upgrade:()=>{[523.3,659.3,784,1046.5].forEach((f,i)=>{auTone('triangle',f,f,.26,.2,1,i*.075);auTone('sine',f*2,f*2,.2,.06,1,i*.075)})},
  sell:()=>{[880,659.3,440].forEach((f,i)=>auTone('triangle',f,f,.13,.18,0,i*.06));auNoise('highpass',4000,6000,1,.12,.08,0,.05)},
  arrow:()=>{auNoise('bandpass',2800,900,1.2,.1,.15);auTone('triangle',480,240,.06,.05)},
  cannon:()=>{auTone('sine',160,36,.38,.85,1);auNoise('lowpass',2200,180,.7,.24,.55,1)},
  boom:()=>{auTone('sine',95,28,.55,.9,1);auNoise('lowpass',1400,80,.6,.6,.7,1);auNoise('bandpass',900,300,1,.2,.25,1,.05)},
  zap:()=>{auNoise('highpass',3200,6500,.8,.17,.2,1);auTone('sawtooth',1900,200,.15,.08,1);auNoise('bandpass',5200,2400,6,.07,.2,0,.05);auNoise('bandpass',4200,2000,6,.06,.16,0,.11)},
  coin:()=>{auTone('sine',1318.5,1318.5,.07,.13,1);auTone('sine',1975.5,1975.5,.16,.11,1,.06)},
  die:()=>{auNoise('bandpass',520,170,1.5,.11,.3);auTone('triangle',300,100,.11,.12)},
  leak:()=>{[110,164.8,220.6].forEach(f=>auTone('sine',f,f*.985,1.4,.28,1));auNoise('lowpass',420,90,.7,.35,.3,1)},
  horn:()=>{[[196,0],[293.7,.24]].forEach(([f,d])=>{auTone('triangle',f,f,.55,.2,1,d);auTone('sine',f/2,f/2,.55,.16,1,d);auTone('sawtooth',f,f*.995,.5,.03,1,d)})},
  land:()=>{auTone('sine',88,30,.5,.95,1);auNoise('lowpass',1000,70,.6,.45,.6,1)},
  collapse:()=>{auNoise('lowpass',320,55,.7,2.6,.8,1);auTone('sine',56,27,2.3,.5,1);for(let i=0;i<7;i++)auNoise('lowpass',760,110,.8,.26,.32,1,.15+i*.3)}
};
function sfx(n){if(!AU.on||!AU.ctx)return;const now=performance.now(),gap={arrow:70,die:60,coin:60,zap:90}[n]||0;if(gap&&now-(AU.last[n]||0)<gap)return;AU.last[n]=now;try{SFX[n]&&SFX[n]()}catch(err){}}
function clearEntities() { if (!S) return; for (const e of S.en) scene.remove(e.g); for (const p of S.pr) { scene.remove(p.g); p.tr && p.tr.forEach(s => scene.remove(s)); } for (const f of S.fx) scene.remove(f.m); for (const c of S.coins) scene.remove(c.m); for (const f of S.men) scene.remove(f.g); for (const l of S.lt) scene.remove(l.o); S.en = []; S.pr = []; S.fx = []; S.coins = []; S.men = []; S.lt = []; }
function newState(run) { return { run, hp: 20, gold: 100, wave: 0, q: [], spawnT: 0, cd: 6, cdMax: 6, en: [], tw: {}, pr: [], fx: [], coins: [], men: [], lt: [], t: 0, ai: 1, over: 0, kills: 0, aiT: .5, seen: {}, stageT: 0, stage: 1, banner: null, done: {}, ready: false }; }
function onMapReady() { S.ready = true; S.cd = S.cdMax = 6; say(S.first ? 'Lantern Pass' : mname(MAP), S.first ? mname(MAP) + ' · ' + (KO ? '가만히 두면 알아서 플레이해요. 건설 자리를 누르면 직접 해요.' : 'It plays itself until you step in.') : (KO ? S.stage + '단계' : 'Stage ' + S.stage), 5); S.first = false; }
function stat(t, l = t.lv - 1) { const D = TD[t.type]; return { range: D.range[l], dmg: D.dmg[l], splash: D.splash && D.splash[l], chain: D.chain && D.chain[l], men: D.men && D.men[l], hp: D.hp && D.hp[l] }; }
const sellVal = t => Math.floor(t.spent * .65), upCost = t => TD[t.type].up[t.lv];

// ---------- characters ----------
const hpBg = new THREE.SpriteMaterial({ color: 0x000000, opacity: .7, transparent: true, depthTest: false });
const blobMat = new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: .35, depthWrite: false });
const blobGeo = new THREE.CircleGeometry(.5, 12);
function hpBar(g, y, col = 0xe0902a) { const bg = new THREE.Sprite(hpBg), fg = new THREE.Sprite(new THREE.SpriteMaterial({ color: col, depthTest: false })); [bg, fg].forEach(s => { s.center.set(0, .5); s.renderOrder = 10; }); bg.scale.set(.5, .06, 1); fg.scale.set(.46, .04, 1); bg.position.set(-.25, y, 0); fg.position.set(-.23, y, 0); g.add(bg, fg); bg.visible = fg.visible = false; g.userData.fg = fg; g.userData.bg = bg; }
function mkChar(kindName, mul = 1) { const [id, s, clip] = CHARS[kindName], g = new THREE.Group(), m = SkeletonUtils.clone(G[id].scene); m.scale.setScalar(s * mul); m.traverse(o => { if (o.isMesh) { o.castShadow = false; o.frustumCulled = false; } }); g.add(m);
  const mixer = new THREE.AnimationMixer(m), cl = G[id].animations.find(a => a.name === clip) || G[id].animations[0]; if (cl) mixer.clipAction(cl).play(); g.userData.mixer = mixer; g.userData.m = m;
  const b = new THREE.Mesh(blobGeo, blobMat); b.rotation.x = -Math.PI / 2; b.position.y = .012; const w = kindName === 'boss' ? .7 : kindName === 'slime' ? .45 : .34; b.scale.setScalar(w * mul); g.add(b); g.userData.blob = b; return g; }
function mkEnemy(type, small) { const g = mkChar(type, small ? .62 : 1), fly = !!ED[type].fly; if (fly) { g.userData.m.position.y = .95; } hpBar(g, type === 'boss' ? 1.05 : fly ? 1.35 : .62, type === 'boss' ? 0xe5483a : 0xe0902a); const eg = glow(type === 'boss' ? 0xff2010 : 0xff6a20, .3, .5); eg.position.y = fly ? 1.05 : type === 'boss' ? .75 : .36; if (type === 'skeleton' || type === 'boss') g.add(eg); return g; }

// ---------- towers ----------
const stoneM = std(0x6a6460), stoneD = std(0x4a4642), goldM = new THREE.MeshBasicMaterial({ color: new THREE.Color(2.4, 1.5, .3) }), crystalM = new THREE.MeshBasicMaterial({ color: new THREE.Color(.7, 1.8, 3) });
function mk(mat, geo, sx, sy, sz, x, y, z, parent) { const m = new THREE.Mesh(geo, mat); m.scale.set(sx, sy, sz); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; parent && parent.add(m); return m; }
function buildTower(t) { if (t.g) scene.remove(t.g); const g = new THREE.Group(), L = t.lv, ty = t.type; g.position.copy(W3(t.x + .5, t.y + .5, PD + .06)); t.f = []; t.piv = null; t.orb = null;
  if (ty === 'archer') { const s = .105 + L * .018; g.add(cloneStatic('watchtower-140f78', s)); t.top = 9.45 * s * .8; const f1 = glow(0xffa030, .9), f2 = glow(0xffe9a0, .45); f1.position.y = 9.45 * s + .05; f2.position.y = 9.45 * s; g.add(f1, f2); t.f.push(f1, f2); }
  else if (ty === 'bombard') { const bh = .2 + L * .07; mk(stoneD, new THREE.CylinderGeometry(.34, .4, bh, 8), 1, 1, 1, 0, bh / 2, 0, g); mk(stoneM, new THREE.CylinderGeometry(.38, .38, .05, 8), 1, 1, 1, 0, bh + .025, 0, g);
    const piv = new THREE.Group(); piv.position.y = bh + .05; const c = cloneStatic('deck-cannon-17849e', .3 + L * .05); piv.add(c); g.add(piv); t.piv = piv; t.top = bh + .3; const f1 = glow(0xff5a1a, .5, .6); f1.position.y = bh + .2; g.add(f1); t.f.push(f1); }
  else if (ty === 'storm') { const s = .42 + L * .09; mk(stoneD, new THREE.CylinderGeometry(.36, .42, .14, 8), 1, 1, 1, 0, .07, 0, g); const c = cloneStatic('lair-crystal-column-877d1a', s); c.position.y = .12; g.add(c); t.top = .12 + 1.64 * s;
    const core = mk(crystalM, new THREE.OctahedronGeometry(.1 + L * .02), 1, 1.5, 1, 0, t.top + .18, 0, g); core.castShadow = false; t.cry = core; const f1 = glow(0x6ac0ff, 1.1, .8); f1.position.y = t.top + .18; g.add(f1); t.f.push(f1);
    t.orb = []; for (let i = 0; i < L; i++) { const r = cloneStatic('glowing-rune-stone-5a5558', .28); g.add(r); t.orb.push(r); const a = i / L * Math.PI * 2 + .6; r.position.set(Math.cos(a) * .34, .1, Math.sin(a) * .34); r.rotation.y = -a; }
    const l = new THREE.PointLight(0x5aa8ff, 2.2, 3.2, 2); l.position.y = t.top; g.add(l); }
  else { const c = cloneStatic('camp-tent-3c5c89', .17 + L * .015); c.position.set(-.06, 0, -.04); g.add(c); const b = cloneStatic('tattered-warning-banner-772efa', .13 + L * .02); b.position.set(.3, 0, .28); g.add(b); t.top = .5; const f1 = glow(0xffa030, .5, .7); f1.position.set(.28, .12, -.3); g.add(f1); t.f.push(f1); }
  for (let i = 0; i < L; i++) mk(goldM, SPH, .07, .07, .07, -.14 + i * .14, .06, .46, g).castShadow = false;
  t.g = g; t.pop = .25; scene.add(g); }
function spawnMen(t) { const D = TD.guard, L = t.lv - 1; S.men.filter(m => m.t === t).forEach(f => scene.remove(f.g)); S.men = S.men.filter(m => m.t !== t);
  let bi = 0, bd = 99; path.forEach((p, i) => { const d = Math.hypot(p[0] - t.x, p[1] - t.y); if (d < bd) { bd = d; bi = i; } }); t.d0 = clamp(bi, 1, path.length - 2);
  const n = D.men[L]; for (let i = 0; i < n; i++) { const g = mkChar('guard'); hpBar(g, .62, 0x5ac8ff); scene.add(g); S.men.push({ t, g, slot: i, d: t.d0 + (i - (n - 1) / 2) * .42, hp: D.hp[L], max: D.hp[L], dead: 0, rt: 0, eng: 0, dmg: D.dmg[L] }); } }
function canBuild(pad, type) { return S.ready && !TR && !S.tw[key(...pad)] && S.gold >= TD[type].cost; }
function place(pad, type) { const k = key(...pad); if (!canBuild(pad, type)) return false; S.gold -= TD[type].cost; const t = { x: pad[0], y: pad[1], type, lv: 1, cd: 0, fl: 0, spent: TD[type].cost, key: k, pad }; S.tw[k] = t; buildTower(t); if (type === 'guard') spawnMen(t); sfx('build'); burst(W3(t.x + .5, t.y + .5, PD + .3), 0xffd070, 10); return true; }
function upgrade(t) { if (t.lv >= 3) return false; const c = upCost(t); if (S.gold < c) return false; S.gold -= c; t.spent += c; t.lv++; buildTower(t); if (t.type === 'guard') spawnMen(t); sfx('upgrade'); burst(W3(t.x + .5, t.y + .5, PD + .5), 0xffe090, 14); return true; }
function sell(t) { S.gold += sellVal(t); scene.remove(t.g); S.men.filter(m => m.t === t).forEach(m => scene.remove(m.g)); S.men = S.men.filter(m => m.t !== t); delete S.tw[t.key]; sfx('sell'); burst(W3(t.x + .5, t.y + .5, PD + .3), 0xc0c0c0, 8); }

// ---------- fx ----------
function spark(p, vx, vy, vz, col, life, size, bone) { const m = new THREE.Mesh(BOX, bone ? stoneM : bas(col)); m.scale.setScalar(size); m.position.copy(p); scene.add(m); S.fx.push({ m, vx, vy, vz, l: life, life, s: size, bone }); }
function burst(p, col, n) { for (let i = 0; i < n; i++) spark(p, (Math.random() - .5) * 2.4, 1 + Math.random() * 2.5, (Math.random() - .5) * 2.4, col, .55, .05); }
function flash(p, size, col, life) { const s = glow(col, size, 1); s.position.copy(p); scene.add(s); S.fx.push({ m: s, vx: 0, vy: 0, vz: 0, l: life, life, s: size, spr: 1 }); }

// ---------- waves ----------
function makeWave(n) { const types = ['skeleton']; if (n >= 2) types.push('rat'); if (n >= 3) types.push('spider'); if (n >= 4) types.push('slime'); if (n >= 6) types.push('bat');
  const q = [], total = 7 + n * 2; let i = 0; while (q.length < total) { const t = types[Math.floor(hash(n * 17 + i, i + 3) * types.length)]; i++; const pack = t === 'rat' ? 4 : 1; for (let k = 0; k < pack; k++) q.push({ t, dt: t === 'rat' ? .22 : .85 }); }
  const un = { rat: 2, spider: 3, slime: 4, bat: 6 }; for (const t in un) if (un[t] === n) { const pk = t === 'rat' ? 4 : 2; for (let k = 0; k < pk; k++) q.unshift({ t, dt: t === 'rat' ? .22 : .9 }); }
  if (n % 5 === 0) q.push({ t: 'boss', dt: 2 }); return q; }
function spawn(type, d0 = 0, hpScale = 1, small = 0) { const D = ED[type], hp = D.hp * Math.pow(1.13, Math.max(0, S.wave - 1)) * hpScale, g = mkEnemy(type, small); scene.add(g);
  const e = { type, d: d0, hp, max: hp, sp: D.sp * (.95 + hash(S.kills + S.en.length, S.wave) * .1), ph: Math.random() * 6, g, slow: 0, blk: null, fly: !!D.fly, small }; S.en.push(e); return e; }
const posOf = e => { if (e.fly) { const r = Math.min(1, e.d / (path.length - 1)), a = path[0], b = path[path.length - 1]; return [a[0] + .5 + (b[0] - a[0]) * r, a[1] + .5 + (b[1] - a[1]) * r]; } return posAt(e.d); };
function say(title, sub, t) { S.banner = { t, title, sub }; }

// ---------- Auto keeper ----------
function covers(x, y, r) { let n = 0; for (const p of path) if (Math.hypot(p[0] + .5 - x, p[1] + .5 - y) <= r) n++; return n; }
const AIORD = ['archer', 'guard', 'archer', 'storm', 'bombard', 'archer', 'storm', 'guard', 'bombard', 'archer', 'storm', 'bombard'];
function aiStep() { const cnt = Object.keys(S.tw).length, type = AIORD[cnt % AIORD.length], free = padList.filter(p => !S.tw[key(...p)]), ts = Object.values(S.tw).sort((a, b) => a.lv - b.lv), low = ts[0];
  if (free.length && S.gold >= TD[type].cost && (cnt < 4 || !low || low.lv >= 2 || S.gold >= TD[type].cost + 60)) { let best = null, bs = -1; for (const p of free) { const s = covers(p[0] + .5, p[1] + .5, TD[type].range[0]) + hash(p[0], p[1] + S.run) * .5; if (s > bs) { bs = s; best = p; } } if (best && place(best, type)) return; }
  if (low && low.lv < 3 && S.gold >= upCost(low) + 10) upgrade(low); }

// ---------- map change ----------
function leaveMap(next) { closePop(); setTool(null); S.ready = false; for (const k in S.tw) { const t = S.tw[k]; MO.fallers.push({ o: t.g, y0: t.g.position.y, cell: k }); } S.men.forEach(m => scene.remove(m.g)); S.men = []; S.pr.forEach(p => { scene.remove(p.g); p.tr && p.tr.forEach(s => scene.remove(s)); }); S.pr = []; TR = { phase: 'out', t: 0, next }; sfx('collapse'); }
function nextStage() { let refund = 0; for (const k in S.tw) refund += sellVal(S.tw[k]); const nx = (mapIdx + 1) % MAPS.length;
  leaveMap({ idx: nx, then: () => { S.tw = {}; S.hp = Math.min(20, S.hp + 5); S.gold += 40 + refund; S.stage++; } }); }
function restart() { const run = S.run + 1; leaveMap({ idx: 0, then: () => { clearEntities(); S = newState(run); S.first = true; } }); }

// ---------- update ----------
function update(dt) { S.t += dt; if (S.banner) S.banner.t -= dt;
  if (S.over) { S.over -= dt; if (S.over <= 0 && !TR) { S.over = 0; restart(); } return fxStep(dt); }
  if (!S.ready || TR) return fxStep(dt);
  if (S.ai) { S.aiT -= dt; if (S.aiT <= 0) { S.aiT = .9; aiStep(); } }
  if (S.stageT > 0) { S.stageT -= dt; if (S.stageT <= 0) { S.stageT = 0; nextStage(); return; } }
  else if (!S.q.length && S.en.length === 0) { if (S.wave > 0 && S.wave % 5 === 0 && !S.done[S.wave]) { S.done[S.wave] = 1; S.stageT = 3; say(KO ? '단계 클리어' : 'Stage cleared', (KO ? '다음 맵: ':'Next map: ') + mname(MAPS[(mapIdx + 1) % MAPS.length]), 3); }
    else { S.cd -= dt; if (S.cd <= 0) { S.wave++;sfx('horn'); S.q = makeWave(S.wave); S.spawnT = 0; S.cdMax = Math.max(5, 9 - S.wave * .2); S.cd = S.cdMax; } } }
  if (S.q.length) { S.spawnT -= dt; if (S.spawnT <= 0) { const s = S.q.shift(); S.spawnT = s.dt; spawn(s.t); if (ED[s.t].intro && !S.seen[s.t]) { S.seen[s.t] = 1; say((KO ? '처음 보는 적: ':'First sighting: ') + ED[s.t].intro[KO ? 2 : 0], ED[s.t].intro[KO ? 3 : 1], 4.5); } } }
  for (const e of S.en) { e.slow -= dt; if (e.blk && (e.blk.dead || e.blk.hp <= 0)) e.blk = null;
    if (!e.blk && !ED[e.type].ignore && !e.fly) { for (const f of S.men) { if (f.dead || f.hp <= 0 || f.eng >= 2) continue; if (e.d >= f.d - .5 && e.d <= f.d + .05) { e.blk = f; f.eng++; break; } } }
    if (e.blk) { e.blk.hp -= ED[e.type].dps * dt; e.hp -= e.blk.dmg * dt; if (e.blk.hp <= 0) { e.blk.dead = 1; e.blk.rt = 7; scene.remove(e.blk.g); e.blk = null; } if (e.hp <= 0 && !e.dead) kill(e); }
    else e.d += e.sp * (e.slow > 0 ? .5 : 1) * (e.fly ? 1.5 : 1) * dt;
    if (!e.dead && e.d >= path.length - 1) { e.dead = 1; S.hp -= e.type === 'boss' ? 5 : 1; shake = .15; sfx('leak'); if (S.hp <= 0) { S.hp = 0; S.over = 4.5; say(KO ? S.wave + '웨이브에서 등불이 꺼졌어요' : 'The lantern went dark on wave ' + S.wave, KO ? '잠시 뒤 새 판이 저절로 시작돼요…' : 'A fresh run begins shortly…', 4.5); } } }
  for (const f of S.men) { if (f.dead) { f.rt -= dt; if (f.rt <= 0) { f.dead = 0; f.hp = f.max; scene.add(f.g); } } else if (f.hp < f.max && f.eng === 0) f.hp = Math.min(f.max, f.hp + 3 * dt); }
  for (const f of S.men) f.eng = S.en.filter(e => e.blk === f && !e.dead).length;
  for (const k in S.tw) { const t = S.tw[k], D = TD[t.type]; if (t.type === 'guard') continue; t.cd -= dt; t.fl -= dt; if (t.cd > 0) continue; const st = stat(t), cx = t.x + .5, cy = t.y + .5;
    let tg = null, bd = -1; for (const e of S.en) { if (e.dead || (e.fly && !D.fly)) continue; const [ex, ey] = posOf(e); if (Math.hypot(ex - cx, ey - cy) <= st.range && e.d > bd) { bd = e.d; tg = e; } } if (!tg) continue;
    t.cd = D.cd * Math.pow(.92, t.lv - 1); t.fl = .12; const from = W3(cx, cy, PD + .06 + t.top);
    if (t.type === 'archer') { const g = new THREE.Group(); g.add(glow(0xffb040, .3), glow(0xfff0c0, .14)); scene.add(g); const tr = [0, 1, 2].map(() => { const s = glow(0xff9030, .16, .5); scene.add(s); return s; }); S.pr.push({ kind: 'arrow', tg, dmg: st.dmg, x: from.x, y: from.y, z: from.z, sp: 7, g, tr, hist: [] }); sfx('arrow'); }
    else if (t.type === 'bombard') { const [tx, ty] = posOf(tg), to = W3(tx, ty, PT), g = new THREE.Group(); mk(std(0x222222), SPH, .14, .14, .14, 0, 0, 0, g); g.add(glow(0xff6a20, .3)); scene.add(g); S.pr.push({ kind: 'shell', from: from.clone(), to, t: 0, T: 1, dmg: st.dmg, splash: st.splash, g }); if (t.piv) t.piv.rotation.y = Math.atan2(to.x - from.x, to.z - from.z); flash(from, .9, 0xffa040, .15); sfx('cannon'); }
    else { let cur = tg; const hit = [tg], pts = [from.clone()]; for (let i = 1; i < st.chain; i++) { let nx = null, nd = 99; const [cx2, cy2] = posOf(cur); for (const e of S.en) { if (e.dead || hit.includes(e)) continue; const [ex, ey] = posOf(e), d = Math.hypot(ex - cx2, ey - cy2); if (d < 1.5 && d < nd) { nd = d; nx = e; } } if (!nx) break; hit.push(nx); cur = nx; }
      for (const e of hit) { const [ex, ey] = posOf(e); pts.push(W3(ex, ey, e.fly ? 1.1 : .4)); damage(e, st.dmg); e.slow = 2; }
      const vs = []; for (let i = 0; i < pts.length - 1; i++) { const a = pts[i], b = pts[i + 1]; for (let j = 0; j <= 6; j++) { const u = j / 6, jj = (j > 0 && j < 6) ? .22 : 0; vs.push(a.x + (b.x - a.x) * u + (Math.random() - .5) * jj, a.y + (b.y - a.y) * u + (Math.random() - .5) * jj, a.z + (b.z - a.z) * u + (Math.random() - .5) * jj); } }
      const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(vs, 3)); const line = new THREE.Line(geo, new THREE.LineBasicMaterial({ color: new THREE.Color(1.5, 3, 5), transparent: true, fog: false })); scene.add(line); S.lt.push({ o: line, l: .18 }); pts.slice(1).forEach(p => flash(p, .5, 0x8ad0ff, .2)); sfx('zap'); } }
  for (const p of S.pr) { if (p.kind === 'arrow') { if (p.tg.dead) { p.dead = 1; continue; } const [tx, ty] = posOf(p.tg), tp = W3(tx, ty, p.tg.fly ? 1.1 : .42), dx = tp.x - p.x, dy = tp.y - p.y, dz = tp.z - p.z, dist = Math.hypot(dx, dy, dz);
      p.hist.push(new THREE.Vector3(p.x, p.y, p.z)); if (p.hist.length > 12) p.hist.shift();
      if (dist < .2) { p.dead = 1; damage(p.tg, p.dmg); burst(tp, 0xffd070, 3); } else { p.x += dx / dist * p.sp * dt; p.y += dy / dist * p.sp * dt; p.z += dz / dist * p.sp * dt; } }
    else { p.t += dt / p.T; const u = Math.min(1, p.t); p.x = p.from.x + (p.to.x - p.from.x) * u; p.z = p.from.z + (p.to.z - p.from.z) * u; p.y = p.from.y + (p.to.y - p.from.y) * u + Math.sin(u * Math.PI) * 1.2;
      if (u >= 1) { p.dead = 1; const to = p.to; for (const e of S.en) { if (e.dead || e.fly) continue; const [ex, ey] = posOf(e), q = W3(ex, ey, 0); if (Math.hypot(q.x - to.x, q.z - to.z) <= p.splash) damage(e, p.dmg); } burst(to.clone().setY(.35), 0xff7a20, 16); flash(to.clone().setY(.45), 1.6, 0xff8a30, .3); shake = Math.max(shake, .08); sfx('boom'); } } }
  for (const c of S.coins) { c.t += dt; c.m.rotation.y += dt * 4; c.m.position.y = c.y0 + Math.abs(Math.sin(c.t * 4)) * .07 + (c.t > .9 ? (c.t - .9) * 6 : 0); if (c.t > 1.15) { c.dead = 1; S.gold += c.v; sfx('coin'); } }
  fxStep(dt);
  for (const p of S.pr) if (p.dead) { scene.remove(p.g); p.tr && p.tr.forEach(s => scene.remove(s)); }
  for (const e of S.en) if (e.dead) scene.remove(e.g);
  for (const c of S.coins) if (c.dead) scene.remove(c.m);
  S.en = S.en.filter(e => !e.dead); S.pr = S.pr.filter(p => !p.dead); S.coins = S.coins.filter(c => !c.dead); }
function fxStep(dt) { for (const f of S.fx) { if (f.spr) { f.l -= dt; f.m.material.opacity = Math.max(0, f.l / f.life); continue; } f.vy -= 9 * dt; f.m.position.x += f.vx * dt; f.m.position.y += f.vy * dt; f.m.position.z += f.vz * dt; if (f.m.position.y < PT && f.bone) { f.m.position.y = PT; f.vy = 0; f.vx *= .8; f.vz *= .8; } f.l -= dt; if (!f.bone) f.m.scale.setScalar(f.s * Math.max(0, f.l / f.life)); f.m.rotation.x += dt * 5; }
  for (const l of S.lt) { l.l -= dt; l.o.material.opacity = Math.max(0, l.l / .18); }
  for (const f of S.fx) if (f.l <= 0) scene.remove(f.m); for (const l of S.lt) if (l.l <= 0) scene.remove(l.o); S.fx = S.fx.filter(f => f.l > 0); S.lt = S.lt.filter(l => l.l > 0); }
function damage(e, d) { if (e.dead) return; e.hp -= d; if (e.hp <= 0) kill(e); }
function kill(e) { if (e.dead) return; e.dead = 1; S.kills++; const [ex, ey] = posOf(e), v = W3(ex, ey, e.fly ? 1 : .4), D = ED[e.type];
  for (let i = 0; i < 4; i++) spark(v, (Math.random() - .5) * 2, 1.5 + Math.random() * 2, (Math.random() - .5) * 2, 0, 1, .06, 1); burst(v, 0xffa040, 6);
  const val = Math.round((D.coin + Math.floor(S.wave / 3)) * (e.small ? .5 : 1)), n = e.type === 'boss' ? 4 : 1;
  for (let i = 0; i < n; i++) { const m = cloneStatic('gold-coin-29afc1', 3.2); m.traverse(o => { if (o.isMesh) o.castShadow = false; }); const p = W3(ex + (Math.random() - .5) * .3, ey + (Math.random() - .5) * .3, PT + .12); m.position.copy(p); scene.add(m); S.coins.push({ m, v: Math.max(1, Math.round(val / n)), t: Math.random() * .2, y0: p.y }); }
  if (D.split && !e.small) for (let i = 0; i < 2; i++) { const s = spawn('slime', Math.max(0, e.d - i * .18), .4, 1); s.sp *= 1.15; }
  sfx('die'); }

// ---------- per-frame visuals ----------
function sync(t, adt) {
  for (const e of S.en) { const [x, y] = posOf(e), [nx, ny] = posOf({ fly: e.fly, d: Math.min(e.d + .1, path.length - 1) }), g = e.g, u = g.userData;
    g.position.copy(W3(x, y, PT)); if (!e.blk && (nx !== x || ny !== y)) g.rotation.y = Math.atan2(nx - x, ny - y);
    if (e.fly) u.m.position.y = .95 + Math.sin(t * 3 + e.ph) * .08;
    u.mixer.update(adt * (e.blk ? .4 : e.slow > 0 ? .5 : 1) * (e.type === 'boss' ? .8 : 1.15));
    const dm = e.hp < e.max; u.fg.visible = u.bg.visible = dm; if (dm) u.fg.scale.x = .46 * Math.max(0, e.hp / e.max); }
  for (const f of S.men) { if (f.dead) continue; const [x, y] = posAt(f.d); f.g.position.copy(W3(x, y, PT)); const eng = S.en.find(e => e.blk === f), u = f.g.userData;
    if (eng) { const [ex, ey] = posAt(eng.d); f.g.rotation.y = Math.atan2(ex - x, ey - y); u.m.rotation.x = Math.sin(t * 12 + f.slot) * .12; } else { const [px, py] = posAt(Math.max(0, f.d - .3)); f.g.rotation.y = Math.atan2(px - x, py - y); u.m.rotation.x = 0; }
    u.mixer.update(adt * (eng ? 2.2 : 1)); const dm = f.hp < f.max; u.fg.visible = u.bg.visible = dm; if (dm) u.fg.scale.x = .46 * Math.max(0, f.hp / f.max); }
  for (const k in S.tw) { const tw = S.tw[k], fl = 1 + Math.sin(t * 13 + tw.x * 3) * .12 + (tw.fl > 0 ? .4 : 0); tw.f.forEach(s => s.scale.setScalar(s.userData.b * fl));
    if (tw.pop > 0) { tw.pop -= adt; const k2 = 1 - clamp(tw.pop / .25, 0, 1); tw.g.scale.setScalar(.3 + .7 * k2 + Math.sin(k2 * Math.PI) * .15); }
    if (tw.type === 'storm') { tw.cry.rotation.y = t * 1.6; tw.cry.position.y = tw.top + .18 + Math.sin(t * 2) * .04; }
    if (tw.type === 'bombard' && tw.piv && S.en.length && tw.fl <= 0) { let b = null, bd = -1; const cx = tw.x + .5, cy = tw.y + .5, r = stat(tw).range; for (const e of S.en) { if (e.fly) continue; const [ex, ey] = posOf(e); if (Math.hypot(ex - cx, ey - cy) <= r && e.d > bd) { bd = e.d; b = [ex - cx, ey - cy]; } } if (b) tw.piv.rotation.y = Math.atan2(b[0], b[1]); } }
  for (const p of S.pr) { p.g.position.set(p.x, p.y, p.z); if (p.kind === 'arrow') p.tr.forEach((s, i) => { const h = p.hist[Math.max(0, p.hist.length - 1 - (i + 1) * 3)]; if (h) s.position.copy(h); s.scale.setScalar(.16 - i * .04); }); }
  const mo = MO, lit = TR ? (mo.lit || 0) : 1, fl = 1 + Math.sin(t * 11) * .06 + Math.sin(t * 23) * .04; mo.bflame.forEach((s, i) => s.scale.setScalar(s.userData.b * fl * (1 + Math.sin(t * 5 + i) * .05))); mo.blight.intensity = 32 * fl * lit;
  if (!TR) { mo.lights.forEach((l, i) => l.intensity = l.userData.i * (1 + Math.sin(t * 2.3 + i * 2) * .18)); mo.sprites.forEach((s, i) => s.s.scale.setScalar(s.s.userData.b * (1 + Math.sin(t * 12 + i) * .12))); }
  const a = .5 + .5 * Math.sin(t * 1.4); mo.glowMat.color.setRGB(TH.glow[0] * (.8 + a * .4), TH.glow[1] * (.8 + a * .4), TH.glow[2] * (.8 + a * .4));
  const pa = mo.pp, n = pa.length / 3, snow = TH.part === 'snow', sp = TH.part === 'spore' ? .005 : .012; for (let i = 0; i < n; i++) { if (snow) { pa[i * 3 + 1] -= .012 + (i % 5) * .003; pa[i * 3] += Math.sin(t * .8 + i) * .003; if (pa[i * 3 + 1] < 0) pa[i * 3 + 1] = 5; } else { pa[i * 3 + 1] += sp + (i % 5) * .003; pa[i * 3] += Math.sin(t + i) * .002; if (pa[i * 3 + 1] > 5) pa[i * 3 + 1] = 0; } } mo.pts.geometry.attributes.position.needsUpdate = true;
  for (const p of padList) { const k = key(...p), r = rings[k]; if (r) { r.visible = !S.tw[k]; r.material.opacity = .5 + .4 * Math.sin(t * 3 + p[0]); } }
}

// ---------- camera ----------
let az = Math.PI / 4, el = .66, azT = az, elT = el;
function camDist() { const asp = Math.max(2, innerWidth) / Math.max(2, innerHeight), tn = Math.tan(camera.fov * Math.PI / 360); return Math.max(5.6 / tn, 7.3 / (asp * tn)) / zoom; }
function cam(t, dt) { az += (azT - az) * .15; el += (elT - el) * .15; const d = camDist(), a = az + Math.sin(t * .12) * .02, tgt = new THREE.Vector3(panX, .35, .2 + panZ); shake = Math.max(0, shake - dt * .6);
  camera.position.set(tgt.x + Math.sin(a) * Math.cos(el) * d + (Math.random() - .5) * shake, tgt.y + Math.sin(el) * d + (Math.random() - .5) * shake, tgt.z + Math.cos(a) * Math.cos(el) * d); camera.lookAt(tgt); }
function resize() { const w = Math.max(2, innerWidth), h = Math.max(2, innerHeight), pr = clamp(540 / h, .45, 1) * Math.min(devicePixelRatio || 1, 1.5); renderer.setPixelRatio(pr); composer.setPixelRatio(pr); renderer.setSize(w, h); composer.setSize(w, h); camera.aspect = w / h; camera.updateProjectionMatrix(); }
addEventListener('resize', resize); resize();

// ---------- UI ----------
const pop = $('pop'); let popMode = null, popPad = null, popSig = '', prevB = null;
const stars = t => '★'.repeat(t.lv) + '☆'.repeat(3 - t.lv);
function descStat(t, l) { const s = stat(t, l); return KO ? (t.type === 'guard' ? `파수꾼 ${s.men}명 · 체력 ${s.hp} · 공격 ${s.dmg}` : `사거리 ${s.range.toFixed(1)} · 공격력 ${s.dmg}` + (s.chain ? ` · 연쇄 ${s.chain}` : '')) : (t.type === 'guard' ? `Wardens ${s.men} · HP ${s.hp} · Damage ${s.dmg}` : `Range ${s.range.toFixed(1)} · Damage ${s.dmg}` + (s.chain ? ` · Chain ${s.chain}` : '')); }
function popHTML() { if (popMode === 'build') { const cards = TKEYS.map((k, i) => `<div class="cd${S.gold < TD[k].cost ? ' no' : ''}${prevB === k ? ' on' : ''}" data-b="${k}"><i>${i + 1}</i><span class="s">${TD[k].sym}</span><b>${TD[k].cost}</b></div>`).join('');
    return `<div class="h"><span>${KO ? '타워 세우기' : 'Raise a tower'}</span></div><div class="cards">${cards}</div><div class="ds">${prevB ? `<b style="color:#ffcf7a">${tn(prevB)}</b><br>${td(prevB)}` : (KO ? '하나 고르세요.<br>카드에 마우스를 올리거나 1~4번 키를 누르면 설명이 나와요.' : 'Pick one.<br>Point at a card or press 1-4 to read about it.')}</div>`; }
  const t = popPad && S.tw[key(...popPad)]; if (!t) return ''; const up = t.lv < 3, nx = up ? `<div class="nx">${KO ? '강화하면: ':'After upgrade: '}${descStat(t, t.lv)}</div>` : `<div class="nx">${KO ? '최고 단계예요' : 'Top tier'}</div>`;
  return `<div class="h"><span>${tn(t.type)}</span><span class="st">${stars(t)}</span></div><div class="ds">${descStat(t)}</div>${nx}<div class="btns">${up ? `<span data-a="up" class="${S.gold < upCost(t) ? 'no' : ''}">⇧ ${KO ? '강화' : 'Upgrade'} ${upCost(t)}</span>` : ''}<span data-a="sell">${KO ? '판매' : 'Sell'} +${sellVal(t)}</span></div>`; }
function openPop(pad) { if (!S.ready || TR) return; popPad = pad; popMode = S.tw[key(...pad)] ? 'tower' : 'build'; prevB = null; S.ai = 0; popSig = ''; renderPop(); pop.style.display = 'block'; }
function closePop() { popMode = null; popPad = null; pop.style.display = 'none'; popSig = ''; }
function renderPop() { if (!popMode) return; const h = popHTML(), sig = h + S.gold; if (sig !== popSig) { popSig = sig; pop.innerHTML = h; } }
function placePop() { if (!popPad) return; const v = W3(popPad[0] + .5, popPad[1] + .5, PD + .3).project(camera), sx = (v.x + 1) / 2 * innerWidth, sy = (1 - v.y) / 2 * innerHeight, w = pop.offsetWidth, h = pop.offsetHeight; let l = sx + 110; if (l + w > innerWidth - 8) l = sx - w - 110; l = Math.max(8, l); pop.style.left = l + 'px'; pop.style.top = clamp(sy - h / 2, 70, innerHeight - h - 70) + 'px'; }
pop.addEventListener('pointerdown', e => e.stopPropagation());
pop.addEventListener('click', e => { const b = e.target.closest('[data-b]'), a = e.target.closest('[data-a]');
  if (b && popPad) { if (place(popPad, b.dataset.b)) closePop(); else { prevB = b.dataset.b; popSig = ''; renderPop(); } }
  else if (a && popPad) { const t = S.tw[key(...popPad)]; if (!t) return; if (a.dataset.a === 'up') { upgrade(t); popSig = ''; renderPop(); } else { sell(t); closePop(); } } });
pop.addEventListener('mouseover', e => { const b = e.target.closest('[data-b]'); if (b && popMode === 'build' && prevB !== b.dataset.b) { prevB = b.dataset.b; popSig = ''; renderPop(); } });
const tip = $('tip'); function setTool(k) { tool = k; if (k) { tip.textContent = tn(k) + (KO ? ': 자리를 누르세요 (Esc 취소)' : ' ready. Tap a build spot (Esc cancels)'); tip.style.display = 'block'; } else tip.style.display = 'none'; }
addEventListener('keydown', e => { const k = e.key; if (!S) return;
  if (k >= '1' && k <= '4') { const ty = TKEYS[+k - 1]; if (popMode === 'build' && popPad) { if (place(popPad, ty)) closePop(); else { prevB = ty; popSig = ''; renderPop(); } } else { S.ai = 0; setTool(ty); } }
  else if (k === ' ') { e.preventDefault(); if (S.ready && !TR && !S.q.length && S.en.length === 0 && S.stageT <= 0) S.cd = 0; }
  else if (k === 'p' || k === 'P') $('bp').click(); else if (k === 'Tab') { e.preventDefault(); $('bs').click(); }
  else if (k === 'q' || k === 'Q') azT -= Math.PI / 4; else if (k === 'e' || k === 'E') azT += Math.PI / 4; else if (k === 'Escape') { closePop(); setTool(null); } });
$('bp').onclick = () => { paused = !paused; $('bp').innerHTML = paused ? '&#9654;' : '&#10074;&#10074;'; };
$('bs').onclick = () => { speed = speed % 3 + 1; $('bs').textContent = speed + 'x'; };
$('bm').onclick=()=>{AU.on=!AU.on;if(AU.on){auInit();AU.ctx&&AU.ctx.resume()}else if(AU.ctx)AU.ctx.suspend();$('bm').innerHTML=AU.on?'&#128266;':'&#128263;';sfx('click')};
addEventListener('pointerdown',()=>{if(AU.ctx)return;AU.on=true;auInit();$('bm').innerHTML='&#128266;'},{once:true});
$('br1').onclick = () => azT -= Math.PI / 4; $('br2').onclick = () => azT += Math.PI / 4;
$('bz1').onclick = () => zoom = Math.max(.6, zoom / 1.15); $('bz2').onclick = () => zoom = Math.min(2.2, zoom * 1.15);
$('cm').onclick = () => { S.ai = !S.ai; if (S.ai) { closePop(); setTool(null); } };
if (KO) { $('bp').title = '일시정지 (P)'; $('bs').title = '배속 (Tab)'; $('bm').title = '소리'; $('br1').title = '회전 (Q)'; $('br2').title = '회전 (E)'; }
addEventListener('wheel', e => { zoom = clamp(zoom * (e.deltaY < 0 ? 1.08 : .93), .6, 2.2); }, { passive: true });
renderer.domElement.addEventListener('contextmenu', e => e.preventDefault());
const ray = new THREE.Raycaster(), mouse = new THREE.Vector2(); let drag = null, hoverPad = null;
const gPlane=new THREE.Plane(new THREE.Vector3(0,1,0),0),gPt=new THREE.Vector3();
function pickPad(e){mouse.set(e.clientX/innerWidth*2-1,-(e.clientY/innerHeight)*2+1);ray.setFromCamera(mouse,camera);gPlane.constant=-(PD+.09);let best=null,bd=.5,any=null,ad=.5;
  if(ray.ray.intersectPlane(gPlane,gPt)){const x=gPt.x+N/2,y=gPt.z+N/2;for(const q of padList){const d=Math.hypot(q[0]+.5-x,q[1]+.5-y);if(d<ad){ad=d;any=q}if(d<bd&&!S.tw[key(...q)]){bd=d;best=q}}}
  if(best)return best;const h=ray.intersectObjects(padMeshes).find(o=>S.tw[key(...o.object.userData.pad)]);return h?h.object.userData.pad:any}
function padAt(e){return pickPad(e)}
const rr = new THREE.Group(); { const mat = o => new THREE.MeshBasicMaterial({ color: 0xffd070, transparent: true, opacity: o, depthWrite: false, fog: false, depthTest: false }); const a = new THREE.Mesh(new THREE.RingGeometry(.96, 1, 64), mat(.9)), b = new THREE.Mesh(new THREE.CircleGeometry(1, 64), mat(.1)); a.rotation.x = b.rotation.x = -Math.PI / 2; a.renderOrder = b.renderOrder = 5; rr.add(a, b); } rr.visible = false; scene.add(rr);
function updateRange() { let pad = null, r = 0; if (TR || !S.ready) { rr.visible = false; return; }
  if (popMode === 'tower' && popPad) pad = popPad; else if (popMode === 'build' && popPad && prevB) { pad = popPad; r = TD[prevB].range[0]; } else if (hoverPad && !(drag && drag.m)) { pad = hoverPad; if (!S.tw[key(...pad)] && tool) r = TD[tool].range[0]; }
  if (pad && !r) { const t = S.tw[key(...pad)]; if (t) r = stat(t).range; }
  if (pad && r) { rr.visible = true; rr.position.copy(W3(pad[0] + .5, pad[1] + .5, PD + .12)); rr.scale.set(r, 1, r); } else rr.visible = false; }
renderer.domElement.addEventListener('pointerdown', e => { drag = { x: e.clientX, y: e.clientY, px: panX, pz: panZ, m: 0, az: azT, el: elT, rot:!(e.button===2||e.shiftKey) }; (()=>{try{renderer.domElement.setPointerCapture(e.pointerId)}catch(err){}})(); });
renderer.domElement.addEventListener('pointermove', e => { if (!TR) hoverPad = padAt(e); if (!drag) return; const dx = e.clientX - drag.x, dy = e.clientY - drag.y; if (Math.hypot(dx, dy) > 6) drag.m = 1;
  if (drag.m && drag.rot) { azT = drag.az - dx * .008; elT = clamp(drag.el+dy*.003, .4, 1.2); }
  else if (drag.m) { const k = 2 * camDist() * Math.tan(camera.fov * Math.PI / 360) / innerHeight, a = az; panX = clamp(drag.px - Math.cos(a) * dx * k - Math.sin(a) * dy * k * 1.4, -5, 5); panZ = clamp(drag.pz + Math.sin(a) * dx * k - Math.cos(a) * dy * k * 1.4, -5, 5); } });
renderer.domElement.addEventListener('pointerup', e => { const d = drag; drag = null; if (!d || d.m || S.over || TR || !S.ready) return; const p = padAt(e); if (!p) { closePop(); return; } S.ai = 0; if (tool && !S.tw[key(...p)]) { place(p, tool); setTool(null); return; } openPop(p); });
const bhpC=document.createElement('canvas');bhpC.width=160;bhpC.height=40;const bhpT=new THREE.CanvasTexture(bhpC);bhpT.colorSpace=THREE.SRGBColorSpace;const bhp=new THREE.Sprite(new THREE.SpriteMaterial({map:bhpT,depthTest:false,transparent:true,fog:false}));bhp.scale.set(2.1,.525,1);bhp.renderOrder=11;scene.add(bhp);let bhpV=-1;
function drawBhp(){const x=bhpC.getContext('2d'),r=Math.max(0,S.hp/20);x.clearRect(0,0,160,40);x.fillStyle='rgba(14,9,7,.9)';x.fillRect(0,6,160,28);x.strokeStyle='#7a5a30';x.lineWidth=3;x.strokeRect(1.5,7.5,157,25);x.fillStyle=r>.5?'#c97a1e':r>.25?'#d0561e':'#d83a2e';x.fillRect(6,12,148*r,16);x.fillStyle='#fff3d0';x.font='bold 17px ui-monospace,Menlo,monospace';x.textAlign='center';x.textBaseline='middle';x.fillText('♥ '+S.hp+' / 20',80,21);bhpT.needsUpdate=true}
function hud() { updateRange(); if(S.hp!==bhpV){bhpV=S.hp;drawBhp()} { const ge=path[path.length-1]; bhp.visible=!TR&&S.ready; bhp.position.copy(W3(ge[0]+.5,ge[1]+.5,PT+3.45)); } $('hp').textContent = S.hp; $('gd').textContent = Math.floor(S.gold); $('kl').textContent = S.kills;
  const busy = S.q.length || S.en.length || S.stageT > 0 || TR || !S.ready; $('wt').textContent = (KO ? '웨이브 ' : 'Wave ') + Math.max(1, S.wave);
  $('wl').textContent = (TR || !S.ready) ? (KO ? '맵을 짓는 중…' : 'Raising the map…') : busy ? (S.q.length + S.en.length) + (KO ? '마리 남음' : ' foes left') : (KO ? '다음 웨이브까지 ' : 'Wave arrives in ') + Math.max(0, Math.ceil(S.cd)) + (KO?'초':'s');
  $('wb').style.width = (busy ? 0 : clamp((1 - S.cd / S.cdMax) * 100, 0, 100)) + '%';
  $('cmt').textContent = S.ai ? (KO ? '자동 지휘' : 'Auto keeper') : (KO ? '직접 지휘 중' : 'You are in charge'); $('cmt').style.color = S.ai ? '#ff9a4a' : '#7ec890'; $('cms').textContent = S.ai ? (KO ? '건설 자리를 누르면 직접 해요' : 'Tap a build spot to play yourself') : (KO ? '여기를 누르면 다시 맡겨요' : 'Tap here to hand it back');
  const bn = $('bn'), b = S.banner; if (b && b.t > 0) { bn.style.opacity = 1; $('bnt').textContent = b.title; $('bns').textContent = b.sub; bn.style.top = S.over ? '42%' : ''; bn.style.bottom = S.over ? '' : '92px'; } else bn.style.opacity = 0;
  renderPop(); placePop(); }

// ---------- boot ----------
await loadAll();
$('load').style.display = 'none';
S = newState(1); S.first = true; MO = makeMap(0); TR = { phase: 'in', t: 0 }; animMap(0);
let last = performance.now();
(function loop(n) { const dt = Math.min(.05, (n - last) / 1000); last = n; let adt = 0; if (!paused) { for (let i = 0; i < speed; i++) update(dt); adt = dt * speed; animMap(dt); }
  const t = performance.now() / 1000; sync(t, adt); cam(t, dt); hud(); composer.render(); requestAnimationFrame(loop); })(last);
window.__lp = { camera, get S() { return S; }, get MO() { return MO; }, get TR() { return TR; }, place, upgrade, sell, openPop, nextStage, MAPS, G };
