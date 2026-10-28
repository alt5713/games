/**
 * 메인 게임 엔진 클래스 (캐릭터 선택, 바이옴/테마, 난이도 밸런싱)
 */
class TinyDashGame {
  constructor() {
    this.container = document.getElementById('canvas-container');
    this.scoreDisplay = document.getElementById('score-display');
    this.highscoreDisplay = document.getElementById('highscore-display');
    this.stageDisplay = document.getElementById('stage-display');
    this.stageToast = document.getElementById('stage-toast');
    this.stage = 1;
    this.bonusScore = 0;
    this.startThemeKey = null;
    this.modalOverlay = document.getElementById('modal-overlay');
    this.finalScore = document.getElementById('final-score');
    this.bestScore = document.getElementById('best-score');
    this.deathReason = document.getElementById('death-reason');
    this.deathIcon = document.getElementById('death-icon');
    this.restartBtn = document.getElementById('restart-btn');

    this.themeBadge = document.getElementById('theme-badge');
    this.themeIcon = document.getElementById('theme-icon');
    this.themeName = document.getElementById('theme-name');
    this.charDock = document.getElementById('char-dock');

    this.score = 0;
    this.highScore = parseInt(localStorage.getItem('tinydash_highscore') || '0', 10);
    this.highscoreDisplay.textContent = this.highScore;

    // 현재 선택된 캐릭터 및 스테이지 테마
    this.selectedCharacter = localStorage.getItem('tinydash_character') || 'frog';
    this.currentThemeKey = localStorage.getItem('tinydash_theme') || 'classic';

    this.lanes = new Map();
    this.maxLaneIndex = 0;
    this.minLaneIndex = 0;

    this.isGameOver = false;
    this.isJumping = false;
    this.jumpProgress = 0;
    this.jumpDuration = 0.17;
    this.jumpArcHeight = 0.45;

    this.playerGrid = { x: 0, z: 0 };
    this.playerTargetPos = new THREE.Vector3(0, 0, 0);
    this.playerStartPos = new THREE.Vector3(0, 0, 0);
    this.playerRotationTarget = 0;

    this.currentLog = null;
    this.logOffset = 0;

    // 난이도 완화: 18초 동안 충분히 상황을 보고 뛸 수 있도록 여유 부여
    this.idleTime = 0;
    this.maxIdleTime = 18.0;
    this.hurricane = null;
    this.hurricaneActive = false;
    this.hurricaneCaught = false;
    this.hurricaneTimer = 0;

    this.clock = new THREE.Clock();

    this.initThree();
    this.initPlayer();
    this.initControls();
    this.initCharacterUI();
    this.setTheme(this.currentThemeKey, false);
    this.resetGame(false);

    window.addEventListener('resize', () => this.onResize());
    this.animate = this.animate.bind(this);
    requestAnimationFrame(this.animate);
  }

  initThree() {
    const aspect = window.innerWidth / window.innerHeight;
    const d = 8.5;
    this.camera = new THREE.OrthographicCamera(-d * aspect, d * aspect, d, -d, -100, 200);

    // 아이소메트릭 쿼터뷰: 플레이어 등 뒤-왼쪽-위에서 앞(+Z)을 내려다보도록 설정
    this.camOffsetX = -8;
    this.camOffsetY = 16;
    this.camOffsetZ = -14;

    this.camera.position.set(this.camOffsetX, this.camOffsetY, this.camOffsetZ);
    this.camera.lookAt(0, 0, 0);

    this.scene = new THREE.Scene();
    const t = THEMES[this.currentThemeKey] || THEMES.classic;
    this.scene.background = new THREE.Color(t.skyColor);
    this.scene.fog = new THREE.Fog(t.skyColor, t.fogNear, t.fogFar);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.container.appendChild(this.renderer.domElement);

    const hemiLight = new THREE.HemisphereLight(0xffffff, 0x556b2f, 0.65);
    this.scene.add(hemiLight);

    this.dirLight = new THREE.DirectionalLight(0xffffff, 0.75);
    this.dirLight.position.set(-12, 25, -10);
    this.dirLight.castShadow = true;
    this.dirLight.shadow.mapSize.width = 2048;
    this.dirLight.shadow.mapSize.height = 2048;
    this.dirLight.shadow.camera.near = 1;
    this.dirLight.shadow.camera.far = 80;

    const shadowD = 18;
    this.dirLight.shadow.camera.left = -shadowD;
    this.dirLight.shadow.camera.right = shadowD;
    this.dirLight.shadow.camera.top = shadowD;
    this.dirLight.shadow.camera.bottom = -shadowD;
    this.dirLight.shadow.bias = -0.001;
    this.scene.add(this.dirLight);
    this.scene.add(this.dirLight.target);
  }

