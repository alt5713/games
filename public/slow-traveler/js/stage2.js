// 2장 · 초록 언덕 마을 (지상) / 지하 유적(동굴). 엔진 API(E)는 main.js의 engine 객체.
const CAN_Y = 10; // 캐노피 길 높이(m)
const GIANTS = [{ x: 28, z: 14 }, { x: 36, z: 2 }, { x: 30, z: -12 }, { x: 38, z: -26 }]; // 올라갈 수 있는 큰 나무
const POS = {
  campfire: { x: 5, z: 2 }, well: { x: 0, z: -6 }, market: { x: -5, z: -3 },
  duri: { x: -22, z: 9 }, baker: { x: -10, z: -9 }, courier: { x: 7, z: -6 }, child: { x: 9, z: 9 }, windkeeper: { x: 12, z: -24 },
  mill: { x: 16, z: -28 }, ember: { x: 13.6, z: -27 }, cave: { x: -36, z: -26 }, gate: { x: 0, z: 46 },
};
const ROADS = [
  [[0, 50], [0, 30], [0, 10], [2, -4], [6, -14], [14, -22], [15, -26]],
  [[0, 6], [-12, 6], [-22, 6]], [[2, -4], [-8, -10], [-20, -20], [-34, -25]], [[5, 6], [20, 12], [28, 12]],
];
const FARM = [[-26, 0], [-23, 0], [-20, 0], [-26, 3.2], [-23, 3.2], [-20, 3.2]];
const rand = (r) => (r() * 2 - 1);

