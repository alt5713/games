// 화면 밖으로 나간 차/통나무를 반대편으로 되돌림
function wrapX(obj, dir) {
  const h = LANE_WIDTH / 2 + 2;
  if (dir > 0 && obj.position.x > h) obj.position.x = -h;
  else if (dir < 0 && obj.position.x < -h) obj.position.x = h;
}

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

    // 저장소 접근은 던질 수 있음 (사생활 보호 모드) → logic.js의 try/catch 함수만 사용
    this.storage = null;
    try { this.storage = window.localStorage; } catch (e) { this.storage = null; }
    this.save = TinyDashLogic.loadSave(this.storage);

    this.score = 0;
    this.highScore = this.save.best;
    this.highscoreDisplay.textContent = this.highScore;

    // 현재 선택된 캐릭터 및 스테이지 테마
    this.selectedCharacter = TinyDashLogic.safeGet(this.storage, 'tinydash_character', 'frog');
    this.currentThemeKey = TinyDashLogic.safeGet(this.storage, 'tinydash_theme', 'classic');
    if (!THEMES[this.currentThemeKey]) this.currentThemeKey = 'classic';
    const savedSkin = TinyDashLogic.safeGet(this.storage, 'tinydash_skin', 'none');
    this.skinId = TinyDashLogic.unlockedIds(this.save).includes(savedSkin) ? savedSkin : 'none';
    sound.isMuted = TinyDashLogic.safeGet(this.storage, 'tinydash_muted', '0') === '1';

    this.shake = 0;
    this.shakeOffset = { x: 0, z: 0 };
    this.camBase = { x: 0, z: 0 };
    this.reducedMotion = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
    this.particles = [];
    this.continuesUsed = 0;
    this.extraEl = document.getElementById('run-extra');
    this.dailyText = document.getElementById('daily-text');
    this.muteBtn = document.getElementById('mute-btn');
    this.skinBtn = document.getElementById('skin-btn');
    this.intro = document.getElementById('intro');
    this.flash = document.getElementById('flash');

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


    this.initThree();
    this.initParticles();
    this.initPlayer();
    this.initControls();
    this.initCharacterUI();
    this.initExtrasUI();
    this.setTheme(this.currentThemeKey, false);
    this.resetGame(false);
    this.ads = (typeof createAdSlots === 'function') ? createAdSlots(document, TD_CONFIG, this) : null;

    window.addEventListener('resize', () => this.onResize());
    // 고정 스텝 1/60초, 렌더는 rAF마다
    this.STEP = 1 / 60;
    this.accumulator = 0;
    this.lastTime = performance.now();
    document.addEventListener('visibilitychange', () => { this.lastTime = performance.now(); this.accumulator = 0; });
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
    this.player = null;
    this.applyCharacterMesh(this.selectedCharacter === 'random' ? 'frog' : this.selectedCharacter);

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

    // 내 캐릭터 표시: 발밑 노란 고리 (지형·나무와 구분)
    this.playerRing = new THREE.Mesh(new THREE.RingGeometry(0.42, 0.58, 24), CommonMaterials.ring);
    this.playerRing.rotation.x = -Math.PI / 2;
    this.playerRing.position.y = 0.03;
    // 어두운 테두리: 밝은 지형(사막·설원)에서도 고리가 보이게
    this.playerRing.add(new THREE.Mesh(new THREE.RingGeometry(0.58, 0.64, 24), CommonMaterials.lightOff));
    this.scene.add(this.playerRing);
  }

  // 캐릭터 변경
  setCharacter(charId, isAutoRandom = false) {
    if (charId === 'random') {
      this.isRandomSkin = true;
      TinyDashLogic.safeSet(this.storage, 'tinydash_character', 'random');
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
      TinyDashLogic.safeSet(this.storage, 'tinydash_character', charId);
    }

    this.applyCharacterMesh(charId);
    this.updateCharDockUI();
    sound.playJump();
  }

  applyCharacterMesh(charId) {
    const oldPos = this.player ? this.player.position.clone() : new THREE.Vector3(0, 0, 0);
    const oldRot = this.player ? this.player.rotation.y : 0;
    const oldScale = this.player ? this.player.scale.clone() : new THREE.Vector3(1, 1, 1);

    if (this.player) {
      this.removeObject(this.player);
      (this.player.userData.skinMats || []).forEach(m => m.dispose());
    }
    this.player = createCharacter(charId);
    this.player.userData.charId = charId;
    this.player.position.copy(oldPos);
    this.player.rotation.y = oldRot;
    this.player.scale.copy(oldScale);
    this.applySkin();
    this.scene.add(this.player);
    // 외곽선은 지오메트리를 공유하므로 scene.remove만 (dispose 금지)
    if (this.outline) this.scene.remove(this.outline);
    this.outline = createOutline(this.player);
    this.scene.add(this.outline);
  }

  // 스킨: 재질 복제 후 색만 변경 (히트박스 불변)
  applySkin() {
    const tints = { gold: { color: '#ffc312', amt: 0.55 }, night: { color: '#273c75', amt: 0.6 } };
    const tint = tints[this.skinId];
    const mats = [];
    if (tint) {
      const c = new THREE.Color(tint.color);
      this.player.traverse(o => {
        if (!o.isMesh || o.material === CommonMaterials.eye) return;
        const m = o.material.clone();
        m.color.lerp(c, tint.amt);
        mats.push(m);
        o.material = m;
      });
    }
    this.player.userData.skinMats = mats;
    // 왕관은 자식이 아님 (히트박스 제외)
    if (this.crown) { this.removeObject(this.crown, true); this.crown = null; }
    if (this.skinId === 'crown') {
      const box = new THREE.Box3().setFromObject(this.player);
      this.crownHeight = (box.max.y - this.player.position.y) / (this.player.scale.y || 1);
      this.crown = createCrown();
      this.scene.add(this.crown);
    }
  }

  setSkin(id) {
    this.skinId = id;
    TinyDashLogic.safeSet(this.storage, 'tinydash_skin', id);
    this.applyCharacterMesh(this.player.userData.charId || this.selectedCharacter);
    if (this.skinBtn) this.skinBtn.title = tr('스킨: ') + tr(TinyDashLogic.skinInfo(id).name);
  }

  cycleSkin() {
    const ids = TinyDashLogic.unlockedIds(this.save);
    const next = ids[(ids.indexOf(this.skinId) + 1) % ids.length];
    this.setSkin(next);
    const info = TinyDashLogic.skinInfo(next);
    const nxt = TinyDashLogic.nextSkinProgress(this.save);
    this.showToast('🎨 ' + tr(info.name) + (nxt ? '<div class="st-sub">' + tr('다음 스킨: ') + tr(nxt.name) + ' (' + tr(nxt.hint) + ' · ' + nxt.have + '/' + nxt.need + ')</div>' : ''));
    sound.playJump();
  }

  initCharacterUI() {
    this.isRandomSkin = (this.selectedCharacter === 'random');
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
    if (persist) TinyDashLogic.safeSet(this.storage, 'tinydash_theme', themeKey);
    const t = THEMES[themeKey] || THEMES.classic;

    if (this.scene) {
      this.scene.background.set(t.skyColor);
      this.scene.fog.color.set(t.skyColor);
      this.scene.fog.near = t.fogNear;
      this.scene.fog.far = t.fogFar;
    }
    // 발밑 고리 색: 테마가 따로 정하면 그 색 (지금은 사막만)
    CommonMaterials.ring.color.set(t.ring || '#ffe066');

    if (this.themeName) {
      this.themeName.textContent = tr(t.name);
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
    // B3: 진행 중인 판은 지우지 않음
    if (!this.isGameOver && this.score + this.bonusScore > 0) {
      this.showToast(tr('테마는 판을 시작하기 전에 바꿀 수 있어요'));
      return;
    }
    const idx = THEME_KEYS.indexOf(this.currentThemeKey);
    const nextIdx = (idx + 1) % THEME_KEYS.length;
    this.setTheme(THEME_KEYS[nextIdx], true);
  }

  initControls() {
    window.addEventListener('keydown', (e) => {
      if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', ' '].includes(e.key)) {
        e.preventDefault();
      }

      // 단발 키: 자동 반복·Ctrl/Cmd 조합 무시
      const single = !e.key.startsWith('Arrow');
      if (single && (e.repeat || e.ctrlKey || e.metaKey || e.altKey)) return;

      if (e.key === 'm' || e.key === 'M') {
        this.toggleMute();
        return;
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
          // 결과 화면을 볼 시간: 모달 표시 400ms 후부터 재시작
          if (this.modalShownAt && performance.now() - this.modalShownAt > 400) this.resetGame(true);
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

    // 터치: 첫 손가락만, capture 단계에서 기록 (D-pad의 stopPropagation과 무관)
    let t0 = null;
    window.addEventListener('touchstart', (e) => {
      if (t0) return;
      const t = e.changedTouches[0];
      t0 = { id: t.identifier, x: t.clientX, y: t.clientY, time: performance.now(), onUi: e.target !== this.renderer.domElement };
    }, { capture: true, passive: true });
    window.addEventListener('touchcancel', () => { t0 = null; }, { passive: true });

    window.addEventListener('touchend', (e) => {
      const t = t0 && Array.from(e.changedTouches).find(c => c.identifier === t0.id);
      if (!t) return;
      if (this.isGameOver) { t0 = null; return; }
      const g = TinyDashLogic.classifyGesture(t.clientX - t0.x, t.clientY - t0.y, performance.now() - t0.time, t0.onUi);
      t0 = null;
      if (g === 'tap' || g === 'up') this.move(0, 1);
      else if (g === 'down') this.move(0, -1);
      else if (g === 'left') this.move(-1, 0);
      else if (g === 'right') this.move(1, 0);
    }, { passive: true });
  }

  initExtrasUI() {
    // 클릭 후 포커스 해제 (Enter/Space 중복 방지)
    document.querySelectorAll('button').forEach(b => b.addEventListener('click', () => b.blur()));
    if (this.muteBtn) {
      this.muteBtn.addEventListener('click', (e) => { e.stopPropagation(); this.toggleMute(); });
      this.muteBtn.textContent = sound.isMuted ? '🔇' : '🔊';
    }
    if (this.skinBtn) {
      this.skinBtn.addEventListener('click', (e) => { e.stopPropagation(); this.cycleSkin(); });
      this.skinBtn.title = tr('스킨: ') + tr(TinyDashLogic.skinInfo(this.skinId).name);
    }
    this.updateDailyUI();
  }

  toggleMute() {
    sound.isMuted = !sound.isMuted;
    TinyDashLogic.safeSet(this.storage, 'tinydash_muted', sound.isMuted ? '1' : '0');
    if (this.muteBtn) this.muteBtn.textContent = sound.isMuted ? '🔇' : '🔊';
  }

  // 오늘의 목표 HUD (진행 중인 판 포함)
  updateDailyUI() {
    if (!this.dailyText) return;
    const today = TinyDashLogic.localDateString(new Date());
    const daily = (this.save.daily && this.save.daily.date === today) ? Object.assign({}, this.save.daily) : TinyDashLogic.freshDaily(today);
    if (!daily.done && !this.isGameOver) {
      daily.bestRun = Math.max(daily.bestRun, this.score);
      daily.lanes += this.score;
    }
    const p = TinyDashLogic.goalProgress(daily);
    this.dailyText.textContent = daily.done ? tr(p.goal.label) + ' ✅' : tr(p.goal.label) + ' · ' + p.value + '/' + p.goal.target;
  }

  // 숫자 배지 '톡' 튀는 효과
  pop(el) {
    if (!el) return;
    el.classList.remove('pop');
    void el.offsetWidth;
    el.classList.add('pop');
  }

  showToast(html, raw = false) {
    if (!this.stageToast) return;
    this.stageToast.innerHTML = raw ? html : '<div class="st-sub">' + html + '</div>';
    this.stageToast.classList.remove('show');
    void this.stageToast.offsetWidth;
    this.stageToast.classList.add('show');
    clearTimeout(this._toastTimer);
    this._toastTimer = setTimeout(() => this.stageToast.classList.remove('show'), 2200);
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
    if (loop > 0) laneData.speed *= TinyDashLogic.speedMultiplier(loop);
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

    const targetLane = this.lanes.get(nextZ);
    const hasTree = !!(targetLane && targetLane.trees && targetLane.trees.includes(nextX));
    // B2: 너무 뒤로/레인 없는 곳으로 못 감
    if (!hasTree && !TinyDashLogic.canMoveTo(nextX, nextZ, this.score, !!targetLane, false)) return;
    if (hasTree) {
      sound.playBump();
      this.addShake(0.04);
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

    sound.playJump(dz > 0 ? 1 : 0.85);
    if (this.intro) this.intro.classList.add('hide');

    if (this.playerGrid.z > this.score) {
      this.score = this.playerGrid.z;
      if (this.score > 0 && this.score % STAGE_LENGTH === 0) this.clearStage();
      this.scoreDisplay.textContent = this.score + this.bonusScore;
      this.pop(this.scoreDisplay.parentNode);
      this.idleTime = 0;
      this.updateDailyUI();
      // 판 도중 신기록: 한 번만 알림
      if (!this.bestAnnounced && this.highScore > 0 && this.score + this.bonusScore > this.highScore) {
        this.bestAnnounced = true;
        this.showToast(tr('🏆 신기록!'));
        this.pop(this.highscoreDisplay.parentNode);
        sound.playChime('best');
      }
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
    this.continuesUsed = 0;
    this.bestAnnounced = false;
    this.freeze = 0;
    this.landT = 0;
    if (this.intro) this.intro.classList.remove('hide');
    this.shake = 0;
    this.particles.forEach(p => { p.mesh.visible = false; p.dead = true; });
    if (this.extraEl) this.extraEl.innerHTML = '';
    if (this.ads) this.ads.hide();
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
    this.camBase = { x: this.camOffsetX, z: this.camOffsetZ };
    this.shakeOffset = { x: 0, z: 0 };

    this.minLaneIndex = -5;
    this.maxLaneIndex = VISIBLE_LANES_AHEAD;

    for (let i = this.minLaneIndex; i <= this.maxLaneIndex; i++) {
      this.addLane(i);
    }
    this.updateDailyUI();
  }

  // 씬에서 제거 + 지오메트리 해제 (공유 재질은 유지)
  removeObject(obj, disposeMaterials = false) {
    this.scene.remove(obj);
    obj.traverse(o => {
      if (o.geometry) o.geometry.dispose();
      if (disposeMaterials && o.material) o.material.dispose();
    });
  }

  triggerGameOver(reason, icon = '💥', kind = 'car') {
    if (this.isGameOver) return;
    this.isGameOver = true;

    // 타이머 먼저 (저장 실패해도 화면이 멈추지 않게)
    clearTimeout(this._gameOverTimer);
    this.modalShownAt = 0;
    this._gameOverTimer = setTimeout(() => {
      if (this.isGameOver) {
        this.modalOverlay.style.display = 'flex';
        this.modalShownAt = performance.now();
        if (this.ads) this.ads.onGameOver(this.continuesUsed);
      }
    }, 650);

    const total = this.score + this.bonusScore;
    const today = TinyDashLogic.localDateString(new Date());
    let res = { events: { newBest: false, goalDone: false, unlocked: [] } };
    try {
      res = TinyDashLogic.applyRun(this.save, { lanes: this.score, total }, today);
      this.save = res.save;
      TinyDashLogic.writeSave(this.storage, this.save);
    } catch (e) { /* 저장 실패해도 게임은 계속 */ }
    this.highScore = this.save.best;
    this.highscoreDisplay.textContent = this.highScore;
    this.updateDailyUI();

    // 손맛: 멈칫(히트스톱) + 붉은 번쩍임 + 흔들림 + 파티클
    this.freeze = 0.12;
    this.flash.classList.remove('on');
    void this.flash.offsetWidth;
    this.flash.classList.add('on');
    this.addShake(0.28);
    const colors = { car: 'orange', train: 'orange', water: 'blue', wind: 'grey' };
    this.burst(this.player.position, colors[kind] || 'orange', 18);

    // 모달 추가 정보
    const lines = [];
    if (res.events.newBest && total > 0) lines.push('<div class="rx-best">' + tr('🏆 신기록!') + '</div>');
    const gp = TinyDashLogic.goalProgress(this.save.daily || TinyDashLogic.freshDaily(today));
    lines.push('<div>🎯 ' + (this.save.daily && this.save.daily.done ? tr('오늘의 목표 달성!') : tr('오늘의 목표: ') + tr(gp.goal.label) + ' (' + gp.value + '/' + gp.goal.target + ')') + '</div>');
    res.events.unlocked.forEach(id => lines.push('<div class="rx-unlock">' + tr('🎨 새 스킨 해금: ') + tr(TinyDashLogic.skinInfo(id).name) + '</div>'));
    const nxt = TinyDashLogic.nextSkinProgress(this.save);
    if (nxt) lines.push('<div class="rx-next">' + tr('다음 스킨 ') + tr(nxt.name) + ': ' + tr(nxt.hint) + ' (' + nxt.have + '/' + nxt.need + ')</div>');
    if (this.extraEl) this.extraEl.innerHTML = lines.join('');
    if (res.events.goalDone || res.events.unlocked.length) sound.playChime('goal');
    else if (res.events.newBest && total > 0 && !this.bestAnnounced) sound.playChime('best');

    this.finalScore.textContent = total;
    this.bestScore.textContent = this.highScore;
    this.deathReason.textContent = reason;
    this.deathIcon.textContent = icon;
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
    this.showToast('<div class="st-main">' + tr('스테이지 클리어!') + '</div><div class="st-sub">' + tr('스테이지 ') + this.stage + ' · ' + tr(t.name) +
      (loop > 0 ? tr(' · 속도 업!') : '') + '</div><div class="st-bonus">+' + STAGE_BONUS + tr(' 보너스') + '</div>', true);
    if (sound.playStageClear) sound.playStageClear();
    this.addShake(0.1);
    this.burst(this.player.position, 'gold', 24);
  }

  // 파티클: 고정 풀 48개, geometry 공유
  initParticles() {
    this._pBox = new THREE.Box3();
    this._oBox = new THREE.Box3();
    const geo = new THREE.BoxGeometry(0.12, 0.12, 0.12);
    const mk = c => new THREE.MeshLambertMaterial({ color: c });
    this.particleMats = { orange: mk('#ff7f50'), blue: mk('#74b9ff'), grey: mk('#b2bec3'), gold: mk('#ffd32a'), dust: mk('#f1f2f6') };
    this.particles = [];
    for (let i = 0; i < 48; i++) {
      const mesh = new THREE.Mesh(geo, this.particleMats.dust);
      mesh.visible = false;
      this.scene.add(mesh);
      this.particles.push({ mesh, dead: true, x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0, life: 0 });
    }
  }

  burst(pos, color, count, power = 4) {
    if (this.reducedMotion) return;
    let n = 0;
    for (const p of this.particles) {
      if (n >= count) break;
      if (!p.dead) continue;
      const a = Math.random() * Math.PI * 2;
      const sp = power * (0.4 + Math.random() * 0.6);
      Object.assign(p, { dead: false, x: pos.x, y: Math.max(0.1, pos.y) + 0.2, z: pos.z, vx: Math.cos(a) * sp, vz: Math.sin(a) * sp, vy: power * (0.8 + Math.random()), life: 0.25 + Math.random() * 0.35 });
      p.mesh.material = this.particleMats[color] || this.particleMats.dust;
      p.mesh.visible = true;
      n++;
    }
  }

  updateParticles(dt) {
    for (const p of this.particles) {
      if (p.dead) continue;
      const n = TinyDashLogic.stepParticle(p, dt);
      Object.assign(p, n);
      p.mesh.position.set(p.x, p.y, p.z);
      if (p.dead) p.mesh.visible = false;
    }
  }

  addShake(amount) {
    if (this.reducedMotion) return;
    this.shake = Math.max(this.shake, amount);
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
        this.landT = 0.09;
        this.burst(this.player.position, 'dust', 4, 1.2);
      } else {
        this.player.position.x = THREE.MathUtils.lerp(this.playerStartPos.x, this.playerTargetPos.x, this.jumpProgress);
        this.player.position.z = THREE.MathUtils.lerp(this.playerStartPos.z, this.playerTargetPos.z, this.jumpProgress);

        const jumpY = Math.sin(this.jumpProgress * Math.PI) * this.jumpArcHeight;
        this.player.position.y = jumpY;

        const squash = 1 + Math.sin(this.jumpProgress * Math.PI) * 0.25;
        this.player.scale.set(1 / Math.sqrt(squash), squash, 1 / Math.sqrt(squash));
      }
    }

    // 착지 찌그러짐 (짧게)
    if (this.landT > 0 && !this.isGameOver) {
      this.landT = Math.max(0, this.landT - dt);
      const k = this.landT / 0.09;
      this.player.scale.set(1 + 0.14 * k, 1 - 0.2 * k, 1 + 0.14 * k);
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
        if (dist > 0.01) this.hurricane.position.addScaledVector(dir.normalize(), Math.min(dist, dt * TinyDashLogic.TUNING.HURRICANE_SPEED));
        if (dist < 0.5) {
          this.hurricaneCaught = true;
          this.isJumping = false;
          this.currentLog = null;
          this.triggerGameOver(tr('허리케인에 휩쓸려 날아갔어요!'), '🌪️', 'wind');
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

          wrapX(vehicle, lane.direction);

          if (!this.isGameOver && Math.round(this.playerGrid.z) === index) {
            const pBox = this._pBox.setFromObject(this.player);
            const vBox = this._oBox.setFromObject(vehicle);
            // 충돌 관용도 부여 (-0.12)
            pBox.expandByScalar(-0.12);

            if (pBox.intersectsBox(vBox)) {
              sound.playCrash();
              this.player.scale.set(1.4, 0.12, 1.4);
              this.triggerGameOver(tr('달리는 차에 부딪혔습니다!'), '🚗', 'car');
            }
          }
        });
      }

      // --- 강(Water) & 통나무 ---
      else if (lane.type === LANE_TYPES.WATER) {
        let playerOnAnyLog = false;

        lane.obstacles.forEach(log => {
          log.position.x += lane.speed * lane.direction * dt;

          wrapX(log, lane.direction);

          if (!this.isJumping && !this.isGameOver && Math.round(this.playerGrid.z) === index) {
            // 통나무 탑승 관용도 확대 (+0.25)
            const logHalfLen = (log.userData.length || 2.6) / 2 + 0.25;
            if (Math.abs(this.player.position.x - log.position.x) < logHalfLen) {
              playerOnAnyLog = true;
              this.player.position.x += lane.speed * lane.direction * dt;
              this.playerGrid.x = this.player.position.x;

              if (Math.abs(this.player.position.x) > 8.5) {
                this.triggerGameOver(tr('강물 밖으로 떠내려갔습니다!'), '🌊', 'water');
              }
            }
          }
        });

        if (!this.isJumping && !this.isGameOver && Math.round(this.playerGrid.z) === index && !playerOnAnyLog) {
          sound.playSplash();
          this.player.position.y = -0.4;
          this.player.scale.set(0.7, 0.4, 0.7);
          this.triggerGameOver(tr('강물에 빠져 익사했습니다!'), '🌊', 'water');
        }
      }

      // --- 철길(Railway) & 고속 열차 ---
      else if (lane.type === LANE_TYPES.RAILWAY) {
        lane.trainTimer -= dt;

        // 경고 시간 2.2초로 여유 확대
        if (lane.trainTimer <= 2.2 && lane.trainTimer > 0) {
          const blink = Math.floor(lane.trainTimer * 8) % 2 === 0;
          lane.lightMesh.material = blink ? CommonMaterials.lightRed : CommonMaterials.lightOff;
          if (lane.warnMesh) lane.warnMesh.visible = blink;

          lane.trainWarningTime -= dt;
          if (lane.trainWarningTime <= 0) {
            sound.playTrainWarning();
            lane.trainWarningTime = 0.32;
          }
        } else if (lane.trainTimer <= 0 && lane.trainState !== 'rushing') {
          lane.trainState = 'rushing';
          lane.lightMesh.material = CommonMaterials.lightRed;
          if (lane.warnMesh) lane.warnMesh.visible = true;
          const train = lane.obstacles[0];
          train.position.x = -LANE_WIDTH * 1.6;
          sound.playTrainHorn();
        }

        if (lane.trainState === 'rushing') {
          const train = lane.obstacles[0];
          const trainSpeed = 34.0;
          train.position.x += trainSpeed * dt;

          if (!this.isGameOver && Math.round(this.playerGrid.z) === index) {
            const pBox = this._pBox.setFromObject(this.player);
            const tBox = this._oBox.setFromObject(train);
            pBox.expandByScalar(-0.1);

            if (pBox.intersectsBox(tBox)) {
              sound.playCrash();
              this.player.scale.set(1.6, 0.08, 1.6);
              this.triggerGameOver(tr('초고속 열차에 치였습니다!'), '🚆', 'train');
            }
          }

          if (train.position.x > LANE_WIDTH * 1.6) {
            lane.trainState = 'idle';
            lane.trainTimer = 5 + Math.random() * 6;
            lane.lightMesh.material = CommonMaterials.lightOff;
            if (lane.warnMesh) lane.warnMesh.visible = false;
          }
        }
      }
    }

    // 5. 카메라 부드러운 추적 (플레이어 등 뒤에서 대각선 쿼터뷰 유지)
    // 흔들림: camBase를 lerp한 뒤 오프셋을 더함 (누적 없음)
    const targetCamX = this.player.position.x + this.camOffsetX;
    const targetCamZ = this.player.position.z + this.camOffsetZ;
    this.camBase.x = THREE.MathUtils.lerp(this.camBase.x, targetCamX, dt * 4.5);
    this.camBase.z = THREE.MathUtils.lerp(this.camBase.z, targetCamZ, dt * 4.5);
    this.shake = TinyDashLogic.decayShake(this.shake, dt);
    this.shakeT = (this.shakeT || 0) + dt;
    this.shakeOffset = TinyDashLogic.shakeOffset(this.reducedMotion ? 0 : this.shake, this.shakeT);
    this.camera.position.x = this.camBase.x + this.shakeOffset.x;
    this.camera.position.z = this.camBase.z + this.shakeOffset.z;

    this.updateParticles(dt);
    this.outline.position.copy(this.player.position);
    this.outline.rotation.copy(this.player.rotation);
    this.outline.scale.copy(this.player.scale);
    this.outline.visible = this.player.visible;
    this.playerRing.position.x = this.player.position.x;
    this.playerRing.position.z = this.player.position.z;
    this.playerRing.visible = !this.isGameOver;
    if (this.crown) {
      this.crown.position.set(this.player.position.x, this.player.position.y + this.crownHeight * this.player.scale.y, this.player.position.z);
      this.crown.rotation.y = this.player.rotation.y;
      this.crown.visible = this.player.visible;
    }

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

  animate(now) {
    requestAnimationFrame(this.animate);
    now = now || performance.now();
    this.accumulator += Math.min(0.25, Math.max(0, (now - this.lastTime) / 1000));
    this.lastTime = now;
    while (this.accumulator >= this.STEP) {
      if (this.freeze > 0) this.freeze -= this.STEP; else this.update(this.STEP);
      this.accumulator -= this.STEP;
    }
    this.renderer.render(this.scene, this.camera);
  }
}