  initPlayer() {
    this.player = createCharacter(this.selectedCharacter);
    this.scene.add(this.player);

    const shadowGeo = new THREE.PlaneGeometry(0.65, 0.65);
    const shadowMat = new THREE.MeshBasicMaterial({
      color: 0x000000,
      transparent: true,
      opacity: 0.28,
      depthWrite: false
    });
    this.playerFakeShadow = new THREE.Mesh(shadowGeo, shadowMat);
    this.playerFakeShadow.rotation.x = -Math.PI / 2;
    this.playerFakeShadow.position.y = 0.02;
    this.scene.add(this.playerFakeShadow);
  }

  // 캐릭터 변경
  setCharacter(charId, isAutoRandom = false) {
    if (charId === 'random') {
      this.isRandomSkin = true;
      localStorage.setItem('tinydash_character', 'random');
      this.selectedCharacter = 'random';
      // 실제 캐릭터 메쉬는 랜덤으로 하나 뽑아서 적용
      const randChar = CHARACTERS[Math.floor(Math.random() * CHARACTERS.length)];
      this.applyCharacterMesh(randChar.id);
      this.updateCharDockUI();
      sound.playJump();
      return;
    }

    if (!isAutoRandom) {
      this.isRandomSkin = false;
      this.selectedCharacter = charId;
      localStorage.setItem('tinydash_character', charId);
    }

    this.applyCharacterMesh(charId);
    this.updateCharDockUI();
    sound.playJump();
  }

  applyCharacterMesh(charId) {
    const oldPos = this.player ? this.player.position.clone() : new THREE.Vector3(0, 0, 0);
    const oldRot = this.player ? this.player.rotation.y : 0;
    const oldScale = this.player ? this.player.scale.clone() : new THREE.Vector3(1, 1, 1);

    if (this.player) this.removeObject(this.player);
    this.player = createCharacter(charId);
    this.player.position.copy(oldPos);
    this.player.rotation.y = oldRot;
    this.player.scale.copy(oldScale);
    this.scene.add(this.player);
  }

  initCharacterUI() {
    this.isRandomSkin = (localStorage.getItem('tinydash_character') === 'random');
    if (this.isRandomSkin) {
      const randChar = CHARACTERS[Math.floor(Math.random() * CHARACTERS.length)];
      this.applyCharacterMesh(randChar.id);
    }

    if (!this.charDock) return;
    const buttons = this.charDock.querySelectorAll('.char-btn');
    buttons.forEach(btn => {
      btn.addEventListener('click', (e) => {
        e.stopPropagation();
        const charId = btn.getAttribute('data-char');
        if (charId) this.setCharacter(charId);
      });
    });
    this.updateCharDockUI();

    // 테마 배지 클릭 시 다음 테마로 전환
    if (this.themeBadge) {
      this.themeBadge.addEventListener('click', (e) => {
        e.stopPropagation();
        this.cycleTheme();
      });
    }
  }

  updateCharDockUI() {
    if (!this.charDock) return;
    const buttons = this.charDock.querySelectorAll('.char-btn');
    buttons.forEach(btn => {
      const charAttr = btn.getAttribute('data-char');
      if ((this.isRandomSkin && charAttr === 'random') || (!this.isRandomSkin && charAttr === this.selectedCharacter)) {
        btn.classList.add('active');
      } else {
        btn.classList.remove('active');
      }
    });
  }

  // 테마 설정
  setTheme(themeKey, shouldReset = true, persist = true) {
    this.currentThemeKey = themeKey;
    if (persist) localStorage.setItem('tinydash_theme', themeKey);
    const t = THEMES[themeKey] || THEMES.classic;

    if (this.scene) {
      this.scene.background.set(t.skyColor);
      this.scene.fog.color.set(t.skyColor);
      this.scene.fog.near = t.fogNear;
      this.scene.fog.far = t.fogFar;
    }

    if (this.themeName) {
      this.themeName.textContent = t.name;
    }
    if (this.themeIcon) {
      const icons = { classic: '🏞️', snow: '❄️', desert: '🏜️', cyber: '🌆' };
      this.themeIcon.textContent = icons[themeKey] || '🏞️';
    }

    if (shouldReset) {
      this.resetGame(false);
    }
  }

