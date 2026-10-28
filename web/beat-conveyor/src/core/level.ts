import { Board } from './board';
import { pathLength, type Tunnel } from './conveyor';
import { PALETTE } from './palette';

export const LEVEL_SCHEMA_VERSION = 1;

/** 음표 로봇 한 대: 색(c)과 탄수(a). */
export interface RobotSpec {
  c: number;
  a: number;
}

export interface LocalizedText {
  ko: string;
  en: string;
}

/** 레벨 JSON 스키마 (src/data/level.schema.json 과 동일한 구조). */
export interface LevelData {
  schemaVersion: number;
  id: string;
  index: number;
  name: LocalizedText;
  /** 원본 픽셀아트 키 */
  art: string;
  width: number;
  height: number;
  /** 행 문자열 배열. '.' = 빈 칸, '0'~'b' = 팔레트 색 */
  grid: string[];
  /** 대기열 레인. 각 레인의 0번이 맨 앞(탭 가능) */
  lanes: RobotSpec[][];
  /** 대기 슬롯 수 (기본 5) */
  slots: number;
  /** 동시에 컨베이어 위에 있을 수 있는 로봇 수 */
  beltCapacity: number;
  /** 컨베이어 한 칸 이동 시간(ms) */
  stepMs: number;
  /** 1(쉬움) ~ 10(어려움) */
  difficulty: number;
  /** (선택) 월드 2 장치: 앰프 블록 = 두 번 맞아야 깨지는 칸 인덱스(y*width+x) */
  amps?: number[];
  /** (선택) 월드 2 장치: 방음 터널 = 사격 불가 경로 구간 [시작 칸, 길이] */
  tunnels?: Tunnel[];
  /** (선택) 배경 트랙 ID (game/tracks.ts). 없으면 월드 1 기본 트랙 */
  track?: string;
}

export function totalAmmoByColor(level: Pick<LevelData, 'lanes'>): number[] {
  const out = new Array(PALETTE.length).fill(0);
  for (const lane of level.lanes) for (const r of lane) out[r.c] += r.a;
  return out;
}

/** 스키마 + 밸런스(색별 탄수 합 == 블록 수) 검증. 오류 메시지 배열(빈 배열이면 통과). */
export function validateLevel(level: unknown): string[] {
  const errs: string[] = [];
  const l = level as Partial<LevelData>;
  if (typeof level !== 'object' || level === null) return ['level must be an object'];
  if (l.schemaVersion !== LEVEL_SCHEMA_VERSION) errs.push(`schemaVersion must be ${LEVEL_SCHEMA_VERSION}`);
  if (typeof l.id !== 'string' || !l.id) errs.push('id required');
  if (!Number.isInteger(l.index) || (l.index as number) < 0) errs.push('index must be a non-negative integer');
  if (!l.name || typeof l.name.ko !== 'string' || typeof l.name.en !== 'string') errs.push('name.ko/name.en required');
  if (typeof l.art !== 'string') errs.push('art required');
  if (!Number.isInteger(l.width) || (l.width as number) < 4 || (l.width as number) > 32) errs.push('width must be 4..32');
  if (!Number.isInteger(l.height) || (l.height as number) < 4 || (l.height as number) > 32) errs.push('height must be 4..32');
  if (!Array.isArray(l.grid) || l.grid.length !== l.height) errs.push('grid must have `height` rows');
  if (!Array.isArray(l.lanes) || l.lanes.length < 1 || l.lanes.length > 5) errs.push('lanes must have 1..5 lanes');
  if (!Number.isInteger(l.slots) || (l.slots as number) < 1 || (l.slots as number) > 8) errs.push('slots must be 1..8');
  if (!Number.isInteger(l.beltCapacity) || (l.beltCapacity as number) < 1) errs.push('beltCapacity must be >= 1');
  if (typeof l.stepMs !== 'number' || l.stepMs < 20) errs.push('stepMs must be >= 20');
  if (!Number.isInteger(l.difficulty) || (l.difficulty as number) < 1 || (l.difficulty as number) > 10) errs.push('difficulty must be 1..10');
  if (errs.length) return errs;

  if (l.amps !== undefined && (!Array.isArray(l.amps) || l.amps.some((i) => !Number.isInteger(i)))) errs.push('amps must be an integer array');
  if (l.tunnels !== undefined) {
    const P = pathLength(l.width as number, l.height as number);
    if (!Array.isArray(l.tunnels) || l.tunnels.some((t) => !Array.isArray(t) || t.length !== 2 || !Number.isInteger(t[0]) || !Number.isInteger(t[1]) || t[0] < 0 || t[0] >= P || t[1] < 1 || t[1] >= P / 2))
      errs.push('tunnels must be [start, length] with 0 <= start < path length and 1 <= length < half the path');
  }
  if (l.track !== undefined && typeof l.track !== 'string') errs.push('track must be a string');
  if (errs.length) return errs;

  let board: Board;
  try {
    board = Board.fromGrid(l.grid as string[], l.amps ?? []);
  } catch (e) {
    return [(e as Error).message];
  }
  if (board.width !== l.width) errs.push('grid row length must equal width');
  if (board.remaining === 0) errs.push('grid has no blocks');
  for (const lane of l.lanes as RobotSpec[][]) {
    for (const r of lane) {
      if (!Number.isInteger(r.c) || r.c < 0 || r.c >= PALETTE.length) errs.push(`robot color out of range: ${r.c}`);
      if (!Number.isInteger(r.a) || r.a < 1) errs.push(`robot ammo must be >= 1: ${r.a}`);
    }
  }
  if (errs.length) return errs;
  const ammo = totalAmmoByColor(l as LevelData);
  const counts = board.colorCounts();
  for (let c = 0; c < PALETTE.length; c++) {
    if (ammo[c] !== counts[c]) errs.push(`color ${c}: ammo ${ammo[c]} != blocks ${counts[c]}`);
  }
  return errs;
}
