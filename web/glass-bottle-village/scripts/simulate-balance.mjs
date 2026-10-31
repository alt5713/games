// 밸런스 시뮬레이션: 하루 5~10분 노는 가상 플레이어로 30일을 돌려
// 첫 이사·층 열기·8명 이사 완료 시점과 하루 플레이 시간을 표로 낸다.
// 게임 규칙은 src/core 코드를 그대로 불러와 쓴다(Vite SSR 로더, 외부 요청 없음).
//
//   node scripts/simulate-balance.mjs            (기본 30회 반복)
//   node scripts/simulate-balance.mjs --runs 100 --days 30
//
// 모든 수치(성장 시간·층 열기 조건·손님 간격·재료 비용)는 예시 값이며, 이 스크립트로 조정했다.
import { createServer } from 'vite';

const arg = (k, d) => { const i = process.argv.indexOf('--' + k); return i > 0 ? Number(process.argv[i + 1]) : d; };
const RUNS = arg('runs', 30);
const DAYS = arg('days', 30);

const server = await createServer({ server: { middlewareMode: true }, appType: 'custom', logLevel: 'silent', optimizeDeps: { noDiscovery: true, include: [] } });
const load = (p) => server.ssrLoadModule(p);
const [stateM, timeM, gardenM, guestsM, progressM, craftM, dailyM, weatherM, seasonM, itemsM, plantsM, nbM, layersM] = await Promise.all([
  load('/src/core/state.ts'), load('/src/core/time.ts'), load('/src/core/garden.ts'), load('/src/core/guests.ts'), load('/src/core/progress.ts'),
  load('/src/core/craft.ts'), load('/src/core/daily.ts'), load('/src/core/weather.ts'), load('/src/core/season.ts'), load('/src/data/items.ts'),
  load('/src/data/plants.ts'), load('/src/data/neighbors.ts'), load('/src/data/layers.ts'),
]);
const { createInitialState } = stateM;
const { HOUR, DAY, isRipe } = timeM;
const { harvestPlant, plantSeed, waterPlant } = gardenM;
const { maybeArriveGuest, giveToGuest, tryMoveIn, chatWith, GUEST_GAP } = guestsM;
const { checkUnlocks } = progressM;
const { craftItem, placeItem, recipeUnlocked, canCraft } = craftM;
const { openBottle, touch, TUT } = dailyM;
const { weatherFor } = weatherM;
const { seasonOf } = seasonM;
const { ITEMS, ITEM_BY_ID } = itemsM;
const { PLANTS, PLANT_BY_ID } = plantsM;
const { NEIGHBOR_BY_ID } = nbM;
const { LAYERS, LAYER_IDS } = layersM;

/** 플레이 성향: 하루 접속 시각(시) */
const PROFILES = [
  { id: 'once', name: '하루 1번(저녁)', hours: [20] },
  { id: 'twice', name: '하루 2번(아침·저녁)', hours: [8, 20] },
  { id: 'thrice', name: '하루 3번(아침·점심·밤)', hours: [8, 13, 21] },
];
/** 동작 하나에 드는 시간(초)과 접속마다 드는 기본 시간(닦기·요약 읽기·둘러보기) */
const SEC_PER_ACTION = 4;
const SEC_PER_SESSION = 45;

function mulberry(seed) { let a = seed; return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), a | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

const empties = (s, layer) => s.layers[layer].cells.map((c, i) => (!c.plant && !c.item ? i : -1)).filter((i) => i >= 0);

