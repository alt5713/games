/**
 * Three.js 메쉬 및 복셀 로우폴리 3D 모델 절차적 생성
 */

// 공통 고정 매트리얼
const CommonMaterials = {
  eye: new THREE.MeshBasicMaterial({ color: '#1e272e' }),
  beak: new THREE.MeshLambertMaterial({ color: '#ffa502' }),
  henTuft: new THREE.MeshLambertMaterial({ color: COLORS.henTuft }),
  hen: new THREE.MeshLambertMaterial({ color: COLORS.henBody }),
  henWing: new THREE.MeshLambertMaterial({ color: COLORS.henWing }),
  duckling: new THREE.MeshLambertMaterial({ color: '#feca57' }),
  frog: new THREE.MeshLambertMaterial({ color: '#b8e62e' }), // 풀(#2ed573)과 다른 연두
  frogBelly: new THREE.MeshLambertMaterial({ color: '#c8f7dc' }),
  pig: new THREE.MeshLambertMaterial({ color: '#ff9ff3' }),
  pigSnout: new THREE.MeshLambertMaterial({ color: '#f368e0' }),
  penguinBody: new THREE.MeshLambertMaterial({ color: '#2f3542' }),
  penguinBelly: new THREE.MeshLambertMaterial({ color: '#ffffff' }),
  carPalette: COLORS.cars.map(c => new THREE.MeshLambertMaterial({ color: c })),
  carWindow: new THREE.MeshLambertMaterial({ color: '#2f3542' }),
  carWheel: new THREE.MeshLambertMaterial({ color: '#1e272e' }),
  carLight: new THREE.MeshBasicMaterial({ color: '#f9ca24' }),
  trainBody: new THREE.MeshLambertMaterial({ color: COLORS.train }),
  trainStripe: new THREE.MeshLambertMaterial({ color: COLORS.trainStripe }),
  railTrack: new THREE.MeshLambertMaterial({ color: COLORS.railTrack }),
  lightRed: new THREE.MeshBasicMaterial({ color: '#ff3838' }),
  lightOff: new THREE.MeshLambertMaterial({ color: '#2f3542' }),
  outline: new THREE.MeshBasicMaterial({ color: '#141414', side: THREE.BackSide }),
  ring: new THREE.MeshBasicMaterial({ color: '#ffe066', transparent: true, opacity: 0.9, depthWrite: false }),
  warn: new THREE.MeshBasicMaterial({ color: '#ff3838', transparent: true, opacity: 0.4, depthWrite: false }),
  foam: new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, opacity: 0.55 })
};

// 플레이어 외곽선: 같은 지오메트리를 조금 키워 뒷면만 검게 그림 (inverted hull).
// 플레이어의 자식이 아니라 따로 따라다님 → 충돌 판정(Box3)에 안 들어감
function createOutline(player) {
  const g = new THREE.Group();
  player.updateMatrixWorld(true);
  const inv = new THREE.Matrix4().copy(player.matrixWorld).invert();
  player.traverse(o => {
    if (!o.isMesh) return;
    const m = new THREE.Mesh(o.geometry, CommonMaterials.outline);
    m.applyMatrix4(new THREE.Matrix4().multiplyMatrices(inv, o.matrixWorld));
    m.scale.multiplyScalar(1.22);
    g.add(m);
  });
  return g;
}

// 테마별 매트리얼 캐시
const ThemeMaterialsCache = {};

function getThemeMaterials(themeKey) {
  if (ThemeMaterialsCache[themeKey]) return ThemeMaterialsCache[themeKey];
  const t = THEMES[themeKey] || THEMES.classic;

  const mats = {
    grass: new THREE.MeshLambertMaterial({ color: t.grass }),
    grassDark: new THREE.MeshLambertMaterial({ color: t.grassDark }),
    road: new THREE.MeshLambertMaterial({ color: t.road }),
    roadLine: new THREE.MeshLambertMaterial({ color: t.roadLine }),
    water: new THREE.MeshLambertMaterial({ color: t.water, transparent: true, opacity: 0.88 }),
    railway: new THREE.MeshLambertMaterial({ color: COLORS.railway }),
    sleeper: new THREE.MeshLambertMaterial({ color: t.sleeper }),
    trunk: new THREE.MeshLambertMaterial({ color: t.trunk }),
    leaves: t.leaves.map(c => new THREE.MeshLambertMaterial({ color: c })),
    log: new THREE.MeshLambertMaterial({ color: t.log }),
    logTop: new THREE.MeshLambertMaterial({ color: t.logTop })
  };

  ThemeMaterialsCache[themeKey] = mats;
  return mats;
}

