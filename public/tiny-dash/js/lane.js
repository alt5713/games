/**
 * 레인(지형 및 장애물) 생성 로직 (테마 지원 및 밸런스 조정)
 */
function createLaneInstance(index, previousType, themeKey = 'classic', forceGrass = false) {
  let type = LANE_TYPES.GRASS;
  if (index <= 1 || forceGrass) {
    type = LANE_TYPES.GRASS;
  } else {
    // 전이 확률은 logic.js TUNING (02-balance-check.md §5)
    type = TinyDashLogic.pickLaneType(previousType || LANE_TYPES.GRASS, Math.random());
  }

  const laneGroup = new THREE.Group();
  laneGroup.position.z = index * GRID_SIZE;

  const tMats = getThemeMaterials(themeKey);

  const laneData = {
    index: index,
    type: type,
    group: laneGroup,
    obstacles: [],
    trees: [],
    speed: 0,
    direction: Math.random() > 0.5 ? 1 : -1,
    trainTimer: 0,
    trainState: 'idle',
    trainWarningTime: 0,
    lightMesh: null
  };

  const groundGeo = new THREE.BoxGeometry(LANE_WIDTH, 1, GRID_SIZE);

  switch (type) {
    case LANE_TYPES.GRASS: {
      const ground = new THREE.Mesh(
        groundGeo,
        (index % 2 === 0) ? tMats.grass : tMats.grassDark
      );
      ground.position.y = -0.5;
      ground.receiveShadow = true;
      laneGroup.add(ground);

      // 풀밭 장애물 나무 배치 (진행 구멍 보장)
      const numTrees = forceGrass ? 0 : (index === 0) ? 3 : (Math.floor(Math.random() * 3) + 2);
      const occupiedX = new Set();
      if (index === 0) occupiedX.add(0);

      for (let i = 0; i < numTrees; i++) {
        const x = Math.floor(Math.random() * 15) - 7;
        if (index === 0 && x === 0) continue;
        if (occupiedX.has(x)) continue;
        occupiedX.add(x);

        const tree = createTree(themeKey);
        tree.position.set(x * GRID_SIZE, 0, 0);
        laneGroup.add(tree);
        laneData.trees.push(x);
      }
      break;
    }

    case LANE_TYPES.ROAD: {
      const ground = new THREE.Mesh(groundGeo, tMats.road);
      ground.position.y = -0.5;
      ground.receiveShadow = true;
      laneGroup.add(ground);

      // 중앙 점선 장식
      const dashCount = 10;
      const dashGeo = new THREE.BoxGeometry(1.2, 0.02, 0.12);
      for (let d = -dashCount / 2; d <= dashCount / 2; d++) {
        const dash = new THREE.Mesh(dashGeo, tMats.roadLine);
        dash.position.set(d * 2.5, 0.01, 0);
        laneGroup.add(dash);
      }

      // 난이도 완화: 예측 가능하고 덜 위협적인 편안한 속도 (1.6 ~ 3.2)
      laneData.speed = 1.6 + Math.random() * 1.6;
      const carCount = Math.floor(Math.random() * 2) + 2;
      const spacing = LANE_WIDTH / carCount;

      for (let c = 0; c < carCount; c++) {
        const isTruck = Math.random() > 0.7;
        const vehicle = createVehicle(isTruck, themeKey);
        const posX = -LANE_WIDTH / 2 + c * spacing + (Math.random() * 2 - 1);
        vehicle.position.set(posX, 0, 0);
        if (laneData.direction < 0) {
          vehicle.rotation.y = Math.PI;
        }
        laneGroup.add(vehicle);
        laneData.obstacles.push(vehicle);
      }
      break;
    }

    case LANE_TYPES.WATER: {
      const ground = new THREE.Mesh(groundGeo, tMats.water);
      ground.position.y = -0.55;
      ground.receiveShadow = true;
      laneGroup.add(ground);

      // 난이도 완화: 넉넉한 통나무 길이와 여유로운 유속
      laneData.speed = 1.2 + Math.random() * 1.4;

      // 강 가장자리 흰 물결선: 물 레인이 한눈에 보이게
      const foamGeo = new THREE.BoxGeometry(LANE_WIDTH, 0.02, 0.06);
      [-0.47, 0.47].forEach(z => {
        const f = new THREE.Mesh(foamGeo, CommonMaterials.foam);
        f.position.set(0, -0.04, z);
        laneGroup.add(f);
      });
      const T = TinyDashLogic.TUNING;
      const logCount = T.LOG_MIN + Math.floor(Math.random() * (T.LOG_MAX - T.LOG_MIN + 1));
      const spacing = LANE_WIDTH / logCount;

      for (let l = 0; l < logCount; l++) {
        const length = 2.6 + Math.random() * 1.8; // 더 넓고 안정적인 발판
        const log = createLog(length, themeKey);
        const posX = -LANE_WIDTH / 2 + l * spacing + (Math.random() * 1.5 - 0.75);
        log.position.set(posX, 0, 0);
        laneGroup.add(log);
        laneData.obstacles.push(log);
      }
      break;
    }

    case LANE_TYPES.RAILWAY: {
      const ground = new THREE.Mesh(groundGeo, tMats.railway);
      ground.position.y = -0.5;
      ground.receiveShadow = true;
      laneGroup.add(ground);

      const sleeperGeo = new THREE.BoxGeometry(0.3, 0.04, 0.85);
      for (let s = -LANE_WIDTH / 2; s <= LANE_WIDTH / 2; s += 0.8) {
        const sleeper = new THREE.Mesh(sleeperGeo, tMats.sleeper);
        sleeper.position.set(s, 0.02, 0);
        laneGroup.add(sleeper);
      }

      const railGeo = new THREE.BoxGeometry(LANE_WIDTH, 0.08, 0.08);
      const rail1 = new THREE.Mesh(railGeo, CommonMaterials.railTrack);
      rail1.position.set(0, 0.06, -0.25);
      rail1.castShadow = true;
      const rail2 = new THREE.Mesh(railGeo, CommonMaterials.railTrack);
      rail2.position.set(0, 0.06, 0.25);
      rail2.castShadow = true;
      laneGroup.add(rail1, rail2);

      const poleGeo = new THREE.BoxGeometry(0.12, 1.4, 0.12);
      const pole = new THREE.Mesh(poleGeo, tMats.sleeper);
      pole.position.set(6, 0.7, 0.45);
      pole.castShadow = true;
      laneGroup.add(pole);

      const lightGeo = new THREE.BoxGeometry(0.25, 0.25, 0.25);
      const light = new THREE.Mesh(lightGeo, CommonMaterials.lightOff);
      light.position.set(6, 1.4, 0.45);
      laneGroup.add(light);
      laneData.lightMesh = light;

      const train = createTrain();
      train.position.set(LANE_WIDTH * 1.5, 0, 0);
      laneGroup.add(train);
      laneData.obstacles.push(train);

      // 난이도 완화: 기차가 너무 자주 오지 않고 여유롭게
      laneData.trainTimer = 4.5 + Math.random() * 6.5;

      // 기차 경고: 레인 전체가 빨갛게 깜빡이는 바닥 띠 (평소엔 투명)
      const warn = new THREE.Mesh(new THREE.PlaneGeometry(LANE_WIDTH, 0.96), CommonMaterials.warn);
      warn.rotation.x = -Math.PI / 2;
      warn.position.y = 0.09;
      warn.visible = false;
      laneGroup.add(warn);
      laneData.warnMesh = warn;
      break;
    }
  }

  return laneData;
}