function session(s, now, log) {
  let actions = 0;
  const act = (n = 1) => { actions += n; };
  openBottle(s, now);
  const w = weatherFor(now, seasonOf(now));
  if (maybeArriveGuest(s, now, w)) act();
  // 1) 거두기
  for (const layer of LAYER_IDS) {
    if (!s.layers[layer].open) continue;
    s.layers[layer].cells.forEach((c, i) => { if (c.plant && isRipe(c.plant, now)) { harvestPlant(s, layer, i, now); act(); } });
  }
  const unlock = () => { for (const id of checkUnlocks(s)) log.push({ ev: 'open:' + id, t: now }); };
  unlock();
  // 2) 손님: 건네기 → 칸 맞추기(알게 된 힌트대로) → 이사 확인
  const g = s.guest;
  if (g) {
    const def = NEIGHBOR_BY_ID[g.id];
    if (!g.gifted && (s.produce[def.wantPlant] ?? 0) > 0) { giveToGuest(s); act(2); }
    if (g.gifted) {
      for (let tries = 0; tries < 4 && s.guest; tries++) {
        const r = tryMoveIn(s, now);
        act();
        if (r.ok && r.movedIn) { log.push({ ev: 'movein', id: r.id, t: now }); unlock(); break; }
        if (!r.ok) break;
        const { taste } = def;
        if (r.hint === 'layer') break; // 층이 아직 닫혀 있음 → 기다림
        if (r.hint === 'plant') {
          const seed = PLANTS.filter((p) => p.tag === taste.plantTag && (s.seeds[p.id] ?? 0) > 0).sort((a, b) => a.growHours - b.growHours)[0];
          const cell = empties(s, taste.layer)[0];
          if (!seed || cell === undefined) break;
          plantSeed(s, taste.layer, cell, seed.id, now); act(3);
        } else if (r.hint === 'decor') {
          const recipe = ITEMS.filter((d) => d.tag === taste.decorTag && recipeUnlocked(s, d)).sort((a, b) => Object.values(a.cost).reduce((x, y) => x + y, 0) - Object.values(b.cost).reduce((x, y) => x + y, 0));
          const have = Object.keys(s.items).find((id) => s.items[id] > 0 && ITEM_BY_ID[id].tag === taste.decorTag);
          const cell = empties(s, taste.layer)[0];
          if (cell === undefined) break;
          let id = have;
          if (!id) { const ok = recipe.find((d) => canCraft(s, d.id)); if (!ok) break; craftItem(s, ok.id); id = ok.id; act(3); }
          placeItem(s, id, taste.layer, cell); act(2);
        }
      }
    }
  }
  // 3) 이웃과 대화(하루 한 번, 친밀도 씨앗 선물)
  for (const [id, ns] of Object.entries(s.neighbors)) if (ns.status === 'resident' && chatWith(s, id, now)?.gained) act();
  // 4) 물 주기
  for (const layer of LAYER_IDS) s.layers[layer].cells.forEach((c, i) => { if (c.plant && !c.plant.watered && s.waterCharges > 0 && !isRipe(c.plant, now)) { if (waterPlant(s, layer, i, now).ok) act(); } });
  // 5) 심기: 손님이 원하는 식물·취향 태그 먼저, 그다음 다음 접속까지 다 자라는 것 중 재료가 많은 것. 층마다 장식용 빈칸 2개는 남김
  // 원하는 식물은 하나만 있으면 된다(이미 거뒀거나 심었으면 우선순위 없음)
  let want = s.guest ? NEIGHBOR_BY_ID[s.guest.id].wantPlant : null;
  if (want && ((s.produce[want] ?? 0) > 0 || LAYER_IDS.some((l) => s.layers[l].cells.some((c) => c.plant?.id === want)))) want = null;
  // 모자란 재료(10개 미만)를 주는 식물을 우선
  const low = new Set(Object.entries(s.materials).filter(([, n]) => n < 10).map(([k]) => k));
  for (const layer of LAYER_IDS) {
    if (!s.layers[layer].open) continue;
    let free = empties(s, layer);
    while (free.length > 2) {
      const seeds = PLANTS.filter((p) => (s.seeds[p.id] ?? 0) > 0);
      if (!seeds.length) break;
      const growing = (id) => LAYER_IDS.reduce((n, l) => n + s.layers[l].cells.filter((c) => c.plant?.id === id).length, 0);
      const score = (p) => (p.id === want ? 100 : 0) + Object.entries(p.yields).reduce((a, [k, v]) => a + v * (low.has(k) ? 3 : 1), 0) / Math.sqrt(p.growHours) - growing(p.id) * 1.5;
      const best = seeds.sort((a, b) => score(b) - score(a))[0];
      plantSeed(s, layer, free[0], best.id, now); act(2);
      free = empties(s, layer);
    }
  }
  touch(s, now);
  return actions;
}