// 캐릭터 = 복셀 상자 목록: [가로, 높이, 깊이, 재질, 위치들, 그림자(1 드리움, 2 드리움+받음)]
// 위치가 여러 개면 지오메트리 하나를 함께 씀. P(x,y,z) = 좌우 대칭 한 쌍
const P = (x, y, z) => [[x, y, z], [-x, y, z]];
const CHAR_SPECS = {
  // 갈색 암탉
  hen: [
    [0.55, 0.6, 0.6, 'hen', [[0, 0.35, 0]], 2],
    [0.12, 0.22, 0.28, 'henTuft', [[0, 0.72, -0.05]], 1],
    [0.18, 0.12, 0.2, 'beak', [[0, 0.42, 0.38]], 1],
    [0.12, 0.12, 0.08, 'henTuft', [[0, 0.28, 0.34]]],
    [0.06, 0.08, 0.06, 'eye', P(0.28, 0.48, 0.22)],
    [0.08, 0.28, 0.36, 'henWing', P(0.3, 0.32, -0.04)],
    [0.08, 0.15, 0.08, 'beak', P(0.14, 0.07, 0)],
    [0.14, 0.16, 0.12, 'henWing', [[0, 0.45, -0.34]]]
  ],
  // 노랑 병아리
  duckling: [
    [0.55, 0.52, 0.55, 'duckling', [[0, 0.32, 0]], 1],
    [0.22, 0.1, 0.18, 'beak', [[0, 0.35, 0.34]]],
    [0.07, 0.07, 0.06, 'eye', P(0.28, 0.42, 0.18)],
    [0.08, 0.22, 0.3, 'duckling', P(0.3, 0.3, -0.04)],
    [0.08, 0.12, 0.08, 'beak', P(0.14, 0.06, 0)]
  ],
  // 개구리: 몸, 배, 왕눈이 받침, 눈, 다리
  frog: [
    [0.6, 0.48, 0.6, 'frog', [[0, 0.28, 0]], 1],
    [0.42, 0.36, 0.06, 'frogBelly', [[0, 0.26, 0.31]]],
    [0.18, 0.18, 0.18, 'frog', P(0.2, 0.55, 0.15)],
    [0.08, 0.08, 0.06, 'eye', P(0.2, 0.56, 0.24)],
    [0.14, 0.16, 0.26, 'frog', P(0.32, 0.12, -0.1)]
  ],
  // 아기돼지: 몸, 코, 콧구멍, 눈, 귀, 다리 4개
  pig: [
    [0.6, 0.55, 0.65, 'pig', [[0, 0.35, 0]], 1],
    [0.24, 0.18, 0.14, 'pigSnout', [[0, 0.32, 0.38]]],
    [0.04, 0.06, 0.04, 'eye', P(0.06, 0.32, 0.45)],
    [0.06, 0.07, 0.06, 'eye', P(0.22, 0.44, 0.28)],
    [0.12, 0.14, 0.1, 'pigSnout', P(0.24, 0.64, 0.1)],
    [0.12, 0.15, 0.12, 'pigSnout', [...P(0.18, 0.07, 0.18), ...P(0.18, 0.07, -0.18)]]
  ],
  // 펭귄: 몸, 흰 배, 부리, 눈, 날개, 주황 발
  penguin: [
    [0.55, 0.65, 0.55, 'penguinBody', [[0, 0.38, 0]], 1],
    [0.38, 0.5, 0.06, 'penguinBelly', [[0, 0.32, 0.28]]],
    [0.16, 0.1, 0.16, 'beak', [[0, 0.48, 0.35]]],
    [0.06, 0.07, 0.06, 'eye', P(0.18, 0.54, 0.26)],
    [0.08, 0.36, 0.26, 'penguinBody', P(0.31, 0.34, 0)],
    [0.16, 0.08, 0.22, 'beak', P(0.15, 0.04, 0.08)]
  ]
};

// 캐릭터 생성 팩토리
function createCharacter(id = 'frog') {
  const g = new THREE.Group();
  for (const [w, h, d, mat, places, shadow] of CHAR_SPECS[id] || CHAR_SPECS.frog) {
    const geo = new THREE.BoxGeometry(w, h, d);
    for (const p of places) {
      const m = new THREE.Mesh(geo, CommonMaterials[mat]);
      m.position.set(...p);
      m.castShadow = shadow > 0;
      m.receiveShadow = shadow > 1;
      g.add(m);
    }
  }
  return g;
}