  // 다음 테마로 순환
  cycleTheme() {
    const idx = THEME_KEYS.indexOf(this.currentThemeKey);
    const nextIdx = (idx + 1) % THEME_KEYS.length;
    this.setTheme(THEME_KEYS[nextIdx], true);
  }

  initControls() {
    window.addEventListener('keydown', (e) => {
      if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', ' '].includes(e.key)) {
        e.preventDefault();
      }

      if (this.isGameOver) {
        if (e.key === ' ' || e.key === 'Enter') {
          this.resetGame(true); // 재시작 시 랜덤 테마 적용
        }
        return;
      }

      // 숫자 1~5로 캐릭터 빠른 변경
      if (['1', '2', '3', '4', '5'].includes(e.key)) {
        const charIdx = parseInt(e.key, 10) - 1;
        if (CHARACTERS[charIdx]) {
          this.setCharacter(CHARACTERS[charIdx].id);
        }
        return;
      }

      // R 키로 즉시 랜덤 스킨/캐릭터 뽑기
      if (e.key === 'r' || e.key === 'R') {
        this.setCharacter('random');
        return;
      }

      // T 키로 테마 변경
      if (e.key === 't' || e.key === 'T') {
        this.cycleTheme();
        return;
      }

      switch (e.key) {
        case 'ArrowUp':
        case 'w':
        case 'W':
          this.move(0, 1);
          break;
        case 'ArrowDown':
        case 's':
        case 'S':
          this.move(0, -1);
          break;
        case 'ArrowLeft':
        case 'a':
        case 'A':
          this.move(-1, 0);
          break;
        case 'ArrowRight':
        case 'd':
        case 'D':
          this.move(1, 0);
          break;
      }
    });

    const bindBtn = (id, dx, dz) => {
      const el = document.getElementById(id);
      if (!el) return;
      const handler = (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (this.isGameOver) {
          this.resetGame(true);
        } else {
          this.move(dx, dz);
        }
      };
      el.addEventListener('touchstart', handler, { passive: false });
      el.addEventListener('mousedown', handler);
    };

    bindBtn('btn-up', 0, 1);
    bindBtn('btn-down', 0, -1);
    bindBtn('btn-left', -1, 0);
    bindBtn('btn-right', 1, 0);

    this.restartBtn.addEventListener('click', () => this.resetGame(true));
    this.modalOverlay.addEventListener('click', (e) => {
      if (e.target === this.modalOverlay) this.resetGame(true);
    });

    let touchStartX = 0;
    let touchStartY = 0;
    window.addEventListener('touchstart', (e) => {
      touchStartX = e.touches[0].clientX;
      touchStartY = e.touches[0].clientY;
    }, { passive: true });