function runOnce(profile, seed) {
  const rnd = mulberry(seed);
  const start = new Date('2026-11-01T08:00:00').getTime();
  const s = createInitialState(start, seed);
  const log = [];
  // 튜토리얼(첫 접속): 물 → 방울 → 클로버 거두기·건네기 → 클로버 심기 + 조약돌 의자 → 이사
  s.tutorial = TUT.DONE;
  s.guest = { id: 'bangul', arrivedAt: start, gifted: false };
  s.neighbors.bangul.status = 'met';
  const secs = [];
  let daySec = SEC_PER_SESSION + session(s, start, log) * SEC_PER_ACTION;
  if (s.neighbors.bangul.status !== 'resident') throw new Error('튜토리얼 첫 이사 실패');
  for (let d = 0; d < DAYS; d++) {
    for (const h of profile.hours) {
      const t = start - 8 * HOUR + d * DAY + h * HOUR + Math.round((rnd() - 0.5) * 2 * HOUR);
      if (t <= start) continue;
      daySec += SEC_PER_SESSION + session(s, t, log) * SEC_PER_ACTION;
    }
    secs.push(daySec);
    daySec = 0;
  }
  const dayOf = (t) => (t - start) / DAY + 1;
  const moveins = log.filter((e) => e.ev === 'movein');
  return {
    firstMove: moveins[0] ? dayOf(moveins[0].t) : null,
    moss: log.find((e) => e.ev === 'open:moss')?.t,
    sky: log.find((e) => e.ev === 'open:sky')?.t,
    all8: moveins.length >= 8 ? dayOf(moveins[7].t) : null,
    count: moveins.length,
    minutes: secs.map((x) => x / 60),
    harvests: s.stats.harvests,
    dayOf,
  };
}

const median = (a) => { const v = a.filter((x) => x != null).sort((x, y) => x - y); return v.length ? v[Math.floor(v.length / 2)] : null; };
const fmtDay = (x) => (x == null ? '30일 안에 못 함' : `${Math.max(1, Math.ceil(x))}일째`);

console.log(`\n밸런스 시뮬레이션 (${RUNS}회 × ${DAYS}일, 예시 값: 손님 간격 ${GUEST_GAP / HOUR}시간, 층 열기 ${LAYERS.slice(1).map((l) => `${l.name.ko} 이웃 ${l.needResidents}·수확 ${l.needHarvests}`).join(' / ')})\n`);
console.log('| 플레이 성향 | 첫 이사 | 이끼 언덕 열림 | 하늘정원 열림 | 8명 이사 완료 | 30일 뒤 이웃 수 | 하루 플레이 시간(중앙값, 2일째 이후) |');
console.log('|---|---|---|---|---|---|---|');
for (const p of PROFILES) {
  const rs = Array.from({ length: RUNS }, (_, i) => runOnce(p, 1000 + i * 7919));
  const d = rs[0].dayOf;
  const mins = rs.flatMap((r) => r.minutes.slice(1));
  const all8 = rs.filter((r) => r.all8 != null).length;
  console.log(`| ${p.name} | ${fmtDay(median(rs.map((r) => r.firstMove)))} | ${fmtDay(median(rs.map((r) => r.moss && d(r.moss))))} | ${fmtDay(median(rs.map((r) => r.sky && d(r.sky))))} | ${fmtDay(median(rs.map((r) => r.all8)))} (${all8}/${RUNS}회) | ${median(rs.map((r) => r.count))}명 | ${median(mins).toFixed(1)}분 |`);
}
console.log('');
await server.close();