// 결승선(FINISH) 복셀 장식: 체크무늬 스트립 + 양쪽 깃발
const FinishMaterials = {
  white: new THREE.MeshLambertMaterial({ color: '#ffffff' }),
  black: new THREE.MeshLambertMaterial({ color: '#2f3542' }),
  pole: new THREE.MeshLambertMaterial({ color: '#dfe4ea' }),
  flag: new THREE.MeshLambertMaterial({ color: '#ff4757' }),
  flag2: new THREE.MeshLambertMaterial({ color: '#ffd32a' })
};
function addFinishLine(laneData) {
  const g = new THREE.Group();
  const cell = 0.5;
  const cols = Math.floor(LANE_WIDTH / cell);
  const geo = new THREE.BoxGeometry(cell, 0.04, cell);
  for (let c = 0; c < cols; c++) {
    for (let r = 0; r < 2; r++) {
      const m = new THREE.Mesh(geo, (c + r) % 2 === 0 ? FinishMaterials.white : FinishMaterials.black);
      m.position.set(-LANE_WIDTH / 2 + cell / 2 + c * cell, 0.02, -cell / 2 + r * cell);
      g.add(m);
    }
  }
  const poleGeo = new THREE.BoxGeometry(0.1, 1.6, 0.1);
  const flagGeo = new THREE.BoxGeometry(0.6, 0.38, 0.05);
  [-6, -3.5, 3.5, 6].forEach((x, i) => {
    const pole = new THREE.Mesh(poleGeo, FinishMaterials.pole);
    pole.position.set(x, 0.8, 0);
    pole.castShadow = true;
    const flag = new THREE.Mesh(flagGeo, i % 2 ? FinishMaterials.flag2 : FinishMaterials.flag);
    flag.position.set(x + 0.33, 1.4, 0);
    g.add(pole, flag);
  });
  laneData.group.add(g);
  laneData.isFinish = true;
}
