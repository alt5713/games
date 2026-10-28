/**
 * Long-term progress: the first-time guide, play stats and the eight goals.
 * Saved as JSON in a player dynamic property:
 * {"v":1,"guide":bool,"absorbed":n,"sky":bool,"nether":bool,"goals":[id,...],"trophy":bool}
 * Rewards are cosmetic only (a trophy item and a golden sparkle trail).
 */
import { MAX_LEVEL, type Upgrades } from "./upgrades";

export interface Progress {
  /** The 3-step guide was shown (or skipped). */
  guide: boolean;
  /** Things vacuumed in total (items + blocks). */
  absorbed: number;
  /** Cleaned at Y 100 or higher. */
  sky: boolean;
  /** Cleaned in the Nether. */
  nether: boolean;
  /** Goals reached, in the order they were reached. */
  goals: readonly GoalId[];
  /** Codex-complete trophy handed out. */
  trophy: boolean;
}

export const emptyProgress = (): Progress => ({
  guide: false,
  absorbed: 0,
  sky: false,
  nether: false,
  goals: [],
  trophy: false,
});

export const SKY_Y = 100;

/** Everything goals look at, gathered from progress, codex and upgrades. */
export interface Stats {
  absorbed: number;
  shardsFound: number;
  kindsFound: number;
  upgrades: Upgrades;
  sky: boolean;
  nether: boolean;
}

export const GOAL_IDS = [
  "first_clean",
  "tidy_500",
  "first_shard",
  "first_upgrade",
  "sky_clean",
  "nether_clean",
  "codex_half",
  "max_level",
] as const;
export type GoalId = (typeof GOAL_IDS)[number];

export interface Goal {
  id: GoalId;
  /** Progress toward the goal as [current, target] (current is capped at target). */
  progress(s: Stats): [number, number];
}

const flag = (b: boolean): number => (b ? 1 : 0);

export const GOALS: Readonly<Record<GoalId, Goal>> = {
  first_clean: { id: "first_clean", progress: (s) => [Math.min(s.absorbed, 1), 1] },
  tidy_500: { id: "tidy_500", progress: (s) => [Math.min(s.absorbed, 500), 500] },
  first_shard: { id: "first_shard", progress: (s) => [Math.min(s.shardsFound, 1), 1] },
  first_upgrade: {
    id: "first_upgrade",
    progress: (s) => [Math.min(s.upgrades.range + s.upgrades.capacity, 1), 1],
  },
  sky_clean: { id: "sky_clean", progress: (s) => [flag(s.sky), 1] },
  nether_clean: { id: "nether_clean", progress: (s) => [flag(s.nether), 1] },
  codex_half: { id: "codex_half", progress: (s) => [Math.min(s.kindsFound, 4), 4] },
  max_level: {
    id: "max_level",
    progress: (s) => [Math.max(s.upgrades.range, s.upgrades.capacity), MAX_LEVEL],
  },
};

export const isReached = (id: GoalId, s: Stats): boolean => {
  const [cur, target] = GOALS[id].progress(s);
  return cur >= target;
};

/** Goals newly reached with these stats; the saved list never shrinks. */
export function newGoals(p: Progress, s: Stats): GoalId[] {
  return GOAL_IDS.filter((id) => !p.goals.includes(id) && isReached(id, s));
}

export const allGoalsDone = (p: Progress): boolean => GOAL_IDS.every((id) => p.goals.includes(id));

/** Records one vacuum use. */
export function recordUse(p: Progress, absorbed: number, y: number, inNether: boolean): Progress {
  if (absorbed <= 0) return p;
  return {
    ...p,
    absorbed: Math.min(Number.MAX_SAFE_INTEGER, p.absorbed + Math.floor(absorbed)),
    sky: p.sky || y >= SKY_Y,
    nether: p.nether || inNether,
  };
}

export function serializeProgress(p: Progress): string {
  return JSON.stringify({ v: 1, ...p });
}

export function deserializeProgress(raw: unknown): Progress {
  const d = emptyProgress();
  if (typeof raw !== "string") return d;
  let o: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== "object" || parsed === null) return d;
    o = parsed as Record<string, unknown>;
  } catch {
    return d;
  }
  const bool = (k: string) => o[k] === true;
  const goals = Array.isArray(o.goals)
    ? GOAL_IDS.filter((id) => (o.goals as unknown[]).includes(id))
    : [];
  return {
    guide: bool("guide"),
    absorbed:
      typeof o.absorbed === "number" && Number.isSafeInteger(o.absorbed) && o.absorbed > 0
        ? o.absorbed
        : 0,
    sky: bool("sky"),
    nether: bool("nether"),
    goals,
    trophy: bool("trophy"),
  };
}