function roadDist(x, z) {
  let best = 1e9;
  for (const pts of ROADS) for (let i = 0; i < pts.length - 1; i++) {
    const [ax, az] = pts[i], [bx, bz] = pts[i + 1], dx = bx - ax, dz = bz - az;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)));
    best = Math.min(best, Math.hypot(x - (ax + dx * t), z - (az + dz * t)));
  }
  return best;
}
function segDist(px, pz, ax, az, bx, bz) {
  const dx = bx - ax, dz = bz - az, t = Math.max(0, Math.min(1, ((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz)));
  return Math.hypot(px - (ax + dx * t), pz - (az + dz * t));
}

async function addNpc(E, spec) {
  const c = await E.loadCharacter(spec.id, spec.opts || {}, spec.scale || 1);
  E.place(c.group, spec.x, spec.z, spec.face || 0);
  if (spec.y) c.group.position.y = spec.y;
  if (!spec.air && !spec.walk) E.addBlocker(spec.x, spec.z, 0.6);
  const it = { kind: 'npc', x: spec.x, z: spec.z, r: spec.r || 2.6, label: spec.label, act: spec.act, air: !!spec.air, pri: 0, when: spec.when };
  E.interactables.push(it);
  return { it, rig: c.rig, group: c.group, phase: 0 };
}

// ============================================================ 지상
export async function buildStage2(E) {
  const { THREE, state, say, toast } = E, S = state.s2, root = E.root, rng = E.makeRng(77);
  await E.loadAssets({
    oak: 'broadleaf-oak-997c22', wheat: 'wheat-crop-7e08e6', scarecrow: 'scarecrow-334079', fence: 'split-rail-fence-run-87da39', hay: 'hay-bale-079e8c',
    mill: 'windmill-3aad49', well: 'village-well-f8e361', sheep: 'sheep-base', chick: 'village-chicken-9ba715', barrel: 'barrel-8d63c4', crate: 'loot-crate-23dd3b',
    cot2: 'porch-front-cottage-620c29', ladder: 'access-ladder-dcc590', kite: 'volantin-398e88',
  }, { oak: 8, wheat: 1.1, scarecrow: 2.2, fence: 1.1, hay: 1.1, mill: 11, well: 1.8, sheep: 1.0, chick: 0.45, barrel: 0.9, crate: 0.9, cot2: 4.8, ladder: 10.5, kite: 2.4 });
  const clone = (k) => E.clone(k), place = E.place, blk = E.addBlocker;
  const rigs = [], animals = [], camTrees = [];

  // --- 땅 ---
  const geo = new THREE.PlaneGeometry(140, 140, 90, 90); geo.rotateX(-Math.PI / 2);
  const col = [], p = geo.attributes.position, rr = E.makeRng(9);
  const g1 = new THREE.Color(0x8cc468), g2 = new THREE.Color(0xa6d67c), g3 = new THREE.Color(0x76b25c), road = new THREE.Color(0xdcc89b);
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), z = p.getZ(i);
    const c = g1.clone().lerp(g2, (Math.sin(x * 0.13) * Math.cos(z * 0.11) + 1) / 2 * 0.8).lerp(g3, rr() * 0.25);
    const d = roadDist(x, z); if (d < 2.4) c.lerp(road, THREE.MathUtils.smoothstep(2.4 - d, 0, 1.3));
    col.push(c.r, c.g, c.b);
  }
  geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const ground = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true })); ground.receiveShadow = true; root.add(ground);
  // 먼 언덕(풍경 + 경계)
  for (const [x, z, r] of [[-52, -38, 16], [44, -50, 18], [-54, 30, 16], [52, 44, 15], [4, -58, 20], [-30, -54, 13], [56, -10, 14], [-58, -4, 14]]) {
    const h = new THREE.Mesh(new THREE.SphereGeometry(r, 24, 14), new THREE.MeshLambertMaterial({ color: 0x7fba5f })); h.scale.y = 0.5; h.position.set(x, -r * 0.18, z); root.add(h); blk(x, z, r * 0.9);
  }
  // 연못
  const pond = new THREE.Mesh(new THREE.CircleGeometry(6, 28), new THREE.MeshLambertMaterial({ color: 0x7ec8e3, transparent: true, opacity: 0.85 })); pond.rotation.x = -Math.PI / 2; pond.position.set(-12, 0.05, 30); root.add(pond); blk(-12, 30, 5.6);

  // --- 마을 건물 ---
  const house = (k, x, z, ry, r) => { const o = place(clone(k), x, z, ry); blk(x, z, r); E.makeFadable(o, x, z, r + 1.2); return o; };
  house('cottage', -12, -15, 0.2, 2.8); house('cot2', 12, -11, -0.4, 2.8); house('cottage', 14, 12, 3.4, 2.8); house('cot2', -31, 12, 1.2, 2.8);
  const well = place(clone('well'), POS.well.x, POS.well.z, 0); blk(POS.well.x, POS.well.z, 1.1);
  const stall = place(clone('cart'), POS.market.x, POS.market.z, 0.7); blk(POS.market.x, POS.market.z, 1.3);
  const mill = place(clone('mill'), POS.mill.x, POS.mill.z, -0.5); blk(POS.mill.x, POS.mill.z, 3.4); E.makeFadable(mill, POS.mill.x, POS.mill.z, 4.6);
  const sails = mill.getObjectByName('sails');
  const camp = place(clone('camp'), POS.campfire.x, POS.campfire.z); camp.scale.multiplyScalar(2); blk(POS.campfire.x, POS.campfire.z, 1.0);
  const campLight = new THREE.PointLight(0xffa24a, 6, 14, 1.6); campLight.position.set(POS.campfire.x, 1.3, POS.campfire.z); root.add(campLight); E.setCampfire(campLight);
  E.interactables.push({ kind: 'camp', x: POS.campfire.x, z: POS.campfire.z, r: 3.2, label: '🔥 모닥불 (쉬기·저장·장작)', act: E.openCamp });
  // 소품
  for (const [k, x, z, ry] of [['barrel', -8, -11, 0], ['barrel', -7.3, -10.4, 1], ['hay', -26, -4.5, 0.3], ['hay', -18, -4, 1.1], ['hay', -30, 6, 0.5], ['barrel', 9, -8, 0.3], ['hay', 12, 16, 0.8], ['barrel', 15, -6, 0.2]]) { place(clone(k), x, z, ry); blk(x, z, 0.6); }
  place(clone('sign'), POS.gate.x + 2, POS.gate.z - 2, 0.3); blk(POS.gate.x + 2, POS.gate.z - 2, 0.5);
  place(clone('sign'), -3, -1, -0.6); blk(-3, -1, 0.4);
  place(clone('sign'), -3, -44, 0.2); blk(-3, -44, 0.5);
  E.interactables.push({ kind: 'gate', x: -3, z: -44, r: 3, label: '🧭 이정표: 고요한 호수 (3장)', act: () => { if (!S.cleared) toast('🧭 "고요한 호수 →" 풍차의 불씨를 먼저 받아 보자. (테스트: 지도책 → 지도 탭에서 바로 이동)'); else E.loadStage('3'); } });
  const gate = { kind: 'gate', x: POS.gate.x + 2, z: POS.gate.z - 2, r: 3, label: '🧭 이정표: 아침 안개 숲 (1장)으로 돌아가기', act: () => E.loadStage('1', { spawn: { x: 3, z: -38 } }) };
  E.interactables.push(gate);

  // --- 농장(농사 타이밍) ---
  const crops = [];
  const soilMat = new THREE.MeshLambertMaterial({ color: 0x8a5c36 });
  FARM.forEach(([x, z], i) => {
    const soil = new THREE.Mesh(new THREE.BoxGeometry(2.3, 0.14, 2.3), soilMat); soil.position.set(x, 0.07, z); soil.receiveShadow = true; root.add(soil);
    const w = place(clone('wheat'), x, z, rng() * 6); w.scale.multiplyScalar(1.4); crops[i] = w;
    E.interactables.push({
      kind: 'farm', x, z, r: 1.7, pri: 0.2,
      label: () => (S.farm[i] < 0 ? '🌱 씨앗 심기 (밀 씨앗 1)' : state.day - S.farm[i] >= 2 ? '🌾 밀 수확하기' : `🌱 자라는 중 (${2 - (state.day - S.farm[i])}일 뒤 수확)`),
      act: () => farmAct(i),
    });
  });
  place(clone('scarecrow'), -23, -3.2, 0.4); blk(-23, -3.2, 0.5);
  for (let i = 0; i < 6; i++) { place(clone('fence'), -28.4 + i * 2.2, -5.4, 0); place(clone('fence'), -28.4 + i * 2.2, 8.4, 0); }
  function farmAct(i) {
    if (S.farm[i] < 0) {
      if (E.have('seed') < 1) { toast('🌱 씨앗이 없어요. 장터에서 살 수 있어요.'); return; }
      E.spend({ seed: 1 }); S.farm[i] = state.day; E.Sound.sfx.pick(); E.gainXp(3); toast('🌱 씨앗을 심었어요. 모닥불에서 이틀 쉬면 익어요!'); E.refreshHud();
    } else if (state.day - S.farm[i] >= 2) {
      const n = 2 + (state.grow.forage >= 3 ? 1 : 0), got = E.addItem('wheat', n);
      if (!got) return; S.farm[i] = -1; S.harvested += got; E.Sound.sfx.pick(); E.gainXp(6); toast(`🌾 밀 +${got}`); E.addCodex('wheat'); E.refreshHud();
    } else toast(`🌱 아직 자라는 중이에요. (${2 - (state.day - S.farm[i])}일 뒤)`);
  }

  // --- 나무 · 꽃 ---
  const spots = [...GIANTS.map((g) => [g.x, g.z, 6]), [POS.campfire.x, POS.campfire.z, 4], [POS.well.x, POS.well.z, 4], [POS.market.x, POS.market.z, 3], [POS.mill.x, POS.mill.z, 6], [POS.cave.x, POS.cave.z, 7], [POS.windkeeper.x, POS.windkeeper.z, 3], [-12, 30, 8]];
  const trees = [];
  for (let n = 0; n < 700 && trees.length < 70; n++) {
    const x = rand(rng) * 47, z = rand(rng) * 47;
    if (roadDist(x, z) < 4 || Math.hypot(x + 24, z - 2) < 13) continue;
    if (spots.some(([sx, sz, sr]) => Math.hypot(x - sx, z - sz) < sr)) continue;
    if ([[-12, -15], [12, -11], [14, 12], [-31, 12]].some(([hx, hz]) => Math.hypot(x - hx, z - hz) < 6)) continue;
    if (trees.some((t) => Math.hypot(x - t.x, z - t.z) < 4.2)) continue;
    trees.push({ x, z, s: 0.8 + rng() * 0.5, k: rng() < 0.7 ? 'oak' : (rng() < 0.5 ? 'fir' : 'ginkgo') });
  }
  const addTree = (t, giant) => {
    const o = place(clone(t.k), t.x, t.z, rng() * 6.28); o.scale.multiplyScalar(t.s);
    blk(t.x, t.z, (giant ? 1.0 : 0.7) * t.s); const R = (t.k === 'oak' ? 2.8 : t.k === 'fir' ? 2.4 : 1.4) * t.s; E.makeFadable(o, t.x, t.z, R);
    camTrees.push({ k: 'fir', x: t.x, z: t.z, s: (t.k === 'oak' ? 1.4 : 1) * t.s });
  };
  trees.forEach((t) => addTree(t, false));
  GIANTS.forEach((g) => addTree({ x: g.x, z: g.z, s: 2.75, k: 'oak' }, true));
  const flowerSpots = [];
  for (let n = 0; n < 500 && flowerSpots.length < 16; n++) {
    const x = rand(rng) * 44, z = rand(rng) * 44, d = roadDist(x, z);
    if (d < 2.4 || d > 9 || trees.some((t) => Math.hypot(x - t.x, z - t.z) < 3) || spots.some(([sx, sz, sr]) => Math.hypot(x - sx, z - sz) < sr - 1) || Math.hypot(x + 24, z - 2) < 8) continue;
    if (flowerSpots.some((f) => Math.hypot(x - f.x, z - f.z) < 3)) continue;
    flowerSpots.push({ x, z, k: rng() < 0.5 ? 'wild' : 'daisy' });
  }
  flowerSpots.forEach((f, i) => {
    const o = place(clone(f.k), f.x, f.z, rng() * 6); o.scale.multiplyScalar(2.6);
    if (state.picked.includes('g' + i)) o.visible = false;
    E.interactables.push({ kind: 'flower', x: f.x, z: f.z, r: 1.6, rf: () => 1.6 + state.grow.forage * 0.25, obj: o, label: '🌼 꽃 줍기', act: () => { if (!E.addItem('flower', 1)) return; o.visible = false; state.picked.push('g' + i); state.stat.pick++; E.Sound.sfx.pick(); E.gainXp(2); toast('🌼 꽃 +1'); E.refreshHud(); E.addCodex(f.k); E.trainTick(); } });
  });
  // 가축
  for (const [k, cx, cz, n] of [['sheep', -32, -9, 3], ['chick', 10, -3, 3], ['chick', -9, -6, 2]]) for (let i = 0; i < n; i++) {
    const o = place(clone(k), cx + rand(rng) * 2, cz + rand(rng) * 2, rng() * 6); animals.push({ o, cx, cz, tx: cx, tz: cz, wait: rng() * 3, sp: k === 'sheep' ? 0.7 : 1.1 });
  }

  // --- 캐노피(공중길) ---
  const wood = new THREE.MeshLambertMaterial({ color: 0x9a6a3a }), woodD = new THREE.MeshLambertMaterial({ color: 0x6f4a28 }), rope = new THREE.MeshLambertMaterial({ color: 0xcdb98a });
  GIANTS.forEach((g) => {
    const pl = new THREE.Mesh(new THREE.CylinderGeometry(3.4, 3.4, 0.35, 28), wood); pl.position.set(g.x, CAN_Y - 0.18, g.z); pl.castShadow = pl.receiveShadow = true; root.add(pl);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(3.4, 0.07, 6, 36), rope); ring.rotation.x = Math.PI / 2; ring.position.set(g.x, CAN_Y + 0.9, g.z); root.add(ring);
  });
  const bridges = [];
  for (let i = 0; i < GIANTS.length - 1; i++) {
    const a = GIANTS[i], b = GIANTS[i + 1], len = Math.hypot(b.x - a.x, b.z - a.z), ang = Math.atan2(b.x - a.x, b.z - a.z);
    const br = new THREE.Mesh(new THREE.BoxGeometry(1.7, 0.18, len - 5.2), woodD); br.position.set((a.x + b.x) / 2, CAN_Y - 0.1, (a.z + b.z) / 2); br.rotation.y = ang; br.castShadow = br.receiveShadow = true; root.add(br);
    for (const side of [-1, 1]) {
      const rl = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, len - 5.2, 5), rope); rl.rotation.x = Math.PI / 2; rl.rotation.z = 0;
      const grp = new THREE.Group(); grp.add(rl); rl.position.set(side * 0.85, 0.95, 0); grp.position.set((a.x + b.x) / 2, CAN_Y, (a.z + b.z) / 2); grp.rotation.y = ang; root.add(grp);
    }
    bridges.push([a.x, a.z, b.x, b.z]);
  }
  const T1 = GIANTS[0], T2 = GIANTS[1], T3 = GIANTS[2], T4 = GIANTS[3];
  const lad = place(clone('ladder'), T1.x - 2.0, T1.z, Math.PI / 2); lad.rotation.y = -Math.PI / 2;
  // 올라가기 / 내려가기
  E.interactables.push({
    kind: 'ladder', x: T1.x - 2.6, z: T1.z, r: 3.2, pri: 0.3, label: '🧗 큰 나무 오르기',
    act: () => {
      if (!state.skills.climb) { toast('🧗 아직 나무 타는 법을 몰라요. 마을 아이 다래가 알지도?'); return; }
      E.Sound.sfx.pick(); E.startAnim({ x: T1.x - 1.6, y: CAN_Y, z: T1.z }, 2.4, () => { E.air.on = true; E.air.y = CAN_Y; toast('🌳 캐노피 위! 로프 다리를 따라 걸어 봐요.'); state.flags.climbed = true; E.refreshHud(); });
    },
  });
  E.interactables.push({
    kind: 'ladder', air: true, x: T1.x - 1.6, z: T1.z, r: 2.2, label: '🧗 내려가기',
    act: () => E.startAnim({ x: T1.x - 2.8, y: 0, z: T1.z }, 2.0, () => { E.air.on = false; E.air.y = 0; }),
  });
  const ZL = { x: 12, z: -33 };
  E.interactables.push({
    kind: 'zip', air: true, x: T4.x - 2.4, z: T4.z - 1.0, r: 2.4, label: '🪢 짚라인 타고 풍차 쪽으로 내려가기',
    act: () => { E.Sound.sfx.whistle(); E.startAnim({ x: ZL.x, y: 0, z: ZL.z }, 3.6, () => { E.air.on = false; E.air.y = 0; }, 1.2); },
  });
  { // 짚라인 케이블
    const s0 = new THREE.Vector3(T4.x - 2.4, CAN_Y + 1.2, T4.z - 1.0), s1 = new THREE.Vector3(ZL.x, 1.8, ZL.z), mid = s0.clone().add(s1).multiplyScalar(0.5), len = s0.distanceTo(s1);
    const cb = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, len, 5), new THREE.MeshLambertMaterial({ color: 0x444444 })); cb.position.copy(mid); cb.lookAt(s1); cb.rotateX(Math.PI / 2); root.add(cb);
  }
  // 금빛 알(둥지) · 하늘 상자 · 연
  const eggMat = new THREE.MeshStandardMaterial({ color: 0xffd45a, emissive: 0xaa7a10, emissiveIntensity: 0.6, roughness: 0.3, metalness: 0.4 });
  [[T1, 1.6, -1.8], [T2, -1.8, 1.2], [T3, 1.4, 1.6]].forEach(([g, ox, oz], i) => {
    const nest = clone('hay'); nest.scale.multiplyScalar(0.8); nest.position.set(g.x + ox, CAN_Y, g.z + oz); root.add(nest);
    const egg = new THREE.Mesh(new THREE.SphereGeometry(0.26, 14, 12), eggMat); egg.scale.y = 1.3; egg.position.set(g.x + ox, CAN_Y + 0.55, g.z + oz); root.add(egg);
    if (S.eggs[i]) egg.visible = false;
    E.interactables.push({ kind: 'egg', air: true, x: g.x + ox, z: g.z + oz, r: 1.9, obj: egg, label: '🥚 금빛 알 줍기', act: () => { if (!E.addItem('egg', 1)) return; egg.visible = false; S.eggs[i] = true; E.Sound.sfx.pick(); E.gainXp(8); toast('🥚 금빛 알을 찾았어요!'); E.refreshHud(); } });
  });
  const crate = place(clone('crate'), T2.x + 1.8, T2.z - 1.6, 0.5); crate.position.y = CAN_Y; crate.scale.multiplyScalar(1.5);
  E.interactables.push({
    kind: 'skychest', air: true, x: T2.x + 1.8, z: T2.z - 1.6, r: 2.0, obj: crate, label: '📦 하늘 상자 열기',
    act: () => { if (S.skyChest) { toast('상자는 비어 있어요.'); return; } S.skyChest = true; state.coins += 60; E.Sound.sfx.clear(); E.gainXp(20); toast('📦 하늘 상자! 🪙 +60'); E.refreshHud(); },
  });
  const kite = place(clone('kite'), T4.x + 1.8, T4.z + 1.6, 0.4); kite.position.y = CAN_Y + 0.2;
  if (S.kite.found) kite.visible = false;
  E.interactables.push({
    kind: 'kite', air: true, x: T4.x + 1.8, z: T4.z + 1.6, r: 2.2, obj: kite, label: '🪁 다래의 연 줍기',
    act: () => { if (!S.kite.started) { toast('🪁 누군가의 연이 걸려 있어요. 주인을 먼저 찾아볼까?'); return; } S.kite.found = true; kite.visible = false; E.Sound.sfx.quest(); toast('🪁 연을 찾았어요! 다래에게 돌려주자.'); E.refreshHud(); },
    when: () => !S.kite.found,
  });

  // --- 동굴 입구 ---
  { const cx = POS.cave.x, cz = POS.cave.z;
    const mound = new THREE.Mesh(new THREE.SphereGeometry(7, 20, 12), new THREE.MeshLambertMaterial({ color: 0x7a7a72 })); mound.scale.set(1.2, 0.7, 1); mound.position.set(cx - 3, 0, cz - 2); root.add(mound); blk(cx - 3, cz - 2, 5.8);
    const mouth = new THREE.Mesh(new THREE.CircleGeometry(1.8, 20, 0, Math.PI), new THREE.MeshBasicMaterial({ color: 0x050608 })); mouth.position.set(cx + 1.4, 0.05, cz + 1.2); mouth.rotation.y = Math.PI / 2 * 0.9; root.add(mouth);
    E.interactables.push({ kind: 'cave', x: cx + 2.6, z: cz + 1.8, r: 3.2, label: '🕳️ 어두운 동굴로 들어가기', act: () => { if (!state.skills.lantern) toast('🔦 어두울 것 같아요… 손전등이 있으면 좋겠어요. (그래도 들어가요)'); E.loadStage('2c'); } }); }

  // --- 장터 ---
  E.interactables.push({ kind: 'market2', x: POS.market.x, z: POS.market.z, r: 3.0, label: '🛒 마을 장터', act: openStall });
  function openStall() {
    const coins = state.coins, sum = (o) => Object.entries(o).reduce((a, [k, n]) => a + n * (E.PRICE[k] || 0), 0);
    E.openMenu('🛒 언덕 마을 장터', `밀 씨앗은 한 알에 2🪙. 팔 때는 시세대로 받아요.\n보유 코인: 🪙${coins}`, [
      { label: '🌱 밀 씨앗 1개 사기 (2🪙)', disabled: coins < 2, run: () => { if (!E.addItem('seed', 1)) return; state.coins -= 2; E.Sound.sfx.pick(); E.refreshHud(); openStall(); } },
      { label: '🌱 밀 씨앗 3개 사기 (6🪙)', disabled: coins < 6, run: () => { const g = E.addItem('seed', 3); state.coins -= 2 * g; E.Sound.sfx.pick(); E.refreshHud(); openStall(); } },
      { label: `가방 물건 모두 팔기 (+${sum(state.inv)}🪙)`, disabled: !sum(state.inv), run: () => { const g = sum(state.inv); for (const k of Object.keys(state.inv)) state.inv[k] = 0; state.coins += g; E.Sound.sfx.pick(); E.gainXp(1); toast(`🪙 +${g}`); E.refreshHud(); openStall(); } },
      { label: `창고 물건 모두 팔기 (+${sum(state.store)}🪙)`, disabled: !sum(state.store), run: () => { const g = sum(state.store); for (const k of Object.keys(state.store)) state.store[k] = 0; state.coins += g; E.Sound.sfx.pick(); toast(`🪙 +${g}`); E.refreshHud(); openStall(); } },
    ]);
  }

  // --- NPC ---
  const npcs = {};
  const day = () => !E.isNight();
  npcs.duri = await addNpc(E, { id: 'pumpkin-stand-keeper-77ced9', ...POS.duri, face: 1.2, when: day, label: '🧑‍🌾 농부 두리와 이야기', act: talkDuri });
  npcs.baker = await addNpc(E, { id: 'carving-chef-102bf5', ...POS.baker, face: 0.4, when: day, label: '👨‍🍳 제빵사 밀가루와 이야기', act: talkBaker });
  npcs.courier = await addNpc(E, { id: 'delivery-courier-327e30', ...POS.courier, face: -1.2, walk: true, when: day, label: '📮 우체부 편지와 이야기', act: talkCourier });
  npcs.child = await addNpc(E, { id: 'village-child-bef09e', ...POS.child, face: 3.0, walk: true, when: day, label: '🧒 꼬마 다래와 이야기', act: talkChild });
  npcs.wind = await addNpc(E, { id: 'park-ranger-c1697e', ...POS.windkeeper, face: 1.4, label: '🌬️ 풍차지기 바람과 이야기', act: talkWind });
  npcs.hermit = await addNpc(E, { id: 'mountaineer-13df29', x: T4.x + 0.6, z: T4.z - 2.0, y: CAN_Y, face: 2.4, air: true, label: '🧗 구름 산악인과 이야기', act: talkHermit });
  for (const n of Object.values(npcs)) rigs.push(n.rig);
  const walkers = [{ n: npcs.courier, pts: [[7, -6], [0, -1], [-5, 4], [8, 6], [12, -2]], sp: 1.25, i: 0 }, { n: npcs.child, pts: [[9, 9], [14, 3], [6, 11], [3, 6]], sp: 1.8, i: 0 }];
  let nightToast = false;

  function talkDuri() {
    E.addCodex('duri');
    if (!S.seedGiven) {
      say('농부 두리', ['어이쿠, 새 얼굴이네! 언덕 마을에 온 걸 환영해. 난 두리, 이 밭을 가꾸는 농부야.', '여긴 아침마다 풍차가 돌아야 밀가루가 나왔는데… 풍차가 멈춘 뒤로 마을이 조용해졌어. 풍차지기 바람 아저씨도 말수가 더 줄었고.', '농사엔 서두름이 약이 안 돼. 씨앗을 심고, 모닥불 곁에서 이틀 푹 쉬면 밀이 익는 법이지.', '자, 씨앗 세 알이야. 밭에 하나씩 심어 봐. 밀 3개를 수확하면 다시 와. 빵집 밀가루에게도 가 보고!'], () => { E.addItem('seed', 3); S.seedGiven = true; E.gainXp(25); E.Sound.sfx.quest(); toast('🌱 밀 씨앗 3개를 받았어요'); E.refreshHud(); });
    } else if (S.harvested >= 3 && !S.duriDone) {
      say('농부 두리', ['오오, 제대로 영근 밀이네! 손끝이 좋은데?', '약속한 보답이야. (🪙 +25, 🌱 씨앗 +3) 남은 밭도 계속 돌려 봐. 빵으로 만들면 값이 두 배는 뛰어!'], () => { S.duriDone = true; state.coins += 25; E.addItem('seed', 3); E.gainXp(25); E.Sound.sfx.quest(); E.refreshHud(); });
    } else say('농부 두리', S.duriDone ? ['밭은 쉬게 두면 땅이 힘을 잃어. 심고, 쉬고, 거두고. 그게 다야.'] : [`밀은 ${S.harvested}/3개구나. 씨앗을 심고 이틀 뒤에 수확해야 해.`, '모닥불에서 쉬면 하루가 지나. 씨앗이 모자라면 장터에서 사.']);
  }
  function talkBaker() {
    E.addCodex('baker');
    const B = S.bread, intro = !B.met;
    const menu = () => {
      const ready = B.pending > 0 && state.day >= B.readyDay;
      E.openMenu('👨‍🍳 빵집 밀가루', B.pending > 0 ? (ready ? '오븐에서 빵이 다 구워졌어요!' : `빵 ${B.pending}개가 오븐에서 숙성 중이에요. 내일 아침이면 돼요.`) : '밀 3개로 빵 3개를 구워요. 하룻밤 재워야 맛있어요.', [
        { label: ready ? `🍞 빵 ${B.pending}개 받기` : '🍞 아직 굽는 중', disabled: !ready, run: () => { const g = E.addItem('bread', B.pending); B.pending -= g; E.Sound.sfx.pick(); E.refreshHud(); menu(); } },
        { label: '🌾 밀 3개로 빵 굽기 (내일 완성)', disabled: B.pending > 0 || E.have('wheat') < 3, run: () => { E.spend({ wheat: 3 }); B.pending = 3; B.readyDay = state.day + 1; E.Sound.sfx.quest(); E.gainXp(10); toast('🍞 반죽을 오븐에 넣었어요. 내일 아침에 오세요!'); E.refreshHud(); menu(); } },
      ]);
    };
    if (intro) say('제빵사 밀가루', ['어서 와요! 난 밀가루. 이름 그대로 평생 밀가루만 만져 왔죠.', '요즘은 풍차가 멈춰서 거친 가루뿐이지만… 그래도 빵은 하룻밤 재워야 제맛이에요.', '밀 3개만 가져와 보세요. 빵 3개로 돌려드릴게요. 빵은 시장에서 14🪙, 밀보다 두 배 넘게 쳐줘요!'], () => { B.met = true; E.gainXp(10); menu(); });
    else menu();
  }
  function talkCourier() {
    E.addCodex('courier'); const L = S.letters;
    if (!L.got) {
      say('우체부 편지', ['후, 후… 방금 풍차 쪽에서 내려오는 길이야. 난 편지. 이 마을과 동굴까지 다 걸어 다니지.', '마침 잘 왔어! 편지가 두 통 남았는데 다리가 두 개뿐이라. 한 통은 풍차지기 바람 아저씨께, 한 통은 동굴 속 학자님께 전해 줄래?', '다 전해 주면 내 가벼운 신발을 줄게. 걸음이 빨라지는 명물이야.'], () => { L.got = true; E.gainXp(10); E.Sound.sfx.quest(); toast('✉️ 편지 2통을 받았어요 (바람 · 동굴 학자)'); E.refreshHud(); });
    } else if (L.d1 && L.d2 && !L.done) {
      say('우체부 편지', ['두 통 다 전했다고? 최고야!', '약속대로 가벼운 신발이야. (👟 가벼운 신발 획득! 🪙 +20) 인벤토리에서 장착해 봐!'], () => { L.done = true; state.items.boots = true; state.coins += 20; E.gainXp(30); E.Sound.sfx.quest(); E.refreshHud(); });
    } else say('우체부 편지', L.done ? ['오늘은 쉬는 날! …은 아니고, 또 배달하러 가야지.'] : [`편지 배달 현황: 바람 ${L.d1 ? '✅' : '⬜'} · 동굴 학자 ${L.d2 ? '✅' : '⬜'}`, '풍차는 길 끝, 동굴은 서쪽 언덕 아래야.']);
  }
  function talkChild() {
    E.addCodex('child'); const K = S.kite;
    if (!K.started) {
      say('꼬마 다래', ['어, 여행자 언니/오빠다! 나 다래야. 나무 타기는 이 마을에서 내가 제일이야!', '근데… 내 연이 저 동쪽 큰 나무 꼭대기에 걸려 버렸어. 어른들은 위험하다고 못 올라가게 해.', '나무껍질 틈에 발을 끼우고, 사다리 있는 큰 나무부터 천천히 올라가 봐. 방법을 알려 줄게! (🧗 나무 오르기 스킬 습득)', '위에는 로프 다리가 있어. 연은 맨 끝 나무에 걸려 있을 거야. 부탁해!'], () => { K.started = true; state.skills.climb = true; E.gainXp(25); E.Sound.sfx.quest(); toast('🧗 나무 오르기를 배웠어요! 동쪽 큰 나무의 사다리로 가 보자.'); E.refreshHud(); });
    } else if (K.found && !K.done) {
      say('꼬마 다래', ['우와, 내 연이다! 진짜로 가져왔어!', '고마워! 이건 내 보물 1호야. (🪙 +30, ⭐ 성장 포인트 +1)', '다음엔 같이 날려 보자. 바람 아저씨 풍차가 다시 돌면 바람이 불 거야!'], () => { K.done = true; state.coins += 30; state.sp++; E.addCodex('kite'); E.gainXp(40); E.Sound.sfx.clear(); E.refreshHud(); });
    } else say('꼬마 다래', K.done ? ['바람이 불면 연이 하늘까지 올라가! 풍차가 빨리 돌았으면 좋겠다.'] : ['연은 동쪽 큰 나무들 맨 끝 꼭대기에 걸려 있어. 사다리 달린 나무부터 올라가!', '위에서는 금빛 알도 볼 수 있대. 새 둥지가 있거든.']);
  }
  function talkWind() {
    E.addCodex('windkeeper'); const L = S.letters;
    if (L.got && !L.d1) { L.d1 = true; E.Sound.sfx.quest(); E.gainXp(15); toast('✉️ 풍차지기에게 편지를 전했어요'); E.refreshHud(); }
    if (S.windRepaired) { say('풍차지기 바람', S.ember ? ['…바람이 좋군.'] : ['…날개가 돈다. 고맙다. 불씨는 저기 문 앞에 있다.']); return; }
    const status = () => `판자(나무) ${S.windPlanks}/8 · 빵 ${S.windFed ? 1 : 0}/1`;
    const menu = () => E.openMenu('🌬️ 풍차 수리', `${status()}\n가방/창고의 물건을 건네요.`, [
      { label: `🪵 판자(나무) 건네기 (${S.windPlanks}/8)`, disabled: S.windPlanks >= 8 || E.have('wood') < 1, run: () => { const n = Math.min(E.have('wood'), 8 - S.windPlanks); E.spend({ wood: n }); S.windPlanks += n; E.Sound.sfx.pick(); E.refreshHud(); check(); } },
      { label: '🍞 빵 건네기 (1개)', disabled: S.windFed || E.have('bread') < 1, run: () => { E.spend({ bread: 1 }); S.windFed = true; E.Sound.sfx.pick(); E.refreshHud(); check(); } },
    ]);
    const check = () => {
      if (S.windPlanks >= 8 && S.windFed) {
        E.closeMenu();
        say('풍차지기 바람', ['…판자, 그리고 빵까지. 오랜만이다, 따뜻한 걸 먹은 게.', '좋아. 날개를 고친다. 잠깐 비켜 있어라.', '(삐걱… 쿠우웅. 풍차 날개가 천천히 돌기 시작했다!)', '이걸 가져가라. 이 풍차 안에서 오래 기다리던 불씨다. (🪙 +30)'], () => { S.windRepaired = true; state.coins += 30; E.gainXp(60); E.Sound.sfx.clear(); E.refreshHud(); });
      } else menu();
    };
    say('풍차지기 바람', ['…누구냐. 아, 여행자인가.', '풍차는 날개판이 썩어서 멈췄다. 판자 여덟 장이 필요하다. 그리고… 하루 종일 굶었더니 힘이 없군. 빵 하나면 좋겠다.', '(말수는 적지만, 풍차 쪽을 바라보는 눈이 쓸쓸해 보인다.)'], () => { menu(); });
  }
  function talkHermit() {
    E.addCodex('hermit');
    if (!S.hermitDone && E.have('egg') >= 3) {
      say('구름 산악인', ['금빛 알이 셋… 둥지를 전부 다 돌았군! 이 높은 곳까지 와서 고맙다.', '답례로 이 도끼를 가져가라. 나무를 흔들면 하나 더 떨어진다. (🪓 낡은 도끼 획득! 🪙 +40)'], () => { E.spend({ egg: 3 }); S.hermitDone = true; state.items.axe = true; state.coins += 40; E.gainXp(40); E.Sound.sfx.clear(); E.refreshHud(); });
    } else say('구름 산악인', S.hermitDone ? ['여기 올라오면 마음이 맑아져. 바람 소리만 들리거든.'] : ['…하늘 위 차 한 잔, 어때. 난 구름이라고 불러.', `새 둥지가 세 곳 있어. 금빛 알을 모아 오면 보답하지. (${E.have('egg')}/3)`, '내려갈 땐 저쪽 짚라인이 최고야. 풍차 쪽으로 슝— 하고 내려가.']);
  }

  // --- 불씨(풍차 문 앞) ---
  const emberOrb = new THREE.Mesh(new THREE.IcosahedronGeometry(0.3, 1), new THREE.MeshBasicMaterial({ color: 0xfff0a0 })); emberOrb.position.set(POS.ember.x, 1.5, POS.ember.z); root.add(emberOrb);
  const emberLight = new THREE.PointLight(0xffe08a, 0, 14); emberLight.position.set(POS.ember.x, 1.6, POS.ember.z); root.add(emberLight);
  E.interactables.push({
    kind: 'ember2', x: POS.ember.x, z: POS.ember.z, r: 2.6, label: '✨ 바람결 불씨 받기',
    when: () => S.windRepaired && !S.ember,
    act: () => {
      S.ember = true; S.cleared = true; E.Sound.sfx.clear(); E.addCodex('ember2'); E.gainXp(80);
      say('바람결 불씨', ['포옥… 불씨가 손바닥 위로 날아와 앉았다. 풍차 날개 소리가 노래처럼 들린다.', '📖 지도책의 두 번째 장이 채워졌어요. — 2장 · 초록 언덕 마을 클리어 —', '(3장 "고요한 호수"는 준비 중이에요. 마을 일, 캐노피, 지하 유적을 더 둘러보세요.)'], E.refreshHud);
    },
  });

  // --- 반딧불 ---
  const fcount = 70, fpos = new Float32Array(fcount * 3);
  for (let i = 0; i < fcount; i++) { fpos[i * 3] = rand(rng) * 40; fpos[i * 3 + 1] = 0.6 + rng() * 3; fpos[i * 3 + 2] = rand(rng) * 40; }
  const fgeo = new THREE.BufferGeometry(); fgeo.setAttribute('position', new THREE.BufferAttribute(fpos, 3));
  const fireflies = new THREE.Points(fgeo, new THREE.PointsMaterial({ color: 0xfff3a0, size: 0.22, transparent: true, opacity: 0.4, depthWrite: false })); root.add(fireflies);

  const quests = () => {
    const L = [];
    const mainTarget = POS.windkeeper;
    if (!S.seedGiven) L.push({ t: '🧑‍🌾 농부 두리에게 마을 이야기를 들어보자', x: POS.duri.x, z: POS.duri.z, main: true });
    else if (!S.windRepaired) L.push({ t: `🌬️ 풍차 되살리기: 판자 ${S.windPlanks}/8 · 빵 ${S.windFed ? 1 : 0}/1`, x: mainTarget.x, z: mainTarget.z, main: true });
    else if (!S.ember) L.push({ t: '✨ 풍차 문 앞의 불씨를 받아오자', x: POS.ember.x, z: POS.ember.z, main: true });
    else L.push({ t: '✨ 2장 완료! 마을 일과 캐노피, 지하 유적을 더 둘러보세요.' });
    if (S.seedGiven && !S.duriDone) L.push({ t: `🌾 밀 수확 ${Math.min(3, S.harvested)}/3 (심고 → 이틀 쉬기 → 수확)` });
    if (!S.windRepaired) L.push({ t: `🍞 제빵사 밀가루: 밀 3개로 빵 굽기 ${S.bread.pending ? `(굽는 중: 빵 ${S.bread.pending})` : ''}` });
    if (!S.letters.done) L.push({ t: `✉️ 우체부 편지${S.letters.got ? `: 바람 ${S.letters.d1 ? '✅' : '⬜'} 학자 ${S.letters.d2 ? '✅' : '⬜'}` : ': 말을 걸어 보자'}` });
    if (!S.kite.done) L.push({ t: S.kite.found ? '🪁 다래에게 연 돌려주기' : S.kite.started ? '🪁 큰 나무 꼭대기의 연 찾기 (사다리 → 로프 다리)' : '🧒 꼬마 다래가 뭔가 찾고 있어요' });
    if (!S.hermitDone) L.push({ t: `🥚 캐노피의 금빛 알 ${E.have('egg')}/3 → 구름 산악인` });
    if (!S.cave.chest) L.push({ t: '🕳️ 서쪽 언덕 아래 동굴 탐험 (손전등 추천)' });
    return L;
  };

  const stepFn = (dt, t, dark) => {
    const nt = E.isNight(), walkSet = new Set(walkers.map((w) => w.n));
    for (const n of [npcs.duri, npcs.baker, npcs.courier, npcs.child]) n.group.visible = !nt;
    if (nt && !nightToast) { nightToast = true; toast('🌙 마을 사람들이 잠들었어요. 모닥불에서 쉬면 아침이 와요.'); } if (!nt) nightToast = false;
    Object.values(npcs).forEach((n, i) => { if (!walkSet.has(n)) E.animateHuman(n.rig, 0, 0, t + i * 1.7); });
    for (const w of walkers) {
      const g = w.n.group, near = Math.hypot(E.player.position.x - g.position.x, E.player.position.z - g.position.z) < 3.6;
      if (nt) { E.animateHuman(w.n.rig, 0, 0, t); continue; }
      if (near) { g.rotation.y = Math.atan2(E.player.position.x - g.position.x, E.player.position.z - g.position.z); E.animateHuman(w.n.rig, 0, 0, t); }
      else {
        const [tx, tz] = w.pts[w.i], dx = tx - g.position.x, dz = tz - g.position.z, d = Math.hypot(dx, dz);
        if (d < 0.4) w.i = (w.i + 1) % w.pts.length; else { g.position.x += dx / d * w.sp * dt; g.position.z += dz / d * w.sp * dt; g.rotation.y = Math.atan2(dx, dz); w.n.phase += dt * 7 * w.sp; E.animateHuman(w.n.rig, w.n.phase, 1, t); }
      }
      w.n.it.x = g.position.x; w.n.it.z = g.position.z;
    }
    if (sails && S.windRepaired) sails.rotation.z += dt * 1.3;
    emberOrb.rotation.y = t; emberOrb.position.y = 1.6 + Math.sin(t * 2) * 0.12;
    const showE = S.windRepaired && !S.ember; emberOrb.visible = showE;
    emberLight.intensity += ((showE ? 8 + dark * 8 : 0) - emberLight.intensity) * Math.min(1, dt * 2);
    crops.forEach((w, i) => { const d = S.farm[i]; w.visible = d >= 0; if (d >= 0) { const age = state.day - d, k = age >= 2 ? 1 : age === 1 ? 0.62 : 0.3; w.scale.setScalar(THREE.MathUtils.lerp(w.scale.x, 1.4 * k, Math.min(1, dt * 3))); } });
    for (const a of animals) {
      a.wait -= dt;
      if (a.wait <= 0) { a.tx = a.cx + rand(rng) * 4; a.tz = a.cz + rand(rng) * 4; a.wait = 2 + rng() * 5; }
      const dx = a.tx - a.o.position.x, dz = a.tz - a.o.position.z, d = Math.hypot(dx, dz);
      if (d > 0.15) { a.o.position.x += dx / d * a.sp * dt; a.o.position.z += dz / d * a.sp * dt; a.o.rotation.y = Math.atan2(dx, dz); }
    }
    fireflies.material.opacity = 0.2 + dark * 0.8; fireflies.material.size = 0.18 + dark * 0.18;
    const fp = fgeo.attributes.position; for (let i = 0; i < fp.count; i++) { fp.setY(i, fp.getY(i) + Math.sin(t * 1.3 + i) * 0.003); fp.setX(i, fp.getX(i) + Math.cos(t * 0.8 + i * 1.7) * 0.004); } fp.needsUpdate = true;
  };

  E.addExtras('2', { board: { x: 2.8, z: -1.6 }, shards: [{ x: -38, z: 26, idx: 0 }, { x: 30, z: 32, idx: 1 }, { x: -18, z: -36, idx: 2 }, { x: 28, z: -9.8, y: CAN_Y, air: true, idx: 3 }] });
  E.addMomoInt();
  const W2 = {
    id: '2', name: '초록 언덕 마을', half: 50, camTrees, fire: POS.campfire, save: { x: POS.campfire.x + 2.4, z: POS.campfire.z + 2.4 }, spawn: { x: 0, z: 42 },
    extraCollide: null,
    collideAir: (x, z) => GIANTS.some((g) => Math.hypot(x - g.x, z - g.z) < 3.2) || bridges.some(([ax, az, bx, bz]) => segDist(x, z, ax, az, bx, bz) < 0.75),
    onStep: stepFn, questLines: quests,
  };
  return W2;
}

