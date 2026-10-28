/**
 * Progression simulator for the first play session. Uses the real rules from
 * src/core (shard rolls, costs, curves) with a few player archetypes and a
 * seeded RNG, averaged over many runs. `npm run sim` prints the README tables;
 * tests/balance.test.ts holds the balance targets.
 */
import { SHARD_IDS, type ShardId } from "../src/core/ids";
import { rollShard, type ShardContext } from "../src/core/shards";
import {
  MAX_LEVEL,
  applyUpgrade,
  baseUpgrades,
  blockRadiusFor,
  blocksPerUseFor,
  capacityFor,
  planPayment,
  radiusFor,
  upgradeCost,
  type ShardCounts,
  type Upgrades,
} from "../src/core/upgrades";
import { VACUUM_LIMITS } from "../src/core/vacuum";

export interface Archetype {
  id: string;
  label: string;
  /** Seconds between vacuum uses. */
  every: number;
  /** Things absorbed per use (items + blocks); `blocks` = use the block rate of the current level. */
  absorbed: number | "blocks";
  /** Share of uses in each situation. */
  water: number;
  green: number;
  high: number;
}

export const ARCHETYPES: Archetype[] = [
  {
    id: "casual",
    label: "가볍게 (30초마다, 8개)",
    every: 30,
    absorbed: 8,
    water: 0.05,
    green: 0.3,
    high: 0.05,
  },
  {
    id: "active",
    label: "열심히 (8초마다, 6개)",
    every: 8,
    absorbed: 6,
    water: 0.1,
    green: 0.4,
    high: 0.1,
  },
  {
    id: "farmer",
    label: "파밍 (쿨다운마다 모래밭 흡입)",
    every: VACUUM_LIMITS.cooldownTicks / 20,
    absorbed: "blocks",
    water: 0,
    green: 0,
    high: 0,
  },
];

/** mulberry32: small seeded RNG so results are reproducible. */
export function rng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export interface Snapshot {
  minute: number;
  shards: number;
  range: number;
  capacity: number;
}

export interface RunResult {
  snapshots: Snapshot[];
  /** Minute of the first upgrade, or Infinity. */
  firstUpgrade: number;
}

/** Buys whenever affordable: the cheaper track first, range on ties. */
function buyAll(have: ShardCounts, up: Upgrades): Upgrades {
  for (;;) {
    const kind = up.range <= up.capacity ? "range" : "capacity";
    const order =
      kind === "range" ? (["range", "capacity"] as const) : (["capacity", "range"] as const);
    let bought = false;
    for (const k of order) {
      const cost = upgradeCost(up[k]);
      const plan = cost && planPayment(have, cost);
      if (!plan) continue;
      for (const [id, n] of Object.entries(plan))
        have[id as ShardId] = (have[id as ShardId] ?? 0) - (n ?? 0);
      up = applyUpgrade(up, k);
      bought = true;
      break;
    }
    if (!bought) return up;
  }
}

export function simulate(a: Archetype, minutes: number, seed: number, marks: number[]): RunResult {
  const r = rng(seed);
  const have: ShardCounts = {};
  let up = baseUpgrades();
  let lastFind = -Infinity;
  let found = 0;
  let firstUpgrade = Infinity;
  const snapshots: Snapshot[] = [];
  const stepTicks = Math.round(a.every * 20);
  const end = minutes * 1200;
  let mark = 0;
  for (let tick = 0; tick <= end; tick += stepTicks) {
    while (mark < marks.length && tick >= marks[mark]! * 1200) {
      snapshots.push({
        minute: marks[mark]!,
        shards: found,
        range: up.range,
        capacity: up.capacity,
      });
      mark++;
    }
    const absorbed = a.absorbed === "blocks" ? blocksPerUseFor(up.range) : a.absorbed;
    const high = r() < a.high;
    const ctx: ShardContext = {
      timeOfDay: tick % 24000, // a new world starts at sunrise
      y: high ? 110 : 64,
      inWater: r() < a.water,
      absorbedGreen: r() < a.green,
      absorbedSnow: false,
      dimension: "overworld",
    };
    const id = rollShard(ctx, absorbed, r, tick - lastFind);
    if (id) {
      lastFind = tick;
      found++;
      have[id] = (have[id] ?? 0) + 1;
      const before = up.range + up.capacity;
      up = buyAll(have, up);
      if (up.range + up.capacity > before && firstUpgrade === Infinity) firstUpgrade = tick / 1200;
    }
  }
  while (mark < marks.length)
    snapshots.push({
      minute: marks[mark++]!,
      shards: found,
      range: up.range,
      capacity: up.capacity,
    });
  return { snapshots, firstUpgrade };
}

export const MARKS = [5, 10, 15, 20, 30];
export const RUNS = 400;

