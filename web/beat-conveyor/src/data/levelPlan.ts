/**
 * 40레벨 난이도 곡선. 각 항목은 원본 아트 + 변형 연산 + 난이도 파라미터.
 * 1~8: 16x16 · 레인 2 · 섞기 없음 → 9~16: 레인 3 · 약간 섞기 → 17~24: 배경 채움 →
 * 25~32: 테두리 20x20 · 레인 4 → 33~39: 2배 확대(최대 32x32) → 40: 피날레 '스타 무대' 32x32.
 */
import type { ArtOp } from '../core/artops';
import type { LocalizedText } from '../core/level';

export interface LevelPlanEntry {
  art: string;
  ops: ArtOp[];
  suffix?: LocalizedText;
  /** 밸런스 미세 조정 (봇 시뮬 결과로 정함, README '밸런스') */
  tune?: { noise?: number; chunk?: [number, number] };
}

const P16: ArtOp = { op: 'pad', w: 16, h: 16 };
const P18: ArtOp = { op: 'pad', w: 18, h: 18 };
const NEON: LocalizedText = { ko: '네온', en: 'Neon' };
const ENCORE: LocalizedText = { ko: '앙코르', en: 'Encore' };
const STAGE: LocalizedText = { ko: '무대 조명', en: 'Stage Lights' };
const BIG: LocalizedText = { ko: '빅 스크린', en: 'Big Screen' };

export const LEVEL_PLAN: LevelPlanEntry[] = [
  // 1-8 입문
  { art: 'note', ops: [P16] },
  { art: 'heart', ops: [P16] },
  { art: 'star', ops: [P16] },
  { art: 'mic', ops: [P16] },
  { art: 'headphones', ops: [P16] },
  { art: 'mascot', ops: [P16] },
  { art: 'crown', ops: [P16] },
  { art: 'wand', ops: [P16] },
  // 9-16 레인 3
  { art: 'cassette', ops: [P16] },
  { art: 'trophy', ops: [P16] },
  { art: 'drum', ops: [P16] },
  { art: 'vinyl', ops: [P16] },
  { art: 'speaker', ops: [P16] },
  { art: 'ticket', ops: [P16] },
  { art: 'piano', ops: [P16] },
  { art: 'moon', ops: [P16, { op: 'background', pattern: 'diagonal', colors: ['6', '7'] }] },
  // 17-24 배경 채움
  { art: 'heart', ops: [{ op: 'recolor', map: { '8': '5', '0': '6' } }, P16, { op: 'background', pattern: 'stripes', colors: ['7', '8'] }], suffix: NEON },
  { art: 'note', ops: [{ op: 'mirror' }, { op: 'recolor', map: { '7': '2' } }, P16, { op: 'background', pattern: 'checker', colors: ['6', '7'] }], suffix: ENCORE },
  { art: 'star', ops: [P16, { op: 'background', pattern: 'rings', colors: ['6', '7'] }], suffix: STAGE },
  { art: 'mic', ops: [P16, { op: 'background', pattern: 'stripes', colors: ['8', '7'] }], suffix: STAGE },
  { art: 'headphones', ops: [{ op: 'recolor', map: { '6': '3', '5': '4', '0': '1', '8': '2' } }, P16, { op: 'background', pattern: 'checker', colors: ['7', '6'] }], suffix: NEON },
  { art: 'crown', ops: [P16, { op: 'background', pattern: 'rings', colors: ['0', '8'] }], suffix: STAGE },
  { art: 'mascot', ops: [{ op: 'mirror' }, P16, { op: 'background', pattern: 'diagonal', colors: ['5', '4'] }], suffix: ENCORE },
  { art: 'wand', ops: [{ op: 'recolor', map: { '5': '8', '4': '2' } }, P16, { op: 'background', pattern: 'stripes', colors: ['6', '7'] }], suffix: NEON },
  // 25-39 (밸런스 조정 Phase 4) 테두리 레벨(어려움)과 2배 확대 레벨(쉬움)을 번갈아 배치해 난이도 급등/급락을 완화
  { art: 'cassette', ops: [P18, { op: 'background', pattern: 'checker', colors: ['7', '6'] }, { op: 'frame', colors: ['2', '1'] }], suffix: STAGE , tune: { noise: 0.05, chunk: [6, 10] } },
  { art: 'note', ops: [P16, { op: 'scale2' }], suffix: BIG },
  { art: 'trophy', ops: [P18, { op: 'background', pattern: 'rings', colors: ['6', '7'] }, { op: 'frame', colors: ['0', '8'] }], suffix: STAGE },
  { art: 'heart', ops: [P16, { op: 'scale2' }], suffix: BIG },
  { art: 'drum', ops: [{ op: 'mirror' }, P18, { op: 'background', pattern: 'diagonal', colors: ['5', '6'] }, { op: 'frame', colors: ['2', '9'] }], suffix: ENCORE , tune: { noise: 0.05 } },
  { art: 'mascot', ops: [P16, { op: 'scale2' }], suffix: BIG },
  { art: 'vinyl', ops: [P18, { op: 'background', pattern: 'stripes', colors: ['8', '7'] }, { op: 'frame', colors: ['2', '1'] }], suffix: NEON },
  { art: 'star', ops: [P16, { op: 'scale2' }], suffix: BIG },
  { art: 'speaker', ops: [{ op: 'recolor', map: { 'b': '7', '6': '0', '5': '8' } }, P18, { op: 'background', pattern: 'checker', colors: ['5', '6'] }, { op: 'frame', colors: ['2', '3'] }], suffix: NEON , tune: { noise: 0.15, chunk: [5, 9] } },
  { art: 'headphones', ops: [{ op: 'pad', w: 16, h: 12 }, { op: 'background', pattern: 'stripes', colors: ['7', '6'] }, { op: 'scale2' }], suffix: BIG },
  { art: 'ticket', ops: [P18, { op: 'background', pattern: 'rings', colors: ['6', '5'] }, { op: 'frame', colors: ['7', '2'] }], suffix: STAGE },
  { art: 'crown', ops: [{ op: 'pad', w: 16, h: 12 }, { op: 'background', pattern: 'checker', colors: ['6', '7'] }, { op: 'scale2' }], suffix: BIG },
  { art: 'piano', ops: [P18, { op: 'background', pattern: 'diagonal', colors: ['0', '8'] }, { op: 'frame', colors: ['2', '1'] }], suffix: ENCORE },
  { art: 'drum', ops: [{ op: 'pad', w: 16, h: 12 }, { op: 'background', pattern: 'rings', colors: ['7', '6'] }, { op: 'scale2' }], suffix: BIG },
  { art: 'moon', ops: [{ op: 'mirror' }, P18, { op: 'background', pattern: 'rings', colors: ['6', '7'] }, { op: 'frame', colors: ['9', '5'] }], suffix: ENCORE },
  // 40 피날레
  { art: 'starstage', ops: [] , tune: { noise: 0.15 } },
];

