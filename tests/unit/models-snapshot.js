// Loads constants.js + models.js (classic scripts) into a sandbox with the real THREE r128 build,
// and describes every model exactly: child order, geometry params and sharing, material, transform, shadow flags.
import vm from 'node:vm';
import fs from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);

export function loadModels() {
  const THREE = require('three/build/three.js');
  let s = 12345;
  const rand = () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const ctx = vm.createContext({ THREE, Math: Object.assign(Object.create(Math), { random: rand }), console });
  for (const f of ['constants.js', 'models.js']) vm.runInContext(fs.readFileSync(`public/tiny-dash/js/${f}`, 'utf8') + '\n;globalThis.__x = 1;', ctx);
  vm.runInContext('globalThis.M = { CommonMaterials, getThemeMaterials, createCharacter, createTree, createVehicle, createLog, createTrain, createHurricane, createCrown, createOutline, CHARACTERS, THEMES };', ctx);
  return ctx.M;
}

export function describe3d(root, M) {
  const geos = [];
  const matName = m => Object.keys(M.CommonMaterials).find(k => M.CommonMaterials[k] === m) || ('#' + m.color.getHexString() + (m.side === 1 ? ':back' : ''));
  const r = v => +v.toFixed(6);
  const walk = o => ({
    t: o.type,
    g: o.geometry ? [o.geometry.type, JSON.stringify(o.geometry.parameters), geos.includes(o.geometry) ? geos.indexOf(o.geometry) : geos.push(o.geometry) - 1] : null,
    m: o.material ? (Array.isArray(o.material) ? 'array' : matName(o.material)) : null,
    p: o.position.toArray().map(r), rot: o.rotation.toArray().slice(0, 3).map(r), s: o.scale.toArray().map(r),
    sh: [o.castShadow, o.receiveShadow],
    c: o.children.map(walk)
  });
  return walk(root);
}

export function snapshotAll() {
  const M = loadModels();
  const out = {};
  for (const c of M.CHARACTERS) out['char:' + c.id] = describe3d(M.createCharacter(c.id), M);
  out['char:default'] = describe3d(M.createCharacter(), M);
  for (const t of ['classic', 'desert']) out['tree:' + t] = describe3d(M.createTree(t), M);
  out.car = describe3d(M.createVehicle(false), M);
  out.truck = describe3d(M.createVehicle(true), M);
  out.log = describe3d(M.createLog(3.1, 'classic'), M);
  out.train = describe3d(M.createTrain(), M);
  out.hurricane = describe3d(M.createHurricane(), M);
  out.crown = describe3d(M.createCrown(), M);
  out['outline:frog'] = describe3d(M.createOutline(M.createCharacter('frog')), M);
  return out;
}
