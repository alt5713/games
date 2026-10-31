/** Meta progression: best score, visit streak, today's garden records, constellation codex. */
import type { GameState } from './game';
import type { SaveData } from './save';

/** Today's garden follows Korea Standard Time (UTC+9) so everyone shares the same day. */
export const DAY_OFFSET_MINUTES = 9 * 60;

export function dateKeyOf(nowMs: number, offsetMinutes = DAY_OFFSET_MINUTES): string {
  const d = new Date(nowMs + offsetMinutes * 60_000);
  return d.toISOString().slice(0, 10);
}

export function addDays(key: string, days: number): string {
  const d = new Date(`${key}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Counts a visit (a finished round) on `today`. Consecutive days extend the streak. */
export function recordVisit(s: SaveData, today: string): void {
  const last = s.streak.last;
  if (last === today) return;
  s.streak.count = last && addDays(last, 1) === today ? s.streak.count + 1 : 1;
  s.streak.last = today;
}

/** The streak shown on the menu: broken streaks read as 0. */
export function liveStreak(s: SaveData, today: string): number {
  const last = s.streak.last;
  if (!last) return 0;
  return last === today || addDays(last, 1) === today ? s.streak.count : 0;
}

export interface RoundRecord {
  newBest: boolean;
  best: number;
  /** Codex ids bloomed for the first time ever this round. */
  firstCodex: string[];
}

/** What an earlier record of the same (continued) round already counted. */
export interface RecordedSnapshot {
  score: number;
  codex: Record<string, number>;
}

/**
 * Writes a finished round into the save. When `already` is given the round was
 * continued after a first night end: only the new score and constellations are added
 * and the play is not counted twice.
 */
export function recordRound(s: SaveData, g: GameState, today: string, dailyKey?: string, already?: RecordedSnapshot): RoundRecord {
  if (!already) s.games++;
  s.totalScore += g.score - (already?.score ?? 0);
  recordVisit(s, today);
  const firstCodex: string[] = [];
  for (const [id, total] of Object.entries(g.bloomedCodex)) {
    const n = total - (already?.codex[id] ?? 0);
    if (n <= 0) continue;
    if (!s.codex[id]) firstCodex.push(id);
    s.codex[id] = (s.codex[id] ?? 0) + n;
  }
  let newBest = false;
  let best: number;
  if (g.mode === 'daily' && dailyKey) {
    const rec = s.daily[dailyKey] ?? { best: 0, plays: 0 };
    if (!already) rec.plays++;
    if (g.score > rec.best) {
      newBest = rec.best > 0 || g.score > 0;
      rec.best = g.score;
    }
    s.daily[dailyKey] = rec;
    best = rec.best;
    pruneDaily(s, dailyKey);
  } else {
    if (g.score > s.best) {
      newBest = true;
      s.best = g.score;
    }
    best = s.best;
  }
  return { newBest, best, firstCodex };
}

export function pruneDaily(s: SaveData, today: string, keepDays = 60): void {
  const cutoff = addDays(today, -keepDays);
  for (const k of Object.keys(s.daily)) if (k < cutoff) delete s.daily[k];
}

export const CODEX_IDS: readonly string[] = [1, 2, 3, 4, 5].flatMap((c) => [1, 2, 3, 4].map((t) => `c${c}-t${t}`));

export function codexProgress(s: SaveData): { found: number; total: number } {
  return { found: CODEX_IDS.filter((id) => (s.codex[id] ?? 0) > 0).length, total: CODEX_IDS.length };
}
