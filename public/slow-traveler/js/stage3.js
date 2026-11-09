// 3장 · 고요한 호수 (낚시·배·등대) / 물속 동굴
const LAKE = { cx: 0, cz: -6, rx: 26, rz: 20 };
const ISL = { x: 10, z: -24, r: 8 };
const DOCK = { x0: -1.4, x1: 1.4, z0: 4.2, z1: 15.5 };
const P = {
  campfire: { x: -9, z: 17 }, angler: { x: -14.5, z: 13.2 }, fisher: { x: -3.4, z: 16.6 }, diver: { x: 7, z: -21 },
  boat: { x: 0, z: 2.4 }, light: { x: 12.5, z: -28 }, ember: { x: 10.4, z: -25.2 }, gate: { x: 0, z: 46 }, grotto: { x: 24.6, z: -8.2 },
};
const DOCKS = [
  { name: '호숫가 선착장', b: { x: 0, z: 2.4 }, land: { x: 0, z: 7 } },
  { name: '섬 선착장', b: { x: 3.6, z: -16.2 }, land: { x: 6.2, z: -18.4 } },
];
const FISH = ['fish_a', 'fish_b', 'fish_c', 'fish_d', 'fish_e'];
const FK = { fish_a: 'a', fish_b: 'b', fish_c: 'c', fish_d: 'd', fish_e: 'e' };
const RARITY = { fish_a: 0, fish_b: 0.3, fish_c: 0.4, fish_d: 0.7, fish_e: 1 };
const rand = (r) => r() * 2 - 1;
const lakeU = (x, z) => ((x - LAKE.cx) / LAKE.rx) ** 2 + ((z - LAKE.cz) / LAKE.rz) ** 2;
const inLake = (x, z) => lakeU(x, z) < 1;
const onDock = (x, z, m = 0) => x > DOCK.x0 - m && x < DOCK.x1 + m && z > DOCK.z0 - m && z < DOCK.z1 + m;
const onIsland = (x, z, m = 0) => Math.hypot(x - ISL.x, z - ISL.z) < ISL.r + m;
const isLand = (x, z) => !inLake(x, z) || onDock(x, z) || onIsland(x, z);
const boatOk = (x, z) => inLake(x, z) && lakeU(x, z) < 0.93 && !onIsland(x, z, 1.4) && !onDock(x, z, 0.9);

async function addNpc(E, spec) {
  const c = await E.loadCharacter(spec.id, spec.opts || {}, spec.scale || 1);
  E.place(c.group, spec.x, spec.z, spec.face || 0); E.addBlocker(spec.x, spec.z, 0.6);
  const it = { kind: 'npc', x: spec.x, z: spec.z, r: spec.r || 2.6, label: spec.label, act: spec.act, pri: 0, when: spec.when };
  E.interactables.push(it); return { it, rig: c.rig, group: c.group };
}

