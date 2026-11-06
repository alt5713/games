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

// 1. 기본 닭
function createHen() {
  const hen = new THREE.Group();

  const bodyGeo = new THREE.BoxGeometry(0.55, 0.6, 0.6);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.hen);
  body.position.y = 0.35;
  body.castShadow = true;
  body.receiveShadow = true;
  hen.add(body);

  const combGeo = new THREE.BoxGeometry(0.12, 0.22, 0.28);
  const comb = new THREE.Mesh(combGeo, CommonMaterials.henTuft);
  comb.position.set(0, 0.72, -0.05);
  comb.castShadow = true;
  hen.add(comb);

  const beakGeo = new THREE.BoxGeometry(0.18, 0.12, 0.2);
  const beak = new THREE.Mesh(beakGeo, CommonMaterials.beak);
  beak.position.set(0, 0.42, 0.38);
  beak.castShadow = true;
  hen.add(beak);

  const wattleGeo = new THREE.BoxGeometry(0.12, 0.12, 0.08);
  const wattle = new THREE.Mesh(wattleGeo, CommonMaterials.henTuft);
  wattle.position.set(0, 0.28, 0.34);
  hen.add(wattle);

  const eyeGeo = new THREE.BoxGeometry(0.06, 0.08, 0.06);
  const leftEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  leftEye.position.set(0.28, 0.48, 0.22);
  const rightEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  rightEye.position.set(-0.28, 0.48, 0.22);
  hen.add(leftEye, rightEye);

  const wingGeo = new THREE.BoxGeometry(0.08, 0.28, 0.36);
  const leftWing = new THREE.Mesh(wingGeo, CommonMaterials.henWing);
  leftWing.position.set(0.3, 0.32, -0.04);
  const rightWing = new THREE.Mesh(wingGeo, CommonMaterials.henWing);
  rightWing.position.set(-0.3, 0.32, -0.04);
  hen.add(leftWing, rightWing);

  const legGeo = new THREE.BoxGeometry(0.08, 0.15, 0.08);
  const leftLeg = new THREE.Mesh(legGeo, CommonMaterials.beak);
  leftLeg.position.set(0.14, 0.07, 0);
  const rightLeg = new THREE.Mesh(legGeo, CommonMaterials.beak);
  rightLeg.position.set(-0.14, 0.07, 0);
  hen.add(leftLeg, rightLeg);

  const tailGeo = new THREE.BoxGeometry(0.14, 0.16, 0.12);
  const tail = new THREE.Mesh(tailGeo, CommonMaterials.henWing);
  tail.position.set(0, 0.45, -0.34);
  hen.add(tail);

  return hen;
}

// 2. 노란 병아리
function createDuckling() {
  const chick = new THREE.Group();

  const bodyGeo = new THREE.BoxGeometry(0.55, 0.52, 0.55);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.duckling);
  body.position.y = 0.32;
  body.castShadow = true;
  chick.add(body);

  const beakGeo = new THREE.BoxGeometry(0.22, 0.1, 0.18);
  const beak = new THREE.Mesh(beakGeo, CommonMaterials.beak);
  beak.position.set(0, 0.35, 0.34);
  chick.add(beak);

  const eyeGeo = new THREE.BoxGeometry(0.07, 0.07, 0.06);
  const leftEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  leftEye.position.set(0.28, 0.42, 0.18);
  const rightEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  rightEye.position.set(-0.28, 0.42, 0.18);
  chick.add(leftEye, rightEye);

  const wingGeo = new THREE.BoxGeometry(0.08, 0.22, 0.3);
  const leftWing = new THREE.Mesh(wingGeo, CommonMaterials.duckling);
  leftWing.position.set(0.3, 0.3, -0.04);
  const rightWing = new THREE.Mesh(wingGeo, CommonMaterials.duckling);
  rightWing.position.set(-0.3, 0.3, -0.04);
  chick.add(leftWing, rightWing);

  const legGeo = new THREE.BoxGeometry(0.08, 0.12, 0.08);
  const leftLeg = new THREE.Mesh(legGeo, CommonMaterials.beak);
  leftLeg.position.set(0.14, 0.06, 0);
  const rightLeg = new THREE.Mesh(legGeo, CommonMaterials.beak);
  rightLeg.position.set(-0.14, 0.06, 0);
  chick.add(leftLeg, rightLeg);

  return chick;
}

// 3. 초록 개구리
function createFrog() {
  const frog = new THREE.Group();

  const bodyGeo = new THREE.BoxGeometry(0.6, 0.48, 0.6);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.frog);
  body.position.y = 0.28;
  body.castShadow = true;
  frog.add(body);

  // 배 뱃살
  const bellyGeo = new THREE.BoxGeometry(0.42, 0.36, 0.06);
  const belly = new THREE.Mesh(bellyGeo, CommonMaterials.frogBelly);
  belly.position.set(0, 0.26, 0.31);
  frog.add(belly);

  // 튀어나온 개구리 왕눈이
  const eyeHolderGeo = new THREE.BoxGeometry(0.18, 0.18, 0.18);
  const leftEyeH = new THREE.Mesh(eyeHolderGeo, CommonMaterials.frog);
  leftEyeH.position.set(0.2, 0.55, 0.15);
  const rightEyeH = new THREE.Mesh(eyeHolderGeo, CommonMaterials.frog);
  rightEyeH.position.set(-0.2, 0.55, 0.15);
  frog.add(leftEyeH, rightEyeH);

  const eyeGeo = new THREE.BoxGeometry(0.08, 0.08, 0.06);
  const leftEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  leftEye.position.set(0.2, 0.56, 0.24);
  const rightEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  rightEye.position.set(-0.2, 0.56, 0.24);
  frog.add(leftEye, rightEye);

  // 개구리 다리
  const legGeo = new THREE.BoxGeometry(0.14, 0.16, 0.26);
  const leftLeg = new THREE.Mesh(legGeo, CommonMaterials.frog);
  leftLeg.position.set(0.32, 0.12, -0.1);
  const rightLeg = new THREE.Mesh(legGeo, CommonMaterials.frog);
  rightLeg.position.set(-0.32, 0.12, -0.1);
  frog.add(leftLeg, rightLeg);

  return frog;
}

