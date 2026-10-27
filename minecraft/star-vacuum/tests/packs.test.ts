import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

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