/** 레벨 번호(0-based)에 따른 난이도 파라미터 */
export function curve(i: number, cells: number) {
  const t = i / 39;
  const lanes = i < 8 ? 2 : i < 24 ? 3 : 4;
  const beltCapacity = i < 8 ? 5 : i < 24 ? 5 : 4;
  const chunkMax = Math.round(26 - t * 12);
  const chunkMin = Math.max(5, Math.round(16 - t * 9));
  const noise = i < 4 ? 0 : Math.min(0.45, 0.05 + t * 0.45);
  const side = Math.sqrt(cells);
  const stepMs = side <= 16 ? 85 : side <= 20 ? 70 : 50;
  const difficulty = Math.max(1, Math.min(10, 1 + Math.floor(t * 9.99)));
  return { lanes, beltCapacity, chunk: [chunkMin, chunkMax] as [number, number], noise, stepMs, difficulty };
}

// ---------------------------------------------------------------- 월드 2 '비트 공장' (41~50)

/** 장치 배치 규칙 (아트 변형 후 그리드 기준) */
export interface DeviceSpec {
  /** 이 색 문자의 블록을 앰프 블록(2타)으로 */
  ampColor?: string;
  /** 블록 n 개마다 하나를 앰프 블록으로 (행 우선 순서) */
  ampEvery?: number;
  /** 방음 터널: 면과 그 면의 구간 비율 [from, to) */
  tunnels?: { side: 'bottom' | 'right' | 'top' | 'left'; from: number; to: number }[];
}