// 복셀 나무 (테마별 잎사귀/줄기 적용)
function createTree(themeKey = 'classic') {
  const tree = new THREE.Group();
  const tMats = getThemeMaterials(themeKey);
  const heightType = Math.floor(Math.random() * 2);

  const trunkH = 0.5 + Math.random() * 0.3;
  const trunkGeo = new THREE.BoxGeometry(0.3, trunkH, 0.3);
  const trunk = new THREE.Mesh(trunkGeo, tMats.trunk);
  trunk.position.y = trunkH / 2;
  trunk.castShadow = true;
  trunk.receiveShadow = true;
  tree.add(trunk);

  const leafMat = tMats.leaves[Math.floor(Math.random() * tMats.leaves.length)];
  const foliage1 = new THREE.Mesh(new THREE.BoxGeometry(0.85, 0.8, 0.85), leafMat);
  foliage1.position.y = trunkH + 0.4;
  foliage1.castShadow = true;
  foliage1.receiveShadow = true;
  tree.add(foliage1);

  if (heightType === 1) {
    const foliage2 = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.65, 0.6), leafMat);
    foliage2.position.y = trunkH + 0.95;
    foliage2.castShadow = true;
    tree.add(foliage2);
  }

  return tree;
}

// 차량 생성 (승용차 / 트럭)
function createVehicle(isTruck = false, themeKey = null) {
  const vehicle = new THREE.Group();
  const skip = (themeKey && THEMES[themeKey].carSkip) || [];
  const pal = CommonMaterials.carPalette.filter((m, i) => !skip.includes(COLORS.cars[i]));
  const mat = pal[Math.floor(Math.random() * pal.length)];

  const length = isTruck ? (1.8 + Math.random() * 0.4) : (1.1 + Math.random() * 0.2);
  const width = 0.68;
  const height = isTruck ? 0.75 : 0.5;

  const bodyGeo = new THREE.BoxGeometry(length, height, width);
  const body = new THREE.Mesh(bodyGeo, mat);
  body.position.y = height / 2 + 0.12;
  body.castShadow = true;
  body.receiveShadow = true;
  vehicle.add(body);

  if (!isTruck) {
    const cabinGeo = new THREE.BoxGeometry(length * 0.6, 0.38, width * 0.85);
    const cabin = new THREE.Mesh(cabinGeo, CommonMaterials.carWindow);
    cabin.position.set(-0.05, height + 0.19, 0);
    cabin.castShadow = true;
    vehicle.add(cabin);
  } else {
    const cabinGeo = new THREE.BoxGeometry(length * 0.35, 0.45, width * 0.9);
    const cabin = new THREE.Mesh(cabinGeo, CommonMaterials.carWindow);
    cabin.position.set(length * 0.28, height + 0.22, 0);
    cabin.castShadow = true;
    vehicle.add(cabin);

    const cargoGeo = new THREE.BoxGeometry(length * 0.6, 0.45, width * 0.9);
    const cargo = new THREE.Mesh(cargoGeo, mat);
    cargo.position.set(-length * 0.18, height + 0.22, 0);
    cargo.castShadow = true;
    vehicle.add(cargo);
  }

  const wheelGeo = new THREE.BoxGeometry(0.24, 0.22, 0.12);
  const wx = length * 0.3;
  const wz = width * 0.5 + 0.04;
  [
    [wx, wz], [wx, -wz],
    [-wx, wz], [-wx, -wz]
  ].forEach(([x, z]) => {
    const wheel = new THREE.Mesh(wheelGeo, CommonMaterials.carWheel);
    wheel.position.set(x, 0.12, z);
    wheel.castShadow = true;
    vehicle.add(wheel);
  });

  const headlightGeo = new THREE.BoxGeometry(0.04, 0.1, 0.14);
  const hl1 = new THREE.Mesh(headlightGeo, CommonMaterials.carLight);
  hl1.position.set(length * 0.5 + 0.02, 0.3, width * 0.28);
  const hl2 = new THREE.Mesh(headlightGeo, CommonMaterials.carLight);
  hl2.position.set(length * 0.5 + 0.02, 0.3, -width * 0.28);
  vehicle.add(hl1, hl2);

  vehicle.userData = {
    length: length,
    width: width,
    height: height + 0.4
  };

  return vehicle;
}

