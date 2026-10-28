/**
 * 박자 판정 (순수 로직). 로봇을 출발시키는 탭이 박자에 얼마나 맞았는지 판정하고 콤보·정확도·등급(★1~3)을 계산한다.
 *
 * 시간은 모두 performance.now() 기준 ms. 오디오 쪽은 BeatGrid.t0(0번 박자가 '스피커에서 나간' 시각)를 제공하고,
 * 판정 시에는 기기 출력 지연(systemLatencyMs)과 사용자 보정값(userOffsetMs)을 더해 '귀에 들린' 박자와 비교한다.
 * 판정은 엔진 규칙(탄수 = 블록 수 밸런스)에 영향을 주지 않는다. 점수·콤보·등급에만 쓰인다.
 */

export type Judgement = 'perfect' | 'great' | 'good' | 'miss';

/** 판정 창 (|오차| ms 이하) */
export const WINDOWS = { perfect: 55, great: 105, good: 160 } as const;

/** 판정별 정확도 가중치 */
export const ACCURACY_WEIGHT: Record<Judgement, number> = { perfect: 1, great: 0.75, good: 0.4, miss: 0 };

/** 등급 기준: ★2 / ★3 에 필요한 정확도 (★3 은 이어하기 없이) */
export const RATING_THRESHOLDS = { two: 0.45, three: 0.72 } as const;

export interface BeatGrid {
  bpm: number;
  /** 0번 박자 시각 (ms, performance.now 기준, 출력 지연 미포함) */
  t0: number;
}

export function beatLengthMs(bpm: number): number {
  return 60_000 / bpm;
}

/** 지연 보정을 적용한 '들리는' 박자 기준 시각 */
export function perceivedT0(grid: BeatGrid, systemLatencyMs: number, userOffsetMs: number): number {
  return grid.t0 + systemLatencyMs + userOffsetMs;
}

/** 시각 t 에 가장 가까운 박자와 부호 있는 오차(ms, +면 늦게 탭). */
export function nearestBeat(grid: BeatGrid, t: number): { beat: number; offsetMs: number } {
  const len = beatLengthMs(grid.bpm);
  const beat = Math.round((t - grid.t0) / len) || 0; // -0 방지
  return { beat, offsetMs: t - (grid.t0 + beat * len) };
}

/** 0..1 박자 진행도 (0 = 박자 순간) */
export function beatPhase(grid: BeatGrid, t: number): number {
  const len = beatLengthMs(grid.bpm);
  const p = ((t - grid.t0) / len) % 1;
  return p < 0 ? p + 1 : p;
}

export function judge(offsetMs: number): Judgement {
  const a = Math.abs(offsetMs);
  if (a <= WINDOWS.perfect) return 'perfect';
  if (a <= WINDOWS.great) return 'great';
  if (a <= WINDOWS.good) return 'good';
  return 'miss';
}

export interface JudgedTap {
  judgement: Judgement;
  offsetMs: number;
  beat: number;
  combo: number;
}

/** 한 판 동안의 판정 누적. */
export class RhythmTracker {
  readonly counts: Record<Judgement, number> = { perfect: 0, great: 0, good: 0, miss: 0 };
  combo = 0;
  maxCombo = 0;
  private lastBeat = Number.NEGATIVE_INFINITY;

  /**
   * 탭 판정. 같은 박자에 두 번 이상 탭하면 두 번째부터는 'miss' 처리(연타로 판정을 버는 것 방지).
   * @param tapMs 입력 이벤트 시각 (event.timeStamp, performance.now 기준)
   */
  judgeTap(grid: BeatGrid, tapMs: number, systemLatencyMs = 0, userOffsetMs = 0): JudgedTap {
    const g = { bpm: grid.bpm, t0: perceivedT0(grid, systemLatencyMs, userOffsetMs) };
    const { beat, offsetMs } = nearestBeat(g, tapMs);
    let j = judge(offsetMs);
    if (beat === this.lastBeat && j !== 'miss') j = 'miss';
    if (j !== 'miss') this.lastBeat = beat;
    return { ...this.record(j), offsetMs, beat };
  }

  record(j: Judgement): { judgement: Judgement; combo: number } {
    this.counts[j]++;
    if (j === 'miss') this.combo = 0;
    else {
      this.combo++;
      this.maxCombo = Math.max(this.maxCombo, this.combo);
    }
    return { judgement: j, combo: this.combo };
  }

  get total(): number {
    return this.counts.perfect + this.counts.great + this.counts.good + this.counts.miss;
  }

  /** 0..1 정확도. 탭이 없으면 0. */
  get accuracy(): number {
    const n = this.total;
    if (!n) return 0;
    let s = 0;
    for (const k of Object.keys(this.counts) as Judgement[]) s += this.counts[k] * ACCURACY_WEIGHT[k];
    return s / n;
  }
}

/** 클리어 등급 ★1~3. */
export function rating(accuracy: number, continues: number): 1 | 2 | 3 {
  if (accuracy >= RATING_THRESHOLDS.three && continues === 0) return 3;
  if (accuracy >= RATING_THRESHOLDS.two) return 2;
  return 1;
}

// ---- 오디오 지연 자동 보정 ----

export const CALIBRATION_MIN_TAPS = 5;
export const OFFSET_LIMIT_MS = 250;

/**
 * 보정용 탭들로 사용자 오프셋을 추정한다: 각 탭과 가장 가까운 (지연 포함) 박자의 차이의 중앙값.
 * 박자 길이의 40% 를 넘게 벗어난 탭은 버린다. 유효 탭이 부족하면 null.
 */
export function calibrateOffset(grid: BeatGrid, taps: number[], systemLatencyMs: number): number | null {
  const g = { bpm: grid.bpm, t0: grid.t0 + systemLatencyMs };
  const lim = beatLengthMs(grid.bpm) * 0.4;
  const diffs = taps.map((t) => nearestBeat(g, t).offsetMs).filter((d) => Math.abs(d) <= lim).sort((a, b) => a - b);
  if (diffs.length < CALIBRATION_MIN_TAPS) return null;
  const mid = diffs.length >> 1;
  const median = diffs.length % 2 ? diffs[mid] : (diffs[mid - 1] + diffs[mid]) / 2;
  return Math.max(-OFFSET_LIMIT_MS, Math.min(OFFSET_LIMIT_MS, Math.round(median)));
}
