export const SIZE = 4;
export const CELLS = SIZE * SIZE;

export const STAR_KINDS = ['dew', 'crescent', 'meteor', 'twin', 'polaris'] as const;
export type StarKind = (typeof STAR_KINDS)[number];

export type Cell = StarKind | null;
export type Board = Cell[];

export type PatternType = 'line' | 'cluster' | 'ring';

export interface Pattern {
  type: PatternType;
  kind: StarKind;
  cells: number[];
}

export interface ScoredPattern extends Pattern {
  points: number;
  mult: number;
  repeats: number;
  score: number;
}

export interface ShakeScore {
  total: number;
  patterns: ScoredPattern[];
}

export type ViewMode = 'wide' | 'deep';

export const THREAD_IDS = [
  'polaris_pin',
  'yarn',
  'dew_jar',
  'meteor_needle',
  'fog_eraser',
  'twin_mirror',
  'crescent_scythe',
  'sketch',
  'firefly_lamp',
  'milky_ribbon',
  'dawn_clock',
  'stardust_pouch',
  'ring_compass',
  'quiet_scope',
  'promise_star',
] as const;
export type ThreadId = (typeof THREAD_IDS)[number];

export const JOURNAL_IDS = ['calm', 'long_night', 'dew_rain', 'one_needle'] as const;
export type JournalId = (typeof JOURNAL_IDS)[number];

export function rowOf(i: number): number {
  return Math.floor(i / SIZE);
}

export function colOf(i: number): number {
  return i % SIZE;
}

export function idx(r: number, c: number): number {
  return r * SIZE + c;
}
