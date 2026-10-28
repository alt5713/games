import { describe, expect, it } from "vitest";
import {
  MAX_LEVEL,
  applyUpgrade,
  baseUpgrades,
  blockRadiusFor,
  blocksPerUseFor,
  capacityFor,
  deserializeUpgrades,
  planPayment,
  radiusFor,
  serializeUpgrades,
  upgradeCost,
} from "../src/core/upgrades";

describe("upgrade curves", () => {
  it("range grows 4 -> 14 in steps of 2", () => {
    expect([0, 1, 2, 3, 4, 5].map(radiusFor)).toEqual([4, 6, 8, 10, 12, 14]);
  });
  it("capacity grows from 4 to 36 stacks (one extra inventory at most)", () => {
    expect([0, 1, 2, 3, 4, 5].map(capacityFor)).toEqual([256, 448, 704, 1088, 1600, 2304]);
  });
  it("blocks per use grow 2 -> 5", () => {
    expect([0, 1, 2, 3, 4, 5].map(blocksPerUseFor)).toEqual([2, 2, 3, 3, 4, 5]);
  });
  it("block patch widens at range level 3", () => {
    expect([0, 1, 2, 3, 4, 5].map(blockRadiusFor)).toEqual([1, 1, 1, 2, 2, 2]);
  });
  it("clamps out-of-range levels", () => {
    expect(radiusFor(-4)).toBe(4);
    expect(radiusFor(99)).toBe(14);
    expect(capacityFor(Number.NaN)).toBe(256);
  });
  it("is monotonic", () => {
    for (let l = 0; l < MAX_LEVEL; l++) {
      expect(radiusFor(l + 1)).toBeGreaterThan(radiusFor(l));
      expect(capacityFor(l + 1)).toBeGreaterThan(capacityFor(l));
    }
  });
});

describe("upgrade costs", () => {
  it("costs 2,4,6,8,10 shards; last step needs an aurora shard", () => {
    expect([0, 1, 2, 3, 4].map((l) => upgradeCost(l))).toEqual([
      { shards: 2 },
      { shards: 4 },
      { shards: 6 },
      { shards: 8 },
      { shards: 10, requires: "aurora" },
    ]);
  });
  it("has no cost at max level", () => {
    expect(upgradeCost(MAX_LEVEL)).toBeUndefined();
  });
  it("total to max out one track is 30 shards", () => {
    let sum = 0;
    for (let l = 0; l < MAX_LEVEL; l++) sum += upgradeCost(l)!.shards;
    expect(sum).toBe(30);
  });
});

describe("payment planning", () => {
  it("spends the most common shards first", () => {
    expect(planPayment({ twinkle: 5, sunset: 1, aurora: 1 }, { shards: 4 })).toEqual({
      twinkle: 4,
    });
    expect(planPayment({ twinkle: 2, ripple: 3 }, { shards: 4 })).toEqual({
      ripple: 3,
      twinkle: 1,
    });
  });
  it("takes the required kind", () => {
    expect(planPayment({ twinkle: 20, aurora: 1 }, { shards: 10, requires: "aurora" })).toEqual({
      aurora: 1,
      twinkle: 9,
    });
  });
  it("refuses when short or missing the required kind", () => {
    expect(planPayment({ twinkle: 1 }, { shards: 2 })).toBeUndefined();
    expect(planPayment({ twinkle: 50 }, { shards: 10, requires: "aurora" })).toBeUndefined();
    expect(planPayment({}, { shards: 2 })).toBeUndefined();
  });
  it("never spends more than owned", () => {
    const have = { twinkle: 3, sunset: 3, ripple: 3, sprout: 3, aurora: 3 };
    const pay = planPayment(have, { shards: 10, requires: "aurora" })!;
    const spent = Object.values(pay).reduce((a, b) => a + (b ?? 0), 0);
    expect(spent).toBe(10);
    for (const [k, v] of Object.entries(pay)) expect(v).toBeLessThanOrEqual(have[k as "twinkle"]);
  });
});

describe("upgrade state", () => {
  it("applies and caps", () => {
    let u = baseUpgrades();
    for (let i = 0; i < 9; i++) u = applyUpgrade(u, "range");
    expect(u).toEqual({ range: MAX_LEVEL, capacity: 0 });
  });
  it("round-trips and sanitizes", () => {
    expect(deserializeUpgrades(serializeUpgrades({ range: 2, capacity: 4 }))).toEqual({
      range: 2,
      capacity: 4,
    });
    expect(deserializeUpgrades('{"range": 77, "capacity": -2}')).toEqual({
      range: MAX_LEVEL,
      capacity: 0,
    });
    expect(deserializeUpgrades("garbage")).toEqual(baseUpgrades());
    expect(deserializeUpgrades(undefined)).toEqual(baseUpgrades());
  });
});