    window.addEventListener('touchend', (e) => {
      if (this.isGameOver) return;
      const dx = e.changedTouches[0].clientX - touchStartX;
      const dy = e.changedTouches[0].clientY - touchStartY;
      const absX = Math.abs(dx);
      const absY = Math.abs(dy);

      if (Math.max(absX, absY) > 30) {
        if (absX > absY) {
          if (dx > 0) this.move(1, 0);
          else this.move(-1, 0);
        } else {
          if (dy < 0) this.move(0, 1);
          else this.move(0, -1);
        }
      }
    }, { passive: true });
  }

  // 레인 인덱스 기준 스테이지(0부터)와 테마
  stageOfLane(index) {
    return Math.max(0, Math.floor((index - 1) / STAGE_LENGTH));
  }
  themeOfStage(stageIdx) {
    const base = THEME_KEYS.indexOf(this.startThemeKey || this.currentThemeKey);
    return THEME_KEYS[(Math.max(0, base) + stageIdx) % THEME_KEYS.length];
  }

  addLane(index) {
    const prevLane = this.lanes.get(index - 1);
    const prevType = prevLane ? prevLane.type : null;
    const isFinish = index > 0 && index % STAGE_LENGTH === 0;
    const stageIdx = this.stageOfLane(index);
    const laneData = createLaneInstance(index, prevType, this.themeOfStage(stageIdx), isFinish);
    // 테마 한 바퀴를 돌 때마다 속도 상승
    const loop = Math.floor(stageIdx / THEME_KEYS.length);
    if (loop > 0) laneData.speed *= 1 + LOOP_SPEED_BOOST * loop;
    if (isFinish) {
      addFinishLine(laneData);
    }
    this.scene.add(laneData.group);
    this.lanes.set(index, laneData);
    return laneData;
  }

  move(dx, dz) {
    if (this.isJumping || this.isGameOver) return;

    sound.init();

    // 화면 좌표계 -> 월드 좌표계 변환
    // (카메라가 앞(+Z)을 향하고 있으므로 화면 오른쪽 = 월드 -X, 화면 왼쪽 = 월드 +X)
    const worldDx = -dx;
    const worldDz = dz;

    const nextX = Math.round(this.playerGrid.x + worldDx);
    const nextZ = Math.round(this.playerGrid.z + worldDz);

    if (nextX < -7 || nextX > 7) return;

    const targetLane = this.lanes.get(nextZ);
    if (targetLane && targetLane.trees && targetLane.trees.includes(nextX)) {
      this.player.position.x += worldDx * 0.15;
      setTimeout(() => {
        if (!this.isGameOver) this.player.position.x = this.playerGrid.x;
      }, 80);
      return;
    }

    if (dz > 0) this.playerRotationTarget = 0; // 화면 위 (전진)
    else if (dz < 0) this.playerRotationTarget = Math.PI; // 화면 아래 (후진)
    else if (dx > 0) this.playerRotationTarget = -Math.PI / 2; // 화면 오른쪽 (우측 시선)
    else if (dx < 0) this.playerRotationTarget = Math.PI / 2; // 화면 왼쪽 (좌측 시선)

    this.player.rotation.y = this.playerRotationTarget;

    this.playerStartPos.copy(this.player.position);
    this.playerTargetPos.set(nextX * GRID_SIZE, 0, nextZ * GRID_SIZE);

    this.playerGrid.x = nextX;
    this.playerGrid.z = nextZ;

    this.isJumping = true;
    this.jumpProgress = 0;
    this.currentLog = null;

    sound.playJump();

    if (this.playerGrid.z > this.score) {
      this.score = this.playerGrid.z;
      if (this.score > 0 && this.score % STAGE_LENGTH === 0) this.clearStage();
      this.scoreDisplay.textContent = this.score + this.bonusScore;
      this.idleTime = 0;
    }
  }

  resetGame(randomizeTheme = false) {
    this.isGameOver = false;
    clearTimeout(this._gameOverTimer);
    this.modalOverlay.style.display = 'none';

    // 재시작 시 테마와 캐릭터를 랜덤으로 다양하게 변경
    if (randomizeTheme) {
      const randKey = THEME_KEYS[Math.floor(Math.random() * THEME_KEYS.length)];
      this.setTheme(randKey, false, false);
    }
    if (this.isRandomSkin) {
      const randChar = CHARACTERS[Math.floor(Math.random() * CHARACTERS.length)];
      this.applyCharacterMesh(randChar.id);
    }

    for (const lane of this.lanes.values()) {
      this.removeObject(lane.group);
    }
    this.lanes.clear();

    if (this.hurricane) {
      this.removeObject(this.hurricane, true);
      this.hurricane = null;
    }
    this.hurricaneActive = false;
    this.hurricaneCaught = false;
    this.hurricaneTimer = 0;

    this.score = 0;
    this.bonusScore = 0;
    this.stage = 1;
    this.startThemeKey = this.currentThemeKey;
    if (this.stageDisplay) this.stageDisplay.textContent = '1';
    if (this.stageToast) this.stageToast.classList.remove('show');
    this.scoreDisplay.textContent = '0';
    this.idleTime = 0;

    this.playerGrid = { x: 0, z: 0 };
    this.player.position.set(0, 0, 0);
    this.player.scale.set(1, 1, 1);
    this.player.rotation.set(0, 0, 0);
    this.playerRotationTarget = 0;
    this.isJumping = false;
    this.currentLog = null;

    this.camera.position.set(this.camOffsetX, this.camOffsetY, this.camOffsetZ);
    this.camera.lookAt(0, 0, 0);

    this.minLaneIndex = -5;
    this.maxLaneIndex = VISIBLE_LANES_AHEAD;

    for (let i = this.minLaneIndex; i <= this.maxLaneIndex; i++) {
      this.addLane(i);
    }
  }

  // 씬에서 제거 + GPU 지오메트리 해제 (매트리얼은 공유 캐시라 기본적으로 유지)
  removeObject(obj, disposeMaterials = false) {
    this.scene.remove(obj);
    obj.traverse(o => {
      if (o.geometry) o.geometry.dispose();
      if (disposeMaterials && o.material) o.material.dispose();
    });
  }

  triggerGameOver(reason, icon = '💥') {
    if (this.isGameOver) return;
    this.isGameOver = true;

    const total = this.score + this.bonusScore;
    if (total > this.highScore) {
      this.highScore = total;
      localStorage.setItem('tinydash_highscore', this.highScore.toString());
      this.highscoreDisplay.textContent = this.highScore;
    }

    this.finalScore.textContent = total;
    this.bestScore.textContent = this.highScore;
    this.deathReason.textContent = reason;
    this.deathIcon.textContent = icon;

    clearTimeout(this._gameOverTimer);
    this._gameOverTimer = setTimeout(() => {
      if (this.isGameOver) this.modalOverlay.style.display = 'flex';
    }, 650);
  }

  clearStage() {
    this.stage = this.score / STAGE_LENGTH + 1;
    this.bonusScore += STAGE_BONUS;
    const nextKey = this.themeOfStage(this.stage - 1);
    this.setTheme(nextKey, false, false);
    this.idleTime = 0;
    if (this.stageDisplay) this.stageDisplay.textContent = this.stage;
    const t = THEMES[nextKey];
    const loop = Math.floor((this.stage - 1) / THEME_KEYS.length);
    if (this.stageToast) {
      this.stageToast.innerHTML = '<div class="st-main">STAGE CLEAR!</div><div class="st-sub">STAGE ' + this.stage + ' · ' + t.name +
        (loop > 0 ? ' · SPEED UP!' : '') + '</div><div class="st-bonus">+' + STAGE_BONUS + ' BONUS</div>';
      this.stageToast.classList.remove('show');
      void this.stageToast.offsetWidth;
      this.stageToast.classList.add('show');
      clearTimeout(this._toastTimer);
      this._toastTimer = setTimeout(() => this.stageToast.classList.remove('show'), 2200);
    }
    if (sound.playStageClear) sound.playStageClear();
  }

  spawnHurricane() {
    if (this.hurricaneActive) return;
    this.hurricaneActive = true;
    this.hurricaneCaught = false;
    this.hurricaneTimer = 0;

    this.hurricane = createHurricane();
    this.hurricane.position.set(this.player.position.x - 9, 0, this.player.position.z - 7);
    this.scene.add(this.hurricane);

    sound.playHurricane();
  }

  update(dt) {
    if (dt > 0.1) dt = 0.1;

    // 1. 레인 동적 생성 및 뒷쪽 제거 (무한 스폰 & 메모리 최적화)
    const targetAhead = this.playerGrid.z + VISIBLE_LANES_AHEAD;
    while (this.maxLaneIndex < targetAhead) {
      this.maxLaneIndex++;
      this.addLane(this.maxLaneIndex);
    }

    const targetBehind = this.playerGrid.z - VISIBLE_LANES_BEHIND;
    for (const [index, lane] of this.lanes) {
      if (index < targetBehind) {
        this.removeObject(lane.group);
        this.lanes.delete(index);
        this.minLaneIndex = index + 1;
      }
    }

    // 2. 플레이어 점프 애니메이션 처리
    if (this.isJumping) {
      this.jumpProgress += dt / this.jumpDuration;

      if (this.jumpProgress >= 1) {
        this.jumpProgress = 1;
        this.isJumping = false;
        this.player.position.copy(this.playerTargetPos);
        this.player.scale.set(1, 1, 1);
      } else {
        this.player.position.x = THREE.MathUtils.lerp(this.playerStartPos.x, this.playerTargetPos.x, this.jumpProgress);
        this.player.position.z = THREE.MathUtils.lerp(this.playerStartPos.z, this.playerTargetPos.z, this.jumpProgress);

        const jumpY = Math.sin(this.jumpProgress * Math.PI) * this.jumpArcHeight;
        this.player.position.y = jumpY;

        const squash = 1 + Math.sin(this.jumpProgress * Math.PI) * 0.25;
        this.player.scale.set(1 / Math.sqrt(squash), squash, 1 / Math.sqrt(squash));
      }
    }

    // 그림자 위치 동기화
    this.playerFakeShadow.position.x = this.player.position.x;
    this.playerFakeShadow.position.z = this.player.position.z;
    const shadowScale = Math.max(0.4, 1 - this.player.position.y * 0.8);
    this.playerFakeShadow.scale.set(shadowScale, shadowScale, 1);

    // 3. 지체 시간 검사 & 허리케인 생성 (넉넉한 18초 타이머)
    if (!this.isGameOver) {
      this.idleTime += dt;
      if (this.idleTime > this.maxIdleTime && !this.hurricaneActive) {
        this.spawnHurricane();
      }
    }

    if (this.hurricaneActive && this.hurricane) {
      this.hurricaneTimer += dt;
      const funnel = this.hurricane.userData.funnel;
      funnel.rotation.y += dt * 9;
      funnel.children.forEach(c => {
        if (c.userData.debris) {
          c.userData.angle += dt * 6;
          c.position.set(Math.cos(c.userData.angle) * c.userData.radius, c.userData.height, Math.sin(c.userData.angle) * c.userData.radius);
          c.rotation.x += dt * 5;
        } else {
          c.position.x = Math.sin(this.hurricaneTimer * 3 + c.userData.phase) * 0.2;
        }
      });

      if (!this.hurricaneCaught) {
        const target = new THREE.Vector3(this.player.position.x, 0, this.player.position.z);
        const dir = target.clone().sub(this.hurricane.position);
        const dist = dir.length();
        if (dist > 0.01) this.hurricane.position.addScaledVector(dir.normalize(), Math.min(dist, dt * 7));
        if (dist < 0.5) {
          this.hurricaneCaught = true;
          this.isJumping = false;
          this.currentLog = null;
          this.triggerGameOver('허리케인에 휩쓸려 날아갔어요!', '🌪️');
        }
      } else {
        // 플레이어가 회전하며 들려 올라간 뒤 멀리 날아감
        this.hurricane.position.x += dt * 2.5;
        this.player.rotation.y += dt * 18;
        this.player.rotation.z += dt * 4;
        this.player.position.y += dt * 6;
        this.player.position.x += dt * (this.player.position.y > 4 ? 9 : 2.5);
        this.player.position.z += dt * (this.player.position.y > 4 ? 4 : 0);
      }
    }

    // 4. 레인 객체들 이동 및 충돌 체크
    for (const [index, lane] of this.lanes) {
      // --- 도로(Road) ---
      if (lane.type === LANE_TYPES.ROAD) {
        lane.obstacles.forEach(vehicle => {
          vehicle.position.x += lane.speed * lane.direction * dt;

          const halfW = LANE_WIDTH / 2;
          if (lane.direction > 0 && vehicle.position.x > halfW + 2) {
            vehicle.position.x = -halfW - 2;
          } else if (lane.direction < 0 && vehicle.position.x < -halfW - 2) {
            vehicle.position.x = halfW + 2;
          }

          if (!this.isGameOver && Math.round(this.playerGrid.z) === index) {
            const pBox = new THREE.Box3().setFromObject(this.player);
            const vBox = new THREE.Box3().setFromObject(vehicle);
            // 충돌 관용도 부여 (-0.12)
            pBox.expandByScalar(-0.12);

            if (pBox.intersectsBox(vBox)) {
              sound.playCrash();
              this.player.scale.set(1.4, 0.12, 1.4);
              this.triggerGameOver('달리는 차에 부딪혔습니다!', '🚗');
            }
          }
        });
      }

      // --- 강(Water) & 통나무 ---
      else if (lane.type === LANE_TYPES.WATER) {
        let playerOnAnyLog = false;

        lane.obstacles.forEach(log => {
          log.position.x += lane.speed * lane.direction * dt;

          const halfW = LANE_WIDTH / 2;
          if (lane.direction > 0 && log.position.x > halfW + 2) {
            log.position.x = -halfW - 2;
          } else if (lane.direction < 0 && log.position.x < -halfW - 2) {
            log.position.x = halfW + 2;
          }

          if (!this.isJumping && !this.isGameOver && Math.round(this.playerGrid.z) === index) {
            // 통나무 탑승 관용도 확대 (+0.25)
            const logHalfLen = (log.userData.length || 2.6) / 2 + 0.25;
            if (Math.abs(this.player.position.x - log.position.x) < logHalfLen) {
              playerOnAnyLog = true;
              this.player.position.x += lane.speed * lane.direction * dt;
              this.playerGrid.x = this.player.position.x;

              if (Math.abs(this.player.position.x) > 8.5) {
                this.triggerGameOver('강물 밖으로 떠내려갔습니다!', '🌊');
              }
            }
          }
        });

        if (!this.isJumping && !this.isGameOver && Math.round(this.playerGrid.z) === index && !playerOnAnyLog) {
          sound.playSplash();
          this.player.position.y = -0.4;
          this.player.scale.set(0.7, 0.4, 0.7);
          this.triggerGameOver('강물에 빠져 익사했습니다!', '🌊');
        }
      }

      // --- 철길(Railway) & 고속 열차 ---
      else if (lane.type === LANE_TYPES.RAILWAY) {
        lane.trainTimer -= dt;

        // 경고 시간 2.2초로 여유 확대
        if (lane.trainTimer <= 2.2 && lane.trainTimer > 0) {
          const blink = Math.floor(lane.trainTimer * 8) % 2 === 0;
          lane.lightMesh.material = blink ? CommonMaterials.lightRed : CommonMaterials.lightOff;

          lane.trainWarningTime -= dt;
          if (lane.trainWarningTime <= 0) {
            sound.playTrainWarning();
            lane.trainWarningTime = 0.32;
          }
        } else if (lane.trainTimer <= 0 && lane.trainState !== 'rushing') {
          lane.trainState = 'rushing';
          lane.lightMesh.material = CommonMaterials.lightRed;
          const train = lane.obstacles[0];
          train.position.x = -LANE_WIDTH * 1.6;
          sound.playTrainHorn();
        }

        if (lane.trainState === 'rushing') {
          const train = lane.obstacles[0];
          const trainSpeed = 34.0;
          train.position.x += trainSpeed * dt;

          if (!this.isGameOver && Math.round(this.playerGrid.z) === index) {
            const pBox = new THREE.Box3().setFromObject(this.player);
            const tBox = new THREE.Box3().setFromObject(train);
            pBox.expandByScalar(-0.1);

            if (pBox.intersectsBox(tBox)) {
              sound.playCrash();
              this.player.scale.set(1.6, 0.08, 1.6);
              this.triggerGameOver('초고속 열차에 치였습니다!', '🚆');
            }
          }

          if (train.position.x > LANE_WIDTH * 1.6) {
            lane.trainState = 'idle';
            lane.trainTimer = 5 + Math.random() * 6;
            lane.lightMesh.material = CommonMaterials.lightOff;
          }
        }
      }
    }

    // 5. 카메라 부드러운 추적 (플레이어 등 뒤에서 대각선 쿼터뷰 유지)
    const targetCamX = this.player.position.x + this.camOffsetX;
    const targetCamZ = this.player.position.z + this.camOffsetZ;
    this.camera.position.x = THREE.MathUtils.lerp(this.camera.position.x, targetCamX, dt * 4.5);
    this.camera.position.z = THREE.MathUtils.lerp(this.camera.position.z, targetCamZ, dt * 4.5);

    // 조명 추적
    this.dirLight.position.x = this.player.position.x - 12;
    this.dirLight.position.z = this.player.position.z - 10;
    this.dirLight.target.position.set(this.player.position.x, 0, this.player.position.z);
  }

  onResize() {
    const aspect = window.innerWidth / window.innerHeight;
    const d = 8.5;
    this.camera.left = -d * aspect;
    this.camera.right = d * aspect;
    this.camera.top = d;
    this.camera.bottom = -d;
    this.camera.updateProjectionMatrix();

    this.renderer.setSize(window.innerWidth, window.innerHeight);
  }

  animate() {
    requestAnimationFrame(this.animate);
    const dt = this.clock.getDelta();
    this.update(dt);
    this.renderer.render(this.scene, this.camera);
  }
}