// ============================================================ 호수 지상
export async function buildStage3(E) {
  const { THREE, state, say, toast } = E, S3 = state.s3, root = E.root, rng = E.makeRng(123);
  await E.loadAssets({
    oak: 'broadleaf-oak-997c22', light: 'old-lighthouse-48ca6c', rboat: 'wooden-rowboat-916981', reed: 'cattail-reed-6abbb3', reedbed: 'reed-bed-bbbefb',
    lotus: 'lotus-flower-cluster-bc129a', lily: 'lily-pad-cluster-457382', rock: 'large-boulder-a29b99', lamp: 'lamp-post-c9e409', bench: 'plank-bench-c46528',
    cabin: 'porch-log-cabin-d2f3ef', rod: 'propped-fishing-rod-072978', buoy: 'dive-marker-buoy-21beb7',
    fchr: 'green-chromis-a38447', fang: 'flame-angelfish-ce502b', ffox: 'foxface-rabbitfish-6a7006',
  }, { oak: 8, light: 15, rboat: 0.95, reed: 1.6, reedbed: 1.3, lotus: 0.5, lily: 0.12, rock: 2.2, lamp: 3.2, bench: 0.9, cabin: 4.6, rod: 1.6, buoy: 1.2, fchr: 0.45, fang: 0.5, ffox: 0.5 });
  const clone = (k) => E.clone(k), place = E.place, blk = E.addBlocker, camTrees = [], rigs = [];
  let boating = false;

  // --- 땅 + 호수 ---
  const geo = new THREE.PlaneGeometry(140, 140, 100, 100); geo.rotateX(-Math.PI / 2);
  const p = geo.attributes.position, col = [], rr = E.makeRng(5);
  const grass = new THREE.Color(0x86c070), grass2 = new THREE.Color(0xa0d482), sand = new THREE.Color(0xe3d3a2), bed = new THREE.Color(0x9a8a63);
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), z = p.getZ(i), u = lakeU(x, z);
    let c = grass.clone().lerp(grass2, (Math.sin(x * 0.12) * Math.cos(z * 0.1) + 1) / 2).lerp(new THREE.Color(0x70ac5a), rr() * 0.2);
    if (u < 1.0) c = bed.clone().lerp(sand, THREE.MathUtils.smoothstep(u, 0.6, 1)); else if (u < 1.28) c.lerp(sand, THREE.MathUtils.smoothstep(1.28 - u, 0, 0.28));
    if (onIsland(x, z, 1.5)) c = grass.clone().lerp(sand, THREE.MathUtils.smoothstep(Math.hypot(x - ISL.x, z - ISL.z), ISL.r - 1.5, ISL.r + 1.5));
    col.push(c.r, c.g, c.b);
  }
  // 호수 바닥은 낮게(물 아래로 보이도록)
  for (let i = 0; i < p.count; i++) { const x = p.getX(i), z = p.getZ(i), u = lakeU(x, z); if (u < 1.05 && !onIsland(x, z, 0)) p.setY(i, -1.2 * THREE.MathUtils.smoothstep(1.05 - u, 0, 0.35)); }
  geo.computeVertexNormals(); geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const ground = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true })); ground.receiveShadow = true; root.add(ground);
  const water = new THREE.Mesh(new THREE.CircleGeometry(1, 72), new THREE.MeshLambertMaterial({ color: 0x6ec5e8, transparent: true, opacity: 0.72 }));
  water.rotation.x = -Math.PI / 2; water.scale.set(LAKE.rx * 1.02, LAKE.rz * 1.02, 1); water.position.set(LAKE.cx, 0, LAKE.cz); root.add(water);
  for (const [x, z, r] of [[-52, -34, 16], [50, -40, 18], [-54, 30, 15], [54, 30, 15], [4, -60, 22], [-6, 62, 10]]) { const h = new THREE.Mesh(new THREE.SphereGeometry(r, 22, 12), new THREE.MeshLambertMaterial({ color: 0x78b45c })); h.scale.y = 0.5; h.position.set(x, -r * 0.18, z); root.add(h); blk(x, z, r * 0.9); }

  // --- 선착장 · 배 ---
  const wood = new THREE.MeshLambertMaterial({ color: 0xa0723e }), woodD = new THREE.MeshLambertMaterial({ color: 0x6f4a28 });
  const deck = new THREE.Mesh(new THREE.BoxGeometry(DOCK.x1 - DOCK.x0, 0.22, DOCK.z1 - DOCK.z0), wood); deck.position.set(0, 0.35, (DOCK.z0 + DOCK.z1) / 2); deck.receiveShadow = deck.castShadow = true; root.add(deck);
  for (let z = DOCK.z0 + 0.6; z < DOCK.z1; z += 2.6) for (const x of [DOCK.x0 + 0.2, DOCK.x1 - 0.2]) { const post = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.12, 1.6, 7), woodD); post.position.set(x, 0, z); root.add(post); }
  const ipier = new THREE.Mesh(new THREE.BoxGeometry(3.4, 0.2, 2.6), wood); ipier.position.set(4.9, 0.3, -17.4); ipier.rotation.y = -0.6; root.add(ipier);
  place(clone('lamp'), 1.2, 12, 0).position.y = 0.3; place(clone('lamp'), -1.2, 6, 0).position.y = 0.3;
  const boat = clone('rboat'); boat.position.set(P.boat.x, 0.02, P.boat.z); boat.rotation.y = Math.PI; root.add(boat);
  const boatPos = { x: P.boat.x, z: P.boat.z };
  place(clone('buoy'), -3, 0, 0); place(clone('buoy'), 8, -10, 0);

  // --- 마을(호숫가) ---
  const cabin = place(clone('cabin'), -17.5, 16.5, 0.6); blk(-17.5, 16.5, 3.2); E.makeFadable(cabin, -17.5, 16.5, 4.2);
  place(clone('rod'), -14.2, 14.2, 0.4);
  for (const [x, z, ry] of [[-12, 15.6, 0.2], [-7, 20.5, 3.3], [5, 17.5, -1.6]]) { place(clone('bench'), x, z, ry); blk(x, z, 0.8); }
  const camp = place(clone('camp'), P.campfire.x, P.campfire.z); camp.scale.multiplyScalar(2); blk(P.campfire.x, P.campfire.z, 1);
  const campLight = new THREE.PointLight(0xffa24a, 6, 14, 1.6); campLight.position.set(P.campfire.x, 1.3, P.campfire.z); root.add(campLight); E.setCampfire(campLight);
  E.interactables.push({ kind: 'camp', x: P.campfire.x, z: P.campfire.z, r: 3.2, label: '🔥 모닥불 (쉬기·저장·장작)', act: E.openCamp });
  // 섬 + 등대
  const mound = new THREE.Mesh(new THREE.CylinderGeometry(ISL.r, ISL.r + 1.5, 0.9, 32), new THREE.MeshLambertMaterial({ color: 0x8cc474 })); mound.position.set(ISL.x, 0.1, ISL.z); root.add(mound);
  const lh = place(clone('light'), P.light.x, P.light.z, 0.3); blk(P.light.x, P.light.z, 3.2); E.makeFadable(lh, P.light.x, P.light.z, 5);
  const lhBeam = new THREE.Mesh(new THREE.ConeGeometry(7, 22, 20, 1, true), new THREE.MeshBasicMaterial({ color: 0xfff1b0, transparent: true, opacity: 0.18, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  lhBeam.position.set(P.light.x, 13, P.light.z); lhBeam.rotation.z = Math.PI / 2; lhBeam.visible = false; const beamPivot = new THREE.Group(); beamPivot.position.set(P.light.x, 13.5, P.light.z); beamPivot.add(lhBeam); lhBeam.position.set(11, 0, 0); root.add(beamPivot);
  const lhLight = new THREE.PointLight(0xffe7a0, 0, 26, 1.4); lhLight.position.set(P.light.x, 13.5, P.light.z); root.add(lhLight);
  // 이정표/동굴 입구
  place(clone('sign'), P.gate.x + 2, P.gate.z - 2, 0.3); blk(P.gate.x + 2, P.gate.z - 2, 0.5);
  E.interactables.push({ kind: 'gate', x: P.gate.x + 2, z: P.gate.z - 2, r: 3, label: '🧭 이정표: 초록 언덕 마을 (2장)으로 돌아가기', act: () => E.loadStage('2', { spawn: { x: -3, z: -42 } }) });
  const mouth = new THREE.Mesh(new THREE.CircleGeometry(2.4, 20, 0, Math.PI), new THREE.MeshBasicMaterial({ color: 0x03141c, side: THREE.DoubleSide })); mouth.position.set(P.grotto.x + 1.3, 0.1, P.grotto.z); mouth.rotation.y = -Math.PI / 2; root.add(mouth);
  for (const [x, z, s] of [[27.2, -11.4, 1.8], [27.4, -4.6, 1.6], [29, -8, 2.4]]) { const o = place(clone('rock'), x, z, rr() * 6); o.scale.multiplyScalar(s); blk(x, z, 1.5 * s * 0.7); }

  // --- 나무 · 갈대 · 연꽃 ---
  const trees = [];
  for (let n = 0; n < 700 && trees.length < 60; n++) {
    const x = rand(rng) * 47, z = rand(rng) * 47;
    if (lakeU(x, z) < 1.55 || onIsland(x, z, 3) || Math.hypot(x - P.campfire.x, z - P.campfire.z) < 6 || Math.hypot(x + 15, z - 15) < 8 || Math.abs(x) < 3.6 && z > 4) continue;
    if (trees.some((t) => Math.hypot(x - t.x, z - t.z) < 4)) continue;
    trees.push({ x, z, s: 0.8 + rng() * 0.6, k: rng() < 0.55 ? 'oak' : (rng() < 0.5 ? 'fir' : 'ginkgo') });
  }
  trees.forEach((t) => { const o = place(clone(t.k), t.x, t.z, rng() * 6.28); o.scale.multiplyScalar(t.s); blk(t.x, t.z, 0.7 * t.s); E.makeFadable(o, t.x, t.z, (t.k === 'oak' ? 2.8 : t.k === 'fir' ? 2.4 : 1.4) * t.s); camTrees.push({ k: 'fir', x: t.x, z: t.z, s: (t.k === 'oak' ? 1.4 : 1) * t.s }); });
  for (let i = 0; i < 26; i++) { const a = rng() * 6.28, f = 1.0 + rng() * 0.1, x = LAKE.cx + Math.cos(a) * LAKE.rx * f, z = LAKE.cz + Math.sin(a) * LAKE.rz * f; if (onDock(x, z, 2) || Math.hypot(x - P.campfire.x, z - P.campfire.z) < 5) continue; const o = place(clone(rng() < 0.5 ? 'reed' : 'reedbed'), x, z, rng() * 6); o.scale.multiplyScalar(0.9 + rng() * 0.5); }
  const pads = [];
  for (let i = 0; i < 14; i++) { const a = rng() * 6.28, f = 0.35 + rng() * 0.5, x = LAKE.cx + Math.cos(a) * LAKE.rx * f, z = LAKE.cz + Math.sin(a) * LAKE.rz * f; if (onIsland(x, z, 3) || onDock(x, z, 3)) continue; const o = place(clone(rng() < 0.5 ? 'lily' : 'lotus'), x, z, rng() * 6); o.position.y = 0.04; pads.push(o); }
  // 물속 물고기(분위기)
  const swimmers = [];
  for (let i = 0; i < 9; i++) { const k = ['fchr', 'fang', 'ffox'][i % 3], o = clone(k); o.position.y = -0.35; root.add(o); swimmers.push({ o, a: rng() * 6.28, r: 5 + rng() * 14, sp: 0.18 + rng() * 0.25, cx: LAKE.cx * 0.3 + rand(rng) * 4, cz: LAKE.cz + rand(rng) * 4, y: -0.25 - rng() * 0.4 }); }

  // --- 낚시 ---
  const spots = [[0, 5.6], ...[180, 150, 210, 30, 60, 120, 240, 300].map((deg) => { const a = deg * Math.PI / 180; return [LAKE.cx + Math.cos(a) * LAKE.rx * 1.07, LAKE.cz + Math.sin(a) * LAKE.rz * 1.07]; })];
  const where = (x, z) => (onDock(x, z, 1) ? 'dock' : 'shore');
  spots.forEach(([x, z]) => E.interactables.push({ kind: 'fishspot', x, z, r: 3.4, pri: 0.5, label: '🎣 낚시하기', act: () => startFish(where(x, z)), when: () => !boating }));
  E.interactables.push({ kind: 'fishboat', follow: E.player, x: 0, z: 0, r: 99, pri: 3, label: '🎣 배 위에서 낚시하기', act: () => startFish('boat'), when: () => boating });
  let fishing = null;
  const fishEl = () => {
    let el = document.getElementById('fishui');
    if (!el) {
      el = document.createElement('div'); el.id = 'fishui';
      el.style.cssText = 'position:fixed;left:50%;bottom:150px;transform:translateX(-50%);width:min(430px,90vw);background:rgba(255,252,240,.96);border-radius:20px;padding:14px 16px;box-shadow:0 8px 24px rgba(0,0,0,.25);z-index:7;text-align:center;font-size:16px;pointer-events:auto;color:#3b3a2e;line-height:1.5';
      el.innerHTML = '<div id="fi-msg"></div><div id="fi-bar" style="display:none;position:relative;height:24px;margin-top:10px;background:#dfe9ee;border-radius:99px;overflow:hidden"><div id="fi-zone" style="position:absolute;top:0;bottom:0;background:#8fd16a;border-radius:99px"></div><div id="fi-needle" style="position:absolute;top:-2px;bottom:-2px;width:7px;background:#e0562a;border-radius:3px"></div></div><div id="fi-hint" style="margin-top:8px;font-size:12px;color:#8a8a7a"></div>';
      document.body.appendChild(el); el.addEventListener('pointerdown', (e) => { e.stopPropagation(); E.capture && E.capture(); });
    }
    return el;
  };
  const setMsg = (m, h = '', bar = false) => { const el = fishEl(); el.style.display = 'block'; el.querySelector('#fi-msg').innerHTML = m; el.querySelector('#fi-hint').textContent = h; el.querySelector('#fi-bar').style.display = bar ? 'block' : 'none'; };
  const closeFish = () => { if (fishing) { clearTimeout(fishing.timer); cancelAnimationFrame(fishing.raf); } fishing = null; E.capture = null; E.lock = false; const el = document.getElementById('fishui'); if (el) el.style.display = 'none'; };
  const endFish = (msg, ms = 1000) => { if (!fishing) return; clearTimeout(fishing.timer); cancelAnimationFrame(fishing.raf); fishing.phase = 'done'; E.capture = () => {}; setMsg(msg, '', false); setTimeout(closeFish, ms); };
  function startFish(w) {
    if (fishing) return;
    if (!S3.taught) { toast('🎣 먼저 호숫가 오두막의 낚시 노인 강태에게 낚시를 배워 보자.'); return; }
    fishing = { phase: 'wait', where: w }; E.lock = true; E.capture = press;
    setMsg('🎣 찌를 던졌어요… 기다리는 중', '"!"가 뜨면 E / 탭으로 당겨요. 일찍 당기면 놓쳐요.');
    fishing.timer = setTimeout(() => {
      if (!fishing) return; fishing.phase = 'bite'; setMsg('❗ <b>입질이다!</b> 지금 당겨요!', 'E / 탭'); E.Sound.sfx.whistle();
      fishing.timer = setTimeout(() => endFish('😅 놓쳤어요… 다시 던져 볼까요?'), 1800 + S3.rod * 500);
    }, W3.debug.fast ? 300 : 2000 + Math.random() * 3500);
  }
  function pickFish(w) {
    const h = E.timeSys.hour, night = h >= 21 || h < 4.5, dusk = h >= 16.5 && h < 20.5, dawn = h >= 5 && h < 7.8;
    const wt = { fish_a: 6, fish_b: 3 + (dusk ? 5 : 0), fish_c: w === 'boat' ? 5 : 1.5, fish_d: night ? 4 : 0, fish_e: dawn && S3.rod >= 1 ? 1.4 : 0 };
    let sum = Object.values(wt).reduce((a, b) => a + b, 0), r = Math.random() * sum;
    for (const k of FISH) { r -= wt[k]; if (r <= 0) return k; } return 'fish_a';
  }
  function press() {
    if (!fishing) return;
    if (fishing.phase === 'wait') { endFish('🎣 너무 일찍 당겼어요. 물고기가 놀라 달아났어요.'); return; }
    if (fishing.phase === 'bite') { clearTimeout(fishing.timer); startReel(); return; }
    if (fishing.phase === 'reel') finishReel();
  }
  function startReel() {
    const fish = pickFish(fishing.where), rar = RARITY[fish];
    fishing.fish = fish; fishing.phase = 'reel';
    fishing.zw = Math.max(0.12, 0.36 + S3.rod * 0.12 - rar * 0.2); fishing.zc = 0.22 + Math.random() * 0.56; fishing.speed = 2.4 + rar * 2.2 + Math.random(); fishing.t0 = performance.now(); fishing.pos = 0.5;
    const el = fishEl(); const z = el.querySelector('#fi-zone'); z.style.left = `${(fishing.zc - fishing.zw / 2) * 100}%`; z.style.width = `${fishing.zw * 100}%`;
    setMsg('🐟 힘겨루기! <b>초록 구간</b>에서 당겨요!', 'E / 탭', true);
    const tick = () => { if (!fishing || fishing.phase !== 'reel') return; fishing.pos = 0.5 + 0.5 * Math.sin((performance.now() - fishing.t0) / 1000 * fishing.speed); el.querySelector('#fi-needle').style.left = `calc(${fishing.pos * 100}% - 3px)`; fishing.raf = requestAnimationFrame(tick); };
    tick();
  }
  function finishReel() {
    const ok = W3.debug.cheat || Math.abs(fishing.pos - fishing.zc) <= fishing.zw / 2, fish = fishing.fish;
    if (!ok) { endFish('🐟 도망갔어요… 아쉬워요!'); return; }
    const first = !S3.species[FK[fish]], got = E.addItem(fish, 1);
    S3.species[FK[fish]]++; S3.caught++; E.Sound.sfx.clear(); E.gainXp(6 + Math.round(RARITY[fish] * 14)); E.addCodex(fish, 1); E.trainTick(); E.refreshHud();
    endFish(`${E.ICON[fish]} <b>${E.ITEM_NAME[fish]}</b> 낚았어요! (${E.PRICE[fish]}🪙)${first ? '<br>📖 새 도감 등록!' : ''}${got ? '' : '<br>(가방이 가득 차서 놓아줬어요)'}`, 1700);
  }

  // --- NPC ---
  const npcs = {};
  npcs.angler = await addNpc(E, { id: 'lake-angler-1c4740', ...P.angler, face: 1.8, label: '🎣 낚시 노인 강태와 이야기', act: talkAngler });
  npcs.fisher = await addNpc(E, { id: 'fisherman-in-waders-6dc25e', ...P.fisher, face: 2.6, label: '🧑‍🔧 어부 물결과 이야기', act: talkFisher });
  npcs.diver = await addNpc(E, { id: 'lifeguard-321302', ...P.diver, face: 4.2, label: '🤿 등대지기 파랑과 이야기', act: talkDiver });
  for (const n of Object.values(npcs)) rigs.push(n.rig);
  const fishCount = () => FISH.reduce((a, k) => a + state.inv[k] + state.store[k], 0);
  const speciesDone = () => Object.values(S3.species).filter((n) => n > 0).length;

  function talkAngler() {
    E.addCodex('angler');
    if (!S3.taught) {
      say('낚시 노인 강태', ['허허, 이 고요한 호수에 손님이 오다니. 난 강태. 평생 찌만 바라보며 산 늙은이지.', '낚시는 간단해. 호숫가나 선착장에서 E로 찌를 던지고, 기다리다가 "!"가 뜨면 당겨. 그다음엔 초록 구간에서 한 번 더!', '물고기는 시간대마다 달라. 노을엔 불꽃 천사고기, 밤엔 달빛 고기, 새벽엔 아주 드물게 황금 고기가 올라오지. 배를 타면 깊은 곳 물고기도 낚고.', '자, 우선 아무 물고기나 세 마리만 낚아 와 봐. 그럼 내 쓸 만한 낚싯대를 주마.'], () => { S3.taught = true; E.gainXp(25); E.Sound.sfx.quest(); toast('🎣 낚시를 배웠어요! 호숫가에서 E를 눌러 보자.'); E.refreshHud(); });
    } else if (!S3.anglerDone && S3.caught >= 3) {
      say('낚시 노인 강태', ['허, 세 마리나! 손이 제법 빠르구먼.', '약속한 낚싯대야. 초록 구간이 더 넓어질 게야. (🎣 좋은 낚싯대, 🪙 +30) 이젠 새벽에 황금 고기도 올라올 수 있어.', '다섯 종류를 전부 낚아 오면 내가 아끼던 걸 하나 더 주마.'], () => { S3.anglerDone = true; S3.rod = 1; state.coins += 30; E.gainXp(40); E.Sound.sfx.clear(); E.refreshHud(); });
    } else if (S3.anglerDone && !S3.masterDone && speciesDone() >= 5) {
      say('낚시 노인 강태', ['다섯 종류를 전부…! 황금 고기까지 낚다니, 내가 졌네.', '이 늙은이의 마음이야. (🪙 +80, ⭐ 성장 포인트 +1) 호수가 자네를 기억할 게야.'], () => { S3.masterDone = true; state.coins += 80; state.sp++; E.gainXp(60); E.Sound.sfx.clear(); E.refreshHud(); });
    } else say('낚시 노인 강태', S3.masterDone ? ['서두르는 물고기는 없지. 자네도 그렇고.'] : [`지금까지 낚은 물고기는 ${S3.caught}마리, 종류는 ${speciesDone()}/5.`, S3.anglerDone ? '노을, 밤, 새벽에 다른 물고기가 올라와. 배 위에선 깊은 곳 물고기도!' : '아무 물고기나 세 마리만 낚아 오게나.']);
  }
  function talkFisher() {
    E.addCodex('fisher');
    const menu = () => E.openMenu('🧑‍🔧 어부 물결', S3.boatFixed ? '낚은 물고기를 시세의 1.4배로 사 줘요.' : `낡은 배를 고치려면 판자(나무) 6개가 필요해요. (${Math.min(6, E.have('wood'))}/6)`, S3.boatFixed ? [sellRow('inv'), sellRow('store')] : [
      { label: `🪵 나무 6개로 배 고치기`, disabled: E.have('wood') < 6, run: () => { E.spend({ wood: 6 }); S3.boatFixed = true; E.Sound.sfx.clear(); E.gainXp(40); E.closeMenu(); toast('⛵ 배가 수리됐어요! 선착장에서 E로 타요.'); E.refreshHud(); } },
    ]);
    const sellRow = (src) => {
      const o = state[src], total = FISH.reduce((a, k) => a + o[k] * Math.floor(E.PRICE[k] * 1.4), 0);
      return { label: `${src === 'inv' ? '가방' : '창고'} 물고기 모두 팔기 (+${total}🪙)`, disabled: !total, run: () => { for (const k of FISH) o[k] = 0; state.coins += total; E.Sound.sfx.pick(); E.gainXp(2); toast(`🪙 +${total}`); E.refreshHud(); menu(); } };
    };
    if (!S3.fisherMet) say('어부 물결', ['어이, 여행자! 난 물결. 이 선착장에서 배를 돌보는 어부야.', '저 배는 판자가 썩어서 못 타. 나무 여섯 개만 구해 오면 고쳐 줄게. 그러면 저기 섬 등대도 가 볼 수 있어.', '고친 다음에는 낚은 물고기를 시세의 1.4배로 사 줄게. 장터보다 후하지!'], () => { S3.fisherMet = true; E.gainXp(10); menu(); });
    else menu();
  }
  function talkDiver() {
    E.addCodex('diver');
    if (S3.pearlsGiven) { say('등대지기 파랑', S3.ember ? ['…등대 불빛이 호수를 지켜 줘. 고마워.'] : ['불은 켜졌어. 문 앞의 불씨를 가져가.']); return; }
    const got = S3.pearls.filter(Boolean).length;
    if (!S3.diverMet) {
      say('등대지기 파랑', ['…어? 육지 사람? 배를 타고 온 거야? 대단하네.', '난 파랑. 이 섬 등대의 등대지기이자 잠수부야. 등대 불은 오래전에 꺼졌어. 불씨는 렌즈 속에 있는데, 렌즈를 닦을 "진주"가 필요해.', '진주는 동쪽 바위 아래 물속 동굴에 있어. 배를 타고 입구까지 가서 들어가 봐. 어둡고 조용한 곳이야, 손전등이 있으면 좋겠지.', '진주 세 개만 가져다줘. 그러면 등대에 다시 불을 켤게.'], () => { S3.diverMet = true; E.gainXp(20); E.Sound.sfx.quest(); toast('🦪 물속 동굴에서 진주 3개를 찾아 오자.'); E.refreshHud(); });
    } else if (got >= 3) {
      say('등대지기 파랑', ['진주 세 개… 이 은은한 빛! 정말 찾아왔구나.', '(파랑이 렌즈를 닦고 불을 붙이자 등대 위에서 따뜻한 빛줄기가 호수를 쓸고 지나간다!)', '불씨는 문 앞에 있어. 가져가. 이 호수가 너를 기억할 거야. (🪙 +40)'], () => { S3.pearlsGiven = true; S3.lit = true; state.coins += 40; E.gainXp(60); E.Sound.sfx.clear(); E.refreshHud(); });
    } else say('등대지기 파랑', [`진주는 ${got}/3개. 물속 동굴은 호수 동쪽 바위 아래야. 배를 타고 가 봐.`]);
  }

  // --- 불씨 ---
  const orb = new THREE.Mesh(new THREE.IcosahedronGeometry(0.3, 1), new THREE.MeshBasicMaterial({ color: 0xbfe9ff })); orb.position.set(P.ember.x, 1.5, P.ember.z); root.add(orb);
  const orbLight = new THREE.PointLight(0xa8e0ff, 0, 14); orbLight.position.set(P.ember.x, 1.6, P.ember.z); root.add(orbLight);
  E.interactables.push({
    kind: 'ember3', x: P.ember.x, z: P.ember.z, r: 2.6, label: '✨ 물결빛 불씨 받기', when: () => S3.lit && !S3.ember,
    act: () => { S3.ember = true; S3.cleared = true; E.Sound.sfx.clear(); E.addCodex('ember3'); E.gainXp(100); say('물결빛 불씨', ['포옥… 푸른 불씨가 손바닥에서 파도처럼 일렁인다.', '📖 지도책의 세 번째 장이 채워졌어요. — 3장 · 고요한 호수 클리어 —', '(4장 "옛 유적 계곡"은 준비 중이에요. 낚시와 배 여행을 더 즐겨 보세요.)'], E.refreshHud); },
  });

  // --- 배 타기 / 내리기 / 동굴 입구 ---
  E.interactables.push({
    kind: 'boat', follow: { position: boat.position }, x: 0, z: 0, r: 3.4, pri: 0.2, when: () => !boating,
    label: () => (S3.boatFixed ? '⛵ 배에 타기' : '🔨 낡은 배 (어부 물결에게 물어보자)'),
    act: () => { if (!S3.boatFixed) { toast('🔨 판자가 썩어서 아직 못 타요. 어부 물결이 고쳐 줄 거예요.'); return; } boardBoat(); },
  });
  DOCKS.forEach((d) => E.interactables.push({ kind: 'dock', x: d.b.x, z: d.b.z, r: 4.4, pri: 0.1, when: () => boating, label: `⚓ 내리기 (${d.name})`, act: () => { boating = false; boatPos.x = d.b.x; boatPos.z = d.b.z; E.player.position.set(d.land.x, 0, d.land.z); toast(`⚓ ${d.name}에 내렸어요.`); } }));
  E.interactables.push({ kind: 'grottoDoor', x: P.grotto.x, z: P.grotto.z, r: 4.6, pri: 0.1, when: () => boating, label: '🕳️ 물속 동굴로 들어가기', act: () => { if (!state.skills.lantern) toast('🔦 어두울 것 같아요… 손전등이 있으면 좋겠어요. (그래도 들어가요)'); E.loadStage('3c'); } });
  function boardBoat() { boating = true; boatPos.x = boat.position.x; boatPos.z = boat.position.z; E.player.position.set(boatPos.x, 0, boatPos.z); toast('⛵ 노를 저어요! WASD로 이동, 가까운 선착장에서 내려요.'); E.Sound.sfx.pick(); }
  if (state.flags.boatReturn) { state.flags.boatReturn = false; boating = true; boatPos.x = P.grotto.x - 2; boatPos.z = P.grotto.z + 0.5; }

  // --- 반딧불 ---
  const fc = 60, fpos = new Float32Array(fc * 3); for (let i = 0; i < fc; i++) { fpos[i * 3] = rand(rng) * 40; fpos[i * 3 + 1] = 0.6 + rng() * 3; fpos[i * 3 + 2] = rand(rng) * 40; }
  const fgeo = new THREE.BufferGeometry(); fgeo.setAttribute('position', new THREE.BufferAttribute(fpos, 3));
  const flies = new THREE.Points(fgeo, new THREE.PointsMaterial({ color: 0xfff3a0, size: 0.2, transparent: true, opacity: 0.4, depthWrite: false })); root.add(flies);

  const quests = () => {
    const L = [], c = S3.pearls.filter(Boolean).length;
    if (!S3.taught) L.push({ t: '🎣 호숫가 오두막의 낚시 노인 강태를 만나 보자', x: P.angler.x, z: P.angler.z, main: true });
    else if (!S3.boatFixed) L.push({ t: `⛵ 어부 물결과 배 고치기 (나무 ${Math.min(6, E.have('wood'))}/6)`, x: P.fisher.x, z: P.fisher.z, main: true });
    else if (!S3.diverMet) L.push({ t: '🏝️ 배를 타고 섬 등대의 파랑을 만나자', x: P.diver.x, z: P.diver.z, main: true });
    else if (!S3.pearlsGiven) L.push({ t: c >= 3 ? '🏝️ 진주 3개를 파랑에게 가져가자' : `🦪 물속 동굴의 진주 ${c}/3 (동쪽 바위 아래, 배로)`, x: c >= 3 ? P.diver.x : P.grotto.x, z: c >= 3 ? P.diver.z : P.grotto.z, main: true });
    else if (!S3.ember) L.push({ t: '✨ 등대 문 앞의 불씨를 받아오자', x: P.ember.x, z: P.ember.z, main: true });
    else L.push({ t: '✨ 3장 완료! 낚시와 배 여행을 즐겨 보세요.' });
    if (S3.taught && !S3.anglerDone) L.push({ t: `🐟 물고기 낚기 ${Math.min(3, S3.caught)}/3 → 강태` });
    if (S3.anglerDone && !S3.masterDone) L.push({ t: `📖 물고기 도감 ${speciesDone()}/5 (노을·밤·새벽·배 위)` });
    if (S3.boatFixed && !boating) L.push({ t: '⛵ 선착장의 배를 타고 호수를 건너 보자' });
    return L;
  };

  const stepFn = (dt, t, dark) => {
    rigs.forEach((r, i) => E.animateHuman(r, 0, 0, t + i * 1.9));
    // 배: 타고 있으면 플레이어를 따라가고, 아니면 정박해 둔다
    if (boating) { boatPos.x = E.player.position.x; boatPos.z = E.player.position.z; boat.rotation.y = E.player.rotation.y; }
    boat.position.set(boatPos.x, 0.03 + Math.sin(t * 1.6) * 0.04, boatPos.z); boat.rotation.z = Math.sin(t * 1.3) * 0.03;
    pads.forEach((o, i) => { o.position.y = 0.04 + Math.sin(t * 1.2 + i) * 0.015; });
    swimmers.forEach((f) => { f.a += dt * f.sp / Math.max(3, f.r) * 8; const x = f.cx + Math.cos(f.a) * f.r * 1.2, z = f.cz + Math.sin(f.a) * f.r * 0.9; f.o.position.set(x, f.y + Math.sin(t + f.a) * 0.05, z); f.o.rotation.y = -f.a + Math.PI; });
    water.material.opacity = 0.7 + Math.sin(t * 0.8) * 0.03;
    beamPivot.rotation.y += dt * 0.7; lhBeam.visible = S3.lit; lhLight.intensity += ((S3.lit ? 10 + dark * 14 : 0) - lhLight.intensity) * Math.min(1, dt * 2);
    orb.visible = S3.lit && !S3.ember; orb.rotation.y = t; orb.position.y = 1.5 + Math.sin(t * 2) * 0.12; orbLight.intensity += ((orb.visible ? 6 + dark * 6 : 0) - orbLight.intensity) * Math.min(1, dt * 2);
    flies.material.opacity = 0.2 + dark * 0.8; flies.material.size = 0.18 + dark * 0.16;
    const fp = fgeo.attributes.position; for (let i = 0; i < fp.count; i++) { fp.setY(i, fp.getY(i) + Math.sin(t * 1.3 + i) * 0.003); fp.setX(i, fp.getX(i) + Math.cos(t * 0.8 + i * 1.7) * 0.004); } fp.needsUpdate = true;
  };

  E.addExtras('3', { board: { x: -1.2, z: 19.5 }, shards: [{ x: -30, z: -25, idx: 0 }, { x: 24, z: 22, idx: 1 }, { x: 0, z: -30, idx: 2 }, { x: 13.5, z: -20, idx: 3 }] });
  E.addMomoInt();
  const W3 = {
    id: '3', name: '고요한 호수', half: 50, camTrees, fire: P.campfire, save: { x: P.campfire.x + 2.4, z: P.campfire.z + 2.4 }, spawn: { x: 0, z: 42 },
    extraCollide: (x, z) => isLand(x, z), walkOverride: (x, z) => (boating ? boatOk(x, z) : undefined), baseY: () => { if (boating) return 0.3; const px = E.player.position.x, pz = E.player.position.z; if (onDock(px, pz, 0.1)) return 0.47; if (Math.hypot(px - 4.9, pz + 17.4) < 1.8) return 0.4; return 0; },
    onStep: stepFn, questLines: quests, debug: { fast: false, cheat: false, get fishing() { return fishing; }, get boating() { return boating; } },
  };
  return W3;
}

// ============================================================ 물속 동굴
export async function buildGrotto(E) {
  const { THREE, state, say, toast } = E, S3 = state.s3, root = E.root, rng = E.makeRng(77);
  await E.loadAssets({ crysB: 'crystal-cluster-78f2d7', stal: 'lair-stalagmite-7d4d95', chest: 'treasure-chest-c2ac4f', cladder: 'access-ladder-dcc590' }, { crysB: 1.2, stal: 3.0, chest: 1.0, cladder: 5 });
  const clone = (k) => E.clone(k), place = E.place, blk = E.addBlocker;
  const floor = new THREE.Mesh(new THREE.CircleGeometry(30, 40), new THREE.MeshLambertMaterial({ color: 0x35525a })); floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true; root.add(floor);
  const wall = new THREE.Mesh(new THREE.CylinderGeometry(25, 25, 16, 40, 1, true), new THREE.MeshLambertMaterial({ color: 0x1a3038, side: THREE.BackSide })); wall.position.y = 8; root.add(wall);
  const pool = new THREE.Mesh(new THREE.CircleGeometry(4.5, 24), new THREE.MeshLambertMaterial({ color: 0x3fb3d9, transparent: true, opacity: 0.6 })); pool.rotation.x = -Math.PI / 2; pool.position.set(0, 0.05, 6); root.add(pool);
  [[-20, 3], [-18, -9], [20, 2], [19, -10], [-9, 8], [10, 4], [-12, -18], [13, -17], [-4, -3]].forEach(([x, z]) => { const o = place(clone('stal'), x, z, rng() * 6); o.scale.multiplyScalar(0.8 + rng() * 0.8); blk(x, z, 1.0); });
  place(clone('cladder'), 0, 23.4, 0);
  E.interactables.push({ kind: 'exit', x: 0, z: 21.6, r: 3.2, label: '⛵ 호수로 나가기', act: () => { state.flags.boatReturn = true; E.loadStage('3', { spawn: { x: P.grotto.x - 2, z: P.grotto.z + 0.5 } }); } });
  const pCol = [0xffe9f6, 0xfff2c8, 0xdff7ff], pPos = [[-13, 0], [13, -3], [-2, -13]];
  const lights = pPos.map(([x, z], i) => {
    const o = place(clone('crysB'), x, z, rng() * 6); o.scale.multiplyScalar(1.6); blk(x, z, 0.9);
    const pearl = new THREE.Mesh(new THREE.SphereGeometry(0.34, 16, 14), new THREE.MeshStandardMaterial({ color: pCol[i], emissive: pCol[i], emissiveIntensity: 0.7, roughness: 0.2, metalness: 0.3 })); pearl.position.set(x, 1.0, z); root.add(pearl);
    const L = new THREE.PointLight(0x9fe8ff, 3, 13, 1.5); L.position.set(x, 1.8, z); root.add(L);
    if (S3.pearls[i]) pearl.visible = false;
    E.interactables.push({ kind: 'pearl', x, z, r: 2.4, obj: pearl, label: '🦪 진주 꺼내기', act: () => { S3.pearls[i] = true; pearl.visible = false; E.Sound.sfx.quest(); E.gainXp(25); E.addCodex('pearl'); toast(`🦪 진주를 찾았어요! (${S3.pearls.filter(Boolean).length}/3)`); E.refreshHud(); } });
    return L;
  });
  const chest = place(clone('chest'), 0, -20, 0); blk(0, -20, 0.9);
  E.interactables.push({ kind: 'chest', x: 0, z: -18.6, r: 2.4, label: '📦 보물 상자 열기', act: () => {
    if (S3.pearls.filter(Boolean).length < 3) { toast('🔒 진주 3개의 빛이 있어야 열려요.'); return; } if (S3.chest) { toast('상자는 비어 있어요.'); return; }
    S3.chest = true; state.coins += 100; state.sp++; E.Sound.sfx.clear(); E.gainXp(50); say('보물 상자', ['끼익— 상자 안에는 물에 젖은 오래된 동전과 반짝이는 비늘이 들어 있었다.', '(🪙 +100, ⭐ 성장 포인트 +1)'], E.refreshHud); } });
  const quests = () => [S3.chest ? { t: '🦪 물속 동굴 탐험 완료! 진주를 파랑에게 가져가세요.' } : { t: `🦪 진주 ${S3.pearls.filter(Boolean).length}/3 · 가운데 보물 상자는 진주 3개로 열려요`, main: true }];
  E.addExtras('3', { shards: [{ x: -14, z: -12, idx: 4 }] });
  E.addMomoInt();
  return {
    id: '3c', name: '물속 동굴', half: 23, camTrees: [], fire: null, save: { x: 0, z: 18 }, spawn: { x: 0, z: 19 }, extraCollide: null,
    override: { sky: 0x06141c, fog: 0.045, sun: 0x6ad0e8, si: 0.2, hi: 0.32 },
    onStep: (dt, t) => { lights.forEach((L, i) => { L.intensity = (S3.pearls[i] ? 1.5 : 3.5) + Math.sin(t * 2 + i) * 0.7; }); pool.material.opacity = 0.55 + Math.sin(t) * 0.05; },
    questLines: quests,
  };
}