// ============================================================ 지하 유적
export async function buildCave(E) {
  const { THREE, state, say, toast } = E, S = state.s2, C = S.cave, root = E.root, rng = E.makeRng(31);
  await E.loadAssets({ crysA: 'lair-crystal-column-877d1a', crysB: 'crystal-cluster-78f2d7', stal: 'lair-stalagmite-7d4d95', gold: 'gold-ore-chunk-6f1d9e', mcart: 'mine-cart-94bd76', chest: 'treasure-chest-c2ac4f', cladder: 'access-ladder-dcc590' },
    { crysA: 2.6, crysB: 1.2, stal: 3.0, gold: 0.7, mcart: 1.2, chest: 1.0, cladder: 5 });
  const clone = (k) => E.clone(k), place = E.place, blk = E.addBlocker;
  const floor = new THREE.Mesh(new THREE.CircleGeometry(30, 40), new THREE.MeshLambertMaterial({ color: 0x3a3f4a })); floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true; root.add(floor);
  const wall = new THREE.Mesh(new THREE.CylinderGeometry(25, 25, 16, 40, 1, true), new THREE.MeshLambertMaterial({ color: 0x232731, side: THREE.BackSide })); wall.position.y = 8; root.add(wall);
  const rigs = [], cave_ores = [];
  // 종유석(장애물 + 분위기)
  const stalSpots = [[-20, 4], [-18, -8], [-21, -2], [20, 2], [19, -10], [22, -3], [-8, 6], [9, 3], [-12, -18], [12, -18], [-4, -2], [5, -12], [-22, 14], [21, 14]];
  stalSpots.forEach(([x, z]) => { const o = place(clone('stal'), x, z, rng() * 6); o.scale.multiplyScalar(0.8 + rng() * 0.8); blk(x, z, 1.0); });
  place(clone('mcart'), 10, 14, 0.6); blk(10, 14, 1.0);
  // 출구
  place(clone('cladder'), 0, 23.4, 0); E.interactables.push({ kind: 'exit', x: 0, z: 21.6, r: 3.2, label: '⬆️ 지상으로 올라가기', act: () => E.loadStage('2', { spawn: { x: -33, z: -22 } }) });
  // 학자
  const sch = await addNpc(E, { id: 'professor-14dc4d', x: -6, z: 14, face: 1.0, label: '🧑‍🏫 동굴 학자와 이야기', act: talkScholar }); rigs.push(sch.rig);
  const lampL = new THREE.PointLight(0xffd9a0, 3.5, 12, 1.6); lampL.position.set(-5, 1.6, 13); root.add(lampL);
  // 수정 3개
  const cPos = [[-14, 0], [14, -4], [-3, -12]], cCol = [0x6fe3ff, 0xb78bff, 0x7dffb0];
  const crys = cPos.map(([x, z], i) => {
    const o = place(clone('crysA'), x, z, rng() * 6); blk(x, z, 0.9);
    const L = new THREE.PointLight(cCol[i], C.crystals[i] ? 9 : 1.2, 14, 1.5); L.position.set(x, 2, z); root.add(L);
    E.interactables.push({ kind: 'crystal', x, z, r: 2.3, label: () => (C.crystals[i] ? '💎 깨어난 수정' : '💎 수정에 손을 얹기'), act: () => activate(i) });
    return { o, L };
  });
  function activate(i) {
    if (C.crystals[i]) { toast('💎 이미 은은하게 빛나고 있어요.'); return; }
    C.crystals[i] = true; E.Sound.sfx.quest(); E.gainXp(20); E.addCodex('crystal'); toast(`💎 수정이 깨어났어요! (${C.crystals.filter(Boolean).length}/3)`);
    if (C.crystals.every(Boolean) && !C.door) { C.door = true; openDoor(true); }
    E.refreshHud();
  }
  // 고대 문 + 보물
  const doorMesh = new THREE.Mesh(new THREE.BoxGeometry(9, 6, 1.2), new THREE.MeshLambertMaterial({ color: 0x5a5f6c })); doorMesh.position.set(0, 3, -16); root.add(doorMesh);
  const doorBlk = []; for (let x = -4; x <= 4; x += 2) doorBlk.push(blk(x, -16, 1.2));
  for (const x of [-7.5, 7.5, -11, 11]) { const b = blk(x, -16, 2.2); const m = place(clone('stal'), x, -16, rng() * 6); m.scale.multiplyScalar(1.4); }
  const chest = place(clone('chest'), 0, -21, 0); blk(0, -21, 0.9);
  let doorOpenAnim = 0;
  function openDoor(anim) { for (const b of doorBlk) b.x = 9999; if (anim) { doorOpenAnim = 1; say('동굴', ['(쿠구구궁… 세 수정이 하나의 빛으로 이어지며 깊은 곳의 문이 열린다.)', '문 안쪽에서 반짝이는 보물 상자가 보인다.']); } else doorMesh.position.y = -6; }
  if (C.door) openDoor(false);
  E.interactables.push({
    kind: 'chest', x: 0, z: -19.6, r: 2.4, label: '📦 보물 상자 열기',
    act: () => { if (!C.door) { toast('🔒 두꺼운 돌문 너머에 있어요. 수정 3개를 깨워 볼까?'); return; } if (C.chest) { toast('상자는 비어 있어요.'); return; }
      C.chest = true; state.coins += 120; state.sp++; E.Sound.sfx.clear(); E.gainXp(60); say('보물 상자', ['끼익— 상자 안에는 오래된 동전과 낡은 지도 조각이 들어 있었다.', '(🪙 +120, ⭐ 성장 포인트 +1)'], E.refreshHud); },
  });
  // 광석 (하루가 지나면 다시 생김)
  [[-18, 11], [16, 8], [18, -14], [-18, -14], [8, -8]].forEach(([x, z], i) => {
    const o = place(clone('gold'), x, z, rng() * 6); o.scale.multiplyScalar(1.6); blk(x, z, 0.6);
    E.interactables.push({ kind: 'ore', x, z, r: 1.8, pri: 0.2, obj: { get visible() { return C.oreDay[i] !== state.day; } }, label: '⛏️ 반짝 광석 캐기', act: () => {
      if (!E.addItem('ore', 1)) return; C.oreDay[i] = state.day; E.Sound.sfx.pick(); E.gainXp(4); toast('⛏️ 반짝 광석 +1 (내일 다시 생겨요)'); E.refreshHud(); } });
    cave_ores.push([o, i]);
  });
  function talkScholar() {
    E.addCodex('scholar'); const L = S.letters;
    if (L.got && !L.d2) { L.d2 = true; E.Sound.sfx.quest(); E.gainXp(15); toast('✉️ 학자에게 편지를 전했어요'); E.refreshHud(); }
    if (!C.scholarMet) {
      say('동굴 학자', ['오, 손님이라니! 어둠 속에서 사람 얼굴을 보는 건 오랜만이군.', '나는 이 지하 유적을 연구하는 학자라네. 저 안쪽에 세 개의 수정이 잠들어 있어. 빛을 불어넣으면 깊은 곳의 문이 열린다고 옛 기록에 적혀 있지.', '손전등이 있으면 길이 훨씬 잘 보일 거야. 수정은 손을 얹으면 깨어난다네. 광석은 캐서 마을 장터에 팔아도 좋고.'], () => { C.scholarMet = true; E.gainXp(15); E.refreshHud(); });
    } else say('동굴 학자', C.chest ? ['고대의 문이 열리다니… 기록이 사실이었어! 정말 고맙네.'] : [`수정은 ${C.crystals.filter(Boolean).length}/3개 깨어났군. 서쪽, 동쪽, 그리고 깊은 곳을 찾아보게.`]);
  }
  const quests = () => {
    const L = [];
    L.push(C.chest ? { t: '🕳️ 지하 유적 탐험 완료! 광석을 캐 보세요.' } : C.door ? { t: '📦 열린 문 안쪽의 보물 상자를 찾아가 보자', x: 0, z: -19.6, main: true } : { t: `💎 깨어난 수정 ${C.crystals.filter(Boolean).length}/3 — 서쪽·동쪽·깊은 곳`, main: true });
    if (!S.letters.d2 && S.letters.got) L.push({ t: '✉️ 학자에게 편지 전하기' });
    return L;
  };
  const stepFn = (dt, t, dark) => {
    rigs.forEach((r, i) => E.animateHuman(r, 0, 0, t + i));
    crys.forEach((c, i) => { const tgt = C.crystals[i] ? 9 + Math.sin(t * 2 + i) * 1.5 : 1.2 + Math.sin(t * 3 + i) * 0.3; c.L.intensity += (tgt - c.L.intensity) * Math.min(1, dt * 3); });
    if (doorOpenAnim > 0) { doorMesh.position.y = Math.max(-6, doorMesh.position.y - dt * 2.2); if (doorMesh.position.y <= -6) doorOpenAnim = 0; }
    for (const [o, i] of cave_ores) o.visible = C.oreDay[i] !== state.day;
  };
  E.addExtras('2', { shards: [{ x: -8, z: -19, idx: 4 }] });
  E.addMomoInt();
  return Object.assign({}, {
    id: '2c', name: '지하 유적', half: 23, camTrees: [], fire: null, save: { x: 0, z: 18 }, spawn: { x: 0, z: 19 }, extraCollide: null,
    override: { sky: 0x06080e, fog: 0.05, sun: 0x6a78c8, si: 0.18, hi: 0.3 }, onStep: stepFn, questLines: quests,
  });
}
