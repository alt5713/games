/**
 * 아이들 요소 '연습실': 앱을 꺼 둔 동안에도 별조각이 쌓인다.
 *
 * 시간 조작 방지(기본):
 * - 지금까지 본 가장 늦은 벽시계 시각(lastSeenAt)을 저장한다. 현재 시각이 그보다 (허용 오차 이상) 과거면
 *   '시계를 되돌렸다'고 보고 보상을 주지 않으며, 실제 시간이 다시 그 시각을 지날 때까지 적립이 멈춘다.
 *   → 시계를 앞으로 돌려 한 번 받고 되돌리면, 앞당긴 만큼 적립이 멈추므로 이득이 없다.
 * - 앞으로 돌리는 조작은 오프라인만으로 막을 수 없으므로 최대 적립 시간(cap)으로 이득을 제한한다.
 * - 앱이 켜져 있는 동안은 벽시계 대신 단조 시계(performance.now) 차이로 적립한다.
 * 서버 시간 검증은 백엔드가 생기면 추가 (README 'Open questions').
 */

export interface IdleState {
  level: number;
  /** 아직 받지 않은 별조각 (소수 포함) */
  stored: number;
  /** 마지막으로 적립을 계산한 벽시계 시각 (ms) */
  lastTickAt: number;
  /** 지금까지 관측한 가장 늦은 벽시계 시각 (ms) */
  lastSeenAt: number;
}

export const IDLE_MAX_LEVEL = 10;
/** NTP 보정 등 정상적인 시계 흔들림 허용치 */
export const CLOCK_TOLERANCE_MS = 5 * 60 * 1000;
const HOUR = 3600 * 1000;

export function newIdleState(now: number): IdleState {
  return { level: 1, stored: 0, lastTickAt: now, lastSeenAt: now };
}

/** 시간당 기본 적립량 */
export function baseRate(level: number): number {
  const l = Math.max(1, Math.min(IDLE_MAX_LEVEL, Math.floor(level)));
  return Math.round(20 * 1.25 ** (l - 1));
}

/** 최고 생존 시간 보너스 (5분 완주 시 +50%) */
export function ratePerHour(level: number, bestTimeSec: number): number {
  const bonus = 1 + Math.max(0, Math.min(300, bestTimeSec)) / 600;
  return Math.round(baseRate(level) * bonus);
}

/** 최대 적립 시간 (시간) */
export function capHours(level: number): number {
  return Math.min(12, 3 + Math.max(1, Math.floor(level)));
}

export function capAmount(level: number, bestTimeSec: number): number {
  return ratePerHour(level, bestTimeSec) * capHours(level);
}

export function upgradeCost(level: number): number | null {
  if (level >= IDLE_MAX_LEVEL) return null;
  return Math.round(80 * 1.6 ** (level - 1));
}

export type ClockCheck = 'ok' | 'backward';

export interface AccrueResult {
  gained: number;
  clock: ClockCheck;
}

/** 오프라인 적립 (앱 시작/복귀 시). state 를 직접 갱신한다. */
export function accrueOffline(s: IdleState, now: number, bestTimeSec: number): AccrueResult {
  if (!Number.isFinite(now)) return { gained: 0, clock: 'ok' };
  if (now < s.lastSeenAt - CLOCK_TOLERANCE_MS) {
    // 시계가 과거로 갔다: 적립 없음. lastTickAt 은 그대로 두어 실제 시간이 따라잡을 때까지 멈춘다.
    return { gained: 0, clock: 'backward' };
  }
  const elapsed = Math.max(0, now - s.lastTickAt);
  s.lastSeenAt = Math.max(s.lastSeenAt, now);
  s.lastTickAt = Math.max(s.lastTickAt, now);
  return { gained: addHours(s, elapsed / HOUR, bestTimeSec), clock: 'ok' };
}

/** 앱이 켜져 있는 동안의 적립: 단조 시계 경과(ms)만 믿는다. */
export function accrueOnline(s: IdleState, monoElapsedMs: number, wallNow: number, bestTimeSec: number): number {
  const mono = Math.max(0, Math.min(monoElapsedMs, HOUR));
  const gained = addHours(s, mono / HOUR, bestTimeSec);
  if (Number.isFinite(wallNow)) {
    // '이미 지급한 시점'은 단조 경과만큼은 반드시 앞으로 간다. 켜 둔 채 시계를 되돌려도 뒤로 가지 않으므로,
    // 나중에 시계를 바로잡았을 때 같은 시간이 오프라인으로 한 번 더 지급되지 않는다.
    // 시계를 앞으로 돌리면 그 시각으로 건너뛰어(추가 지급 없이) 이후 오프라인 계산에서도 이득이 없다.
    s.lastTickAt = Math.max(s.lastTickAt + mono, wallNow);
    s.lastSeenAt = Math.max(s.lastSeenAt, wallNow, s.lastTickAt);
  }
  return gained;
}

function addHours(s: IdleState, hours: number, bestTimeSec: number): number {
  const cap = capAmount(s.level, bestTimeSec);
  const before = s.stored;
  s.stored = Math.min(cap, s.stored + hours * ratePerHour(s.level, bestTimeSec));
  return Math.max(0, s.stored - before);
}

/** 쌓인 별조각을 정수만큼 꺼낸다. multiplier 2 = 보상형 광고 2배. */
export function claim(s: IdleState, multiplier = 1): number {
  const whole = Math.floor(s.stored);
  s.stored -= whole;
  return whole * Math.max(1, Math.min(2, Math.floor(multiplier)));
}

/** 연습실 확장. 비용을 낼 수 있으면 레벨을 올리고 지불한 비용을 반환, 아니면 null. */
export function upgrade(s: IdleState, wallet: number): number | null {
  const cost = upgradeCost(s.level);
  if (cost === null || wallet < cost) return null;
  s.level++;
  return cost;
}
