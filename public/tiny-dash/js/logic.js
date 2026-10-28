/**
 * 순수 게임 로직 (DOM / WebGL 없음) — Vitest로 Node에서 테스트한다.
 * 클래식 <script>로도, ES import로도 읽히도록 export 대신 globalThis에 붙인다.
 */
(function (root) {
  const SAVE_KEY = 'tinydash_save_v1';

  // ---------- 저장 (localStorage, 항상 try/catch) ----------
  function defaultSave() {
    return { v: 1, best: 0, lifetimeLanes: 0, runs: 0, goalsDone: 0, unlocked: [], daily: null, streak: { count: 0, last: null }, muted: false };
  }

  function loadSave(storage) {
    const save = defaultSave();
    try {
      const raw = storage && storage.getItem(SAVE_KEY);
      if (raw) {
        const data = JSON.parse(raw);
        if (data && data.v === 1) Object.assign(save, data);
      } else if (storage) {
        // 이전 버전 최고 기록 이전
        const legacy = parseInt(storage.getItem('tinydash_highscore') || '0', 10);
        if (legacy > 0) save.best = legacy;
      }
    } catch (e) { /* 손상되었거나 저장소 사용 불가 → 기본값 */ }
    if (!Array.isArray(save.unlocked)) save.unlocked = [];
    return save;
  }

  function writeSave(storage, save) {
    try {
      storage.setItem(SAVE_KEY, JSON.stringify(save));
      storage.setItem('tinydash_highscore', String(save.best));
      return true;
    } catch (e) { return false; }
  }

  function safeGet(storage, key, fallback) {
    try { const v = storage.getItem(key); return v === null ? fallback : v; } catch (e) { return fallback; }
  }
  function safeSet(storage, key, value) {
    try { storage.setItem(key, value); return true; } catch (e) { return false; }
  }

  // ---------- 날짜 / 일일 목표 ----------
  function localDateString(d) {
    const p = n => String(n).padStart(2, '0');
    return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate());
  }

  function hashString(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
  }

  const GOAL_POOL = [
    { id: 'run20', kind: 'runLanes', target: 20, label: '한 판에 20칸 가기' },
    { id: 'run30', kind: 'runLanes', target: 30, label: '한 판에 30칸 가기' },
    { id: 'day60', kind: 'dayLanes', target: 60, label: '오늘 모두 합쳐 60칸 가기' },
    { id: 'day100', kind: 'dayLanes', target: 100, label: '오늘 모두 합쳐 100칸 가기' },
    { id: 'runs3', kind: 'dayRuns', target: 3, label: '오늘 3판 플레이하기' },
    { id: 'runs5', kind: 'dayRuns', target: 5, label: '오늘 5판 플레이하기' }
  ];

  function dailyGoalFor(dateStr) {
    return GOAL_POOL[hashString(dateStr) % GOAL_POOL.length];
  }

  function freshDaily(dateStr) {
    return { date: dateStr, goalId: dailyGoalFor(dateStr).id, lanes: 0, runs: 0, bestRun: 0, done: false };
  }

  function goalProgress(daily) {
    const goal = GOAL_POOL.find(g => g.id === daily.goalId) || dailyGoalFor(daily.date);
    const value = goal.kind === 'runLanes' ? daily.bestRun : goal.kind === 'dayLanes' ? daily.lanes : daily.runs;
    return { goal, value: Math.min(value, goal.target), done: value >= goal.target };
  }

  function daysBetween(a, b) {
    const [ya, ma, da] = a.split('-').map(Number);
    const [yb, mb, db] = b.split('-').map(Number);
    return Math.round((Date.UTC(yb, mb - 1, db) - Date.UTC(ya, ma - 1, da)) / 86400000);
  }

  // ---------- 스킨 해금 (플레이로만 획득, 구매 없음) ----------
  // 캐릭터 5종은 항상 무료. 스킨은 모든 캐릭터에 입히는 외형 변형일 뿐 (판정/속도 영향 없음).
  const SKINS = [
    { id: 'none', name: '기본', rule: null, hint: '' },
    { id: 'gold', name: '금빛', rule: { best: 30 }, hint: '최고 기록 30점' },
    { id: 'night', name: '한밤', rule: { lifetimeLanes: 300 }, hint: '누적 300칸 이동' },
    { id: 'crown', name: '왕관', rule: { goalsDone: 3 }, hint: '오늘의 목표 3일 달성' }
  ];

  function meetsRule(rule, save) {
    if (!rule) return true;
    return Object.keys(rule).every(k => (save[k] || 0) >= rule[k]);
  }

  function unlockedIds(save) {
    return SKINS.filter(u => meetsRule(u.rule, save) || (save.unlocked || []).includes(u.id)).map(u => u.id);
  }

  function skinInfo(id) {
    return SKINS.find(x => x.id === id) || SKINS[0];
  }

  // 아직 잠긴 스킨 중 가장 가까운 것 (비율 기준)
  function nextSkinProgress(save) {
    const have = new Set(unlockedIds(save));
    let best = null;
    for (const s of SKINS) {
      if (have.has(s.id) || !s.rule) continue;
      const key = Object.keys(s.rule)[0];
      const p = { id: s.id, name: s.name, hint: s.hint, have: Math.min(save[key] || 0, s.rule[key]), need: s.rule[key] };
      if (!best || p.have / p.need > best.have / best.need) best = p;
    }
    return best;
  }

  /**
   * 한 판 결과 반영. save를 복사해 새 save와 이벤트를 돌려준다.
   * run = { lanes: 이번 판 최대 전진 칸, total: 표시 점수(칸+보너스) }
   */
  function applyRun(save, run, dateStr) {
    const next = JSON.parse(JSON.stringify(save));
    const before = new Set(unlockedIds(save));
    const events = { newBest: false, goalDone: false, unlocked: [] };

    next.runs += 1;
    next.lifetimeLanes += Math.max(0, run.lanes);
    if (run.total > next.best) { next.best = run.total; events.newBest = true; }

    if (!next.daily || next.daily.date !== dateStr) next.daily = freshDaily(dateStr);
    const wasDone = next.daily.done;
    next.daily.lanes += Math.max(0, run.lanes);
    next.daily.runs += 1;
    next.daily.bestRun = Math.max(next.daily.bestRun, run.lanes);
    if (!wasDone && goalProgress(next.daily).done) {
      next.daily.done = true;
      next.goalsDone += 1;
      events.goalDone = true;
      // 연속 기록: 하루 건너뛰기는 허용(2일 이내), 그 이상이면 1부터 다시
      const gap = next.streak.last ? daysBetween(next.streak.last, dateStr) : null;
      next.streak.count = gap !== null && gap >= 1 && gap <= 2 ? next.streak.count + 1 : (gap === 0 ? next.streak.count : 1);
      next.streak.last = dateStr;
    }

    const after = unlockedIds(next);
    next.unlocked = after;
    events.unlocked = after.filter(id => !before.has(id));
    return { save: next, events };
  }

  // ---------- 이동 규칙 ----------
  const BACK_LIMIT = 3; // 최대 전진 칸에서 뒤로 갈 수 있는 칸 수

  function canMoveTo(nextX, nextZ, maxZ, laneExists, hasTree) {
    if (nextX < -7 || nextX > 7) return false;
    if (nextZ < maxZ - BACK_LIMIT) return false;
    if (!laneExists) return false;
    if (hasTree) return false;
    return true;
  }

  // ---------- 광고 (기본 DISABLED) ----------
  function canOfferContinue(cfg, usedThisRun) {
    return !!(cfg && cfg.ADS_ENABLED && cfg.SLOTS && cfg.SLOTS.REWARDED_CONTINUE && usedThisRun < cfg.CAPS.CONTINUE_PER_RUN);
  }
  function canShowBanner(cfg) {
    return !!(cfg && cfg.ADS_ENABLED && cfg.SLOTS && cfg.SLOTS.BANNER);
  }

  // ---------- 레인 생성 / 난이도 (02-balance-check.md §5) ----------
  const TUNING = {
    ROAD_FROM_GRASS: 0.40, WATER_FROM_GRASS: 0.30, RAIL_FROM_GRASS: 0.15,
    ROAD_FROM_ROAD: 0.50, GRASS_FROM_ROAD: 0.25,
    WATER_FROM_WATER: 0.35,          // 0.45 → 0.35
    LOG_MIN: 3, LOG_MAX: 4,          // 2~3 → 3~4
    LOOP_SPEED_BOOST: 0.10,          // 0.15 → 0.10
    MAX_SPEED_MULT: 1.6,             // 상한 없음 → 1.6
    HURRICANE_SPEED: 3.5             // 7 → 3.5
  };

  function pickLaneType(prevType, rand) {
    const T = TUNING;
    const r = rand;
    switch (prevType || 'grass') {
      case 'grass':
        if (r < T.ROAD_FROM_GRASS) return 'road';
        if (r < T.ROAD_FROM_GRASS + T.WATER_FROM_GRASS) return 'water';
        if (r < T.ROAD_FROM_GRASS + T.WATER_FROM_GRASS + T.RAIL_FROM_GRASS) return 'railway';
        return 'grass';
      case 'road':
        if (r < T.ROAD_FROM_ROAD) return 'road';
        if (r < T.ROAD_FROM_ROAD + T.GRASS_FROM_ROAD) return 'grass';
        return 'water';
      case 'water':
        return r < T.WATER_FROM_WATER ? 'water' : 'grass';
      default:
        return 'grass'; // 철길 다음은 항상 풀밭
    }
  }

  function speedMultiplier(loop) {
    return Math.min(TUNING.MAX_SPEED_MULT, 1 + TUNING.LOOP_SPEED_BOOST * Math.max(0, loop));
  }

  // ---------- 터치 제스처 ----------
  const SWIPE_MIN_PX = 30, TAP_MAX_MS = 300;
  function classifyGesture(dx, dy, dtMs, startedOnUi) {
    if (startedOnUi) return 'none';
    const ax = Math.abs(dx), ay = Math.abs(dy);
    if (Math.max(ax, ay) > SWIPE_MIN_PX) {
      if (ax > ay) return dx > 0 ? 'right' : 'left';
      return dy < 0 ? 'up' : 'down';
    }
    return dtMs <= TAP_MAX_MS ? 'tap' : 'none';
  }

  // ---------- 파티클 ----------
  const GRAVITY = 14;
  function stepParticle(p, dt) {
    const n = Object.assign({}, p);
    n.life -= dt;
    n.vy -= GRAVITY * dt;
    n.x += n.vx * dt; n.y += n.vy * dt; n.z += n.vz * dt;
    if (n.y < 0) { n.y = 0; n.vy = 0; n.vx *= 0.6; n.vz *= 0.6; }
    n.dead = n.life <= 0;
    return n;
  }

  // ---------- 화면 흔들림 ----------
  function shakeOffset(intensity, t, rand) {
    if (intensity <= 0) return { x: 0, z: 0 };
    return { x: (rand() * 2 - 1) * intensity, z: (rand() * 2 - 1) * intensity };
  }
  function decayShake(intensity, dt, rate = 6) {
    const v = intensity * Math.exp(-rate * dt);
    return v < 0.005 ? 0 : v;
  }

  root.TinyDashLogic = {
    SAVE_KEY, GOAL_POOL, SKINS, BACK_LIMIT, TUNING, SWIPE_MIN_PX, TAP_MAX_MS,
    defaultSave, loadSave, writeSave, safeGet, safeSet,
    localDateString, hashString, dailyGoalFor, freshDaily, goalProgress, daysBetween,
    unlockedIds, skinInfo, nextSkinProgress, applyRun, canMoveTo,
    pickLaneType, speedMultiplier, classifyGesture, stepParticle,
    canOfferContinue, canShowBanner, shakeOffset, decayShake
  };
})(globalThis);
