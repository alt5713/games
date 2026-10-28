import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { VACUUM_COOLDOWN_CATEGORY } from "../src/core/ids";
import { VACUUM_LIMITS } from "../src/core/vacuum";

const read = (p: string) => JSON.parse(readFileSync(new URL(`../${p}`, import.meta.url), "utf8"));

describe("pack manifests", () => {
  it("pass the static validator", () => {
    expect(() =>
      execFileSync("node", ["scripts/validate.mjs"], { cwd: new URL("..", import.meta.url) }),
    ).not.toThrow();
  });

  it("only use stable script modules", () => {
    const bp = read("packs/BP/manifest.json");
    for (const dep of bp.dependencies.filter((d: { module_name?: string }) => d.module_name))
      expect(dep.version).toMatch(/^\d+\.\d+\.\d+$/);
    expect(bp.capabilities ?? []).toEqual([]);
  });
});

describe("vacuum item", () => {
  it("shows the same cooldown the script enforces", () => {
    const item = read("packs/BP/items/star_vacuum.json")["minecraft:item"];
    const cd = item.components["minecraft:cooldown"];
    expect(cd.category).toBe(VACUUM_COOLDOWN_CATEGORY);
    expect(Math.round(cd.duration * 20)).toBe(VACUUM_LIMITS.cooldownTicks);
  });
});
