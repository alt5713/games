/**
 * 리텐션 (폴리싱 P6): 첫 플레이 튜토리얼 3단계, 일일 미션 3개, 업적 10개.
 * 보상은 모두 플레이로 얻는 별조각이며 유료 상품과 무관하다. 순수 로직이라 Vitest 로 테스트한다.
 */
import type { SaveData } from './save';
import type { RunSummary } from './rewards';
import type { StringKey } from './i18n';
import { Rng } from './rng';
import { CHARACTERS } from '../data/characters';

// ------------------------------------------------------------------ 튜토리얼

export const TUTORIAL_STEPS = 3;
export const TUTORIAL_REWARD = 30;
/** 1단계 완료에 필요한 이동 거리(px) */
export const TUTORIAL_MOVE_PX = 120;

export interface TutorialState {
  /** 0..3 (3 = 끝) */
  step: number;
  done: boolean;
}

/** 튜토리얼 판정에 필요한 런 진행 값 */
export interface TutorialProbe {
  distance: number;
  gemsCollected: number;
  choicesMade: number;
}

export const TUTORIAL_KEYS: StringKey[] = ['tutorial.move', 'tutorial.gem', 'tutorial.levelup'];

/**
 * 진행 판정. 단계가 넘어가면 true. 마지막 단계를 끝내면 done=true (보상 지급은 호출 쪽에서 한 번).
 * 1) 끌어서 이동 2) 보석 줍기 3) 레벨업 카드 고르기
 */
export function advanceTutorial(t: TutorialState, p: TutorialProbe): boolean {
  if (t.done) return false;
  const before = t.step;
  if (t.step === 0 && p.distance >= TUTORIAL_MOVE_PX) t.step = 1;
  if (t.step === 1 && p.gemsCollected >= 1) t.step = 2;
  if (t.step === 2 && p.choicesMade >= 1) t.step = 3;
  if (t.step >= TUTORIAL_STEPS) t.done = true;
  return t.step !== before;
}

export function skipTutorial(t: TutorialState): void {
  t.step = TUTORIAL_STEPS;
  t.done = true;
}

// ------------------------------------------------------------------ 일일 미션

export type MissionKind = 'kills' | 'survive' | 'level' | 'bosses' | 'runs' | 'wins' | 'evolve';

export interface MissionDef {
  id: string;
  kind: MissionKind;
  target: number;
  reward: number;
  textKey: StringKey;
}

/** 하루 3개를 이 표에서 뽑는다 (종류가 겹치지 않게) */
export const MISSIONS: MissionDef[] = [
  { id: 'kills300', kind: 'kills', target: 300, reward: 40, textKey: 'mission.kills' },
  { id: 'kills1000', kind: 'kills', target: 1000, reward: 80, textKey: 'mission.kills' },
  { id: 'survive180', kind: 'survive', target: 180, reward: 40, textKey: 'mission.survive' },
  { id: 'survive270', kind: 'survive', target: 270, reward: 70, textKey: 'mission.survive' },
  { id: 'level12', kind: 'level', target: 12, reward: 40, textKey: 'mission.level' },
  { id: 'level20', kind: 'level', target: 20, reward: 70, textKey: 'mission.level' },
  { id: 'bosses1', kind: 'bosses', target: 1, reward: 60, textKey: 'mission.bosses' },
  { id: 'runs2', kind: 'runs', target: 2, reward: 30, textKey: 'mission.runs' },
  { id: 'runs4', kind: 'runs', target: 4, reward: 60, textKey: 'mission.runs' },
  { id: 'wins1', kind: 'wins', target: 1, reward: 100, textKey: 'mission.wins' },
  { id: 'evolve1', kind: 'evolve', target: 1, reward: 80, textKey: 'mission.evolve' },
];
export const DAILY_COUNT = 3;

export interface DailyState {
  /** 로컬 날짜 YYYY-MM-DD */
  day: string;
  ids: string[];
  progress: Record<string, number>;
  claimed: string[];
}

