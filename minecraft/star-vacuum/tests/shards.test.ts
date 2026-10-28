import { describe, expect, it } from "vitest";
import { SHARD_IDS } from "../src/core/ids";
import {
  SHARD_COOLDOWN_TICKS,
  codexEntries,
  deserializeCodex,
  dimensionKind,
  discoveredCount,
  eligibleShards,
  emptyCodex,
  isComplete,
  normalizeTime,
  recordFind,
  rollShard,
  serializeCodex,
  shardChance,
  shouldCelebrate,
  type ShardContext,
} from "../src/core/shards";

const ctx = (over: Partial<ShardContext> = {}): ShardContext => ({
  timeOfDay: 6000, // noon
  y: 64,
  inWater: false,
  absorbedGreen: false,
  absorbedSnow: false,
  dimension: "overworld",
  ...over,
});

/** Deterministic rng that replays the given values. */
const seq = (...values: number[]) => {
  let i = 0;
  return () => values[i++ % values.length]!;
};

describe("shard eligibility", () => {
  it("only twinkle at a plain noon", () => {
    expect(eligibleShards(ctx())).toEqual(["twinkle"]);
  });
  it("sunset at dusk and dawn in the overworld", () => {
    expect(eligibleShards(ctx({ timeOfDay: 12000 }))).toContain("sunset");
    expect(eligibleShards(ctx({ timeOfDay: 23000 }))).toContain("sunset");
    expect(eligibleShards(ctx({ timeOfDay: 500 }))).toContain("sunset");
    expect(eligibleShards(ctx({ timeOfDay: 12000, dimension: "nether" }))).not.toContain("sunset");
  });
  it("ripple in water, sprout after vacuuming green blocks", () => {
    expect(eligibleShards(ctx({ inWater: true }))).toEqual(["twinkle", "ripple"]);
    expect(eligibleShards(ctx({ absorbedGreen: true }))).toEqual(["twinkle", "sprout"]);
  });
  it("aurora only at night, high up, in the overworld", () => {
    expect(eligibleShards(ctx({ timeOfDay: 18000, y: 120 }))).toContain("aurora");
    expect(eligibleShards(ctx({ timeOfDay: 18000, y: 99 }))).not.toContain("aurora");
    expect(eligibleShards(ctx({ timeOfDay: 6000, y: 120 }))).not.toContain("aurora");
    expect(eligibleShards(ctx({ timeOfDay: 18000, y: 120, dimension: "the_end" }))).not.toContain(
      "aurora",
    );
  });
  it("frost after vacuuming snow", () => {
    expect(eligibleShards(ctx({ absorbedSnow: true }))).toEqual(["twinkle", "frost"]);
  });
  it("ember only in the nether", () => {
    expect(eligibleShards(ctx({ dimension: "nether" }))).toEqual(["twinkle", "ember"]);
    expect(eligibleShards(ctx())).not.toContain("ember");
  });
  it("hush in the end or deep underground (Y 0 or lower)", () => {
    expect(eligibleShards(ctx({ dimension: "the_end" }))).toEqual(["twinkle", "hush"]);
    expect(eligibleShards(ctx({ y: 0 }))).toContain("hush");
    expect(eligibleShards(ctx({ y: 1 }))).not.toContain("hush");
    expect(eligibleShards(ctx({ y: -10, dimension: "nether" }))).not.toContain("hush");
  });
  it("normalizes absolute ticks", () => {
    expect(normalizeTime(24000 * 3 + 18000)).toBe(18000);
    expect(normalizeTime(-1)).toBe(23999);
    expect(eligibleShards(ctx({ timeOfDay: 24000 * 5 + 18000, y: 150 }))).toContain("aurora");
  });
  it("every shard is reachable in some context", () => {
    const contexts = [
      ctx(),
      ctx({ timeOfDay: 12000 }),
      ctx({ inWater: true }),
      ctx({ absorbedGreen: true }),
      ctx({ timeOfDay: 18000, y: 128 }),
      ctx({ absorbedSnow: true }),
      ctx({ dimension: "nether" }),
      ctx({ dimension: "the_end" }),
    ];
    const seen = new Set(contexts.flatMap(eligibleShards));
    expect([...seen].sort()).toEqual([...SHARD_IDS].sort());
  });
});