export interface WorldPlanEntry extends LevelPlanEntry {
  devices: DeviceSpec;
  track: string;
}

const FACTORY: LocalizedText = { ko: '공장 라인', en: 'Factory Line' };
const NIGHT: LocalizedText = { ko: '야간 가동', en: 'Night Run' };
const OVERDRIVE: LocalizedText = { ko: '오버드라이브', en: 'Overdrive' };

export const WORLD2_PLAN: WorldPlanEntry[] = [
  // 41 앰프 블록 소개: 톱니 가운데 흰 링이 2타
  { art: 'gear', ops: [P16], devices: { ampColor: '9' }, track: 'gear-groove' },
  // 42 방음 터널 소개: 위쪽 가운데 절반에서는 못 쏨
  { art: 'bulb', ops: [P16], devices: { tunnels: [{ side: 'top', from: 0.25, to: 0.75 }] }, track: 'gear-groove' },
  // 43 둘 다
  { art: 'wave', ops: [P16], devices: { ampEvery: 5, tunnels: [{ side: 'left', from: 0.3, to: 0.7 }] }, track: 'gear-groove' },
  { art: 'metronome', ops: [P16], devices: { ampColor: '2', tunnels: [{ side: 'right', from: 0.0, to: 0.5 }] }, track: 'night-shift', suffix: FACTORY },
  { art: 'bolt', ops: [P16, { op: 'background', pattern: 'stripes', colors: ['6', '7'] }], devices: { ampColor: '1' }, track: 'night-shift', suffix: NIGHT },
  { art: 'gear', ops: [{ op: 'recolor', map: { '5': '0', 'b': '7' } }, P16, { op: 'background', pattern: 'rings', colors: ['6', '5'] }], devices: { ampColor: '9', tunnels: [{ side: 'bottom', from: 0.4, to: 0.8 }] }, track: 'night-shift', suffix: NIGHT },
  { art: 'bulb', ops: [P18, { op: 'background', pattern: 'checker', colors: ['7', '6'] }, { op: 'frame', colors: ['b', '9'] }], devices: { ampEvery: 7 }, track: 'night-shift', suffix: FACTORY },
  { art: 'wave', ops: [{ op: 'mirror' }, P16, { op: 'background', pattern: 'diagonal', colors: ['8', '0'] }], devices: { ampEvery: 7, tunnels: [{ side: 'right', from: 0.6, to: 0.9 }] }, track: 'spark-line', suffix: OVERDRIVE, tune: { noise: 0.1 } },
  { art: 'metronome', ops: [P16, { op: 'scale2' }], devices: { ampEvery: 5, tunnels: [{ side: 'left', from: 0.1, to: 0.5 }, { side: 'right', from: 0.5, to: 0.9 }] }, track: 'spark-line', suffix: OVERDRIVE },
  // 50 월드 2 피날레: 번개 32x32
  { art: 'bolt', ops: [P16, { op: 'scale2' }], devices: { ampColor: '2', tunnels: [{ side: 'top', from: 0.3, to: 0.7 }, { side: 'bottom', from: 0.55, to: 0.9 }, { side: 'left', from: 0.0, to: 0.4 }] }, track: 'spark-line', suffix: OVERDRIVE, tune: { noise: 0.45, chunk: [5, 9] } },
];

/** 월드 2 난이도 파라미터 (j = 0..9). 새 장치 소개 때문에 40레벨보다 살짝 쉽게 시작해 끝까지 올린다 */
export function curve2(j: number, cells: number) {
  const t = j / 9;
  const lanes = j < 3 ? 3 : 4;
  const beltCapacity = j < 3 ? 5 : 4;
  const chunk: [number, number] = [Math.round(9 - t * 3), Math.round(15 - t * 3)];
  const noise = j < 2 ? 0.05 : Math.min(0.35, 0.1 + t * 0.25);
  const side = Math.sqrt(cells);
  const stepMs = side <= 16 ? 80 : side <= 20 ? 66 : 50;
  const difficulty = Math.min(10, 6 + Math.floor(t * 4.99));
  return { lanes, beltCapacity, chunk, noise, stepMs, difficulty };
}