// 4. 귀여운 아기돼지
function createPig() {
  const pig = new THREE.Group();

  const bodyGeo = new THREE.BoxGeometry(0.6, 0.55, 0.65);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.pig);
  body.position.y = 0.35;
  body.castShadow = true;
  pig.add(body);

  // 꿀꿀이 코
  const snoutGeo = new THREE.BoxGeometry(0.24, 0.18, 0.14);
  const snout = new THREE.Mesh(snoutGeo, CommonMaterials.pigSnout);
  snout.position.set(0, 0.32, 0.38);
  pig.add(snout);

  // 콧구멍 2개
  const nostrilGeo = new THREE.BoxGeometry(0.04, 0.06, 0.04);
  const leftN = new THREE.Mesh(nostrilGeo, CommonMaterials.eye);
  leftN.position.set(0.06, 0.32, 0.45);
  const rightN = new THREE.Mesh(nostrilGeo, CommonMaterials.eye);
  rightN.position.set(-0.06, 0.32, 0.45);
  pig.add(leftN, rightN);

  // 눈
  const eyeGeo = new THREE.BoxGeometry(0.06, 0.07, 0.06);
  const leftEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  leftEye.position.set(0.22, 0.44, 0.28);
  const rightEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  rightEye.position.set(-0.22, 0.44, 0.28);
  pig.add(leftEye, rightEye);

  // 쫑긋 귀
  const earGeo = new THREE.BoxGeometry(0.12, 0.14, 0.1);
  const leftEar = new THREE.Mesh(earGeo, CommonMaterials.pigSnout);
  leftEar.position.set(0.24, 0.64, 0.1);
  const rightEar = new THREE.Mesh(earGeo, CommonMaterials.pigSnout);
  rightEar.position.set(-0.24, 0.64, 0.1);
  pig.add(leftEar, rightEar);

  // 다리 4개
  const legGeo = new THREE.BoxGeometry(0.12, 0.15, 0.12);
  [
    [0.18, 0.18], [-0.18, 0.18],
    [0.18, -0.18], [-0.18, -0.18]
  ].forEach(([x, z]) => {
    const leg = new THREE.Mesh(legGeo, CommonMaterials.pigSnout);
    leg.position.set(x, 0.07, z);
    pig.add(leg);
  });

  return pig;
}

// 5. 펭귄
function createPenguin() {
  const penguin = new THREE.Group();

  const bodyGeo = new THREE.BoxGeometry(0.55, 0.65, 0.55);
  const body = new THREE.Mesh(bodyGeo, CommonMaterials.penguinBody);
  body.position.y = 0.38;
  body.castShadow = true;
  penguin.add(body);

  // 흰 배
  const bellyGeo = new THREE.BoxGeometry(0.38, 0.5, 0.06);
  const belly = new THREE.Mesh(bellyGeo, CommonMaterials.penguinBelly);
  belly.position.set(0, 0.32, 0.28);
  penguin.add(belly);

  // 부리
  const beakGeo = new THREE.BoxGeometry(0.16, 0.1, 0.16);
  const beak = new THREE.Mesh(beakGeo, CommonMaterials.beak);
  beak.position.set(0, 0.48, 0.35);
  penguin.add(beak);

  // 눈
  const eyeGeo = new THREE.BoxGeometry(0.06, 0.07, 0.06);
  const leftEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  leftEye.position.set(0.18, 0.54, 0.26);
  const rightEye = new THREE.Mesh(eyeGeo, CommonMaterials.eye);
  rightEye.position.set(-0.18, 0.54, 0.26);
  penguin.add(leftEye, rightEye);

  // 날개
  const wingGeo = new THREE.BoxGeometry(0.08, 0.36, 0.26);
  const leftWing = new THREE.Mesh(wingGeo, CommonMaterials.penguinBody);
  leftWing.position.set(0.31, 0.34, 0);
  const rightWing = new THREE.Mesh(wingGeo, CommonMaterials.penguinBody);
  rightWing.position.set(-0.31, 0.34, 0);
  penguin.add(leftWing, rightWing);

  // 주황 발
  const footGeo = new THREE.BoxGeometry(0.16, 0.08, 0.22);
  const leftFoot = new THREE.Mesh(footGeo, CommonMaterials.beak);
  leftFoot.position.set(0.15, 0.04, 0.08);
  const rightFoot = new THREE.Mesh(footGeo, CommonMaterials.beak);
  rightFoot.position.set(-0.15, 0.04, 0.08);
  penguin.add(leftFoot, rightFoot);

  return penguin;
}

// 캐릭터 생성 팩토리
function createCharacter(id = 'frog') {
  switch (id) {
    case 'duckling': return createDuckling();
    case 'hen': return createHen();
    case 'pig': return createPig();
    case 'penguin': return createPenguin();
    case 'frog':
    default: return createFrog();
  }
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
function createVehicle(isTruck = false) {
  const vehicle = new THREE.Group();
  const mat = CommonMaterials.carPalette[Math.floor(Math.random() * CommonMaterials.carPalette.length)];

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