export interface Summary {
  archetype: Archetype;
  rows: { minute: number; shards: number; range: number; capacity: number }[];
  firstUpgradeMedian: number;
  /** Share of runs that maxed both tracks within the session. */
  maxedBoth: number;
}

const median = (xs: number[]) => {
  const s = [...xs].sort((x, y) => x - y);
  return s[Math.floor(s.length / 2)]!;
};

export function summarize(a: Archetype, minutes = 30, runs = RUNS): Summary {
  const results = Array.from({ length: runs }, (_, i) => simulate(a, minutes, 1000 + i, MARKS));
  const rows = MARKS.map((minute, m) => {
    const at = results.map((r) => r.snapshots[m]!);
    const avg = (f: (s: Snapshot) => number) => at.reduce((n, s) => n + f(s), 0) / runs;
    return {
      minute,
      shards: avg((s) => s.shards),
      range: avg((s) => s.range),
      capacity: avg((s) => s.capacity),
    };
  });
  const last = results.map((r) => r.snapshots[r.snapshots.length - 1]!);
  return {
    archetype: a,
    rows,
    firstUpgradeMedian: median(results.map((r) => r.firstUpgrade)),
    maxedBoth: last.filter((s) => s.range === MAX_LEVEL && s.capacity === MAX_LEVEL).length / runs,
  };
}

/** Vanilla dirt/sand digging speed in blocks per second (hardness 0.5, best tool, no haste). */
export function vanillaBlocksPerSecond(toolSpeed: number): number {
  const ticks = Math.max(1, Math.ceil((0.5 * 1.5 * 20) / toolSpeed));
  return 20 / ticks;
}

export const SHOVELS = [
  { label: "맨손", speed: 1 },
  { label: "돌 삽", speed: 4 },
  { label: "철 삽", speed: 6 },
  { label: "다이아몬드 삽", speed: 8 },
  { label: "다이아몬드 삽 + 효율 V", speed: 8 + 26 },
];

export function vacuumBlocksPerSecond(level: number): number {
  return blocksPerUseFor(level) / (VACUUM_LIMITS.cooldownTicks / 20);
}

const f1 = (n: number) => n.toFixed(1);

export function markdown(): string {
  const out: string[] = [];
  out.push("#### 단계별 수치 (`src/core/upgrades.ts`)", "");
  out.push(
    "| 단계 | 아이템 흡입 범위(칸) | 블록 흡입 반경 | 1회 블록 수 | 블록/초 | 배낭 용량(개) | (묶음) | 다음 단계 비용 |",
    "| ---- | ---- | ---- | ---- | ---- | ---- | ---- | ---- |",
  );
  for (let l = 0; l <= MAX_LEVEL; l++) {
    const cost = upgradeCost(l);
    out.push(
      `| ${l} | ${radiusFor(l)} | ${blockRadiusFor(l)} | ${blocksPerUseFor(l)} | ${f1(vacuumBlocksPerSecond(l))} | ${capacityFor(l).toLocaleString("en-US")} | ${capacityFor(l) / 64} | ${cost ? `${cost.shards}${cost.requires ? " (오로라별 1 포함)" : ""}` : "—"} |`,
    );
  }
  out.push("", "비교 — 바닐라 흙·모래 캐기 속도(블록/초, 쉬지 않고 캘 때):", "");
  out.push(
    `| ${SHOVELS.map((s) => s.label).join(" | ")} |`,
    `|${SHOVELS.map(() => " ---- ").join("|")}|`,
  );
  out.push(`| ${SHOVELS.map((s) => f1(vanillaBlocksPerSecond(s.speed))).join(" | ")} |`);
  out.push("", `#### 첫 30분 진행 곡선 (플레이 유형별 ${RUNS}회 시뮬 평균)`, "");
  out.push(
    "| 유형 | 분 | 찾은 별 조각 | 범위 Lv | 용량 Lv |",
    "| ---- | ---- | ---- | ---- | ---- |",
  );
  const sums = ARCHETYPES.map((a) => summarize(a));
  for (const s of sums)
    for (const r of s.rows)
      out.push(
        `| ${s.archetype.label} | ${r.minute} | ${f1(r.shards)} | ${f1(r.range)} | ${f1(r.capacity)} |`,
      );
  out.push(
    "",
    "| 유형 | 첫 업그레이드(중앙값, 분) | 30분 안에 두 트랙 모두 최대 |",
    "| ---- | ---- | ---- |",
  );
  for (const s of sums)
    out.push(
      `| ${s.archetype.label} | ${Number.isFinite(s.firstUpgradeMedian) ? f1(s.firstUpgradeMedian) : "30분 내 없음"} | ${(s.maxedBoth * 100).toFixed(0)}% |`,
    );
  return out.join("\n");
}

export const SHARD_KINDS = SHARD_IDS.length;
