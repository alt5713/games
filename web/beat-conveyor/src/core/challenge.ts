/**
 * 일일 도전 레벨: 날짜(로컬 YYYY-MM-DD)로 정해지는 결정적 레벨. 모든 플레이어가 같은 날 같은 레벨을 받는다.
 * 하루 1번 클리어 보상, 연속 도전 기록. 생성기는 솔버로 풀리는지 검증한다.
 */
import { getArt } from '../data/arts';
import { applyOps, type ArtOp, type BgPattern } from './artops';
import { generateLevel } from './generator';
import type { LevelData } from './level';
import { createRng, randInt } from './rng';
import type { SaveData } from './save';

const POOL = ['note', 'heart', 'star', 'mic', 'headphones', 'mascot', 'crown', 'wand', 'cassette', 'trophy', 'drum', 'vinyl', 'speaker', 'ticket', 'piano', 'moon', 'gear', 'bulb', 'wave', 'bolt', 'metronome'];
const PATTERNS: BgPattern[] = ['stripes', 'checker', 'diagonal', 'rings'];
export const CHALLENGE_REWARD = 30;
/** 일일 도전 레벨의 인덱스 (진행 저장과 겹치지 않도록 별도 범위) */
export const CHALLENGE_INDEX = 9000;

export function dateSeed(date: string): number {
  let h = 2166136261;
  for (const ch of date) {
    h ^= ch.charCodeAt(0);
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h;
}

export function challengeLevel(date: string): LevelData {
  const rng = createRng(dateSeed(date));
  const artKey = POOL[randInt(rng, 0, POOL.length - 1)];
  const art = getArt(artKey);
  const ops: ArtOp[] = [];
  if (rng() < 0.5) ops.push({ op: 'mirror' });
  ops.push({ op: 'pad', w: 16, h: 16 });
  const withBg = rng() < 0.6;
  if (withBg) ops.push({ op: 'background', pattern: PATTERNS[randInt(rng, 0, PATTERNS.length - 1)], colors: [String(randInt(rng, 5, 7)), String(randInt(rng, 0, 1))] });
  const grid = applyOps(art.rows, ops);
  const level = generateLevel({
    id: `D${date.replace(/-/g, '')}`,
    index: CHALLENGE_INDEX,
    name: { ko: `일일 도전 · ${art.name.ko}`, en: `Daily Challenge · ${art.name.en}` },
    art: artKey,
    grid,
    lanes: 3,
    beltCapacity: 5,
    slots: 5,
    chunk: [8, 14],
    noise: 0.3,
    stepMs: 80,
    difficulty: withBg ? 6 : 4,
    seed: dateSeed(date) % 100000,
    track: ['studio', 'gear-groove', 'night-shift', 'spark-line'][randInt(rng, 0, 3)],
  });
  return level;
}

function dayNumber(date: string): number {
  const [y, m, d] = date.split('-').map(Number);
  return Math.round(Date.UTC(y, m - 1, d) / 86_400_000);
}

export interface ChallengeClear {
  reward: number;
  streak: number;
  firstToday: boolean;
}

/** 일일 도전 클리어 반영. 같은 날 두 번째부터는 보상 없음, 시계를 되돌려도 보상 없음. */
export function applyChallengeClear(save: SaveData, date: string): ChallengeClear {
  const c = save.challenge;
  if (c.lastDate === date || (c.lastDate && dayNumber(date) < dayNumber(c.lastDate))) return { reward: 0, streak: c.streak, firstToday: false };
  const streak = c.lastDate && dayNumber(date) - dayNumber(c.lastDate) === 1 ? c.streak + 1 : 1;
  save.challenge = { lastDate: date, streak, total: c.total + 1 };
  save.stars += CHALLENGE_REWARD;
  return { reward: CHALLENGE_REWARD, streak, firstToday: true };
}

export function challengeDoneToday(save: SaveData, date: string): boolean {
  return save.challenge.lastDate === date;
}
