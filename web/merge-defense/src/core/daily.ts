/**
 * Daily login reward: once per local calendar day, a 7-day cycle of star shards.
 * Missing a day restarts the cycle. Moving the device clock backwards never
 * allows a second claim (the last claim day must be strictly in the past).
 */
export const DAILY_REWARDS = [10, 15, 20, 25, 30, 40, 60] as const;

export interface DailyState {
  /** Local date of the last claim, YYYY-MM-DD. */
  lastClaim: string | null;
  /** Day of the current cycle that was last claimed (1..7), 0 = never. */
  streak: number;
  bestStreak: number;
  claims: number;
}

export function defaultDaily(): DailyState {
  return { lastClaim: null, streak: 0, bestStreak: 0, claims: 0 };
}

const pad = (n: number) => String(n).padStart(2, '0');

/** Local calendar day key. */
export function dayKey(d: Date): string {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

export function isDayKey(s: unknown): s is string {
  return typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(`${s}T00:00:00Z`));
}

/** Whole days from a to b (b - a), using the keys as UTC dates so DST never matters. */
export function dayDiff(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86_400_000);
}

export interface DailyStatus {
  canClaim: boolean;
  /** Cycle day the next claim would be (1..7). */
  day: number;
  reward: number;
}

export function dailyStatus(s: DailyState, today: string): DailyStatus {
  if (!s.lastClaim || !isDayKey(s.lastClaim)) return { canClaim: true, day: 1, reward: DAILY_REWARDS[0] };
  const diff = dayDiff(s.lastClaim, today);
  if (diff <= 0) {
    const day = Math.max(1, s.streak);
    return { canClaim: false, day, reward: DAILY_REWARDS[day - 1] };
  }
  const day = diff === 1 ? (s.streak % DAILY_REWARDS.length) + 1 : 1;
  return { canClaim: true, day, reward: DAILY_REWARDS[day - 1] };
}

/** Claim today's reward. Returns shards granted, or 0 if already claimed. */
export function claimDaily(s: DailyState, today: string): number {
  const st = dailyStatus(s, today);
  if (!st.canClaim) return 0;
  s.lastClaim = today;
  s.streak = st.day;
  s.bestStreak = Math.max(s.bestStreak, st.day);
  s.claims++;
  return st.reward;
}
