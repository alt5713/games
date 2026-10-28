/**
 * 업적 10종. 모두 '실력·꾸준함' 기반이며 결제로 얻을 수 없다. 달성 시 소량의 별 보상.
 * evaluate() 는 저장 데이터만 보고 판정하는 순수 함수 → 앱이 클리어/판정/보상 직후 호출.
 */
import type { LocalizedText } from './level';
import type { SaveData } from './save';
import { WORLDS } from './worlds';

export interface AchievementDef {
  id: string;
  icon: string;
  name: LocalizedText;
  desc: LocalizedText;
  reward: number;
  /** [현재, 목표] */
  progress(s: SaveData): [number, number];
}

const cleared = (s: SaveData, from: number, count: number) => s.cleared.filter((i) => i >= from && i < from + count).length;
const w1 = WORLDS[0];
const w2 = WORLDS[1];

export const ACHIEVEMENTS: AchievementDef[] = [
  { id: 'first_clear', icon: '🎬', name: { ko: '첫 무대', en: 'Opening Act' }, desc: { ko: '레벨 1개 클리어', en: 'Clear a level' }, reward: 10, progress: (s) => [Math.min(1, s.cleared.length), 1] },
  { id: 'clear_10', icon: '🔟', name: { ko: '열 곡 완주', en: 'Ten-Track Run' }, desc: { ko: '레벨 10개 클리어', en: 'Clear 10 levels' }, reward: 20, progress: (s) => [Math.min(10, s.cleared.length), 10] },
  { id: 'world1', icon: '🌟', name: { ko: '스튜디오 정복', en: 'Studio Master' }, desc: { ko: '월드 1 모든 레벨 클리어', en: 'Clear every World 1 level' }, reward: 50, progress: (s) => [cleared(s, w1.first, w1.count), w1.count] },
  { id: 'world2_first', icon: '⚙️', name: { ko: '공장 입장', en: 'Factory Shift' }, desc: { ko: '월드 2 첫 레벨 클리어', en: 'Clear the first World 2 level' }, reward: 20, progress: (s) => [s.cleared.includes(w2.first) ? 1 : 0, 1] },
  { id: 'perfect_beat', icon: '🎯', name: { ko: '정박', en: 'On the Beat' }, desc: { ko: 'PERFECT 판정 1번', en: 'Land a PERFECT' }, reward: 10, progress: (s) => [Math.min(1, s.stats.perfectHits), 1] },
  { id: 'combo_20', icon: '🔥', name: { ko: '그루브 유지', en: 'In the Groove' }, desc: { ko: '콤보 20 달성', en: 'Reach a 20 combo' }, reward: 25, progress: (s) => [Math.min(20, s.stats.bestCombo), 20] },
  { id: 'three_stars_5', icon: '⭐', name: { ko: '세 별 다섯', en: 'Five Encores' }, desc: { ko: '★3 레벨 5개', en: '★3 on 5 levels' }, reward: 30, progress: (s) => [Math.min(5, Object.values(s.best).filter((v) => v >= 3).length), 5] },
  { id: 'daily_challenge', icon: '📅', name: { ko: '오늘의 도전자', en: 'Daily Challenger' }, desc: { ko: '일일 도전 클리어', en: 'Clear a Daily Challenge' }, reward: 15, progress: (s) => [Math.min(1, s.challenge.total), 1] },
  { id: 'login_7', icon: '🗓️', name: { ko: '일주일 출석', en: 'Week Streak' }, desc: { ko: '일일 보상 7일차 받기', en: 'Claim the day-7 daily reward' }, reward: 30, progress: (s) => [s.daily.streak >= 7 ? 1 : 0, 1] },
  { id: 'solo_20', icon: '🤖', name: { ko: '도움 없이', en: 'Solo Show' }, desc: { ko: '20레벨 이후를 부스터·이어하기 없이 클리어', en: 'Clear level 20+ with no boosters or continues' }, reward: 25, progress: (s) => [s.perfect.some((i) => i >= 19) ? 1 : 0, 1] },
];

export function isAchieved(def: AchievementDef, s: SaveData): boolean {
  const [cur, goal] = def.progress(s);
  return cur >= goal;
}

/** 새로 달성한 업적을 저장에 기록하고 보상 지급. 반환: 새로 달성한 업적들 */
export function evaluateAchievements(s: SaveData): AchievementDef[] {
  const fresh = ACHIEVEMENTS.filter((a) => !s.achievements.includes(a.id) && isAchieved(a, s));
  for (const a of fresh) {
    s.achievements = [...s.achievements, a.id];
    s.stars += a.reward;
  }
  return fresh;
}