// 통나무 생성
function createLog(length, themeKey = 'classic') {
  const log = new THREE.Group();
  const tMats = getThemeMaterials(themeKey);

  const mainGeo = new THREE.BoxGeometry(length, 0.35, 0.7);
  const mesh = new THREE.Mesh(mainGeo, tMats.log);
  mesh.position.y = 0.12;
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  log.add(mesh);

  const topGeo = new THREE.BoxGeometry(length * 0.92, 0.02, 0.5);
  const topMesh = new THREE.Mesh(topGeo, tMats.logTop);
  topMesh.position.y = 0.30;
  log.add(topMesh);

  log.userData = {
    length: length,
    width: 0.7
  };

  return log;
}

// 기차 생성
function createTrain() {
  const train = new THREE.Group();
  const length = 14;
  const height = 1.1;
  const width = 0.8;

  const bodyGeo = new THREE.BoxGeometry(length, height, width);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.trainBody);
  body.position.y = height / 2 + 0.15;
  body.castShadow = true;
  body.receiveShadow = true;
  train.add(body);

  const stripeGeo = new THREE.BoxGeometry(length, 0.14, width + 0.04);
  const stripe = new THREE.Mesh(stripeGeo, CommonMaterials.trainStripe);
  stripe.position.y = height * 0.6;
  train.add(stripe);

  const winGeo = new THREE.BoxGeometry(0.4, 0.3, width + 0.05);
  for (let x = -length / 2 + 1; x < length / 2 - 0.5; x += 1.0) {
    const win = new THREE.Mesh(winGeo, CommonMaterials.carWindow);
    win.position.set(x, height * 0.72, 0);
    train.add(win);
  }

  const hlGeo = new THREE.BoxGeometry(0.1, 0.25, 0.25);
  const hl = new THREE.Mesh(hlGeo, CommonMaterials.carLight);
  hl.position.set(length / 2 + 0.05, height * 0.5, 0);
  train.add(hl);

  train.userData = {
    length: length,
    width: width,
    height: height + 0.2
  };

  return train;
}

// 허리케인(토네이도) 깔때기 생성 - 로우폴리 회전 링 스택
function createHurricane() {
  const hurricane = new THREE.Group();
  const funnel = new THREE.Group();
  const colors = ['#57606f', '#747d8c', '#a4b0be', '#ced6e0'];
  const rings = 11;
  for (let i = 0; i < rings; i++) {
    const t = i / (rings - 1);
    const r = 0.35 + t * t * 2.4;
    const mat = new THREE.MeshLambertMaterial({
      color: colors[i % colors.length], transparent: true, opacity: 0.55 + 0.3 * (1 - t), flatShading: true
    });
    const ring = new THREE.Mesh(new THREE.TorusGeometry(r, 0.18 + t * 0.25, 4, 7), mat);
    ring.rotation.x = Math.PI / 2;
    ring.position.set(Math.sin(i * 1.3) * 0.25 * t, 0.3 + i * 0.75, Math.cos(i * 1.3) * 0.25 * t);
    ring.userData.phase = i * 0.7;
    funnel.add(ring);
  }
  // 소용돌이에 휘말린 잔해 큐브
  const debrisMat = new THREE.MeshLambertMaterial({ color: '#8b5a2b' });
  for (let i = 0; i < 14; i++) {
    const d = new THREE.Mesh(new THREE.BoxGeometry(0.18, 0.18, 0.18), debrisMat);
    d.userData = { angle: Math.random() * Math.PI * 2, radius: 0.8 + Math.random() * 1.8, height: 0.4 + Math.random() * 6, debris: true };
    funnel.add(d);
  }
  hurricane.add(funnel);
  hurricane.userData.funnel = funnel;
  return hurricane;
}

// 왕관 스킨 (복셀 상자 4개) — 플레이어 자식이 아니라 따로 따라다님
function createCrown() {
  const crown = new THREE.Group();
  const mat = new THREE.MeshLambertMaterial({ color: '#ffd32a' });
  const base = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.08, 0.34), mat);
  base.position.y = 0.04;
  crown.add(base);
  [[-0.12, -0.12], [0.12, -0.12], [0, 0.12]].forEach(([x, z]) => {
    const tip = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.14, 0.08), mat);
    tip.position.set(x, 0.15, z);
    crown.add(tip);
  });
  return crown;
}
