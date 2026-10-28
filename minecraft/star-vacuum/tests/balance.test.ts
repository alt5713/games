/** Phase 4: balance targets, checked against the progression simulator. */
import { describe, expect, it } from "vitest";
import { MAX_LEVEL, capacityFor } from "../src/core/upgrades";
import {
  ARCHETYPES,
  SHOVELS,
  summarize,
  vacuumBlocksPerSecond,
  vanillaBlocksPerSecond,
} from "../tools/balance";

const shovel = (label: string) =>
  vanillaBlocksPerSecond(SHOVELS.find((s) => s.label === label)!.speed);
const run = (id: string) =>
  summarize(
    ARCHETYPES.find((a) => a.id === id)!,
    30,
    120,
  );

describe("block vacuum never out-digs vanilla tools", () => {
  it("starts no faster than a stone shovel", () => {
    expect(vacuumBlocksPerSecond(0)).toBeLessThanOrEqual(shovel("돌 삽"));
  });
  it("tops out no faster than a plain diamond shovel", () => {
    expect(vacuumBlocksPerSecond(MAX_LEVEL)).toBeLessThanOrEqual(shovel("다이아몬드 삽"));
  });
});

describe("backpack size", () => {
  it("is at most one extra inventory (36 stacks)", () => {
    expect(capacityFor(MAX_LEVEL)).toBeLessThanOrEqual(36 * 64);
  });
});

describe("first 30 minutes", () => {
  const casual = run("casual");
  const active = run("active");
  const farmer = run("farmer");
  const at = (s: typeof casual, minute: number) => s.rows.find((r) => r.minute === minute)!;

  it("a casual player gets a first upgrade within about 8 minutes", () => {
    expect(casual.firstUpgradeMedian).toBeLessThanOrEqual(8);
  });

  it("a casual player still has most of the upgrades ahead after 30 minutes", () => {
    const end = at(casual, 30);
    expect(end.range + end.capacity).toBeGreaterThanOrEqual(1.5);
    expect(end.range + end.capacity).toBeLessThanOrEqual(4);
  });

  it("playing more helps, but farming cannot skip the game", () => {
    expect(at(active, 30).shards).toBeGreaterThan(at(casual, 30).shards);
    expect(at(farmer, 30).shards).toBeLessThanOrEqual(30); // 60 s find cooldown
    expect(farmer.maxedBoth).toBe(0);
  });
});

describe("README", () => {
  it("balance tables match the current numbers (run `npm run sim -- --write`)", async () => {
    const { readFileSync } = await import("node:fs");
    const { markdown } = await import("../tools/balance");
    const norm = (s: string) => s.replace(/[\s|-]+/g, " ").trim();
    const readme = readFileSync(new URL("../README.md", import.meta.url), "utf8");
    const block = readme.split("<!-- sim:start -->")[1]!.split("<!-- sim:end -->")[0]!;
    expect(norm(block)).toBe(norm(markdown()));
  });
});