export function dayKey(now: number): string {
  const d = new Date(now);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

function hashStr(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/** 날짜로 정해지는 오늘의 미션 (같은 날이면 누구나 같은 3개, 종류 중복 없음) */
export function pickDaily(day: string): string[] {
  const rng = new Rng(hashStr(`starroad-daily-${day}`));
  const pool = [...MISSIONS];
  const out: string[] = [];
  const kinds = new Set<MissionKind>();
  while (out.length < DAILY_COUNT && pool.length) {
    const i = rng.int(0, pool.length - 1);
    const m = pool.splice(i, 1)[0];
    if (kinds.has(m.kind)) continue;
    kinds.add(m.kind);
    out.push(m.id);
  }
  return out;
}

export function newDaily(day: string): DailyState {
  return { day, ids: pickDaily(day), progress: {}, claimed: [] };
}

/**
 * 날짜가 바뀌었으면 새 미션으로. 날짜가 과거로 가면(기기 시계를 되돌림) 바꾸지 않는다.
 * 바뀌었으면 true.
 */
export function refreshDaily(d: DailyState, now: number): boolean {
  const today = dayKey(now);
  // 저장된 날짜가 7일 넘게 미래면(시계가 크게 틀렸다가 바로잡힘) 오늘 미션으로 되돌린다 — 영원히 멈추지 않게.
  // 며칠 정도 되돌린 시계는 그대로 둔다(되돌렸다 앞당기기로 미션을 새로 뽑는 이득 방지).
  if (d.day > dayKey(now + 7 * 86_400_000)) {
    Object.assign(d, newDaily(today));
    return true;
  }
  if (today <= d.day) return false;
  Object.assign(d, newDaily(today));
  return true;
}

/**
 * 날짜 넘김 처리: 바뀌기 전에 달성했지만 받지 않은 미션 보상은 자동으로 지급한다(자정을 넘겨 사라지지 않게).
 * 자동 지급한 별조각 합계를 돌려준다.
 */
export function rolloverDaily(save: SaveData, now: number): number {
  const d = save.daily;
  const pending = d.ids.filter((id) => {
    const m = missionDef(id);
    return m && !d.claimed.includes(id) && (d.progress[id] ?? 0) >= m.target;
  });
  const before = { ...d, claimed: [...d.claimed] };
  if (!refreshDaily(d, now)) return 0;
  // refresh 전 상태로 보상 계산
  let got = 0;
  for (const id of pending) {
    if (before.claimed.includes(id)) continue;
    const m = missionDef(id)!;
    save.shards += m.reward;
    save.stats.missionsDone++;
    got += m.reward;
  }
  return got;
}

export function missionDef(id: string): MissionDef | undefined {
  return MISSIONS.find((m) => m.id === id);
}

/** 런 하나의 결과를 오늘 미션 진행에 반영. 새로 달성한 미션 ID 를 돌려준다. */
export function recordDaily(d: DailyState, s: RunSummary): string[] {
  const done: string[] = [];
  for (const id of d.ids) {
    const m = missionDef(id);
    if (!m) continue;
    const before = d.progress[id] ?? 0;
    let v = before;
    switch (m.kind) {
      case 'kills':
        v += s.kills;
        break;
      case 'survive':
        v = Math.max(v, s.time);
        break;
      case 'level':
        v = Math.max(v, s.level);
        break;
      case 'bosses':
        v += s.bossesDefeated;
        break;
      case 'runs':
        v += 1;
        break;
      case 'wins':
        v += s.won ? 1 : 0;
        break;
      case 'evolve':
        v += s.evolutions;
        break;
    }
    d.progress[id] = Math.min(v, m.target);
    if (before < m.target && d.progress[id] >= m.target) done.push(id);
  }
  return done;
}

/** 미션 보상 받기. 받은 별조각 (불가하면 0) */
export function claimMission(save: SaveData, id: string): number {
  const d = save.daily;
  const m = missionDef(id);
  if (!m || !d.ids.includes(id) || d.claimed.includes(id) || (d.progress[id] ?? 0) < m.target) return 0;
  d.claimed.push(id);
  save.shards += m.reward;
  save.stats.missionsDone++;
  return m.reward;
}

// ------------------------------------------------------------------ 업적

export interface AchievementDef {
  id: string;
  nameKey: StringKey;
  descKey: StringKey;
  reward: number;
  /** 진행값과 목표 */
  progress: (s: SaveData) => [number, number];
}

const p = (v: number, goal: number): [number, number] => [Math.min(v, goal), goal];

export const ACHIEVEMENTS: AchievementDef[] = [
  { id: 'first_run', nameKey: 'ach.first_run.name', descKey: 'ach.first_run.desc', reward: 20, progress: (s) => p(s.stats.runs, 1) },
  { id: 'first_win', nameKey: 'ach.first_win.name', descKey: 'ach.first_win.desc', reward: 100, progress: (s) => p(s.stats.wins, 1) },
  { id: 'kills_1k', nameKey: 'ach.kills_1k.name', descKey: 'ach.kills_1k.desc', reward: 60, progress: (s) => p(s.stats.totalKills, 1000) },
  { id: 'kills_10k', nameKey: 'ach.kills_10k.name', descKey: 'ach.kills_10k.desc', reward: 200, progress: (s) => p(s.stats.totalKills, 10000) },
  { id: 'boss_1', nameKey: 'ach.boss_1.name', descKey: 'ach.boss_1.desc', reward: 60, progress: (s) => p(s.stats.bosses, 1) },
  { id: 'boss_5', nameKey: 'ach.boss_5.name', descKey: 'ach.boss_5.desc', reward: 150, progress: (s) => p(s.stats.bosses, 5) },
  { id: 'level_25', nameKey: 'ach.level_25.name', descKey: 'ach.level_25.desc', reward: 80, progress: (s) => p(s.best.level, 25) },
  { id: 'evolve', nameKey: 'ach.evolve.name', descKey: 'ach.evolve.desc', reward: 80, progress: (s) => p(s.stats.evolutions, 1) },
  { id: 'rooftop', nameKey: 'ach.rooftop.name', descKey: 'ach.rooftop.desc', reward: 200, progress: (s) => p(s.stage.cleared.includes('rooftop') ? 1 : 0, 1) },
  { id: 'all_chars', nameKey: 'ach.all_chars.name', descKey: 'ach.all_chars.desc', reward: 100, progress: (s) => p(s.unlocked.length, CHARACTERS.length) },
];

export function achievementReady(s: SaveData, a: AchievementDef): boolean {
  const [v, goal] = a.progress(s);
  return v >= goal && !s.achievements.includes(a.id);
}

export function claimAchievement(save: SaveData, id: string): number {
  const a = ACHIEVEMENTS.find((x) => x.id === id);
  if (!a || !achievementReady(save, a)) return 0;
  save.achievements.push(id);
  save.shards += a.reward;
  return a.reward;
}

/** 받을 수 있는 미션·업적 수 (탭 알림 점) */
export function claimableCount(s: SaveData): number {
  const missions = s.daily.ids.filter((id) => {
    const m = missionDef(id);
    return m && !s.daily.claimed.includes(id) && (s.daily.progress[id] ?? 0) >= m.target;
  }).length;
  return missions + ACHIEVEMENTS.filter((a) => achievementReady(s, a)).length;
}

/** 런 결과의 누적 통계(보스·진화) 반영 — applyRunResult 다음에 호출 */
export function recordLifetime(save: SaveData, s: RunSummary): void {
  save.stats.bosses += Math.max(0, s.bossesDefeated);
  save.stats.evolutions += Math.max(0, s.evolutions);
}