describe("shard rolls", () => {
  it("chance scales with absorbed things and caps at 25%", () => {
    expect(shardChance(0)).toBe(0);
    expect(shardChance(5)).toBeCloseTo(0.1);
    expect(shardChance(100)).toBe(0.25);
  });
  it("nothing absorbed -> nothing found", () => {
    expect(rollShard(ctx(), 0, seq(0), 99999)).toBeUndefined();
  });
  it("respects the find cooldown", () => {
    expect(rollShard(ctx(), 10, seq(0, 0), SHARD_COOLDOWN_TICKS - 1)).toBeUndefined();
    expect(rollShard(ctx(), 10, seq(0, 0), SHARD_COOLDOWN_TICKS)).toBe("twinkle");
  });
  it("misses when the roll is above the chance", () => {
    expect(rollShard(ctx(), 10, seq(0.2, 0), 99999)).toBeUndefined(); // chance 0.2
    expect(rollShard(ctx(), 10, seq(0.19, 0), 99999)).toBe("twinkle");
  });
  it("picks by weight among eligible shards", () => {
    const night = ctx({ timeOfDay: 18000, y: 128 }); // twinkle (10) + aurora (6)
    expect(rollShard(night, 10, seq(0, 0.0), 99999)).toBe("twinkle");
    expect(rollShard(night, 10, seq(0, 0.6), 99999)).toBe("twinkle"); // 9.6 < 10
    expect(rollShard(night, 10, seq(0, 0.63), 99999)).toBe("aurora"); // 10.08
    expect(rollShard(night, 10, seq(0, 0.9999), 99999)).toBe("aurora");
  });
  it("long-run distribution roughly follows weights", () => {
    let s = 12345;
    const rng = () => (s = (s * 1664525 + 1013904223) >>> 0) / 2 ** 32;
    const counts: Record<string, number> = {};
    const c = ctx({ inWater: true }); // twinkle 10, ripple 8
    for (let i = 0; i < 20000; i++) {
      const got = rollShard(c, 100, rng, 99999);
      if (got) counts[got] = (counts[got] ?? 0) + 1;
    }
    const all = (counts.twinkle ?? 0) + (counts.ripple ?? 0);
    expect(all / 20000).toBeCloseTo(0.25, 1);
    expect((counts.ripple ?? 0) / all).toBeCloseTo(8 / 18, 1);
  });
});

describe("codex", () => {
  it("records finds and flags first discoveries", () => {
    let c = emptyCodex();
    const a = recordFind(c, "ripple");
    expect(a.firstFind).toBe(true);
    const b = recordFind(a.codex, "ripple");
    expect(b.firstFind).toBe(false);
    c = b.codex;
    expect(c.found.ripple).toBe(2);
    expect(discoveredCount(c)).toBe(1);
    expect(codexEntries(c).find((e) => e.id === "ripple")).toEqual({
      id: "ripple",
      discovered: true,
      count: 2,
    });
    expect(codexEntries(c).filter((e) => !e.discovered)).toHaveLength(SHARD_IDS.length - 1);
  });
  it("has eight shards", () => {
    expect(SHARD_IDS).toHaveLength(8);
  });
  it("completes only with all eight and celebrates once", () => {
    let partial = emptyCodex();
    for (const id of SHARD_IDS.slice(0, 7)) partial = recordFind(partial, id).codex;
    expect(isComplete(partial)).toBe(false);
    let c = emptyCodex();
    for (const id of SHARD_IDS) c = recordFind(c, id).codex;
    expect(isComplete(c)).toBe(true);
    expect(shouldCelebrate(c)).toBe(true);
    expect(shouldCelebrate({ ...c, celebrated: true })).toBe(false);
  });
  it("round-trips and sanitizes", () => {
    let c = emptyCodex();
    c = recordFind(c, "sprout").codex;
    expect(deserializeCodex(serializeCodex(c))).toEqual(c);
    expect(
      deserializeCodex('{"found":{"sprout":2,"aurora":-1,"bogus":5,"ripple":1.5},"celebrated":1}'),
    ).toEqual({ found: { sprout: 2 }, celebrated: false });
    expect(deserializeCodex("{{")).toEqual(emptyCodex());
    expect(deserializeCodex(null)).toEqual(emptyCodex());
  });
  it("maps dimension ids", () => {
    expect(dimensionKind("minecraft:overworld")).toBe("overworld");
    expect(dimensionKind("minecraft:nether")).toBe("nether");
    expect(dimensionKind("minecraft:the_end")).toBe("the_end");
    expect(dimensionKind("custom:x")).toBe("other");
  });
});
